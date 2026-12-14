import 'package:flutter/material.dart';

/// Small "Powered by eFundaSA" credit - eFundaSA is the location/maps
/// service behind the app's map pictures, directions and nearby-church
/// search (see `community_search_service.dart` and `map_screen.dart`,
/// both built on the `efunda_maps` package). 2026-12-14, the project
/// owner's own ask: "It is Powered by eFundaSA, even on the map."
///
/// Deliberately plain text, not a link - there's no public eFundaSA page
/// to send someone to yet. `light` controls whether it reads against a
/// dark background (the map) or the app's normal paper background.
class PoweredByBadge extends StatelessWidget {
  final bool light;
  final double fontSize;
  const PoweredByBadge({super.key, this.light = false, this.fontSize = 10});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: light
          ? BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(4))
          : null,
      child: Text(
        'Powered by eFundaSA',
        style: TextStyle(fontSize: fontSize, color: light ? Colors.white70 : Colors.black45, fontStyle: FontStyle.italic),
      ),
    );
  }
}
