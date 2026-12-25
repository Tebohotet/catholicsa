import 'package:flutter/material.dart';

/// "Which [parent page] does this belong to" link - shown in Church (->
/// Parish), Parish (-> Diocese), Diocese (-> Province) and Province (->
/// Country)'s own headers. Was four hand-copied versions of the same
/// bordered-pill/chevron Row, one written at a time as each screen got its
/// own copy of Church's original (see those files' own git history) -
/// project owner's own ask, 2026-12-24 ("Please try to use reuserble
/// methods... make a class for these so that we just call it and it uses
/// the same looks throughout the app"): one real widget now, every call
/// site just passes its own label/destination.
///
/// Positioned AFTER the title/description/own-name block in every one of
/// those headers' own Column, not before it - same 2026-12-24 ask ("Page
/// parent Text box link on the nav not on the right location, It Should be
/// under the title and description"). All four call sites were moved down
/// to match, including Church's original, not just the three written after
/// it.
class ParentBreadcrumbBadge extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  // 2026-12-24: project owner's correction - signed-out/non-admin visitors
  // should still SEE this badge (it tells them where they are in the
  // hierarchy), they just shouldn't be able to tap it ("Not hide it but
  // make it not clickable"). Earlier this segment these call sites were
  // wrapped in `if (canManage) ...` instead, which hid the badge entirely -
  // wrong per that correction. Default true so every existing call site
  // (which doesn't pass this) keeps behaving exactly as before.
  final bool enabled;
  const ParentBreadcrumbBadge({super.key, required this.label, required this.onTap, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    final color = enabled ? Colors.white38 : Colors.white24;
    final textColor = enabled ? Colors.white70 : Colors.white38;
    final iconColor = enabled ? Colors.white54 : Colors.white30;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(border: Border.all(color: color), borderRadius: BorderRadius.circular(3)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label.toUpperCase(), style: TextStyle(color: textColor, fontSize: 9, letterSpacing: 0.5)),
              const SizedBox(width: 3),
              Icon(Icons.chevron_right, size: 11, color: iconColor),
            ],
          ),
        ),
      ),
    );
  }
}
