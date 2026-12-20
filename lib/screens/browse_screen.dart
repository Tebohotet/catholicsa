import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../services/firestore_service.dart';
import '../models/church.dart';
import '../theme/app_theme.dart';
import '../providers/view_as_role_provider.dart';
import 'church_detail_screen.dart';
import 'parish_detail_screen.dart';
import 'diocese_detail_screen.dart';
import 'province_detail_screen.dart';
import '../widgets/hierarchy_summary_sections.dart';
import '../widgets/quick_nav_icons.dart';
import '../widgets/profile_menu_button.dart';
import '../widgets/first_run_tips.dart';
import '../widgets/variable_sections.dart';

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

/// A flat header block - stone gradient, serif title, optional back button.
/// Not pinned/collapsing, just scrolls with the page like the prototype.
class _StoneHeader extends StatelessWidget {
  final String title;
  // 2026-12-20, project owner's own ask ("Use the same format as the one
  // in Map, the font and the size, on every page" / "Page Name...
  // description... every Page must have such"). Only passed at this
  // hierarchy's own root ('South Africa') below - a drilled-into
  // province/diocese already names itself in the title, the same reason
  // Church/Parish detail pages don't get a generic subtitle either.
  final String? subtitle;
  final List<String> breadcrumb;
  final Widget? trailing;
  const _StoneHeader({required this.title, this.subtitle, this.breadcrumb = const [], this.trailing});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        width: double.infinity,
        color: AppColors.stone,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (Navigator.canPop(context))
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                if (breadcrumb.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Expanded(
                    child: Wrap(
                      spacing: 6, runSpacing: 4,
                      children: breadcrumb.map((b) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(border: Border.all(color: Colors.white38), borderRadius: BorderRadius.circular(3)),
                        child: Text(b, style: const TextStyle(color: Colors.white70, fontSize: 10, letterSpacing: 0.3)),
                      )).toList(),
                    ),
                  ),
                ],
                if (trailing != null) ...[const Spacer(), trailing!],
              ],
            ),
            const SizedBox(height: 10),
            // fontSize 22, not the old 26 - matching AppPageHeader (the
            // shared header the rest of the app is converging on), same
            // reasoning as hymns_screen.dart/readings_screen.dart's own
            // matching change.
            Text(title, style: const TextStyle(fontFamily: appSerif, fontSize: 22, color: Colors.white)),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(subtitle!, style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.75))),
              ),
          ],
        ),
      ),
    );
  }
}

class _FlatListCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  const _FlatListCard({required this.title, this.subtitle, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.paperDark,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                      if (subtitle != null) ...[
                        const SizedBox(height: 3),
                        Text(subtitle!, style: const TextStyle(fontSize: 11, color: Colors.black54)),
                      ],
                    ],
                  ),
                ),
                if (onTap != null) const Icon(Icons.chevron_right, size: 18, color: Colors.black45),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Full South Africa -> Province -> Diocese -> Parish hierarchy, same as
/// before - but only an admin sees it by default. For everyone else,
/// while there's genuinely only one parish with real data entered
/// (`isActive` - see _ParishVisibilitySection in admin_panel_screen.dart),
/// browsing straight into Province/Diocese/Parish lists to find the one
/// real entry isn't useful - it's just extra taps to reach the only
/// thing actually there. The moment a second parish goes active, this
/// naturally falls back to the full hierarchy on its own, no code change
/// needed.
class BrowseScreen extends ConsumerWidget {
  const BrowseScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isRealSuperAdminProvider).maybeWhen(data: (v) => v, orElse: () => false);
    if (!isAdmin) {
      return FutureBuilder<List<Map<String, dynamic>>>(
        future: FirestoreService().getActiveParishes(),
        builder: (context, activeSnap) {
          if (!activeSnap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          final active = activeSnap.data!;
          if (active.length == 1) {
            // showOwnBottomNav: false - this embeds ParishDetailScreen
            // directly as the Browse tab's own content (not a navigation),
            // so HomeShell's bottom nav is already showing underneath it.
            // 2026-12-14, project owner's own screenshot: two bottom nav
            // bars stacked here before this flag existed - see
            // ParishDetailScreen's own doc comment on showOwnBottomNav.
            return ParishDetailScreen(parishId: active.first['id'] as String, showOwnBottomNav: false);
          }
          return _BrowseHierarchy(isAdmin: isAdmin);
        },
      );
    }
    return _BrowseHierarchy(isAdmin: isAdmin);
  }
}

