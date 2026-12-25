import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../models/parish.dart';
import '../models/church.dart';
import '../providers/page_header.dart';
import '../theme/app_theme.dart';
import '../widgets/async_section.dart';
import '../widgets/church_form_dialogs.dart';
import '../widgets/parent_breadcrumb_badge.dart';
import '../widgets/round_entity_icon.dart';
import '../widgets/parish_form_dialogs.dart';
import '../widgets/profile_menu_button.dart';
import '../widgets/app_logo.dart';
import 'church_detail_screen.dart';
import '../widgets/hierarchy_summary_sections.dart';
import '../widgets/variable_sections.dart';
import 'admin_panel_screen.dart' show ParishVisibilitySection, AdminPanelScreen;

/// One level up from ChurchDetailScreen - same shape (header, quick actions,
/// section list) but everything below the header is aggregated from every
/// church in this parish rather than being this page's own data. That
/// aggregation pattern (loop over children, tag each result with which
/// child it came from) is exactly what a future DioceseDetailScreen would
/// reuse, just looping over parishes instead of churches.
class ParishDetailScreen extends StatefulWidget {
  final String parishId;
  // Defaults to true (this screen's own bottom nav shows) - correct for
  // every REAL navigation into this screen, which now all go through
  // .open() below. Only ever passed false at the two spots that embed
  // this screen directly in place of something else that's already
  // sitting inside HomeShell (BrowseScreen's and DioceseDetailScreen's
  // own "skip straight to the one item" case) - see those files' own
  // comments. 2026-12-14, project owner's own screenshot: two bottom nav
  // bars stacked on the Browse tab - this screen's own copy (added
  // 2026-12-13, see below) plus HomeShell's, because the "skip" case
  // above builds this screen directly inside a tab instead of navigating
  // to it.
  final bool showOwnBottomNav;
  const ParishDetailScreen({super.key, required this.parishId, this.showOwnBottomNav = true});

  /// Same fix as ChurchDetailScreen.open (see that file's own comment for
  /// the full crash history) - context.go() through the top-level
  /// `/:parishSlug` route below, not Navigator.push of this widget
  /// directly. Every real tap-to-open-a-parish call site should use this,
  /// not the constructor above - the constructor's `showOwnBottomNav`
  /// still defaults true for this exact path.
  static void open(BuildContext context, {required String parishId}) {
    context.go('/$parishId');
  }

  @override
  State<ParishDetailScreen> createState() => _ParishDetailScreenState();
}

class _ParishDetailScreenState extends State<ParishDetailScreen> {
  // Gates the inline "+" next to Churches below - whether this account
  // can add a church/venue to THIS parish (a registered admin there,
  // or Super Admin/Developer). See AuthService.canManageParish for why
  // this exists: so an admin looking at their own parish page doesn't
  // have to leave it and go hunting for the separate Admin Panel.
  bool _canManage = false;
  // Full screen (2026-12-23, project owner's own ask - the same toggle
  // Map/Readings/Hymns already have: "content not centered, if it is the
  // case, put full screen here too"). Defaults to false (the normal,
  // centered-at-a-reasonable-width look) - the earlier version of this
  // round's fix hardcoded full width unconditionally here, which turned
  // out to be the wrong default; this brings Parish in line with every
  // other screen that has this toggle instead. Deliberately un-persisted,
  // same "always starts normal" rule as the others.
  bool _fullScreen = false;

