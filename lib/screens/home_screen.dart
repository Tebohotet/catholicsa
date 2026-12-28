import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import 'package:efunda_chat/efunda_chat.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/firestore_service.dart';
import '../services/presence_service.dart';
import '../services/security_log_service.dart';
import '../theme/app_theme.dart';
import '../services/hymn_player_service.dart';
import '../providers/page_diagnostics_provider.dart';
import '../providers/page_help_menu.dart';
import '../providers/page_header.dart';
import '../diagnostics/page_registry.dart';
import '../widgets/side_rails.dart';
import '../widgets/rail_panels.dart';
import '../widgets/page_help_content.dart';
import '../widgets/app_page_header.dart' show kInlineAppPageHeaderOffset;
import 'map_screen.dart' show mapIsShowingMapNotifier;
import '../app.dart';

/// One real Navigator per bottom-nav tab - built and owned by go_router's
/// `StatefulShellRoute` (see app.dart's router config). Kept as
/// package-level keys, not private to anything, so app.dart's
/// `StatefulShellBranch` definitions can reach the exact same keys.
final List<GlobalKey<NavigatorState>> homeBranchNavigatorKeys =
    List.generate(4, (_) => GlobalKey<NavigatorState>());

/// The Navigator the OUTER shell below owns - every page in the app other
/// than the 4 tab roots (Account, Settings, Church, Parish, Super Admin,
/// Bible, literally everything) lives on this one shared stack, nested
/// alongside the StatefulShellRoute itself - see app.dart's own comment on
/// why this one `ShellRoute` now wraps both.
final GlobalKey<NavigatorState> appShellNavigatorKey = GlobalKey<NavigatorState>();

/// Handed to `_HomeShellState` by the StatefulShellRoute's own builder (see
/// app.dart) purely so the persistent bottom nav bar - which lives up in
/// the OUTER shell now, not inside the StatefulShellRoute itself - can
/// still ask "please reset Browse back to its own root" the same way the
/// old single-shell version could. Null whenever the StatefulShellRoute
/// isn't the thing currently on top (e.g. while looking at Account or a
/// Church page) - there's nothing to reset in that case, a plain
/// `context.go('/map')` (etc.) is the right thing to do instead, see
/// `_HomeShellState._onDestinationSelected` below.
StatefulNavigationShell? currentTabShell;

/// 2026-12-20, project owner's own ask ("every page must have a url, the
/// back button must work well... please add all the Nav's to every page").
/// Until this round, only the 4 bottom-nav tabs lived inside one shared,
/// persistent bottom nav bar - every other screen in the app (Account,
/// Settings, Church, Parish, Super Admin, the Bible reading view, and
/// dozens more) was its own plain top-level page with its own hand-copied
/// `bottomNavigationBar: NavigationBar(...)` block (or, on several of
/// them, none at all - see the project owner's own screenshot of the
/// Bible reading page with no nav bar showing). That split is also what
/// caused the real bug on Browse's own back button (item 5): a screen
/// embedded directly in place of something else, with no real "back" to
/// go to, still rendered an unconditional back arrow because each screen
/// guarded that differently (or not at all).
///
/// The fix: one single `ShellRoute` (see app.dart) now wraps literally
/// every route in the app - the 4-tab `StatefulShellRoute` AND every
/// other page - so there is exactly one bottom nav bar, built once, here,
/// and every other screen's own copy of that bar (and the
/// `showOwnBottomNav`/`bibleShowsOwnBottomNav` flags that existed purely
/// to avoid showing two of them at once) could be deleted outright - see
/// church_detail_screen.dart / parish_detail_screen.dart / bible_screen.dart
/// for what that cleanup removed. One shared Navigator (`appShellNavigatorKey`
/// above) also means `Navigator.canPop(context)` finally means the same
/// thing everywhere, so a screen's own back arrow can just check that
/// once, consistently, instead of each screen inventing its own rule.
///
/// Ticks on any push/pop/remove/replace in ANY Navigator in the app -
/// go_router applies the same `observers` list (see app.dart's
/// `GoRouter(observers: ...)`) to every Navigator it builds, so one
/// shared observer here covers it all with no per-tab wiring needed.
final ValueNotifier<int> homeNavChangeTick = ValueNotifier(0);

class HomeNavObserver extends NavigatorObserver {
  void _tick() {
    // Deferred to after the current frame - a NavigatorObserver callback
    // can fire *during* an ancestor's build, and updating a listener
    // synchronously then throws "setState() or markNeedsBuild() called
    // during build".
    WidgetsBinding.instance.addPostFrameCallback((_) => homeNavChangeTick.value++);
  }

  @override
  void didPush(Route route, Route? previousRoute) => _tick();
  @override
  void didPop(Route route, Route? previousRoute) => _tick();
  @override
  void didRemove(Route route, Route? previousRoute) => _tick();
  @override
  void didReplace({Route? newRoute, Route? oldRoute}) => _tick();
}

