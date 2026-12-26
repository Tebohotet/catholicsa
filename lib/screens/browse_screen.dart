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
import '../widgets/profile_menu_button.dart';
import '../widgets/app_page_header.dart';
import '../widgets/round_entity_icon.dart';
import '../providers/page_header.dart';
import '../providers/page_help_menu.dart';
import '../widgets/page_help_content.dart';
import '../widgets/first_run_tips.dart';
import '../widgets/variable_sections.dart';
import '../widgets/country_form_dialogs.dart';
import '../widgets/province_form_dialogs.dart';
import '../services/auth_service.dart';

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
  // 2026-12-23, project owner's own ask ("Province, country also have a[n]
  // open to add a banner like a church") - optional, defaults to null so
  // every existing call site (Province/Diocese/Parish's own rows) is
  // completely unaffected. Only _CountryListScreen passes one, for a
  // country's own banner thumbnail - see FirestoreService.setCountryPhoto's
  // own doc comment for why a country gets a thumbnail here rather than a
  // full header banner (it has no detail page of its own to put one on).
  final Widget? leading;
  // Optional override for the trailing chevron - only _CountryListScreen
  // uses this, to put an admin-only edit icon next to the chevron instead
  // of needing a second, visually different tappable area. Defaults to
  // the existing chevron-or-nothing behaviour for every other call site.
  final Widget? trailing;
  const _FlatListCard({required this.title, this.subtitle, this.onTap, this.leading, this.trailing});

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
                if (leading != null) ...[leading!, const SizedBox(width: 12)],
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
                if (trailing != null)
                  trailing!
                else if (onTap != null)
                  const Icon(Icons.chevron_right, size: 18, color: Colors.black45),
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
    // 2026-12-23: the single-active-parish shortcut (and the admin check
    // that gates it) moved to app.dart's own `redirect` on this route -
    // see that GoRoute's own doc comment for why a widget-level
    // post-frame `context.go()` here never actually worked (confirmed
    // from the project owner's own screenshot: the address bar still
    // read plain "/browse" after a clean restart). By the time this
    // widget actually builds, the router has already decided: either
    // someone's genuinely looking at the full hierarchy (an admin, or a
    // second parish has gone active), or they've already been sent to
    // "/browse/parish/:id" instead and this build() never runs for them
    // at all. So this always shows the real hierarchy now - no FutureBuilder,
    // no shortcut-detection, none of that is this widget's job any more.
    final isAdmin = ref.watch(isRealSuperAdminProvider).maybeWhen(data: (v) => v, orElse: () => false);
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
    // down (province/diocese/parish) applies here too for an ordinary
    // visitor: with zero or one country, there's nothing to choose, so
    // Browse goes straight to that country's provinces (today, that's
    // every real install - South Africa is the only country anyone has
    // added so far). A province with no countryId set (every province
    // created before this field existed) counts as belonging to that sole
    // country too, so nothing already live quietly disappears just
    // because this shipped - see _ProvinceGate's own includeUntagged.
    //
    // 2026-12-23, project owner's own later follow-up, from the same
    // batch ("Show the country page for super admin") - this skip was
    // still unconditional even for isAdmin, so the quote right above (an
    // admin's own "can't I start there") stayed unanswered even after
    // _CountryListScreen itself existed: this is the actual fix for it.
    // An admin now always sees the Country list first, one or zero
    // countries included - that's the one place a Country itself gets
    // managed/inspected (add a second one, confirm the first is set up
    // right) before drilling into its provinces, same as how admins
    // already see the UNFILTERED province/diocese/parish lists one level
    // down rather than the active-only view a visitor gets. An ordinary
    // visitor still only ever sees this list once a second country
    // genuinely exists - with just one, picking a country isn't a real
    // step for them, so this keeps skipping straight past it.
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: FirestoreService().getCountries(),
      builder: (context, countrySnap) {
        if (!countrySnap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final countries = countrySnap.data!;
        if (countries.length > 1 || isAdmin) {
          return _CountryListScreen(isAdmin: isAdmin, countries: countries);
        }
        final country = countries.isEmpty ? null : countries.first;
        return _ProvinceGate(
          isAdmin: isAdmin,
          countryId: country?['id'] as String?,
          countryName: (country?['name'] as String?) ?? 'South Africa',
          includeUntagged: true,
          // This IS Browse's own tab root here (no routing involved at
          // all) - see _ProvinceGate's own doc comment for why that needs
          // false, same as every other "skip straight past this screen"
          // branch in this hierarchy.
          showOwnBottomNav: false,
        );
      },
    );
  }
}

