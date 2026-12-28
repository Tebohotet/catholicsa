import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'profile_menu_button.dart';
import 'app_logo.dart';

/// 2026-12-27, project owner's own report ("Fix the side panels to match
/// other pages not to go to the top, check that in all the pages") - every
/// screen that renders this header INLINE (not through PageHeaderRegistrar's
/// own above-the-Stack slot - see that file's own doc comment) left
/// HomeShell's Help/Chat rail starting at the very top of the Stack, which
/// visually covers this header's own back button and logo once the rail is
/// expanded, confirmed by grepping for every file that constructs
/// AppPageHeader without also using PageHeaderRegistrar (roughly two dozen
/// screens: every Super Admin screen, Events, Shop, the My Sales/Donations/
/// Listings/Orders/Bible notes & bookmarks screens, Know Your Stuff, the PDF
/// viewer, Messages inbox, Payment Gateway Settings, the server-driven page
/// screen...). This is a best-effort estimate of this header's own rendered
/// height, read from the fixed padding/row sizes below (12 + 20 Container
/// padding, ~21 logo row, ~48 back-button row, ~19 for a one-line subtitle),
/// not measured on a real build - generous enough to clear a one-line
/// subtitle; a wrapped two-line subtitle may still leave a little overlap.
/// Please say if any specific page still looks wrong once this is live -
/// see home_screen.dart's own use of this for the actual fix.
const kInlineAppPageHeaderOffset = 124.0;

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
  // 2026-12-28, project owner's own report + screenshot (a hymn's own
  // name - "All People That On Earth Do Dwell" - used as this header's
  // [title], wrapped across 4 lines, pushing [actions] down with it since
  // they share the title's own Row): a specific item's own, possibly long
  // name was never what this header's [title] was meant to hold - every
  // OTHER screen using this widget passes a short, fixed page name
  // (Account, Browse, a church's "About" page...) that never wraps. The
  // fix the project owner asked for isn't a smarter title - it's not
  // putting the long name there at all: [title] stays the page's own
  // short name ("Hymns"), [subtitle] its usual one-line description, and
  // the long, specific name goes here instead, its own third line, well
  // below [actions] so it can wrap as much as it needs to without ever
  // touching them. Null (the default) renders nothing extra - every
  // existing call site is unaffected.
  final String? detail;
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
  // 2026-12-26 - for a header registered into HomeShell's full-width slot
  // (PageHeaderRegistrar): that slot sits outside the page's own
  // Navigator, so Navigator.canPop/pop there would ask the wrong one. The
  // page passes its own back action instead; set, it always shows the
  // back button.
  final VoidCallback? onBack;
  const AppPageHeader(
      {super.key,
      required this.title,
      this.subtitle,
      this.detail,
      this.actions,
      this.showProfileMenu = true,
      this.showBackButton,
      this.onBack});

  @override
  Widget build(BuildContext context) {
    final showBack = onBack != null || (showBackButton ?? Navigator.canPop(context));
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
          // 2026-12-25, project owner's own report ("The back button and
          // search looks out of place") - the previous fix for "take the
          // icons to top" used CrossAxisAlignment.start on this whole row,
          // which lines up the TOP of each icon's own box with the top of
          // the title+subtitle Column - but text has its own built-in
          // whitespace above the glyph (ascent), while an Icon fills its
          // box edge-to-edge, so the icons ended up sitting visibly higher
          // than where the title's own letters actually start, looking
          // disconnected. Restructured instead of re-guessing a pixel
          // offset: title and icons now share ONE single-line row (where
          // CrossAxisAlignment.center - the natural default - lines icons
          // up with text correctly, same as it always does for a single
          // line), and the subtitle moved to its own full-width row below,
          // indented to start under the title rather than under the back
          // arrow.
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (showBack)
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: onBack ?? () => Navigator.pop(context),
                )
              else
                const SizedBox(width: 16),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontFamily: appSerif, fontSize: 22, color: Colors.white),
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
          // 2026-12-25, project owner's own ask ("Make the description
          // fit") - Browse's own subtitle ("Pick a country to see its
          // provinces, dioceses, and parishes.") was still getting cut to
          // "...a." even after freeing up room by removing QuickNavIcons
          // from this same row (see that widget's own doc comment) - this
          // had `overflow: TextOverflow.ellipsis` set with no explicit
          // maxLines, which should just wrap rather than truncate, but
          // didn't in practice. No overflow property at all now, same as
          // SectionLabel/the 4 detail screens' own headers this round -
          // nothing left able to put an ellipsis on it, so it just wraps.
          // Indented to line up under the title above (48 roughly matches
          // the back button's own default tap-target width when it's
          // shown; 16 matches the plain SizedBox spacer above when it's
          // not), now that it's a full-width row of its own instead of
          // being squeezed into the same Expanded as the icons.
          if (subtitle != null)
            Padding(
              padding: EdgeInsets.only(left: showBack ? 48 : 16, top: 2),
              child: Text(
                subtitle!,
                style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.75)),
              ),
            ),
          // See [detail]'s own doc comment above - its own row, below the
          // title/actions row AND the subtitle, so a long name can wrap as
          // far as it needs to without pushing anything else around.
          if (detail != null)
            Padding(
              padding: EdgeInsets.only(left: showBack ? 48 : 16, top: 6),
              child: Text(
                detail!,
                style: const TextStyle(fontFamily: appSerif, fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white),
              ),
            ),
        ],
        ),
      ),
    );
  }
}
