import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../models/church.dart';
import '../models/parish.dart';

import '../providers/page_header.dart';
import '../providers/page_help_menu.dart';
import '../widgets/page_help_content.dart';
import '../theme/app_theme.dart';
import '../widgets/share_button.dart';
import '../widgets/async_section.dart';
import '../widgets/church_form_dialogs.dart';
import '../widgets/parent_breadcrumb_badge.dart';
import '../widgets/profile_menu_button.dart';
import '../widgets/variable_sections.dart';
import 'admin_panel_screen.dart' show AdminPanelScreen, ChurchVisibilitySection;
import 'course_list_screen.dart';
import 'church_detail/map_popup.dart';
import 'church_detail/horarium_section.dart';
import 'church_detail/confessions_section.dart';
import 'church_detail/mass_intentions_section.dart';
import 'church_detail/marketplace_section.dart';
import 'church_detail/devotions_section.dart';
import 'church_detail/clergy_section.dart';
import 'church_detail/associations_section.dart';
import 'church_detail/photo_gallery.dart';
import 'church_detail/finances_section.dart';
import 'church_detail/comments_section.dart';
import 'church_detail/favourite_button.dart';
import 'church_detail/checkin_button.dart';
import 'church_detail/notices_section.dart';
import 'church_detail/song_book_dialog.dart';
import 'church_detail/prayers_dialog.dart';


IconData _buildingIcon(String type) {
  switch (type) {
    case 'Cathedral':
    case 'Basilica':
      return Icons.account_balance;
    case 'Convent':
    case 'Chapel':
      return Icons.home_work;
    default:
      return Icons.church;
  }
}

class ChurchDetailScreen extends StatefulWidget {
  final String parishId;
  final String churchId;
  final String? parishName;
  final String backLabel;
  // 2026-12-23, project owner's own report ("Back button only takes me to
  // map, please check") - see this screen's own back-arrow onPressed and
  // open()'s own doc comment below for the full story. The real path to
  // go back to, if the caller knows one; falls back to this church's own
  // parish (always a sensible "back" destination, and always known, unlike
  // "wherever you actually tapped from") when a caller doesn't pass one.
  final String? backTo;
  const ChurchDetailScreen({super.key, required this.parishId, required this.churchId, this.parishName, this.backLabel = 'Home', this.backTo});

  // Navigates to this church through the real go_router route
  // (/church/:parishId/:churchId, registered in app.dart) instead of a
  // plain Navigator.push - project owner's own bug report: refreshing
  // while viewing a church dropped back to whichever screen you'd
  // drilled in from (Map, Browse, Parish, a favourite on Account, an
  // Event), not the exact church, because none of those entry points
  // ever actually routed through the one real church URL that already
  // existed - it was only ever used for share links/QR codes and a
  // cold-start deep link until now. Every place that used to push
  // ChurchDetailScreen directly now calls this instead, so the URL (and
  // therefore a refresh) is correct no matter which screen you came
  // from. `backLabel`/`backTo` travel as query parameters, the same
  // pattern already used by the Hymns PDF viewer route for its own
  // url/title.
  static void open(BuildContext context, {required String parishId, required String churchId, String? backLabel, String? backTo}) {
    final params = {
      if (backLabel != null) 'backLabel': backLabel,
      if (backTo != null) 'backTo': backTo,
    };
    final uri = Uri(path: '/church/$parishId/$churchId', queryParameters: params.isEmpty ? null : params);
    // context.go(), 4th fix attempt for the same crash - this time based
    // on directly testing the live site by hand, not just reading the
    // code. Removing `parentNavigatorKey` (3rd attempt) was real progress
    // - confirmed by cold-loading this exact URL straight in a browser,
    // which now opens correctly - but push() from inside the app still
    // failed the same way straight after, even against that now-plain
    // route. Isolated it properly this time: cold-loading the URL (which
    // go_router resolves the same way go() does, rebuilding the whole
    // match from scratch) works every time; it's specifically push()
    // reached from inside the StatefulShellRoute (i.e. from Map/Browse/
    // Readings/Hymns, which is every single real entry point in this
    // app) that go_router can't resolve. go() sidesteps that by using the
    // exact mechanism just confirmed working. One real, known trade-off:
    // "back" from a church page opened this way now returns to whichever
    // tab currently shows under it, not necessarily the exact screen you
    // tapped it from (same trade-off noted the first time go() was tried,
    // 2nd attempt) - go() REPLACES the stack rather than pushing onto it,
    // so context.canPop() is false essentially every time this screen
    // opens, not just in some rare edge case. That's exactly why its own
    // back arrow used to fall back to a bare, hardcoded '/map' regardless
    // of where you actually came from - this `backTo` is what fixes it.
    context.go(uri.toString());
  }

  @override
  State<ChurchDetailScreen> createState() => _ChurchDetailScreenState();
}

class _ChurchDetailScreenState extends State<ChurchDetailScreen> {
  bool _previewPhotos = false;

  // Gates the inline edit icon in the icon row below - whether this
  // account can edit THIS church (a registered admin of its parish, or
  // Super Admin/Developer). Same reasoning as ParishDetailScreen's
  // _canManage: fix it from the page you're already looking at,
  // instead of a trip to the separate Admin Panel.
  bool _canManage = false;

  // Full screen (2026-12-23, project owner's own follow-up: "Center this
  // page please" - the 2026-12-23 fullScreen:true swap above dropped the
  // 960 cap unconditionally to fix a real gap/left-alignment bug, but that
  // made the page wide ALL the time with no way back, which isn't what was
  // wanted either. Same toggle Parish/Map/Readings/Hymns already have:
  // defaults to false (centered, the normal look), with an explicit button
  // to go wide. Deliberately un-persisted, same "always starts normal"
  // rule as the others. No tie into fullScreenRailsHiddenForTab here - this
  // screen is a plain top-level route (not one of HomeShell's 4 tabs, see
  // this screen's own open() comment above), so there's no tab index for
  // that flag to key off; same known gap ParishDetailScreen has when it's
  // genuinely pushed rather than embedded in Browse.
  bool _fullScreen = false;