class _BrowseHierarchy extends StatelessWidget {
  final bool isAdmin;
  const _BrowseHierarchy({required this.isAdmin});

  @override
  Widget build(BuildContext context) {
    // Project owner's own ask, 2026-11-28: "On browse it skip when there
    // is only one item, no options to pick from." Checked here, one level
    // up from where this screen's own province list renders below, so a
    // single visible province skips straight into ProvinceDetailScreen -
    // same idea DioceseDetailScreen (one diocese) and ParishDetailScreen's
    // listing (one parish) now apply one level down each, see those files.
    // This does mean the "South Africa" page's own national notices/
    // prayers/courses/gallery/marketplace rollups don't show in that case -
    // same trade-off the single-active-parish shortcut in BrowseScreen
    // above already makes, just applied one level at a time here instead
    // of only all-the-way-through. A second province re-fetch below (the
    // existing one, inside the page itself) is simpler and safer than
    // threading this result all the way down for what's a small, rarely-
    // changing list.
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: FirestoreService().getProvinces(),
      builder: (context, gateSnap) {
        if (!gateSnap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final gateProvinces = isAdmin
            ? gateSnap.data!
            : gateSnap.data!.where((p) => (p['isActive'] as bool?) ?? true).toList();
        if (gateProvinces.length == 1) {
          return ProvinceDetailScreen(provinceId: gateProvinces.first['id']);
        }
        return _BrowseHierarchyBody(isAdmin: isAdmin);
      },
    );
  }
}

class _BrowseHierarchyBody extends StatefulWidget {
  final bool isAdmin;
  const _BrowseHierarchyBody({required this.isAdmin});

  @override
  State<_BrowseHierarchyBody> createState() => _BrowseHierarchyBodyState();
}

