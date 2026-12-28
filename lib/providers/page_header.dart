import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// 2026-12-26 - fixes "setState() or markNeedsBuild() called during build" (seen from hymns_screen.dart's
/// initState calling registerPageHelpMenu while the page is being built). Setting one of these notifiers
/// in the middle of a build rebuilds the rails during that same build, which Flutter refuses. During a
/// build the new value now waits until the frame is done; at any other time it is set at once. Once one
/// value is waiting, later ones wait behind it, so a clear and a register always land in the order they
/// were called.
final Map<Listenable, int> _waiting = {};

void setNotifierSafely<T>(ValueNotifier<T> notifier, T value) {
  final building = SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks;
  if (!building && (_waiting[notifier] ?? 0) == 0) {
    notifier.value = value;
    return;
  }
  _waiting[notifier] = (_waiting[notifier] ?? 0) + 1;
  SchedulerBinding.instance.addPostFrameCallback((_) {
    _waiting[notifier] = _waiting[notifier]! - 1;
    notifier.value = value;
  });
}

/// 2026-12-23, project owner's own ask ("I want the top nav like the
/// bottom nav, content inside. help, screen, and chat, on that space" -
/// meaning: the per-page header bar should span the FULL window width,
/// same as the bottom nav bar, with the Help/Chat rails running only in
/// the band between the header and the footer, not the full window
/// height). Until this round every page built its own header inline, as
/// just the first child of its own body - which meant it sat INSIDE
/// HomeShell's rails Row along with everything else, so on a wide screen
/// it got squeezed into the same narrow middle column as the rest of the
/// page's content, same as the bug this whole feature is fixing for the
/// nav bar.
///
/// Same plain global ValueNotifier pattern as currentPageHelpMenu
/// (page_help_menu.dart) and currentPageDiagnostics, for the same reason -
/// most screens here are plain State classes, not Riverpod, so this needs
/// to work without forcing a conversion. A page registers whatever header
/// widget it would otherwise have rendered inline; HomeShell renders that
/// widget itself, full width, above the rails/content row, and the page's
/// own body no longer includes the header as its first child.
///
/// Scope (2026-12-23): only the 4 main tabs (Map, Browse, Readings, Hymns)
/// register through this so far - see those screens' own build() methods.
/// Every other screen (Parish/Church/Diocese/Province detail, Account,
/// Settings, and the rest) still renders its own header inline, inside
/// the rails row, same as before this round - a deliberately scoped first
/// pass, not an oversight. currentPageHeader is simply null while one of
/// those is on screen, and HomeShell falls back to its own old layout
/// (header rendered as part of the page's own narrower content column)
/// whenever that's the case.
final currentPageHeader = ValueNotifier<Widget?>(null);

/// 2026-12-23 fix, found via the project owner's own screenshot (the
/// header was stuck on "Hymns" everywhere, even on Map right after a
/// fresh launch). The real cause, confirmed after a first wrong guess
/// (an earlier version of this comment blamed a build()-every-frame
/// race - that was wrong): StatefulShellRoute's IndexedStack builds all
/// 4 tab roots ONCE, up front, and keeps them alive offstage from then
/// on - simply tapping a different tab in the bottom nav bar does NOT
/// make that tab's build() run again (no new Route is pushed, nothing
/// about its own widget config changed, so Flutter has no reason to
/// rebuild it). That means a tab that register its header directly from
/// build() only ever gets ONE chance to do so - whichever tab happened
/// to be active at that single moment (in practice, whichever tab the
/// app happens to land on first) wins forever, and every other tab's one
/// attempt silently failed its "am I active" check with no way to retry.
///
/// Fixed properly with PageHeaderRegistrar below: a tiny widget that
/// LISTENS to this value (via ValueListenableBuilder) instead of reading
/// it once. Flutter keeps a widget's listeners subscribed for as long as
/// it stays mounted, even while offstage in an IndexedStack - so this
/// fires every time the active tab actually changes, giving a
/// backgrounded tab a fresh chance to register the moment it becomes
/// active, not just at its own one-time build.
///
/// HomeShell sets this to the real current tab index (0-3, or null for a
/// non-tab page) on every build - see _HomeShellState.build()'s own
/// displayIndex/realIndex.
final activeTabIndex = ValueNotifier<int?>(null);

