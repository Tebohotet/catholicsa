import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../providers/page_help_menu.dart';

/// What the help/drill-down rail shows for each of the 4 bottom-nav tabs
/// - called from HomeShell's _syncHelpMenuForTab (home_screen.dart), same
/// place/pattern as readingsDiagnostics()/hymnsDiagnostics() in
/// diagnostics/page_registry.dart.
///
/// First version, deliberately thinner than the full vision (project
/// owner's own ask: "1st readings, second readings... hymns per
/// season") - these are real, working navigation shortcuts today; true
/// jump-to-section within the page itself (scrolling straight to the
/// Second Reading, or filtering Hymns straight to a season) needs each
/// screen's own internal scroll/filter state wired up individually,
/// which is real further work, not bundled into this first pass.
List<HelpMenuItem> readingsHelpItems(BuildContext context) => [
      HelpMenuItem(label: 'Know Your Stuff', icon: Icons.quiz_outlined, onTap: () => context.push('/know-your-stuff')),
      HelpMenuItem(label: 'Browse the Bible', icon: Icons.menu_book_outlined, onTap: () => context.push('/bible')),
      HelpMenuItem(label: 'View Hymns', icon: Icons.library_music_outlined, onTap: () => context.go('/hymns')),
    ];

List<HelpMenuItem> hymnsHelpItems(BuildContext context) => [
      HelpMenuItem(label: 'View Readings', icon: Icons.today_outlined, onTap: () => context.go('/readings')),
    ];
