import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'profile_menu_button.dart';
import 'app_logo.dart';

/// The one shared header every non-tab-root screen should use from here
/// on - 2026-12-14, the project owner's own ask: "if the page is missing
/// the header and the footer, or even changing that should be at one
/// place, as an admin to be able to edit the page."
///
/// Before this, confirmed by actually reading them (not assumed): roughly
/// 34 screens under `lib/screens/` each hand-wrote their own copy of this
/// same stone-coloured header, and they'd quietly drifted apart from each
/// other - `events_screen.dart` and `shop_screen.dart` had NO back button
/// and NO way to reach the profile menu at all; `know_your_stuff_screen.dart`
/// and `my_donations_screen.dart` always showed a back button, never
/// checking whether there was actually anywhere to go back TO; others
/// checked `Navigator.canPop` correctly. None of this was a deliberate
/// per-page choice anywhere - just the same ~15 lines retyped by hand
/// each time a new screen was built, slowly diverging.
///
/// One definition now. Fixing the header means fixing it HERE - every
/// screen that uses this widget picks the fix up automatically, instead
/// of needing the same hand-edit repeated across dozens of files (the
/// exact kind of sweep this project has already needed three separate
/// times this week, just for the profile/messages icons alone).
///
/// Deliberately NOT a full page template (Scaffold/body/bottom-nav) -
/// scoped to just the header, the one piece actually proven to have
/// drifted. Screens below a bottom-nav tab already get their bottom nav
/// for free from `HomeShell` (see `bible_screen.dart`'s own
/// `showBottomNav` doc comment for the full explanation of that); the
/// handful of genuinely HomeShell-less screens already carry their own
/// bottom nav explicitly. A body/footer template is a separate, larger,
/// not-yet-scoped follow-up - not claimed finished here.
class AppPageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  // Extra icon buttons, shown between the title and the profile menu -
  // e.g. Shop's own search icon. Rendered in the order given.
  final List<Widget>? actions;
  // Defaults to true - the project owner's own "is the app universal"
  // ask means every real page should be reachable back to Account/
  // Messages, not just the ones someone remembered to add it to.
  final bool showProfileMenu;
  // null (the default) means "auto": shows a back button only when
  // Navigator.canPop(context) is actually true, exactly like
  // browse_screen.dart's own header already did correctly. Pass true/
  // false only when a screen genuinely needs to override that - e.g. a
  // screen that's sometimes a tab root and sometimes pushed.
  final bool? showBackButton;
  const AppPageHeader({super.key, required this.title, this.subtitle, this.actions, this.showProfileMenu = true, this.showBackButton});

  @override
  Widget build(BuildContext context) {
    final showBack = showBackButton ?? Navigator.canPop(context);
    // 2026-12-24, project owner's own report ("Country and province [list
    // pages] - the centering starts from Dioceses only"): every screen
    // that builds its OWN header inline (Church/Parish/Diocese/Province's
    // own hand-rolled Row) wraps that header's content in CenteredContent
    // (see e.g. province_detail_screen.dart's own header), so its back
    // arrow/title/icons line up with the centered body list underneath.
    // This shared header never did - its Row stretched to the Container's
    // own full width, so on any screen using AppPageHeader (this one and
    // every screen below a bottom-nav tab: Browse's root Countries list,
    // a country's own province list, Account, Map, Readings, Hymns...)
    // the back arrow and icons sat right at the screen edges while the
    // list below was centered to the same 1200px cap everywhere else -
    // a visible mismatch. Outer Container (the colour, the full width)
    // is untouched - only its content now gets the same CenteredContent
    // treatment as every other header in the app.
    return Container(
      width: double.infinity,
      color: AppColors.stone,
      padding: const EdgeInsets.fromLTRB(4, 12, 16, 20),
      child: CenteredContent(
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Small brand kicker, the project owner's own "add the logo to
          // the app" ask (2026-12-14) - moved out of the title block and
          // centered across the FULL header width (2026-12-23, project
          // owner: "I like this the app name on top, but it is not
          // centered"), rather than sitting left-aligned above just the
          // title. Its own row, above the back/title/actions row below,
          // so it stays centered regardless of whether there's a back
          // button or how long the title is.
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Center(
              child: AppLogo(horizontal: true, iconSize: 12, fontSize: 10, iconColor: Colors.white70, textColor: Colors.white70),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (showBack)
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                )
              else
                const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontFamily: appSerif, fontSize: 22, color: Colors.white),
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle!,
                          style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.75)),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
              // 2026-12-23: project owner's own report - "This icons are not
              // visible enough," confirmed on Chat's own help/helpdesk/legal/
              // reports/settings action icons. Root cause: every screen that
              // passes `actions` builds a plain IconButton/Icon with no colour
              // of its own, so it fell back to the ambient (dark) theme colour
              // against this header's dark stone background - nearly invisible.
              // Fixed once, here, for every screen's actions at once (same
              // "fix it here, not per-screen" reasoning as the rest of this
              // file) - an action icon that sets its own colour explicitly
              // (e.g. a red alert) still wins, since IconTheme only supplies a
              // default.
              if (actions != null)
                IconTheme.merge(
                  data: const IconThemeData(color: Colors.white),
                  child: Row(mainAxisSize: MainAxisSize.min, children: actions!),
                ),
              if (showProfileMenu) const ProfileMenuButton(embedded: true),
            ],
          ),
        ],
        ),
      ),
    );
  }
}
