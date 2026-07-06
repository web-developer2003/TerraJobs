// mobile/lib/screens/home_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/lifecycle.dart';
import '../core/realtime.dart';
import '../l10n/gen/app_localizations.dart';
import '../providers/auth_provider.dart';
import '../providers/jobs_provider.dart';
import '../providers/notifications_provider.dart';
import '../ui/tokens.dart';
import '../widgets/job_card.dart';
import '../widgets/notification_bell.dart';
import 'job_detail_screen.dart';
import 'post_job_screen.dart';
import 'profile_screen.dart';
import 'wallet_screen.dart';

// Task 4 will replace this placeholder with InboxScreen.
// ignore: prefer_const_constructors_in_immutables
class _ChatPlaceholder extends StatelessWidget {
  const _ChatPlaceholder();
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final user = context.watch<AuthProvider>().user!;
    final isWorker = user.isWorker;

    // ── Tab pages ────────────────────────────────────────────────────────
    final pages = <Widget>[
      if (isWorker) ...[
        const _FeedTab(),          // 0 – Ish topish
        const _WorkerActiveTab(),  // 1 – Faol (worker's own active job)
        const _ChatPlaceholder(),  // 2 – Chat (Task 4)
        const WalletScreen(),      // 3 – Hamyon
        const ProfileScreen(),     // 4 – Profil
      ] else ...[
        const _PostedJobsTab(),    // 0 – E'lonlarim (posted + offer-pending)
        const _HirerActiveTab(),   // 1 – Faol (attached/in-progress/proof_uploaded)
        const _ChatPlaceholder(),  // 2 – Chat (Task 4)
        const ProfileScreen(),     // 3 – Profil
      ],
    ];

    // ── Navigation destinations ──────────────────────────────────────────
    final destinations = <NavigationDestination>[
      if (isWorker) ...[
        NavigationDestination(
          icon: const Icon(Icons.search_outlined),
          selectedIcon: const Icon(Icons.search),
          label: t.navWorkerFeed,
        ),
        NavigationDestination(
          icon: const Icon(Icons.work_outline),
          selectedIcon: const Icon(Icons.work),
          label: t.navWorkerActive,
        ),
        NavigationDestination(
          icon: const Icon(Icons.chat_bubble_outline),
          selectedIcon: const Icon(Icons.chat_bubble),
          label: t.navChat,
        ),
        NavigationDestination(
          icon: const Icon(Icons.account_balance_wallet_outlined),
          selectedIcon: const Icon(Icons.account_balance_wallet),
          label: t.navWallet,
        ),
        NavigationDestination(
          icon: const Icon(Icons.person_outline),
          selectedIcon: const Icon(Icons.person),
          label: t.navProfile,
        ),
      ] else ...[
        NavigationDestination(
          icon: const Icon(Icons.list_alt_outlined),
          selectedIcon: const Icon(Icons.list_alt),
          label: t.navHirerPostings,
        ),
        NavigationDestination(
          icon: const Icon(Icons.work_outline),
          selectedIcon: const Icon(Icons.work),
          label: t.navHirerActive,
        ),
        NavigationDestination(
          icon: const Icon(Icons.chat_bubble_outline),
          selectedIcon: const Icon(Icons.chat_bubble),
          label: t.navChat,
        ),
        NavigationDestination(
          icon: const Icon(Icons.person_outline),
          selectedIcon: const Icon(Icons.person),
          label: t.navProfile,
        ),
      ],
    ];

    // Keep index in range when role changes the tab count.
    final safeIndex = _index.clamp(0, pages.length - 1);

    return Scaffold(
      body: IndexedStack(index: safeIndex, children: pages),
      // FAB: hirer only, on tab 0 only
      floatingActionButton: (!isWorker && safeIndex == 0)
          ? FloatingActionButton.extended(
              onPressed: () async {
                final jobs = context.read<JobsProvider>();
                await Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const PostJobScreen()));
                if (mounted) jobs.loadMyJobs('hirer');
              },
              icon: const Icon(Icons.add),
              label: Text(t.navPostJob),
            )
          : null,
      // FAB clearance: ensure the nav bar doesn't overlap the FAB.
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: _GlassPillNav(
        selectedIndex: safeIndex,
        destinations: destinations,
        onDestinationSelected: (i) => setState(() => _index = i),
      ),
    );
  }
}

// ── Glass-pill NavigationBar ─────────────────────────────────────────────────
//
// blur: true (static hero surface — within perf budget, spec §2.5).
// Wraps the stock NavigationBar inside a BackdropFilter.
class _GlassPillNav extends StatelessWidget {
  const _GlassPillNav({
    required this.selectedIndex,
    required this.destinations,
    required this.onDestinationSelected,
  });

