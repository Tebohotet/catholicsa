import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/firestore_service.dart';
import '../providers/page_header.dart';
import '../providers/page_help_menu.dart';
import '../widgets/page_help_content.dart';
import '../theme/app_theme.dart';
import '../widgets/async_section.dart';
import '../widgets/hierarchy_summary_sections.dart';
import '../widgets/parent_breadcrumb_badge.dart';
import '../widgets/round_entity_icon.dart';
import '../widgets/profile_menu_button.dart';
import '../widgets/shared_content_admin_section.dart';
import '../widgets/super_admin_menu_widgets.dart';
import '../widgets/variable_sections.dart';
import '../widgets/diocese_form_dialogs.dart';
import '../services/auth_service.dart';
import 'parish_detail_screen.dart';

/// Same concept as ParishDetailScreen, one level up - header, quick actions,
/// children list (Parishes here, Churches there), and the same four
/// summary sections aggregated from those children.
///
/// 2026-12-23, project owner's own batch ("Center all the pages and add
/// the title"): converted from a StatelessWidget with its own hand-rolled
/// Center/ConstrainedBox centering into the same StatefulWidget shape
/// ParishDetailScreen/ChurchDetailScreen already use - CenteredContent (so
/// this gets the same full-screen toggle every other content page has) and
/// the same title/subtitle/own-name header pattern ("the title of the
/// page is Parishes, See all the details about this parish... then the
/// name... in the bottom", applied here as "Dioceses"). The small type
/// badge (Diocese/Archdiocese) and leadership contact row are real,
/// diocese-specific information, not just decoration, so they stay - moved
/// down into their own line under the new title/subtitle instead of being
/// the whole of it.
class DioceseDetailScreen extends StatefulWidget {
  final String dioceseId;
  // Same idea, same name, as ParishDetailScreen.showOwnBottomNav - see
  // that file's own comment. Defaults to true (correct for every real
  // navigation into this screen, via the `/diocese/:dioceseId` route).
  // Only ever passed false by something that's itself already nested
  // under HomeShell's own bottom nav - see every call site below.
  // 2026-12-15: this is the actual root cause of the double-bottom-bar
  // the project owner's own screenshot caught on "St Jude Parish" - this
  // screen's own "only one parish" branch below was handing
  // ParishDetailScreen a hardcoded default with no way to know a
  // HomeShell tab's bottom bar was already showing underneath it.
  final bool showOwnBottomNav;
  const DioceseDetailScreen({super.key, required this.dioceseId, this.showOwnBottomNav = true});

  @override
  State<DioceseDetailScreen> createState() => _DioceseDetailScreenState();
}

