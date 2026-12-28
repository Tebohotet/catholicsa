import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'screens/home_screen.dart';
import 'screens/landing_screen.dart';
import 'screens/map_screen.dart';
import 'screens/browse_screen.dart';
import 'services/auth_service.dart';
import 'services/firestore_service.dart';
import 'screens/readings_screen.dart';
import 'screens/hymns_screen.dart';
import 'screens/church_detail_screen.dart';
import 'screens/parish_detail_screen.dart';
import 'screens/province_detail_screen.dart';
import 'screens/diocese_detail_screen.dart';
import 'screens/admin_panel_screen.dart';
import 'screens/pdf_viewer_screen.dart';
import 'screens/bible_screen.dart';
import 'screens/account_screen.dart';
import 'screens/messaging/chat_home_screen.dart';
import 'package:efunda_chat/efunda_chat.dart' show ChatRoutes;
import 'screens/know_your_stuff_screen.dart';
import 'screens/events_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/my_bible_bookmarks_screen.dart';
import 'screens/my_bible_notes_screen.dart';
import 'screens/my_donations_screen.dart';
import 'screens/my_listings_screen.dart';
import 'screens/my_orders_screen.dart';
import 'screens/my_sales_screen.dart';
import 'screens/shop_screen.dart';
import 'screens/privacy_policy_screen.dart';
import 'screens/super_admin_hub_screen.dart';
import 'screens/super_admin_users_screen.dart';
import 'screens/super_admin_panel_screen.dart';
import 'screens/super_admin_system_screen.dart';
import 'screens/super_admin_store_screen.dart';
import 'screens/super_admin_development_screen.dart';
import 'screens/super_admin_designer_screen.dart';
import 'screens/super_admin_directory_screen.dart';
import 'screens/super_admin_parishes_screen.dart';
import 'screens/logs_section.dart';
import 'screens/security_section.dart';
import 'screens/developer_hub_screen.dart';
import 'widgets/super_admin_menu_widgets.dart';
import 'screens/messaging/open_chat_screen.dart';
import 'screens/priest_profile_screen.dart';
import 'screens/user_profile_screen.dart';
import 'screens/server_driven_page_screen.dart';
import 'screens/page_management_screen.dart';
import 'screens/our_item_page.dart';
import 'screens/course_list_screen.dart';
import 'screens/course_detail_screen.dart';
import 'providers/design_tokens_provider.dart';
import 'providers/branding_provider.dart';
import 'providers/appearance_settings_provider.dart';
import 'widgets/developer_debug_overlay.dart';
import 'widgets/super_admin_gate.dart';

/// Lets NotificationService show a SnackBar for a foreground push message
/// from anywhere, without needing a BuildContext from whichever tab happens
/// to be active - the alternative (reaching into the current tab's nested
/// Navigator) is exactly the kind of fragile context-chasing worth avoiding.
final rootScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Lets a screen (Readings, Hymns, Map) detect when it's been navigated
/// back to - e.g. after an admin ran a sync or edit on a different screen
/// and popped back - and refresh its own data automatically, instead of
/// staying stale until the whole app is manually reloaded. go_router
/// applies this same observer to every Navigator it builds (root and
/// every bottom-nav tab's own branch alike), so this keeps working
/// exactly as before now that those Navigators are built by
/// StatefulShellRoute instead of by hand.
final rootRouteObserver = RouteObserver<ModalRoute<void>>();