/// 2026-12-23, project owner's own ask ("when the use click full screen
/// hide the side and stretch the top nav, example on hymns"): which tab
/// (if any) currently wants HomeShell's Help/Chat rails hidden entirely -
/// set by that tab's own FullScreenToggleButton alongside its existing
/// local `_fullScreen` field (see readings_screen.dart/hymns_screen.dart),
/// not a plain bool, for the same reason activeTabIndex itself is an
/// index and not a bool: HomeShell only hides the rails while THIS tab is
/// also the one actually on screen (`fsTab == realIndex` in
/// _HomeShellState.build() below) - switching to any other tab stops
/// matching immediately, so the rails come back on their own the moment
/// you leave, with nothing to remember to reset. A plain global bool
/// would leak across tabs the instant you navigated away with it still
/// on - the exact "full screen then move to another page" bug report.
final fullScreenRailsHiddenForTab = ValueNotifier<int?>(null);

/// 2026-12-27, project owner's own report ("only dev tools please put up
/// also" - i.e. the diagnostics/page-management/role-switcher icons from
/// DeveloperDebugOverlay need the same fix RailQuickButtons just got).
/// DeveloperDebugOverlay wraps the whole app's navigator content from
/// app.dart's own MaterialApp.router builder, OUTSIDE the Router/
/// GoRouterState tree entirely, so it has no BuildContext-based way to
/// read the current route the way HomeShell itself does. Same plain
/// global ValueNotifier shape as activeTabIndex just above, for the same
/// reason: HomeShell already computes chatDrawsOwnHeader correctly on
/// every build (see home_screen.dart), this just republishes that one
/// bool somewhere DeveloperDebugOverlay can actually listen to it from.
/// Set via setNotifierSafely, not a raw assignment, unlike activeTabIndex
/// above - its own listener (PageHeaderRegistrar) already defers its own
/// reaction with its own addPostFrameCallback, but DeveloperDebugOverlay
/// is a plain ValueListenableBuilder with no such guard of its own, and it
/// sits ABOVE HomeShell in the tree (an already-built ancestor, not a
/// not-yet-built descendant) - the exact direction setNotifierSafely's own
/// doc comment above warns is unsafe to notify synchronously mid-build.
final chatOwnChromeActive = ValueNotifier<bool>(false);

/// 2026-12-27, project owner's own report ("This help doesn't close even
/// if the screen changes. Auto close for it" - with a screenshot of the
/// Help bottom sheet still open over the Readings tab, its own content
/// having already updated to match wherever the person actually navigated
/// to next, see HelpRailContent's own ValueListenableBuilder on
/// currentPageHelpMenu - so the CONTENT was never stale, only the sheet
/// itself stayed open uninvited). RailQuickButtons (side_rails.dart) sets
/// this to a closure that pops its own currently-open sheet the moment
/// [_open] shows one, and clears it again once that sheet closes on its
/// own (swipe-down, tapping outside, or a conversation being opened - see
/// rail_panels.dart). HomeShell calls and clears whatever's here the
/// moment the real path changes (see its own _lastTrackedPath block) -
/// same "one real navigation = one hook" reasoning PresenceService.touch
/// and SecurityLogService.recordPageView already use right there.
final closeOpenRailQuickSheet = ValueNotifier<VoidCallback?>(null);

void registerPageHeader(Widget header) {
  // TEMP diagnostic 2026-12-24 - tracing the "header stuck on the previous
  // page" bug live, to be removed the moment this confirms (or rules out)
  // what's calling what. Safe no-op otherwise.
  // ignore: avoid_print
  print('[header-debug] registerPageHeader(${header.runtimeType})');
  setNotifierSafely(currentPageHeader, header);
}

void clearPageHeader() {
  // ignore: avoid_print
  print('[header-debug] clearPageHeader()');
  setNotifierSafely<Widget?>(currentPageHeader, null);
}

