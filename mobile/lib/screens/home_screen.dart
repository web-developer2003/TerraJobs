import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/lifecycle.dart';
import '../core/realtime.dart';
import '../providers/auth_provider.dart';
import '../providers/jobs_provider.dart';
import '../providers/notifications_provider.dart';
import '../widgets/job_card.dart';
import '../widgets/notification_bell.dart';
import 'job_detail_screen.dart';
import 'post_job_screen.dart';
import 'profile_screen.dart';
import 'wallet_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user!;
    final isWorker = user.isWorker;

    final pages = <Widget>[
      isWorker ? const _FeedTab() : const _MyJobsTab(role: 'hirer'),
      isWorker ? const _MyJobsTab(role: 'worker') : const _MyJobsTab(role: 'hirer'),
      if (isWorker) const WalletScreen(),
      const ProfileScreen(),
    ];

    final destinations = <NavigationDestination>[
      NavigationDestination(
          icon: const Icon(Icons.search),
          label: isWorker ? 'Find work' : 'My jobs'),
      const NavigationDestination(
          icon: Icon(Icons.work_outline), label: 'Active'),
      if (isWorker)
        const NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined), label: 'Wallet'),
      const NavigationDestination(
          icon: Icon(Icons.person_outline), label: 'Profile'),
    ];

    // Keep index in range when role changes the tab count.
    final safeIndex = _index.clamp(0, pages.length - 1);

    return Scaffold(
      body: IndexedStack(index: safeIndex, children: pages),
      floatingActionButton: (!isWorker && safeIndex == 0)
          ? FloatingActionButton.extended(
              onPressed: () async {
                final jobs = context.read<JobsProvider>();
                await Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const PostJobScreen()));
                if (mounted) {
                  jobs.loadMyJobs('hirer');
                }
              },
              icon: const Icon(Icons.add),
              label: const Text('Post a job'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: destinations,
      ),
    );
  }
}

/// Worker feed of open jobs.
class _FeedTab extends StatefulWidget {
  const _FeedTab();
  @override
  State<_FeedTab> createState() => _FeedTabState();
}

class _FeedTabState extends State<_FeedTab> {
  StreamSubscription<RealtimeEvent>? _rtSub;
  StreamSubscription<void>? _resumeSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<JobsProvider>().loadFeed();
      // Live-refresh the open-jobs feed whenever something changes server-side.
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) {
          context.read<JobsProvider>().loadFeed();
        }
      });
      // Data may have gone stale while the app was backgrounded.
      _resumeSub = context.read<AppLifecycleManager>().resumed.listen((_) {
        if (mounted) context.read<JobsProvider>().loadFeed();
      });
    });
  }

  @override
  void dispose() {
    _rtSub?.cancel();
    _resumeSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final jobs = context.watch<JobsProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Find work'),
        actions: const [NotificationBell()],
      ),
      body: RefreshIndicator(
        onRefresh: () => jobs.loadFeed(),
        child: jobs.loading
            ? const Center(child: CircularProgressIndicator())
            : jobs.feed.isEmpty
                ? const _Empty(text: 'No open jobs right now.')
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: jobs.feed.length,
                    itemBuilder: (_, i) => JobCard(
                      job: jobs.feed[i],
                      onTap: () => _open(context, jobs.feed[i].id),
                    ),
                  ),
      ),
    );
  }
}

/// Hirer's posted jobs / worker's active jobs.
class _MyJobsTab extends StatefulWidget {
  const _MyJobsTab({required this.role});
  final String role;
  @override
  State<_MyJobsTab> createState() => _MyJobsTabState();
}

class _MyJobsTabState extends State<_MyJobsTab> {
  StreamSubscription<RealtimeEvent>? _rtSub;
  StreamSubscription<void>? _resumeSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<JobsProvider>().loadMyJobs(widget.role);
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) {
          context.read<JobsProvider>().loadMyJobs(widget.role);
        }
      });
      _resumeSub = context.read<AppLifecycleManager>().resumed.listen((_) {
        if (mounted) context.read<JobsProvider>().loadMyJobs(widget.role);
      });
    });
  }

  @override
  void dispose() {
    _rtSub?.cancel();
    _resumeSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final jobs = context.watch<JobsProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.role == 'hirer' ? 'My jobs' : 'My work'),
        actions: const [NotificationBell()],
      ),
      body: RefreshIndicator(
        onRefresh: () => jobs.loadMyJobs(widget.role),
        child: jobs.myJobsLoading && jobs.myJobs.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : jobs.myJobs.isEmpty
                ? const _Empty(text: 'Nothing here yet.')
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: jobs.myJobs.length,
                    itemBuilder: (_, i) => JobCard(
                      job: jobs.myJobs[i],
                      onTap: () => _open(context, jobs.myJobs[i].id),
                    ),
                  ),
      ),
    );
  }
}

void _open(BuildContext context, int jobId) {
  Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: jobId)));
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => ListView(
        children: [
          const SizedBox(height: 120),
          Icon(Icons.inbox_outlined,
              size: 64, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center),
        ],
      );
}