/// Which of the 4 main tabs a path logically belongs to, or null for
/// everything else (Account, Settings, Church, Parish, Super Admin, and
/// so on). There's no single "correct" tab for most of those - Browse's
/// own Province/Diocese/Parish drill-down and Readings' own Bible links
/// are the closest things to an argument either way - so rather than
/// guess, the bottom nav just keeps showing whichever of the 4 real tabs
/// was last genuinely visited (see `_HomeShellState._tabIndexForPath`
/// below for where that "last one wins" rule is applied) until the
/// person taps back to one of them directly.
int? _realTabIndexForPath(String path) {
  if (path.startsWith('/map')) return 0;
  if (path.startsWith('/browse')) return 1;
  if (path.startsWith('/readings')) return 2;
  if (path.startsWith('/hymns')) return 3;
  return null;
}

/// The persistent shell every single page in the app now lives inside -
/// handed `child` by the OUTER `ShellRoute` in app.dart (not a
/// `StatefulNavigationShell` any more - that's one level further in now,
/// see `currentTabShell` above). Provides the one real bottom nav bar,
/// the mini hymn-player bar above it, and nothing else - no floating
/// profile button any more (every page now embeds its own, in its own
/// header, the same uniform `QuickNavIcons` + `ProfileMenuButton` row
/// Browse/Readings/Hymns already had - Map was the one holdout, see
/// map_screen.dart's own header).
class HomeShell extends StatefulWidget {
  final Widget child;
  const HomeShell({super.key, required this.child});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _lastRealTabIndex = 0; // Map, same sensible default as before.
  // 2026-12-23 (project owner's own screenshot: the OLD Church detail
  // header - banner photo and all - still showing above Chat's own real
  // "Chat" header after navigating there). Used to be tracked as
  // `int? _lastHeaderRealIndex`, keyed off realIndex alone - that caught
  // every transition involving a real tab (0-3) fine, but missed the
  // specific case this bug needs: leaving ONE non-tab page (Church
  // detail, realIndex null) for ANOTHER non-tab page that doesn't
  // register its own header (Chat, also realIndex null). realIndex
  // itself never changes in that case (null -> null), so the old
  // `realIndex != _lastHeaderRealIndex` check never fired and
  // currentPageHeader just kept whatever Church detail's own
  // PageHeaderRegistrar had registered, forever - HomeShell's external
  // header slot had no reason to know Chat wasn't going to overwrite it.
  // Tracking the full path instead of just the tab index catches this
  // too: ANY real navigation now clears the slot first, and whichever
  // new page DOES use PageHeaderRegistrar (Map/Browse/Readings/Hymns/
  // Church/Parish/Province/Diocese) simply re-registers its own header a
  // moment later via its own postFrameCallback, same as before - a page
  // that doesn't use it (Chat and the rest) now correctly shows nothing
  // in this external slot instead of a stale leftover from wherever the
  // person was before.
  String? _lastHeaderPath;
  String? _lastTrackedPath;
  Timer? _presenceHeartbeat;

  @override
  void initState() {
    super.initState();
    // Covers the case where someone already signed in during a previous
    // session and just reopened the app - requestPermission() is safe to
    // call repeatedly, it won't re-prompt if the person already answered.
    NotificationService().requestPermissionAndSaveToken();
    NotificationService().listenForForegroundMessages((message) {
      final title = message.notification?.title;
      final body = message.notification?.body;
      if (title == null && body == null) return;
      rootScaffoldMessengerKey.currentState?.showSnackBar(SnackBar(
        content: Text([title, body].where((s) => s != null).join(' — ')),
        duration: const Duration(seconds: 4),
      ));
    });
    _showPendingPopups();
    // Item 9 ("last-seen/last-page/online-status tracking") - HomeShell
    // wraps literally every page in the app (see this class's own doc
    // comment above), so it's already always mounted for the whole
    // session, making it the one safe place for a heartbeat that keeps
    // `lastSeen` fresh even while someone just sits reading one page
    // (Readings, Bible) without navigating anywhere - the path-change
    // touch in build() below wouldn't fire again on its own in that case.
    // See PresenceService's own doc comment for the full picture.
    _presenceHeartbeat = Timer.periodic(const Duration(minutes: 2), (_) {
      if (_lastTrackedPath != null) PresenceService.touch(_lastTrackedPath!);
    });
  }

  @override
  void dispose() {
    _presenceHeartbeat?.cancel();
    super.dispose();
  }

