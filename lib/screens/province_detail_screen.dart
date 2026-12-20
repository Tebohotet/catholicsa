import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../services/firestore_service.dart';
import '../theme/app_theme.dart';
import '../widgets/async_section.dart';
import '../widgets/hierarchy_summary_sections.dart';
import '../widgets/profile_menu_button.dart';
import '../widgets/quick_nav_icons.dart';
import '../widgets/shared_content_admin_section.dart';
import '../widgets/super_admin_menu_widgets.dart';
import '../widgets/variable_sections.dart';
import '../services/auth_service.dart';
import 'diocese_detail_screen.dart';

/// Same concept one level up again - Province -> Dioceses, same four
/// summary sections, reusing getProvinceX() which itself reuses
/// getDioceseX() which reuses getParishX(). Nothing new to design here,
/// just the next rung of the same ladder.
class ProvinceDetailScreen extends StatelessWidget {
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
      future: Future.wait([
        FirestoreService().getProvinceById(provinceId),
        FirestoreService().getDioceses(provinceId),
      ]),
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(backgroundColor: AppColors.paper, body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Error: ${snap.error}'))));
        }
        if (!snap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final province = snap.data![0] as Map<String, dynamic>;
        final dioceses = snap.data![1] as List<Map<String, dynamic>>;
        if (dioceses.length == 1) {
          return DioceseDetailScreen(dioceseId: dioceses.first['id'], showOwnBottomNav: showOwnBottomNav);
        }

        return Scaffold(
          backgroundColor: AppColors.paper,
          body: SingleChildScrollView(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SafeArea(
                  bottom: false,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.stone, AppColors.stoneDark]),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 960),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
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
                                const Spacer(),
                                IconButton(
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  icon: const Icon(Icons.search, color: Colors.white, size: 20),
                                  // 2026-12-20: same reasoning as Diocese's
                                  // matching icon - unscoped for now, no
                                  // province-level scoping in SearchScreen yet.
                                  onPressed: () => context.push('/search'),
                                ),
                                const QuickNavIcons(),
                                const ProfileMenuButton(embedded: true),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(border: Border.all(color: Colors.white38), borderRadius: BorderRadius.circular(3)),
                              child: const Text('PROVINCE', style: TextStyle(color: Colors.white70, fontSize: 9, letterSpacing: 0.5)),
                            ),
                            Text(province['name'] ?? '', style: const TextStyle(fontFamily: appSerif, fontSize: 26, color: Colors.white)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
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
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.brass, side: const BorderSide(color: AppColors.brass)),
                                  onPressed: () => Navigator.push(context, MaterialPageRoute(
                                    builder: (_) => AdminSectionHost(
                                      title: 'Shared Content — ${province['name']}',
                                      child: SharedContentAdminSection(level: 'province', levelId: provinceId),
                                    ),
                                  )),
                                  icon: const Icon(Icons.share_outlined, size: 16),
                                  label: const Text('Manage shared content for this whole province'),
                                ),
                              );
                            },
                          ),
                          const SectionLabel(numeral: 'I', title: 'Archdiocese & Dioceses'),
                          AsyncSection<List<Map<String, dynamic>>>(
                            future: FirestoreService().getDioceses(provinceId),
                            isEmpty: (l) => l.isEmpty,
                            emptyMessage: 'No dioceses added to this province yet.',
                            builder: (context, dioceses) => Column(
                              children: dioceses.map((d) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.account_balance, color: AppColors.brass, size: 20),
                                title: Text(d['name'] ?? ''),
                                subtitle: Text(d['type'] ?? 'Diocese'),
                                trailing: const Icon(Icons.chevron_right, size: 18),
                                // Threaded, not hardcoded - same reasoning as
                                // the single-diocese skip above.
                                onTap: () => Navigator.push(context, MaterialPageRoute(
                                  builder: (_) => DioceseDetailScreen(dioceseId: d['id'], showOwnBottomNav: showOwnBottomNav),
                                )),
                              )).toList(),
                            ),
                          ),

                          // 2026-12-20, project owner's own ask (item 10) -
                          // same hide-empty-sections treatment as
                          // ParishDetailScreen's own copy of this comment;
                          // see widgets/variable_sections.dart.
                          Builder(builder: (context) {
                            final noticesFuture = FirestoreService().getProvinceNotices(provinceId);
                            final prayersFuture = FirestoreService().getProvincePrayers(provinceId);
                            final coursesFuture = FirestoreService().getProvinceCourses(provinceId);
                            final galleryFuture = FirestoreService().getProvinceApprovedMedia(provinceId);
                            final productsFuture = FirestoreService().getProvinceProducts(provinceId);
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
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
