import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../providers/page_header.dart' show closeOpenRailQuickSheet;

/// Screens at least this wide get the persistent side rails (help on the
/// left, chat on the right - see HomeShell). Narrower than this (most
/// phones, portrait tablets) get the on-demand version instead - a small
/// pair of corner buttons that open the same content in a bottom sheet,
/// since there's no room for a permanent rail without eating into the
/// actual page content.
///
/// 2026-12-23, project owner's own report + screenshot ("For small screen
/// make it look like on the phone") at a ~960px window: at 900, a window
/// that size still qualified as "wide", so it got BOTH permanent rails -
/// fine when they're collapsed to a thin icon strip, but Chat defaults to
/// fully expanded (see CollapsibleSideRail's own _collapsed field), and a
/// 900px window has nowhere near enough room left over for [rail][content]
/// [rail] once one of those rails is genuinely open - that's the cramped,
/// three-column squeeze in the screenshot. Raised so a window that size
/// correctly falls back to the on-demand phone-style buttons instead,
/// leaving the permanent side-by-side rails for windows that can actually
/// afford them.
const double kWideRailBreakpoint = 1100;

extension RailResponsiveContext on BuildContext {
  bool get isWideForRails => MediaQuery.sizeOf(this).width >= kWideRailBreakpoint;
}

/// One side panel - used for both the help/drill-down rail (left) and the
/// chat-shortcut rail (right), see HomeShell. Expanded, it's a
/// fixed-width panel with a small collapse tab at its inner edge (the
/// edge touching the main content); collapsed, it shrinks down to just
/// that tab, showing [icon] instead of a chevron, so there's still
/// something to tap to bring it back. Deliberately un-persisted, same
/// "always starts normal" rule as the full-screen toggle - every page
/// opens with both rails expanded, nothing remembered between visits.
class CollapsibleSideRail extends StatefulWidget {
  final String title;
  final IconData icon;
  final bool onRight; // false = sits on the left edge, true = right edge
  final Widget child;
  final double width;
  // 2026-12-23, project owner's own ask ("hide it, when the user clicks on
  // it prompt them to sign in") - for the Chat rail when signed out: stays
  // permanently in its collapsed, tab-only form (never expands into the
  // full conversation list a signed-out visitor can't use anyway), and
  // tapping it runs [onLockedTap] (HomeShell wires this to open Account's
  // own sign-in form) instead of the normal expand/collapse toggle. Plain
  // false everywhere else - every existing call site is unaffected.
  final bool locked;
  final VoidCallback? onLockedTap;
  // 2026-12-23, project owner's own ask ("hide the chat on map unless
  // there is a message") - every rail used to default open regardless of
  // whether there was anything to actually look at, which is exactly what
  // made the Chat rail in particular pop open and eat width on every page
  // even for a signed-in person with nothing new waiting. Still just a
  // STARTING value, same "nothing persisted" rule as the rest of this
  // widget - HomeShell recomputes it fresh (from the real unread count)
  // every time this rail actually mounts, see its own Chat rail wiring.
  final bool initiallyCollapsed;
  const CollapsibleSideRail({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.onRight = false,
    this.width = 280,
    this.locked = false,
    this.onLockedTap,
    this.initiallyCollapsed = false,
  });

  @override
  State<CollapsibleSideRail> createState() => _CollapsibleSideRailState();
}

class _CollapsibleSideRailState extends State<CollapsibleSideRail> {
  late bool _collapsed = widget.initiallyCollapsed;
  // Set the moment the person actually taps the tab themselves - once
  // that happens, their own choice wins from then on, and a later unread
  // count change (see didUpdateWidget below) stops auto-opening/closing
  // this rail out from under them.
  bool _userToggled = false;

  @override
  void didUpdateWidget(CollapsibleSideRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A fresh message arriving (or being read elsewhere) flips
    // initiallyCollapsed on an already-mounted rail - e.g. staying on Map
    // while a new chat message comes in. Follow it, same as a first mount
    // would, as long as the person hasn't already made their own choice.
    if (!_userToggled && widget.initiallyCollapsed != oldWidget.initiallyCollapsed) {
      setState(() => _collapsed = widget.initiallyCollapsed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final collapsed = widget.locked || _collapsed;
    final tabIcon = collapsed ? widget.icon : (widget.onRight ? Icons.chevron_right : Icons.chevron_left);
    final tab = Tooltip(
      message: widget.locked ? 'Sign in to use ${widget.title}' : (collapsed ? 'Show ${widget.title}' : 'Hide ${widget.title}'),
      child: InkWell(
        onTap: widget.locked ? widget.onLockedTap : () => setState(() {
          _collapsed = !_collapsed;
          _userToggled = true;
        }),
        child: Container(
          width: 28,
          // 2026-12-23, project owner's own ask ("I don't like the black
          // hide line... make it blend, use the same colour as the
          // screen"): was a solid AppColors.stoneDark fill (the same dark
          // navy as the header bar) - against the cream page background
          // below the header, that read as a stray black bar cutting the
          // page in two rather than part of the rail. paperDark (the same
          // tone the rail's own expanded panel already uses) plus a thin
          // brass inner-edge border blends it into the rail it's actually
          // part of instead.
          decoration: BoxDecoration(
            color: AppColors.paperDark,
            border: Border(
              left: widget.onRight ? BorderSide(color: AppColors.brass.withValues(alpha: 0.35)) : BorderSide.none,
              right: widget.onRight ? BorderSide.none : BorderSide(color: AppColors.brass.withValues(alpha: 0.35)),
            ),
          ),
          alignment: Alignment.topCenter,
          padding: const EdgeInsets.only(top: 16),
          child: Icon(tabIcon, color: AppColors.stone, size: 18),
        ),
      ),
    );

    if (collapsed) return tab;

    final panel = Container(
      width: widget.width,
      // 2026-12-23: on wide screens this rail now overlays the page
      // instead of resizing it (see home_screen.dart's own Stack/Positioned
      // wiring) - a plain flat fill looked like it was glued on with no
      // edge, so a soft shadow on the content side gives it the "floating
      // panel" read an overlay actually needs. Narrow/phone mode wraps this
      // same widget in its own bottom-sheet-style surface via
      // RailQuickButtons, so this shadow just adds a little extra polish
      // there rather than fighting anything.
      decoration: BoxDecoration(
        color: AppColors.paperDark,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 10,
            offset: Offset(widget.onRight ? -2 : 2, 0),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: AppColors.stone,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(widget.icon, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(widget.title,
                      style: const TextStyle(fontFamily: appSerif, color: Colors.white, fontSize: 15)),
                ),
              ],
            ),
          ),
          Expanded(child: widget.child),
        ],
      ),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: widget.onRight ? [tab, panel] : [panel, tab],
    );
  }
}

