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
  const ParentBreadcrumbBadge({super.key, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(border: Border.all(color: Colors.white38), borderRadius: BorderRadius.circular(3)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label.toUpperCase(), style: const TextStyle(color: Colors.white70, fontSize: 9, letterSpacing: 0.5)),
              const SizedBox(width: 3),
              const Icon(Icons.chevron_right, size: 11, color: Colors.white54),
            ],
          ),
        ),
      ),
    );
  }
}
