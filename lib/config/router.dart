import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import '../core/services/billing_service.dart';
import '../core/services/storage_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/onboarding/presentation/splash_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/search/presentation/search_screen.dart';
import '../features/collections/presentation/collection_list_screen.dart';
import '../features/collections/presentation/collection_detail_screen.dart';
import '../features/stone_detail/presentation/stone_detail_screen.dart';
import '../features/ai_viz/presentation/simple_ai_studio_screen.dart';
import '../features/ai_viz/presentation/ai_result_gallery_screen.dart';
import '../features/dealer/presentation/dealer_locator_screen.dart';
import '../features/quotes/presentation/quotes_screen.dart';
import '../features/quotes/presentation/quote_request_supabase_screen.dart';
import '../features/cart/presentation/cart_screen.dart';
import '../features/orders/presentation/orders_screen.dart';
import '../features/live_ai/presentation/live_ai_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/wishlist/presentation/wishlist_screen.dart';
import '../features/sample_order/presentation/sample_order_screen.dart';
import '../features/ai_wall/ai_wall_visualizer_screen.dart';
import '../shared/widgets/floating_glass_cart_bar.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/not_found/presentation/not_found_screen.dart';
import '../shared/widgets/grazia_bottom_nav.dart';
import '../features/ai_viz/presentation/ai_job_status_screen.dart';
import '../features/catalogue/presentation/catalogue_screen.dart';
import '../features/settings/presentation/permissions_screen.dart';
import '../shared/theme/theme_provider.dart';
import '../features/home/presentation/widgets/grazia_brand_launch_overlay.dart';

import '../features/auth/presentation/forgot_password_screen.dart';
import '../features/auth/presentation/reset_password_screen.dart';
import '../features/profile/presentation/edit_profile_screen.dart';
import '../features/profile/presentation/addresses_screen.dart';
import '../features/ai_viz/presentation/saved_designs_screen.dart';
import '../features/ai_viz/presentation/ai_history_screen.dart';
import '../features/ai_viz/services/ai_history.dart';
import '../features/samples/presentation/sample_history_screen.dart';
import '../features/admin/presentation/admin_dashboard_screen.dart';
import '../features/admin/presentation/admin_products_screen.dart';
import '../features/admin/presentation/admin_product_edit_screen.dart';
import '../features/admin/presentation/admin_collections_screen.dart';
import '../features/admin/presentation/admin_dealers_screen.dart';
import '../features/admin/presentation/admin_orders_screen.dart';
import '../features/admin/presentation/admin_quotes_screen.dart';
import '../features/admin/presentation/admin_samples_screen.dart';
import '../features/admin/presentation/admin_ai_jobs_screen.dart';
import '../features/admin/presentation/admin_plans_screen.dart';
import '../features/admin/presentation/admin_ai_usage_screen.dart';
import '../features/admin/presentation/admin_analytics_screen.dart';
import '../features/dealer/presentation/dealer_leads_screen.dart';
import '../features/pro/presentation/grazia_pro_screen.dart';
import '../features/about/presentation/about_screen.dart';
import '../features/legal/presentation/delete_account_screen.dart';
import '../features/legal/presentation/privacy_policy_screen.dart';
import '../features/legal/presentation/terms_of_service_screen.dart';
import '../features/support/presentation/help_support_screen.dart';
import '../features/aarna_ai/presentation/aarna_ai_chat_screen.dart';
import '../core/di.dart';
import '../core/services/ai_consent.dart';
import '../core/services/app_events.dart';
import '../core/models/stone.dart';

// Shared with AiConsent so its dialog can open from service code.
final GlobalKey<NavigatorState> _rootNavigatorKey = AiConsent.navigatorKey;

/// Tab index → route mapping (Client Reference 5 tabs: Home, Collections, AI Studio, AR, Profile).
const _tabRoutes = [
  '/home',
  '/collections',
  '/tools',
  '/live-ai',
  '/profile',
];