  // Placeholder images purely to preview layout - real churches show clean
  // gradient/icon placeholders by default until an admin uploads real photos.
  static const _sampleBanner = 'https://picsum.photos/seed/catholicsa-banner/800/400';
  static const _sampleLogo = 'https://picsum.photos/seed/catholicsa-logo/200/200';
  static const _samplePhotos = [
    {'url': 'https://picsum.photos/seed/catholicsa-1/400/400', 'caption': 'Sunday Mass, Feast of St Jude', 'date': '20 Jul 2026', 'uploadedBy': 'Fr Jan Mostert OSFS', 'kind': 'image', 'isSample': 'true'},
    {'url': 'https://picsum.photos/seed/catholicsa-2/400/400', 'caption': 'Parish Feast Day procession', 'date': '15 Jun 2026', 'uploadedBy': 'Marilyn C.', 'kind': 'image', 'isSample': 'true'},
    {'url': 'https://picsum.photos/seed/catholicsa-3/400/400', 'caption': 'First Holy Communion', 'date': '10 May 2026', 'uploadedBy': 'Parish Office', 'kind': 'image', 'isSample': 'true'},
    {'url': 'https://picsum.photos/seed/catholicsa-1/400/400', 'caption': 'Adoration, Thursday evening', 'date': '18 Jul 2026', 'uploadedBy': 'Parish Office', 'kind': 'video', 'isSample': 'true'},
  ];