class _DioceseDetailScreenState extends State<DioceseDetailScreen> {
  // Full screen (2026-12-23, same toggle Parish/Church/Map/Readings/Hymns
  // already have) - defaults false, deliberately un-persisted, same
  // "always starts normal" rule as every other screen with this toggle.
  bool _fullScreen = false;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      // Fetched together, not just the diocese itself - project owner's
      // own ask, 2026-11-28: "On browse it skip when there is only one
      // item, no options to pick from." Need the parish count before
      // deciding whether to show this page at all or skip straight past
      // it into the one parish underneath (same idea ProvinceDetailScreen's
      // diocese list and BrowseScreen's own province list now apply, see
      // those files) - that trade-off does mean this diocese's own
      // notices/prayers/courses/gallery/marketplace rollups don't show in
      // that case, same as the rest of this skip chain. Not wrapped in a
      // Scaffold at this level (unlike before) so the skip branch below
      // can return ParishDetailScreen - which has its own Scaffold -
      // directly, instead of nesting one Scaffold inside another.
      //
      // 2026-12-24 fix - the project owner's own report: "Dioceses don't
      // appear for admin" - reproduced by hand (a cold, direct load of
      // this diocese's own URL, no navigation involved at all, still
      // skipped straight past it): this diocese happens to have exactly
      // one parish, so the skip below fired unconditionally, for an admin
      // the same as for an ordinary visitor. 2026-12-23's own fix for the
      // exact same complaint one level up ("Show the country page for
      // super admin" - see BrowseScreen's own _CountryListScreen gate)
      // only ever landed at the Country level - it never actually got
      // carried down to Province's own diocese-skip or this one, even
      // though this file's own comment above already claimed admins saw
      // the unfiltered view "one level down" (true for which items are
      // IN the list - isActive filtering - never true for whether the
      // list is shown at all). Added here now, same as Country's own
      // fix: an admin always sees this diocese's own page, one parish or
      // not, since that's the only place this diocese itself - not just
      // its one parish - can be managed or inspected.
      future: Future.wait([
        FirestoreService().getDioceseById(widget.dioceseId),
        FirestoreService().getParishes(widget.dioceseId),
        AuthService().isSuperAdminOrDeveloper(),
      ]),
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(backgroundColor: AppColors.paper, body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Error: ${snap.error}'))));
        }
        if (!snap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final diocese = snap.data![0] as Map<String, dynamic>;
        final parishes = snap.data![1] as List<Map<String, dynamic>>;
        final isAdmin = snap.data![2] as bool;
        if (parishes.length == 1 && !isAdmin) {
          return ParishDetailScreen(parishId: parishes.first['id'], showOwnBottomNav: widget.showOwnBottomNav);
        }

        // Extracted the same way Parish/Church/Province already do -
        // HomeShell renders this full width, above the rails row, through
        // currentPageHeader/PageHeaderRegistrar below, instead of this
        // screen drawing its own SafeArea'd copy inline.
        final photoUrl = diocese['photoUrl'] as String?;
        final photoOverlayOpacity = (diocese['photoOverlayOpacity'] as num?)?.toDouble() ?? 0.35;
        final header = Container(
          width: double.infinity,
          // No padding on this outer Container (same fix as Parish/
          // Province's own headers) - padding here would shrink the
          // banner photo below in on every side instead of letting it
          // reach the actual edges. Moved onto just the foreground
          // content (the CenteredContent's own child) instead.
          decoration: BoxDecoration(
            gradient: photoUrl == null ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.stone, AppColors.stoneDark]) : null,
          ),
          child: Stack(
            children: [
              // 2026-12-23, project owner's own ask ("Diocese, provinces,
              // Banner please") - same photo/darken-overlay treatment as
              // Parish/Province/Church's own header banner (see
              // showDioceseFormDialog for where it's set).
              if (photoUrl != null)
                Positioned.fill(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(photoUrl, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                      Container(color: Colors.black.withValues(alpha: photoOverlayOpacity)),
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
                // 2026-12-25, project owner's own report ("The back button
                // and search looks out of place") - this used to be
                // CrossAxisAlignment.start, lining up the TOP of each
                // icon's box with the top of the title+subtitle Column
                // below - but an Icon fills its box edge-to-edge while
                // text has its own whitespace above the glyph (ascent), so
                // the icons ended up sitting visibly higher than the
                // title's own letters, looking disconnected. Restructured:
                // this row now holds ONLY the back arrow, the title, and
                // the search/fullscreen/profile icons - all single-line
                // siblings, so the ordinary CrossAxisAlignment.center lines
                // them up correctly. The subtitle, the type badge, and the
                // icon+name+breadcrumb row (previously nested in the same
                // Expanded as the title) now follow as their own
                // full-width rows below, indented to line up under the
                // title.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // 2026-12-24 fix - project owner's own ask: "Fix
                    // dioceses nav to have one Back which is province
                    // since there is no archdioceses." Before this, this
                    // arrow popped back to wherever this screen happened
                    // to be opened from (Browse's own list, or a Parish's
                    // breadcrumb) - a second, inconsistent way to go "up"
                    // alongside the "WESTERN CAPE >" badge below, which
                    // already always means "this diocese's own province."
                    // "Archdiocese" is only ever a TYPE of diocese (see
                    // the badge just below this one), never a separate
                    // level of its own above it - so there's exactly one
                    // real parent here, and this arrow now always goes
                    // straight to it, same as that badge, instead of
                    // popping to wherever you happened to arrive from.
                    // context.go() (not push/pop) on purpose - this isn't
                    // "go back in history," it's "there's exactly one
                    // place up from here," same reasoning
                    // ChurchDetailScreen.open's own use of go() is built
                    // on. Falls back to Browse only in the one real edge
                    // case there's genuinely no province to name (a
                    // diocese that was never given one).
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      icon: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                      onPressed: () => diocese['provinceId'] != null
                          ? context.go('/province/${diocese['provinceId']}')
                          : context.go('/browse'),
                    ),
                    // 2026-12-23, same move as Parish/Province's own
                    // header: a generic section title/subtitle (matching
                    // AppPageHeader/Map/Readings/Hymns/Parish/Church/
                    // Province's own pattern), with this diocese's own
                    // type badge (Archdiocese vs Diocese - real
                    // information, kept) and name underneath, smaller.
                    Expanded(
                      // 2026-12-25, project owner's own ask ("The
                      // Description does not show the full text") -
                      // same fix as province_detail_screen.dart's own
                      // copy of this header - dropped the line-limit
                      // now that QuickNavIcons is gone from this row.
                      child: const Text(
                        'Dioceses',
                        style: TextStyle(fontFamily: appSerif, fontSize: 22, color: Colors.white),
                      ),
                    ),
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      icon: const Icon(Icons.search, color: Colors.white, size: 20),
                      // 2026-12-20: Parish/Browse already had this
                      // icon, Diocese didn't. Unscoped for now -
                      // app.dart's '/search' route only supports
                      // parishId/parishName scoping, there's no
                      // diocese-level scoping in SearchScreen yet.
                      onPressed: () => context.push('/search'),
                    ),
                    FullScreenToggleButton(
                      isFullScreen: _fullScreen,
                      onToggle: () => setState(() {
                        _fullScreen = !_fullScreen;
                        // Same reasoning as Parish/Province's own toggle -
                        // only tags Browse's own tab (1) when this screen
                        // is actually embedded as its root (the
                        // single-diocese-skip case); a genuinely pushed/
                        // routed page (the normal case) has no business
                        // hiding some other tab's rails.
                        if (!widget.showOwnBottomNav) {
                          fullScreenRailsHiddenForTab.value = _fullScreen ? 1 : null;
                        }
                      }),
                    ),
                    const ProfileMenuButton(embedded: true),
                  ],
                ),
                // 2026-12-25: moved out of the row above (see its own doc
                // comment) - indent (20) matches the back arrow's own
                // rendered width (zero padding/constraints, icon size 20),
                // so this lines up under the title the same way it did
                // nested inside that row's Expanded.
                Padding(
                  padding: const EdgeInsets.only(left: 20, top: 2),
                  child: Text(
                    'See all the details about this diocese.',
                    style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.75)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 20, top: 4),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(border: Border.all(color: Colors.white38), borderRadius: BorderRadius.circular(3)),
                    child: Text((diocese['type'] ?? 'Diocese').toString().toUpperCase(), style: const TextStyle(color: Colors.white70, fontSize: 9, letterSpacing: 0.5)),
                  ),
                ),
                // 2026-12-24 (moved here from up by the back
                // arrow/generic "Dioceses" title, then widened
                // again the same day): project owner's own asks,
                // in order - "I need it near the name of the
                // church under the title, like on church," then
                // "it should look like that, covering both church
                // name and breadcrumb on the left" (pointing at
                // ChurchDetailScreen's own icon, which spans its
                // whole name/address/breadcrumb block). This Row
                // now does the same: one icon, vertically
                // spanning the name AND the province breadcrumb
                // below it (the ARCHDIOCESE/DIOCESE type badge
                // just above stays outside this - it isn't part
                // of either ask).
                Padding(
                  padding: const EdgeInsets.only(left: 20, top: 2),
                  child: Row(
                    // 2026-12-25, project owner's own report ("The
                    // icons looks a bit down") - matches Church's
                    // own icon alignment now (centered against the
                    // whole name+breadcrumb block, not pinned to
                    // just the name's own top edge).
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: RoundEntityIcon(
                          size: 36,
                          iconUrl: diocese['iconUrl'] as String?,
                          bannerUrl: photoUrl,
                          fallbackIcon: Icons.location_city,
                          canManage: isAdmin,
                          onPicked: (file) async {
                            await FirestoreService().setDioceseIcon(dioceseId: widget.dioceseId, file: file);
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
                              diocese['name'] ?? '',
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.white),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            // 2026-12-24, project owner's own ask - same
                            // parent-badge pattern as Church (-> Parish) and
                            // Parish (-> Diocese): this diocese's own
                            // province, one level up. Small scoped fetch of
                            // its own, same reasoning as Parish's own copy -
                            // the province isn't known until diocese['provinceId']
                            // is, so it doesn't block the rest of this page.
                            //
                            // 2026-12-24 fix - same "raw Navigator.push left
                            // go_router out of sync" bug, same fix, as
                            // ParishDetailScreen's own Diocese badge right
                            // above this one in the hierarchy - see that
                            // file's own longer comment (or
                            // ChurchDetailScreen._openParish's, the fullest
                            // version) for the whole story. Same
                            // showOwnBottomNav branch too: push() when this is
                            // a real standalone Diocese page (outer shell
                            // Navigator), go() when it's the embedded copy
                            // (Browse's single-active-province -> single-
                            // active-diocese shortcut chain), since push()
                            // can't resolve an outer-shell-only route from
                            // inside the Browse tab's own Navigator.
                            // 2026-12-24 fix - same "pointless, confusing
                            // click for a signed-out visitor" fix as Church's
                            // and Parish's own copies of this comment: with
                            // today's real data (one diocese, one province),
                            // following this badge up just gets sent straight
                            // back here by ProvinceDetailScreen's own "skip
                            // when there's only one diocese" rule. Uses the
                            // same isAdmin value this screen's own parish-skip
                            // above already fetched, no extra round-trip
                            // needed. First attempt hid this badge entirely
                            // for non-admins; project owner corrected that
                            // same day ("Not hide it but make it not
                            // clickable") - it should stay visible (it still
                            // tells a visitor which province this diocese
                            // belongs to), just inert.
                            // 2026-12-24, second correction - this was
                            // isAdmin-gated; project owner's own words when
                            // first asked about this ("keep it there without
                            // a link if a user is not logged in") say ANY
                            // signed-in visitor, not just an admin, should be
                            // able to use it - only a signed-OUT visitor
                            // gets the inert version.
                            if (diocese['provinceId'] != null)
                              FutureBuilder<Map<String, dynamic>>(
                                future: FirestoreService().getProvinceById(diocese['provinceId'] as String),
                                builder: (context, provinceSnap) {
                                  final provinceName = provinceSnap.data?['name'] as String?;
                                  if (provinceName == null) return const SizedBox.shrink();
                                  return ParentBreadcrumbBadge(
                                    label: provinceName,
                                    onTap: () => widget.showOwnBottomNav
                                        ? context.push('/province/${diocese['provinceId']}')
                                        : context.go('/province/${diocese['provinceId']}'),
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
                const SizedBox(height: 12),
                FutureBuilder<Map<String, dynamic>?>(
                  future: FirestoreService().getDioceseLeadership(widget.dioceseId),
                  builder: (context, leadershipSnap) {
                    final leadership = leadershipSnap.data;
                    if (leadership == null) return const SizedBox.shrink();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (leadership['bishopName'] != null)
                          Text('${leadership['bishopTitle'] ?? 'Bishop'} ${leadership['bishopName']}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10, runSpacing: 10,
                          children: [
                            if (leadership['phone'] != null)
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54)),
                                onPressed: () => launchUrl(Uri.parse('tel:${leadership['phone']}')),
                                icon: const Icon(Icons.phone, size: 15),
                                label: Text(leadership['phone']),
                              ),
                            if (leadership['email'] != null)
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54)),
                                onPressed: () => launchUrl(Uri.parse('mailto:${leadership['email']}')),
                                icon: const Icon(Icons.email_outlined, size: 15),
                                label: const Text('Email'),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
              ),
            ],
          ),
        );

        return Scaffold(
          backgroundColor: AppColors.paper,
          body: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // tabIndex null (showOwnBottomNav true, the normal case -
                // reached via the standalone '/diocese/:dioceseId' route,
                // itself nested in the same shared outer ShellRoute Church/
                // Parish/Province already use) or 1 (Browse) only when
                // BrowseScreen's own single-diocese skip embeds this
                // screen directly as Browse's own tab root - same
                // reasoning as ParishDetailScreen's own PageHeaderRegistrar
                // call.
                PageHeaderRegistrar(tabIndex: widget.showOwnBottomNav ? null : 1, header: header),
                PageHelpMenuRegistrar(
                  tabIndex: widget.showOwnBottomNav ? null : 1,
                  pageName: 'Diocese',
                  items: const [],
                  summary: dioceseHelpSummary,
                  docsUrl: hierarchyHelpDocsUrl,
                ),
                CenteredContent(
                  fullScreen: _fullScreen,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Same reasoning as ProvinceDetailScreen's own
                        // button - see that file. Project owner's ask:
                        // "if the province has a prayer, it shows in all
                        // the churches under that province" applies the
                        // same way one level down, for a Diocese.
                        FutureBuilder<bool>(
                          future: AuthService().isSuperAdminOrDeveloper(),
                          builder: (context, canManageSnap) {
                            if (canManageSnap.data != true) return const SizedBox.shrink();
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 20),
                              child: Wrap(
                                spacing: 10, runSpacing: 10,
                                children: [
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.brass, side: const BorderSide(color: AppColors.brass)),
                                    onPressed: () => Navigator.push(context, MaterialPageRoute(
                                      builder: (_) => AdminSectionHost(
                                        title: 'Shared Content — ${diocese['name']}',
                                        child: SharedContentAdminSection(level: 'diocese', levelId: widget.dioceseId),
                                      ),
                                    )),
                                    icon: const Icon(Icons.share_outlined, size: 16),
                                    label: const Text('Manage shared content for this whole diocese'),
                                  ),
                                  // 2026-12-23, project owner's own ask
                                  // ("Diocese, provinces, Banner please") -
                                  // same reasoning as Parish/Province's own
                                  // "Edit this parish/province" button
                                  // right next to its own "Manage" one.
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.brass, side: const BorderSide(color: AppColors.brass)),
                                    onPressed: () => showDioceseFormDialog(context, diocese: diocese, onSaved: () => setState(() {})),
                                    icon: const Icon(Icons.edit_outlined, size: 16),
                                    label: const Text('Edit this diocese'),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        const SectionLabel(numeral: 'I', title: 'Parishes'),
                        AsyncSection<List<Map<String, dynamic>>>(
                          future: FirestoreService().getParishes(widget.dioceseId),
                          isEmpty: (l) => l.isEmpty,
                          emptyMessage: 'No parishes added to this diocese yet.',
                          builder: (context, parishes) => Column(
                            children: parishes.map((p) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.location_city, color: AppColors.brass, size: 20),
                              title: Text(p['name'] ?? ''),
                              trailing: const Icon(Icons.chevron_right, size: 18),
                              // 2026-12-24 fix - this used to be a raw
                              // Navigator.push straight to the
                              // ParishDetailScreen constructor, which is
                              // exactly what that widget's own doc comment
                              // says not to do ("Every real tap-to-open-a-
                              // parish call site should use [.open()], not
                              // the constructor"): it left this parish
                              // invisible to go_router, the same root cause
                              // as the breadcrumb badges above (see
                              // ChurchDetailScreen._openParish's comment for
                              // the full story) - a parish opened this way,
                              // then detoured from, could go on to block its
                              // own re-opening the exact same way a church
                              // could. ParishDetailScreen.open() already
                              // uses context.go() internally, which is safe
                              // to call from here regardless of whether this
                              // DioceseDetailScreen is a real standalone page
                              // or the embedded copy inside Browse's own
                              // Navigator, so there's no showOwnBottomNav
                              // branch needed here the way the two breadcrumb
                              // badges above needed one.
                              onTap: () => ParishDetailScreen.open(context, parishId: p['id']),
                            )).toList(),
                          ),
                        ),

                        // 2026-12-20, project owner's own ask (item 10) -
                        // same hide-empty-sections treatment as
                        // ParishDetailScreen's own copy of this comment;
                        // see widgets/variable_sections.dart.
                        Builder(builder: (context) {
                          final noticesFuture = FirestoreService().getDioceseNotices(widget.dioceseId);
                          final prayersFuture = FirestoreService().getDiocesePrayers(widget.dioceseId);
                          final coursesFuture = FirestoreService().getDioceseCourses(widget.dioceseId);
                          final galleryFuture = FirestoreService().getDioceseApprovedMedia(widget.dioceseId);
                          final productsFuture = FirestoreService().getDioceseProducts(widget.dioceseId);
                          return VariableSections(
                            startNumeral: 2,
                            sections: [
                              VariableSection(
                                title: 'Parochial Notices',
                                isEmptyFuture: noticesFuture.then((l) => l.isEmpty),
                                content: NoticesSummarySection(future: noticesFuture, tagKey: 'parishName'),
                              ),
                              VariableSection(
                                title: 'Prayers',
                                isEmptyFuture: prayersFuture.then((l) => l.isEmpty),
                                content: PrayersSummarySection(future: prayersFuture, tagKey: 'parishName'),
                              ),
                              VariableSection(
                                title: 'Courses',
                                isEmptyFuture: coursesFuture.then((l) => l.isEmpty),
                                content: CoursesSummarySection(future: coursesFuture, tagKey: 'parishName'),
                              ),
                              VariableSection(
                                title: 'Gallery',
                                isEmptyFuture: galleryFuture.then((l) => l.isEmpty),
                                content: GallerySummarySection(future: galleryFuture),
                              ),
                              VariableSection(
                                title: 'Marketplace',
                                isEmptyFuture: productsFuture.then((l) => l.isEmpty),
                                content: ProductsSummarySection(future: productsFuture, tagKey: 'parishName'),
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
          ),
        );
      },
    );
  }
}
