import 'package:flutter/material.dart';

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
/// work without forcing a widget-type conversion. Unlike that one though,
/// this is driven centrally by HomeShell itself (see
/// _HomeShellState._syncHelpMenuForTab in home_screen.dart), the same way
/// HomeShell already drives _syncDiagnosticsForTab - not by each screen's
/// own initState - because the 4 bottom-nav tabs stay alive in the
/// background once first built (StatefulShellRoute keeps every branch's
/// state around, it doesn't dispose a tab just because you switched away
/// from it), so a one-time initState registration would go stale the
/// moment a different tab registered something else and you switched
/// back. HomeShell's build() already re-runs this exact check for
/// diagnostics on every real tab/path change, so the help menu rides the
/// same hook.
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
