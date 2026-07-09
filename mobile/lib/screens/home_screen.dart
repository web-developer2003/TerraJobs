// mobile/lib/screens/home_screen.dart
import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/lifecycle.dart';
import '../core/realtime.dart';
import '../l10n/gen/app_localizations.dart';
import '../models/job.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_unread_provider.dart';
import '../providers/jobs_provider.dart';
import '../providers/notifications_provider.dart';
import '../ui/components/empty_state.dart';
import '../ui/components/permission_hint_banner.dart';
import '../ui/components/skeleton.dart';
import '../ui/motion.dart';
import '../ui/tokens.dart';
import '../widgets/job_card.dart';
import '../widgets/notification_bell.dart';
import 'inbox_screen.dart';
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
    final t = AppLocalizations.of(context);
    final user = context.watch<AuthProvider>().user!;
    final isWorker = user.isWorker;
    final notifications = context.watch<NotificationsProvider>();
    final chatUnread = context.watch<ChatUnreadProvider>().unread;

    // Chat-tab icon with an unread count badge (Task C16).
    Widget chatIcon(IconData icon) => Badge.count(
          count: chatUnread,
          isLabelVisible: chatUnread > 0,
          child: Icon(icon),
        );

    // ── Tab pages ────────────────────────────────────────────────────────
    final pages = <Widget>[
      if (isWorker) ...[
        const _FeedTab(),          // 0 – Ish topish
        _WorkerActiveTab(onGoToFeed: () => setState(() => _index = 0)),  // 1 – Faol (worker's own active job)
        const InboxScreen(),       // 2 – Chat
        const WalletScreen(),      // 3 – Hamyon
        const ProfileScreen(),     // 4 – Profil
      ] else ...[
        const _PostedJobsTab(),    // 0 – E'lonlarim (posted + offer-pending)
        const _HirerActiveTab(),   // 1 – Faol (attached/in-progress/proof_uploaded)
        const InboxScreen(),       // 2 – Chat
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
          icon: chatIcon(Icons.chat_bubble_outline),
          selectedIcon: chatIcon(Icons.chat_bubble),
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
          icon: chatIcon(Icons.chat_bubble_outline),
          selectedIcon: chatIcon(Icons.chat_bubble),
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
      body: Column(
        children: [
          if (notifications.pushPermissionDenied && !notifications.hintDismissed)
            PermissionHintBanner(
              title: t.notificationsPermissionDeniedTitle,
              body: t.notificationsPermissionDeniedBody,
              dismissLabel: t.notificationsPermissionDeniedDismiss,
              onDismiss: notifications.dismissPermissionHint,
            ),
          Expanded(child: IndexedStack(index: safeIndex, children: pages)),
        ],
      ),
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
    //
    // Clamp text scaling for the nav only: labels are short by design (see
    // ARB nav* values), but OS-level "larger text" accessibility settings
    // can still push them past one line and wrap the pill. Capping at 1.1x
    // keeps the row legible without letting it reflow. This does NOT affect
    // text scaling anywhere else in the app.
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.1,
          child: NavigationBar(
            selectedIndex: selectedIndex,
            onDestinationSelected: onDestinationSelected,
            destinations: destinations,
          ),
        ),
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
  bool _entered = false;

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
      setState(() => _entered = true);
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
        child: _FeedTabBody(
          loading: jobs.feedLoading,
          error: jobs.feedError,
          feed: jobs.feed,
          entered: _entered,
          onRetry: () => jobs.loadFeed(),
        ),
      ),
    );
  }
}

class _FeedTabBody extends StatelessWidget {
  const _FeedTabBody({
    this.loading = false,
    this.error,
    this.feed = const [],
    this.entered = true,
    this.onRetry,
  });

  final bool loading;
  final String? error;
  final List<Job> feed;
  final bool entered;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    if (loading && feed.isEmpty) {
      return const SkeletonList(itemCount: 5, itemHeight: 100);
    }
    if (error != null && feed.isEmpty) {
      return _ErrorBody(
          message: error!, onRetry: onRetry, retryLabel: t.feedErrorAction);
    }
    if (feed.isEmpty) {
      return EmptyState(
        icon: Icons.inbox_outlined,
        title: t.feedEmptyTitle,
        body: t.feedEmptyBody,
        actionLabel: t.feedEmptyAction,
        onAction: onRetry,
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: feed.length,
      itemBuilder: (ctx, i) => _StaggeredItem(
        index: i,
        entered: entered,
        child: JobCard(job: feed[i], onTap: () => _open(ctx, feed[i].id)),
      ),
    );
  }
}

