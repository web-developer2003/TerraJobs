// mobile/lib/screens/notifications_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/gen/app_localizations.dart';
import '../models/notification.dart';
import '../providers/notifications_provider.dart';
import '../ui/components/app_banner.dart';
import '../ui/components/empty_state.dart';
import '../ui/components/skeleton.dart';
import '../ui/tokens.dart';
import 'job_detail_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<NotificationsProvider>().loadList();
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  /// Trigger the next page once the user scrolls within ~200px of the bottom.
  /// The provider guards against overlapping/spent requests (Task C15).
  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 200) {
      final p = context.read<NotificationsProvider>();
      if (!p.loadingMore && p.hasMore) p.loadMore();
    }
  }

  /// Marks [n] read (if needed) then opens its job. A markRead failure is
  /// caught and surfaced via a banner — it must NEVER block the navigation
  /// below, since the notification is still a valid deep link even if the
  /// read-receipt write failed.
  Future<void> _open(AppNotification n) async {
    final t = AppLocalizations.of(context);
    final provider = context.read<NotificationsProvider>();
    if (!n.isRead) {
      try {
        await provider.markRead(n.id);
      } catch (e) {
        if (mounted) {
          AppBanners.show(title: t.notificationsError, body: e.toString());
        }
      }
    }
    final jobId = n.jobId;
    if (jobId != null && mounted) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => JobDetailScreen(jobId: jobId),
      ));
    }
  }

  Future<void> _markAllRead() async {
    final t = AppLocalizations.of(context);
    try {
      await context.read<NotificationsProvider>().markAllRead();
    } catch (e) {
      if (mounted) {
        AppBanners.show(title: t.notificationsError, body: e.toString());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final p = context.watch<NotificationsProvider>();
    final tok = AppTokens.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(t.notificationsTitle),
        actions: [
          if (p.items.any((n) => !n.isRead))
            TextButton(
              onPressed: _markAllRead,
              child: Text(t.notificationsMarkAllRead,
                  style: TextStyle(color: tok.primary)),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => p.loadList(),
        child: p.loading && p.items.isEmpty
            ? const SkeletonList(itemCount: 6, itemHeight: 72)
            : p.items.isEmpty
                ? EmptyState(
                    icon: Icons.notifications_off_outlined,
                    title: t.notificationsEmpty,
                    body: t.notificationsEmptyBody,
                  )
                : ListView.separated(
                    controller: _scrollController,
                    itemCount: p.items.length + (p.loadingMore ? 1 : 0),
                    separatorBuilder: (_, __) =>
                        Divider(height: 1, color: tok.border),
                    itemBuilder: (_, i) {
                      if (i >= p.items.length) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        );
                      }
                      final n = p.items[i];
                      return _NotificationTile(
                        n: n,
                        onTap: () => _open(n),
                      );
                    },
                  ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.n, required this.onTap});
  final AppNotification n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tok = AppTokens.of(context);
    final theme = Theme.of(context);
    final iconColor = _iconColor(n.kind, tok);
    final t = AppLocalizations.of(context);

    return InkWell(
      onTap: onTap,
      child: Container(
        // Unread items get a subtle surface tint — translucent fill, no blur.
        color: n.isRead ? Colors.transparent : tok.primary.withValues(alpha: 0.05),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Icon with token color.
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(_iconFor(n.kind), size: 20, color: iconColor),
            ),
            // Unread dot overlay, painted over the icon's top-right corner.
            if (!n.isRead)
              Transform.translate(
                offset: const Offset(-12, -2),
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: tok.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: tok.pageBackground, width: 1.5),
                  ),
                ),
              )
            else
              const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                      child: Text(
                        n.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight:
                              n.isRead ? FontWeight.w500 : FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _relativeTime(n.createdAt, t),
                      style: theme.textTheme.labelSmall,
                    ),
                  ]),
                  if (n.body.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      n.body,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: tok.textSecondary),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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

  IconData _iconFor(String kind) => switch (kind) {
        'offer' => Icons.handshake_outlined,
        'offer_accepted' => Icons.check_circle_outline_rounded,
        'offer_declined' => Icons.cancel_outlined,
        'application' => Icons.person_add_alt_1_outlined,
        'attached' => Icons.work_outline_rounded,
        'day_confirmed' => Icons.task_alt_outlined,
        'chat' => Icons.chat_bubble_outline_rounded,
        _ => Icons.notifications_outlined,
      };

  Color _iconColor(String kind, AppTokens tok) => switch (kind) {
        'offer' || 'offer_accepted' || 'attached' => tok.primary,
        'offer_declined' => tok.danger,
        'application' => tok.accent,
        'day_confirmed' => tok.success,
        'chat' => tok.info,
        _ => tok.textSecondary,
      };

  String _relativeTime(DateTime t, AppLocalizations l) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return l.notificationsTimeNow;
    if (diff.inHours < 1) return l.notificationsTimeMinutes(diff.inMinutes);
    if (diff.inDays < 1) return l.notificationsTimeHours(diff.inHours);
    if (diff.inDays < 7) return l.notificationsTimeDays(diff.inDays);
    return '${t.day}/${t.month}';
  }
}