  @override
  void initState() {
    super.initState();
    AuthService().canManageParish(widget.parishId).then((v) {
      if (mounted) setState(() => _canManage = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final parishId = widget.parishId;
    final churchId = widget.churchId;
    final service = FirestoreService();
    return Scaffold(
      backgroundColor: AppColors.paper,
      // bottomNavigationBar - added back 2026-12-06, project owner's own
      // ask after the routing fix above made this a plain full-screen
      // page: "Please add the menu at bottom of the church." At the time
      // that was the right fix - this screen had no bottom nav of its own
      // at all.
      //
      // 2026-12-20: removed again, this time for good - found live via a
      // screenshot the project owner sent of a church page showing TWO
      // bottom nav bars stacked on top of each other. Root cause: the
      // same day's bigger routing change (see home_screen.dart's HomeShell
      // and app.dart's own comment) wrapped literally every page in the
      // app, this one included, in one single persistent outer shell that
      // already provides exactly one real bottom nav bar underneath
      // everything. This screen's own copy above was supposed to have
      // been deleted as part of that same cleanup - parish_detail_screen.dart
      // and bible_screen.dart both got that cleanup correctly (see their
      // own `bottomNavigationBar: null` and comments) - but this file was
      // missed, so its old 2026-12-06 bar kept rendering on top of
      // HomeShell's own, directly above it, which is exactly the two
      // stacked bars in that screenshot. `null`, not just omitted, so
      // there's no ambiguity that this is deliberate, not an oversight.
      bottomNavigationBar: null,
      body: FutureBuilder(
        future: Future.wait([service.getChurch(parishId, churchId), service.getParish(parishId)]),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Error: ${snap.error}')));
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final church = snap.data![0] as Church;
          final parish = snap.data![1] as Parish;

          final phone = church.contactPhone.isNotEmpty ? church.contactPhone : parish.contactPhone;
          final email = church.contactEmail.isNotEmpty ? church.contactEmail : parish.contactEmail;
          final facebook = church.socialLinks['facebook'] ?? parish.socialLinks['facebook'];
          final whatsapp = church.socialLinks['whatsapp'] ?? parish.socialLinks['whatsapp'];

          // 2026-12-23 (project owner's own ask: "Center all the pages...
          // keep the app constant on every page") - pulled out of the
          // scrolling body and registered through PageHeaderRegistrar
          // instead, same move as Parish/Province/Diocese's own headers
          // this same round (see page_header.dart) - this was the last of
          // the originally-flagged 5 hand-rolled-header screens
          // (Church/Parish/Diocese/Province/Readings) still putting its
          // header inside the one shared SingleChildScrollView, so it
          // scrolled away with everything else instead of staying pinned.
          // tabIndex: null, unconditionally - unlike Parish/Province/
          // Diocese, ChurchDetailScreen has no single-item-skip/
          // showOwnBottomNav case: it's only ever reached through
          // ChurchDetailScreen.open() (a real context.go(), confirmed by
          // the back-arrow comment above), never embedded directly as one
          // of HomeShell's own tab roots.
          final header = SafeArea(
                  bottom: false,
                  child: Container(
                    width: double.infinity,
                    // 2026-12-20: padding moved off this Container and onto
                    // just the foreground content below (see the new
                    // Padding wrapping the Center widget further down) -
                    // project owner's own ask (item 8): "I don't like the
                    // border I have on the picture, can't it be full." The
                    // padding used to apply to this whole Container, which
                    // shrank the Positioned.fill photo/gradient layers
                    // inward on every side instead of letting the banner
                    // photo actually reach the edges.
                    decoration: BoxDecoration(
                      gradient: _previewPhotos ? null : const LinearGradient(
                        begin: Alignment.topLeft, end: Alignment.bottomRight,
                        colors: [AppColors.stone, AppColors.stoneDark],
                      ),
                    ),
                    child: Stack(
                      children: [
                        if (church.photoUrl != null)
                          Positioned.fill(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.network(church.photoUrl!, fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                                // Admin-adjustable (see "Darken photo" slider
                                // in showChurchFormDialog) - was a fixed 0.35
                                // for every church until the project owner
                                // reported some photos still washed out the
                                // white name/address text on top of them.
                                Container(color: Colors.black.withValues(alpha: church.photoOverlayOpacity)),
                              ],
                            ),
                          )
                        else if (_previewPhotos)
                          Positioned.fill(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.network(_sampleBanner, fit: BoxFit.cover),
                                Container(color: Colors.black.withValues(alpha: 0.35)),
                              ],
                            ),
                          )
                        else
                          Positioned.fill(
                            child: Align(
                              alignment: Alignment.topRight,
                              child: Icon(_buildingIcon(church.buildingType), size: 40, color: Colors.white.withValues(alpha: 0.12)),
                            ),
                          ),
                        // 2026-12-20: this Padding is new - see the comment
                        // on this Container's own decoration above. It
                        // carries the same inset the Container used to
                        // apply to everything (including the photo behind
                        // it); now it only insets this foreground content,
                        // so the photo/gradient layers above reach every
                        // edge of the banner.
                        // 2026-12-23, project owner's own report (icons
                        // sitting centered instead of left-aligned, and too
                        // big a gap to the Help/Chat rails): superseded the
                        // 2026-12-20 decision to stay centered/capped at
                        // 960 - that's exactly what was causing both. A
                        // plain Row's children default to the start of
                        // whatever width it's actually given, so the back
                        // button lands at the band's true left edge once
                        // nothing upstream is narrowing/centering that
                        // width first. Same day, follow-up ("Center this
                        // page please"): this was hardcoded fullScreen:
                        // true at first, same as Parish's own first pass -
                        // now behind the same _fullScreen toggle instead,
                        // defaulting back to centered.
                        CenteredContent(
                          fullScreen: _fullScreen,
                          child: Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                              child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // 2026-12-25, project owner's own report
                                // ("The back button and search looks out of
                                // place") - this used to be
                                // CrossAxisAlignment.start, lining up the
                                // TOP of each icon's box with the top of the
                                // title+subtitle Column below - but an Icon
                                // fills its box edge-to-edge while text has
                                // its own whitespace above the glyph
                                // (ascent), so the icons ended up sitting
                                // visibly higher than the title's own
                                // letters, looking disconnected.
                                // Restructured: this row now holds ONLY the
                                // back arrow, the title, and the search/
                                // fullscreen/profile icons - all single-line
                                // siblings, so the ordinary
                                // CrossAxisAlignment.center lines them up
                                // correctly. The subtitle (previously nested
                                // in the same Expanded as the title) now
                                // follows as its own full-width row below,
                                // indented to line up under the title.
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    IconButton(
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      icon: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                                      // context.pop() with a fallback, not plain Navigator.pop() -
                                      // 2026-12-06 bugfix, project owner's own repro (Map tab -> a
                                      // church pin -> More Info -> back): plain Navigator.pop(context)
                                      // left a blank white page instead of going anywhere. Root cause:
                                      // this screen is now reached via context.go() (see its own
                                      // open() helper above), which replaces the ENTIRE route match -
                                      // including the Map/Browse/Readings/Hymns tabs themselves - with
                                      // just this one page, so there is nothing left underneath for a
                                      // plain Navigator.pop() to reveal. go_router's own context.pop()
                                      // knows to fall back sensibly instead of popping into nothing;
                                      // the extra check used to cover that fallback with a bare,
                                      // hardcoded '/map' - 2026-12-23, project owner's own report
                                      // ("Back button only takes me to map, please check"): that
                                      // "rare case" is actually the NORMAL case here, since go()
                                      // replacing the stack means context.canPop() is false almost
                                      // every time this screen opens, not just for a bookmarked/shared
                                      // link - so the fallback was firing constantly, always to Map,
                                      // regardless of whether you'd actually come from Browse, Account,
                                      // an Event, or Map itself. Now goes to widget.backTo (the real
                                      // path the caller came from, when it passes one - see open()'s
                                      // own doc comment) or, failing that, this church's own parish -
                                      // always a real, known, sensible place to land, never just Map
                                      // by default.
                                      onPressed: () {
                                        if (context.canPop()) {
                                          context.pop();
                                        } else {
                                          context.go(widget.backTo ?? '/$parishId');
                                        }
                                      },
                                    ),
                                    // 2026-12-23, project owner's own ask
                                    // ("no need to have the back text, just
                                    // the top title") - the "Back to X"
                                    // label is gone. First pass just left
                                    // this a bare Spacer(), which fixed the
                                    // header icons (see the history that
                                    // used to be on this line - removing
                                    // the competing flex `Flexible` text
                                    // widget fixed a real dead-space bug,
                                    // not just the cosmetic ask) but left
                                    // an empty band above the "Churches"
                                    // title sitting on its own line below -
                                    // project owner's own follow-up
                                    // screenshot, red box around that empty
                                    // band with an arrow down to the title.
                                    // Same fix as Parish's own header: the
                                    // title/subtitle move INTO this row,
                                    // inline with the back arrow and icons
                                    // (one row, not two) - the breadcrumb
                                    // chip and this church's own name stay
                                    // exactly where they are, in the
                                    // second row below with the photo.
                                    Expanded(
                                      // 2026-12-25, project owner's own
                                      // ask ("Make the description fit") -
                                      // same fix as the other 3 levels'
                                      // own copy of this header title:
                                      // dropped the line-limit so it can
                                      // wrap instead of cutting off.
                                      child: const Text(
                                        'Churches',
                                        style: TextStyle(fontFamily: appSerif, fontSize: 22, color: Colors.white),
                                      ),
                                    ),
                                    IconButton(
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      icon: const Icon(Icons.search, color: Colors.white, size: 20),
                                      // 2026-12-20, project owner's own ask
                                      // ("add all the icons at the nav...
                                      // make the pages the same") - every
                                      // other level (Parish, Browse) already
                                      // had a search icon here; Church was
                                      // the one missing it. Scoped to this
                                      // church's own parish, same as
                                      // parish_detail_screen.dart's own
                                      // copy of this icon.
                                      onPressed: () => context.push(
                                        '/search?parishId=${Uri.encodeComponent(parishId)}&parishName=${Uri.encodeComponent(parish.name)}',
                                      ),
                                    ),
                                    // bibleShowsOwnBottomNav: true - same reasoning
                                    // as ParishDetailScreen's own copy of this
                                    // comment: plain top-level route, no HomeShell
                                    // underneath, so a Bible screen pushed from here
                                    // needs its own bar. 2026-12-13.
                                    FullScreenToggleButton(
                                      isFullScreen: _fullScreen,
                                      onToggle: () => setState(() => _fullScreen = !_fullScreen),
                                    ),
                                    const ProfileMenuButton(embedded: true),
                                  ],
                                ),
                                // 2026-12-25: moved out of the row above
                                // (see its own doc comment) - indent (20)
                                // matches the back arrow's own rendered
                                // width (zero padding/constraints, icon
                                // size 20), so this lines up under the
                                // title the same way it did nested inside
                                // that row's Expanded.
                                Padding(
                                  padding: const EdgeInsets.only(left: 20, top: 2),
                                  child: Text(
                                    'See all the details about this church.',
                                    style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.75)),
                                  ),
                                ),
                                const SizedBox(height: 20),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 56, height: 56,
                                      decoration: BoxDecoration(
                                        color: AppColors.paperDark, shape: BoxShape.circle,
                                        border: Border.all(color: AppColors.brass, width: 2),
                                      ),
                                      child: ClipOval(
                                        // A real admin-uploaded photo (see
                                        // church_form_dialogs.dart) always
                                        // wins over the _previewPhotos
                                        // sample/placeholder below, which
                                        // only exists to preview layout
                                        // for churches with no real photo
                                        // entered yet.
                                        child: church.photoUrl != null
                                            ? Image.network(church.photoUrl!, fit: BoxFit.cover, width: 56, height: 56,
                                                errorBuilder: (_, __, ___) => Icon(_buildingIcon(church.buildingType), color: AppColors.stone, size: 24))
                                            : (_previewPhotos
                                                ? Image.network(_sampleLogo, fit: BoxFit.cover, width: 56, height: 56)
                                                : Icon(_buildingIcon(church.buildingType), color: AppColors.stone, size: 24)),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          // Project owner's own ask ("the title for this page is
                                          // church page, and it must be the same so every church,
                                          // with a little description, so as the Parish page") -
                                          // same field/empty-means-hide convention Parish's own
                                          // screen already uses for its description, just a single
                                          // line here since this sits in the header, not the body.
                                          if (parish.description.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(bottom: 4),
                                              child: Text(
                                                parish.description,
                                                style: const TextStyle(color: Colors.white70, fontSize: 11),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          Text(church.name, style: const TextStyle(fontFamily: appSerif, fontSize: 22, color: Colors.white),
                                              maxLines: 2, overflow: TextOverflow.ellipsis),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              const Icon(Icons.location_on, size: 12, color: Colors.white70),
                                              const SizedBox(width: 4),
                                              Expanded(
                                                child: InkWell(
                                                  onTap: () => _showMapPopup(context, church),
                                                  child: Text(church.address,
                                                      style: const TextStyle(color: Colors.white70, fontSize: 12, decoration: TextDecoration.underline, decorationColor: Colors.white38),
                                                      maxLines: 1, overflow: TextOverflow.ellipsis),
                                                ),
                                              ),
                                        ],
                                      ),
                                      // 2026-12-24, project owner's own ask - moved
                                      // below the title/description/address instead
                                      // of above them (see ParentBreadcrumbBadge's
                                      // own doc comment).
                                      //
                                      // 2026-12-24 fix - project owner's own report:
                                      // with today's real data (one active parish,
                                      // one diocese, one province), an ordinary
                                      // signed-out visitor who follows this badge up
                                      // to the parish just gets sent straight back
                                      // to this exact same parish by the skip-to-
                                      // only-child behaviour one level up
                                      // (ParishDetailScreen/DioceseDetailScreen's own
                                      // "skip when there's only one" rule) - a
                                      // pointless, confusing click that looks like it
                                      // does nothing. First attempt hid this badge
                                      // entirely for non-admins; project owner
                                      // corrected that same day ("Not hide it but
                                      // make it not clickable") - it should stay
                                      // visible (it still tells a visitor which
                                      // parish this church belongs to), just inert.
                                      // 2026-12-24, second correction - this was
                                      // _canManage-gated (admin-only); project
                                      // owner's own words when first asked about
                                      // this ("keep it there without a link if a
                                      // user is not logged in") say ANY signed-in
                                      // visitor, not just an admin, should be able
                                      // to use it - only a signed-OUT visitor gets
                                      // the inert version.
                                      ParentBreadcrumbBadge(label: parish.name, onTap: () => _openParish(context, parish), enabled: AuthService().currentUser != null),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                            ),
                        ), // closes Padding/CenteredContent
                      ],
                    ),
                  ),
                );

          return Column(
            children: [
              PageHeaderRegistrar(tabIndex: null, header: header),
              PageHelpMenuRegistrar(
                tabIndex: null,
                pageName: 'Church',
                items: const [],
                summary: churchHelpSummary,
                docsUrl: hierarchyHelpDocsUrl,
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                const SizedBox(height: 20),

                // 2026-12-23: same CenteredContent swap as the header
                // banner above - this was the second, separate 960px cap on
                // this screen (everything below the banner: quick-action
                // buttons, Horarium, Confessions, Mass Intentions, Clergy,
                // and the rest), so dropping only the header's cap would
                // have left this part still capped and still leaving the
                // same oversized gap to the rails. Same _fullScreen toggle
                // as the header's own copy above, not a separate flag -
                // this is one page, one "go wide" decision.
                CenteredContent(
                  fullScreen: _fullScreen,
                  child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 10, runSpacing: 10,
                            children: [
                              // 2026-12-25, project owner's own ask ("make
                              // the icons smaller so that 3 can fit on one
                              // line") - Get Directions/Check-in used to
                              // stay full-size while only the 4 social
                              // buttons after them got shrunk, so the row
                              // still didn't fit 3 per line. Same compact
                              // sizing as those now, so the whole row is
                              // uniform (see CheckInButton's own copy of
                              // this same shrink in checkin_button.dart).
                              FilledButton.icon(
                                style: FilledButton.styleFrom(backgroundColor: AppColors.brass, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), textStyle: const TextStyle(fontSize: 12)),
                                // Opens the in-app map/route dialog instead of
                                // leaving straight for Google/Apple Maps - see
                                // MapPopupDialog's own doc comment for the
                                // project owner's ask this answers ("I need
                                // to be in the app to do everything").
                                onPressed: () => _showMapPopup(context, church),
                                icon: const Icon(Icons.directions, size: 14),
                                label: const Text('Get Directions'),
                              ),
                              CheckInButton(parishId: parishId, parishName: parish.name, churchId: church.id, churchName: church.name, churchGeopoint: church.geopoint),
                              // 2026-12-25, project owner's own ask ("Make
                              // the icons small so that it doesn't use 3
                              // lines for socials, may be 2") - these 4 were
                              // already hidden whenever their own field is
                              // empty/unset (if phone.isNotEmpty, if
                              // whatsapp != null, etc.); what was missing was
                              // small enough sizing to actually fit that in
                              // 2 rows on a narrow phone next to Get
                              // Directions/Check-in above, which keep their
                              // own original size since they're not "socials".
                              // Same shrink applied to parish_detail_screen.
                              // dart's own copy of this row, so they stay
                              // visually uniform.
                              if (phone.isNotEmpty)
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.ink, side: BorderSide(color: AppColors.ink.withValues(alpha: 0.3)), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), textStyle: const TextStyle(fontSize: 12)),
                                  onPressed: () => launchUrl(Uri.parse('tel:$phone')),
                                  icon: const Icon(Icons.phone, size: 14),
                                  label: Text(phone),
                                ),
                              if (email.isNotEmpty)
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.ink, side: BorderSide(color: AppColors.ink.withValues(alpha: 0.3)), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), textStyle: const TextStyle(fontSize: 12)),
                                  onPressed: () => launchUrl(Uri.parse('mailto:$email')),
                                  icon: const Icon(Icons.email_outlined, size: 14),
                                  label: const Text('Email'),
                                ),
                              if (whatsapp != null)
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.ink, side: BorderSide(color: AppColors.ink.withValues(alpha: 0.3)), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), textStyle: const TextStyle(fontSize: 12)),
                                  onPressed: () => launchUrl(Uri.parse(whatsapp), mode: LaunchMode.externalApplication),
                                  icon: const Icon(Icons.chat, size: 14),
                                  label: const Text('WhatsApp'),
                                ),
                              if (facebook != null)
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.ink, side: BorderSide(color: AppColors.ink.withValues(alpha: 0.3)), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7), textStyle: const TextStyle(fontSize: 12)),
                                  onPressed: () => launchUrl(Uri.parse(facebook), mode: LaunchMode.externalApplication),
                                  icon: const Icon(Icons.facebook, size: 14),
                                  label: const Text('Facebook'),
                                ),
                            ],
                          ),
                          // Same reasoning as ParishDetailScreen's "Manage
                          // this parish" button - turning "Visible on
                          // public map" on/off, Mass times, Confession
                          // Bookings, and Mass Intention Requests already
                          // exist in the Admin Panel; this is the one-tap
                          // path there from the church's own page, with
                          // this exact church pre-selected (see
                          // initialChurchId on AdminPanelScreen) instead
                          // of whichever church happened to be first.
                          if (_canManage) ...[
                            // 2026-12-24, project owner's own ask ("CRUD-H
                            // ... on each page") - same move as Parish's own
                            // ParishVisibilitySection: the "Visible on
                            // public map" switch already existed (buried in
                            // the full Admin Panel below), now reachable
                            // directly from this church's own page too.
                            ChurchVisibilitySection(parishId: parishId, churchId: church.id),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(foregroundColor: AppColors.brass, side: const BorderSide(color: AppColors.brass)),
                              onPressed: () => AdminPanelScreen.open(context, parishId: parishId, initialChurchId: church.id),
                              icon: const Icon(Icons.admin_panel_settings_outlined, size: 16),
                              label: const Text('Manage this church — visibility, Mass times, confessions, intentions'),
                            ),
                          ],
                          const SizedBox(height: 4),
                          // Round 10/11 history (kept short - the full
                          // blow-by-blow of what didn't work is in the git
                          // log, not worth repeating in the file itself):
                          // a plain Row's icon buttons start from its left
                          // edge by default, leaving empty space on the
                          // right on a wide monitor - round 10/11 "fixed"
                          // that by centering this whole row (a Stack, icons
                          // in a Center, "Report incorrect info" pinned via
                          // Positioned(right: 0)) inside what was then a
                          // ~920-960px-wide block that filled most of the
                          // screen. 2026-12-23, project owner's own
                          // follow-up screenshot: "why are the icons not on
                          // the left like other pages?" - because that old
                          // fix is now stacked on TOP of this screen's own
                          // new CenteredContent/_fullScreen wrapper (added
                          // the same day, see above), which already centers
                          // the whole content block in the window by
                          // itself. Centering the icons AGAIN inside that
                          // already-centered block is what pulled them away
                          // from the left edge the "Get Directions" row
                          // above sits flush against - two centering
                          // mechanisms stacked, not one. Back to a plain
                          // Row, left-aligned like everything else on this
                          // page, with a single Spacer to push "Report
                          // incorrect info" to the right - the double-
                          // centering reason for avoiding a lone Spacer
                          // (round 11 correction #1) no longer applies, since
                          // there's no mainAxisAlignment.center fighting it
                          // any more.
                          Row(
                            children: [
                              FavouriteButton(churchId: church.id, parishId: parishId),
                              // The '#' here is not decorative - this app has no
                              // usePathUrlStrategy() call in main.dart, so it runs
                              // on Flutter Web's default HASH url strategy. Found
                              // 2026-12-06 after the project owner reported a
                              // shared link "not taking a person to a specific
                              // link" - without the '#', a recipient's browser
                              // requested a bare path the app's own router (which
                              // only ever looks at the URL fragment) never sees,
                              // so it silently fell back to the landing page
                              // instead of this church. See the same fix just
                              // below in _showQrDialog's QR/copy-link url.
                              ShareButton(title: church.name, url: 'https://catholicsa.co.za/#/church/$parishId/${church.id}'),
                              IconButton(
                                tooltip: 'Show QR code',
                                icon: const Icon(Icons.qr_code_2, size: 20, color: AppColors.ink),
                                onPressed: () => _showQrDialog(context, parishId, church.id, church.name),
                              ),
                              NoticesBellButton(parishId: parishId, churchId: church.id),
                              IconButton(
                                tooltip: 'Song Book — look up by number',
                                icon: const Icon(Icons.music_note_outlined, size: 20, color: AppColors.ink),
                                onPressed: () => showDialog(
                                  context: context,
                                  builder: (dialogContext) => SongBookDialog(parishId: parishId, churchId: church.id),
                                ),
                              ),
                              // round 9, project owner's own ask: "if
                              // Parochial notices, Prayers, Courses are
                              // null, please don't show the icons to
                              // that page" - these two used to always
                              // show even for a church with nothing
                              // behind them. Now small self-contained
                              // widgets below that fetch once and hide
                              // themselves when empty, same idea as the
                              // NoticesBellButton fix just above and the
                              // round 7 hide-when-empty sections.
                              _PrayersIconButton(parishId: parishId, churchId: church.id),
                              _CoursesIconButton(parishId: parishId, churchId: church.id, churchName: church.name),
                              if (_canManage)
                                IconButton(
                                  tooltip: 'Edit this church',
                                  icon: const Icon(Icons.edit_outlined, size: 20, color: AppColors.brass),
                                  onPressed: () => showChurchFormDialog(
                                    context,
                                    parishId: parishId,
                                    existing: church,
                                    onSaved: (_) => setState(() {}),
                                  ),
                                ),
                              // 2026-12-24, project owner's own ask ("CRUD-H
                              // ... on each page") - deleteChurch already
                              // existed in FirestoreService, never actually
                              // wired to a button anywhere. Same confirm-
                              // first wording super_admin_panel_screen.dart's
                              // own _deleteProvince already uses ("becomes
                              // orphaned data... can't be undone") - see
                              // deleteChurch's own doc comment for exactly
                              // what's left behind (services, notices,
                              // associations).
                              if (_canManage)
                                IconButton(
                                  tooltip: 'Delete this church',
                                  icon: const Icon(Icons.delete_outline, size: 20, color: Colors.redAccent),
                                  onPressed: () => _deleteChurch(context, parishId, church),
                                ),
                              const Spacer(),
                              TextButton.icon(
                                onPressed: () => _showReportDialog(context, parishId, church.id),
                                icon: const Icon(Icons.flag_outlined, size: 15, color: Colors.black45),
                                label: const Text('Report incorrect info', style: TextStyle(fontSize: 11, color: Colors.black45)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),

                          const SectionLabel(numeral: 'I', title: 'The Horarium — Mass Times'),
                          HorariumSection(parishId: parishId, churchId: churchId),

                          const SizedBox(height: 28),
                          const SectionLabel(numeral: 'II', title: 'Confessions'),
                          ConfessionsSection(parishId: parishId, churchId: churchId, churchName: church.name),

                          const SizedBox(height: 28),
                          const SectionLabel(numeral: 'III', title: 'Mass Intentions'),
                          MassIntentionsSection(parishId: parishId, churchId: churchId, churchName: church.name),

                          const SizedBox(height: 28),
                          // 2026-12-20, project owner's own screenshots of
                          // "No devotions listed yet" / "This parish has
                          // not made finances public" / "Nothing listed
                          // for sale at this church yet": same ask as item
                          // 10 ("if the item is null, hide it... not empty
                          // headings"), just never applied to this screen's
                          // own section list. Devotions/Finances/
                          // Marketplace/History now hide themselves (and
                          // auto-renumber everything after them) when
                          // there's genuinely nothing in them - Clergy,
                          // Associations, Photos, Comments and Parochial
                          // Notice stay always-shown exactly as before
                          // (Comments invites the first comment, Photos
                          // already offers a sample-preview toggle when
                          // empty, Parochial Notice is a static link, not
                          // data that can be "null") - they're included
                          // here purely so the whole run from IV to XII
                          // renumbers together as one sequence.
                          VariableSections(
                            startNumeral: 4,
                            sections: [
                              VariableSection(
                                title: 'Devotions',
                                isEmptyFuture: FirestoreService().getDevotionsForChurch(parishId, churchId).then((l) => l.isEmpty),
                                content: DevotionsSection(parishId: parishId, churchId: churchId),
                              ),
                              VariableSection(
                                title: 'Clergy',
                                isEmptyFuture: Future.value(false),
                                content: ClergySection(parishId: parishId),
                              ),
                              VariableSection(
                                title: 'Associations & Societies',
                                isEmptyFuture: Future.value(false),
                                content: AssociationsSection(parishId: parishId, churchId: churchId),
                              ),
                              VariableSection(
                                title: 'Photos & Videos',
                                isEmptyFuture: Future.value(false),
                                content: AsyncSection<List<Map<String, dynamic>>>(
                            future: FirestoreService().getMedia(parishId, churchId, onlyApproved: true),
                            builder: (context, realMedia) {
                              if (realMedia.isNotEmpty) {
                                final items = realMedia.map((m) {
                                  final uploadedAt = (m['uploadedAt'] as Timestamp?)?.toDate();
                                  return {
                                    'url': m['url'] as String,
                                    'caption': m['caption'] as String? ?? '',
                                    'date': uploadedAt != null ? DateFormat('d MMM yyyy').format(uploadedAt) : '',
                                    'uploadedBy': m['uploadedByName'] as String? ?? 'Parish Office',
                                    'kind': m['kind'] as String? ?? 'image',
                                    'isSample': 'false',
                                  };
                                }).toList();
                                return GridView.count(
                                  crossAxisCount: 3,
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  crossAxisSpacing: 8, mainAxisSpacing: 8,
                                  children: List.generate(items.length, (i) => PhotoTile(items: items, index: i)),
                                );
                              }
                              // Nothing real yet - offer the sample preview so the intended
                              // layout is still visible before any admin has uploaded anything.
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 12),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    color: AppColors.paperDark,
                                    child: Row(
                                      children: [
                                        const Expanded(
                                          child: Text(
                                            'No approved photos yet — preview with sample images to see the layout:',
                                            style: TextStyle(fontSize: 11, color: Colors.black54),
                                          ),
                                        ),
                                        Switch(
                                          value: _previewPhotos,
                                          activeThumbColor: AppColors.brass,
                                          onChanged: (v) => setState(() => _previewPhotos = v),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (_previewPhotos)
                                    GridView.count(
                                      crossAxisCount: 3,
                                      shrinkWrap: true,
                                      physics: const NeverScrollableScrollPhysics(),
                                      crossAxisSpacing: 8, mainAxisSpacing: 8,
                                      children: List.generate(_samplePhotos.length, (i) => PhotoTile(items: _samplePhotos, index: i)),
                                    )
                                  else
                                    const Text('Turn on the preview above to see how a photo/video grid would look.',
                                        style: TextStyle(fontSize: 11, color: Colors.black45, fontStyle: FontStyle.italic)),
                                ],
                              );
                            },
                                ),
                              ),
                              VariableSection(
                                title: 'Finances',
                                isEmptyFuture: _financesIsEmpty(parish, churchId),
                                content: FinancesSection(parish: parish, churchId: churchId),
                              ),
                              VariableSection(
                                title: 'Comments',
                                isEmptyFuture: Future.value(false),
                                content: Padding(
                                  padding: const EdgeInsets.only(bottom: 28),
                                  child: CommentsSection(parishId: parishId, churchId: churchId),
                                ),
                              ),
                              VariableSection(
                                title: 'Parochial Notice',
                                isEmptyFuture: Future.value(false),
                                content: NoticesSection(parishId: parishId, churchId: churchId),
                              ),
                              VariableSection(
                                title: 'Marketplace',
                                isEmptyFuture: FirestoreService().getApprovedProducts(parishId, churchId).then((l) => l.isEmpty),
                                content: Padding(
                                  padding: const EdgeInsets.only(bottom: 40),
                                  child: MarketplaceSection(parishId: parishId, churchId: churchId),
                                ),
                              ),
                              VariableSection(
                                title: 'History',
                                isEmptyFuture: Future.value(church.history.trim().isEmpty),
                                content: Padding(
                                  padding: const EdgeInsets.only(bottom: 40),
                                  child: Text(
                                    church.history.trim(),
                                    style: const TextStyle(fontSize: 14, height: 1.5, color: AppColors.ink),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ), // closes Padding/CenteredContent
              ],
            ),
                  ), // closes SingleChildScrollView (body)
              ), // closes Expanded
            ],
          ); // closes return Column(header + body)
        },
      ),
    );
  }

  void _showMapPopup(BuildContext context, Church church) {
    showDialog(context: context, builder: (_) => MapPopupDialog(church: church));
  }

  // 2026-12-24 fix - this used to be a raw Navigator.push, deliberately
  // chosen so the back button/swipe would still work (so this stayed
  // "poppable" rather than replacing the whole stack like context.go()
  // does). The trouble: Navigator.push puts a page on the Navigator that
  // go_router itself is never told about, so go_router's own idea of
  // "where are we" and the Navigator's actual visible stack silently
  // drift apart. The next time this same church is opened again (via
  // ChurchDetailScreen.open()'s context.go()), go_router believes it's
  // already there and the screen never actually updates - confirmed live
  // via the project owner's own repro (Browse -> a church -> this badge
  // -> same church again -> nothing happens), with go_router's own debug
  // log proving it DID try to navigate.
  // context.push() is the fix here: it's a real go_router navigation (so
  // go_router's bookkeeping and the visible Navigator stay in sync), but -
  // same as the old Navigator.push - it ADDS a page rather than replacing
  // the stack, so the back button/swipe still works exactly as before.
  // This screen (unlike Parish/Diocese/Province) is never embedded inside
  // one of the 4 bottom-nav tabs' own Navigator - it's only ever reached
  // through the outer shell's own '/church/:parishId/:churchId' route
  // (see app.dart) - so, unlike those other 3 screens' own copies of this
  // fix, there's no nested-Navigator case to branch on here: a plain
  // context.push() is always safe. Target is the same bare "/:parishSlug"
  // link already used for every bookmarked/shared parish page.
  void _openParish(BuildContext context, Parish parish) {
    context.push('/${parish.id}');
  }
}


