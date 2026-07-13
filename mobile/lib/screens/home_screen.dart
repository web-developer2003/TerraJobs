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
import '../widgets/feed_filter_sheet.dart';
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

  // Workers: keep the Offers-tab badge live even before the tab is opened by
  // loading offers on mount and refreshing on realtime notifications / resume.
  StreamSubscription<RealtimeEvent>? _offersRtSub;
  StreamSubscription<void>? _offersResumeSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (context.read<AuthProvider>().user?.isWorker != true) return;
      context.read<JobsProvider>().loadOffers();
      _offersRtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) {
          context.read<JobsProvider>().loadOffers();
        }
      });
      _offersResumeSub =
          context.read<AppLifecycleManager>().resumed.listen((_) {
        if (mounted) context.read<JobsProvider>().loadOffers();
      });
    });
  }

  @override
  void dispose() {
    _offersRtSub?.cancel();
    _offersResumeSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final user = context.watch<AuthProvider>().user!;
    final isWorker = user.isWorker;
    final notifications = context.watch<NotificationsProvider>();
    final chatUnread = context.watch<ChatUnreadProvider>().unread;
    final offersCount = isWorker ? context.watch<JobsProvider>().offersCount : 0;

    // Chat-tab icon with an unread count badge (Task C16).
    Widget chatIcon(IconData icon) => Badge.count(
          count: chatUnread,
          isLabelVisible: chatUnread > 0,
          child: Icon(icon),
        );

    // Offers-tab icon with a pending-offer count badge (Task GM-A2 #2).
    Widget offersIcon(IconData icon) => Badge.count(
          count: offersCount,
          isLabelVisible: offersCount > 0,
          child: Icon(icon),
        );

    // ── Tab pages ────────────────────────────────────────────────────────
    final pages = <Widget>[
      if (isWorker) ...[
        const _FeedTab(),          // 0 – Ish topish
        const _OffersTab(),        // 1 – Takliflar (incoming offers)
        _WorkerActiveTab(onGoToFeed: () => setState(() => _index = 0)),  // 2 – Faol (worker's own active job)
        const InboxScreen(),       // 3 – Chat
        const WalletScreen(),      // 4 – Hamyon
        const ProfileScreen(),     // 5 – Profil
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
          icon: offersIcon(Icons.local_offer_outlined),
          selectedIcon: offersIcon(Icons.local_offer),
          label: t.navOffers,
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
  FeedFilters _filters = FeedFilters.none;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Categories power the filter sheet's chips (same source as post-job).
      context.read<JobsProvider>().loadCategories();
      _reload();
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) _reload();
      });
      _resumeSub = context.read<AppLifecycleManager>().resumed.listen((_) {
        if (mounted) _reload();
      });
      setState(() => _entered = true);
    });
  }

  Future<void> _reload() {
    return context.read<JobsProvider>().loadFeed(
          category: _filters.category?.id,
          minPrice: _filters.minPrice,
          maxPrice: _filters.maxPrice,
          days: _filters.days,
          search: _filters.search,
          ordering: _filters.ordering,
        );
  }

  Future<void> _openFilters() async {
    final jobs = context.read<JobsProvider>();
    final result = await showFeedFilterSheet(
      context,
      categories: jobs.categories,
      initial: _filters,
    );
    if (result == null || !mounted) return;
    setState(() => _filters = result);
    _reload();
  }

  void _clearFilters() {
    setState(() => _filters = FeedFilters.none);
    _reload();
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
        actions: [
          if (_filters.isActive)
            IconButton(
              tooltip: t.filterReset,
              icon: const Icon(Icons.filter_alt_off_outlined),
              onPressed: _clearFilters,
            ),
          IconButton(
            tooltip: t.filterTooltip,
            icon: Badge(
              isLabelVisible: _filters.isActive,
              child: const Icon(Icons.tune),
            ),
            onPressed: _openFilters,
          ),
          const NotificationBell(),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: _FeedTabBody(
          loading: jobs.feedLoading,
          error: jobs.feedError,
          feed: jobs.feed,
          entered: _entered,
          onRetry: _reload,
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
  String? _status; // null = All (default active csv)

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _reload();
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) _reload();
      });
      _resumeSub = context.read<AppLifecycleManager>().resumed.listen((_) {
        if (mounted) _reload();
      });
      setState(() => _entered = true);
    });
  }

  Future<void> _reload() =>
      context.read<JobsProvider>().loadMyJobsActive('worker', status: _status);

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
      body: Column(
        children: [
          _StatusFilterChips(
            selected: _status,
            onSelected: (s) {
              setState(() => _status = s);
              _reload();
            },
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _reload,
              child: _ActiveTabBody(
                loading: jobs.myActiveJobsLoading,
                error: jobs.myActiveJobsError,
                activeJobs: jobs.myActiveJobs,
                entered: _entered,
                onRetry: _reload,
                onGoToFeed: widget.onGoToFeed,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Worker: incoming offers (Task GM-A2 #2) ─────────────────────────────────
class _OffersTab extends StatefulWidget {
  const _OffersTab();
  @override
  State<_OffersTab> createState() => _OffersTabState();
}

class _OffersTabState extends State<_OffersTab> {
  StreamSubscription<RealtimeEvent>? _rtSub;
  StreamSubscription<void>? _resumeSub;
  bool _entered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<JobsProvider>().loadOffers();
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) {
          context.read<JobsProvider>().loadOffers();
        }
      });
      _resumeSub = context.read<AppLifecycleManager>().resumed.listen((_) {
        if (mounted) context.read<JobsProvider>().loadOffers();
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
        title: Text(t.navOffers),
        actions: const [NotificationBell()],
      ),
      body: RefreshIndicator(
        onRefresh: () => jobs.loadOffers(),
        child: _OffersTabBody(
          loading: jobs.offersLoading,
          error: jobs.offersError,
          offers: jobs.offers,
          entered: _entered,
          onRetry: () => jobs.loadOffers(),
        ),
      ),
    );
  }
}

class _OffersTabBody extends StatelessWidget {
  const _OffersTabBody({
    required this.loading,
    required this.offers,
    this.error,
    this.entered = true,
    this.onRetry,
  });

  final bool loading;
  final String? error;
  final List<Job> offers;
  final bool entered;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    if (loading && offers.isEmpty) {
      return const SkeletonList(itemCount: 5, itemHeight: 100);
    }
    if (error != null && offers.isEmpty) {
      return _ErrorBody(
          message: error!, onRetry: onRetry, retryLabel: t.activeErrorAction);
    }
    if (offers.isEmpty) {
      return EmptyState(
        icon: Icons.local_offer_outlined,
        title: t.offersEmptyTitle,
        body: t.offersEmptyBody,
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: offers.length,
      itemBuilder: (ctx, i) => _StaggeredItem(
        index: i,
        entered: entered,
        child: JobCard(job: offers[i], onTap: () => _open(ctx, offers[i].id)),
      ),
    );
  }
}

/// @visibleForTesting factory for the offers tab body.
@visibleForTesting
// ignore: non_constant_identifier_names
Widget OffersTabBodyForTest({
  bool loading = false,
  String? error,
  List<Job> offers = const [],
  bool entered = true,
  VoidCallback? onRetry,
}) =>
    _OffersTabBody(
        loading: loading,
        error: error,
        offers: offers,
        entered: entered,
        onRetry: onRetry);

// ── Active-tab status filter chips (Task GM-A2 #3) ──────────────────────────
class _StatusFilterChips extends StatelessWidget {
  const _StatusFilterChips({required this.selected, required this.onSelected});

  /// Selected status token, or null for "All" (the default active csv).
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final loc = AppLocalizations.of(context);
    final items = <(String?, String)>[
      (null, loc.statusFilterAll),
      ('attached', loc.statusFilterAttached),
      ('in_progress', loc.statusFilterInProgress),
      ('proof_uploaded', loc.statusFilterProofUploaded),
    ];
    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (ctx, i) {
          final (value, label) = items[i];
          final isSel = selected == value;
          return ChoiceChip(
            label: Text(label),
            selected: isSel,
            onSelected: (_) => onSelected(value),
            selectedColor: t.primary.withValues(alpha: 0.15),
            labelStyle: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 13,
              fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
              color: isSel ? t.primary : t.textPrimary,
            ),
            side: BorderSide(color: isSel ? t.primary : t.border),
            backgroundColor: t.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          );
        },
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
  String? _status; // null = All (default active csv)

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _reload();
      _rtSub = context.read<NotificationsProvider>().events.listen((e) {
        if (mounted && e.isNotification) _reload();
      });
      _resumeSub = context.read<AppLifecycleManager>().resumed.listen((_) {
        if (mounted) _reload();
      });
      setState(() => _entered = true);
    });
  }

  Future<void> _reload() =>
      context.read<JobsProvider>().loadMyJobsActive('hirer', status: _status);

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
      body: Column(
        children: [
          _StatusFilterChips(
            selected: _status,
            onSelected: (s) {
              setState(() => _status = s);
              _reload();
            },
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _reload,
              child: _ActiveTabBody(
                loading: jobs.myActiveJobsLoading,
                error: jobs.myActiveJobsError,
                activeJobs: jobs.myActiveJobs,
                isHirer: true,
                entered: _entered,
                onRetry: _reload,
                hasFab: false,
              ),
            ),
          ),
        ],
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
