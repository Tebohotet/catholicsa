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
import '../widgets/app_page_header.dart';
import '../providers/page_header.dart';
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
  final List<String> breadcrumb;
  final Widget? trailing;
  // subtitle removed (2026-12-23) - CI's own flutter analyze caught it as
  // an unused_element_parameter the moment both of this class's live
  // callers (the 'South Africa'/country-name root screens) moved to
  // AppPageHeader instead; only the dead DioceseListScreen/ParishListScreen
  // below still use _StoneHeader at all, and neither ever passed one.
  const _StoneHeader({required this.title, this.breadcrumb = const [], this.trailing});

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
            // 2026-12-23, project owner's own ask ("when I click on browse
            // the app takes I to st jude parish, the url should be that
            // parish not browse") - this used to just return
            // ParishDetailScreen inline, right here, with the address bar
            // left showing plain "/browse". Now it hands off to the real
            // "/browse/parish/:id" route instead (a child route of this
            // same Browse branch - see app.dart's StatefulShellBranch for
            // index 1), one frame after this build, so the URL becomes the
            // parish's own while the Browse tab stays highlighted (it's
            // still this same branch's own Navigator, just one level
            // deeper) - same "keep Browse highlighted" choice the project
            // owner picked. Not a plain `context.go` call during build
            // itself (go_router/Flutter don't allow navigating mid-build);
            // addPostFrameCallback runs right after this frame instead,
            // same pattern page_header.dart's own registrar already uses.
            // Guarded so a rebuild (e.g. a Firestore update elsewhere)
            // doesn't keep re-issuing the same go() once the URL has
            // already moved past plain "/browse".
            final parishId = active.first['id'] as String;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (GoRouterState.of(context).uri.path == '/browse') {
                context.go('/browse/parish/$parishId');
              }
            });
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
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
    // Country, added above Province (2026-12-23, project owner's own ask:
    // "Country page showing provinces is not showing well... can't I
    // start there as an admin?"). The backend/admin side of this
    // (Country CRUD, provinces' optional countryId) already existed - see
    // FirestoreService.getCountries' own doc comment - this is the first
    // time the public Browse screen actually reads it.
    //
    // Same "skip when there's only one item" rule already used one level
    // down (province/diocese/parish) applies here too: with zero or one
    // country, there's nothing to choose, so this goes straight to that
    // country's provinces (today, that's every real install - South
    // Africa is the only country anyone has added so far). A province
    // with no countryId set (every province created before this field
    // existed) counts as belonging to that sole country too, so nothing
    // already live quietly disappears just because this shipped - see
    // _ProvinceGate's own includeUntagged. Only once a second country
    // actually exists does picking one become a real step, and only then
    // does a province need to be explicitly tagged (in Super Admin ->
    // Directory -> Provinces) to show up under the right one.
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: FirestoreService().getCountries(),
      builder: (context, countrySnap) {
        if (!countrySnap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final countries = countrySnap.data!;
        if (countries.length > 1) {
          return _CountryListScreen(isAdmin: isAdmin, countries: countries);
        }
        final country = countries.isEmpty ? null : countries.first;
        return _ProvinceGate(
          isAdmin: isAdmin,
          countryId: country?['id'] as String?,
          countryName: (country?['name'] as String?) ?? 'South Africa',
          includeUntagged: true,
        );
      },
    );
  }
}

/// One country's own provinces list, reached either directly (zero/one
/// country total) or after picking one from _CountryListScreen below.
/// [includeUntagged] is only ever true in the zero/one-country case
/// above - once a second country exists, a province has to be explicitly
/// tagged to show up under either one, rather than guessing.
class _ProvinceGate extends StatelessWidget {
  final bool isAdmin;
  final String? countryId;
  final String countryName;
  final bool includeUntagged;
  const _ProvinceGate({
    required this.isAdmin,
    required this.countryId,
    required this.countryName,
    this.includeUntagged = false,
  });

  List<Map<String, dynamic>> _forThisCountry(List<Map<String, dynamic>> all) {
    return all.where((p) => p['countryId'] == countryId || (includeUntagged && p['countryId'] == null)).toList();
  }

  @override
  Widget build(BuildContext context) {
    // Same "skip when there is only one item" rule the whole hierarchy
    // uses, now scoped to this one country's own provinces instead of
    // every province globally.
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: FirestoreService().getProvinces(),
      builder: (context, gateSnap) {
        if (!gateSnap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final forCountry = _forThisCountry(gateSnap.data!);
        final gateProvinces = isAdmin
            ? forCountry
            : forCountry.where((p) => (p['isActive'] as bool?) ?? true).toList();
        if (gateProvinces.length == 1) {
          return ProvinceDetailScreen(provinceId: gateProvinces.first['id']);
        }
        return _BrowseHierarchyBody(
          isAdmin: isAdmin,
          countryId: countryId,
          countryName: countryName,
          includeUntagged: includeUntagged,
        );
      },
    );
  }
}

/// Shown only once a second country actually exists - picking one is a
/// real step at that point, not a guess. Back button to get here again
/// is free: this is reached via a plain Navigator.push, same as every
/// other level in this hierarchy, so _StoneHeader's existing
/// Navigator.canPop check already shows it.
class _CountryListScreen extends StatelessWidget {
  final bool isAdmin;
  final List<Map<String, dynamic>> countries;
  const _CountryListScreen({required this.isAdmin, required this.countries});