/// 2026-12-24, project owner's own ask ("CRUD-H... on each page") - the
/// "Delete" half of CRUD, missing for Church until now. FirestoreService's
/// own deleteChurch already existed but was never wired to a button
/// anywhere - same confirm-first wording super_admin_panel_screen.dart's
/// own _deleteProvince already uses for the same reason (deleteChurch's own
/// doc comment: Firestore doesn't cascade delete a church's services,
/// notices, or associations - those become orphaned data, not something
/// silently handled). Pops twice on confirm - once for this screen (it no
/// longer has anything to show), straight back to the parish that still
/// exists - rather than leaving a now-deleted church's own page on screen.
Future<void> _deleteChurch(BuildContext context, String parishId, Church church) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.paper,
      title: const Text('Delete Church?', style: TextStyle(fontFamily: appSerif, fontSize: 17)),
      content: Text(
        'Every service, notice, and association under "${church.name}" becomes orphaned data - not automatically cleaned up. This can\'t be undone.',
        style: const TextStyle(fontSize: 13),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    await FirestoreService().deleteChurch(parishId, church.id);
    if (context.mounted && Navigator.canPop(context)) Navigator.pop(context);
  }
}

void _showQrDialog(BuildContext context, String parishId, String churchId, String name) {
  final url = 'https://catholicsa.co.za/#/church/$parishId/$churchId'; // see the comment on the ShareButton above
  final qrImageUrl = 'https://api.qrserver.com/v1/create-qr-code/?size=220x220&data=${Uri.encodeComponent(url)}';
  showDialog(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: AppColors.paper,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(name, style: const TextStyle(fontFamily: appSerif, fontSize: 16), textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Image.network(qrImageUrl, width: 200, height: 200),
            const SizedBox(height: 8),
            Text(url, style: const TextStyle(fontSize: 11, color: Colors.black54)),
            const SizedBox(height: 12),
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close')),
          ],
        ),
      ),
    ),
  );
}

