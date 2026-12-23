import 'package:flutter/material.dart';

/// Design tokens matching the original St Jude prototype - reused across
/// every screen so the app has one consistent visual language instead of
/// generic Material defaults.
class AppColors {
  static const ink = Color(0xFF26241F);
  static const paper = Color(0xFFE9E2D0);
  static const paperDark = Color(0xFFDDD3BA);
  static const stone = Color(0xFF324054);
  static const stoneDark = Color(0xFF232C3A);
  static const brass = Color(0xFFA9822F);
  static const sage = Color(0xFF4C7A5E);
}

const appSerif = 'Times New Roman';

/// The same centered, max-width content wrapper used on the church detail
/// page - one definition, reused on every screen.
///
/// [fullScreen] (2026-12-23, project owner's own ask) lets an individual
/// screen drop this wrapping on demand - the content then fills the whole
/// width instead of being capped/centered. Defaults to false everywhere,
/// so every existing call site is completely unaffected; a screen that
/// wants the toggle holds its own local `bool _fullScreen` (see
/// FullScreenToggleButton below) and passes it through here. Deliberately
/// NOT persisted/remembered - the project owner's own call: every screen
/// always starts normal (not full screen) when you open it again.
class CenteredContent extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final bool fullScreen;
  const CenteredContent({super.key, required this.child, this.maxWidth = 1200, this.fullScreen = false});

  @override
  Widget build(BuildContext context) {
    if (fullScreen) return child;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Header icon pairing with [CenteredContent.fullScreen] - a screen drops
/// this into its own header actions (see hymns_screen.dart/
/// readings_screen.dart) next to its existing icons, alongside a local
/// `bool _fullScreen` field it flips and passes to every CenteredContent
/// on that page.
class FullScreenToggleButton extends StatelessWidget {
  final bool isFullScreen;
  final VoidCallback onToggle;
  final Color color;
  const FullScreenToggleButton({super.key, required this.isFullScreen, required this.onToggle, this.color = Colors.white});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: isFullScreen ? 'Exit full screen' : 'Full screen',
      icon: Icon(isFullScreen ? Icons.fullscreen_exit : Icons.fullscreen, color: color),
      onPressed: onToggle,
    );
  }
}

/// "I. Section Title ─────" - the roman-numeral section header style
/// used throughout the prototype.
class SectionLabel extends StatelessWidget {
  final String numeral;
  final String title;
  // Optional - an admin-only "add" control next to a section header, so
  // it can be reached right from the page it adds content to (see the
  // Churches section on ParishDetailScreen) instead of only ever from a
  // separate Admin Panel. Every existing call site omits this and is
  // unaffected.
  final Widget? trailing;
  const SectionLabel({super.key, required this.numeral, required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(numeral, style: const TextStyle(color: AppColors.brass, fontStyle: FontStyle.italic, fontFamily: appSerif, fontSize: 14)),
          const SizedBox(width: 12),
          // 2026-12-23: a long title (e.g. "Christmas & New Year's Mass
          // Times") at a narrow window width threw a RenderFlex overflow
          // error (the yellow/black hazard stripe) instead of truncating,
          // since this Text had no Flexible wrapper or overflow handling
          // at all - found via the project owner's own screenshot while
          // testing the rails layout at a smaller window size, unrelated
          // to that change. Ellipsizes instead of overflowing now.
          Flexible(
            child: Text(
              title,
              style: const TextStyle(fontFamily: appSerif, fontSize: 22, color: AppColors.stoneDark),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Container(height: 1, color: AppColors.ink.withValues(alpha: 0.13))),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );
  }
}

/// Small uppercase tag - "Mass", "Live", "Communion Service", etc.
class Pill extends StatelessWidget {
  final String text;
  final String tone; // 'brass' | 'sage' | 'outline'
  const Pill(this.text, {super.key, this.tone = 'brass'});

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    BoxBorder? border;
    switch (tone) {
      case 'sage':
        bg = AppColors.sage;
        fg = Colors.white;
        break;
      case 'outline':
        bg = Colors.transparent;
        fg = AppColors.ink;
        border = Border.all(color: AppColors.ink.withValues(alpha: 0.35));
        break;
      default:
        bg = AppColors.brass;
        fg = Colors.white;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, border: border, borderRadius: BorderRadius.circular(3)),
      child: Text(text, style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
    );
  }
}

/// The gradient placeholder banner used for a church/parish that has no
/// uploaded photo yet - stone-to-dark gradient with a faint icon watermark.
class BannerPlaceholder extends StatelessWidget {
  final double height;
  final IconData icon;
  const BannerPlaceholder({super.key, this.height = 140, this.icon = Icons.church});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [AppColors.stone, AppColors.stoneDark],
        ),
      ),
      child: Center(child: Icon(icon, size: height * 0.3, color: Colors.white.withValues(alpha: 0.2))),
    );
  }
}