  // A popup is a genuinely different thing from the SnackBar above - an
  // interrupting dialog the person has to actively dismiss, for
  // broadcasts configured with channels.popup (e.g. the welcome
  // message), rather than a passive toast for a live push arriving while
  // the app's already open.
  Future<void> _showPendingPopups() async {
    final popups = await FirestoreService().getPendingPopups();
    for (final popup in popups) {
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: AppColors.paper,
          title: Text(popup['title'] ?? '', style: const TextStyle(fontFamily: appSerif, fontSize: 18)),
          content: Text(popup['body'] ?? ''),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      await FirestoreService().dismissPopup(popup['id']);
    }
  }

  // "On every page, I need to see if I press it, all the tests are done" -
  // the project owner's own ask (2026-12-13). Registers whichever of the 4
  // tabs' diagnostics is current, same convention as before - only now
  // driven by the URL path rather than a branch index that only existed
  // while that tab was literally on screen.
  void _syncDiagnosticsForTab(int index) {
    switch (index) {
      case 0:
        registerPageDiagnostics('Map', mapDiagnostics());
        break;
      case 1:
        registerPageDiagnostics('Browse', browseDiagnostics());
        break;
      case 2:
        registerPageDiagnostics('Readings', readingsDiagnostics());
        break;
      case 3:
        registerPageDiagnostics('Hymns', hymnsDiagnostics());
        break;
    }
  }

  // Help/drill-down rail content (2026-12-23) - same "HomeShell decides,
  // driven by the current tab" pattern as _syncDiagnosticsForTab right
  // above, for the same reason: the 4 tabs stay alive in the background
  // once built (StatefulShellRoute doesn't dispose a tab just because
  // you switched away), so a one-time registration from each screen's own
  // initState would go stale the moment a different tab overwrote the
  // same shared notifier. Map and Browse register their own real content
  // now too (2026-12-25, see below) - until then they had nothing
  // registered at all, so switching to either just cleared the rail back
  // to its empty state instead of showing a leftover Readings/Hymns menu.
  //
  // 2026-12-25 fix - [index] is now `int?` and this is called from the
  // unconditional path-change block below (same one _syncHeaderForTab
  // uses), not just the "realIndex changed" block _syncDiagnosticsForTab
  // still uses. Found via the project owner's own screenshots: Chat and
  // Account both showed the exact same leftover Hymns item, because this
  // function used to only ever run for the 4 real tabs - navigating to
  // ANY non-tab page (null index: Account, Chat, Settings, a Church, ...)
  // never called it at all, so whichever tab you'd visited last just
  // stayed registered forever. Running it on every real path change means
  // the `default` case below now actually fires the moment you leave the
  // 4 tabs, clearing the rail immediately - PageHelpMenuRegistrar
  // (page_help_menu.dart) is what lets a non-tab screen then re-register
  // its own real content a frame later, exactly as PageHeaderRegistrar
  // already does for headers.
  void _syncHelpMenuForTab(int? index, BuildContext context) {
    switch (index) {
      case 0:
        registerPageHelpMenu('Map', mapHelpItems(context), summary: mapHelpSummary, docsUrl: mapHelpDocsUrl);
        break;
      case 1:
        registerPageHelpMenu('Browse', browseHelpItems(context), summary: browseHelpSummary, docsUrl: browseHelpDocsUrl);
        break;
      case 2:
        registerPageHelpMenu('Readings', readingsHelpItems(context), summary: readingsHelpSummary, docsUrl: readingsHelpDocsUrl);
        break;
      case 3:
        registerPageHelpMenu('Hymns', hymnsHelpItems(context), summary: hymnsHelpSummary, docsUrl: hymnsHelpDocsUrl);
        break;
      default:
        clearPageHelpMenu();
    }
  }

  // Full-width page header (2026-12-23, project owner's own ask: "I want
  // the top nav like the bottom nav, content inside. help, screen, and
  // chat, on that space"). Unlike _syncDiagnosticsForTab/_syncHelpMenuForTab
  // above, there's no single static function this can call per tab -
  // Map's header alone reads live fields off _MapScreenState (location
  // permission, whether the map is currently shown) and calls its own
  // instance methods, so only that screen itself can build it. Each of
  // the 4 main tabs registers its OWN header directly from its own
  // build() instead (see page_header.dart's own doc comment on scope).
  //
  // 2026-12-23, project owner's own repro: tap from Map over to Browse
  // (the single-active-parish case, where Browse's own tab root is really
  // ParishDetailScreen reached through app.dart's '/browse' redirect) and
  // Map's own header ("Find a Church"/"Use my location") stays stuck on
  // screen, with Browse's real content underneath it. This used to only
  // clear the slot when leaving to a NON-tab page (index == null), on the
  // assumption that switching to any of the 4 real tabs always re-registers
  // its own header fast enough to simply overwrite the old one - true for
  // the plain hierarchy view, but ParishDetailScreen's own header sits
  // behind a FutureBuilder (it waits on its own Firestore fetch before
  // anything, registrar included, is even in the tree), so there's a real
  // window where the OLD tab's header is still the last thing registered.
  // Clearing unconditionally on every real tab change closes that window
  // instead of relying on a race: worst case a one-frame blank gap while
  // the new tab's own PageHeaderRegistrar catches up, never a stuck wrong
  // header.
  void _syncHeaderForTab(int? index) => clearPageHeader();

