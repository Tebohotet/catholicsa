import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/view_as_role_provider.dart';
import '../providers/page_header.dart' show chatOwnChromeActive;
import '../theme/app_theme.dart';
import '../app.dart';
import '../screens/our_item_page.dart';
import '../screens/page_management_screen.dart';

/// Wraps the whole app's navigator content - this is what makes the icon
/// appear on every page automatically, rather than needing to be added
/// to each screen individually. Only ever renders anything for a real
/// Developer; everyone else sees exactly what they'd see without this
/// widget existing at all.
///
/// Stateful specifically to track whether the role-switcher sheet is
/// currently open, so pressing the icon repeatedly toggles it rather
/// than stacking multiple sheets on top of each other.
class DeveloperDebugOverlay extends ConsumerStatefulWidget {
  final Widget child;
  const DeveloperDebugOverlay({super.key, required this.child});

  @override
  ConsumerState<DeveloperDebugOverlay> createState() => _DeveloperDebugOverlayState();
}

class _DeveloperDebugOverlayState extends ConsumerState<DeveloperDebugOverlay> {
  bool _sheetOpen = false;
  bool _diagnosticsOpen = false;
  bool _pageManagementOpen = false;
  // 2026-12-23: project owner's own report - "Can I be able to hide
  // devtools... I can't send a message on the phone, it sits on top of
  // that." Confirmed: Chat's own compose bar sits right at the bottom of
  // its screen (no bottom nav reserving space there, unlike the Map/
  // Browse/Readings/Hymns tabs), and this overlay's fixed bottom:90
  // position lands squarely on top of it. Rather than guess a position
  // that avoids every current and future screen, add a real collapse
  // toggle - resets to expanded on each fresh app launch (not persisted
  // across restarts; the simplest fix that actually solves "I can't get
  // to what's underneath this" without losing the feature).
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final isDevAsync = ref.watch(isRealDeveloperProvider);
    final isDev = isDevAsync.maybeWhen(data: (v) => v, orElse: () => false);
    final viewAs = ref.watch(viewAsRoleProvider);