/// Drop this anywhere in one of the 4 main tabs' own widget tree instead
/// of calling registerPageHeader directly from build() - see
/// activeTabIndex's own doc comment above for why a plain one-shot call
/// doesn't work here. Paints nothing (SizedBox.shrink()); its only job is
/// staying subscribed to activeTabIndex for as long as this tab is
/// mounted, including while backgrounded/offstage, and registering
/// [header] the moment [tabIndex] becomes the active one.
///
/// [tabIndex] is nullable (2026-12-23, added for ParishDetailScreen - see
/// that file's own build()): pass null for a screen that's reached by a
/// genuine Navigator push rather than living as one of HomeShell's own
/// IndexedStack tab roots. A pushed page doesn't have the backgrounded-
/// and-revived problem activeTabIndex exists to solve - Navigator disposes
/// it outright on pop instead of keeping it alive offstage - so null skips
/// the listening/gating entirely and just registers [header] once, the
/// first chance after this widget's own first build.
///
/// 2026-12-24 fix: that last sentence turned out not to always be true.
/// "Navigator disposes it outright on pop" only holds once it's actually
/// popped - a page can still be sitting mounted-but-buried under another
/// pushed page (never popped, just no longer on top) and rebuild anyway,
/// e.g. because its own Firestore listener fired again. Each such rebuild
/// re-ran this postFrameCallback unconditionally, silently overwriting
/// whatever header the page genuinely on screen had just set - confirmed
/// live as the cause of the "header stuck on the previous page" bug
/// (About's own header would register correctly for a moment, then the
/// still-alive page underneath would clobber it right back). Guarded with
/// ModalRoute.isCurrent - Flutter's own built-in answer to "is this route
/// actually the one on top of its Navigator right now" - so a buried
/// page's rebuild no longer touches the header at all.
class PageHeaderRegistrar extends StatelessWidget {
  final int? tabIndex;
  final Widget header;
  const PageHeaderRegistrar({super.key, this.tabIndex, required this.header});

  @override
  Widget build(BuildContext context) {
    if (tabIndex == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
          registerPageHeader(header);
        }
      });
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder<int?>(
      valueListenable: activeTabIndex,
      builder: (context, _, __) {
        // Deferred, not called inline here - activeTabIndex can change
        // synchronously during HomeShell's own build() (see
        // _HomeShellState.build()), which would mean calling
        // registerPageHeader (and so notifying currentPageHeader's own
        // listeners) WHILE an ancestor is still mid-build - the classic
        // "setState()/markNeedsBuild() called during build" trap. Re-reads
        // activeTabIndex.value fresh here (rather than trusting the value
        // this builder was called with) in case it changed again before
        // this callback actually runs.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          // 2026-12-28, project owner's own screenshot (Hymns' own header
          // still showing, with a hymn's own PDF-viewer header stacked
          // right underneath it, both on screen at once after opening a
          // hymn's sheet music): _realTabIndexForPath (home_screen.dart)
          // matches by PATH PREFIX ('/hymns/pdf' is still tab 3, same as
          // '/hymns' itself), on purpose - the bottom nav should stay on
          // Hymns while looking at one of its own hymns. But that also
          // means activeTabIndex never actually CHANGES when a page like
          // that gets pushed on top within this same tab, so this
          // ValueListenableBuilder never re-fires from that alone - the
          // only way this stale re-registration was still happening was
          // this tab's OWN root screen (Hymns, Map, Browse, Readings)
          // rebuilding for some unrelated reason (a Firestore stream, its
          // own setState) while sitting mounted-but-buried underneath that
          // pushed page, which reruns this very callback and, finding
          // activeTabIndex still equal to its own tabIndex, happily put
          // its own stale header right back - clobbering whatever the page
          // actually on screen had put there instead (if anything).
          // Exactly the bug the tabIndex == null branch above was already
          // guarded against (see its own 2026-12-24 fix note) - this
          // branch just never got the same guard, since it hadn't come up
          // yet for a tab root specifically. ModalRoute.of(context) here
          // is this tab's own root route (whichever Navigator actually
          // owns it); isCurrent is only true while nothing's been pushed
          // on top of it within that same Navigator.
          if (!context.mounted) return;
          if (activeTabIndex.value == tabIndex && (ModalRoute.of(context)?.isCurrent ?? true)) {
            registerPageHeader(header);
          }
        });
        return const SizedBox.shrink();
      },
    );
  }
}
