import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/notification.dart';
import '../providers/notifications_provider.dart';
import 'job_detail_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<NotificationsProvider>().loadList();
    });
  }

  Future<void> _open(AppNotification n) async {
    final provider = context.read<NotificationsProvider>();
    if (!n.isRead) await provider.markRead(n.id);
    final jobId = n.jobId;
    if (jobId != null && mounted) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => JobDetailScreen(jobId: jobId),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<NotificationsProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed:
                p.items.any((n) => !n.isRead) ? p.markAllRead : null,
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => p.loadList(),
        child: p.loading && p.items.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : p.items.isEmpty
                ? ListView(children: const [
                    SizedBox(height: 120),
                    Icon(Icons.notifications_off_outlined,
                        size: 64, color: Colors.grey),
                    SizedBox(height: 8),
                    Center(child: Text('Nothing here yet.')),
                  ])
                : ListView.separated(
                    itemCount: p.items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final n = p.items[i];
                      return ListTile(
                        leading: Icon(
                          _iconFor(n.kind),
                          color: n.isRead ? Colors.grey : Colors.blue,
                        ),
                        title: Text(
                          n.title,
                          style: TextStyle(
                            fontWeight:
                                n.isRead ? FontWeight.normal : FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(n.body),
                        trailing: Text(
                          _formatTime(n.createdAt),
                          style: const TextStyle(
                              fontSize: 11, color: Colors.black54),
                        ),
                        onTap: () => _open(n),
                      );
                    },
                  ),
      ),
    );
  }

  IconData _iconFor(String kind) {
    switch (kind) {
      case 'offer':
        return Icons.handshake_outlined;
      case 'offer_accepted':
        return Icons.check_circle_outline;
      case 'offer_declined':
        return Icons.cancel_outlined;
      case 'application':
        return Icons.person_add_outlined;
      case 'attached':
        return Icons.work_outline;
      case 'day_confirmed':
        return Icons.task_alt_outlined;
      case 'chat':
        return Icons.chat_bubble_outline;
      default:
        return Icons.notifications_outlined;
    }
  }

  String _formatTime(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inHours < 1) return '${diff.inMinutes}m';
    if (diff.inDays < 1) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return '${t.day}/${t.month}';
  }
}