  @override
  void initState() {
    super.initState();
    AuthService().canManageParish(widget.parishId).then((v) {
      if (mounted) setState(() => _canManage = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      // bottomNavigationBar - added 2026-12-13, project owner's own
      // screenshot: "The bottom menu is not showing." Same real gap
      // ChurchDetailScreen already had fixed for it (see that file's own
      // 2026-12-06 comment on this exact block) - this screen is reached
      // the same way (a plain top-level go_router route, replacing the
      // whole HomeShell/bottom-nav tree underneath it, not nested inside
      // one of its 4 tabs), so it lost its bottom nav for the identical
      // reason and just never got the same fix applied. `selectedIndex: 0`
      // is a resting default (Map), not a claim this is the Map tab -
      // tapping any destination leaves this page for that tab, same as
      // ChurchDetailScreen's own copy of this bar.
      //
      // Only shown when showOwnBottomNav is true (see the field's own doc
      // comment above) - null, not just omitted, when false, so no second
      // bar gets stacked under HomeShell's own when this screen is
      // embedded directly inside a tab instead of navigated to.
      // 2026-12-20: removed this screen's own copy of the bottom nav bar
      // entirely - every page now lives inside one persistent outer shell
      // (see home_screen.dart's HomeShell) that already provides exactly
      // one bottom nav bar underneath EVERYTHING, tabs and non-tabs alike,
      // so this screen rendering its own here would just stack a second
      // one on top. `showOwnBottomNav` is left as a real constructor field
      // (still passed by browse_screen.dart/province_detail_screen.dart)
      // purely so those call sites don't need their own edit too - it no
      // longer does anything here.
      bottomNavigationBar: null,
      body: FutureBuilder<Parish>(
        future: FirestoreService().getParish(widget.parishId),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Error: ${snap.error}')));
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final parish = snap.data!;

          // 2026-12-23: extracted out of the children list below (where it
          // used to be the first thing in this screen's own body, wrapped
          // in its own SafeArea) into a local var, same move already made
          // for Map/Browse/Readings/Hymns - see page_header.dart's own doc
          // comment. HomeShell renders this full width, above the rails
          // row, through currentPageHeader/PageHeaderRegistrar instead -
          // see the children list below. No SafeArea here any more:
          // HomeShell's own header slot already wraps whatever it renders
          // in one, so this would just double up.
          final header = Container(
            width: double.infinity,
            // No padding on this outer Container (2026-12-23) - same fix
            // already applied to church_detail_screen.dart's own header,
            // same reason: padding here would shrink the banner photo
            // below in on every side instead of letting it reach the
            // actual edges. Moved onto just the foreground content
            // (the CenteredContent's own child) instead.
            decoration: BoxDecoration(
              gradient: parish.photoUrl == null ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.stone, AppColors.stoneDark]) : null,
            ),
            child: Stack(
              children: [
                // 2026-12-23, project owner's own ask ("I want to be able
                // add the banner for the parish") - same photo/darken-
                // overlay treatment as ChurchDetailScreen's own header
                // banner (see showParishFormDialog for where it's set).
                if (parish.photoUrl != null)
                  Positioned.fill(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.network(parish.photoUrl!, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                        Container(color: Colors.black.withValues(alpha: parish.photoOverlayOpacity)),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                  child: CenteredContent(
                    fullScreen: _fullScreen,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                    // Brand kicker, centered across the full header width -
                    // same widget/placement as AppPageHeader's own and
                    // Map/Readings/Hymns' own headers (2026-12-23, project
                    // owner: "please put it on other pages so I can see how
                    // it looks" - this was the one header still missing it).
                    const Padding(
                      padding: EdgeInsets.only(bottom: 6),
                      child: Center(
                        child: AppLogo(horizontal: true, iconSize: 12, fontSize: 10, iconColor: Colors.white70, textColor: Colors.white70),
                      ),
                    ),
                    // 2026-12-25, project owner's own report ("The back
                    // button and search looks out of place") - this used
                    // to be CrossAxisAlignment.start, lining up the TOP of
                    // each icon's box with the top of the title+subtitle
                    // Column below - but an Icon fills its box edge-to-edge
                    // while text has its own whitespace above the glyph
                    // (ascent), so the icons ended up sitting visibly
                    // higher than the title's own letters, looking
                    // disconnected. Restructured: this row now holds ONLY
                    // the back arrow (when shown), the title, and the
                    // search/fullscreen/profile icons - all single-line
                    // siblings, so the ordinary CrossAxisAlignment.center
                    // lines them up correctly. The subtitle and the icon+
                    // name+breadcrumb row (previously nested in the same
                    // Expanded as the title) now follow as their own
                    // full-width rows below, indented to line up under the
                    // title.
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // 2026-12-20: guarded with Navigator.canPop,
                        // same check _StoneHeader (browse_screen.dart)
                        // already used correctly - this was the real
                        // root cause of the reported "back button takes
                        // you to an empty page" bug (project owner's
                        // item 5): Browse's single-active-parish
                        // shortcut embeds this screen directly with
                        // nothing underneath to pop back to, so an
                        // unconditional Navigator.pop() here popped the
                        // whole app shell instead. Falls back to the
                        // Browse tab, the one place this screen is
                        // always reachable from, whenever there's
                        // genuinely nothing to pop to (e.g. this exact
                        // URL was opened fresh/bookmarked).
                        // 2026-12-24, project owner's own ask: that
                        // '/browse' fallback only makes sense for a
                        // signed-in visitor who actually has a Browse tab
                        // of their own to land on - a signed-out visitor
                        // who lands here cold has nowhere real for "back"
                        // to mean, so the button is dropped entirely
                        // rather than shown pointing somewhere that isn't
                        // really "back". Still shown (and still pops,
                        // same as ever) whenever there's genuinely
                        // something to pop to, signed in or not.
                        if (Navigator.canPop(context))
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            icon: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                            onPressed: () => Navigator.pop(context),
                          )
                        else if (AuthService().currentUser != null)
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            icon: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                            onPressed: () => context.go('/browse'),
                          ),
                        // 2026-12-23: this used to be a bare Spacer(), then
                        // (same day, first pass) just parish.name inline at
                        // title size - project owner's follow-up screenshot
                        // asked for the same title/subtitle shape every
                        // other page's header uses (AppPageHeader, Map,
                        // Readings, Hymns: a generic section title + a
                        // one-line description), with the specific parish's
                        // own name kept as a third, smaller line underneath
                        // rather than being the only title. "The title of
                        // the page is Parishes, See all the details about
                        // this parish... then the name of the parish in
                        // the bottom" - this is that, reusing the exact
                        // title (22/appSerif) and subtitle (12/75% white)
                        // styles AppPageHeader itself uses so this still
                        // reads as the same pattern, not a one-off.
                        Expanded(
                          // 2026-12-25, project owner's own ask ("The
                          // Description does not show the full text") -
                          // same fix as province/diocese's own copy of
                          // this header - dropped the line-limit now
                          // that QuickNavIcons is gone from this row.
                          child: const Text(
                            'Parishes',
                            style: TextStyle(fontFamily: appSerif, fontSize: 22, color: Colors.white),
                          ),
                        ),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          icon: const Icon(Icons.search, color: Colors.white, size: 20),
                          // Real URL (2026-12-20) - app.dart's
                          // '/search' route now reads these same
                          // parishId/parishName query parameters.
                          onPressed: () => context.push(
                            '/search?parishId=${Uri.encodeComponent(widget.parishId)}&parishName=${Uri.encodeComponent(parish.name)}',
                          ),
                        ),
                        // bibleShowsOwnBottomNav follows the same flag as
                        // this screen's own bottomNavigationBar above, not
                        // a hardcoded true - when this screen is embedded
                        // with showOwnBottomNav: false (HomeShell already
                        // underneath), a Bible screen pushed from here
                        // shouldn't add a second bar either, same reasoning
                        // as 2026-12-14's fix for this screen's own bar.
                        // When showOwnBottomNav is true (the normal case,
                        // see its own doc comment), this still works exactly
                        // as the original 2026-12-13 fix intended: a Bible
                        // screen pushed from here genuinely needs its own
                        // bottom nav bar too.
                        FullScreenToggleButton(
                          isFullScreen: _fullScreen,
                          onToggle: () => setState(() {
                            _fullScreen = !_fullScreen;
                            // Only tags Browse's own tab (1) for HomeShell's
                            // rails-hiding - see fullScreenRailsHiddenForTab's
                            // own doc comment. Skipped when this screen is
                            // genuinely pushed/routed elsewhere
                            // (showOwnBottomNav: true): there, path-based
                            // realIndex could be any tab (or none), so tying
                            // this toggle to tab 1 would risk hiding some
                            // OTHER tab's rails instead.
                            if (!widget.showOwnBottomNav) {
                              fullScreenRailsHiddenForTab.value = _fullScreen ? 1 : null;
                            }
                          }),
                        ),
                        const ProfileMenuButton(embedded: true),
                      ],
                    ),
                    // 2026-12-25: moved out of the row above (see its own
                    // doc comment) - indent (20) matches the back arrow's
                    // own rendered width (zero padding/constraints, icon
                    // size 20) on the same condition that decides whether
                    // it's shown at all, so this still lines up under the
                    // title either way.
                    Padding(
                      padding: EdgeInsets.only(
                        left: (Navigator.canPop(context) || AuthService().currentUser != null) ? 20 : 0,
                        top: 2,
                      ),
                      child: Text(
                        'See all the details about this parish.',
                        style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.75)),
                      ),
                    ),
                    // 2026-12-24 (moved here from up by the back
                    // arrow/generic "Parishes" title, then widened
                    // again the same day): project owner's own
                    // asks, in order - "I need it near the name of
                    // the church under the title, like on
                    // church," then "it should look like that,
                    // covering both church name and breadcrumb on
                    // the left" (pointing at ChurchDetailScreen's
                    // own icon, which spans its whole name/address/
                    // breadcrumb block, not just a single line).
                    // This Row now does the same: one icon,
                    // vertically spanning the name AND the diocese
                    // breadcrumb below it.
                    Padding(
                      padding: EdgeInsets.only(
                        left: (Navigator.canPop(context) || AuthService().currentUser != null) ? 20 : 0,
                        top: 2,
                      ),
                      child: Row(
                        // 2026-12-25, project owner's own report
                        // ("The icons looks a bit down") - matches
                        // Church's own icon alignment now (centered
                        // against the whole name+breadcrumb block,
                        // not pinned to just the name's own top edge).
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: RoundEntityIcon(
                              size: 36,
                              iconUrl: parish.iconUrl,
                              bannerUrl: parish.photoUrl,
                              fallbackIcon: Icons.church,
                              canManage: _canManage,
                              onPicked: (file) async {
                                await FirestoreService().setParishIcon(parishId: widget.parishId, file: file);
                                if (mounted) setState(() {});
                              },
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  parish.name,
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.white),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                // 2026-12-24, project owner's own ask - the
                                // same "which [parent] does this belong to"
                                // link Church detail already shows (linking
                                // back to its parish), one level up: this
                                // parish's own diocese. A small scoped fetch
                                // of its own (not threaded through the outer
                                // FutureBuilder above) since the diocese isn't
                                // known until parish.dioceseId is - the rest
                                // of the page doesn't wait on it.
                                //
                                // 2026-12-24 fix - this used to be a raw
                                // Navigator.push ("so it stays poppable, same
                                // as every other real step in this
                                // hierarchy"), which left go_router's own
                                // bookkeeping out of sync with the real
                                // Navigator - confirmed to be the cause of the
                                // "tap a church again after a breadcrumb
                                // detour and nothing happens" bug (see
                                // ChurchDetailScreen._openParish's own, much
                                // longer version of this comment for the full
                                // story). context.push() fixes that while
                                // still adding a page rather than replacing
                                // the stack, same as the old push - EXCEPT
                                // when this very page is itself embedded
                                // inside the Browse tab's own Navigator
                                // (widget.showOwnBottomNav false - Browse's
                                // single-active-parish shortcut, see this
                                // widget's own doc comment). From in there,
                                // push() can't resolve a route that only
                                // lives on the outer shell - the exact,
                                // separately-diagnosed crash class
                                // ChurchDetailScreen.open's own doc comment
                                // describes in detail ("4th fix attempt for
                                // the same crash"). context.go() is that
                                // method's own proven-safe escape hatch for
                                // this exact situation, so it's used here too
                                // whenever this page is the embedded copy.
                                // 2026-12-24 fix - project owner's own report:
                                // with today's real data (one active parish,
                                // one diocese), a signed-out visitor who
                                // follows this badge up to the diocese just
                                // gets sent straight back to this exact same
                                // parish by DioceseDetailScreen's own "skip
                                // when there's only one parish" rule - a
                                // pointless, confusing click that looks like
                                // it does nothing. First attempt hid this
                                // badge entirely for non-admins; project
                                // owner corrected that same day ("Not hide it
                                // but make it not clickable") - it should
                                // stay visible (it still tells a visitor
                                // which diocese this parish belongs to),
                                // just inert.
                                // 2026-12-24, second correction - this was
                                // _canManage-gated (admin-only); project
                                // owner's own words when first asked about
                                // this ("keep it there without a link if a
                                // user is not logged in") say ANY signed-in
                                // visitor, not just an admin, should be able
                                // to use it - only a signed-OUT visitor gets
                                // the inert version.
                                FutureBuilder<Map<String, dynamic>>(
                                  future: FirestoreService().getDioceseById(parish.dioceseId),
                                  builder: (context, dioceseSnap) {
                                    final dioceseName = dioceseSnap.data?['name'] as String?;
                                    if (dioceseName == null) return const SizedBox.shrink();
                                    return ParentBreadcrumbBadge(
                                      label: dioceseName,
                                      onTap: () => widget.showOwnBottomNav
                                          ? context.push('/diocese/${parish.dioceseId}')
                                          : context.go('/diocese/${parish.dioceseId}'),
                                      enabled: AuthService().currentUser != null,
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Round 9, project owner's own ask ("The same
                    // as the church, Please keep it uniform"):
                    // the phone/email/Facebook row that used to
                    // sit right here, styled as small white pills
                    // inside this dark banner, has moved down to
                    // its own section below (matching Church's
                    // own quick-actions row exactly - see that
                    // Wrap further down), with WhatsApp added to
                    // match. Nothing contact-related left in the
                    // banner itself any more, same as Church.
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );

          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // tabIndex null (showOwnBottomNav true - the normal case:
                // reached via ParishDetailScreen.open()'s top-level
                // '/:parishSlug' route, or any other genuine push) since a
                // pushed/standalone-routed page isn't an IndexedStack
                // branch root and doesn't need the active-tab gating -
                // see PageHeaderRegistrar's own doc comment. tabIndex 1
                // (Browse) only when showOwnBottomNav is false, meaning
                // this is BrowseScreen's own single-active-parish shortcut
                // embedding this screen directly as the Browse tab's own
                // root content (today's real production case - St Jude
                // Parish is the one active parish).
                PageHeaderRegistrar(tabIndex: widget.showOwnBottomNav ? null : 1, header: header),
                CenteredContent(
                  fullScreen: _fullScreen,
                  child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Round 9: moved down from the dark banner
                          // above (see that Column's own comment) and
                          // restyled to match church_detail_screen.dart's
                          // own quick-actions Wrap exactly (same
                          // OutlinedButton ink/brass theme, same icon
                          // sizes and padding) instead of the small white
                          // pills this used to be, plus a WhatsApp button
                          // added to match - the data for it
                          // (parish.socialLinks['whatsapp']) already
                          // existed, there was just no button for it here.
                          // Get Directions and "I'm here" (check-in) stay
                          // Church-only on purpose - both need one single
                          // pinned location, and a parish can cover
                          // several churches, so there's no one place to
                          // send either of them from this page.
                          // Round 10, project owner's own ask ("Description
                          // and url for parish screen") - a free-text
                          // "about this parish" blurb, shown only when an
                          // admin has actually written one (same
                          // empty-means-hide convention as every contact
                          // field on this page already uses). Sits above
                          // the contact-buttons row so a visitor reads
                          // about the parish before jumping to contact it.
                          if (parish.description.isNotEmpty) ...[
                            Text(
                              parish.description,
                              style: const TextStyle(fontSize: 14, height: 1.5, color: AppColors.ink),
                            ),
                            const SizedBox(height: 16),
                          ],
                          // 2026-12-25, project owner's own ask ("Make the
                          // icons small so that it doesn't use 3 lines for
                          // socials, may be 2") - every button here already
                          // only shows up when its own field is actually
                          // set (if parish.contactPhone.isNotEmpty, etc.) -
                          // that part was already in place; what wasn't was
                          // small enough to fit 5 possible buttons (phone,
                          // email, WhatsApp, Facebook, Website) into 2 rows
                          // on a narrow phone screen. Smaller icon, tighter
                          // padding, and a smaller label matching this same
                          // shrink on church_detail_screen.dart's own copy
                          // of this row, so the two stay visually uniform.
                          Wrap(
                            spacing: 8, runSpacing: 8,
                            children: [
                              if (parish.contactPhone.isNotEmpty)
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.ink, side: BorderSide(color: AppColors.ink.withValues(alpha: 0.3)), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), textStyle: const TextStyle(fontSize: 12)),
                                  onPressed: () => launchUrl(Uri.parse('tel:${parish.contactPhone}')),
                                  icon: const Icon(Icons.phone, size: 14),
                                  label: Text(parish.contactPhone),
                                ),
                              if (parish.contactEmail.isNotEmpty)
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.ink, side: BorderSide(color: AppColors.ink.withValues(alpha: 0.3)), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), textStyle: const TextStyle(fontSize: 12)),
                                  onPressed: () => launchUrl(Uri.parse('mailto:${parish.contactEmail}')),
                                  icon: const Icon(Icons.email_outlined, size: 14),
                                  label: const Text('Email'),
                                ),
                              if (parish.socialLinks['whatsapp'] != null)
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.ink, side: BorderSide(color: AppColors.ink.withValues(alpha: 0.3)), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), textStyle: const TextStyle(fontSize: 12)),
                                  onPressed: () => launchUrl(Uri.parse(parish.socialLinks['whatsapp']!), mode: LaunchMode.externalApplication),
                                  icon: const Icon(Icons.chat, size: 14),
                                  label: const Text('WhatsApp'),
                                ),
                              if (parish.socialLinks['facebook'] != null)
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.ink, side: BorderSide(color: AppColors.ink.withValues(alpha: 0.3)), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), textStyle: const TextStyle(fontSize: 12)),
                                  onPressed: () => launchUrl(Uri.parse(parish.socialLinks['facebook']!), mode: LaunchMode.externalApplication),
                                  icon: const Icon(Icons.facebook, size: 14),
                                  label: const Text('Facebook'),
                                ),
                              // Round 10, project owner's own ask ("Description
                              // and url for parish screen") - reuses the
                              // existing socialLinks map (same storage as
                              // Facebook/WhatsApp above) under a new
                              // 'website' key, rather than a separate
                              // top-level field, since it's just another
                              // external link in the same shape.
                              if (parish.socialLinks['website'] != null)
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.ink, side: BorderSide(color: AppColors.ink.withValues(alpha: 0.3)), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), textStyle: const TextStyle(fontSize: 12)),
                                  onPressed: () => launchUrl(Uri.parse(parish.socialLinks['website']!), mode: LaunchMode.externalApplication),
                                  icon: const Icon(Icons.language, size: 14),
                                  label: const Text('Website'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          // The only reachable place a Super Admin who
                          // isn't personally registered as this parish's
                          // own admin can flip "Visible in public
                          // Browse" - the Admin Panel screen that also
                          // has this switch is only linked from the
                          // Account screen's own "Admin Of" list, which
                          // a Super Admin visiting someone else's parish
                          // wouldn't be on. _canManage already covers
                          // Super Admin/Developer for ANY parish (see
                          // AuthService.canManageParish), not just one
                          // you're personally an admin of.
                          if (_canManage) ...[
                            ParishVisibilitySection(parishId: widget.parishId),
                            const SizedBox(height: 10),
                            // The project owner's own ask: being a Super
                            // Admin should be enough to manage ANY parish
                            // from right here in Browse, not just the
                            // one-off toggle above - without this, the
                            // Admin Panel (GPS-setting, verification,
                            // finance, payment settings, and everything
                            // else in it) was only ever reachable via the
                            // Account screen's "Admin Of" list, which only
                            // lists parishes you're personally registered
                            // as admin of. A Super Admin exploring Browse
                            // and landing on a parish they aren't
                            // personally registered for had no way in at
                            // all. See AuthService.getAdminProfile for the
                            // matching fix that makes everything *inside*
                            // the Admin Panel also work correctly once
                            // you're here as a Super Admin, not just
                            // reachable.
                            Wrap(
                              spacing: 10, runSpacing: 10,
                              children: [
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.brass, side: const BorderSide(color: AppColors.brass)),
                                  onPressed: () => AdminPanelScreen.open(context, parishId: widget.parishId),
                                  icon: const Icon(Icons.admin_panel_settings_outlined, size: 16),
                                  label: const Text('Manage this parish'),
                                ),
                                // Round 9, project owner's own ask ("URL
                                // Links and ability to edit") - Parish
                                // never had an edit form anywhere before
                                // this; see showParishFormDialog's own
                                // doc comment for the full reasoning.
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.brass, side: const BorderSide(color: AppColors.brass)),
                                  onPressed: () => showParishFormDialog(context, parish: parish, onSaved: () => setState(() {})),
                                  icon: const Icon(Icons.edit_outlined, size: 16),
                                  label: const Text('Edit this parish'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                          ],
                          SectionLabel(
                            numeral: 'I',
                            title: 'Churches',
                            trailing: _canManage
                                ? PopupMenuButton<String>(
                                    tooltip: 'Add a church or Mass venue',
                                    icon: const Icon(Icons.add_circle_outline, size: 20, color: AppColors.brass),
                                    padding: EdgeInsets.zero,
                                    // Project owner: tapped this "+" on a
                                    // parish page and the dialog never
                                    // opened. Calling showDialog() directly
                                    // inside PopupMenuButton's onSelected is
                                    // a known Flutter trap - the popup
                                    // menu's own route is still in the
                                    // middle of popping itself when
                                    // onSelected fires, and on this app's
                                    // nested go_router Navigators (this
                                    // page sits on the Browse tab's own
                                    // branch Navigator, not the root one)
                                    // that race can make showDialog resolve
                                    // the wrong Navigator and silently do
                                    // nothing instead of throwing a visible
                                    // error. Deferring to the next frame
                                    // (after the menu has actually finished
                                    // closing) is the standard fix.
                                    onSelected: (v) {
                                      WidgetsBinding.instance.addPostFrameCallback((_) {
                                        if (!context.mounted) return;
                                        if (v == 'church') {
                                          showChurchFormDialog(context, parishId: widget.parishId, onSaved: (_) => setState(() {}));
                                        } else {
                                          showVenueFormDialog(context, parishId: widget.parishId, onSaved: (_) => setState(() {}));
                                        }
                                      });
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(value: 'church', child: Text('Add Church')),
                                      PopupMenuItem(value: 'venue', child: Text('Add Mass Venue')),
                                    ],
                                  )
                                : null,
                          ),
                          AsyncSection<List<Church>>(
                            future: FirestoreService().getChurches(widget.parishId).then((l) => l.where((c) => c.isActive).toList()),
                            isEmpty: (l) => l.isEmpty,
                            emptyMessage: 'No churches added to this parish yet.',
                            builder: (context, churches) => Column(
                              children: churches.map((c) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: c.photoUrl != null
                                    ? ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: Image.network(c.photoUrl!, width: 36, height: 36, fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) => const Icon(Icons.church, color: AppColors.brass, size: 20)),
                                      )
                                    : const Icon(Icons.church, color: AppColors.brass, size: 20),
                                title: Text(c.name),
                                subtitle: Text(c.address, maxLines: 1, overflow: TextOverflow.ellipsis),
                                trailing: const Icon(Icons.chevron_right, size: 18),
                                onTap: () => ChurchDetailScreen.open(context, parishId: widget.parishId, churchId: c.id, backLabel: parish.name),
                              )).toList(),
                            ),
                          ),

                          // 2026-12-25, project owner's own question ("The
                          // Christmas mass will hide after christmas? Do I
                          // have an option to hide it?") - each individual
                          // Dec 24/25/31/Jan 1 entry already drops off this
                          // section on its own once its own date/time has
                          // passed (see _ChristmasServicesSection's own
                          // _load(), hidePast: true) - but there was no way
                          // to hide the WHOLE section by hand, unlike
                          // Notices/Prayers/Courses/Gallery/Marketplace
                          // below, which already hide themselves when
                          // empty. parish.hideChristmasSection is that
                          // manual switch - hidden from everyone else once
                          // turned on, but an admin still sees it (with a
                          // note saying so) and the toggle to turn it back
                          // on, same "hidden means admin-only" convention
                          // as those other sections' own includeHidden flag.
                          if (!parish.hideChristmasSection || _canManage) ...[
                            const SizedBox(height: 28),
                            SectionLabel(
                              numeral: 'II',
                              title: "Christmas & New Year's Mass Times",
                              trailing: _canManage
                                  ? IconButton(
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      tooltip: parish.hideChristmasSection ? 'Show to visitors again' : 'Hide from visitors',
                                      icon: Icon(parish.hideChristmasSection ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18, color: AppColors.brass),
                                      onPressed: () async {
                                        await FirestoreService().setParishHideChristmasSection(widget.parishId, !parish.hideChristmasSection);
                                        if (mounted) setState(() {});
                                      },
                                    )
                                  : null,
                            ),
                            if (_canManage && parish.hideChristmasSection)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 8),
                                child: Text('Hidden from visitors - only you can see this section.', style: TextStyle(fontSize: 11, color: Colors.black45, fontStyle: FontStyle.italic)),
                              ),
                            _ChristmasServicesSection(parishId: widget.parishId),
                          ],

                          // 2026-12-20, project owner's own ask (item 10):
                          // "Can we hide all the empty items, the
                          // numbering will be automated... if the item is
                          // null, hide it, show only what the user need to
                          // see, not empty headings?" These 5 sections -
                          // Notices/Prayers/Courses/Gallery/Marketplace -
                          // are exactly the kind that can genuinely be
                          // empty for a parish with nothing posted yet in
                          // one of them, unlike "Churches" and "Christmas &
                          // New Year's Mass Times" above (always shown,
                          // hand-numbered I/II same as before). See
                          // widgets/variable_sections.dart for how the
                          // hide+renumber logic works - each Future below
                          // is built ONCE and reused for both its own
                          // emptiness check and its SummarySection's own
                          // `future:` prop, so nothing gets fetched twice.
                          // includeHidden: _canManage - same "admin sees
                          // everything" rule as the rest of this screen's
                          // own admin-only sections above, now that a
                          // hidden church's notices/prayers/courses/
                          // media/listings are correctly excluded for
                          // everyone else (see content_courses_service.dart
                          // and marketplace_admin_service.dart).
                          Builder(builder: (context) {
                            final noticesFuture = FirestoreService().getParishNotices(widget.parishId, includeHidden: _canManage);
                            final prayersFuture = FirestoreService().getParishPrayers(widget.parishId, includeHidden: _canManage);
                            final coursesFuture = FirestoreService().getParishCourses(widget.parishId, includeHidden: _canManage);
                            final galleryFuture = FirestoreService().getParishApprovedMedia(widget.parishId, includeHidden: _canManage);
                            final productsFuture = FirestoreService().getParishProducts(widget.parishId, includeHidden: _canManage);
                            return VariableSections(
                              startNumeral: 3,
                              sections: [
                                VariableSection(
                                  title: 'Parochial Notices',
                                  isEmptyFuture: noticesFuture.then((l) => l.isEmpty),
                                  content: NoticesSummarySection(future: noticesFuture, tagKey: 'churchName'),
                                ),
                                VariableSection(
                                  title: 'Prayers',
                                  isEmptyFuture: prayersFuture.then((l) => l.isEmpty),
                                  content: PrayersSummarySection(future: prayersFuture, tagKey: 'churchName'),
                                ),
                                VariableSection(
                                  title: 'Courses',
                                  isEmptyFuture: coursesFuture.then((l) => l.isEmpty),
                                  content: CoursesSummarySection(future: coursesFuture, tagKey: 'churchName'),
                                ),
                                VariableSection(
                                  title: 'Gallery',
                                  isEmptyFuture: galleryFuture.then((l) => l.isEmpty),
                                  content: GallerySummarySection(future: galleryFuture),
                                ),
                                VariableSection(
                                  title: 'Marketplace',
                                  isEmptyFuture: productsFuture.then((l) => l.isEmpty),
                                  content: ProductsSummarySection(future: productsFuture, tagKey: 'churchName', parishId: widget.parishId),
                                ),
                              ],
                            );
                          }),

                          const SizedBox(height: 40),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// "Christmas & New Year's Mass Times" summary, right on the Parish page