/// Generates a unique, stable Page key that combines route pattern with exact URI
/// to prevent duplicate key crashes in Navigator when navigating between parameterized routes (e.g. /stones/:id).
/// `?colour=` on AR / AI Studio links: index of the shade shown on the product page (0 or absent = default).
int? _colour(GoRouterState state) => int.tryParse(state.uri.queryParameters['colour'] ?? '');

/// Alias routes keep the query (`?stoneId=` etc.) so a design opened through an old link still arrives.
String _withQuery(String path, GoRouterState state) => state.uri.hasQuery ? '$path?${state.uri.query}' : path;

LocalKey _pageKey(GoRouterState state) {
  return ValueKey<String>('${state.pageKey.value}::${state.uri}');
}

/// Page timing: an unhurried ease-out in, a quicker ease-in out, so Back feels light and forward feels settled.
const Duration _kPageIn = Duration(milliseconds: 340);
const Duration _kPageOut = Duration(milliseconds: 240);

/// Crossfade only — for bottom nav tab switches.
CustomTransitionPage<void> _fadePage(Widget child, GoRouterState state) {
  return CustomTransitionPage<void>(
    key: _pageKey(state),
    child: child,
    transitionDuration: _kPageIn,
    reverseTransitionDuration: _kPageOut,
    transitionsBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  );
}

/// Detail screens: the native iOS push (parallax slide from the right) with the interactive edge swipe-back,
/// on both platforms. Custom transition pages disable that gesture, which is what made the app feel non-native.
Page<void> _slideUpPage(Widget child, GoRouterState state) {
  return CupertinoPage<void>(key: _pageKey(state), child: child);
}

/// Slide from right — for auth / onboarding flows.
CustomTransitionPage<void> _slideRightPage(Widget child, GoRouterState state) {
  return CustomTransitionPage<void>(
    key: _pageKey(state),
    child: child,
    transitionDuration: _kPageIn,
    reverseTransitionDuration: _kPageOut,
    transitionsBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.3, 0),
          end: Offset.zero,
        ).animate(curved),
        child: FadeTransition(opacity: curved, child: child),
      );
    },
  );
}

/// Scale + fade — for full-screen immersive screens (AR, AI viz).
CustomTransitionPage<void> _scaleFadePage(Widget child, GoRouterState state) {
  return CustomTransitionPage<void>(
    key: _pageKey(state),
    child: child,
    transitionDuration: _kPageIn,
    reverseTransitionDuration: _kPageOut,
    transitionsBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Shell with floating GraziaBottomNav and synchronized Apple brand launch flight.
class _ShellWithNav extends ConsumerStatefulWidget {
  final Widget child;
  final String location;
  const _ShellWithNav({required this.child, required this.location});

  @override
  ConsumerState<_ShellWithNav> createState() => _ShellWithNavState();
}

class _ShellWithNavState extends ConsumerState<_ShellWithNav> {
  int _currentTab = 0;

  @override
  void initState() {
    super.initState();
    _updateTab(widget.location);
  }

  @override
  void didUpdateWidget(covariant _ShellWithNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location != widget.location) {
      _updateTab(widget.location);
    }
  }

  void _updateTab(String location) {
    for (var i = 0; i < _tabRoutes.length; i++) {
      if (location.startsWith(_tabRoutes[i])) {
        if (_currentTab != i) {
          setState(() => _currentTab = i);
        }
        break;
      }
    }
  }

  void _onTabTap(int i) {
    // Same tab again while inside a collections box: back to the tab's top level.
    if (i == _currentTab && widget.location == _tabRoutes[i]) return;
    setState(() => _currentTab = i);
    context.go(_tabRoutes[i]);
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(themePaletteProvider);
    final isDark = ref.watch(themePaletteProvider.notifier).isDarkMode;
    final isLaunchComplete = ref.watch(appLaunchCompleteProvider);
    final isHomeTab = widget.location == '/home';
    final showLaunchAnimation = !isLaunchComplete && isHomeTab;

    return Scaffold(
      extendBody: true,
      body: Stack(
        children: [
          widget.child,
          if (!showLaunchAnimation) const FloatingGlassCartBar(),
          // Full-screen launch overlay covering the entire viewport
          if (showLaunchAnimation)
            Positioned.fill(
              child: GraziaBrandLaunchOverlay(
                palette: palette,
                isDark: isDark,
                onComplete: () {
                  if (mounted) {
                    ref.read(appLaunchCompleteProvider.notifier).state = true;
                  }
                },
              ),
            ),
        ],
      ),
      bottomNavigationBar: AnimatedSlide(
        offset: showLaunchAnimation ? const Offset(0, 1.4) : Offset.zero,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: showLaunchAnimation ? 0.0 : 1.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          child: GraziaBottomNav(
            currentIndex: _currentTab,
            onTap: _onTabTap,
          ),
        ),
      ),
    );
  }
}