  // Tapping a destination that's already the real current tab resets that
  // tab's own history back to its root (go_router's documented way to do
  // this - the StatefulShellRoute equivalent of popUntil((r) => r.isFirst)),
  // using whichever `StatefulNavigationShell` last stashed itself in
  // `currentTabShell` (see that variable's own doc comment). Tapping a
  // *different* tab, or tapping one while on some other page entirely
  // (Account, a Church, anything not one of the 4), is just a plain
  // navigation to that tab's own URL - there's no tab-local history to
  // reset in either of those cases.
  void _onDestinationSelected(int i) {
    const paths = ['/map', '/browse', '/readings', '/hymns'];
    final shell = currentTabShell;
    if (shell != null && shell.currentIndex == i) {
      shell.goBranch(i, initialLocation: true);
    } else {
      context.go(paths[i]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final path = GoRouterState.of(context).uri.path;
    // 2026-12-25, project owner's own screenshots (two chat panes open at
    // once, the same conversation in both): the Chat rail is HomeShell's
    // own persistent chrome, so it stays mounted - and open, by its own
    // unread-count rule - no matter what page you're actually on,
    // including the real Chat pages themselves. Opening a conversation
    // through chat_home_screen.dart's own inbox (or "Get help") pushes the
    // real /chat/:id page full-width; the rail's own ChatRailContent keeps
    // whatever conversation IT last had open entirely separately (its own
    // local State, see rail_panels.dart), so the two have no way to know
    // they're showing the same thread and nothing stops both happening at
    // once. Same fix shape as mapIsShowingMapNotifier for Map just below -
    // there's never a good reason to show a shortcut to the very screen
    // that's already open full-width.
    final onChatRoute = path == '/chat' || path.startsWith('/chat/');
    const chatPagesWithAppHeader = {'/chat', '/chat/help', '/chat/helpdesk', '/chat/reports', '/chat/legal'};
    final chatDrawsOwnHeader = onChatRoute && !chatPagesWithAppHeader.contains(path);
    // 2026-12-27 - see chatOwnChromeActive's own doc comment
    // (providers/page_header.dart): republishes this same bool somewhere
    // DeveloperDebugOverlay (which sits outside this whole Router tree) can
    // actually read it from. setNotifierSafely, not a raw assignment like
    // activeTabIndex just below - DeveloperDebugOverlay sits ABOVE this
    // whole shell (an already-built ancestor by the time this build runs),
    // not a not-yet-built descendant, so notifying it synchronously here
    // would be the exact "setState()/markNeedsBuild() called during build"
    // trap setNotifierSafely's own doc comment (page_header.dart) exists to
    // avoid.
    setNotifierSafely(chatOwnChromeActive, chatDrawsOwnHeader);
    final realIndex = _realTabIndexForPath(path);
    // Set synchronously, every build (not deferred) - see activeTabIndex's
    // own doc comment in page_header.dart for why this exists: each of the
    // 4 tabs' build() can fire even while backgrounded, so they each check
    // this value before actually registering their header, to make sure
    // only the genuinely visible one wins.
    activeTabIndex.value = realIndex;
    if (realIndex != null && realIndex != _lastRealTabIndex) {
      _lastRealTabIndex = realIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncDiagnosticsForTab(realIndex);
      });
    }
    if (path != _lastHeaderPath) {
      _lastHeaderPath = path;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _syncHeaderForTab(realIndex);
          // 2026-12-25 - moved here from the realIndex-gated block above
          // (see _syncHelpMenuForTab's own doc comment on why): this now
          // runs on every real path change, tab or not, so leaving the 4
          // tabs for any non-tab page clears the rail immediately instead
          // of leaving that tab's help menu stuck on screen forever.
          _syncHelpMenuForTab(realIndex, context);
        }
      });
    }
    final displayIndex = realIndex ?? _lastRealTabIndex;

    // Item 9 ("last-page tracking") - build() already recomputes `path`
    // on every real navigation (HomeShell wraps every page, so it rebuilds
    // whenever GoRouterState's own dependency changes), so this is the
    // simplest reliable hook for "what page is this person on right now" -
    // no separate NavigatorObserver/route-settings plumbing needed. Only
    // fires when the path actually changed, not on every unrelated
    // rebuild of this widget.
    if (path != _lastTrackedPath) {
      _lastTrackedPath = path;
      WidgetsBinding.instance.addPostFrameCallback((_) => PresenceService.touch(path));
      // Security audit (security_log_service.dart) - same hook, but with
      // no signed-in check: PresenceService.touch() above deliberately
      // only ever tracks signed-in accounts, so this is the one place that
      // also sees an unidentified visitor and which page they're on.
      WidgetsBinding.instance.addPostFrameCallback((_) => SecurityLogService.recordPageView(path));
      // 2026-12-27, project owner's own report ("This help doesn't close
      // even if the screen changes. Auto close for it") - same hook again:
      // a real navigation happened, so if RailQuickButtons' phone-mode
      // Help/Chat sheet (side_rails.dart) is currently open, close it
      // rather than leave it floating over whatever page the person
      // actually meant to go look at. See closeOpenRailQuickSheet's own
      // doc comment (providers/page_header.dart) for the full shape.
      final closeQuickSheet = closeOpenRailQuickSheet.value;
      if (closeQuickSheet != null) {
        closeOpenRailQuickSheet.value = null;
        WidgetsBinding.instance.addPostFrameCallback((_) => closeQuickSheet());
      }
    }

    // A Column, not just the NavigationBar directly - the mini
    // hymn-player bar sits directly above the nav bar whenever a hymn is
    // loaded, and disappears entirely the instant nothing's playing
    // (AnimatedBuilder listens to HymnPlayerService.instance, a
    // ChangeNotifier, so this rebuilds on its own the moment
    // play/pause/stop happens anywhere in the app).
    final navAndHymnBar = AnimatedBuilder(
      animation: HymnPlayerService.instance,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (HymnPlayerService.instance.hasTrack) const _MiniHymnPlayerBar(),
          NavigationBar(
            selectedIndex: displayIndex,
            onDestinationSelected: _onDestinationSelected,
            destinations: const [
              NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'Map'),
              NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore), label: 'Browse'),
              NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Readings'),
              NavigationDestination(icon: Icon(Icons.library_music_outlined), selectedIcon: Icon(Icons.library_music), label: 'Hymns'),
            ],
          ),
        ],
      ),
    );

    return Scaffold(
      // Rails-only-in-the-middle-band layout (2026-12-23, project owner's
      // own ask, 3rd pass on this exact area: "look at the nav bars they
      // are cutting, I need them full... full window width... I want the
      // top nav like the bottom nav, content inside. help, screen, and
      // chat, on that space"). Confirmed via AskUserQuestion: the header
      // bar and the bottom nav bar should BOTH span the full window width,
      // edge to edge, with the Help/Chat rails running only in the band
      // between them - not the full window height like the previous two
      // rounds had it.
      //
      // The real obstacle: a page's own header was always built INLINE,
      // as the first child of that page's own body - there was no way for
      // HomeShell to pull it out on its own. Fixed by having each of the
      // 4 main tabs (Map/Browse/Readings/Hymns - see page_header.dart's
      // own doc comment on why only these 4 so far, and why it's each
      // screen's own job to register, not a single function HomeShell can
      // call per tab the way _syncDiagnosticsForTab/_syncHelpMenuForTab
      // do) register its own header widget instead of rendering it
      // in-place; HomeShell renders whatever's registered here, full
      // width, ABOVE the rails row, and the bottom nav bar goes back in
      // Scaffold's own bottomNavigationBar slot (which is always full
      // width by definition - no manual alignment trick needed for it any
      // more). Every other screen not yet migrated (Parish/Church/Diocese/
      // Province detail, Account, Settings, etc.) has nothing registered,
      // so this slot renders nothing and that screen's own inline header
      // still shows inside the narrower rails row, same as before this
      // round - see page_header.dart for the honest scope note.
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: ValueListenableBuilder<Widget?>(
              valueListenable: currentPageHeader,
              builder: (context, header, _) => header ?? const SizedBox.shrink(),
            ),
          ),
          Expanded(
            // Side rails (2026-12-23, project owner's own plan: help/
            // drill-down on the left, chat shortcut on the right, both
            // collapsible, "so the screen looks clean"). Wide screens get
            // the persistent rails, now confined to this middle band only;
            // narrower ones (most phones) get the same content through two
            // small on-demand buttons instead - see side_rails.dart for why
            // a permanent rail doesn't work there.
            // 2026-12-23 fix, project owner's own repro ("full screen then
            // no going back, nav bar now is faulty" - a fresh screenshot
            // showed a stale header, a missing bottom nav bar, the works):
            // the very first version of this fullscreen fix swapped this
            // whole slot between `Row(...Expanded(child: widget.child)...)`
            // and plain `widget.child` depending on
            // fullScreenRailsHiddenForTab. That moves widget.child to a
            // different depth/parent chain the instant fullscreen toggles -
            // Flutter can't match that up with the previous frame, so it
            // tears down and rebuilds the ENTIRE tab/navigation subtree
            // underneath (every tab's own State, go_router's own
            // StatefulNavigationShell bookkeeping, all of it) rather than
            // just resizing a sibling. Fixed by never moving widget.child
            // at all: it stays the Row's middle Expanded child (or the
            // Stack's first child) in every single state this slot can be
            // in - fullscreen only ever swaps a SIBLING for
            // SizedBox.shrink(), which Flutter can resize around safely.
            // 2026-12-23, project owner's own ask, verbatim: "I don't like
            // this moving when the chat is open, can't we use hide and
            // show, than to move staff around, it is hurting my brain." -
            // this wide-mode slot used to be a Row with the rails as real
            // flex siblings of the content, so opening/closing either one
            // physically reflowed and resized widget.child out from under
            // whatever the person was reading. Changed to a Stack instead:
            // widget.child now always gets the FULL width of this slot,
            // every time, rail state or no - the rails just paint on top of
            // it, flush to their own edge, the same "floats over, doesn't
            // push" behaviour the narrow/phone layout below already had via
            // RailQuickButtons. A rail that's actually expanded will visibly
            // sit over the outer edge of the content while it's open (by
            // design - that's what "hide and show" means here, as opposed
            // to "resize"), but nothing underneath ever shifts position.
            child: context.isWideForRails
                ? Stack(
                    children: [
                      Positioned.fill(child: widget.child),
                      // 2026-12-23, project owner's own ask ("no need to
                      // show empty tile"): Map/Browse have nothing
                      // registered here (see _syncHelpMenuForTab's own
                      // default case) - rather than show the rail with its
                      // "Nothing to drill into on this page yet." empty
                      // state, skip rendering it at all on those pages.
                      // Also hidden while this tab wants fullscreen (see
                      // this Expanded's own doc comment above) - same "no
                      // going back" fix, same reasoning: swap for
                      // SizedBox.shrink(), never touch widget.child's own
                      // position above.
                      // 2026-12-27, project owner's own report ("Fix the side
                      // panels to match other pages not to go to the top,
                      // check that in all the pages") - 2026-12-26's fix
                      // right below only ever covered efunda_chat's own
                      // bare-chrome pages. Every other screen that draws
                      // AppPageHeader inline rather than through
                      // PageHeaderRegistrar's own above-the-Stack slot (see
                      // kInlineAppPageHeaderOffset's own doc comment,
                      // app_page_header.dart, for the full confirmed list)
                      // left this rail starting at the very top of the Stack
                      // too - which, since this Positioned paints AFTER
                      // widget.child, visually covers that page's own back
                      // button and logo whenever the rail is expanded.
                      // currentPageHeader is null on exactly those pages
                      // (they never call PageHeaderRegistrar - see that
                      // notifier's own doc comment, providers/page_header.dart),
                      // so it doubles as "does this page already have a
                      // header rendered above me" without a second,
                      // separate registration just for this. Listening here
                      // (not just reading .value once) matters: that
                      // notifier is set a frame after the new page's own
                      // build, same timing currentPageHelpMenu below already
                      // needs its own ValueListenableBuilder for - reading
                      // it once here would show the previous page's stale
                      // value for that one frame.
                      ValueListenableBuilder<Widget?>(
                        valueListenable: currentPageHeader,
                        builder: (context, registeredHeader, _) => Positioned(
                        left: 0,
                        // 2026-12-26, project owner's own report ("the help
                        // goes up to the top"): a conversation and the other
                        // efunda_chat pages draw their own header inside the
                        // page, so the Help rail starts under it rather than
                        // beside it, over its back button. Chat pages with
                        // this app's own header (/chat, Get help, Helpdesk,
                        // Reports, Legal) put it in the slot above instead.
                        top: chatDrawsOwnHeader
                            ? (Theme.of(context).appBarTheme.toolbarHeight ?? kToolbarHeight)
                            : (registeredHeader == null ? kInlineAppPageHeaderOffset : 0.0),
                        bottom: 0,
                        child: ValueListenableBuilder<int?>(
                          valueListenable: fullScreenRailsHiddenForTab,
                          builder: (context, fsTab, _) {
                            if (fsTab != null && fsTab == realIndex) return const SizedBox.shrink();
                            return ValueListenableBuilder<bool>(
                              // 2025-12-26, project owner's own ask: no
                              // room for this while the actual map is on
                              // screen - only once "Hide map" switches to
                              // the plain list view is there real space for
                              // it. Only matters when realIndex == 0 (Map);
                              // every other tab/page ignores this value
                              // entirely, so a stale reading from Map never
                              // hides Help anywhere else.
                              valueListenable: mapIsShowingMapNotifier,
                              builder: (context, mapShown, _) {
                                if (realIndex == 0 && mapShown) return const SizedBox.shrink();
                                return ValueListenableBuilder<PageHelpMenu?>(
                                  valueListenable: currentPageHelpMenu,
                                  builder: (context, menu, _) {
                                    // 2026-12-25 - was menu.items.isEmpty; see
                                    // PageHelpMenu.hasContent's own doc
                                    // comment (page_help_menu.dart) for why a
                                    // summary-only page (Map/Browse) needs to
                                    // count too.
                                    if (menu == null || !menu.hasContent) return const SizedBox.shrink();
                                    // 2025-12-26, project owner's own ask
                                    // ("hide the help on load") - starts
                                    // collapsed now, same as Chat already
                                    // did by unread count; opens only once
                                    // the person taps the tab themselves.
                                    return const CollapsibleSideRail(
                                      title: 'Help',
                                      icon: Icons.help_outline,
                                      initiallyCollapsed: true,
                                      child: HelpRailContent(),
                                    );
                                  },
                                );
                              },
                            );
                          },
                        ),
                      )),
                      // Same ask, the sign-in half of it ("hide it, when
                      // the user clicks on it prompt them to sign in"): a
                      // signed-out visitor can't use the conversation list
                      // anyway, so this rail stays in its collapsed,
                      // tab-only form for them - tapping it opens Account's
                      // own sign-in form (same destination every other
                      // "Sign in" in the app already uses) instead of
                      // expanding into content they'd just see a
                      // "sign in to see your messages" placeholder in. Also
                      // hidden during fullscreen, same reasoning as Help.
                      Positioned(
                        right: 0,
                        top: 0,
                        bottom: 0,
                        child: ValueListenableBuilder<int?>(
                          valueListenable: fullScreenRailsHiddenForTab,
                          builder: (context, fsTab, _) {
                            if (fsTab != null && fsTab == realIndex) return const SizedBox.shrink();
                            // 2026-12-25 - see onChatRoute's own doc comment
                            // above: never show this shortcut to Chat while
                            // a real Chat page is already the thing on
                            // screen.
                            if (onChatRoute) return const SizedBox.shrink();
                            return StreamBuilder<User?>(
                              stream: AuthService().authStateChanges,
                              initialData: AuthService().currentUser,
                              builder: (context, snap) {
                                final signedIn = snap.data != null;
                                // 2026-12-23, project owner's own ask ("hide
                                // the chat on map unless there is a message")
                                // - this rail used to always start expanded
                                // for anyone signed in, regardless of whether
                                // there was anything new to actually look at,
                                // which is exactly what ate width on every
                                // page (Map included) for no reason. Starts
                                // collapsed now unless efunda_chat's own
                                // unread count says otherwise - see
                                // CollapsibleSideRail's own initiallyCollapsed
                                // field for how a later message (arriving
                                // while this is already mounted) still opens
                                // it, same as a fresh mount would.
                                // 2026-12-24, project owner's own ask: a
                                // signed-out visitor used to still see this
                                // rail's collapsed tab (locked, "Sign in to
                                // chat" on tap) - removed entirely for them
                                // now instead, rather than shown then
                                // immediately refused. Signed-in behaviour
                                // (collapsed/expanded by unread count) is
                                // unchanged.
                                if (!signedIn) return const SizedBox.shrink();
                                return StreamBuilder<int>(
                                  stream: EfundaChat.service.unreadTotal(),
                                  initialData: 0,
                                  builder: (context, unreadSnap) {
                                    final hasUnread = (unreadSnap.data ?? 0) > 0;
                                    return CollapsibleSideRail(
                                      title: 'Chat',
                                      icon: Icons.chat_bubble_outline,
                                      onRight: true,
                                      initiallyCollapsed: !hasUnread,
                                      // 2026-12-25: efunda_chat 0.2.0's own
                                      // ChatShortcut - belt-and-braces
                                      // alongside onChatRoute above (which
                                      // already hides this whole rail on any
                                      // /chat/* route by address): this also
                                      // hides it the moment efunda_chat
                                      // itself reports a full chat page open
                                      // ANYWHERE (e.g. one pushed from a
                                      // place this app's own path-check
                                      // doesn't know about), without needing
                                      // every such place to be listed here.
                                      child: const ChatShortcut(child: ChatRailContent()),
                                    );
                                  },
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  )
                : Stack(
                    children: [
                      widget.child,
                      ValueListenableBuilder<int?>(
                        valueListenable: fullScreenRailsHiddenForTab,
                        builder: (context, fsTab, _) {
                          if (fsTab != null && fsTab == realIndex) return const SizedBox.shrink();
                          return ValueListenableBuilder<bool>(
                            valueListenable: mapIsShowingMapNotifier,
                            builder: (context, mapShown, _) {
                              return ValueListenableBuilder<PageHelpMenu?>(
                                valueListenable: currentPageHelpMenu,
                                builder: (context, menu, _) => StreamBuilder<User?>(
                                  stream: AuthService().authStateChanges,
                                  initialData: AuthService().currentUser,
                                  builder: (context, snap) {
                                    final signedIn = snap.data != null;
                                    // Same Map-only "no room while the map
                                    // itself is on screen" rule as the
                                    // wide-screen rail above.
                                    final helpAllowed = !(realIndex == 0 && mapShown);
                                    return RailQuickButtons(
                                      helpContent: const HelpRailContent(),
                                      // 2026-12-25 - see ChatRailContent.
                                      // closesOnOpen's own doc comment: this
                                      // is the on-demand bottom sheet, not
                                      // the permanent rail, so opening a
                                      // conversation here should close the
                                      // sheet and hand off to the real page
                                      // instead of swapping content inside
                                      // an already-open sheet. Also wrapped
                                      // in ChatShortcut (efunda_chat 0.2.0):
                                      // if some OTHER full chat page opens
                                      // while this sheet happens to be open
                                      // (e.g. a chat notification tapped
                                      // behind it), onFullPage closes the
                                      // sheet the same way closesOnOpen does.
                                      //
                                      // 2026-12-28, project owner's own
                                      // report, still reproducing after the
                                      // closesOnOpen push-before-pop fix
                                      // ("I select a person on mobile ...
                                      // the app becomes just white") - this
                                      // used to be a raw Navigator.of(context)
                                      // .pop(), which always closes whatever
                                      // is CURRENTLY ON TOP of this app's one
                                      // Navigator. ChatShortcut only calls
                                      // onFullPage once ChatPresence sees a
                                      // full chat page on screen - which,
                                      // for this exact sheet, is the very
                                      // page closesOnOpen just pushed and
                                      // already popped the sheet for. By the
                                      // time that notification arrives (a
                                      // frame or more later - see
                                      // ChatPresence._set's own
                                      // addPostFrameCallback), the sheet is
                                      // long gone and the new /chat/:id page
                                      // is the only thing left on top - so
                                      // this was popping the page it had
                                      // just opened, not the sheet, right as
                                      // it tried to appear. closeOpenRailQuickSheet
                                      // (providers/page_header.dart) already
                                      // tracks exactly one still-open sheet's
                                      // own closer and clears itself the
                                      // moment that sheet closes by ANY means
                                      // (including closesOnOpen's own pop,
                                      // see side_rails.dart's _open) - reusing
                                      // it here instead of a blind pop means
                                      // this is a no-op whenever closesOnOpen
                                      // already did the job, and still closes
                                      // the sheet itself (not whatever's on
                                      // top) for the genuine "something else
                                      // opened a full page behind it" case.
                                      chatContent: ChatShortcut(
                                        onFullPage: () => closeOpenRailQuickSheet.value?.call(),
                                        child: const ChatRailContent(closesOnOpen: true),
                                      ),
                                      showHelp: helpAllowed && menu != null && menu.hasContent,
                                      // 2026-12-25 - see onChatRoute's own
                                      // doc comment above: same "don't
                                      // shortcut to the page you're already
                                      // on" rule as Help gets for Map.
                                      showChat: signedIn && !onChatRoute,
                                      // 2026-12-27 - see RailQuickButtons'
                                      // own doc comment on liftForOwnChrome:
                                      // reusing chatDrawsOwnHeader rather
                                      // than a new condition, since it's
                                      // already exactly "a chat page that
                                      // draws its own chrome instead of
                                      // this app's usual Scaffold".
                                      liftForOwnChrome: chatDrawsOwnHeader,
                                    );
                                  },
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ],
                  ),
          ),
        ],
      ),
      // Always Scaffold's own slot now, wide or narrow - it's full width by
      // definition, which is exactly what's wanted on both layouts now.
      bottomNavigationBar: navAndHymnBar,
    );
  }
}

/// The persistent "something's playing" bar - title, play/pause, and a
/// stop (X) button. Reads HymnPlayerService.instance directly rather than
/// taking it as a constructor parameter, since it's a true app-wide
/// singleton - there's only ever one of these on screen at a time.
class _MiniHymnPlayerBar extends StatelessWidget {
  const _MiniHymnPlayerBar();

  @override
  Widget build(BuildContext context) {
    final player = HymnPlayerService.instance;
    return Container(
      color: AppColors.stone,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: SafeArea(
        top: false,
        bottom: false,
        child: Row(
          children: [
            IconButton(
              icon: Icon(player.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled, color: Colors.white),
              onPressed: player.togglePlayPause,
            ),
            Expanded(
              child: Text(
                player.title ?? '',
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: 'Stop',
              icon: const Icon(Icons.close, color: Colors.white70, size: 20),
              onPressed: player.stop,
            ),
          ],
        ),
      ),
    );
  }
}

// ProfileMenuButton itself lives in ../widgets/profile_menu_button.dart.
