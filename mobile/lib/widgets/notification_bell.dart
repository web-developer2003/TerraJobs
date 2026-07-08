import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/gen/app_localizations.dart';
import '../providers/notifications_provider.dart';
import '../screens/notifications_screen.dart';

/// AppBar icon: bell with red badge if there are unread notifications.
/// Tap to open the notifications screen.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    final n = context.watch<NotificationsProvider>();
    final t = AppLocalizations.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          icon: const Icon(Icons.notifications_outlined),
          // Reuses notificationsTitle — same underlying string ("Notifications")
          // as the screen this icon opens.
          tooltip: t.notificationsTitle,
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => const NotificationsScreen(),
          )),
        ),
        if (n.unread > 0)
          Positioned(
            right: 6,
            top: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              child: Text(
                n.unread > 99 ? '99+' : '${n.unread}',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }
}
