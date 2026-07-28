import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/api_client.dart';
import '../core/config.dart';
import '../core/realtime.dart';
import '../l10n/gen/app_localizations.dart';
import '../models/chat.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_unread_provider.dart';
import '../ui/components/branded_loader.dart';
import '../ui/tokens.dart';

// ── Exported grouping algorithm for tests ─────────────────────────────────

/// Groups messages by calendar day, inserting DateTime markers between
/// messages on different days. Returns a flattened list of DateTime markers
/// and Message objects in order.
@visibleForTesting
List<Object> buildChatItems(List<Message> messages) {
  final items = <Object>[];
  DateTime? lastDay;
  for (final m in messages) {
    DateTime? ts;
    try {
      ts = DateTime.parse(m.createdAt).toLocal();
    } catch (_) {}
    if (ts != null) {
      final day = DateTime(ts.year, ts.month, ts.day);
      if (lastDay == null || day != lastDay) {
        items.add(day);
        lastDay = day;
      }
    }
    items.add(m);
  }
  return items;
}

/// Arguments for the `/chat` named route (Task C4). `ChatScreen` needs two
/// fields (unlike `/job`'s bare `int`), so a tiny typed args class stands
/// in for `settings.arguments` — same `onGenerateRoute` shape as `/job`,
/// just with a struct instead of a primitive.
class ChatRouteArgs {
  const ChatRouteArgs({required this.jobId, this.conversationId});
  final int jobId;
  final int? conversationId;
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.jobId,
    this.withUserId,
    this.conversationId,
    this.connector,
  });
  final int jobId;
  /// For hirers: the worker user-id they want to talk to. Required when there
  /// are multiple applicants. Workers don't need to set this.
  final int? withUserId;
  /// When the caller already knows the conversation (e.g. the inbox, which
  /// lists `Conversation.id` directly), pass it here to skip the
  /// `/jobs/{id}/conversation/` resolve step entirely and load messages for
  /// this conversation right away. `jobId` is still required (used for the
  /// app bar / other affordances) but is not sent to the server in this path.
  final int? conversationId;

  /// Test seam: builds the conversation websocket. Defaults to a real
  /// [WebSocketChannel.connect] — same shape as `ReconnectingSocket`'s
  /// injectable connector, so widget tests can drive live frames.
  final WebSocketConnector? connector;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<Message> _messages = [];
  /// Every message id already on screen. The send paths and the socket can
  /// now both deliver the SAME message (REST sends broadcast to the
  /// conversation group too, Task G2), so appends are id-deduped.
  final Set<int> _seenIds = {};
  int? _conversationId;
  int _meId = 0;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _channelSub;
  late ApiClient _api;
  ChatUnreadProvider? _chatUnread;
  String? _error;
  /// The conversation actually registered with [ChatUnreadProvider], so
  /// [dispose] releases exactly what [_init] pinned — never a stale id and
  /// never nothing (which used to leave `activeConversationId` stuck on a
  /// dead State, silently suppressing that thread's unread badge).
  int? _enteredConversationId;
  /// Set the moment [dispose] runs. `mounted` is the primary guard, but the
  /// async continuations below can also be scheduled from a completed future
  /// after the element is gone, so the socket paths check this too.
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthProvider>();
    _api = auth.api;
    _meId = auth.user!.id;
    // Optional: some widget tests pump ChatScreen without the nav-level
    // badge provider. Missing it only costs the badge suppression below.
    try {
      _chatUnread = context.read<ChatUnreadProvider>();
    } on Object {
      _chatUnread = null;
    }
    _init();
  }

  /// Append [m] unless it is already on screen. Returns whether it was added.
  bool _appendMessage(Message m) {
    if (!_seenIds.add(m.id)) return false;
    _messages.add(m);
    return true;
  }

  Future<void> _init() async {
    try {
      if (widget.conversationId != null) {
        // Caller already resolved the conversation (e.g. the inbox) — skip
        // the resolve round-trip entirely.
        _conversationId = widget.conversationId;
      } else {
        // 1. Open / fetch the conversation for this job (optionally with a specific user).
        final convo = await _api.get(
          '/jobs/${widget.jobId}/conversation/',
          query:
              widget.withUserId != null ? {'with': widget.withUserId} : null,
        );
        _conversationId = convo['id'] as int?;
      }
      // 2. Load history.
      final data = await _api.get('/conversations/$_conversationId/messages/');
      // The user can back out at any point during the two awaits above. Once
      // that happens dispose() has already run and can no longer undo
      // anything this continuation does, so it must stop here: otherwise it
      // pinned `activeConversationId` on a dead State (suppressing that
      // conversation's badge until it was reopened) and opened a websocket
      // nothing would ever close — an orphan socket that keeps the user in
      // the `chat_<id>` group, so the server marks incoming messages read and
      // emits false ✓✓ receipts to the sender.
      if (!mounted || _disposed) return;
      final results = data is Map ? (data['results'] ?? []) : data;
      setState(() {
        _messages.clear();
        _seenIds.clear();
        for (final raw in results as List) {
          _appendMessage(Message.fromJson(raw));
        }
      });
      // While this thread is on screen its incoming messages must not inflate
      // the nav badge (the user is reading them).
      if (_conversationId != null) {
        _enteredConversationId = _conversationId;
        _chatUnread?.enterConversation(_conversationId!);
      }
      _connectSocket();
      _jumpToBottom();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _connectSocket() {
    if (_disposed || !mounted) return;
    final token = _api.tokens.accessToken;
    final url = '${AppConfig.wsBase}/ws/chat/$_conversationId/?token=$token';
    final uri = Uri.parse(url);
    _channel = widget.connector != null
        ? widget.connector!(uri)
        : WebSocketChannel.connect(uri);
    _channelSub = _channel!.stream.listen(_onSocketFrame, onError: (_) {});
  }

  /// The conversation socket carries two frame shapes now (Task G2):
  ///  * a plain message `{"id","conversation","sender","text","created_at"}`
  ///    — emitted for BOTH the websocket and the REST send path, which is
  ///    why appends are id-deduped;
  ///  * `{"type":"messages_read", "message_ids":[...], "read_at":...}` —
  ///    the read receipt that flips the sender's ticks to ✓✓.
  void _onSocketFrame(dynamic event) {
    // A frame can still be delivered between dispose() and the subscription
    // cancel landing — setState() after unmount throws.
    if (_disposed || !mounted) return;
    final decoded = jsonDecode(event as String);
    if (decoded is! Map) return;
    final data = Map<String, dynamic>.from(decoded);
    final frame = RealtimeEvent.fromJson(data);
    if (frame.isMessagesRead) {
      _applyReadReceipt(frame);
      return;
    }
    final m = Message.fromJson(data);
    // Echo of a message already on screen (our own optimistic append, or a
    // re-delivery) — drop it instead of showing a double bubble.
    if (_seenIds.contains(m.id)) return;
    setState(() => _appendMessage(m));
    _jumpToBottom();
  }

  void _applyReadReceipt(RealtimeEvent frame) {
    if (frame.messageIds.isEmpty) return;
    // A reader only ever acknowledges someone else's messages, so this
    // touches exactly the current user's outgoing bubbles.
    final ids = frame.messageIds.toSet();
    final readAt = frame.readAt ?? DateTime.now().toUtc().toIso8601String();
    var changed = false;
    for (var i = 0; i < _messages.length; i++) {
      final m = _messages[i];
      if (ids.contains(m.id) && !m.isRead) {
        _messages[i] = m.copyWith(readAt: readAt);
        changed = true;
      }
    }
    if (changed && mounted) setState(() {});
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    if (_channel != null) {
      _channel!.sink.add(jsonEncode({'text': text}));
    } else {
      // REST fallback if the socket is down.
      final m = await _api
          .post('/conversations/$_conversationId/messages/', body: {'text': text});
      if (!mounted || _disposed) return;
      setState(() => _appendMessage(Message.fromJson(m)));
      _jumpToBottom();
    }
  }

  void _jumpToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    // Release only what _init actually pinned. `_conversationId` alone is not
    // a safe proxy: it can be set while the history GET is still in flight
    // (nothing entered yet), and it can be null when the resolve is still
    // pending (in which case there is nothing to leave).
    final entered = _enteredConversationId;
    if (entered != null) {
      _enteredConversationId = null;
      _chatUnread?.leaveConversation(entered);
    }
    _channelSub?.cancel();
    _channel?.sink.close();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<dynamic> _buildItems(List<Message> messages) {
    return buildChatItems(messages);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.chatTitle)),
      body: Column(
        children: [
          Expanded(
            child: _error != null
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 16),
                        TextButton(
                          onPressed: () {
                            setState(() => _error = null);
                            _init();
                          },
                          child: Text(t.commonRetry),
                        ),
                      ],
                    ),
                  )
                : _conversationId == null
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const BrandedLoader(),
                            const SizedBox(height: 16),
                            Text(t.chatLoading),
                          ],
                        ),
                      )
                    : Builder(builder: (_) {
                        final flat = _buildItems(_messages);
                        return ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 12),
                          itemCount: flat.length,
                          itemBuilder: (_, i) {
                            final item = flat[i];
                            if (item is DateTime) {
                              return _DaySeparator(date: item);
                            }
                            final m = item as Message;
                            return _BubbleRow(message: m, meId: _meId);
                          },
                        );
                      }),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 5,
                      decoration: InputDecoration(hintText: t.chatInputHint),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                      onPressed: _send,
                      icon: const Icon(Icons.send_rounded)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Exported for widget tests ─────────────────────────────────────────────