/// @visibleForTesting factory — lets tests instantiate the body without the
/// full subscription stack that wraps it inside _FeedTabState.
@visibleForTesting
// ignore: non_constant_identifier_names
Widget FeedTabBodyForTest({
  bool loading = false,
  String? error,
  List<Job> feed = const [],
  bool entered = true,
  VoidCallback? onRetry,
}) =>
    _FeedTabBody(
        loading: loading,
        error: error,
        feed: feed,
        entered: entered,
        onRetry: onRetry);

// ── Worker: my active job ─────────────────────────────────────────────────────
class _WorkerActiveTab extends StatefulWidget {
  const _WorkerActiveTab({this.onGoToFeed});
  final VoidCallback? onGoToFeed;
  @override
  State<_WorkerActiveTab> createState() => _WorkerActiveTabState();
}

class _WorkerActiveTabState extends State<_WorkerActiveTab> {
  StreamSubscription<RealtimeEvent>? _rtSub;
  StreamSubscription<void>? _resumeSub;
  bool _entered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<JobsProvider>().loadMyJobsActive('worker');
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) {
          context.read<JobsProvider>().loadMyJobsActive('worker');
        }
      });
      _resumeSub = context.read<AppLifecycleManager>().resumed.listen((_) {
        if (mounted) context.read<JobsProvider>().loadMyJobsActive('worker');
      });
      setState(() => _entered = true);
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
        onRefresh: () => jobs.loadMyJobsActive('worker'),
        child: _ActiveTabBody(
          loading: jobs.myActiveJobsLoading,
          error: jobs.myActiveJobsError,
          activeJobs: jobs.myActiveJobs,
          entered: _entered,
          onRetry: () => jobs.loadMyJobsActive('worker'),
          onGoToFeed: widget.onGoToFeed,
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
  bool _entered = false;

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
      setState(() => _entered = true);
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
        child: _MyJobsTabBody(
          loading: jobs.myJobsLoading,
          error: jobs.myJobsError,
          myJobs: jobs.myJobs,
          role: 'hirer',
          entered: _entered,
          onRetry: () => jobs.loadMyJobs('hirer'),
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
  bool _entered = false;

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
      setState(() => _entered = true);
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
        child: _ActiveTabBody(
          loading: jobs.myActiveJobsLoading,
          error: jobs.myActiveJobsError,
          activeJobs: jobs.myActiveJobs,
          isHirer: true,
          entered: _entered,
          onRetry: () => jobs.loadMyJobsActive('hirer'),
          hasFab: false,
        ),
      ),
    );
  }
}

// ── Shared body widgets ──────────────────────────────────────────────────────

/// Body for _PostedJobsTab (hirer) and also used by MyJobsTabBodyForTest.
class _MyJobsTabBody extends StatelessWidget {
  const _MyJobsTabBody({
    required this.loading,
    required this.myJobs,
    required this.role,
    this.error,
    this.entered = true,
    this.onRetry,
  });

  final bool loading;
  final String? error;
  final List<Job> myJobs;
  final String role;
  final bool entered;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final isHirer = role == 'hirer';
    final listPadding = EdgeInsets.only(
      left: 16,
      right: 16,
      top: 16,
      bottom: isHirer ? 88 + MediaQuery.of(context).padding.bottom : 16,
    );

    if (loading && myJobs.isEmpty) {
      return const SkeletonList(itemCount: 5, itemHeight: 100);
    }
    if (error != null && myJobs.isEmpty) {
      return _ErrorBody(
          message: error!,
          onRetry: onRetry,
          retryLabel: t.myJobsErrorAction);
    }
    if (myJobs.isEmpty) {
      return EmptyState(
        icon: isHirer ? Icons.post_add_outlined : Icons.work_off_outlined,
        title: isHirer ? t.myJobsEmptyHirerTitle : t.myJobsEmptyWorkerTitle,
        body: isHirer ? t.myJobsEmptyHirerBody : t.myJobsEmptyWorkerBody,
        // Hirer uses FAB to post — no in-state CTA button.
        actionLabel: isHirer ? null : t.navWorkerFeed,
        onAction: isHirer ? null : () {},
      );
    }
    return ListView.builder(
      padding: listPadding,
      itemCount: myJobs.length,
      itemBuilder: (ctx, i) => _StaggeredItem(
        index: i,
        entered: entered,
        child: JobCard(
            job: myJobs[i], onTap: () => _open(ctx, myJobs[i].id)),
      ),
    );
  }
}

/// @visibleForTesting factory for the posted/myJobs tab body.
@visibleForTesting
// ignore: non_constant_identifier_names
Widget MyJobsTabBodyForTest({
  bool loading = false,
  String? error,
  List<Job> myJobs = const [],
  String role = 'worker',
  bool entered = true,
  VoidCallback? onRetry,
}) =>
    _MyJobsTabBody(
        loading: loading,
        error: error,
        myJobs: myJobs,
        role: role,
        entered: entered,
        onRetry: onRetry);