/// 2026-12-24 fix - project owner's own report: tapping a country row in
/// _CountryListScreen below used a raw Navigator.push straight to
/// _ProvinceGate, invisible to go_router (same bug class already fixed for
/// the Province row in _BrowseHierarchyBody - see that file's own matching
/// comment, and ParentBreadcrumbBadge's doc comment for why that matters).
/// A page reached that way has no real location as far as go_router is
/// concerned, so a later context.go() from underneath it (the "SOUTH
/// AFRICA" badge, a diocese's back arrow, anything that replaces the whole
/// stack declaratively) can leave it - and anything open on top of it, an
/// "Edit" AlertDialog included - orphaned mid-layout, which is what the
/// "Cannot hit test a render box with no size" crashes and the global
/// click freeze after them actually were.
///
/// This is the public, route-table-safe entry point: it only ever gets
/// handed a countryId (same shape as ProvinceDetailScreen/
/// DioceseDetailScreen, reached the same way), looks up that country and
/// whether the current visitor can manage it itself, then hands off to the
/// existing (still-private, still reused by the zero/one-country skip in
/// _BrowseHierarchy above) _ProvinceGate - nothing about that widget's own
/// behaviour changes, only how it's reached.
class CountryProvincesScreen extends StatelessWidget {
  final String countryId;
  const CountryProvincesScreen({super.key, required this.countryId});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      future: Future.wait([
        FirestoreService().getCountryById(countryId),
        AuthService().isSuperAdminOrDeveloper(),
      ]),
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(backgroundColor: AppColors.paper, body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Error: ${snap.error}'))));
        }
        if (!snap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final country = snap.data![0] as Map<String, dynamic>;
        final isAdmin = snap.data![1] as bool;
        return _ProvinceGate(
          isAdmin: isAdmin,
          countryId: countryId,
          countryName: (country['name'] as String?) ?? '',
        );
      },
    );
  }
}