@visibleForTesting
typedef BubbleRowForTest = _BubbleRow;

@visibleForTesting
typedef DaySeparatorForTest = _DaySeparator;

// ── Private widgets ───────────────────────────────────────────────────────

class _BubbleRow extends StatelessWidget {
  const _BubbleRow({
    required this.message,
    required this.meId,
    // Reserved for sender-name lookup wiring (participant names), a
    // separate workstream; exercised directly by widget tests via the
    // BubbleRowForTest export.
    // ignore: unused_element_parameter
    this.senderName,
  });
  final Message message;
  final int meId;
  final String? senderName;

  @override
  Widget build(BuildContext context) {
    final tok = AppTokens.of(context);
    final theme = Theme.of(context);
    final mine = message.senderId == meId;

    // Parse timestamp — fall back gracefully if malformed.
    DateTime? ts;
    try {
      ts = DateTime.parse(message.createdAt).toLocal();
    } catch (_) {}
    final timeStr = ts != null
        ? '${ts.hour.toString().padLeft(2, '0')}:${ts.minute.toString().padLeft(2, '0')}'
        : '';

    final bubbleColor = mine ? tok.primary : tok.surface;
    final textColor = mine ? Colors.white : tok.textPrimary;
    final timeColor =
        mine ? Colors.white.withValues(alpha: 0.7) : tok.textMuted;

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 4),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.72),
        child: Column(
          crossAxisAlignment:
              mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (!mine && senderName != null) ...[
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 2),
                child: Text(
                  senderName!,
                  style:
                      theme.textTheme.labelSmall?.copyWith(color: tok.accent),
                ),
              ),
            ],
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(mine ? 18 : 4),
                  bottomRight: Radius.circular(mine ? 4 : 18),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(message.text,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: textColor)),
                  if (timeStr.isNotEmpty || mine) ...[
                    const SizedBox(height: 3),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (timeStr.isNotEmpty)
                          Text(timeStr,
                              style: theme.textTheme.labelSmall
                                  ?.copyWith(color: timeColor, fontSize: 10)),
                        // Telegram-style delivery ticks, own bubbles only:
                        // ✓ sent, ✓✓ tinted once the other side read it.
                        // The read tint is `success`, not `accent`: in the
                        // light theme accent == primary == the bubble fill,
                        // so an accent tick would be invisible there.
                        if (mine) ...[
                          const SizedBox(width: 4),
                          Icon(
                            message.isRead ? Icons.done_all : Icons.done,
                            size: 13,
                            color: message.isRead ? tok.success : timeColor,
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DaySeparator extends StatelessWidget {
  const _DaySeparator({required this.date});
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final tok = AppTokens.of(context);
    final label =
        '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(children: [
        Expanded(child: Divider(color: tok.border, thickness: 1)),
        const SizedBox(width: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: tok.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: tok.border),
          ),
          child: Text(label,
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: tok.textSecondary)),
        ),
        const SizedBox(width: 12),
        Expanded(child: Divider(color: tok.border, thickness: 1)),
      ]),
    );
  }
}