/// Bridges Riverpod auth-state changes to GoRouter's [redirect] without
/// recreating the router itself. `appRouterProvider` used to `ref.watch`
/// auth state directly, which built a brand-new `GoRouter` — reset to
/// `initialLocation: '/'` — on every login/logout. That silently discarded
/// whatever route (e.g. a deep-linked `/admin/dashboard`) was in progress.
/// `refreshListenable` re-runs `redirect` on the *current* location instead.
class _AuthRefreshNotifier extends ChangeNotifier {
  _AuthRefreshNotifier(Ref ref) {
    ref.listen(authRiverpodProvider, (_, _) => notifyListeners());
    ref.listen(guestModeProvider, (_, _) => notifyListeners());
  }
}

/// Signed-out browsing chosen on Login ("Continue as guest"), kept across launches.
final guestModeProvider = StateProvider<bool>((ref) {
  try {
    return StorageService.instance.getGuestMode();
  } catch (_) {
    return false; // storage not opened yet (tests)
  }
});

/// First path segments that need an account even for a guest: orders, money, saved data and paid AI renders.
const _accountSections = {
  'admin', 'cart', 'checkout', 'orders', 'addresses', 'edit-profile', 'delete-account', 'saved-designs', 'wishlist',
  'quotes', 'samples', 'sample-order', 'ai-jobs', 'ai-viz', 'ai-visualization', 'ai-studio', 'aarna-ai', 'ai-chat',
  'dealer', 'pro', 'custom-design', 'customize-design',
};

/// Admin gate plus the way back out of it. A cold-start deep link to /admin runs [redirect] before the
/// Supabase session is restored, so it lands on /login?redirect=/admin. When the restore finishes,
/// [_AuthRefreshNotifier] re-runs this on /login, and a now signed-in user is forwarded to the saved target
/// (which still has to pass the admin check). Only in-app paths are honoured, never another host.
/// Everything else needs an account: a signed-out user is sent to Login and forwarded back after signing in.
const _publicPaths = {
  '/', '/onboarding', '/login', '/register', '/forgot-password', '/reset-password', '/privacy', '/terms', '/help', '/about',
};