  @override
  Widget build(BuildContext context) {
    // 2026-12-23, project owner's own ask ("I want the top nav like the
    // bottom nav, content inside... full window width") - registered with
    // HomeShell instead of rendered as this body's own first child, same
    // reasoning as the other 3 main tabs' headers (see page_header.dart's
    // own doc comment). This widget is Stateless and only ever built fresh
    // (reached directly from _BrowseHierarchy's FutureBuilder today, with
    // just one country live; it's reached via a genuine Navigator.push
    // only once a second country exists - see this class's own doc
    // comment above), so a plain build()-time registration is enough for
    // now: no live state here that changes without a fresh build. Known
    // gap once a second country exists: popping back to this screen after
    // visiting a province doesn't re-run build() on its own, so the
    // header could briefly show the page you came from until something
    // else here rebuilds - worth a RouteAware-based re-registration if
    // that's ever visibly wrong in practice.
    final header = AppPageHeader(
      title: 'Browse',
      subtitle: 'Pick a country to see its provinces, dioceses, and parishes.',
      actions: [
        IconButton(
          icon: const Icon(Icons.search),
          onPressed: () => context.push('/search'),
        ),
        const QuickNavIcons(),
      ],
    );
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Registers `header` with HomeShell only while Browse (tab
            // index 1) is the active tab - see PageHeaderRegistrar's own
            // doc comment in page_header.dart for why a plain one-shot
            // registerPageHeader call from build() isn't enough here.
            PageHeaderRegistrar(tabIndex: 1, header: header),
            Padding(
              padding: const EdgeInsets.all(16),
              // maxWidth: double.infinity (2026-12-23, project owner's own
              // report, with a screenshot: "I need it here to use this
              // space" - a wide red box drawn around exactly this gutter).
              // CenteredContent's own shared default (app_theme.dart) still
              // caps most screens at 1200 - right for continuous reading
              // text (Readings' Bible passages), but this is a plain list
              // of short rows, not paragraphs, so there's no readability
              // reason to leave a second, narrower gutter INSIDE the one
              // the side rails already create. Explicit override, scoped
              // to this screen only - nothing else changes.
              child: CenteredContent(
                maxWidth: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionLabel(numeral: 'I', title: 'Countries'),
                    ...countries.map((c) => _FlatListCard(
                          title: c['name'] ?? '',
                          onTap: () => Navigator.push(context, MaterialPageRoute(
                            builder: (_) => _ProvinceGate(
                              isAdmin: isAdmin,
                              countryId: c['id'] as String,
                              countryName: (c['name'] as String?) ?? '',
                            ),
                          )),
                        )),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrowseHierarchyBody extends StatefulWidget {
  final bool isAdmin;
  final String? countryId;
  final String countryName;
  final bool includeUntagged;
  const _BrowseHierarchyBody({
    required this.isAdmin,
    required this.countryId,
    required this.countryName,
    this.includeUntagged = false,
  });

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
    // 2026-12-23, project owner's own ask ("I want the top nav like the
    // bottom nav, content inside... full window width") - registered with
    // HomeShell instead of rendered as this body's own first child, same
    // reasoning as the other 3 main tabs' headers (see page_header.dart's
    // own doc comment). AppPageHeader, not the file's own _StoneHeader
    // (2026-12-23, project owner's own report: "the title and
    // description... is at the bottom, not where it should be" -
    // _StoneHeader put the title/subtitle in their own row BELOW a
    // separate icon-only row; AppPageHeader, what Readings/Hymns/Map all
    // already match, keeps the title beside the icons in one row
    // instead). Re-registers every build since widget.countryName can
    // change if this widget is rebuilt with a different country.
    final header = AppPageHeader(
      title: widget.countryName,
      subtitle: 'Every province, diocese, and parish in one place.',
      actions: [
        IconButton(
          key: _searchKey,
          icon: const Icon(Icons.search),
          // Real URL (2026-12-20, project owner's own ask).
          onPressed: () => context.push('/search'),
        ),
        QuickNavIcons(key: _quickNavKey),
      ],
    );
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Registers `header` with HomeShell only while Browse (tab
            // index 1) is the active tab - see PageHeaderRegistrar's own
            // doc comment in page_header.dart for why a plain one-shot
            // registerPageHeader call from build() isn't enough here.
            PageHeaderRegistrar(tabIndex: 1, header: header),
            Padding(
              padding: const EdgeInsets.all(16),
              // Same maxWidth: double.infinity override as _CountryListScreen
              // above, same reason - this is the actual "South Africa"/
              // per-country page the project owner's screenshot pointed at.
              child: CenteredContent(
              maxWidth: double.infinity,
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
                  // Scoped to this one country - same rule as the gate
                  // above it (_ProvinceGate), applied again here since
                  // this FutureBuilder does its own separate fetch rather
                  // than reusing the gate's result (simpler and safer
                  // than threading it all the way down, same tradeoff
                  // already made for the isActive filter right below).
                  final forCountry = snap.data!.where((p) =>
                      p['countryId'] == widget.countryId || (widget.includeUntagged && p['countryId'] == null)).toList();
                  final provinces = isAdmin ? forCountry : forCountry.where((p) => (p['isActive'] as bool?) ?? true).toList();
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