/// Body for _WorkerActiveTab and _HirerActiveTab.
class _ActiveTabBody extends StatelessWidget {
  const _ActiveTabBody({
    required this.loading,
    required this.activeJobs,
    this.error,
    this.isHirer = false,
    this.entered = true,
    this.onRetry,
    this.onGoToFeed,
    this.hasFab = false,
  });

  final bool loading;
  final String? error;
  final List<Job> activeJobs;
  final bool isHirer;
  final bool entered;
  final VoidCallback? onRetry;
  final VoidCallback? onGoToFeed;
  final bool hasFab;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final listPadding = EdgeInsets.only(
      left: 16,
      right: 16,
      top: 16,
      bottom: hasFab ? 88 + MediaQuery.of(context).padding.bottom : 16,
    );

    if (loading && activeJobs.isEmpty) {
      return const SkeletonList(itemCount: 5, itemHeight: 100);
    }
    if (error != null && activeJobs.isEmpty) {
      return _ErrorBody(
          message: error!,
          onRetry: onRetry,
          retryLabel: t.activeErrorAction);
    }
    if (activeJobs.isEmpty) {
      return EmptyState(
        icon: Icons.work_off_outlined,
        title: t.activeEmptyTitle,
        body: t.activeEmptyBody,
        actionLabel: isHirer ? null : t.navWorkerFeed,
        onAction: isHirer ? null : onGoToFeed,
      );
    }
    return ListView.builder(
      padding: listPadding,
      itemCount: activeJobs.length,
      itemBuilder: (ctx, i) => _StaggeredItem(
        index: i,
        entered: entered,
        child: JobCard(
            job: activeJobs[i],
            onTap: () => _open(ctx, activeJobs[i].id)),
      ),
    );
  }
}

/// @visibleForTesting factory for the active tab body (worker and hirer).
@visibleForTesting
// ignore: non_constant_identifier_names
Widget ActiveTabBodyForTest({
  bool loading = false,
  String? error,
  List<Job> activeJobs = const [],
  bool isHirer = false,
  bool entered = true,
  VoidCallback? onRetry,
  VoidCallback? onGoToFeed,
  bool hasFab = false,
}) =>
    _ActiveTabBody(
        loading: loading,
        error: error,
        activeJobs: activeJobs,
        isHirer: isHirer,
        entered: entered,
        onRetry: onRetry,
        onGoToFeed: onGoToFeed,
        hasFab: hasFab);

// ── Shared helpers ───────────────────────────────────────────────────────────

void _open(BuildContext context, int jobId) {
  Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => JobDetailScreen(jobId: jobId)));
}

/// First-page staggered entrance: transform+opacity only (spec §2.4).
/// Items beyond index 8 start at full opacity to avoid animating resumed scroll.
class _StaggeredItem extends StatefulWidget {
  const _StaggeredItem({
    required this.index,
    required this.entered,
    required this.child,
  });
  final int index;
  final bool entered;
  final Widget child;

  @override
  State<_StaggeredItem> createState() => _StaggeredItemState();
}

class _StaggeredItemState extends State<_StaggeredItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;
  static const int _maxStagger = 8;

  @override
  void initState() {
    super.initState();
    final skip = widget.index > _maxStagger;
    _ctrl = AnimationController(
      vsync: this,
      duration: AppMotion.slow,
      value: skip ? 1.0 : 0.0,
    );
    _opacity = CurvedAnimation(parent: _ctrl, curve: AppMotion.curve);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.04),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: AppMotion.curve));

    if (!skip && widget.entered) _scheduleForward();
  }

  @override
  void didUpdateWidget(_StaggeredItem old) {
    super.didUpdateWidget(old);
    if (!old.entered && widget.entered && widget.index <= _maxStagger) {
      _scheduleForward();
    }
  }

  void _scheduleForward() {
    Future.delayed(Duration(milliseconds: widget.index * 40), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _opacity,
        child: SlideTransition(position: _slide, child: widget.child),
      );
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody(
      {required this.message,
      required this.retryLabel,
      this.onRetry});
  final String message;
  final String retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    return ListView(children: [
      const SizedBox(height: 80),
      Icon(Icons.cloud_off_outlined, size: 48, color: t.textMuted),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Text(message,
            textAlign: TextAlign.center,
            style: TextStyle(color: t.textSecondary, fontSize: 13)),
      ),
      const SizedBox(height: 16),
      Center(
        child: FilledButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: Text(retryLabel),
        ),
      ),
    ]);
  }
}
