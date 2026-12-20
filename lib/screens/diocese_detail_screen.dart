import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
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
import 'parish_detail_screen.dart';

/// Same concept as ParishDetailScreen, one level up - header, quick actions,
/// children list (Parishes here, Churches there), and the same four
/// summary sections aggregated from those children.
class DioceseDetailScreen extends StatelessWidget {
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
        FirestoreService().getDioceseById(dioceseId),
        FirestoreService().getParishes(dioceseId),
      ]),
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(backgroundColor: AppColors.paper, body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Error: ${snap.error}'))));
        }
        if (!snap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final diocese = snap.data![0] as Map<String, dynamic>;
        final parishes = snap.data![1] as List<Map<String, dynamic>>;
        if (parishes.length == 1) {
          return ParishDetailScreen(parishId: parishes.first['id'], showOwnBottomNav: showOwnBottomNav);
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
                                const Spacer(),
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
                                const QuickNavIcons(),
                                const ProfileMenuButton(embedded: true),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(border: Border.all(color: Colors.white38), borderRadius: BorderRadius.circular(3)),
                              child: Text((diocese['type'] ?? 'Diocese').toString().toUpperCase(), style: const TextStyle(color: Colors.white70, fontSize: 9, letterSpacing: 0.5)),
                            ),
                            Text(diocese['name'] ?? '', style: const TextStyle(fontFamily: appSerif, fontSize: 26, color: Colors.white)),
                            const SizedBox(height: 12),
                            FutureBuilder<Map<String, dynamic>?>(
                              future: FirestoreService().getDioceseLeadership(dioceseId),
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
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.brass, side: const BorderSide(color: AppColors.brass)),
                                  onPressed: () => Navigator.push(context, MaterialPageRoute(
                                    builder: (_) => AdminSectionHost(
                                      title: 'Shared Content — ${diocese['name']}',
                                      child: SharedContentAdminSection(level: 'diocese', levelId: dioceseId),
                                    ),
                                  )),
                                  icon: const Icon(Icons.share_outlined, size: 16),
                                  label: const Text('Manage shared content for this whole diocese'),
                                ),
                              );
                            },
                          ),
                          const SectionLabel(numeral: 'I', title: 'Parishes'),
                          AsyncSection<List<Map<String, dynamic>>>(
                            future: FirestoreService().getParishes(dioceseId),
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
                                  builder: (_) => ParishDetailScreen(parishId: p['id'], showOwnBottomNav: showOwnBottomNav),
                                )),
                              )).toList(),
                            ),
                          ),

                          // 2026-12-20, project owner's own ask (item 10) -
                          // same hide-empty-sections treatment as
                          // ParishDetailScreen's own copy of this comment;
                          // see widgets/variable_sections.dart.
                          Builder(builder: (context) {
                            final noticesFuture = FirestoreService().getDioceseNotices(dioceseId);
                            final prayersFuture = FirestoreService().getDiocesePrayers(dioceseId);
                            final coursesFuture = FirestoreService().getDioceseCourses(dioceseId);
                            final galleryFuture = FirestoreService().getDioceseApprovedMedia(dioceseId);
                            final productsFuture = FirestoreService().getDioceseProducts(dioceseId);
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
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