/// The on-demand phone/narrow-screen version - a small stack of two
/// corner buttons (help + chat) that each open the same rail content in
/// a bottom sheet instead of a permanent side panel. Sits above
/// HomeShell's own bottom nav bar, on the side opposite the dev-tools
/// buttons (which only real Developers ever see anyway) so the two never
/// compete for the same corner.
class RailQuickButtons extends StatelessWidget {
  final Widget helpContent;
  final Widget chatContent;
  // Same condition as the wide-screen rails (see HomeShell) applied to
  // these small corner buttons instead: [showHelp] false removes the Help
  // button entirely (nothing registered for this page - project owner's
  // own ask: "no need to show empty tile"); [showChat] false removes the
  // Chat button entirely too (2026-12-24, project owner's own ask - this
  // used to stay visible for a signed-out visitor in a locked, "Sign in to
  // chat" form via [chatSignedIn]/[onChatSignInTap] instead; dropped the
  // same way Help already was, rather than shown then immediately refused).
  final bool showHelp;
  final bool showChat;
  // 2026-12-27, project owner's own report: on a conversation thread
  // (efunda_chat's own ChatThread, which draws its own message composer
  // fixed to the bottom of this same slot - see chatDrawsOwnHeader in
  // home_screen.dart, the same flag already used to make room for its own
  // header above), these two buttons used to sit at the same fixed
  // left:12/bottom:12 corner as everywhere else and ended up floating
  // right over the composer's own text field and mic button - "it hides
  // other buttons," in the project owner's own words. Not moved all the
  // way to the top (their own next line: "does not have to go to the
  // top") - just lifted clear of whatever's already anchored to this
  // slot's bottom edge. 80 is a best-effort estimate of the composer's
  // own height from reading the code, not something seen rendered live -
  // please check this looks right on an actual phone and say if it needs
  // adjusting either way.
  final bool liftForOwnChrome;
  const RailQuickButtons({
    super.key,
    required this.helpContent,
    required this.chatContent,
    this.showHelp = true,
    this.showChat = true,
    this.liftForOwnChrome = false,
  });

  void _open(BuildContext context, String title, Widget content) {
    // 2026-12-27, project owner's own report ("This help doesn't close
    // even if the screen changes. Auto close for it") - see
    // closeOpenRailQuickSheet's own doc comment (providers/page_header.dart)
    // for the full shape: register a closer the moment this sheet opens,
    // clear it again the moment it closes by ANY means (including
    // HomeShell's own forced pop below), so a stale closer never fires
    // against a sheet that isn't showing anymore.
    final navigator = Navigator.of(context);
    void closeThis() {
      if (navigator.mounted) navigator.maybePop();
    }
    closeOpenRailQuickSheet.value = closeThis;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.paperDark,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * 0.75,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: AppColors.stone,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Expanded(child: Text(title, style: const TextStyle(fontFamily: appSerif, color: Colors.white, fontSize: 17))),
                    IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(sheetContext)),
                  ],
                ),
              ),
              Expanded(child: content),
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      if (identical(closeOpenRailQuickSheet.value, closeThis)) closeOpenRailQuickSheet.value = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 12,
      bottom: liftForOwnChrome ? 80 : 12,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showHelp) ...[
            _QuickButton(icon: Icons.help_outline, tooltip: 'Help', onTap: () => _open(context, 'Help', helpContent)),
            const SizedBox(height: 10),
          ],
          if (showChat)
            _QuickButton(
              icon: Icons.chat_bubble_outline,
              tooltip: 'Chat',
              onTap: () => _open(context, 'Chat', chatContent),
            ),
        ],
      ),
    );
  }
}

class _QuickButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _QuickButton({required this.icon, required this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.stone,
        shape: const CircleBorder(),
        elevation: 2,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }
}