/// Used by the Finances VariableSection (2026-12-20) to decide whether
/// the whole "Finances" section should show at all - mirrors exactly what
/// FinancesSection itself already checks (same two cases: the parish
/// hasn't turned finances on, or it has but there's genuinely nothing
/// posted), just awaited once up front instead of only discovered after
/// the section has already rendered its own numeral and heading.
Future<bool> _financesIsEmpty(Parish parish, String churchId) async {
  final financesOn = parish.featureFlags['finances'] ?? false;
  if (!financesOn) return true;
  final list = await FirestoreService().getFundraisers(parish.id, churchId);
  return list.isEmpty;
}

/// Hides itself (SizedBox.shrink) until it knows this church genuinely has
/// at least one prayer to show - including any shared down from its
/// Parish/Diocese/Province (see getPrayersForChurch/shared_content_
/// service.dart). Stays hidden while loading too, rather than flashing in
/// and then disappearing once the empty check lands. Round 9, project
/// owner's own ask (see the Row above where this replaces a plain
/// always-shown IconButton).
class _PrayersIconButton extends StatefulWidget {
  final String parishId;
  final String churchId;
  const _PrayersIconButton({required this.parishId, required this.churchId});

  @override
  State<_PrayersIconButton> createState() => _PrayersIconButtonState();
}

