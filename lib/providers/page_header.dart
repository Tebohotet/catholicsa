import 'package:flutter/material.dart';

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

/// 2026-12-23 fix, found via the project owner's own screenshot: all 4
/// main tabs stay mounted in the background (StatefulShellRoute keeps
/// every branch alive, same reason _syncHelpMenuForTab/_syncDiagnosticsForTab
/// in home_screen.dart already have to account for), and it turns out ALL
/// of them re-run their build() - and so their registerPageHeader call -
/// on every single frame, not just the one actually on screen. Without a
/// guard, whichever tab happens to register LAST each frame silently wins,
/// regardless of which page is really visible - this is exactly how the
/// Readings page ended up showing the Hymns header (Hymns, being last in
/// tab order, was winning the race every time).
///
/// HomeShell sets this to the real current tab index (0-3) on every
/// build - see _HomeShellState.build()'s own displayIndex. Each of the 4
/// screens checks it before actually calling registerPageHeader, so a
/// backgrounded tab's own stale re-registration is simply skipped instead
/// of winning the race.
final activeTabIndex = ValueNotifier<int?>(null);

void registerPageHeader(Widget header) {
  currentPageHeader.value = header;
}

void clearPageHeader() => currentPageHeader.value = null;
