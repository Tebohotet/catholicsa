import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Screens at least this wide get the persistent side rails (help on the
/// left, chat on the right - see HomeShell). Narrower than this (most
/// phones, portrait tablets) get the on-demand version instead - a small
/// pair of corner buttons that open the same content in a bottom sheet,
/// since there's no room for a permanent rail without eating into the
/// actual page content.
const double kWideRailBreakpoint = 900;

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
  const CollapsibleSideRail({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.onRight = false,
    this.width = 280,
  });

  @override
  State<CollapsibleSideRail> createState() => _CollapsibleSideRailState();
}

class _CollapsibleSideRailState extends State<CollapsibleSideRail> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final tabIcon = _collapsed ? widget.icon : (widget.onRight ? Icons.chevron_right : Icons.chevron_left);
    final tab = Tooltip(
      message: _collapsed ? 'Show ${widget.title}' : 'Hide ${widget.title}',
      child: InkWell(
        onTap: () => setState(() => _collapsed = !_collapsed),
        child: Container(
          width: 28,
          color: AppColors.stoneDark,
          alignment: Alignment.topCenter,
          padding: const EdgeInsets.only(top: 16),
          child: Icon(tabIcon, color: Colors.white70, size: 18),
        ),
      ),
    );

    if (_collapsed) return tab;

    final panel = Container(
      width: widget.width,
      color: AppColors.paperDark,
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
  const RailQuickButtons({super.key, required this.helpContent, required this.chatContent});

  void _open(BuildContext context, String title, Widget content) {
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 12,
      bottom: 12,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _QuickButton(icon: Icons.help_outline, tooltip: 'Help', onTap: () => _open(context, 'Help', helpContent)),
          const SizedBox(height: 10),
          _QuickButton(icon: Icons.chat_bubble_outline, tooltip: 'Chat', onTap: () => _open(context, 'Chat', chatContent)),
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