class _PrayersIconButtonState extends State<_PrayersIconButton> {
  late final Future<List<Map<String, dynamic>>> _future =
      FirestoreService().getPrayersForChurch(widget.parishId, widget.churchId);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (!snap.hasData || snap.data!.isEmpty) return const SizedBox.shrink();
        return IconButton(
          tooltip: 'Prayers',
          icon: const Icon(Icons.auto_stories_outlined, size: 20, color: AppColors.ink),
          onPressed: () => showDialog(
            context: context,
            builder: (dialogContext) => PrayersDialog(parishId: widget.parishId, churchId: widget.churchId),
          ),
        );
      },
    );
  }
}

/// Same reasoning as _PrayersIconButton above, for Courses - only
/// published courses count (onlyPublished defaults true), matching what
/// CourseListScreen itself would actually show if opened.
class _CoursesIconButton extends StatefulWidget {
  final String parishId;
  final String churchId;
  final String churchName;
  const _CoursesIconButton({required this.parishId, required this.churchId, required this.churchName});

  @override
  State<_CoursesIconButton> createState() => _CoursesIconButtonState();
}

class _CoursesIconButtonState extends State<_CoursesIconButton> {
  late final Future<List<Map<String, dynamic>>> _future =
      FirestoreService().getCourses(widget.parishId, widget.churchId);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (!snap.hasData || snap.data!.isEmpty) return const SizedBox.shrink();
        return IconButton(
          tooltip: 'Courses',
          icon: const Icon(Icons.school_outlined, size: 20, color: AppColors.ink),
          onPressed: () => Navigator.push(context, MaterialPageRoute(
            builder: (_) => CourseListScreen(parishId: widget.parishId, churchId: widget.churchId, churchName: widget.churchName),
          )),
        );
      },
    );
  }
}

void _showReportDialog(BuildContext context, String parishId, String churchId) {
  final ctrl = TextEditingController();
  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.paper,
      title: const Text('Report Incorrect Info', style: TextStyle(fontFamily: appSerif, fontSize: 16)),
      content: TextField(controller: ctrl, maxLines: 3, decoration: const InputDecoration(hintText: "What looks wrong?")),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
          onPressed: () async {
            if (ctrl.text.trim().isEmpty) return;
            await FirestoreService().submitReport(parishId: parishId, churchId: churchId, text: ctrl.text.trim());
            if (dialogContext.mounted) {
              Navigator.pop(dialogContext);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Thanks — the parish office has been notified.')));
            }
          },
          child: const Text('Send'),
        ),
      ],
    ),
  );
}

/// Collapsed by default so this doesn't clutter the page - matches the
/// "Parochial Notices" section from the printed bulletin.