import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// The app's one logo/wordmark - a single, central place so swapping in a
/// real designed logo image later (once the designers have one ready) is
/// a one-file change instead of hunting down every place "CatholicSA" was
/// typed out by hand. 2026-12-14, the project owner's own ask: "add the
/// logo to the app, for now just make CatholicSA" - there's no actual
/// logo artwork yet, so this is a text wordmark (matching the look
/// `landing_screen.dart` already used) standing in for one.
///
/// To swap in a real image later: replace the `Icon` below with
/// `Image.asset('assets/logo.png', height: iconSize)` (or similar) -
/// everywhere this widget is already used picks the change up for free.
class AppLogo extends StatelessWidget {
  final double iconSize;
  final double fontSize;
  final Color iconColor;
  final Color textColor;
  // Row (icon beside the text) vs Column (icon above the text, as the
  // Landing screen's original layout had it).
  final bool horizontal;
  const AppLogo({
    super.key,
    this.iconSize = 64,
    this.fontSize = 30,
    this.iconColor = AppColors.brass,
    this.textColor = AppColors.stoneDark,
    this.horizontal = false,
  });

  @override
  Widget build(BuildContext context) {
    final icon = Icon(Icons.church, size: iconSize, color: iconColor);
    final text = Text('CatholicSA', style: TextStyle(fontFamily: appSerif, fontSize: fontSize, color: textColor));
    if (horizontal) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [icon, SizedBox(width: iconSize * 0.18), text],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [icon, SizedBox(height: iconSize * 0.25), text],
    );
  }
}
