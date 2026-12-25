import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../providers/page_help_menu.dart';

/// What the help/drill-down rail shows for each of the 4 bottom-nav tabs
/// - called from HomeShell's _syncHelpMenuForTab (home_screen.dart), same
/// place/pattern as readingsDiagnostics()/hymnsDiagnostics() in
/// diagnostics/page_registry.dart.
///
/// 2026-12-23 update - the project owner's own original ask was "1st
/// readings, second readings..." as real jump-to-section links, not just
/// navigation elsewhere; this now does that for Readings, via the four
/// optional jumpTo* callbacks below. They're optional (defaulting to
/// "leave this item out entirely") because this function is called from
/// TWO places that know different amounts: HomeShell's own
/// _syncHelpMenuForTab (home_screen.dart) calls it bare, on a tab switch,
/// before Readings' own data for that day has loaded - so it still shows
/// just the three navigation items below, exactly as before. Once
/// ReadingsScreen's own _load() finishes loading that day's readings (see
/// readings_screen.dart's _load()), it calls this function AGAIN, now
/// passing real scroll callbacks only for whichever sections that day
/// actually has (a weekday with no Second Reading simply doesn't get that
/// item) - overwriting the plain version with the richer one, same
/// "register once early, enrich once real data is in" pattern this file
/// already uses for the cold-start/tab-change double registration.
List<HelpMenuItem> readingsHelpItems(
  BuildContext context, {
  VoidCallback? jumpToFirstReading,
  VoidCallback? jumpToPsalm,
  VoidCallback? jumpToSecondReading,
  VoidCallback? jumpToGospel,
}) =>
    [
      if (jumpToFirstReading != null) HelpMenuItem(label: 'First Reading', icon: Icons.looks_one_outlined, onTap: jumpToFirstReading),
      if (jumpToPsalm != null) HelpMenuItem(label: 'Responsorial Psalm', icon: Icons.music_note_outlined, onTap: jumpToPsalm),
      if (jumpToSecondReading != null) HelpMenuItem(label: 'Second Reading', icon: Icons.looks_two_outlined, onTap: jumpToSecondReading),
      if (jumpToGospel != null) HelpMenuItem(label: 'Gospel', icon: Icons.auto_stories_outlined, onTap: jumpToGospel),
      HelpMenuItem(label: 'Know Your Stuff', icon: Icons.quiz_outlined, onTap: () => context.push('/know-your-stuff')),
      HelpMenuItem(label: 'Browse the Bible', icon: Icons.menu_book_outlined, onTap: () => context.push('/bible')),
      HelpMenuItem(label: 'View Hymns', icon: Icons.library_music_outlined, onTap: () => context.go('/hymns')),
    ];

/// Hymns itself is still the thinner, navigation-only version - the
/// project owner's other original ask here was "hymns per season", but
/// hymns don't actually have a maintained season/category field to browse
/// by yet (the one field that exists, categoryLabel, is only ever set to
/// the literal text "Manually Added" for anything entered through today's
/// admin screen - see hymns_admin_section.dart - so there's no clean,
/// trustworthy grouping to build a menu on top of without adding real
/// category editing to that admin screen first). Flagged to the project
/// owner rather than built on top of data that would mostly just say
/// "Manually Added".
List<HelpMenuItem> hymnsHelpItems(BuildContext context) => [
      HelpMenuItem(label: 'View Readings', icon: Icons.today_outlined, onTap: () => context.go('/readings')),
    ];

/// 2026-12-25, part of the "help on every page but Map" round - Account's
/// own screen already has direct buttons for My Bible Notes/Chats/Hymns/
/// Settings (see account_screen.dart's _SignedInView), so repeating those
/// here would just be noise. Map and the Bible aren't one tap away from
/// Account though, so those are the two genuinely useful shortcuts left to
/// offer in the rail.
List<HelpMenuItem> accountHelpItems(BuildContext context) => [
      HelpMenuItem(label: 'Find a Church', icon: Icons.map_outlined, onTap: () => context.go('/map')),
      HelpMenuItem(label: 'Browse the Bible', icon: Icons.menu_book_outlined, onTap: () => context.push('/bible')),
    ];

/// 2026-12-25, same round - Chat's own header already has its own "Get
/// help" icon (opens a real support request, see chat_home_screen.dart),
/// so this stays to the same thin, navigation-only style Hymns uses rather
/// than duplicating that.
List<HelpMenuItem> chatHelpItems(BuildContext context) => [
      HelpMenuItem(label: 'View Readings', icon: Icons.today_outlined, onTap: () => context.go('/readings')),
    ];
