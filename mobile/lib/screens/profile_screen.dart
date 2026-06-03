import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/l10n.dart';
import '../providers/auth_provider.dart';
import '../providers/notifications_provider.dart';
import 'settings_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user!;
    final w = user.workerProfile;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.t(context, 'profile')),
        actions: [
          IconButton(
            tooltip: L10n.t(context, 'settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const SettingsScreen(),
            )),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // --- Header card ---------------------------------------
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [scheme.primary, scheme.primary.withValues(alpha: 0.7)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(children: [
              CircleAvatar(
                radius: 40,
                backgroundColor: scheme.onPrimary,
                child: Text(
                  (user.firstName.isNotEmpty ? user.firstName[0] : '?')
                      .toUpperCase(),
                  style: TextStyle(fontSize: 32, color: scheme.primary),
                ),
              ),
              const SizedBox(height: 12),
              Text(user.firstName.isNotEmpty ? user.firstName : user.phone,
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: scheme.onPrimary)),
              const SizedBox(height: 4),
              Text(user.phone,
                  style: TextStyle(
                      color: scheme.onPrimary.withValues(alpha: 0.8))),
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.onPrimary.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  user.isWorker
                      ? L10n.t(context, 'worker')
                      : L10n.t(context, 'hirer'),
                  style: TextStyle(
                      color: scheme.onPrimary, fontWeight: FontWeight.w600),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 20),

          if (w != null) ...[
            if (w.isMyidVerified) ...[
              Card(
                child: ListTile(
                  leading: const Icon(Icons.verified, color: Colors.green),
                  title: Text(L10n.t(context, 'identity_verified')),
                ),
              ),
              const SizedBox(height: 8),
            ],
            _RateTile(currentRate: w.dailyRate),
            Card(
              child: ListTile(
                leading: const Icon(Icons.star_outline),
                title: Text(
                    '${L10n.t(context, 'rating')}: ${w.ratingAvg.toStringAsFixed(1)} (${w.ratingCount})'),
                subtitle:
                    Text('${w.jobsCompleted} ${L10n.t(context, 'jobs_completed')}'),
              ),
            ),
          ],

          const SizedBox(height: 12),
          // --- Settings shortcut -------------------------------
          Card(
            child: ListTile(
              leading: const Icon(Icons.settings_outlined),
              title: Text(L10n.t(context, 'settings')),
              subtitle: Text(
                  '${L10n.t(context, 'language')} · ${L10n.t(context, 'appearance')}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const SettingsScreen(),
              )),
            ),
          ),

          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () {
              final notifications = context.read<NotificationsProvider>();
              notifications.disconnectRealtime();
              notifications.stopPolling();
              auth.logout();
            },
            icon: const Icon(Icons.logout),
            label: Text(L10n.t(context, 'log_out')),
          ),
        ],
      ),
    );
  }
}

class _RateTile extends StatelessWidget {
  const _RateTile({required this.currentRate});
  final double currentRate;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.payments_outlined),
        title: Text(
            '${L10n.t(context, 'daily_rate')}: ${formatSom(currentRate)}'),
        trailing: const Icon(Icons.edit_outlined),
        onTap: () async {
          final controller =
              TextEditingController(text: currentRate.toStringAsFixed(0));
          final value = await showDialog<double>(
            context: context,
            builder: (_) => AlertDialog(
              title: const Text('Set daily rate'),
              content: TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: "Rate per day (so'm)"),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(
                        context, double.tryParse(controller.text)),
                    child: const Text('Save')),
              ],
            ),
          );
          if (value != null && context.mounted) {
            await context
                .read<AuthProvider>()
                .updateWorkerProfile({'daily_rate': value});
          }
        },
      ),
    );
  }
}