    // 2026-12-27, project owner's own report ("only dev tools please put up
    // also") - same root cause _collapsed was already added for on
    // 2026-12-23 (this overlay's fixed bottom:90 landing on top of Chat's
    // own compose bar, which has no bottom nav reserving space for it the
    // way every other page does - see RailQuickButtons.liftForOwnChrome's
    // own doc comment, side_rails.dart, for the matching fix on the Help/
    // Chat quick buttons on the opposite corner), still not actually fixed
    // by that toggle - it just gave a way to get it out of the way by hand
    // each time, rather than it never being in the way to begin with.
    // chatOwnChromeActive (providers/page_header.dart) republishes
    // HomeShell's own chatDrawsOwnHeader bool from outside the Router tree
    // this overlay sits above (see that notifier's own doc comment for
    // why a BuildContext-based read can't work here the way it does in
    // home_screen.dart). 68 is the same lift RailQuickButtons uses, same
    // estimate, same caveat: please check this clears the composer on an
    // actual phone and say if it needs adjusting.
    return ValueListenableBuilder<bool>(
      valueListenable: chatOwnChromeActive,
      builder: (context, liftForChatComposer, _) {
        final bottomOffset = liftForChatComposer ? 158.0 : 90.0;
        return Stack(
      children: [
        widget.child,
        if (isDev && _collapsed)
          Positioned(
            right: 12,
            bottom: bottomOffset,
            child: GestureDetector(
              onTap: () => setState(() => _collapsed = false),
              child: Opacity(
                opacity: 0.55,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(color: AppColors.stone, shape: BoxShape.circle),
                  child: const Icon(Icons.developer_mode, color: Colors.white, size: 16),
                ),
              ),
            ),
          ),
        if (isDev && !_collapsed)
          Positioned(
            right: 12,
            bottom: bottomOffset,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (viewAs != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(6)),
                    child: Text('Viewing as: ${viewAsRoleLabel(viewAs)}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                // Collapse handle - tap to hide the icons below (e.g. to
                // reach a compose bar they're covering); tap the small
                // reopen chip above to bring them back.
                GestureDetector(
                  onTap: () => setState(() => _collapsed = true),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    width: 24,
                    height: 24,
                    decoration: const BoxDecoration(color: Colors.black26, shape: BoxShape.circle),
                    child: const Icon(Icons.keyboard_arrow_down, color: Colors.white, size: 16),
                  ),
                ),
                FloatingActionButton.small(
                  heroTag: 'devDiagnosticsIcon',
                  backgroundColor: AppColors.sage,
                  // No tooltip here deliberately - this widget sits as a
                  // sibling of the app's own Navigator/Overlay in the
                  // Stack below, not inside it, so a Tooltip (which
                  // needs a real Overlay ancestor) crashes on build.
                  // Confirmed directly from a real crash report, not
                  // guessed.
                  onPressed: () {
                    if (_diagnosticsOpen) {
                      final navState = rootNavigatorKey.currentState;
                      if (navState != null) navState.pop();
                      return;
                    }
                    final navContext = rootNavigatorKey.currentContext;
                    if (navContext == null) return;
                    setState(() => _diagnosticsOpen = true);
                    Navigator.push(navContext, MaterialPageRoute(builder: (_) => const OurItemPage()))
                        .whenComplete(() {
                      if (mounted) setState(() => _diagnosticsOpen = false);
                    });
                  },
                  child: const Icon(Icons.bug_report_outlined, color: Colors.white, size: 18),
                ),
                const SizedBox(height: 8),
                // 2026-12-14: project owner's own ask - "Page management,
                // app navigation routes... with this, I can just run them
                // all to see what page is failing." Same open/close
                // pattern as the diagnostics icon right above it.
                FloatingActionButton.small(
                  heroTag: 'devPageManagementIcon',
                  backgroundColor: AppColors.brass,
                  onPressed: () {
                    if (_pageManagementOpen) {
                      final navState = rootNavigatorKey.currentState;
                      if (navState != null) navState.pop();
                      return;
                    }
                    final navContext = rootNavigatorKey.currentContext;
                    if (navContext == null) return;
                    setState(() => _pageManagementOpen = true);
                    Navigator.push(navContext, MaterialPageRoute(builder: (_) => const PageManagementScreen()))
                        .whenComplete(() {
                      if (mounted) setState(() => _pageManagementOpen = false);
                    });
                  },
                  child: const Icon(Icons.space_dashboard_outlined, color: Colors.white, size: 18),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'devDebugIcon',
                  backgroundColor: viewAs != null ? Colors.redAccent : AppColors.stone,
                  onPressed: _toggleRoleSwitcher,
                  child: const Icon(Icons.developer_mode, color: Colors.white, size: 20),
                ),
              ],
            ),
          ),
      ],
        );
      },
    );
  }

  /// Pops back to the root (Map tab) whenever the simulated role
  /// changes - a screen that assumed real auth state (Account, an admin
  /// panel) would otherwise keep showing stale content, or content it
  /// shouldn't, after switching to "Logged Out" or a lower-privilege
  /// role. Deliberately a safe blanket default rather than a per-screen
  /// "does this need login" registry, which would need every screen to
  /// individually declare its own requirement to stay accurate.
  void _navigateToSafety() {
    final navState = rootNavigatorKey.currentState;
    if (navState == null) return;
    navState.popUntil((route) => route.isFirst);
  }

  /// Toggles rather than always opening - pressing the icon again while
  /// the sheet is already showing closes it instead of stacking a
  /// second one on top.
  void _toggleRoleSwitcher() {
    if (_sheetOpen) {
      final navState = rootNavigatorKey.currentState;
      if (navState != null) navState.pop();
      return;
    }
    _showRoleSwitcher();
  }

  void _showRoleSwitcher() {
    final navContext = rootNavigatorKey.currentContext;
    if (navContext == null) return;
    setState(() => _sheetOpen = true);
    showModalBottomSheet(
      context: navContext,
      backgroundColor: AppColors.paper,
      builder: (sheetContext) => Consumer(
        builder: (context, ref, _) {
          final current = ref.watch(viewAsRoleProvider);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('View As', style: TextStyle(fontFamily: appSerif, fontSize: 18)),
                  const SizedBox(height: 4),
                  const Text(
                    'UI-level preview only - Firestore rules still see your real Developer account underneath. Not a substitute for the rules tests when checking real permission enforcement.',
                    style: TextStyle(fontSize: 11, color: Colors.black45, fontStyle: FontStyle.italic),
                  ),
                  const SizedBox(height: 12),
                  RadioListTile<String?>(
                    title: Text(viewAsRoleLabel(null)),
                    value: null,
                    groupValue: current,
                    onChanged: (v) { ref.read(viewAsRoleProvider.notifier).state = v; Navigator.pop(sheetContext); _navigateToSafety(); },
                  ),
                  ...availableViewAsRoles.map((role) => RadioListTile<String?>(
                    title: Text(viewAsRoleLabel(role)),
                    value: role,
                    groupValue: current,
                    onChanged: (v) { ref.read(viewAsRoleProvider.notifier).state = v; Navigator.pop(sheetContext); _navigateToSafety(); },
                  )),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(() {
      // Runs whether the sheet was dismissed by a role selection, a tap
      // outside, or the toggle button closing it - the flag always ends
      // up correct regardless of how it closed.
      if (mounted) setState(() => _sheetOpen = false);
    });
  }
}