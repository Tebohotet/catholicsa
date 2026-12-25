import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../services/firestore_service.dart';
import '../providers/page_header.dart';
import '../providers/page_help_menu.dart';
import '../widgets/page_help_content.dart';
import '../theme/app_theme.dart';
import '../widgets/async_section.dart';
import '../widgets/hierarchy_summary_sections.dart';
import '../widgets/profile_menu_button.dart';
import '../widgets/shared_content_admin_section.dart';
import '../widgets/super_admin_menu_widgets.dart';
import '../widgets/variable_sections.dart';
import '../widgets/parent_breadcrumb_badge.dart';
import '../widgets/round_entity_icon.dart';
import '../widgets/province_form_dialogs.dart';
import '../services/auth_service.dart';
import 'diocese_detail_screen.dart';

/// Same concept one level up again - Province -> Dioceses, same four
/// summary sections, reusing getProvinceX() which itself reuses
/// getDioceseX() which reuses getParishX(). Nothing new to design here,
/// just the next rung of the same ladder.
///
/// 2026-12-23, project owner's own batch ("Center all the pages and add
/// the title"): converted from a StatelessWidget with its own hand-rolled
/// Center/ConstrainedBox centering into the same StatefulWidget shape
/// ParishDetailScreen/ChurchDetailScreen already use - CenteredContent (so
/// this gets the same full-screen toggle every other content page has) and
/// the same title/subtitle/own-name header pattern ("the title of the
/// page is Parishes, See all the details about this parish... then the
/// name... in the bottom", applied one level up: "Provinces" here).
class ProvinceDetailScreen extends StatefulWidget {
  final String provinceId;
  // Same idea, same name, as ParishDetailScreen.showOwnBottomNav / the
  // matching field just added to DioceseDetailScreen - see those files.
  // Defaults to true (correct for every real navigation into this
  // screen, via the `/province/:provinceId` route). Only ever passed
  // false by something that's itself already nested under HomeShell's
  // own bottom nav - see every call site below, and BrowseScreen's own
  // single-province skip. 2026-12-15: same double-bottom-bar fix as
  // DioceseDetailScreen, one level up the same chain.
  final bool showOwnBottomNav;
  const ProvinceDetailScreen({super.key, required this.provinceId, this.showOwnBottomNav = true});

  @override
  State<ProvinceDetailScreen> createState() => _ProvinceDetailScreenState();
}