class _BrowseHierarchyBodyState extends State<_BrowseHierarchyBody> {
  // First-run coach-mark targets - see first_run_tips.dart. Same pattern
  // as map_screen.dart's own tour, extended here per the project owner's
  // "Remove this carousel entirely" call (the small per-screen tours
  // replace the old 4-slide onboarding carousel).
  final _searchKey = GlobalKey();
  final _quickNavKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showBrowseTips();
    });
  }

  void _showBrowseTips() {
    showFirstRunTips(context, prefsKey: 'tips_browse_v1', steps: [
      TipStep(
        targetKey: _searchKey,
        title: 'Search',
        message: 'Search for a parish, church, notice, or anything else in the directory from here.',
      ),
      TipStep(
        targetKey: _quickNavKey,
        title: 'Quick jumps',
        message: 'Shortcuts straight to Map, Readings, and Hymns, without going back to the bottom nav bar.',
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.isAdmin;
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StoneHeader(
              title: 'South Africa',
              subtitle: 'Every province, diocese, and parish in one place.',
              // Same uniform-header icon set Readings/Hymns already have,
              // plus this page's own existing search icon and a real
              // embedded profile button - this tab root previously relied
              // on HomeShell's floating profile button instead (fine on
              // its own, but inconsistent with Readings/Hymns, which both
              // embed it directly in their header for the same reason:
              // see home_screen.dart's own index exclusion list, updated
              // alongside this change).
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: _searchKey,
                    icon: const Icon(Icons.search, color: Colors.white),
                    // Real URL (2026-12-20, project owner's own ask).
                    onPressed: () => context.push('/search'),
                  ),
                  QuickNavIcons(key: _quickNavKey),
                  const ProfileMenuButton(embedded: true),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: CenteredContent(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: FirestoreService().getProvinces(),
                builder: (context, snap) {
                  if (snap.hasError) return Text('Error: ${snap.error}');
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  // Same isActive-defaults-to-true convention as Parish/
                  // Church - a Super Admin sees every province regardless
                  // (same "admin sees everything" rule already applied to
                  // the Province->Diocese->Parish hierarchy itself), an
                  // ordinary visitor only sees ones not explicitly hidden.
                  // Toggle lives in Super Admin -> Directory -> Provinces.
                  final allProvinces = snap.data!;
                  final provinces = isAdmin ? allProvinces : allProvinces.where((p) => (p['isActive'] as bool?) ?? true).toList();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionLabel(numeral: 'I', title: 'Ecclesiastical Provinces'),
                      ...provinces.map((p) => _FlatListCard(
                            title: p['name'],
                            onTap: () => Navigator.push(context, MaterialPageRoute(
                              builder: (_) => ProvinceDetailScreen(provinceId: p['id']),
                            )),
                          )),

                      const SizedBox(height: 28),
                      Builder(builder: (context) {
                        // Same hide-empty / auto-renumber treatment as
                        // Parish/Diocese/Province (2026-12-20, project
                        // owner's own ask: "if the item is null, hide it,
                        // show only what the user need to see, not empty
                        // headings"). 'I' above (the province list itself)
                        // isn't part of this - it's this page's actual
                        // content, not an optional rollup, so it always
                        // shows and keeps its fixed numeral.
                        final noticesFuture = FirestoreService().getNationalNotices(includeHidden: isAdmin);
                        final prayersFuture = FirestoreService().getNationalPrayers(includeHidden: isAdmin);
                        final coursesFuture = FirestoreService().getNationalCourses(includeHidden: isAdmin);
                        final galleryFuture = FirestoreService().getNationalApprovedMedia(includeHidden: isAdmin);
                        final productsFuture = FirestoreService().getNationalProducts(includeHidden: isAdmin);
                        return VariableSections(
                          startNumeral: 2,
                          sections: [
                            VariableSection(
                              title: 'Parochial Notices',
                              isEmptyFuture: noticesFuture.then((l) => l.isEmpty),
                              content: NoticesSummarySection(future: noticesFuture, tagKey: 'provinceName'),
                            ),
                            VariableSection(
                              title: 'Prayers',
                              isEmptyFuture: prayersFuture.then((l) => l.isEmpty),
                              content: PrayersSummarySection(future: prayersFuture, tagKey: 'provinceName'),
                            ),
                            VariableSection(
                              title: 'Courses',
                              isEmptyFuture: coursesFuture.then((l) => l.isEmpty),
                              content: CoursesSummarySection(future: coursesFuture, tagKey: 'provinceName'),
                            ),
                            VariableSection(
                              title: 'Gallery',
                              isEmptyFuture: galleryFuture.then((l) => l.isEmpty),
                              content: GallerySummarySection(future: galleryFuture),
                            ),
                            VariableSection(
                              title: 'Marketplace',
                              isEmptyFuture: productsFuture.then((l) => l.isEmpty),
                              content: ProductsSummarySection(future: productsFuture, tagKey: 'provinceName'),
                            ),
                          ],
                        );
                      }),
                    ],
                  );
                },
              ),
            ),
            ),
          ],
        ),
      ),
    );
  }
}

class DioceseListScreen extends StatelessWidget {
  final String provinceId;
  final String provinceName;
  const DioceseListScreen({super.key, required this.provinceId, required this.provinceName});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StoneHeader(
              title: provinceName,
              breadcrumb: const ['South Africa'],
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: const [QuickNavIcons(), ProfileMenuButton(embedded: true)],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: CenteredContent(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: FirestoreService().getDioceses(provinceId),
                builder: (context, snap) {
                  if (snap.hasError) return Text('Error: ${snap.error}');
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final dioceses = snap.data!;
                  if (dioceses.isEmpty) {
                    return const Text('No dioceses added here yet.', style: TextStyle(color: Colors.black45));
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionLabel(numeral: 'I', title: 'Archdiocese & Dioceses'),
                      ...dioceses.map((d) => _FlatListCard(
                            title: d['name'],
                            subtitle: '${d['type'] ?? 'Diocese'}${d['bishopName'] != null ? ' · ${d['bishopTitle'] ?? 'Bishop'} ${d['bishopName']}' : ''}',
                            onTap: () => Navigator.push(context, MaterialPageRoute(
                              builder: (_) => DioceseDetailScreen(dioceseId: d['id']),
                            )),
                          )),
                    ],
                  );
                },
              ),
            ),
            ),
          ],
        ),
      ),
    );
  }
}