  final int selectedIndex;
  final List<NavigationDestination> destinations;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    // NavigationBar background is already driven by tokens via navigationBarTheme
    // in AppTheme (surfaceStrong). The BackdropFilter adds the blur on top.
    return ClipRect(
      child: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: onDestinationSelected,
        destinations: destinations,
      ),
    );
  }
}

// ── Worker: job feed (open jobs) ─────────────────────────────────────────────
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
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) context.read<JobsProvider>().loadFeed();
      });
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
    final t = AppLocalizations.of(context);
    final jobs = context.watch<JobsProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(t.navWorkerFeed),
        actions: const [NotificationBell()],
      ),
      body: RefreshIndicator(
        onRefresh: () => jobs.loadFeed(),
        child: jobs.feedLoading
            ? const Center(child: CircularProgressIndicator())
            : jobs.feed.isEmpty
                ? _Empty(text: t.commonLoading)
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

// ── Worker: my active job ─────────────────────────────────────────────────────
class _WorkerActiveTab extends StatefulWidget {
  const _WorkerActiveTab();
  @override
  State<_WorkerActiveTab> createState() => _WorkerActiveTabState();
}

class _WorkerActiveTabState extends State<_WorkerActiveTab> {
  StreamSubscription<RealtimeEvent>? _rtSub;
  StreamSubscription<void>? _resumeSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<JobsProvider>().loadMyJobs('worker');
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) {
          context.read<JobsProvider>().loadMyJobs('worker');
        }
      });
      _resumeSub = context.read<AppLifecycleManager>().resumed.listen((_) {
        if (mounted) context.read<JobsProvider>().loadMyJobs('worker');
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
    final t = AppLocalizations.of(context);
    final jobs = context.watch<JobsProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(t.navWorkerActive),
        actions: const [NotificationBell()],
      ),
      body: RefreshIndicator(
        onRefresh: () => jobs.loadMyJobs('worker'),
        child: jobs.myJobsLoading && jobs.myJobs.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : jobs.myJobs.isEmpty
                ? _Empty(text: t.commonLoading)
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

// ── Hirer: posted / offer-pending jobs ──────────────────────────────────────
class _PostedJobsTab extends StatefulWidget {
  const _PostedJobsTab();
  @override
  State<_PostedJobsTab> createState() => _PostedJobsTabState();
}

class _PostedJobsTabState extends State<_PostedJobsTab> {
  StreamSubscription<RealtimeEvent>? _rtSub;
  StreamSubscription<void>? _resumeSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<JobsProvider>().loadMyJobs('hirer');
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) {
          context.read<JobsProvider>().loadMyJobs('hirer');
        }
      });
      _resumeSub = context.read<AppLifecycleManager>().resumed.listen((_) {
        if (mounted) context.read<JobsProvider>().loadMyJobs('hirer');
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
    final t = AppLocalizations.of(context);
    final jobs = context.watch<JobsProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(t.navHirerPostings),
        actions: const [NotificationBell()],
      ),
      body: RefreshIndicator(
        onRefresh: () => jobs.loadMyJobs('hirer'),
        child: jobs.myJobsLoading && jobs.myJobs.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : jobs.myJobs.isEmpty
                ? _Empty(text: t.commonLoading)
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

// ── Hirer: active (attached / in-progress / proof_uploaded) ─────────────────
class _HirerActiveTab extends StatefulWidget {
  const _HirerActiveTab();
  @override
  State<_HirerActiveTab> createState() => _HirerActiveTabState();
}

class _HirerActiveTabState extends State<_HirerActiveTab> {
  StreamSubscription<RealtimeEvent>? _rtSub;
  StreamSubscription<void>? _resumeSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<JobsProvider>().loadMyJobsActive('hirer');
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) {
          context.read<JobsProvider>().loadMyJobsActive('hirer');
        }
      });
      _resumeSub = context.read<AppLifecycleManager>().resumed.listen((_) {
        if (mounted) context.read<JobsProvider>().loadMyJobsActive('hirer');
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
    final t = AppLocalizations.of(context);
    final jobs = context.watch<JobsProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(t.navHirerActive),
        actions: const [NotificationBell()],
      ),
      body: RefreshIndicator(
        onRefresh: () => jobs.loadMyJobsActive('hirer'),
        child: jobs.myJobsLoading && jobs.myJobs.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : jobs.myJobs.isEmpty
                ? _Empty(text: t.commonLoading)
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
              size: 64, color: AppTokens.of(context).textMuted),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center,
              style: TextStyle(color: AppTokens.of(context).textSecondary)),
        ],
      );
}
