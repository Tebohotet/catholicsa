import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/firestore_service.dart';
import '../providers/page_header.dart';
import '../theme/app_theme.dart';
import '../widgets/async_section.dart';
import '../widgets/hierarchy_summary_sections.dart';
import '../widgets/profile_menu_button.dart';
import '../widgets/quick_nav_icons.dart';
import '../widgets/shared_content_admin_section.dart';
import '../widgets/super_admin_menu_widgets.dart';
import '../widgets/variable_sections.dart';
import '../widgets/diocese_form_dialogs.dart';
import '../services/auth_service.dart';
import 'parish_detail_screen.dart';
import 'province_detail_screen.dart';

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
      future: Future.wait([
        FirestoreService().getDioceseById(widget.dioceseId),
        FirestoreService().getParishes(widget.dioceseId),
      ]),
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(backgroundColor: AppColors.paper, body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Error: ${snap.error}'))));
        }
        if (!snap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final diocese = snap.data![0] as Map<String, dynamic>;
        final parishes = snap.data![1] as List<Map<String, dynamic>>;
        if (parishes.length == 1) {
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
                Row(
                  children: [
                    // 2026-12-20: same Navigator.canPop guard as
                    // parish_detail_screen.dart/province_detail_
                    // screen.dart - same bug class. Falls back
                    // to Browse when there's nothing to pop to.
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
                    // 2026-12-23, same move as Parish/Province's own
                    // header: a generic section title/subtitle (matching
                    // AppPageHeader/Map/Readings/Hymns/Parish/Church/
                    // Province's own pattern), with this diocese's own
                    // type badge (Archdiocese vs Diocese - real
                    // information, kept) and name underneath, smaller.
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // 2026-12-24, project owner's own ask - same
                          // parent-badge pattern as Church (-> Parish) and
                          // Parish (-> Diocese): this diocese's own
                          // province, one level up. Small scoped fetch of
                          // its own, same reasoning as Parish's own copy -
                          // the province isn't known until diocese['provinceId']
                          // is, so it doesn't block the rest of this page.
                          if (diocese['provinceId'] != null)
                            FutureBuilder<Map<String, dynamic>>(
                              future: FirestoreService().getProvinceById(diocese['provinceId'] as String),
                              builder: (context, provinceSnap) {
                                final provinceName = provinceSnap.data?['name'] as String?;
                                if (provinceName == null) return const SizedBox.shrink();
                                return InkWell(
                                  onTap: () => Navigator.push(context, MaterialPageRoute(
                                    builder: (_) => ProvinceDetailScreen(provinceId: diocese['provinceId'] as String),
                                  )),
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 6),
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(border: Border.all(color: Colors.white38), borderRadius: BorderRadius.circular(3)),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(provinceName.toUpperCase(), style: const TextStyle(color: Colors.white70, fontSize: 9, letterSpacing: 0.5)),
                                        const SizedBox(width: 3),
                                        const Icon(Icons.chevron_right, size: 11, color: Colors.white54),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          const Text(
                            'Dioceses',
                            style: TextStyle(fontFamily: appSerif, fontSize: 22, color: Colors.white),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'See all the details about this diocese.',
                            style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.75)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(border: Border.all(color: Colors.white38), borderRadius: BorderRadius.circular(3)),
                              child: Text((diocese['type'] ?? 'Diocese').toString().toUpperCase(), style: const TextStyle(color: Colors.white70, fontSize: 9, letterSpacing: 0.5)),
                            ),
                          ),
                          Text(
                            diocese['name'] ?? '',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.white),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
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
                    const QuickNavIcons(),
                    const ProfileMenuButton(embedded: true),
                  ],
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
                              // Threaded, not hardcoded - this tap stays on
                              // whatever Navigator this DioceseDetailScreen
                              // itself is already nested in (HomeShell's
                              // Browse tab, or none at all via the standalone
                              // /diocese/:dioceseId route) - same reasoning
                              // as the single-parish skip above.
                              onTap: () => Navigator.push(context, MaterialPageRoute(
                                builder: (_) => ParishDetailScreen(parishId: p['id'], showOwnBottomNav: widget.showOwnBottomNav),
                              )),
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
