import 'package:flutter/material.dart';
import 'page_header.dart' show activeTabIndex, setNotifierSafely;

/// One entry in the help/drill-down rail - a label, an icon, and what
/// happens when it's tapped (almost always a real navigation, same as
/// every other icon in this app's headers - see HelpMenuItem.navigate).
class HelpMenuItem {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  HelpMenuItem({required this.label, required this.icon, required this.onTap});
}

class PageHelpMenu {
  final String pageName;
  final List<HelpMenuItem> items;
  // Pulled from the docs site (project owner's own call, 2026-12-23: "docs
  // link about this page... pulled from the docs site"). Was a single
  // generic docs-home link for every page at first - see defaultDocsUrl's
  // own doc comment for why, and 2026-12-25's fix for the real per-page
  // URLs that replaced it on the 6 pages that have one so far.
  final String docsUrl;
  // 2026-12-25, project owner's own voice note ("I need help, on that
  // help we have documentation... something that the user can read") - a
  // short, plain-language paragraph about THIS page, shown inline in the
  // rail itself above [items] and the docsUrl link, so someone who isn't
  // technical gets a real answer without needing to leave the app at all.
  // Empty string (the default) means "nothing written for this page yet"
  // - HelpRailContent (rail_panels.dart) treats that the same as no items:
  // see [hasContent] below.
  final String summary;
  PageHelpMenu({required this.pageName, required this.items, required this.docsUrl, this.summary = ''});

  /// Whichever rail-visibility check reads this (HomeShell's wide-screen
  /// rail and its RailQuickButtons fallback, home_screen.dart) used to
  /// just check items.isNotEmpty - which hid the rail entirely on a page
  /// that only had a summary and no jump-to links, e.g. Map/Browse once
  /// 2026-12-25's content was registered for them. One shared definition
  /// of "is there actually anything to show" instead of two separate
  /// checks that would otherwise need to agree by hand.
  bool get hasContent => items.isNotEmpty || summary.isNotEmpty;
}

/// A plain global ValueNotifier, deliberately not a Riverpod provider -
/// same reasoning as currentPageDiagnostics in page_diagnostics_provider.dart:
/// most screens in this app are plain StatefulWidget, and this needs to
/// work without forcing a widget-type conversion. For the 4 bottom-nav
/// tabs this is still driven centrally by HomeShell itself (see
/// _HomeShellState._syncHelpMenuForTab in home_screen.dart) rather than
/// each tab's own initState, because the 4 tabs stay alive in the
/// background once first built (StatefulShellRoute keeps every branch's
/// state around, it doesn't dispose a tab just because you switched away
/// from it), so a one-time initState registration would go stale the
/// moment a different tab registered something else and you switched
/// back.
///
/// 2026-12-25 fix - found via the project owner's own screenshots: Chat
/// and Account both showed the exact same leftover "View Readings" item
/// (really Hymns' own hymnsHelpItems()), regardless of which of the two
/// you were actually on. Root cause: HomeShell only ever called
/// _syncHelpMenuForTab for the 4 real tabs (`if (realIndex != null && ...)`
/// in _HomeShellState.build()) - so navigating to any non-tab page
/// (Account, Chat, Settings, a Church, ...) never ran that sync at all,
/// and the notifier just kept showing whatever the last-visited TAB had
/// left in it forever. This is the exact same "stuck on the previous
/// page" bug already fixed for the header (see PageHeaderRegistrar's own
/// doc comment below) - and the fix is the same shape: HomeShell now
/// clears this unconditionally on every real path change, tab or not
/// (same block that already drives _syncHeaderForTab), and
/// PageHelpMenuRegistrar below lets any non-tab screen re-register its
/// own real content a frame later, exactly the way PageHeaderRegistrar
/// already does for headers.
final currentPageHelpMenu = ValueNotifier<PageHelpMenu?>(null);

/// NOTE on docsUrl: this was the only option for every page until
/// 2026-12-25 - the docs site had only just gone live, and its real
/// per-page URL structure wasn't known from here yet, so every page
/// pointed at the docs site's home page rather than guess at a slug and
/// risk a dead link. Still the right default for any page that hasn't
/// had a real docs-site article written for it yet - see
/// page_help_content.dart's own *HelpDocsUrl constants for the 6 pages
/// that now have one.
const defaultDocsUrl = 'https://docs.catholicsa.co.za/';

void registerPageHelpMenu(String pageName, List<HelpMenuItem> items, {String docsUrl = defaultDocsUrl, String summary = ''}) {
  setNotifierSafely<PageHelpMenu?>(
      currentPageHelpMenu, PageHelpMenu(pageName: pageName, items: items, docsUrl: docsUrl, summary: summary));
}

void clearPageHelpMenu() => setNotifierSafely<PageHelpMenu?>(currentPageHelpMenu, null);

/// 2026-12-25 - the non-tab-page half of the same fix described on
/// currentPageHelpMenu above. Mirrors PageHeaderRegistrar in page_header.dart
/// field-for-field, including its own [tabIndex] doc comment and the
/// ModalRoute.isCurrent guard (found the hard way for headers: a page can
/// still be mounted-but-buried under another pushed page, never popped,
/// and rebuild anyway - e.g. a still-live Firestore listener - so an
/// unguarded callback would silently clobber whatever the page genuinely
/// on screen had just registered). Drop this in any non-tab screen
/// (Account, Chat, Settings, a Church/Parish/Diocese/Province detail page,
/// ...) right next to that screen's own PageHeaderRegistrar, with
/// [pageName] and [items] for what that screen actually offers - see
/// page_help_content.dart for the per-page item lists.
class PageHelpMenuRegistrar extends StatelessWidget {
  final int? tabIndex;
  final String pageName;
  final List<HelpMenuItem> items;
  final String docsUrl;
  final String summary;
  const PageHelpMenuRegistrar({
    super.key,
    this.tabIndex,
    required this.pageName,
    required this.items,
    this.docsUrl = defaultDocsUrl,
    this.summary = '',
  });

  @override
  Widget build(BuildContext context) {
    if (tabIndex == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
          registerPageHelpMenu(pageName, items, docsUrl: docsUrl, summary: summary);
        }
      });
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder<int?>(
      valueListenable: activeTabIndex,
      builder: (context, _, __) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (activeTabIndex.value == tabIndex) registerPageHelpMenu(pageName, items, docsUrl: docsUrl, summary: summary);
        });
        return const SizedBox.shrink();
      },
    );
  }
}