/// Real, URL-backed routing (go_router) - added 2026-11-28 to fix two
/// real problems the project owner hit and reported the same night:
/// a browser refresh always landing back on the About Us page no matter
/// how deep into the app you were ("no start over from about us"), and
/// losing which bottom-nav tab you were on across a refresh ("I need
/// refresh to keep in hymns"). Before this, the whole app was one
/// unnamed widget tree - `_RootDecider` -> `_OnboardingDecider` ->
/// `HomeScreen`'s own manually-built per-tab Navigators - with no URL at
/// all behind any of it, so a refresh had no way to know where you'd
/// been and always just started over from the very first screen.
///
/// **Phase 1, done this pass**: the 4 bottom-nav tabs (/map, /browse,
/// /readings, /hymns), the Hymns tab's built-in PDF viewer
/// (/hymns/pdf), and the existing church/parish share-links
/// (previously hand-parsed from Uri.base in this same file - see git
/// history) are all real go_router routes now. Refreshing on any of
/// these keeps you exactly there, not back at About Us.
///
/// **Phase 2, not done yet**: everything pushed *on top of* a tab or
/// the PDF viewer (church/parish detail reached by drilling into
/// Browse, Admin Panel, Account, Messages, and dozens more screens
/// throughout the app) still uses plain in-memory Navigator pushes, the
/// same as before this pass. Refreshing there now drops back to that
/// tab's own root (e.g. Browse) instead of all the way to About Us -
/// already a real improvement - but not back to the exact pushed screen
/// you were on. Converting those too means giving each one its own
/// go_router route, a much bigger job (genuinely "dozens of screens"),
/// left for its own future pass rather than risking a much larger,
/// riskier change in one go tonight.
// 2026-12-20: real, confirmed bug, found while chasing the project owner's
// own report ("Please have a about us url too"). Tested live on
// production: tapping About Us (or Sign in/My Profile/Messages/anything
// else reached via `context.push(...)`) from the menu shows the right
// page, back button included, but silently leaves the address bar
// unchanged - confirmed directly in a real browser with
// `window.location.href`, not guessed from reading code. Root cause is a
// go_router default, not anything specific to this app's own route
// tree: go_router has never updated the browser URL for push/
// pushReplacement/replace ("imperative" navigation) since v8.0.0 - only
// `go()` (confirmed working the same way, via the bottom-nav tabs, which
// already use `context.go`) does, unless this flag is turned on.
// go_router's own docs "strongly suggest against" setting this ("the URL
// of the top-most GoRoute is not always deeplink-able" - i.e. refreshing
// a page reached via push may not perfectly reconstruct how you got
// there) - accepted here anyway since this app already has sensible
// cold-load fallbacks everywhere push is used (e.g. LandingScreen's own
// onContinue already does `context.go('/map')` when there's nothing to
// pop back to), and the alternative is "every page must have a url"
// quietly not being true for any page reached by tapping something
// rather than typing an address - worth it even with that one
// documented trade-off. Must be set before GoRouter is constructed.
//
// (This has to be set inside a function, not as a bare line sitting here
// on its own - Dart doesn't allow a plain executable statement directly
// in a file like that, only declarations. Wrapping it in a small function
// that then builds and returns the router is the normal, correct way to
// run one line of setup before building something else.)
final GoRouter appRouter = _buildAppRouter();

