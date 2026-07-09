import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/api_client.dart';
import '../core/config.dart';
import '../l10n/gen/app_localizations.dart';
import '../models/chat.dart';
import '../providers/auth_provider.dart';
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
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<Message> _messages = [];
  int? _conversationId;
  int _meId = 0;
  WebSocketChannel? _channel;
  late ApiClient _api;
  String? _error;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthProvider>();
    _api = auth.api;
    _meId = auth.user!.id;
    _init();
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
      final results = data is Map ? (data['results'] ?? []) : data;
      if (mounted) {
        setState(() {
          _messages
            ..clear()
            ..addAll((results as List).map((m) => Message.fromJson(m)));
        });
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
    final token = _api.tokens.accessToken;
    final url = '${AppConfig.wsBase}/ws/chat/$_conversationId/?token=$token';
    _channel = WebSocketChannel.connect(Uri.parse(url));
    _channel!.stream.listen((event) {
      final data = jsonDecode(event);
      setState(() => _messages.add(Message.fromJson(data)));
      _jumpToBottom();
    }, onError: (_) {});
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
      setState(() => _messages.add(Message.fromJson(m)));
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
                  if (timeStr.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(timeStr,
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: timeColor, fontSize: 10)),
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