@visibleForTesting
String? authRedirect(Uri uri, {required bool isLoggedIn, required bool isAdmin, bool isGuest = false}) {
  final guestOk = isGuest && !_accountSections.contains(uri.pathSegments.isEmpty ? '' : uri.pathSegments.first);
  if (!isLoggedIn && !guestOk && !_publicPaths.contains(uri.path)) {
    return '/login?redirect=${Uri.encodeComponent(uri.toString())}';
  }
  if (uri.path.startsWith('/admin')) {
    return isAdmin ? null : '/login?redirect=${Uri.encodeComponent(uri.toString())}';
  }
  // Signed in on Login/Register (also when a Google browser sign-in finishes through the deep link): go on.
  if ((uri.path == '/login' || uri.path == '/register') && isLoggedIn) {
    final target = uri.queryParameters['redirect'];
    if (target == null || !target.startsWith('/') || target.startsWith('//')) return '/home';
    final targetUri = Uri.tryParse(target);
    if (targetUri == null || targetUri.hasScheme || targetUri.hasAuthority) return '/home';
    // A signed-in non-admin stays on Login rather than looping /admin -> /login.
    if (targetUri.path.startsWith('/admin') && !isAdmin) return null;
    return target;
  }
  return null;
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthRefreshNotifier(ref);
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/', // splash decides: first launch → onboarding → login, later → home
    refreshListenable: refresh,
    redirect: (context, state) {
      final authState = ref.read(authRiverpodProvider);
      // A recovery link signs the user in with a one-time session: send them to set a new password first.
      if (authState.isPasswordRecovery && state.uri.path != '/reset-password') return '/reset-password';
      return authRedirect(state.uri,
          isLoggedIn: authState.isLoggedIn, isAdmin: authState.isAdmin, isGuest: ref.read(guestModeProvider));
    },
    errorPageBuilder: (context, state) =>
        _fadePage(NotFoundScreen(uri: state.uri.toString()), state),
    routes: [
      // --- Splash / Onboarding / Auth ---
      GoRoute(
        path: '/',
        pageBuilder: (context, state) =>
            _slideUpPage(const SplashScreen(), state),
      ),
      GoRoute(
        path: '/onboarding',
        pageBuilder: (context, state) =>
            _slideRightPage(const OnboardingScreen(), state),
      ),
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) =>
            _slideRightPage(const LoginScreen(), state),
      ),
      GoRoute(
        path: '/register',
        pageBuilder: (context, state) =>
            _slideRightPage(const RegisterScreen(), state),
      ),
      GoRoute(
        path: '/forgot-password',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideRightPage(const ForgotPasswordScreen(), state),
      ),
      // The password-recovery email returns here (graziastones:///reset-password).
      GoRoute(
        path: '/reset-password',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideRightPage(const ResetPasswordScreen(), state),
      ),

      // --- Bottom nav shell (floating pill + crossfade) ---
      ShellRoute(
        builder: (context, state, child) => _ShellWithNav(
          location: state.uri.path,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/home',
            pageBuilder: (context, state) =>
                _fadePage(const HomeScreen(), state),
          ),
          GoRoute(
            path: '/collections',
            pageBuilder: (context, state) =>
                _fadePage(const CollectionListScreen(), state),
          ),
          GoRoute(
            path: '/tools',
            pageBuilder: (context, state) =>
                _fadePage(SimpleAIStudioScreen(
                  preSelectedStoneId: state.uri.queryParameters['stoneId'],
                  preSelectedColour: _colour(state),
                ), state),
          ),
          GoRoute(
            path: '/live-ai',
            pageBuilder: (context, state) =>
                _fadePage(LiveAIScreen(
                  initialStoneId: state.uri.queryParameters['stoneId'],
                  initialColour: _colour(state),
                ), state),
          ),
          GoRoute(
            path: '/vr-showroom',
            redirect: (context, state) => _withQuery('/live-ai', state),
          ),
          GoRoute(
            path: '/profile',
            pageBuilder: (context, state) =>
                _fadePage(const ProfileScreen(), state),
          ),
        ],
      ),

      // --- Reference-exercise screens: these had no real AI/AR/backend
      // wiring (see UI_UX_RESTORATION_FINAL.md). Redirected to the real
      // screens they were meant to be a visual reference for, instead of
      // running as disconnected prototypes.
      GoRoute(
        path: '/scan-space',
        redirect: (context, state) => '/measure/tile-visualizer',
      ),
      GoRoute(
        path: '/wall-measurement',
        redirect: (context, state) => '/measure/tile-visualizer',
      ),
      GoRoute(
        path: '/choose-design',
        redirect: (context, state) => '/collections',
      ),
      GoRoute(
        path: '/ai-visualization',
        redirect: (context, state) {
          final stoneId = state.uri.queryParameters['stoneId'] ?? state.uri.queryParameters['stoneName'];
          if (stoneId != null && stoneId.isNotEmpty) {
            return '/ar-view?stoneId=${Uri.encodeComponent(stoneId)}';
          }
          return '/ar-view';
        },
      ),
      GoRoute(
        path: '/customize-design',
        redirect: (context, state) {
          // The old result screen links here with ?stoneName=; AI Studio resolves names too.
          final stone = state.uri.queryParameters['stoneId'] ?? state.uri.queryParameters['stoneName'];
          return stone == null || stone.isEmpty ? '/ai-viz' : '/ai-viz?stoneId=${Uri.encodeQueryComponent(stone)}';
        },
      ),
      GoRoute(
        path: '/compare-designs',
        redirect: (context, state) => '/saved-designs',
      ),
      GoRoute(
        path: '/vr-spaces',
        redirect: (context, state) => _withQuery('/live-ai', state),
      ),
      // /pro and /resources listed invented CAD/texture files whose download
      // button only showed a toast. Nothing links to them; keep deep links safe.
      GoRoute(
        path: '/pro',
        parentNavigatorKey: _rootNavigatorKey,
        // iOS free launch: no plans for sale, so a deep link to the paywall goes Home (guideline 3.1.1).
        redirect: (context, state) =>
            defaultTargetPlatform == TargetPlatform.iOS && !BillingService.sellsPlans ? '/home' : null,
        pageBuilder: (context, state) => _slideUpPage(
          GraziaProScreen(
            initialPlan: state.uri.queryParameters['plan'] ?? 'pro',
            reason: state.uri.queryParameters['reason'],
          ),
          state,
        ),
      ),
      GoRoute(
        path: '/admin/plans',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slideUpPage(const AdminPlansScreen(), state),
      ),
      GoRoute(
        path: '/admin/analytics',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slideUpPage(const AdminAnalyticsScreen(), state),
      ),
      GoRoute(
        path: '/admin/ai-usage',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slideUpPage(const AdminAiUsageScreen(), state),
      ),
      GoRoute(
        path: '/dealer',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slideUpPage(const DealerLeadsScreen(), state),
      ),
      GoRoute(
        path: '/resources',
        redirect: (context, state) => '/home',
      ),
      // The BOQ page was a static mock (fixed 'Desert Stone', invented panel sizes). The real estimator replaces it.
      GoRoute(
        path: '/boq-calculator',
        redirect: (context, state) => _withQuery('/measure/tile-visualizer', state),
      ),

      // --- Detail screens (slide up, no bottom nav) ---
      GoRoute(
        path: '/search',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const SearchScreen(), state),
      ),
      // A box on the Collections page (Designer Choice, Ledge Series, ...): its series. Must sit before
      // /collections/:id, or "box" is read as a collection id and the page says "Collection Not Found".
      GoRoute(
        path: '/collections/box',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slideRightPage(
          CollectionListScreen(path: state.uri.queryParametersAll['p'] ?? const []),
          state,
        ),
      ),
      GoRoute(
        path: '/collections/:id',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slideUpPage(
          CollectionDetailScreen(
              collectionId: state.pathParameters['id'] ?? ''),
          state,
        ),
      ),
      GoRoute(
        path: '/stones/:id',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slideUpPage(
          StoneDetailScreen(stoneId: state.pathParameters['id'] ?? ''),
          state,
        ),
      ),
      GoRoute(
        path: '/stone/:id',
        redirect: (context, state) => '/stones/${state.pathParameters['id']}',
      ),
      GoRoute(
        path: '/wishlist',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const WishlistScreen(), state),
      ),
      GoRoute(
        path: '/sample-order',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slideUpPage(
          SampleOrderScreen(
            preSelectedStoneId: state.uri.queryParameters['stoneId'],
            preSelectedStoneIds: (state.uri.queryParameters['stoneIds'] ?? '')
                .split(',')
                .where((id) => id.isNotEmpty)
                .toList(),
          ),
          state,
        ),
      ),
      GoRoute(
        path: '/dealers',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const DealerLocatorScreen(), state),
      ),
      GoRoute(
        path: '/quotes',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const QuotesScreen(), state),
      ),
      GoRoute(
        path: '/quotes/new',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slideUpPage(
          QuoteRequestSupabaseScreen(
            preselectedStoneId: state.uri.queryParameters['stoneId'],
            preselectedStoneIds:
                (state.uri.queryParameters['stoneIds'] ?? '').split(',').where((id) => id.isNotEmpty).toList(),
          ),
          state,
        ),
      ),
      // Bespoke Design Studio removed (client, 16 Dec 2026): old links land on the AI Wall Visualizer.
      GoRoute(
        path: '/custom-design',
        redirect: (context, state) => '/measure/tile-visualizer',
      ),
      GoRoute(
        path: '/orders',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const OrdersScreen(), state),
      ),
      GoRoute(
        path: '/cart',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const CartScreen(), state),
      ),
      // Quote-only launch: no order/payment checkout. Old deep links land on the cart.
      GoRoute(
        path: '/checkout',
        redirect: (context, state) => '/cart',
      ),
      GoRoute(
        path: '/edit-profile',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const EditProfileScreen(), state),
      ),
      GoRoute(
        path: '/addresses',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const AddressesScreen(), state),
      ),
      GoRoute(
        path: '/saved-designs',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const SavedDesignsScreen(), state),
      ),
      GoRoute(
        path: '/samples',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const SampleHistoryScreen(), state),
      ),

      // --- Admin Portal Routes ---
      GoRoute(
        path: '/admin',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const AdminDashboardScreen(), state),
      ),
      GoRoute(
        path: '/admin/dashboard',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const AdminDashboardScreen(), state),
      ),
      GoRoute(
        path: '/admin/products',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(AdminProductsScreen(initialStatus: state.uri.queryParameters['status']), state),
      ),
      GoRoute(
        path: '/admin/products/add',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const AdminProductEditScreen(stoneId: 'add'), state),
      ),
      GoRoute(
        path: '/admin/products/edit/:id',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slideUpPage(
          AdminProductEditScreen(
            stoneId: state.pathParameters['id'],
            stone: state.extra as Stone?,
          ),
          state,
        ),
      ),
      GoRoute(
        path: '/admin/collections',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const AdminCollectionsScreen(), state),
      ),
      GoRoute(
        path: '/admin/dealers',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const AdminDealersScreen(), state),
      ),
      GoRoute(
        path: '/admin/orders',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(AdminOrdersScreen(initialStatus: state.uri.queryParameters['status']), state),
      ),
      GoRoute(
        path: '/admin/quotes',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(AdminQuotesScreen(initialStatus: state.uri.queryParameters['status']), state),
      ),
      GoRoute(
        path: '/admin/samples',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(AdminSamplesScreen(initialStatus: state.uri.queryParameters['status']), state),
      ),
      GoRoute(
        path: '/admin/ai-jobs',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const AdminAIJobsScreen(), state),
      ),


      GoRoute(
        path: '/aarna-ai',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slideUpPage(
          const AarnaAIChatScreen(),
          state,
        ),
      ),
      GoRoute(
        path: '/ai-chat',
        redirect: (context, state) => '/aarna-ai',
      ),
      GoRoute(
        path: '/studio',
        redirect: (context, state) => _withQuery('/tools', state),
      ),
      GoRoute(
        path: '/ai-studio',
        redirect: (context, state) => _withQuery('/ai-viz', state),
      ),
      GoRoute(
        path: '/ai-jobs',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const AIJobStatusScreen(), state),
      ),
      GoRoute(
        path: '/catalogue',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slideUpPage(
          CatalogueScreen(
            collectionId: state.uri.queryParameters['collectionId'],
          ),
          state,
        ),
      ),
      GoRoute(
        path: '/wall-calc',
        parentNavigatorKey: _rootNavigatorKey,
        // AI Wall Visualizer replaced the drawn 3D wall (client, Dec 2026).
        pageBuilder: (context, state) => _slideUpPage(
          AiWallVisualizerScreen(
            initialStoneId: state.uri.queryParameters['stoneId'],
            initialPrompt: state.uri.queryParameters['prompt'],
          ),
          state,
        ),
      ),
      GoRoute(
        path: '/samples/request',
        redirect: (context, state) {
          final q = state.uri.query;
          return q.isNotEmpty ? '/sample-order?$q' : '/sample-order';
        },
      ),
      GoRoute(
        path: '/ai-viz',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _scaleFadePage(
          SimpleAIStudioScreen(
            preSelectedStoneId: state.uri.queryParameters['stoneId'],
            preSelectedColour: _colour(state),
          ),
          state,
        ),
      ),
      GoRoute(
        path: '/ai-viz/results/:batchId',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slideUpPage(
          AIResultGalleryScreen(batchId: state.pathParameters['batchId']!),
          state,
        ),
      ),
      // Live AR opened from a product, collection or chat. These callers sit on the root navigator above the
      // bottom-nav shell, and pushing the shell's /live-ai from there rendered a blank page. /live-ai stays
      // the AR tab; everything that pushes AR comes here.
      GoRoute(
        path: '/ar-view',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slideUpPage(
          LiveAIScreen(initialStoneId: state.uri.queryParameters['stoneId'], initialColour: _colour(state)),
          state,
        ),
      ),
      GoRoute(
        path: '/ar-measure',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const LiveAIScreen(measureOnly: true), state),
      ),
      // Area Estimator removed (client, 16 Dec 2026): the AI Wall Visualizer gives the piece count.
      GoRoute(
        path: '/measure',
        redirect: (context, state) => _withQuery('/measure/tile-visualizer', state),
      ),
      // Past images on this phone: /ai-history/wall, /ai-history/studio, /ai-history/ar.
      GoRoute(
        path: '/ai-history/:kind',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _slideUpPage(
          AiHistoryScreen(
              kind: AiHistoryKind.values.where((k) => k.name == state.pathParameters['kind']).firstOrNull ?? AiHistoryKind.wall),
          state,
        ),
      ),
      GoRoute(
        path: '/measure/tile-visualizer',
        parentNavigatorKey: _rootNavigatorKey,
        // AI Wall Visualizer replaced the drawn 3D wall (client, Dec 2026).
        pageBuilder: (context, state) => _slideUpPage(
          AiWallVisualizerScreen(
            initialStoneId: state.uri.queryParameters['stoneId'],
            initialPrompt: state.uri.queryParameters['prompt'],
          ),
          state,
        ),
      ),
      GoRoute(
        path: '/settings',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const SettingsScreen(), state),
      ),
      GoRoute(
        path: '/settings/permissions',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const PermissionsScreen(), state),
      ),
      GoRoute(
        path: '/about',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const AboutScreen(), state),
      ),
      GoRoute(
        path: '/privacy',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const PrivacyPolicyScreen(), state),
      ),
      GoRoute(
        path: '/delete-account',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const DeleteAccountScreen(), state),
      ),
      GoRoute(
        path: '/terms',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const TermsOfServiceScreen(), state),
      ),
      GoRoute(
        path: '/help',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) =>
            _slideUpPage(const HelpSupportScreen(), state),
      ),
    ],
  );
  AppEvents.attach(router);
  return router;
});