class _ProvinceDetailScreenState extends State<ProvinceDetailScreen> {
  // Full screen (2026-12-23, same toggle Parish/Church/Map/Readings/Hymns
  // already have) - defaults false (normal, centered-at-a-reasonable-width
  // look), deliberately un-persisted, same "always starts normal" rule as
  // every other screen with this toggle.
  bool _fullScreen = false;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      // Fetched together, not just the province itself - project owner's
      // own ask, 2026-11-28: "On browse it skip when there is only one
      // item, no options to pick from." Need the diocese count before
      // deciding whether to show this page at all or skip straight past
      // it into the one diocese underneath (same idea BrowseScreen's own
      // province list and DioceseDetailScreen's parish list now apply,
      // see those files) - that trade-off does mean this province's own
      // notices/prayers/courses/gallery/marketplace rollups don't show
      // in that case, same as the rest of this skip chain. Not wrapped in
      // a Scaffold at this level (unlike before) so the skip branch below
      // can return DioceseDetailScreen - which has its own Scaffold -
      // directly, instead of nesting one Scaffold inside another.
      //
      // 2026-12-24 fix - same "Dioceses don't appear for admin" report,
      // same root cause, one level up: this province's own single-diocese
      // skip fired unconditionally too, for an admin the same as for an
      // ordinary visitor. See DioceseDetailScreen's own copy of this
      // comment for the full story (2026-12-23's admin fix only ever
      // landed at the Country level, never carried down to here or to
      // Diocese's own parish-skip). Added here now, same fix: an admin
      // always sees this province's own page, one diocese or not.
      future: Future.wait([
        FirestoreService().getProvinceById(widget.provinceId),
        FirestoreService().getDioceses(widget.provinceId),
        AuthService().isSuperAdminOrDeveloper(),
      ]),
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(backgroundColor: AppColors.paper, body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Error: ${snap.error}'))));
        }
        if (!snap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final province = snap.data![0] as Map<String, dynamic>;
        final dioceses = snap.data![1] as List<Map<String, dynamic>>;
        final isAdmin = snap.data![2] as bool;
        if (dioceses.length == 1 && !isAdmin) {
          return DioceseDetailScreen(dioceseId: dioceses.first['id'], showOwnBottomNav: widget.showOwnBottomNav);
        }

        // Extracted the same way Parish/Church already do - HomeShell
        // renders this full width, above the rails row, through
        // currentPageHeader/PageHeaderRegistrar below, instead of this
        // screen drawing its own SafeArea'd copy inline.
        final photoUrl = province['photoUrl'] as String?;
        final photoOverlayOpacity = (province['photoOverlayOpacity'] as num?)?.toDouble() ?? 0.35;
        final header = Container(
          width: double.infinity,
          // No padding on this outer Container (2026-12-23, same fix as
          // Church/Parish's own headers) - padding here would shrink the
          // banner photo below in on every side instead of letting it
          // reach the actual edges. Moved onto just the foreground
          // content (the CenteredContent's own child) instead.
          decoration: BoxDecoration(
            gradient: photoUrl == null ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.stone, AppColors.stoneDark]) : null,
          ),
          child: Stack(
            children: [
              // 2026-12-23, project owner's own ask ("Province, country
              // also have a[n] open to add a banner like a church") - same
              // photo/darken-overlay treatment as Parish/Church's own
              // header banner (see showProvinceFormDialog for where it's
              // set).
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
                      // 2026-12-25, project owner's own report ("The back
                      // button and search looks out of place") - this used
                      // to be CrossAxisAlignment.start, which lines up the
                      // TOP of each icon's box with the top of the title+
                      // subtitle Column below - but an Icon fills its box
                      // edge-to-edge while text has its own whitespace above
                      // the glyph (ascent), so the icons ended up sitting
                      // visibly higher than the title's own letters, looking
                      // disconnected. Restructured instead of re-guessing a
                      // pixel offset: this row now holds ONLY the back
                      // arrow, the title, and the search/fullscreen/profile
                      // icons - all single-line siblings, so the ordinary
                      // CrossAxisAlignment.center lines them up correctly,
                      // same as it always does for a single line. The
                      // subtitle and the icon+name+breadcrumb row (previously
                      // nested in the same Expanded as the title, which is
                      // what forced this row to span their combined height)
                      // now follow as their own full-width rows below,
                      // indented to line up under the title.
                      Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // 2026-12-20: guarded with Navigator.canPop,
                    // same fix as parish_detail_screen.dart's own
                    // back arrow - same bug class, just not yet
                    // reported for this screen specifically.
                    // Falls back to Browse (the one place this
                    // screen is always reachable from) when
                    // there's nothing to pop to.
                    if (Navigator.canPop(context))
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                        onPressed: () => Navigator.pop(context),
                      )
                    else
                      IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                        onPressed: () => context.go('/browse'),
                      ),
                    // 2026-12-23, same move as Parish's own header: the
                    // bare "PROVINCE" type badge + name used to be the
                    // whole of this title; now a generic section
                    // title/subtitle (matching AppPageHeader/Map/
                    // Readings/Hymns/Parish/Church's own pattern) with
                    // this specific province's own name kept as a
                    // smaller line underneath.
                    Expanded(
                      // 2026-12-25, project owner's own ask ("The
                      // Description does not show the full text") -
                      // these two were cut off ("Provi...", "See all
                      // the de...") mainly because QuickNavIcons used
                      // to crowd this same header row (now removed -
                      // see that widget's own doc comment) - but
                      // dropping the line-limit here too, same as
                      // SectionLabel's own fix this round, means
                      // neither can ever truncate again even on a
                      // very narrow phone.
                      child: const Text(
                        'Provinces',
                        style: TextStyle(fontFamily: appSerif, fontSize: 22, color: Colors.white),
                      ),
                    ),
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      icon: const Icon(Icons.search, color: Colors.white, size: 20),
                      // 2026-12-20: same reasoning as Diocese's
                      // matching icon - unscoped for now, no
                      // province-level scoping in SearchScreen yet.
                      onPressed: () => context.push('/search'),
                    ),
                    FullScreenToggleButton(
                      isFullScreen: _fullScreen,
                      onToggle: () => setState(() {
                        _fullScreen = !_fullScreen;
                        // Same reasoning as Parish's own toggle - only tags
                        // Browse's own tab (1) when this screen is actually
                        // embedded as its root (the single-province-skip
                        // case); a genuinely pushed/routed page (the normal
                        // case) has no business hiding some other tab's
                        // rails.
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
                    'See all the details about this province.',
                    style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.75)),
                  ),
                ),
                // 2026-12-24 (moved here from up by the back
                // arrow/generic "Provinces" title, then widened
                // again the same day): project owner's own asks,
                // in order - "I need it near the name of the
                // church under the title, like on church," then
                // "it should look like that, covering both church
                // name and breadcrumb on the left" (pointing at
                // ChurchDetailScreen's own icon, which spans its
                // whole name/address/breadcrumb block). This Row
                // now does the same: one icon, vertically
                // spanning the name AND the country breadcrumb
                // below it.
                Padding(
                  padding: const EdgeInsets.only(left: 20, top: 2),
                  child: Row(
                    // 2026-12-25, project owner's own report ("The
                    // icons looks a bit down") - this used to be
                    // CrossAxisAlignment.start plus an extra top:1
                    // nudge on the icon, pinning it to the exact
                    // top edge of the name text instead of the
                    // whole name+breadcrumb block. Church's own
                    // icon (church_detail_screen.dart) centers
                    // against that whole block instead - matching
                    // that here too, same as every other part of
                    // "make it look like church" this round.
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: RoundEntityIcon(
                          size: 36,
                          iconUrl: province['iconUrl'] as String?,
                          bannerUrl: photoUrl,
                          fallbackIcon: Icons.account_balance,
                          canManage: isAdmin,
                          onPicked: (file) async {
                            await FirestoreService().setProvinceIcon(provinceId: widget.provinceId, file: file);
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
                              province['name'] ?? '',
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.white),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            // 2026-12-24, project owner's own ask - same
                            // parent-badge pattern as Church/Parish/Diocese,
                            // one more level up: this province's own country.
                            //
                            // 2026-12-24 fix - this used to go to '/browse'
                            // itself (no dedicated country route existed yet
                            // - see FirestoreService.setCountryPhoto's own
                            // doc comment for why a country never had its own
                            // detail screen), filtered out of the full country
                            // list rather than a dedicated lookup. Both of
                            // those gaps are gone now that
                            // CountryProvincesScreen/getCountryById exist
                            // (added the same day the Country row's own raw
                            // Navigator.push was fixed - see
                            // CountryProvincesScreen's own doc comment in
                            // browse_screen.dart), so this links straight to
                            // this province's own country now, same
                            // push-vs-go split as the Diocese/Parish badges
                            // right below it in the hierarchy.
                            // 2026-12-24 fix - same "pointless, confusing
                            // click for a signed-out visitor" fix as Church's/
                            // Parish's/Diocese's own copies of this comment:
                            // with today's real data (one province), landing
                            // back on the country's own provinces list just
                            // sends a signed-out visitor straight back to
                            // this exact province anyway. Uses the same
                            // isAdmin value this screen's own diocese-skip
                            // above already fetched. First attempt hid this
                            // badge entirely for non-admins; project owner
                            // corrected that same day ("Not hide it but make
                            // it not clickable") - it should stay visible (it
                            // still tells a visitor which country this
                            // province belongs to), just inert.
                            // 2026-12-24, second correction - this was
                            // isAdmin-gated; project owner's own words when
                            // first asked about this ("keep it there without
                            // a link if a user is not logged in") say ANY
                            // signed-in visitor, not just an admin, should be
                            // able to use it - only a signed-OUT visitor
                            // gets the inert version.
                            if (province['countryId'] != null)
                              FutureBuilder<Map<String, dynamic>>(
                                future: FirestoreService().getCountryById(province['countryId'] as String),
                                builder: (context, countrySnap) {
                                  final countryName = countrySnap.data?['name'] as String?;
                                  if (countryName == null) return const SizedBox.shrink();
                                  return ParentBreadcrumbBadge(
                                    label: countryName,
                                    onTap: () => widget.showOwnBottomNav
                                        ? context.push('/country/${province['countryId']}')
                                        : context.go('/country/${province['countryId']}'),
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
                // reached via the standalone '/province/:provinceId' route,
                // itself nested in the same shared outer ShellRoute Church/
                // Parish already use, so the full-width header slot is
                // there to register into either way) or 1 (Browse) only
                // when BrowseScreen's own single-province skip embeds this
                // screen directly as Browse's own tab root - same
                // reasoning as ParishDetailScreen's own PageHeaderRegistrar
                // call.
                PageHeaderRegistrar(tabIndex: widget.showOwnBottomNav ? null : 1, header: header),
                // 2026-12-25 ("every page should have real documentation
                // on the side") - same tabIndex expression as the header
                // just above, so this follows the exact same rule: a real
                // routed page (the normal case) registers unconditionally;
                // embedded as Browse's own tab root (the single-province
                // skip) registers only while Browse is actually active.
                PageHelpMenuRegistrar(
                  tabIndex: widget.showOwnBottomNav ? null : 1,
                  pageName: 'Province',
                  items: const [],
                  summary: provinceHelpSummary,
                  docsUrl: hierarchyHelpDocsUrl,
                ),
                CenteredContent(
                  fullScreen: _fullScreen,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // No Province-level admin role exists in this app
                        // (only Super Admin/Developer manage this level,
                        // same as creating it in Super Admin -> Directory)
                        // - project owner's own ask: "if the province has
                        // a prayer, it shows in all the churches under
                        // that province." See shared_content_service.dart.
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
                                        title: 'Shared Content — ${province['name']}',
                                        child: SharedContentAdminSection(level: 'province', levelId: widget.provinceId),
                                      ),
                                    )),
                                    icon: const Icon(Icons.share_outlined, size: 16),
                                    label: const Text('Manage shared content for this whole province'),
                                  ),
                                  // 2026-12-23, project owner's own ask ("I
                                  // want to be able add the banner for the
                                  // parish... Province, country also have
                                  // a[n] open to add a banner like a
                                  // church") - same reasoning as Parish's
                                  // own "Edit this parish" button right
                                  // next to its own "Manage" one.
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.brass, side: const BorderSide(color: AppColors.brass)),
                                    onPressed: () => showProvinceFormDialog(context, province: province, onSaved: () => setState(() {})),
                                    icon: const Icon(Icons.edit_outlined, size: 16),
                                    label: const Text('Edit this province'),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        const SectionLabel(numeral: 'I', title: 'Archdiocese & Dioceses'),
                        AsyncSection<List<Map<String, dynamic>>>(
                          future: FirestoreService().getDioceses(widget.provinceId),
                          isEmpty: (l) => l.isEmpty,
                          emptyMessage: 'No dioceses added to this province yet.',
                          builder: (context, dioceses) => Column(
                            children: dioceses.map((d) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.account_balance, color: AppColors.brass, size: 20),
                              title: Text(d['name'] ?? ''),
                              subtitle: Text(d['type'] ?? 'Diocese'),
                              trailing: const Icon(Icons.chevron_right, size: 18),
                              // 2026-12-24 fix - same bug, same fix, as
                              // DioceseDetailScreen's own Parish-row tap one
                              // level down (see that file's own comment for
                              // the full story): a raw Navigator.push left
                              // this diocese invisible to go_router, able to
                              // block its own later re-opening. Diocese has
                              // no .open() static helper (unlike Parish/
                              // Church) to just delegate to, so this uses
                              // the same push()-vs-go() branch as the two
                              // breadcrumb badges above: push() when this
                              // page is the real standalone Province page
                              // (outer shell Navigator, where a route this
                              // Navigator doesn't already have resolves
                              // fine), go() when it's the embedded copy
                              // inside Browse's own Navigator (push() can't
                              // resolve an outer-shell-only route from
                              // there - ChurchDetailScreen.open's own
                              // comment documents this exact crash class).
                              onTap: () => widget.showOwnBottomNav
                                  ? context.push('/diocese/${d['id']}')
                                  : context.go('/diocese/${d['id']}'),
                            )).toList(),
                          ),
                        ),

                        // 2026-12-20, project owner's own ask (item 10) -
                        // same hide-empty-sections treatment as
                        // ParishDetailScreen's own copy of this comment;
                        // see widgets/variable_sections.dart.
                        Builder(builder: (context) {
                          final noticesFuture = FirestoreService().getProvinceNotices(widget.provinceId);
                          final prayersFuture = FirestoreService().getProvincePrayers(widget.provinceId);
                          final coursesFuture = FirestoreService().getProvinceCourses(widget.provinceId);
                          final galleryFuture = FirestoreService().getProvinceApprovedMedia(widget.provinceId);
                          final productsFuture = FirestoreService().getProvinceProducts(widget.provinceId);
                          return VariableSections(
                            startNumeral: 2,
                            sections: [
                              VariableSection(
                                title: 'Parochial Notices',
                                isEmptyFuture: noticesFuture.then((l) => l.isEmpty),
                                content: NoticesSummarySection(future: noticesFuture, tagKey: 'dioceseName'),
                              ),
                              VariableSection(
                                title: 'Prayers',
                                isEmptyFuture: prayersFuture.then((l) => l.isEmpty),
                                content: PrayersSummarySection(future: prayersFuture, tagKey: 'dioceseName'),
                              ),
                              VariableSection(
                                title: 'Courses',
                                isEmptyFuture: coursesFuture.then((l) => l.isEmpty),
                                content: CoursesSummarySection(future: coursesFuture, tagKey: 'dioceseName'),
                              ),
                              VariableSection(
                                title: 'Gallery',
                                isEmptyFuture: galleryFuture.then((l) => l.isEmpty),
                                content: GallerySummarySection(future: galleryFuture),
                              ),
                              VariableSection(
                                title: 'Marketplace',
                                isEmptyFuture: productsFuture.then((l) => l.isEmpty),
                                content: ProductsSummarySection(future: productsFuture, tagKey: 'dioceseName'),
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