/// itself - project owner's own ask: "On the parish the Christmas mass
/// is should be there for them to see." Until now, these (entered via
/// the Mass-schedule seed script, or by hand through Add/Edit Service's
/// own extended date range) only ever showed on each individual
/// church's own page - a visitor browsing straight to the parish had no
/// way to see them without opening every church one at a time. Pulls
/// real + template-generated services (getUpcomingServicesWithTemplates
/// already merges both - see mass_schedule_service.dart) across every
/// active church in the parish, filtered down to just Dec 24, Dec 25,
/// Dec 31, and Jan 1 - whichever of those is still upcoming, excluding
/// anything explicitly marked Cancelled. Uses a 400-day window (the same
/// range Add/Edit Service's own date picker allows), so this works
/// year-round, not only in December, and a church two levels down only
/// needs one real "Cancelled" entry to drop off this list, same as
/// everywhere else Mass times are shown.
class _ChristmasServicesSection extends StatelessWidget {
  final String parishId;
  const _ChristmasServicesSection({required this.parishId});

  static bool _isChristmasOrNewYear(DateTime d) =>
      (d.month == 12 && (d.day == 24 || d.day == 25 || d.day == 31)) ||
      (d.month == 1 && d.day == 1);

  Future<List<({ServiceEntry service, String churchName})>> _load() async {
    final churches = await FirestoreService().getChurches(parishId).then((l) => l.where((c) => c.isActive).toList());
    final results = <({ServiceEntry service, String churchName})>[];
    for (final church in churches) {
      final services = await FirestoreService().getUpcomingServicesWithTemplates(parishId, church.id, daysAhead: 400, hidePast: true);
      for (final s in services) {
        if (s.type != 'Cancelled' && _isChristmasOrNewYear(s.date)) {
          results.add((service: s, churchName: church.name));
        }
      }
    }
    results.sort((a, b) => a.service.dateTime.compareTo(b.service.dateTime));
    return results;
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static String _monthDay(DateTime d) => '${_months[d.month - 1]} ${d.day}';

  @override
  Widget build(BuildContext context) {
    return AsyncSection<List<({ServiceEntry service, String churchName})>>(
      future: _load(),
      isEmpty: (l) => l.isEmpty,
      emptyMessage: "No Christmas or New Year's Mass times added yet.",
      builder: (context, items) => Column(
        children: items.map((it) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.celebration_outlined, color: AppColors.brass, size: 20),
          title: Text('${_monthDay(it.service.date)} - ${it.service.time}'),
          subtitle: Text(
            it.churchName +
                (it.service.type == 'CommunionService' ? ' - Communion Service' : '') +
                (it.service.language != 'EN' ? ' (${it.service.language})' : ''),
          ),
        )).toList(),
      ),
    );
  }
}