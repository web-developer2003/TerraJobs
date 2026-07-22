// mobile/lib/screens/inbox_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/error_text.dart';
import '../core/realtime.dart';
import '../l10n/gen/app_localizations.dart';
import '../models/chat.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_unread_provider.dart';
import '../ui/components/empty_state.dart';
import '../ui/components/skeleton.dart';
import '../ui/tokens.dart';
import 'chat_screen.dart';

/// Chat inbox: lists all conversations the current user is a participant in.
///
/// Architecture: direct ApiClient call (no separate provider).
/// Realtime (Task G2): every `chat_message` frame from the user socket —
/// re-broadcast by [ChatUnreadProvider.chatMessages] — updates the matching
/// tile IN PLACE (unread + preview + timestamp) and floats it to the top, so
/// the list is live instead of waiting for a pull-to-refresh. A frame for a
/// conversation that isn't in the loaded list triggers a refetch.
///
/// API: GET /conversations/ → List<Conversation>
/// Backend endpoint: chat/views.py ConversationListView
class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  List<Conversation>? _conversations;
  bool _loading = true;
  String? _error;
  late final ApiClient _api;
  late final ChatUnreadProvider _chatUnread;
  StreamSubscription<RealtimeEvent>? _chatSub;

  @override
  void initState() {
    super.initState();
    _api = context.read<AuthProvider>().api;
    _chatUnread = context.read<ChatUnreadProvider>();
    _chatSub = _chatUnread.chatMessages.listen(_onChatMessage);
    _load();
  }

  @override
  void dispose() {
    _chatSub?.cancel();
    super.dispose();
  }

  /// Live `chat_message` frame → move the conversation to the top with a
  /// fresh preview/timestamp and a bumped unread count. Unknown conversation
  /// (brand-new thread, or one below the loaded page) → refetch the list.
  void _onChatMessage(RealtimeEvent e) {
    if (!mounted) return;
    final convId = e.conversationId;
    if (convId == null) return;
    final list = _conversations;
    if (list == null) return; // first load still in flight; it'll be fresh
    final i = list.indexWhere((c) => c.id == convId);
    if (i < 0) {
      // Brand-new thread (or one below the loaded page): refetch, but in the
      // BACKGROUND. A plain _load() flipped `_loading` and swapped the whole
      // visible inbox for a skeleton — a full-screen flash every time a
      // message arrived for an unlisted conversation.
      _load(silent: true);
      return;
    }
    final old = list[i];
    // The thread the user is currently reading must not gain an unread badge
    // (same rule the nav badge follows — see ChatUnreadProvider._onEvent).
    final isOpen = _chatUnread.activeConversationId == convId;
    final updated = old.copyWith(
      unreadCount: isOpen ? old.unreadCount : old.unreadCount + 1,
      lastMessageAt: e.createdAt ?? old.lastMessageAt,
      lastMessage: (e.preview != null && e.messageId != null)
          ? Message(
              id: e.messageId!,
              senderId: e.senderId ?? 0,
              text: e.preview!,
              createdAt: e.createdAt ?? '',
            )
          : old.lastMessage,
    );
    setState(() {
      _conversations = [
        updated,
        ...[
          for (var k = 0; k < list.length; k++)
            if (k != i) list[k],
        ],
      ];
    });
  }

  /// Loads the conversation list. [silent] keeps the currently rendered list
  /// on screen for the duration (no skeleton, and a transient failure does not
  /// replace the tiles with an error state) — used for background refreshes
  /// triggered by live events.
  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await _api.get('/conversations/');
      final list = data is List ? data : (data['results'] ?? []) as List;
      if (mounted) {
        setState(() {
          _conversations = list
              .map((j) => Conversation.fromJson(j as Map<String, dynamic>))
              .toList();
        });
        // Keep the nav-level chat badge in sync with what we just loaded.
        context.read<ChatUnreadProvider>().refresh();
      }
    } catch (e) {
      // describeApiError covers both typed ApiException failures (Network/
      // Timeout get a localized message, other ApiExceptions use their
      // server-provided detail) AND a malformed payload (e.g. a
      // Conversation.fromJson cast failure, which isn't an ApiException —
      // without this generic catch it escaped _load entirely and the
      // screen was stuck showing a misleading empty state forever).
      // A background refresh that fails must not tear down a list the user is
      // looking at; the next event or pull-to-refresh will try again.
      final keepList = silent && (_conversations?.isNotEmpty ?? false);
      if (mounted && !keepList) {
        final loc = AppLocalizations.of(context);
        setState(() => _error = describeApiError(e, loc));
      }
    } finally {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  Future<void> _openConversation(BuildContext context, Conversation conv) async {
    final me = context.read<AuthProvider>().user!.id;
    final counterpart = conv.participants.firstWhere(
      (id) => id != me,
      orElse: () => me,
    );
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ChatScreen(
        jobId: conv.jobId,
        conversationId: conv.id,
        withUserId: counterpart,
      ),
    ));
    // Opening the conversation zeroed its unread server-side (GET-marks-read);
    // reload so both the per-tile count and the nav badge reflect that.
    if (context.mounted) {
      context.read<ChatUnreadProvider>().refresh();
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.inboxTitle)),
      body: _buildBody(context, t),
    );
  }

  Widget _buildBody(BuildContext context, AppLocalizations t) {
    // Skeleton only when there is nothing to show yet — a refresh over an
    // already-populated inbox keeps the tiles in place.
    if (_loading && (_conversations?.isEmpty ?? true)) {
      return const SkeletonList(itemCount: 6, itemHeight: 72);
    }
    if (_error != null) {
      return EmptyState(
        icon: Icons.error_outline,
        title: t.commonError,
        body: _error,
        actionLabel: t.commonRetry,
        onAction: _load,
      );
    }
    final convs = _conversations ?? [];
    if (convs.isEmpty) {
      return EmptyState(
        icon: Icons.chat_bubble_outline,
        title: t.inboxEmptyTitle,
        body: t.inboxEmptyBody,
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        itemCount: convs.length,
        itemBuilder: (_, i) => _ConversationTile(
          conversation: convs[i],
          onTap: () => _openConversation(context, convs[i]),
          jobPrefix: t.inboxJobPrefix,
        ),
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.onTap,
    required this.jobPrefix,
  });

  final Conversation conversation;
  final VoidCallback onTap;
  final String jobPrefix;

  /// Format an ISO-8601 timestamp to a relative display string, reusing the
  /// same localized keys as NotificationsScreen._relativeTime for
  /// consistency. Falls back to empty string on parse error.
  String _relativeTime(String? iso, AppLocalizations loc) {
    if (iso == null || iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);
      if (diff.inMinutes < 1) return loc.notificationsTimeNow;
      if (diff.inHours < 1) return loc.notificationsTimeMinutes(diff.inMinutes);
      if (diff.inDays < 1) return loc.notificationsTimeHours(diff.inHours);
      if (diff.inDays < 7) return loc.notificationsTimeDays(diff.inDays);
      return '${dt.day}/${dt.month}';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final conv = conversation;
    final title = conv.jobTitle ?? '$jobPrefix #${conv.jobId}';
    final preview = conv.lastMessage?.text ?? '';
    final time = _relativeTime(conv.lastMessageAt, loc);
    final unread = conv.unreadCount;

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: t.surface,
        child: Icon(Icons.chat_bubble_outline, color: t.primary, size: 20),
      ),
      title: Text(title,
          style: theme.textTheme.titleSmall
              ?.copyWith(fontWeight: unread > 0 ? FontWeight.w700 : null),
          maxLines: 1,
          overflow: TextOverflow.ellipsis),
      subtitle: preview.isEmpty
          ? null
          : Text(preview,
              style: theme.textTheme.bodySmall?.copyWith(
                color: unread > 0 ? t.textPrimary : t.textSecondary,
                fontWeight: unread > 0 ? FontWeight.w600 : null,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
      trailing: (time.isEmpty && unread == 0)
          ? null
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (time.isNotEmpty)
                  Text(time,
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: t.textMuted)),
                if (unread > 0) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                    constraints: const BoxConstraints(minWidth: 20),
                    decoration: BoxDecoration(
                      color: t.primary,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Text(
                      unread > 99 ? '99+' : '$unread',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ],
            ),
      onTap: onTap,
    );
  }
}