/// One country's own provinces list, reached either directly (zero/one
/// country total), after picking one from _CountryListScreen below (the
/// old raw-push way), or now via CountryProvincesScreen's own real
/// '/country/:countryId' route.
/// [includeUntagged] is only ever true in the zero/one-country case
/// above - once a second country exists, a province has to be explicitly
/// tagged to show up under either one, rather than guessing.
///
/// 2026-12-24, added alongside CountryProvincesScreen: same reasoning,
/// same name, as ProvinceDetailScreen/DioceseDetailScreen/
/// ParishDetailScreen's own showOwnBottomNav - true (the new default,
/// matching theirs) means this is reached as a genuine routed/pushed page
/// of its own and should register its own header unconditionally; false
/// means it's living as the Browse tab's own embedded root content
/// (_BrowseHierarchy's zero/one-country skip, the one remaining caller
/// that still passes it explicitly) and should only register while
/// Browse is the active tab. Threaded down into _BrowseHierarchyBody and
/// the single-province skip below - before this, both were hardcoded for
/// the embedded case only, which is what silently dropped the header
/// ("navbar is gone") the moment a second, real way to reach this widget
/// (the new route) existed.
class _ProvinceGate extends StatelessWidget {
  final bool isAdmin;
  final String? countryId;
  final String countryName;
  final bool includeUntagged;
  final bool showOwnBottomNav;
  const _ProvinceGate({
    required this.isAdmin,
    required this.countryId,
    required this.countryName,
    this.includeUntagged = false,
    this.showOwnBottomNav = true,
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
        // 2026-12-24 fix - project owner's own report: "Dioceses don't
        // appear for admin." Traced it back to here too: this skip fired
        // unconditionally, same as DioceseDetailScreen's/
        // ProvinceDetailScreen's own single-item skips one and two levels
        // down (see those files' own copies of this comment for the full
        // story). 2026-12-23's "show the country page for super admin"
        // fix (right above, _CountryListScreen's own `|| isAdmin`) never
        // actually got carried down to this province-level gate, even
        // though `isAdmin` was already sitting right here the whole time.
        if (gateProvinces.length == 1 && !isAdmin) {
          // 2026-12-23: threaded showOwnBottomNav: false, matching every
          // other "skip straight to the one item underneath" branch in
          // this same hierarchy (Diocese's own single-parish skip, this
          // screen's own single-active-parish shortcut). This IS Browse's
          // own tab root in that case now - no Navigator.push, just built
          // directly in place of the tab's content - so it needs the
          // tabIndex-gated PageHeaderRegistrar path (see
          // ProvinceDetailScreen's own header wiring), the same reasoning
          // task #119's fix was built around. Previously harmless to
          // leave this defaulted since Province registered no header at
          // all; now that it does, this one was the one remaining call
          // site still relying on the default.
          //
          // 2026-12-24 fix: this used to hardcode false unconditionally,
          // which was only ever correct for the one caller that existed
          // back then (_BrowseHierarchy's own embedded skip). Now that
          // CountryProvincesScreen can reach this same gate as a genuine
          // routed page, passing this widget's own showOwnBottomNav
          // straight through keeps both reachability paths honest, same
          // fix as _BrowseHierarchyBody's own PageHeaderRegistrar just
          // below.
          return ProvinceDetailScreen(provinceId: gateProvinces.first['id'], showOwnBottomNav: showOwnBottomNav);
        }
        return _BrowseHierarchyBody(
          isAdmin: isAdmin,
          countryId: countryId,
          countryName: countryName,
          includeUntagged: includeUntagged,
          showOwnBottomNav: showOwnBottomNav,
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
class _CountryListScreen extends StatefulWidget {
  final bool isAdmin;
  final List<Map<String, dynamic>> countries;
  const _CountryListScreen({required this.isAdmin, required this.countries});

  @override
  State<_CountryListScreen> createState() => _CountryListScreenState();
}

class _CountryListScreenState extends State<_CountryListScreen> {
  // 2026-12-23, project owner's own ask ("Province, country also have a[n]
  // open to add a banner like a church") - this screen was Stateless
  // before (see its own class doc comment above, still accurate for why a
  // plain build()-time header registration is enough): _countries started
  // as just widget.countries and never changed. Editing a country's name/
  // photo from right here now needs a way to show the result without
  // leaving this screen, so this is the one piece of real, local state -
  // re-fetched after a save, same _reload-after-edit pattern
  // ProvinceManagementSection's own _loadProvinces already uses.
  late List<Map<String, dynamic>> _countries = widget.countries;

  Future<void> _reload() async {
    final fresh = await FirestoreService().getCountries();
    if (mounted) setState(() => _countries = fresh);
  }

  @override
  Widget build(BuildContext context) {
    // 2026-12-23, project owner's own ask ("I want the top nav like the
    // bottom nav, content inside... full window width") - registered with
    // HomeShell instead of rendered as this body's own first child, same
    // reasoning as the other 3 main tabs' headers (see page_header.dart's
    // own doc comment). `header` itself never changes once built (editing
    // a country only ever updates _countries, see _reload above), so a
    // plain build()-time registration is still enough here even though
    // this widget gained its own State for that unrelated reason. Known
    // gap once a second country exists: popping back to this screen after
    // visiting a province doesn't re-run build() on its own, so the
    // header could briefly show the page you came from until something
    // else here rebuilds - worth a RouteAware-based re-registration if
    // that's ever visibly wrong in practice.
    // 2026-12-24, project owner's own report: this screen's header never
    // showed a back button and (once a second country exists) a visitor
    // got stuck at the provinces list with no way back to Country either -
    // see _BrowseHierarchyBody's own matching comment below for the actual
    // root cause. showBackButton is computed HERE, eagerly, in this
    // screen's own real BuildContext, specifically because AppPageHeader's
    // own default (Navigator.canPop(context) evaluated lazily inside its
    // own build()) breaks the moment the header is handed off through
    // PageHeaderRegistrar/currentPageHeader - by the time HomeShell actually
    // builds it, that context is HomeShell's own slot, not this screen's,
    // so canPop() silently checks the wrong Navigator. Harmless here in
    // practice (this screen is Browse's own tab root, so canPop() is
    // correctly false either way) - fixed mainly for consistency with
    // _BrowseHierarchyBody, where the same bug actually hid a real button.
    final header = AppPageHeader(
      title: 'Browse',
      subtitle: 'Pick a country to see its provinces, dioceses, and parishes.',
      showBackButton: Navigator.canPop(context),
      actions: [
        IconButton(
          icon: const Icon(Icons.search),
          onPressed: () => context.push('/search'),
        ),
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
              // 2026-12-24, project owner's own report, screenshot showed
              // this list stretching edge to edge with no margin at this
              // window size: reverted back to CenteredContent's own shared
              // 1200 cap. This UNDOES a 2026-12-23 override (maxWidth:
              // double.infinity, "I need it here to use this space") made
              // the day before on the opposite ask - if full width is
              // actually still wanted, say so and this can go back; for
              // now the most recent, explicit instruction wins.
              child: CenteredContent(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionLabel(
                      numeral: 'I',
                      title: 'Countries',
                      // 2026-12-24, project owner's own report: there was
                      // no way to add a country from right here, only from
                      // Super Admin -> Directory (see the now-stale empty-
                      // message text below, kept accurate just below) or by
                      // editing an existing one. Same inline-"+"-next-to-
                      // the-section-heading pattern as Churches on
                      // ParishDetailScreen.
                      trailing: widget.isAdmin
                          ? IconButton(
                              tooltip: 'Add a country',
                              icon: const Icon(Icons.add_circle_outline, size: 20, color: AppColors.brass),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () => showCountryFormDialog(context, onSaved: _reload),
                            )
                          : null,
                    ),
                    // 2026-12-23: this screen is now reachable with zero
                    // countries too (see _BrowseHierarchy's own isAdmin
                    // branch above) - same empty-message convention as
                    // every other level's own AsyncSection(emptyMessage:
                    // ...) rather than just a bare, unexplained blank list.
                    // 2026-12-24: message updated now that an admin has the
                    // "+" right above instead of needing Super Admin for it.
                    if (_countries.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          widget.isAdmin ? 'No countries added yet - use the + above to add one.' : 'No countries added yet.',
                          style: const TextStyle(color: Colors.black45),
                        ),
                      ),
                    ..._countries.map((c) {
                      // 2026-12-23, project owner's own ask ("Province,
                      // country also have a[n] open to add a banner like a
                      // church") - a country has no detail page of its own
                      // (see FirestoreService.setCountryPhoto's own doc
                      // comment) so its photo shows as this row's own
                      // thumbnail instead of a full header banner.
                      final photoUrl = c['photoUrl'] as String?;
                      // 2026-12-24, project owner's own ask ("Add a Image
                      // round for the parish to country like the church to
                      // make it look the same... make it clickable fo
                      // users to see and admin to change, if different to
                      // the banner") - same RoundEntityIcon used on
                      // Parish/Diocese/Province's own headers. A country
                      // has no detail page of its own, so this row IS its
                      // "page" - unconditional now (used to be a plain
                      // ClipRRect thumbnail, shown only when a banner photo
                      // existed) so every country gets the same look even
                      // with neither a banner nor an icon set yet.
                      return _FlatListCard(
                        title: c['name'] ?? '',
                        leading: RoundEntityIcon(
                          size: 40,
                          iconUrl: c['iconUrl'] as String?,
                          bannerUrl: photoUrl,
                          fallbackIcon: Icons.public,
                          canManage: widget.isAdmin,
                          onPicked: (file) async {
                            await FirestoreService().setCountryIcon(countryId: c['id'] as String, file: file);
                            await _reload();
                          },
                        ),
                        trailing: widget.isAdmin
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.stone),
                                    onPressed: () => showCountryFormDialog(context, country: c, onSaved: _reload),
                                  ),
                                  const Icon(Icons.chevron_right, size: 18, color: Colors.black45),
                                ],
                              )
                            : null,
                        // 2026-12-24 fix - this raw Navigator.push was the
                        // actual root cause of "something is breaking the
                        // app... when on province going to country the app
                        // dies" (the Province row below had the same bug,
                        // fixed first) - see CountryProvincesScreen's own
                        // doc comment above for the full story.
                        onTap: () => context.push('/country/${c['id']}'),
                      );
                    }),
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
  // 2026-12-24, added alongside _ProvinceGate's own copy - see that
  // widget's doc comment for the full story. Threaded straight through
  // from there into this PageHeaderRegistrar below.
  final bool showOwnBottomNav;
  const _BrowseHierarchyBody({
    required this.isAdmin,
    required this.countryId,
    required this.countryName,
    this.includeUntagged = false,
    required this.showOwnBottomNav,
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showBrowseTips();
    });
  }

  void _showBrowseTips() {
    // 2026-12-25, project owner's own ask ("hide the bible and hymns on
    // the top bar... we have them at the bottom so no need for
    // repeating it") - QuickNavIcons (and the "Quick jumps" tip that
    // taught new users about it) is gone from every page's top bar now,
    // this one included - nothing left here to point this step at.
    showFirstRunTips(context, prefsKey: 'tips_browse_v1', steps: [
      TipStep(
        targetKey: _searchKey,
        title: 'Search',
        message: 'Search for a parish, church, notice, or anything else in the directory from here.',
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
    // 2026-12-24, project owner's own report + repro: coming from the
    // Country list, this screen (the actual "Ecclesiastical Provinces"
    // list) showed NO back arrow at all - not just missing visually, the
    // whole back chain from here down effectively dead-ended, since every
    // deeper screen's own back button only ever pops ONE level back to
    // here. Root cause: AppPageHeader's default showBackButton (null -
    // "auto", Navigator.canPop(context) checked lazily inside its OWN
    // build()) relies on whatever BuildContext AppPageHeader itself gets
    // built with - but this header is hoisted out through
    // PageHeaderRegistrar/currentPageHeader and actually built later, by
    // HomeShell, in HomeShell's own slot - a different Navigator ancestor
    // entirely, not this screen's. canPop() there was reliably false no
    // matter how deep this screen was actually pushed. Fixed by computing
    // it eagerly, right here, in this screen's own real context (this
    // widget IS reached by a genuine Navigator.push from the Country list,
    // or now, via CountryProvincesScreen, a genuine go_router page of its
    // own - either way Navigator.canPop(context) is correctly true
    // whenever there's somewhere real to go back to).
    final header = AppPageHeader(
      title: widget.countryName,
      subtitle: 'Every province, diocese, and parish in one place.',
      showBackButton: Navigator.canPop(context),
      actions: [
        IconButton(
          key: _searchKey,
          icon: const Icon(Icons.search),
          // Real URL (2026-12-20, project owner's own ask).
          onPressed: () => context.push('/search'),
        ),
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
            //
            // 2026-12-24 fix - project owner's own report ("Navbar is gone
            // for provinces"): this used to hardcode tabIndex: 1
            // unconditionally, which was only ever correct back when this
            // widget had exactly one way to be reached (embedded as
            // Browse's own tab root via _BrowseHierarchy's zero/one-country
            // skip). Now that CountryProvincesScreen's own real
            // '/country/:countryId' route can ALSO land here, tabIndex: 1
            // silently never matched (this isn't "the Browse tab" from
            // HomeShell's point of view when reached that way, it's a
            // genuinely routed page sitting on top of it) - so the header
            // just never registered at all. null - same as
            // ProvinceDetailScreen/DioceseDetailScreen/ParishDetailScreen's
            // own showOwnBottomNav-gated copy of this exact line - means
            // "register unconditionally, this is a real page of its own."
            PageHeaderRegistrar(tabIndex: widget.showOwnBottomNav ? null : 1, header: header),
            PageHelpMenuRegistrar(
              tabIndex: widget.showOwnBottomNav ? null : 1,
              pageName: 'Country',
              items: const [],
              summary: countryHelpSummary,
              docsUrl: hierarchyHelpDocsUrl,
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              // 2026-12-24: reverted the maxWidth: double.infinity override
              // (same as _CountryListScreen above, same reason - this
              // screen's own most recent screenshot showed it edge to edge
              // with no margin). Back to CenteredContent's own shared 1200
              // cap; say so if full width is actually still wanted.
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
                      SectionLabel(
                        numeral: 'I',
                        title: 'Ecclesiastical Provinces',
                        // 2026-12-24, project owner's own report: there was
                        // no way to add a province from here either, only
                        // from Super Admin -> Directory. Same inline-"+"
                        // pattern as Countries above and Churches on
                        // ParishDetailScreen - countryId is already this
                        // widget's own widget.countryId, since this whole
                        // section is already scoped to one specific
                        // country, so there's no country-picker needed here
                        // the way Super Admin's own Add Province flow needs
                        // one.
                        trailing: isAdmin
                            ? IconButton(
                                tooltip: 'Add a province',
                                icon: const Icon(Icons.add_circle_outline, size: 20, color: AppColors.brass),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: () => showProvinceFormDialog(
                                  context,
                                  countryId: widget.countryId,
                                  onSaved: () => setState(() {}),
                                ),
                              )
                            : null,
                      ),
                      ...provinces.map((p) => _FlatListCard(
                            title: p['name'],
                            // 2026-12-24 fix - project owner's own report:
                            // "when on province going to country the app
                            // dies... I think it is the urls, the pages do
                            // not have them" - exactly right. This raw
                            // Navigator.push (same bug class as Church/
                            // Parish/Diocese/Province's own breadcrumbs,
                            // fixed earlier today) left go_router not
                            // knowing this Province page existed. When the
                            // province's own "SOUTH AFRICA" badge then
                            // called context.go('/browse'), go_router
                            // rebuilt its OWN page list for '/browse' while
                            // this raw-pushed page sat on the Navigator
                            // outside that list entirely - an orphaned,
                            // half-disposed page whose RenderBox then had
                            // no size, crashing on the very next tap
                            // ("Cannot hit test a render box with no
                            // size"). Fixed by reusing ProvinceDetailScreen's
                            // own real route (already used safely by every
                            // other breadcrumb/row that opens a province)
                            // instead of pushing a second, untracked copy
                            // of the same screen outside go_router.
                            onTap: () => context.push('/province/${p['id']}'),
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
                children: const [ProfileMenuButton(embedded: true)],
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
                children: const [ProfileMenuButton(embedded: true)],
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