GoRouter _buildAppRouter() {
  GoRouter.optionURLReflectsImperativeAPIs = true;
  return GoRouter(
  navigatorKey: rootNavigatorKey,
  observers: [rootRouteObserver, HomeNavObserver()],
  // 2026-12-20: the app now opens straight on Map, not About Us - the
  // project owner's own call while answering item 2 of the big 11-item
  // list ("on open just go straight to map"). About Us hasn't been
  // removed, it's just no longer the first thing anyone sees - see the
  // '/' and '/about' routes just below.
  initialLocation: '/map',
  // debugLogDiagnostics: true - added 2026-12-06, project owner's own ask
  // ("Please add logs so that we can see where the issue is at") after
  // two earlier fix attempts for the church-link crash both deployed
  // clean and still failed live, with nothing useful in the browser
  // console either time - go_router swallows a failed match into its
  // own "Page Not Found" error page without logging anything about WHY
  // on its own. This turns on go_router's own built-in route-matching
  // log: every navigation attempt, which route(s) it tried, and why one
  // did or didn't match, printed as plain [GoRouter] lines in whatever
  // browser's console is open (F12 -> Console on the live site) - no
  // extra setup needed to read it. Left on in production, not just a
  // local debug build: this app has no other way to see what a REAL
  // visitor's browser was doing when something like this goes wrong, and
  // these lines never include anything private (just route paths).
  debugLogDiagnostics: true,
  routes: [
    // 2026-12-20: "/" used to BE the About Us page, shown on every cold
    // start. The project owner's own ask this round (item 2 of the big
    // 11-item list) was the opposite - "on open just go straight to map" -
    // so "/" is now just a redirect, and About Us moved to its own real
    // page at "/about", reached from the menu instead of being the first
    // thing anyone sees. A redirect-only route still has to exist here
    // rather than just changing `initialLocation` alone, so that anyone
    // who still has the bare "/" bookmarked, or types it by hand, lands
    // on Map too instead of a blank/missing-route error.
    GoRoute(
      path: '/',
      redirect: (context, state) => '/map',
    ),
    // One single ShellRoute now wraps literally every other route in the
    // app - the 4-tab StatefulShellRoute below AND every plain page that
    // used to be a top-level sibling route of its own. This is what gives
    // every page in the app the one persistent bottom nav bar (see
    // home_screen.dart's own long comment on why, and what it replaces -
    // the project owner's own item 6 this round, "add all the Nav's to
    // every page"), and it's what finally makes `Navigator.canPop(context)`
    // mean the same thing everywhere, fixing the Browse back-button bug
    // (item 5) at its real root cause instead of patching it per-screen.
    // Nesting a StatefulShellRoute as one of several sibling routes inside
    // an outer ShellRoute like this is a documented, supported go_router
    // pattern - the 4 tabs keep their own preserved per-branch Navigator/
    // state exactly as before, one level deeper than everything else.
    ShellRoute(
      navigatorKey: appShellNavigatorKey,
      builder: (context, state, child) => HomeShell(child: child),
      routes: [
        // About Us - no longer the app's landing page (see the "/"
        // redirect above), reached from the menu/settings instead. Pops
        // back to wherever it was opened from when there's somewhere to
        // pop to (the normal case, reached via a menu item), or goes to
        // Map when there isn't (e.g. someone bookmarks "/about" directly
        // and opens it cold).
        GoRoute(
          path: '/about',
          builder: (context, state) => LandingScreen(
            onContinue: () => Navigator.of(context).canPop() ? Navigator.of(context).pop() : context.go('/map'),
          ),
        ),
        // A church link in the starting URL / from a QR code, e.g.
        // catholicsa.co.za/church/<parishId>/<churchId> - the exact shape
        // ShareButton and a church page's own QR code already generate, so
        // this path can't change without breaking links already printed or
        // shared.
        //
        // 2026-12-06, 3rd fix attempt for the same live crash, this one
        // actually confirmed by hand rather than reasoned from the route
        // table: this route used to carry `parentNavigatorKey:
        // homeBranchNavigatorKeys[0]`, to push it onto the Map tab's own
        // Navigator specifically (so the bottom nav/mini-player stayed
        // visible underneath) rather than the app's root Navigator. Two
        // earlier attempts (preloading that branch; switching push() to
        // go()) both deployed clean and both still crashed live with the
        // same "GoException: no routes for location" - so this bot actually
        // opened the live site in a real browser and tested directly, rather
        // than guessing a third time. Confirmed: even a bare, cold page load
        // of this exact URL failed to match - not just an in-app push/go
        // call - while the sibling `/:parishSlug` route below (same file, no
        // parentNavigatorKey) loaded correctly on the same deploy. So the
        // `parentNavigatorKey` pointing into a StatefulShellRoute branch was
        // never actually matchable by this app's go_router setup, for any
        // entry path - removed it here.
        //
        // 2026-12-20: now nested inside the outer ShellRoute above instead
        // of sitting on the root Navigator directly - the bottom nav/
        // mini-player show underneath it again, fixing the one real
        // trade-off that 2026-12-06 fix had knowingly accepted.
        GoRoute(
          path: '/church/:parishId/:churchId',
          builder: (context, state) => ChurchDetailScreen(
            parishId: state.pathParameters['parishId']!,
            churchId: state.pathParameters['churchId']!,
            // backLabel: no longer displayed (2026-12-23, project owner's
            // own ask removed the "Back to X" caption), kept/read anyway -
            // harmless, and still used by ChurchDetailScreen.open's own
            // callers. backTo: 2026-12-23, project owner's own report
            // ("Back button only takes me to map, please check") - the
            // back arrow used to fall back to a hardcoded '/map' whenever
            // there was nothing to pop to (context.go() replaces the stack,
            // so that's the common case, not a rare edge case), regardless
            // of whether this church was ever reached from Map at all.
            // Real entry points (Browse, Account's favourites, an Event,
            // Map itself) now pass their own path here so the fallback
            // actually returns you to where you came from - see
            // ChurchDetailScreen.open's own doc comment.
            backLabel: state.uri.queryParameters['backLabel'] ?? 'Home',
            backTo: state.uri.queryParameters['backTo'],
          ),
        ),
        // A specific parish's Admin Panel, e.g.
        // catholicsa.co.za/admin/st-jude-parish?churchId=laingville - added
        // 2026-12-06, project owner's own ask: "I need the links to be able
        // to send the link to someone when I am helping them, like the
        // admins." Before this, every one of AdminPanelScreen's 5 entry
        // points was a plain Navigator.push with no URL at all - there was no
        // link to send, let alone a broken one.
        GoRoute(
          path: '/admin/:parishId',
          builder: (context, state) => AdminPanelScreen(
            parishId: state.pathParameters['parishId']!,
            initialChurchId: state.uri.queryParameters['churchId'],
          ),
        ),
        // Province/Diocese detail - added 2026-12-14 as the first real step
        // of "Phase 2" (see this file's own class doc comment) - the
        // project owner's own ask: "I have 49 real pages, I need 49 real
        // links... every page [should] have its own link, so that users
        // can just copy and paste the link."
        GoRoute(
          path: '/province/:provinceId',
          builder: (context, state) => ProvinceDetailScreen(provinceId: state.pathParameters['provinceId']!),
        ),
        GoRoute(
          path: '/diocese/:dioceseId',
          builder: (context, state) => DioceseDetailScreen(dioceseId: state.pathParameters['dioceseId']!),
        ),
        // 2026-12-24 fix - same reasoning as /province and /diocese just
        // above, one level up: the Country row in browse_screen.dart's own
        // _CountryListScreen used to reach this with a raw Navigator.push,
        // invisible to go_router - see CountryProvincesScreen's own doc
        // comment in browse_screen.dart for why that was the actual root
        // cause of the "province -> country, app dies" crash (and the
        // "Edit" dialogs freezing afterwards).
        GoRoute(
          path: '/country/:countryId',
          builder: (context, state) => CountryProvincesScreen(countryId: state.pathParameters['countryId']!),
        ),
        // The rest of "Phase 2" - real, URL-backed links for the pages that
        // take no id at all (Account, Messages, My Donations/Orders/Sales/
        // Listings/Bible Bookmarks/Bible Notes, Shop, Know Your Stuff, Events,
        // Search, Settings, Privacy Policy, Bible).
        GoRoute(path: '/account', builder: (context, state) => const AccountScreen()),
        // 2026-12-22: Messages replaced by Chat everywhere in the UI
        // (CHAT.md section 3) - this keeps any old bookmark/shared link
        // working by sending it straight to the real chat page instead.
        // messages_inbox_screen.dart is not deleted (kept for CHAT.md's
        // own old-conversation migration script), just unreferenced here.
        GoRoute(path: '/messages', redirect: (context, state) => '/chat'),
        // New shared chat (efunda_chat phase 1), beside the old /messages until it is tested.
        GoRoute(path: '/chat', builder: (context, state) => const ChatHomeScreen()),
        // Moderators' reports inbox (before /chat/:conversationId so "reports" is not taken as an id).
        GoRoute(path: '/chat/reports', builder: (context, state) => const ChatReportsScreen()),
        // Legal page (security, CEO office, auditors): two-person releases, holds, audit trail.
        GoRoute(path: '/chat/legal', builder: (context, state) => const ChatLegalScreen()),
        // Helpdesk inbox for parish offices and CatholicSA support (phase 4).
        GoRoute(path: '/chat/helpdesk', builder: (context, state) => const ChatHelpdeskScreen()),
        // 2026-12-25: efunda_chat 0.2.0 (look-0.2) adds the rest of its own addresses - a dedicated
        // "get help" page, chat settings, saved helpdesk replies, and the legal-release form - that this
        // app never had a route for before (so e.g. a saved-reply link or a release link had nowhere to
        // land). These are all genuinely new pages, not replacements for anything above.
        // 2026-12-26: Get help gets this app's own header and help rail, like Helpdesk and Reports.
        GoRoute(path: '/chat/help', builder: (context, state) => const ChatGetHelpScreen()),
        GoRoute(path: '/chat/settings', builder: (context, state) => ChatRoutes.page(state.uri)),
        GoRoute(
          path: '/chat/helpdesk/replies',
          builder: (context, state) => ChatSavedRepliesScreen(uri: state.uri),
        ),
        GoRoute(path: '/chat/legal/release', builder: (context, state) => ChatRoutes.page(state.uri)),
        // One conversation - where a tapped chat notification lands (see ChatAlerts in main.dart).
        //
        // 2026-12-25: the stopgap Theme(...) wrapper that used to live here
        // (to fix "Chat does not have a header" - ChatThread draws its own
        // AppBar, but this app has no global AppBarTheme, so it rendered in
        // Flutter's plain default) has been retired now that main.dart's
        // EfundaChat.init passes a real `theme:` (stone/paper/brass, this
        // app's own look) - efunda_chat applies that itself around every
        // page it draws, so a per-route workaround is no longer needed.
        GoRoute(
          path: '/chat/:conversationId',
          builder: (context, state) => ChatThreadScreen(conversationId: state.pathParameters['conversationId']!),
        ),
        // The full-screen photo/video viewer inside a conversation - also new in 0.2.0.
        GoRoute(path: '/chat/:conversationId/media/:messageId', builder: (context, state) => ChatRoutes.page(state.uri)),
        // 2026-12-21, project owner's own ask ("Please fix all of this.. And
        // add what's next") - real links for pages the Page Management
        // registry had flagged as "no route" gaps: a chat thread, a priest's
        // public profile, a user's public profile, a server-driven page, the
        // Page Management screen itself, the diagnostics page, and a
        // church's course list/detail.
        // Old one-to-one chat link (printed/shared before efunda_chat
        // existed) - starts (or finds) the real chat with that person and
        // hands off to it, rather than opening the old screen. See
        // OpenChatWithUserScreen's own doc comment.
        GoRoute(
          path: '/messages/:otherUid',
          builder: (context, state) => OpenChatWithUserScreen(otherUid: state.pathParameters['otherUid']!),
        ),
        GoRoute(
          path: '/priest/:parishId/:priestId',
          builder: (context, state) => PriestProfileScreen(
            parishId: state.pathParameters['parishId']!,
            priestId: state.pathParameters['priestId']!,
          ),
        ),
        GoRoute(path: '/user/:uid', builder: (context, state) => UserProfileScreen(uid: state.pathParameters['uid']!)),
        GoRoute(path: '/page/:pageId', builder: (context, state) => ServerDrivenPageScreen(pageId: state.pathParameters['pageId']!)),
        GoRoute(
          path: '/courses/:parishId/:churchId',
          builder: (context, state) => CourseListScreen(
            parishId: state.pathParameters['parishId']!,
            churchId: state.pathParameters['churchId']!,
            churchName: state.uri.queryParameters['churchName'] ?? '',
          ),
        ),
        GoRoute(
          path: '/course/:parishId/:churchId/:courseId',
          builder: (context, state) => CourseDetailScreen(
            parishId: state.pathParameters['parishId']!,
            churchId: state.pathParameters['churchId']!,
            courseId: state.pathParameters['courseId']!,
          ),
        ),
        GoRoute(path: '/page-management', builder: (context, state) => const PageManagementScreen()),
        GoRoute(path: '/diagnostics', builder: (context, state) => const OurItemPage()),
        GoRoute(path: '/know-your-stuff', builder: (context, state) => const KnowYourStuffScreen()),
        GoRoute(path: '/events', builder: (context, state) => const EventsScreen()),
        // 2026-12-20, project owner's own ask ("every page must have a url...
        // clicking X should use the url") - this route used to ignore every
        // one of SearchScreen's 3 real optional parameters (tab/parishId/
        // parishName), which is why Browse/Parish/Shop's own search icons
        // were all still plain Navigator.push instead of a real link. Reading
        // them from query parameters here is what let those 3 call sites
        // switch over - see browse_screen.dart/parish_detail_screen.dart/
        // shop_screen.dart.
        GoRoute(
          path: '/search',
          builder: (context, state) => SearchScreen(
            initialTab: state.uri.queryParameters['tab'] ?? 'churches',
            scopeParishId: state.uri.queryParameters['parishId'],
            scopeParishName: state.uri.queryParameters['parishName'],
          ),
        ),
        GoRoute(path: '/settings', builder: (context, state) => const SettingsScreen()),
        GoRoute(path: '/my-bible-bookmarks', builder: (context, state) => const MyBibleBookmarksScreen()),
        GoRoute(path: '/my-bible-notes', builder: (context, state) => const MyBibleNotesScreen()),
        GoRoute(path: '/my-donations', builder: (context, state) => const MyDonationsScreen()),
        GoRoute(path: '/my-listings', builder: (context, state) => const MyListingsScreen()),
        GoRoute(path: '/my-orders', builder: (context, state) => const MyOrdersScreen()),
        GoRoute(path: '/my-sales', builder: (context, state) => const MySalesScreen()),
        GoRoute(path: '/shop', builder: (context, state) => const ShopScreen()),
        GoRoute(path: '/privacy-policy', builder: (context, state) => const PrivacyPolicyScreen()),
        GoRoute(
          path: '/bible',
          builder: (context, state) => BibleScreen(
            citation: state.uri.queryParameters['citation'],
            label: state.uri.queryParameters['label'],
          ),
        ),
        // The 9 real Super Admin pages reached from SuperAdminHubScreen - the
        // project owner's own ask, 2026-12-14: "I need all the links working,
        // even admin." Each wrapped in SuperAdminGate (see that file's own
        // comment) since these screens previously trusted being reached only
        // through the one gated button inside AccountScreen and never
        // checked anything themselves - a direct URL needs that same check
        // at the destination now.
        GoRoute(path: '/super-admin', builder: (context, state) => const SuperAdminGate(title: 'Super Admin', child: SuperAdminHubScreen())),
        GoRoute(path: '/super-admin/users', builder: (context, state) => const SuperAdminGate(title: 'Users', child: SuperAdminUsersScreen())),
        GoRoute(path: '/super-admin/roles', builder: (context, state) => const SuperAdminGate(title: 'Roles', child: SuperAdminPanelScreen())),
        GoRoute(path: '/super-admin/system', builder: (context, state) => const SuperAdminGate(title: 'System', child: SuperAdminSystemScreen())),
        GoRoute(path: '/super-admin/store', builder: (context, state) => const SuperAdminGate(title: 'Store', child: SuperAdminStoreScreen())),
        GoRoute(path: '/super-admin/development', builder: (context, state) => const SuperAdminGate(title: 'Development', child: SuperAdminDevelopmentScreen())),
        GoRoute(path: '/super-admin/designer', builder: (context, state) => const SuperAdminGate(title: 'Designer', child: SuperAdminDesignerScreen())),
        GoRoute(path: '/super-admin/directory', builder: (context, state) => const SuperAdminGate(title: 'Directory', child: SuperAdminDirectoryScreen())),
        GoRoute(path: '/super-admin/parishes', builder: (context, state) => const SuperAdminGate(title: 'Parishes & Churches', child: SuperAdminParishesScreen())),
        // 2026-12-27: these 4 used to be reached only by Navigator.push from
        // super_admin_hub_screen.dart, with no URL of their own - see
        // developer-site/design/page-standard.md's own "known gap" callout
        // (and AdminSectionHost's updated doc comment, widgets/super_admin_menu_widgets.dart,
        // for why its header changed too). Real GoRoutes now, same as every
        // other Super Admin tile above - subtitle text matches each tile's
        // own AdminMenuCard subtitle exactly, not a reworded copy.
        GoRoute(
          path: '/super-admin/audit-log',
          builder: (context, state) => const SuperAdminGate(
            title: 'Audit Log',
            child: AdminSectionHost(
              title: 'Audit Log',
              subtitle: 'Read-only record of every Super Admin / Developer / Designer / Auditor role grant and revoke.',
              child: AuditLogSection(),
            ),
          ),
        ),
        GoRoute(
          path: '/super-admin/logs',
          builder: (context, state) => const SuperAdminGate(
            title: 'Logs',
            child: AdminSectionHost(
              title: 'Logs',
              subtitle: 'Every crash and error the app itself caught, signed in or not - the project owner\'s own '
                  '"just go to the logs and see if all went well" ask.',
              child: LogsSection(),
            ),
          ),
        ),
        GoRoute(
          path: '/super-admin/security',
          builder: (context, state) => const SuperAdminGate(
            title: 'Security',
            child: AdminSectionHost(
              title: 'Security',
              subtitle: 'Every sign-in, failed sign-in and sign-out, plus who is on the site right now (signed in or not) '
                  'and on which page - the project owner\'s own "so that I can easy spot brut force" ask.',
              child: SecuritySection(),
            ),
          ),
        ),
        GoRoute(
          path: '/super-admin/developer-hub',
          builder: (context, state) => const SuperAdminGate(title: 'Developer Hub', child: DeveloperHubScreen()),
        ),
        // The 4 bottom-nav tabs - nested one level deeper than everything
        // else above, the one place that still needs its own preserved
        // per-branch Navigator/state (so switching Map -> Browse -> Map
        // keeps each tab's own scroll position/history intact). Its
        // `builder` is now a trivial passthrough: the outer ShellRoute's
        // own HomeShell (above) owns the Scaffold/bottom-nav/mini-player
        // chrome for EVERYTHING now, tabs included, so this no longer
        // wraps the branches in a Scaffold of its own - it just stashes
        // the live `navigationShell` where the outer HomeShell's own
        // bottom nav can reach it (see `currentTabShell`'s doc comment in
        // home_screen.dart) and returns the branches' IndexedStack as-is.
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) {
            currentTabShell = navigationShell;
            return navigationShell;
          },
          branches: [
            StatefulShellBranch(
              navigatorKey: homeBranchNavigatorKeys[0],
              // preload: true - added 2026-12-06 while chasing the church-link
              // crash above (go_router only builds a branch's own Navigator
              // the first time that tab becomes active, otherwise). Turned out
              // NOT to be the actual cause of that crash (see the long comment
              // on the `/church/:parishId/:churchId` route above for the real
              // one and how it was actually confirmed) - kept anyway since
              // it's still a real, harmless improvement: Map's Navigator (and
              // anything that expects to push onto it, like ProfileMenuButton)
              // is now available from app start instead of only after the
              // user taps the Map tab once.
              preload: true,
              routes: [GoRoute(path: '/map', builder: (context, state) => const MapScreen())],
            ),
            StatefulShellBranch(
              navigatorKey: homeBranchNavigatorKeys[1],
              routes: [
                GoRoute(
                  path: '/browse',
                  // 2026-12-23, project owner's own ask ("when I click on
                  // browse the app takes I to st jude parish, the url
                  // should be that parish not browse"). First attempt at
                  // this did the redirect from inside BrowseScreen's own
                  // build() with a post-frame `context.go()` - that never
                  // actually changed the address bar (confirmed from the
                  // project owner's own screenshot: URL still read plain
                  // "/browse" after a full restart, so it wasn't a stale-
                  // build issue). The real problem: each route's own
                  // GoRouterState always reports THAT route's own match
                  // ('/browse'), not whatever the overall current location
                  // is - so a widget-level guard checking "am I still at
                  // /browse" from inside BrowseScreen can never actually
                  // observe its own redirect having happened, and nothing
                  // in a plain build-time side effect was actually wrong
                  // syntactically, it just couldn't detect its own result.
                  // A `redirect` here is go_router's own built-in, intended
                  // way to do exactly this ("decide somewhere else before
                  // building anything"), and sidesteps that whole problem -
                  // it runs before any widget for this route is built, with
                  // its own `state` telling it the location actually being
                  // navigated to, not a widget's possibly-stale context.
                  redirect: (context, state) async {
                    // Only the bare "/browse" hit itself - not its own
                    // 'parish/:parishId' child (this redirect would
                    // otherwise also run for THAT match, since it's nested
                    // under this same GoRoute, and redirecting it back to
                    // itself would be a silent no-op at best and a loop at
                    // worst).
                    if (state.matchedLocation != '/browse') return null;
                    // Admins keep seeing the full Country/Province/Diocese/
                    // Parish hierarchy, never the shortcut - same check
                    // BrowseScreen's own isRealSuperAdminProvider makes
                    // (AuthService.isSuperAdminOrDeveloper reads the exact
                    // same isSuperAdmin/isDeveloper fields), just callable
                    // directly here without needing a BuildContext's widget
                    // tree or Riverpod's ref.
                    if (await AuthService().isSuperAdminOrDeveloper()) return null;
                    final active = await FirestoreService().getActiveParishes();
                    if (active.length != 1) return null;
                    return '/browse/parish/${active.first['id']}';
                  },
                  builder: (context, state) => const BrowseScreen(),
                  routes: [
                    // A real, child route of this same Browse branch (not
                    // the standalone top-level '/:parishSlug' route further
                    // down, which is for a bare bookmarked/shared parish
                    // link and doesn't keep any tab highlighted) - this is
                    // where the redirect above sends a non-admin visitor
                    // when there's exactly one active parish, so the
                    // address bar shows that parish's own URL while the
                    // Browse tab stays highlighted underneath - still this
                    // branch's own Navigator, just one route deeper.
                    GoRoute(
                      path: 'parish/:parishId',
                      builder: (context, state) => ParishDetailScreen(
                        parishId: state.pathParameters['parishId']!,
                        showOwnBottomNav: false,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            StatefulShellBranch(
              navigatorKey: homeBranchNavigatorKeys[2],
              routes: [GoRoute(path: '/readings', builder: (context, state) => const ReadingsScreen())],
            ),
            StatefulShellBranch(
              navigatorKey: homeBranchNavigatorKeys[3],
              routes: [
                GoRoute(
                  path: '/hymns',
                  builder: (context, state) => const HymnsScreen(),
                  routes: [
                    // The built-in PDF viewer, reached either from a hymn's
                    // "Preview" button or the audio-player dialog's "View
                    // PDF" button (see hymns_screen.dart) - url/title travel
                    // as query parameters specifically so this URL survives
                    // a refresh intact, which a route needing more than
                    // plain strings in its path/query generally can't do as
                    // cleanly.
                    GoRoute(
                      path: 'pdf',
                      // 2026-12-28 - 'context' is new: see PdfViewerScreen's
                      // own contextTitle doc comment for why. Optional and
                      // additive - the other caller of this exact screen
                      // (donation/marketplace proof-of-payment, reached by a
                      // plain Navigator.push rather than this route, see
                      // admin_panel_screen.dart) never sets it, so nothing
                      // changes there.
                      builder: (context, state) => PdfViewerScreen(
                        url: state.uri.queryParameters['url'] ?? '',
                        title: state.uri.queryParameters['title'] ?? '',
                        contextTitle: state.uri.queryParameters['context'],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        // A bare parish link, e.g. catholicsa.co.za/st-jude-parish - shown
        // standalone, same as the church link above now that it's a plain
        // route too (2026-12-06 - see its own long comment). Registered
        // LAST deliberately: go_router tries routes in list order and this
        // single-segment wildcard would otherwise swallow /map, /browse,
        // /readings, /hymns, /about, and everything else above before any
        // of them got a chance to match.
        GoRoute(
          path: '/:parishSlug',
          builder: (context, state) => ParishDetailScreen(parishId: state.pathParameters['parishSlug']!),
        ),
      ],
    ),
  ],
  // errorBuilder - added 2026-12-06, project owner's own ask ("Please add
  // logs so that we can see where the issue is at"). `debugLogDiagnostics`
  // above turned out not to help on its own: it relies on dart:developer's
  // log(), which a deployed release web build quietly does nothing with -
  // nobody, not even this bot reading the browser's own console directly,
  // ever saw a single line from it. A plain print() does reach the
  // browser console in this same release build (the Firebase SDK's own
  // [debug]/[warn] lines prove that), so this uses that instead: whenever
  // go_router can't open a page, this prints the exact URL it tried and
  // the real error, then shows the normal "Page Not Found" text plus a
  // short note that it's been logged - so a screenshot of the
  // page AND a look at the console together finally tell the whole story
  // next time, instead of needing another guess.
  errorBuilder: (context, state) {
    // ignore: avoid_print
    print('[CatholicSA routing error] location="${state.uri}" error=${state.error}');
    return Scaffold(
      appBar: AppBar(title: const Text('Page Not Found')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${state.error}'),
              const SizedBox(height: 12),
              const Text(
                'This has been logged to the browser console (F12 -> Console) with the full URL and error.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.black54, fontSize: 12),
              ),
              const SizedBox(height: 16),
              TextButton(onPressed: () => context.go('/'), child: const Text('Home')),
            ],
          ),
        ),
      ),
    );
  },
  );
}

Color _parseHexColor(String hex, Color fallback) {
  try {
    final cleaned = hex.replaceAll('#', '');
    return Color(int.parse('FF$cleaned', radix: 16));
  } catch (_) {
    return fallback;
  }
}

class CatholicSAApp extends ConsumerWidget {
  const CatholicSAApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokensAsync = ref.watch(designTokensProvider);
    final brandingAsync = ref.watch(brandingProvider);
    // Accessibility text size (2026-12-23) - unlike the two above, this one
    // is meant to be felt instantly, not just after a restart; see
    // appearance_settings_provider.dart.
    final textScale = ref.watch(textScaleProvider);
    const defaultAccent = Color(0xFFA9822F); // brass
    const defaultStone = Color(0xFF324054);
    const defaultPaper = Color(0xFFE9E2D0);

    final accent = tokensAsync.maybeWhen(
      data: (t) => _parseHexColor(t['accentColor'] ?? '', defaultAccent),
      orElse: () => defaultAccent,
    );
    final cornerRadius = tokensAsync.maybeWhen(
      data: (t) => (t['cornerRadius'] as num?)?.toDouble() ?? 8.0,
      orElse: () => 8.0,
    );

    final appName = brandingAsync.maybeWhen(
      data: (b) => b['appName'] ?? 'CatholicSA',
      orElse: () => 'CatholicSA',
    );

    return MaterialApp.router(
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      // routerConfig replaces home: - routing/navigation now flows
      // through appRouter (defined above, built once at module load, not
      // rebuilt on every CatholicSAApp rebuild - recreating the GoRouter
      // itself on every design-token/branding update would destroy all
      // navigation state, so it deliberately lives outside this build
      // method).
      routerConfig: appRouter,
      title: appName,
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        // Applies the chosen text size app-wide, overriding the device/
        // browser's own text-scale setting with the person's in-app
        // choice (same override approach as before this field existed -
        // there wasn't one - just now driven by textScaleProvider instead
        // of always being the system default).
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
          child: DeveloperDebugOverlay(child: child ?? const SizedBox.shrink()),
        );
      },
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          primary: defaultStone,
          secondary: accent,
        ),
        scaffoldBackgroundColor: defaultPaper,
        useMaterial3: true,
        cardTheme: CardThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(cornerRadius))),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(cornerRadius))),
        ),
      ),
    );
  }
}