class ParishListScreen extends StatelessWidget {
  final String dioceseId;
  final String dioceseName;
  final String provinceName;
  const ParishListScreen({super.key, required this.dioceseId, required this.dioceseName, required this.provinceName});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StoneHeader(
              title: dioceseName,
              breadcrumb: ['South Africa', provinceName],
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: const [QuickNavIcons(), ProfileMenuButton(embedded: true)],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: CenteredContent(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: FirestoreService().getParishes(dioceseId),
                builder: (context, snap) {
                  if (snap.hasError) return Text('Error: ${snap.error}');
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final parishes = snap.data!;
                  if (parishes.isEmpty) {
                    return const Text('No parishes added here yet.', style: TextStyle(color: Colors.black45));
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionLabel(numeral: 'I', title: 'Parishes'),
                      ...parishes.map((p) => _FlatListCard(
                            title: p['name'],
                            // ParishDetailScreen.open(), not a plain
                            // Navigator.push - same duplicate-bottom-bar fix
                            // as the single-parish skip above, for the same
                            // underlying reason (this tap happens from
                            // inside the Browse tab, nested under
                            // HomeShell's own bottom nav).
                            onTap: () => ParishDetailScreen.open(context, parishId: p['id']),
                          )),
                    ],
                  );
                },
              ),
            ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The screen you referenced from the prototype - banner with an
/// overlapping logo circle, then a grid of church cards to select from.
class ChurchListScreen extends StatelessWidget {
  final String parishId;
  final String parishName;
  final String dioceseName;
  final String provinceName;
  const ChurchListScreen({
    super.key, required this.parishId, required this.parishName,
    required this.dioceseName, required this.provinceName,
  });

  @override
  Widget build(BuildContext context) {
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
                  gradient: LinearGradient(
                    begin: Alignment.topLeft, end: Alignment.bottomRight,
                    colors: [AppColors.stone, AppColors.stoneDark],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          icon: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                          onPressed: () => Navigator.pop(context),
                        ),
                        const SizedBox(width: 4),
                        Wrap(
                          spacing: 6,
                          children: ['South Africa', provinceName, dioceseName].map((b) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(border: Border.all(color: Colors.white38), borderRadius: BorderRadius.circular(3)),
                            child: Text(b, style: const TextStyle(color: Colors.white70, fontSize: 10)),
                          )).toList(),
                        ),
                      ],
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
                          child: Center(
                            child: Text(
                              parishName.split(' ').map((w) => w.isNotEmpty ? w[0] : '').take(2).join(),
                              style: const TextStyle(fontFamily: appSerif, fontSize: 18, color: AppColors.stone),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(parishName, style: const TextStyle(fontFamily: appSerif, fontSize: 26, color: Colors.white)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: CenteredContent(
                child: FutureBuilder(
                future: FirestoreService().getChurches(parishId).then((l) => l.where((c) => c.isActive).toList()),
                builder: (context, snap) {
                  if (snap.hasError) return Text('Error: ${snap.error}');
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final churches = snap.data!;
                  if (churches.isEmpty) {
                    return const Text('No churches added here yet.', style: TextStyle(color: Colors.black45));
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionLabel(numeral: 'I', title: 'Churches in this Parish'),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 0.95,
                        ),
                        itemCount: churches.length,
                        itemBuilder: (context, i) {
                          final c = churches[i];
                          return _ChurchCard(
                            church: c,
                            onTap: () => ChurchDetailScreen.open(context, parishId: parishId, churchId: c.id, backLabel: parishName),
                          );
                        },
                      ),
                      const SizedBox(height: 24),
                    ],
                  );
                },
              ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChurchCard extends StatelessWidget {
  final Church church;
  final VoidCallback onTap;
  const _ChurchCard({required this.church, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.paperDark,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BannerPlaceholder(height: 80, icon: _buildingIcon(church.buildingType)),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(church.name, style: const TextStyle(fontFamily: appSerif, fontSize: 14, fontWeight: FontWeight.bold),
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.location_on, size: 11, color: AppColors.ink),
                      const SizedBox(width: 3),
                      Expanded(child: Text(church.address, style: const TextStyle(fontSize: 10, color: Colors.black54), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
