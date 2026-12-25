import 'package:flutter/material.dart';
import 'page_header.dart' show activeTabIndex;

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
  // link about this page... pulled from the docs site"). A single docs
  // home link for now, not yet a true per-page deep link - see this
  // file's own doc comment below for why.
  final String docsUrl;
  PageHelpMenu({required this.pageName, required this.items, required this.docsUrl});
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

/// NOTE on docsUrl: the actual docs site (docs.catholicsa.co.za) only just
/// went live this round, and its real per-page URL structure isn't known
/// yet from here - rather than guess at slugs and risk a dead link, every
/// page currently points at the docs site's home page. Worth revisiting
/// once the docs site has real per-page articles to link - the project
/// owner would need to say what the Readings/Hymns/etc. article URLs are.
const defaultDocsUrl = 'https://docs.catholicsa.co.za/';

void registerPageHelpMenu(String pageName, List<HelpMenuItem> items, {String docsUrl = defaultDocsUrl}) {
  currentPageHelpMenu.value = PageHelpMenu(pageName: pageName, items: items, docsUrl: docsUrl);
}

void clearPageHelpMenu() => currentPageHelpMenu.value = null;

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
  const PageHelpMenuRegistrar({
    super.key,
    this.tabIndex,
    required this.pageName,
    required this.items,
    this.docsUrl = defaultDocsUrl,
  });

  @override
  Widget build(BuildContext context) {
    if (tabIndex == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
          registerPageHelpMenu(pageName, items, docsUrl: docsUrl);
        }
      });
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder<int?>(
      valueListenable: activeTabIndex,
      builder: (context, _, __) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (activeTabIndex.value == tabIndex) registerPageHelpMenu(pageName, items, docsUrl: docsUrl);
        });
        return const SizedBox.shrink();
      },
    );
  }
}
