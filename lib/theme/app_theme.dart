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
          // to that change. Wrapped it in Flexible to stop the crash.
          //
          // 2026-12-25, project owner's own ask ("make the Description
          // show all the text like on Bible or Hymns") - that first fix
          // also added maxLines:1 + ellipsis, which stopped the crash but
          // meant a long title like this one got cut to "Christmas & N..."
          // instead of just wrapping, unlike Bible/Hymns' own headers
          // (bible_screen.dart's headerTitle, hymns_screen.dart's own
          // header Text), which have no line limit at all and simply wrap
          // onto a second line. Dropped maxLines/overflow here to match -
          // the Flexible above is what actually prevents the overflow
          // crash (it lets this Text shrink/wrap to fit), not the ellipsis,
          // so removing just the line-limit keeps that fix intact.
          Flexible(
            child: Text(
              title,
              style: const TextStyle(fontFamily: appSerif, fontSize: 22, color: AppColors.stoneDark),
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

// 2026-12-25, project owner's own ask ("a whatsapp number is different
// from a contact number please make provision for that") - a dedicated
// WhatsApp field already existed (church/parish's own socialLinks.whatsapp,
// separate from contactPhone), but its edit-dialog field asked for a full
// "https://wa.me/27..." link to be typed/pasted by hand, which is a much
// higher bar than the plain-number "Contact phone" field right above it.
// These two small helpers let church_form_dialogs.dart/parish_form_dialogs.
// dart treat it the same way as a phone number instead: type digits in,
// get a real wa.me link stored, same as before. Shared here rather than
// duplicated in both dialog files, which already import this file.
//
// waLinkFromInput: what the admin typed -> what gets saved. A pasted link
// is kept as-is (still supported, in case someone prefers to paste one);
// anything else is treated as a number - non-digits stripped, and a
// leading 0 swapped for South Africa's own country code, same convention
// local WhatsApp-link generators use, since every number in this app so
// far is a South African one.
String waLinkFromInput(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) return trimmed;
  final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return '';
  final intl = digits.startsWith('0') ? '27${digits.substring(1)}' : digits;
  return 'https://wa.me/$intl';
}

// waNumberFromStored: what's already saved -> what the edit field shows.
// Pulls the plain digits back out of a wa.me link this same helper
// generated, so re-opening Edit shows a number to tweak, not a URL.
// Anything that isn't a wa.me link (nothing saved yet, or an unusual link
// typed in some other way) is shown back exactly as stored.
String waNumberFromStored(String stored) {
  final match = RegExp(r'wa\.me/(\d+)').firstMatch(stored);
  return match != null ? match.group(1)! : stored;
}
