import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'dart:convert';
import 'package:intl/intl.dart';
import '../services/firestore_service.dart';
import '../services/auth_service.dart';
import '../models/liturgical_day.dart';
import '../theme/app_theme.dart';
import '../providers/page_diagnostics_provider.dart';
import '../providers/page_help_menu.dart';
import '../providers/page_header.dart';
import '../widgets/page_help_content.dart';
import '../app.dart';
import '../providers/view_as_role_provider.dart';
import '../widgets/share_button.dart';
import '../widgets/app_calendar.dart';
import '../widgets/profile_menu_button.dart';
import '../widgets/app_logo.dart';
import '../widgets/first_run_tips.dart';
import '../utils/bible_citation_parser.dart';
import '../utils/psalm_numbering.dart';
import 'know_your_stuff_screen.dart';
import 'super_admin_panel_screen.dart' show SaintsManagementSection;
import '../widgets/super_admin_menu_widgets.dart';

class ReadingsScreen extends ConsumerStatefulWidget {
  const ReadingsScreen({super.key});

  @override
  ConsumerState<ReadingsScreen> createState() => _ReadingsScreenState();
}

class _ReadingsScreenState extends ConsumerState<ReadingsScreen> with RouteAware {
  DateTime _selectedDate = DateTime.now();
  late Future<LiturgicalDay?> _future;
  bool _editMode = false;
  // Full screen (2026-12-23, project owner's own ask: "readings... or
  // hymns, or just reading a pdf full screen") - deliberately local,
  // un-persisted state: always starts false (normal) each time this
  // screen opens, never remembered. See CenteredContent.fullScreen in
  // app_theme.dart.
  bool _fullScreen = false;
  // Project owner's own ask ("Please make the text in full screen a bit
  // bigger someone will make full screen to see the text better") - every
  // body-text style below that matters for actually reading (the scripture
  // passage itself, the reflection, verse for the day, themed box,
  // petitions) goes through this instead of a bare literal, so it grows a
  // few points in full screen and stays exactly as it was otherwise.
  double _scaled(double base) => _fullScreen ? base + 3 : base;
  // Which Mass's readings to show, on a day with several separate
  // Masses (Christmas: Vigil/Night/Dawn/Day - see AlternateMass in
  // models/liturgical_day.dart). Null means "show the default Mass
  // already filled into the normal readings.en.* fields below" - the
  // picker only switches what's shown in the read-only block right
  // under it, it never touches the editable fields beneath.
  String? _selectedMassKey;

  // First-run coach-mark targets - see first_run_tips.dart. Same pattern
  // as map_screen.dart's own tour, extended here per the project owner's
  // "Remove this carousel entirely" call (the small per-screen tours
  // replace the old 4-slide onboarding carousel).
  final _calendarKey = GlobalKey();
  final _viewHymnsKey = GlobalKey();

  // Jump-to-section anchors for the Help rail (2026-12-23, the project
  // owner's own original ask: "1st readings, second readings... just a
  // menu to drill down to the page if you need something"). One stable
  // GlobalKey per section, reused across rebuilds (not recreated each
  // build) so Scrollable.ensureVisible below always finds the same
  // widget. Only wraps the four MAIN reading fields, not the separate
  // read-only block under the alternate-Masses picker (Christmas Vigil/
  // Night/Dawn/Day) further up - that's a real, smaller gap, not an
  // oversight: those extra Masses are a secondary, optional view already
  // tucked behind its own picker, not the thing someone drilling in from
  // the help rail is almost always after.
  final _firstReadingAnchorKey = GlobalKey();
  final _psalmAnchorKey = GlobalKey();
  final _secondReadingAnchorKey = GlobalKey();
  final _gospelAnchorKey = GlobalKey();

  void _scrollToAnchor(GlobalKey key) {
    final anchorContext = key.currentContext;
    if (anchorContext == null) return;
    Scrollable.ensureVisible(anchorContext, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut, alignment: 0.05);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) rootRouteObserver.subscribe(this, route);
  }

  @override
  void didPopNext() {
    // Called specifically when navigating BACK to this screen from
    // something pushed on top of it - e.g. returning from Super Admin
    // after running a sync. Re-fetches so a change made elsewhere is
    // visible immediately, not just after a full app reload.
    setState(_load);
  }

  @override
  void dispose() {
    rootRouteObserver.unsubscribe(this);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
    _loadManifestIfNeeded();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showReadingsTips();
    });
    registerPageDiagnostics('Readings', [
      TestCase('getLiturgicalDay (selected date)', () => FirestoreService().getLiturgicalDay(_selectedDate)),
      TestCase('getFeastForDate (selected date)', () => FirestoreService().getFeastForDate(_selectedDate)),
    ]);
    // Same reasoning as registerPageDiagnostics right above - covers a
    // cold start landing straight on this tab (HomeShell's own
    // _syncHelpMenuForTab only fires on a later tab *change*, not on the
    // very first build).
    registerPageHelpMenu('Readings', readingsHelpItems(context));
  }

  void _showReadingsTips() {
    showFirstRunTips(context, prefsKey: 'tips_readings_v1', steps: [
      TipStep(
        targetKey: _calendarKey,
        title: 'Jump to a date',
        message: 'Tap this to pick any day on the calendar instead of stepping through one day at a time with the arrows.',
      ),
      TipStep(
        targetKey: _viewHymnsKey,
        title: 'Hymns',
        message: 'Jumps straight to the Hymns tab - the same place the bottom nav bar takes you.',
      ),
    ]);
  }

  Future<void> _loadManifestIfNeeded() async {
    if (BibleCitationParser.booksLoaded) return;
    final raw = await rootBundle.loadString('assets/bible/manifest.json');
    final manifest = json.decode(raw) as Map<String, dynamic>;
    final books = (manifest['books'] as List).cast<Map<String, dynamic>>();
    BibleCitationParser.loadBooks(books);
    if (mounted) setState(() {});
  }

  void _load() {
    final requestedDateKey = _dateKey;
    _future = FirestoreService().getLiturgicalDay(_selectedDate);
    _selectedMassKey = null;
    // Enriches the Help rail with real jump-to-section links once this
    // day's own readings are in (2026-12-23) - see readingsHelpItems'
    // own doc comment (page_help_content.dart) for why this is a SECOND,
    // later registration on top of the plain one HomeShell/initState
    // already did. Guarded against a stale response landing after the
    // person has already changed date again.
    _future.then((day) {
      if (!mounted || requestedDateKey != _dateKey) return;
      final en = day?.readingsByLanguage['en'];
      registerPageHelpMenu(
        'Readings',
        readingsHelpItems(
          context,
          jumpToFirstReading: en != null ? () => _scrollToAnchor(_firstReadingAnchorKey) : null,
          jumpToPsalm: en?.psalm != null ? () => _scrollToAnchor(_psalmAnchorKey) : null,
          jumpToSecondReading: en?.secondReading != null ? () => _scrollToAnchor(_secondReadingAnchorKey) : null,
          jumpToGospel: en != null ? () => _scrollToAnchor(_gospelAnchorKey) : null,
        ),
      );
    });
  }

  /// index is null when adding a new item, or the position of an
  /// existing one being edited/removed. Every path here ends by
  /// rewriting the whole vigilReadings array - Firestore has no way to
  /// touch a single array element directly.
  Future<void> _editVigilReading(List<VigilReadingItem> current, int? index) async {
    final isNew = index == null;
    final existing = isNew ? null : current[index];
    final readingCtrl = TextEditingController(text: existing?.reading ?? '');
    final psalmCtrl = TextEditingController(text: existing?.psalm ?? '');
    final psalmResponseCtrl = TextEditingController(text: existing?.psalmResponse ?? '');

    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.paper,
        title: Text(isNew ? 'Add Vigil Reading' : 'Edit Vigil Reading', style: const TextStyle(fontFamily: appSerif, fontSize: 17)),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(controller: readingCtrl, maxLines: 2, autofocus: isNew, decoration: const InputDecoration(labelText: 'Reading citation')),
              const SizedBox(height: 8),
              TextField(controller: psalmCtrl, decoration: const InputDecoration(labelText: 'Psalm citation (optional)')),
              const SizedBox(height: 8),
              TextField(controller: psalmResponseCtrl, decoration: const InputDecoration(labelText: 'Psalm response (optional)')),
            ],
          ),
        ),
        actions: [
          if (!isNew)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
              onPressed: () => Navigator.pop(dialogContext, 'delete'),
              child: const Text('Remove'),
            ),
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
            onPressed: () => Navigator.pop(dialogContext, 'save'),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (action == null) return;

    final updated = List<VigilReadingItem>.from(current);
    if (action == 'delete') {
      updated.removeAt(index!);
    } else if (readingCtrl.text.trim().isNotEmpty) {
      final newItem = VigilReadingItem(
        order: isNew ? updated.length : existing!.order,
        reading: readingCtrl.text.trim(),
        psalm: psalmCtrl.text.trim().isEmpty ? null : psalmCtrl.text.trim(),
        psalmResponse: psalmResponseCtrl.text.trim().isEmpty ? null : psalmResponseCtrl.text.trim(),
      );
      if (isNew) {
        updated.add(newItem);
      } else {
        updated[index] = newItem;
      }
    } else {
      return; // empty reading on save - nothing meaningful to persist
    }

    await _saveVigilReadings(updated);
  }

  /// Opens a table-style editor for the whole vigil readings list at
  /// once - fill in as many rows as needed (the Easter Vigil's 7 is the
  /// real example), then one save writes the entire list together,
  /// rather than 7 separate open/save cycles through the single-item
  /// dialog.
  Future<void> _bulkEditVigilReadings(List<VigilReadingItem> current) async {
    final saved = await showDialog<List<VigilReadingItem>>(
      context: context,
      builder: (_) => _BulkVigilReadingsDialog(initial: current),
    );
    if (saved == null) return;
    await _saveVigilReadings(saved);
  }

  /// Real save confirmation, not silence either way - this was the
  /// actual gap: a save with no error handling and no success feedback
  /// looks identical whether it worked or failed silently, which is
  /// exactly what happened.
  Future<void> _saveVigilReadings(List<VigilReadingItem> updated) async {
    try {
      await FirestoreService().updateVigilReadings(_dateKey, updated.map((v) => v.toMap()).toList());
      setState(_load);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved — ${updated.length} vigil reading${updated.length == 1 ? '' : 's'}.'), backgroundColor: AppColors.sage),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  void _changeDay(int delta) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: delta));
      _load();
    });
  }

  String get _dateKey => '${_selectedDate.year.toString().padLeft(4, '0')}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final isToday = DateUtils.isSameDay(_selectedDate, DateTime.now());
    // 2026-12-23, project owner's own ask ("I want the top nav like the
    // bottom nav, content inside... full window width") - registered with
    // HomeShell instead of rendered as this body's own first child, same
    // reasoning as map_screen.dart's/hymns_screen.dart's own headers. This
    // one bundles BOTH the title row AND the date-nav row (previous/next/
    // calendar) in one banner, same as it always has - nothing about that
    // layout changes, only where it's rendered. Re-registers every build,
    // since isToday/_selectedDate/_editMode/_fullScreen all change via
    // setState on this same screen (see _changeDay, the calendar picker's
    // onDateSelected, and the edit-mode toggle below) - see
    // page_header.dart's own doc comment for the full reasoning.
    final header = Container(
      width: double.infinity,
      color: AppColors.stone,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Brand kicker, centered across the full header width - same
          // widget/placement as AppPageHeader's own (2026-12-23, project
          // owner: "I like this the app name on top... please put it on
          // other pages so I can see how it looks").
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Center(
              child: AppLogo(horizontal: true, iconSize: 12, fontSize: 10, iconColor: Colors.white70, textColor: Colors.white70),
            ),
          ),
          // CenteredContent (app_theme.dart) - the same wrapper the
                  // reading text further down this screen already uses.
                  // 2026-12-14, project owner's own screenshot (wide
                  // desktop browser window): this title Row, alone among
                  // everything on this screen, wasn't wrapped in it - so
                  // the plain Expanded title + far-right icons stretched
                  // across the FULL window width, leaving a huge, ugly
                  // blank gap the content below never had. On a phone
                  // this Row was never wide enough for that gap to show
                  // in the first place, so this only changes anything on
                  // a wide window - nothing moves on a phone.
                  CenteredContent(
                    fullScreen: _fullScreen,
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Same font/size/subtitle-style fix as
                              // hymns_screen.dart's matching change -
                              // 2026-12-20, project owner's own ask.
                              const Text('Readings', style: TextStyle(fontFamily: appSerif, fontSize: 22, color: Colors.white)),
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text("Today's Mass readings and reflection.", style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.75))),
                              ),
                            ],
                          ),
                        ),
                        Consumer(
                          builder: (context, ref, _) {
                            final isSuperAdminAsync = ref.watch(isRealSuperAdminProvider);
                            final isSuperAdmin = isSuperAdminAsync.maybeWhen(data: (v) => v, orElse: () => false);
                            if (!isSuperAdmin) return const SizedBox.shrink();
                            return IconButton(
                              tooltip: _editMode ? 'Exit edit mode' : 'Edit this page',
                              icon: Icon(_editMode ? Icons.edit : Icons.edit_outlined, color: _editMode ? AppColors.brass : Colors.white),
                              onPressed: () => setState(() => _editMode = !_editMode),
                            );
                          },
                        ),
                        IconButton(
                          key: _viewHymnsKey,
                          tooltip: 'View Hymns',
                          icon: const Icon(Icons.library_music_outlined, color: Colors.white),
                          // A real tab switch (go_router branch route), not a
                          // Navigator.push - HymnsScreen is a bottom-nav tab
                          // root with no back arrow of its own, so pushing a
                          // second copy of it on top of Readings was a dead
                          // end with no way back except the OS/browser back
                          // gesture. Switching tabs instead needs no back
                          // button at all - the bottom nav itself is how you
                          // get back, exactly like tapping Readings again.
                          onPressed: () => context.go('/hymns'),
                        ),
                        IconButton(
                          tooltip: 'Browse the Bible',
                          icon: const Icon(Icons.menu_book_outlined, color: Colors.white),
                          // Real URL (2026-12-20, project owner's own ask:
                          // "every page must have a url"). Bible already
                          // has its own back arrow and isn't a bottom-nav
                          // tab, so push (keeps a real "back to Readings")
                          // is right here, same as Messages/Settings/My X
                          // from Account.
                          onPressed: () => context.push('/bible'),
                        ),
                        FullScreenToggleButton(
                          isFullScreen: _fullScreen,
                          // Also drives fullScreenRailsHiddenForTab
                          // (page_header.dart) - see that field's own doc
                          // comment: tags this tab (2 = Readings) as the
                          // one wanting HomeShell's Help/Chat rails hidden,
                          // or clears it, alongside this screen's own
                          // `_fullScreen` (which still only widens the
                          // content itself, via CenteredContent above).
                          onToggle: () => setState(() {
                            _fullScreen = !_fullScreen;
                            fullScreenRailsHiddenForTab.value = _fullScreen ? 2 : null;
                          }),
                        ),
                        // Embedded, not floating - this tab root already
                        // has its own icons right here in this Row
                        // (edit/Hymns/Bible above). HomeScreen's own
                        // floating profile button used to sit on top of
                        // these; it now skips the Readings tab specifically
                        // and this embedded copy takes its place instead,
                        // in the flow of the same Row rather than floating
                        // over it. See home_screen.dart's _index != 2 check.
                        const ProfileMenuButton(embedded: true),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  // 2026-12-20: wrapped in CenteredContent (same as the
                  // title Row above) - project owner's own report (item 3/
                  // task #61, confirmed again today with a fresh screenshot
                  // comparison): this row reached the true left/right edges
                  // of the window while the title row above it stayed
                  // capped at 960px, so the two rows' arrows/icons didn't
                  // line up on a wide screen. This brings it in to match,
                  // rather than uncapping the title row to match this one -
                  // the project owner's explicit correction: every page
                  // should stay centered/capped, this row was the outlier.
                  CenteredContent(
                    fullScreen: _fullScreen,
                    child: Row(
                    children: [
                      // 2026-12-20, project owner's own ask (item 3): "put
                      // the arrows ... at the center". This row used to put
                      // one icon on the left (chevron_left) against TWO on
                      // the right (chevron_right + calendar), so the
                      // Expanded date text in the middle was never actually
                      // centered on the row - it sat visibly left of center,
                      // nudged over by the extra calendar icon. Fixed by
                      // giving the left side the same total width as the
                      // right side's two icons combined, with chevron_left
                      // pinned to its inner edge (right-aligned) so it still
                      // sits right next to the date, same as before.
                      SizedBox(
                        width: 96,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: IconButton(
                            icon: const Icon(Icons.chevron_left, color: Colors.white),
                            onPressed: () => _changeDay(-1),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              isToday ? 'Today' : DateFormat('EEEE').format(_selectedDate),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            Text(DateFormat('d MMMM yyyy').format(_selectedDate), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right, color: Colors.white),
                        onPressed: () => _changeDay(1),
                      ),
                      IconButton(
                        key: _calendarKey,
                        icon: const Icon(Icons.calendar_month, color: Colors.white, size: 20),
                        tooltip: 'Jump to a date',
                        onPressed: () => showDialog(
                          context: context,
                          builder: (dialogContext) => Dialog(
                            backgroundColor: AppColors.paper,
                            child: SizedBox(
                              width: 360,
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: AppCalendar(
                                  initialMonth: _selectedDate,
                                  onDateSelected: (date) {
                                    Navigator.pop(dialogContext);
                                    setState(() { _selectedDate = date; _load(); });
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  ), // closes CenteredContent
                ],
              ),
            );
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Registers `header` with HomeShell only while Readings (tab
            // index 2) is the active tab - see PageHeaderRegistrar's own
            // doc comment in page_header.dart for why a plain one-shot
            // registerPageHeader call from build() isn't enough here.
            PageHeaderRegistrar(tabIndex: 2, header: header),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: CenteredContent(
                  fullScreen: _fullScreen,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const KnowYourStuffBanner(),
                      const SizedBox(height: 16),
                      FutureBuilder<LiturgicalDay?>(
                    future: _future,
                    builder: (context, snap) {
                      if (snap.hasError) {
                        return Padding(
                          padding: const EdgeInsets.only(top: 40),
                          child: Text('Could not load readings: ${snap.error}', style: const TextStyle(color: Colors.redAccent)),
                        );
                      }
                      // Checking connectionState here, not hasData - hasData
                      // is only true when the Future resolves to a NON-null
                      // value, but getLiturgicalDay legitimately resolves to
                      // null whenever a date has no seeded reading (which is
                      // most dates right now). That made "still loading" and
                      // "loaded, nothing found" indistinguishable, so the
                      // spinner below never went away for exactly the dates
                      // that should show the honest "not published yet"
                      // message instead - this is the actual bug that was
                      // making Readings look permanently stuck.
                      if (snap.connectionState != ConnectionState.done) {
                        return const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()));
                      }
                      final day = snap.data;
                      if (day == null) {
                        return const Padding(
                          padding: EdgeInsets.only(top: 40),
                          child: Text('No readings published for this day yet.', style: TextStyle(color: Colors.black45)),
                        );
                      }
                      final en = day.readingsByLanguage['en'];
                      if (en == null) {
                        return const Padding(
                          padding: EdgeInsets.only(top: 40),
                          child: Text('No readings published for this day yet.', style: TextStyle(color: Colors.black45)),
                        );
                      }
                      final shareText = '${day.liturgicalTitle}\n\n'
                          'First Reading: ${en.firstReading}\n'
                          '${en.psalm != null ? 'Responsorial Psalm: ${en.psalm}\n' : ''}'
                          '${en.secondReading != null ? 'Second Reading: ${en.secondReading}\n' : ''}'
                          'Gospel: ${en.gospel}';
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(day.liturgicalTitle, style: const TextStyle(fontFamily: appSerif, fontSize: 20, color: AppColors.stoneDark))),
                              ShareButton(title: day.liturgicalTitle, body: shareText),
                            ],
                          ),
                          if (day.sundayCycle != null || day.weekdayCycle != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                day.sundayCycle != null ? 'Year ${day.sundayCycle}' : 'Cycle ${day.weekdayCycle}',
                                style: const TextStyle(fontSize: 11, color: Colors.black45),
                              ),
                            ),
                          if (en.alternateMasses.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'This day has ${en.alternateMasses.length} separate Masses - tap one to see its own readings:',
                              style: const TextStyle(fontSize: 11, color: Colors.black45),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: en.alternateMasses.map((mass) {
                                final selected = _selectedMassKey == mass.key;
                                return ChoiceChip(
                                  label: Text(mass.label, style: const TextStyle(fontSize: 12)),
                                  selected: selected,
                                  selectedColor: AppColors.brass.withValues(alpha: 0.25),
                                  onSelected: (_) => setState(() => _selectedMassKey = selected ? null : mass.key),
                                );
                              }).toList(),
                            ),
                            if (_selectedMassKey != null) ...[
                              const SizedBox(height: 10),
                              Builder(builder: (context) {
                                final mass = en.alternateMasses.firstWhere(
                                  (m) => m.key == _selectedMassKey,
                                  orElse: () => en.alternateMasses.first,
                                );
                                return Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppColors.brass.withValues(alpha: 0.06),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: AppColors.brass.withValues(alpha: 0.3)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(mass.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.brass)),
                                      const SizedBox(height: 6),
                                      if ((mass.firstReading ?? '').isNotEmpty) _ReadingRow(label: 'First Reading', citation: mass.firstReading!, fullScreen: _fullScreen),
                                      if ((mass.psalm ?? '').isNotEmpty) _ReadingRow(label: 'Responsorial Psalm', citation: mass.psalm!, fullScreen: _fullScreen),
                                      if ((mass.psalmResponse ?? '').isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(left: 16, bottom: 8),
                                          child: Text('℟. ${mass.psalmResponse}', style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: AppColors.brass)),
                                        ),
                                      if ((mass.secondReading ?? '').isNotEmpty) _ReadingRow(label: 'Second Reading', citation: mass.secondReading!, fullScreen: _fullScreen),
                                      if ((mass.gospelAcclamation ?? '').isNotEmpty) _ReadingRow(label: 'Gospel Acclamation', citation: mass.gospelAcclamation!, lookupCitation: _cleanCitationForLookup(mass.gospelAcclamation!), fullScreen: _fullScreen),
                                      if ((mass.gospel ?? '').isNotEmpty) _ReadingRow(label: 'Gospel', citation: mass.gospel!, fullScreen: _fullScreen),
                                    ],
                                  ),
                                );
                              }),
                            ],
                            const SizedBox(height: 8),
                          ],
                          const SizedBox(height: 8),
                          _SaintFeatureCard(date: _selectedDate, editMode: _editMode),
                          const SizedBox(height: 16),
                          _EditableField(
                            editMode: _editMode,
                            dateKey: _dateKey,
                            fieldKey: 'entranceAntiphon',
                            label: 'Entrance Antiphon',
                            value: en.entranceAntiphon ?? '',
                            isHidden: en.hiddenFields.contains('entranceAntiphon'),
                            onSaved: () => setState(_load),
                            child: _AntiphonBlock(label: 'Entrance Antiphon', text: en.entranceAntiphon ?? ''),
                          ),
                          KeyedSubtree(
                            key: _firstReadingAnchorKey,
                            child: _EditableField(
                              editMode: _editMode,
                              dateKey: _dateKey,
                              fieldKey: 'firstReading',
                              label: 'First Reading',
                              value: en.firstReading,
                              isHidden: en.hiddenFields.contains('firstReading'),
                              onSaved: () => setState(_load),
                              child: _ReadingRow(label: 'First Reading', citation: en.firstReading, fullScreen: _fullScreen),
                            ),
                          ),
                          if (en.psalm != null) ...[
                            KeyedSubtree(
                              key: _psalmAnchorKey,
                              child: _EditableField(
                                editMode: _editMode,
                                dateKey: _dateKey,
                                fieldKey: 'psalm',
                                label: 'Responsorial Psalm',
                                value: en.psalm!,
                                isHidden: en.hiddenFields.contains('psalm'),
                                onSaved: () => setState(_load),
                                child: _ReadingRow(label: 'Responsorial Psalm', citation: en.psalm!, fullScreen: _fullScreen),
                              ),
                            ),
                            // Was display-only (plain Text, only ever shown once
                            // already filled in) - project owner's own screenshot
                            // of this exact page: "I want to be able to edit it
                            // here also." Same _EditableField every other optional
                            // field on this page already uses, so this also picks
                            // up the "+ Add Psalm Response" placeholder in edit
                            // mode for free when it's empty, same as Communion
                            // Antiphon etc. already do.
                            _EditableField(
                              editMode: _editMode,
                              dateKey: _dateKey,
                              fieldKey: 'psalmResponse',
                              label: 'Psalm Response',
                              value: en.psalmResponse ?? '',
                              isHidden: en.hiddenFields.contains('psalmResponse'),
                              onSaved: () => setState(_load),
                              child: Padding(
                                padding: const EdgeInsets.only(left: 16, bottom: 8),
                                child: Text('℟. ${en.psalmResponse}', style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: AppColors.brass)),
                              ),
                            ),
                          ],
                          if (en.vigilReadings.isNotEmpty || _editMode) ...[
                            const SizedBox(height: 8),
                            const Text('Vigil Readings', style: TextStyle(fontSize: 11, color: AppColors.brass, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
                            const SizedBox(height: 4),
                            ...en.vigilReadings.asMap().entries.map((entry) {
                              final i = entry.key;
                              final item = entry.value;
                              final rowContent = Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _ReadingRow(label: 'Reading ${i + 1}', citation: item.reading, fullScreen: _fullScreen),
                                    if ((item.psalm ?? '').isNotEmpty) _ReadingRow(label: 'Psalm ${i + 1}', citation: item.psalm!, fullScreen: _fullScreen),
                                    if ((item.psalmResponse ?? '').isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 16, bottom: 8),
                                        child: Text('℟. ${item.psalmResponse}', style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: AppColors.brass)),
                                      ),
                                  ],
                                ),
                              );
                              if (!_editMode) return rowContent;
                              return Container(
                                margin: const EdgeInsets.only(bottom: 4),
                                decoration: BoxDecoration(border: Border.all(color: AppColors.brass.withValues(alpha: 0.35)), borderRadius: BorderRadius.circular(4)),
                                child: InkWell(
                                  onTap: () => _editVigilReading(en.vigilReadings, i),
                                  child: Stack(children: [
                                    Padding(padding: const EdgeInsets.only(right: 28), child: rowContent),
                                    const Positioned(top: 6, right: 6, child: Icon(Icons.edit, size: 14, color: AppColors.brass)),
                                  ]),
                                ),
                              );
                            }),
                            if (_editMode)
                              Row(children: [
                                Expanded(
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 8, right: 4),
                                    decoration: BoxDecoration(border: Border.all(color: Colors.black26), borderRadius: BorderRadius.circular(4)),
                                    child: InkWell(
                                      onTap: () => _editVigilReading(en.vigilReadings, null),
                                      child: const Padding(
                                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                          Icon(Icons.add_circle_outline, size: 16, color: AppColors.brass),
                                          SizedBox(width: 8),
                                          Flexible(child: Text('Add One', style: TextStyle(fontSize: 13, color: AppColors.brass, fontStyle: FontStyle.italic))),
                                        ]),
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 8, left: 4),
                                    decoration: BoxDecoration(border: Border.all(color: AppColors.brass), borderRadius: BorderRadius.circular(4)),
                                    child: InkWell(
                                      onTap: () => _bulkEditVigilReadings(en.vigilReadings),
                                      child: const Padding(
                                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                          Icon(Icons.table_rows_outlined, size: 16, color: AppColors.brass),
                                          SizedBox(width: 8),
                                          Flexible(child: Text('Add / Edit as List', style: TextStyle(fontSize: 13, color: AppColors.brass, fontWeight: FontWeight.w600))),
                                        ]),
                                      ),
                                    ),
                                  ),
                                ),
                              ]),
                            const SizedBox(height: 8),
                          ],
                          if (en.secondReading != null)
                            KeyedSubtree(
                              key: _secondReadingAnchorKey,
                              child: _EditableField(
                                editMode: _editMode,
                                dateKey: _dateKey,
                                fieldKey: 'secondReading',
                                label: 'Second Reading',
                                value: en.secondReading!,
                                isHidden: en.hiddenFields.contains('secondReading'),
                                onSaved: () => setState(_load),
                                child: _ReadingRow(label: 'Second Reading', citation: en.secondReading!, fullScreen: _fullScreen),
                              ),
                            ),
                          // Was a plain _AntiphonBlock (citation text only, no
                          // fetch, no tap-through) - project owner's own
                          // screenshot, 2026-12-13: "I want to see the text
                          // also, see in the bible... highlighted also." Now
                          // the same tappable/inline-preview row every other
                          // reading already uses - see _cleanCitationForLookup
                          // above for why its lookup citation differs from
                          // what's actually shown on screen.
                          if ((en.gospelAcclamation ?? '').isNotEmpty) _ReadingRow(label: 'Gospel Acclamation', citation: en.gospelAcclamation!, lookupCitation: _cleanCitationForLookup(en.gospelAcclamation!), fullScreen: _fullScreen),
                          KeyedSubtree(
                            key: _gospelAnchorKey,
                            child: _EditableField(
                              editMode: _editMode,
                              dateKey: _dateKey,
                              fieldKey: 'gospel',
                              label: 'Gospel',
                              value: en.gospel,
                              isHidden: en.hiddenFields.contains('gospel'),
                              onSaved: () => setState(_load),
                              child: _ReadingRow(label: 'Gospel', citation: en.gospel, fullScreen: _fullScreen),
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Tap a reading to see the actual verse text (Douay-Rheims, public domain) — available for a small set of days so far, more added over time.',
                            style: TextStyle(fontSize: 11, color: Colors.black45, fontStyle: FontStyle.italic),
                          ),
                          const SizedBox(height: 20),
                          _EditableField(
                            editMode: _editMode,
                            dateKey: _dateKey,
                            fieldKey: 'verseForTheDay',
                            label: 'Verse for the Day',
                            value: en.verseForTheDay ?? '',
                            isHidden: en.hiddenFields.contains('verseForTheDay'),
                            onSaved: () => setState(_load),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              color: AppColors.paperDark,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Verse for the Day', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.brass)),
                                  const SizedBox(height: 4),
                                  Text('"${en.verseForTheDay}"', style: TextStyle(fontSize: _scaled(15), fontStyle: FontStyle.italic)),
                                  if ((en.verseForTheDayCitation ?? '').isNotEmpty)
                                    Padding(padding: const EdgeInsets.only(top: 4), child: Text('— ${en.verseForTheDayCitation}', style: const TextStyle(fontSize: 12, color: Colors.black54))),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          _EditableField(
                            editMode: _editMode,
                            dateKey: _dateKey,
                            fieldKey: 'reflectionBody',
                            label: 'Reflection',
                            value: en.reflectionBody ?? '',
                            isHidden: en.hiddenFields.contains('reflectionBody'),
                            onSaved: () => setState(_load),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(en.reflectionTitle?.isNotEmpty == true ? en.reflectionTitle! : 'Reflection', style: const TextStyle(fontFamily: appSerif, fontSize: 16)),
                                const SizedBox(height: 6),
                                Text(en.reflectionBody ?? '', style: TextStyle(fontSize: _scaled(14), height: 1.5)),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          _EditableField(
                            editMode: _editMode,
                            dateKey: _dateKey,
                            fieldKey: 'themedBoxBody',
                            label: 'Themed Box',
                            value: en.themedBoxBody ?? '',
                            isHidden: en.hiddenFields.contains('themedBoxBody'),
                            onSaved: () => setState(_load),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              color: AppColors.stone,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if ((en.themedBoxTitle ?? '').isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Text(en.themedBoxTitle!, style: const TextStyle(fontFamily: appSerif, fontSize: 14, color: Colors.white)),
                                    ),
                                  Text(en.themedBoxBody ?? '', style: TextStyle(fontSize: _scaled(13), color: Colors.white, height: 1.5)),
                                ],
                              ),
                            ),
                          ),
                          if (en.petitions.isNotEmpty) ...[
                            const SizedBox(height: 20),
                            const Text('Prayers of the Faithful', style: TextStyle(fontFamily: appSerif, fontSize: 16)),
                            if ((en.prayersIntro ?? '').isNotEmpty)
                              Padding(padding: const EdgeInsets.only(top: 6), child: Text(en.prayersIntro!, style: TextStyle(fontSize: _scaled(13), height: 1.5))),
                            if ((en.prayersResponse ?? '').isNotEmpty)
                              Padding(padding: const EdgeInsets.only(top: 6), child: Text('Response: ${en.prayersResponse}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.brass))),
                            const SizedBox(height: 6),
                            ...en.petitions.asMap().entries.map((entry) => Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text('${entry.key + 1}. ${entry.value} ${en.prayersResponse != null ? '℟.' : ''}', style: TextStyle(fontSize: _scaled(13), height: 1.5)),
                            )),
                            if ((en.prayersClosing ?? '').isNotEmpty)
                              Padding(padding: const EdgeInsets.only(top: 4), child: Text(en.prayersClosing!, style: TextStyle(fontSize: _scaled(13), height: 1.5, fontStyle: FontStyle.italic))),
                          ],
                          const SizedBox(height: 20),
                          _EditableField(
                            editMode: _editMode,
                            dateKey: _dateKey,
                            fieldKey: 'communionAntiphon',
                            label: 'Communion Antiphon',
                            value: en.communionAntiphon ?? '',
                            isHidden: en.hiddenFields.contains('communionAntiphon'),
                            onSaved: () => setState(_load),
                            child: _AntiphonBlock(label: 'Communion Antiphon', text: en.communionAntiphon ?? ''),
                          ),
                          const SizedBox(height: 28),
                          _NotesSection(dateKey: _dateKey),
                        ],
                      );
                    },
                  ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadingRow extends StatelessWidget {
  final String label;
  final String citation;
  // Added 2026-12-13 so Gospel Acclamation (see below) can reuse this same
  // row instead of the plain text-only _AntiphonBlock it used before: its
  // stored value often carries a trailing explanatory note the USCCB sync
  // or an admin typed in, e.g. "Isaiah 61:1 (cited in Luke 4:18)" - real
  // text, confirmed from the project owner's own screenshot. [citation] is
  // still what's shown on screen (that note is worth keeping visible), but
  // a trailing "(...)" like that breaks both the tap-through highlight and
  // the inline verse lookup below, so [lookupCitation] - the same text
  // with any trailing parenthetical stripped - is what's actually used for
  // those two. Defaults to [citation] itself, so every other existing call
  // site (no trailing note in its stored text) behaves exactly as before.
  final String? lookupCitation;
  // Threaded in from the screen's own _fullScreen (project owner's own ask:
  // "make the text in full screen a bit bigger") so the inline scripture
  // text below can grow a few points without this widget owning any state
  // of its own.
  final bool fullScreen;
  const _ReadingRow({required this.label, required this.citation, this.lookupCitation, this.fullScreen = false});

  /// Shows the resolved English book name instead of whatever spelling
  /// the stored citation actually used ("Lucam" -> "Luke") - reuses the
  /// same resolution the inline scripture fetch already does, so the
  /// display and the fetch never disagree with each other. Falls back
  /// to the raw stored text if the citation can't be parsed at all,
  /// since showing something is better than showing nothing.
  static String _displayCitation(String citation) {
    if (!BibleCitationParser.booksLoaded) return citation;
    final parsed = BibleCitationParser.parse(citation);
    if (parsed == null) return citation;
    // A leading `[^\d]+` alone fails to strip anything from a citation
    // like "1 Corinthians 15:20-26, 28" - the string already starts with
    // a digit (the book's own number), so nothing before the chapter
    // number counts as "non-digit" and the whole citation survives
    // unchanged, then gets the book name prepended a second time
    // ("1 Corinthians 1 Corinthians 15:20-26, 28" - confirmed from a real
    // Second Reading). Stripping an optional leading numeral first
    // handles 1/2/3 Corinthians, Timothy, Peter, John, Kings, Samuel,
    // Chronicles, Maccabees the same as any other book.
    final numericPart = citation.split('|').first.trim().replaceFirst(RegExp(r'^\s*\d*\s*[^\d]+'), '');
    return '${parsed.bookName} $numericPart';
  }

  @override
  Widget build(BuildContext context) {
    final displayText = _displayCitation(citation);
    final effectiveCitation = lookupCitation ?? citation;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            // Real URL, same reasoning as "Browse the Bible" above -
            // push (not go) since Bible has its own back arrow and this
            // is a genuine drill-down from Readings, not a lateral tab
            // switch.
            onTap: () => context.push(
              '/bible?citation=${Uri.encodeComponent(effectiveCitation)}&label=${Uri.encodeComponent(label)}',
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, color: AppColors.brass, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
                Row(
                  children: [
                    Text(displayText, style: TextStyle(fontSize: fullScreen ? 19 : 16, fontFamily: appSerif, decoration: TextDecoration.underline, decorationColor: Colors.black26)),
                    const SizedBox(width: 6),
                    const Icon(Icons.menu_book_outlined, size: 14, color: Colors.black38),
                  ],
                ),
              ],
            ),
          ),
          _InlineScripture(citation: effectiveCitation, fullScreen: fullScreen),
        ],
      ),
    );
  }
}

/// Cleans a Gospel Acclamation citation for internal lookup (tap-through
/// + inline verse text) while leaving what's actually shown on screen
/// untouched - added 2026-12-13, extended same day. Two real, separate
/// things this strips, both confirmed from the project owner's own
/// screenshots:
/// 1. A trailing "(...)" note, e.g. "Isaiah 61:1 (cited in Luke 4:18)"
///    -> "Isaiah 61:1".
/// 2. A leading "See " (or "See also "), e.g. "See Isaiah 40:9-10" ->
///    "Isaiah 40:9-10" - confirmed as the reason this specific citation
///    showed NO inline text at all, unlike every other Gospel Acclamation
///    tried before it: a liturgical convention marking the verse as an
///    echo/allusion rather than a direct quote, but `BibleCitationParser`
///    requires its citation to START with the book's own name to match
///    it at all - "See Isaiah" matches no book in the manifest ("isaiah"
///    doesn't start with "see isaiah" or vice versa), so parsing failed
///    completely rather than partially, and both the tap-through and the
///    inline preview silently rendered nothing.
/// Leaves any citation with neither completely unchanged.
String _cleanCitationForLookup(String citation) {
  var result = citation.trim();
  result = result.replaceFirst(RegExp(r'^see\s+(also\s+)?', caseSensitive: false), '');
  result = result.replaceFirst(RegExp(r'\s*\([^()]*\)\s*$'), '');
  return result.trim();
}

/// Shows just the cited verse range directly on the page - "the part
/// that is actually read" - by parsing the citation and pulling the
/// matching chapter from the app's own already-synced Douay-Rheims
/// data (confirmed public domain, synced from Project Gutenberg earlier
/// this session). Silently shows nothing if the citation can't be
/// parsed or that chapter isn't in the database - the tap-through link
/// above still works either way, so nothing is ever lost, just not
/// duplicated inline.
class _InlineScripture extends StatelessWidget {
  final String citation;
  final bool fullScreen;
  const _InlineScripture({required this.citation, this.fullScreen = false});

  /// Lectionary psalm citations use the modern Hebrew/NABRE numbering;
  /// the synced Douay-Rheims uses the older Vulgate numbering. The
  /// chapter offset AND the verse-level shifts at the psalms the two
  /// traditions split or merge differently (9/10, 114/115, 116, 147)
  /// are handled by [PsalmNumbering] - see there for what was verified.
  /// Each cited verse is mapped individually, since one Hebrew psalm
  /// can land in two different Douay-Rheims chapters (Hebrew 116:1-9 is
  /// Douay-Rheims 114, 116:10-19 is 115). Verses are still labelled with
  /// the citation's own numbers, so the inline text matches the
  /// citation printed right above it. Every other book passes through
  /// unchanged.
  static List<({int chapter, List<({int label, int key})>? verses})> _resolveFetchPlan(
    String bookCode,
    List<({int chapter, List<int>? verses})> specs,
  ) {
    if (bookCode != 'psa') {
      return [
        for (final s in specs)
          (chapter: s.chapter, verses: s.verses?.map((v) => (label: v, key: v)).toList()),
      ];
    }
    final plan = <({int chapter, List<({int label, int key})>? verses})>[];
    for (final s in specs) {
      if (s.verses == null) {
        plan.add((chapter: PsalmNumbering.hebrewToDouayRheimsChapter(s.chapter), verses: null));
        continue;
      }
      for (final v in s.verses!) {
        final mapped = PsalmNumbering.hebrewToDouayRheims(s.chapter, v);
        final entry = (label: v, key: mapped.verse);
        if (plan.isNotEmpty && plan.last.chapter == mapped.chapter && plan.last.verses != null) {
          plan.last.verses!.add(entry);
        } else {
          plan.add((chapter: mapped.chapter, verses: [entry]));
        }
      }
    }
    return plan;
  }

  /// Session-level cache, keyed by "translationCode/bookCode/chapter" -
  /// once a chapter's been fetched, re-showing it (navigating back to a
  /// date already viewed, or two readings sharing a chapter) never hits
  /// Firestore again for the rest of the app's session. Real reduction
  /// in concurrent requests per date view, not just a theoretical one.
  static final Map<String, Map<String, dynamic>?> _chapterCache = {};

  static Future<Map<String, dynamic>?> _getChapterCached(String bookCode, int chapter) async {
    final key = 'douayRheims/$bookCode/$chapter';
    if (_chapterCache.containsKey(key)) return _chapterCache[key];
    final data = await FirestoreService().getBibleChapter(
      translationCode: 'douayRheims',
      bookCode: bookCode,
      chapter: chapter,
    );
    _chapterCache[key] = data;
    return data;
  }

  /// A citation can genuinely span more than one chapter ("Isaiah
  /// 52:13-53:12", "John 18:1-19:42") or list several separate
  /// chapter:verse groups with a semicolon ("Hebrews 4:14-16; 5:7-9") -
  /// real formats confirmed directly from an actual missal page, not
  /// assumed. Returns one entry per chapter actually needed: chapter
  /// number, plus which verses to include (null means the whole
  /// chapter, used for any chapter fully inside a wide range).
  static List<({int chapter, List<int>? verses})> _parseChapterSpecs(String citation) {
    // "everything after the book name" - the book name itself was
    // already resolved separately via BibleCitationParser, so this only
    // needs the numeric part, e.g. "52:13-53:12" or "4:14-16; 5:7-9".
    // Same leading-numeral problem as _displayCitation above: a book that
    // starts with its own number ("1 Corinthians 15:20-26, 28") has no
    // run of non-digit characters at the very start, so the old
    // `^[^\d]+` pattern stripped nothing, the chapter:verse regexes below
    // never matched the result, and the inline scripture for every
    // numbered-book reading (1/2/3 John, Corinthians, Timothy, Peter,
    // Kings, Samuel, Chronicles, Maccabees...) silently rendered nothing
    // at all - confirmed missing from a real Second Reading, not assumed.
    final numericPart = citation.replaceFirst(RegExp(r'^\s*\d*\s*[^\d]+'), '');
    final specs = <({int chapter, List<int>? verses})>[];

    for (final group in numericPart.split(';')) {
      final g = group.trim();
      // Cross-chapter range: "52:13-53:12" or "18:1-19:42" - two
      // chapter:verse points joined by a dash (an em-dash from the
      // source text normalizes to a plain hyphen here).
      final crossChapter = RegExp(r'^(\d+):(\d+)[a-zA-Z]*\s*[-\u2014\u2013]\s*(\d+):(\d+)[a-zA-Z]*$').firstMatch(g);
      if (crossChapter != null) {
        final fromChapter = int.parse(crossChapter.group(1)!);
        final fromVerse = int.parse(crossChapter.group(2)!);
        final toChapter = int.parse(crossChapter.group(3)!);
        final toVerse = int.parse(crossChapter.group(4)!);
        if (fromChapter == toChapter) {
          specs.add((chapter: fromChapter, verses: [for (var v = fromVerse; v <= toVerse; v++) v]));
        } else {
          specs.add((chapter: fromChapter, verses: null)); // from fromVerse to the chapter's real end - shown as "whole chapter from here" since the exact last verse number isn't known without fetching it first
          for (var c = fromChapter + 1; c < toChapter; c++) {
            specs.add((chapter: c, verses: null));
          }
          specs.add((chapter: toChapter, verses: [for (var v = 1; v <= toVerse; v++) v]));
        }
        continue;
      }
      // Ordinary single-chapter group: "4:14-16" or "9:9a, 11-13a" -
      // same multi-segment comma parsing as before.
      //
      // Real gap found and fixed 2026-12-13, from the project owner's own
      // screenshot of "Psalms 145:1 and 9, 10-11, 12-13ab": verses 1, 9,
      // 12 and 13 were all silently missing from the inline preview,
      // leaving only "10-11" visible. Two separate causes, both real:
      // (1) "1 and 9" joins two individual verses with the word "and,"
      // not a comma - the old code only ever split on commas, so this
      // whole segment never matched either the range or single-verse
      // pattern and was dropped outright; (2) "12-13ab" ends in TWO
      // letters (a Vulgate-style "this verse has sub-parts a and b"
      // marker, same shape as Judith's own "18bcde" from the 2026-12-12
      // fix above) - the old regexes only ever allowed ONE optional
      // trailing letter (`[a-zA-Z]?`), so anything with more than one
      // failed to match at all and was silently dropped too, not just
      // trimmed to the right number. Fixed by widening every trailing-
      // letter allowance to `[a-zA-Z]*` (any number of letters, including
      // none) - this app's Douay-Rheims text has no sub-verse lettering
      // of its own, so "12-13ab" and "18bcde" both correctly become
      // "verses 12-13" / "verse 18," the letters simply ignored rather
      // than breaking the match - and by splitting each comma segment on
      // " and " too before parsing it, so "1 and 9" becomes two separate
      // segments, "1" and "9", each parsed normally.
      final chapterMatch = RegExp(r'^(\d+):(.+)$').firstMatch(g);
      if (chapterMatch == null) continue;
      final chapter = int.parse(chapterMatch.group(1)!);
      final verseNumbers = <int>[];
      for (final raw in chapterMatch.group(2)!.split(',')) {
        for (final part in raw.split(RegExp(r'\s+and\s+', caseSensitive: false))) {
          final seg = part.trim();
          if (seg.isEmpty) continue;
          final rangeMatch = RegExp(r'^(\d+)[a-zA-Z]*\s*-\s*(\d+)[a-zA-Z]*$').firstMatch(seg);
          if (rangeMatch != null) {
            final from = int.tryParse(rangeMatch.group(1)!);
            final to = int.tryParse(rangeMatch.group(2)!);
            if (from != null && to != null) {
              for (var v = from; v <= to; v++) {
                verseNumbers.add(v);
              }
            }
            continue;
          }
          final singleMatch = RegExp(r'^(\d+)[a-zA-Z]*$').firstMatch(seg);
          if (singleMatch != null) {
            final v = int.tryParse(singleMatch.group(1)!);
            if (v != null) verseNumbers.add(v);
          }
        }
      }
      specs.add((chapter: chapter, verses: verseNumbers));
    }
    return specs;
  }

  /// Lectionary citations for these seven books use the modern
  /// Hebrew/Greek-based numbering (the same NABRE numbering USCCB
  /// publishes); the synced Douay-Rheims text for them follows the
  /// older Vulgate numbering instead, and - unlike the Book of Psalms,
  /// which has [PsalmNumbering] to bridge exactly this gap - nothing
  /// here maps one to the other. Confirmed as a real, live mismatch on
  /// 2026-12-12 (Feast of Our Lady of Guadalupe): the citation "Judith
  /// 13:18bcde, 19" is correct for that day, but Douay-Rheims chapter
  /// 13 has 31 verses against NABRE's 20, with a growing offset (NABRE
  /// ~18-19 lines up with Douay-Rheims ~23-25, not 18-19) - so the old
  /// code was showing Douay-Rheims' own verse 19 ("...the head of
  /// Holofernes..."), which has nothing to do with the cited passage.
  /// Rather than guess a book-by-book offset without the same kind of
  /// verification [PsalmNumbering] had, this list skips the inline
  /// preview entirely for every book flagged `deuterocanonical` in the
  /// manifest (Tobit, Judith, 1-2 Maccabees, Wisdom, Sirach, Baruch) -
  /// those are exactly the books whose Vulgate and Greek/Hebrew source
  /// texts are known to be numbered differently. The citation text
  /// above still shows and the tap-through to the Bible screen still
  /// works either way; only the (potentially wrong) inline snippet is
  /// held back until each of these is checked and mapped properly.
  static const Set<String> _unreliableVerseNumbering = {'tob', 'jdt', '1ma', '2ma', 'wis', 'sir', 'bar'};

  @override
  Widget build(BuildContext context) {
    if (!BibleCitationParser.booksLoaded) return const SizedBox.shrink();
    final parsed = BibleCitationParser.parse(citation);
    if (parsed == null) return const SizedBox.shrink();
    if (_unreliableVerseNumbering.contains(parsed.bookCode)) return const SizedBox.shrink();
    final specs = _resolveFetchPlan(parsed.bookCode, _parseChapterSpecs(citation));
    if (specs.isEmpty) return const SizedBox.shrink();

    return FutureBuilder<List<Map<String, dynamic>?>>(
      future: Future.wait(specs.map((s) => _getChapterCached(parsed.bookCode, s.chapter))),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.only(top: 6),
            child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        final chapterDataList = snap.data;
        if (chapterDataList == null) return const SizedBox.shrink();

        final buffer = StringBuffer();
        for (var i = 0; i < specs.length; i++) {
          final spec = specs[i];
          final data = chapterDataList[i];
          if (data == null) continue;
          final verses = Map<String, dynamic>.from(data['verses'] ?? {});
          if (verses.isEmpty) continue;

          // null verses means "whole chapter from here" - genuinely
          // means every verse actually present in that chapter's data,
          // sorted numerically, not a guessed count.
          final verseRefs = spec.verses ??
              (verses.keys.map(int.parse).toList()..sort()).map((v) => (label: v, key: v)).toList();
          for (final v in verseRefs) {
            final text = verses[v.key.toString()];
            if (text != null) {
              if (buffer.isNotEmpty) buffer.write(' ');
              buffer.write('${v.label}. $text');
            }
          }
        }
        if (buffer.isEmpty) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: AppColors.paperDark, borderRadius: BorderRadius.circular(4)),
            child: Text(buffer.toString(), style: TextStyle(fontSize: fullScreen ? 17 : 13, height: 1.5)),
          ),
        );
      },
    );
  }
}

/// Auto-detects the saint/feast via the free Church Calendar API. If we
/// have a curated profile for that saint, tapping opens the rich card;
/// otherwise just shows the name honestly, no fake bio.
/// Matches the weekday missal's own layout - the saint's portrait and a
/// short bio sit prominently on the page itself, not hidden behind a
/// tap. Tapping still opens the full dialog (complete bio, patronage,
/// medals) for anyone who wants more than the snippet shown here.
class _SaintFeatureCard extends StatelessWidget {
  final DateTime date;
  final bool editMode;
  const _SaintFeatureCard({required this.date, required this.editMode});

  @override
  Widget build(BuildContext context) {
    final monthDay = '${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    return FutureBuilder<Map<String, dynamic>?>(
      future: FirestoreService().getSaintByMonthDay(monthDay),
      builder: (context, snap) {
        if (!snap.hasData || snap.data == null) {
          if (!editMode) return const SizedBox.shrink();
          // No dedicated inline mini-form here on purpose - a saint has
          // real structured fields (name, feast date, bio, image
          // upload) with a proper admin form already built for it;
          // duplicating a smaller version of that here would just be a
          // second, worse editor for the same data.
          return Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(border: Border.all(color: Colors.black26), borderRadius: BorderRadius.circular(4)),
            child: InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminSectionHost(title: 'Saints Database', child: SaintsManagementSection()))),
              child: Row(children: [
                const Icon(Icons.add_circle_outline, size: 16, color: AppColors.brass),
                const SizedBox(width: 8),
                const Text('Add a saint for this date', style: TextStyle(fontSize: 13, color: AppColors.brass, fontStyle: FontStyle.italic)),
              ]),
            ),
          );
        }
        final saint = snap.data!;
        final bio = saint['bio'] as String? ?? '';
        return InkWell(
          onTap: () => showDialog(context: context, builder: (_) => _SaintDialog(saint: saint)),
          child: Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.paperDark,
              border: Border.all(color: AppColors.brass.withValues(alpha: 0.3)),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (saint['imageUrl'] != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.network(saint['imageUrl'], width: 84, height: 100, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(width: 84, height: 100, color: AppColors.paperDark,
                            child: const Icon(Icons.person, color: AppColors.brass, size: 28))),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(saint['name'] ?? '', style: const TextStyle(fontFamily: appSerif, fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      if (bio.isNotEmpty)
                        Text(bio, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.4, color: Colors.black87)),
                      const SizedBox(height: 4),
                      const Text('Tap to read more', style: TextStyle(fontSize: 10, color: AppColors.brass, fontStyle: FontStyle.italic)),
                    ],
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

class _SaintDialog extends StatelessWidget {
  final Map<String, dynamic> saint;
  const _SaintDialog({required this.saint});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.paper,
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (saint['imageUrl'] != null)
                ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.network(saint['imageUrl'], height: 160, width: double.infinity, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(height: 160, width: double.infinity, color: AppColors.paperDark,
                        child: const Icon(Icons.person, color: AppColors.brass, size: 36)))),
              if (saint['imageUrl'] != null) const SizedBox(height: 12),
              Text(saint['name'] ?? '', style: const TextStyle(fontFamily: appSerif, fontSize: 18)),
              if (saint['feastDay'] != null)
                Text('Feast Day: ${saint['feastDay']}', style: const TextStyle(fontSize: 12, color: AppColors.brass, fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              Text(saint['bio'] ?? '', style: const TextStyle(fontSize: 13)),
              if ((saint['patronage'] as List?)?.isNotEmpty ?? false) ...[
                const SizedBox(height: 12),
                const Text('Patron of', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.stone)),
                Text((saint['patronage'] as List).join(', '), style: const TextStyle(fontSize: 12)),
              ],
              if ((saint['medals'] as List?)?.isNotEmpty ?? false) ...[
                const SizedBox(height: 12),
                const Text('Medals', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.stone)),
                ...(saint['medals'] as List).map((m) => Text('• $m', style: const TextStyle(fontSize: 12))),
              ],
            ],
          ),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    );
  }
}

/// Sign-in gated - a private note is tied to a real account, not stored
/// anonymously, matching the same pattern used for comments and bookings.
class _NotesSection extends StatefulWidget {
  final String dateKey;
  const _NotesSection({required this.dateKey});

  @override
  State<_NotesSection> createState() => _NotesSectionState();
}

class _NotesSectionState extends State<_NotesSection> {
  final _ctrl = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _signingIn = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _NotesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dateKey != widget.dateKey) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    if (AuthService().currentUser != null) {
      final note = await FirestoreService().getReadingNote(widget.dateKey);
      _ctrl.text = note ?? '';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _signIn() async {
    setState(() => _signingIn = true);
    try {
      await AuthService().signInWithGoogle();
      await _load();
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await FirestoreService().saveReadingNote(widget.dateKey, _ctrl.text.trim());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Note saved')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const SizedBox(height: 40, child: Center(child: CircularProgressIndicator()));

    if (AuthService().currentUser == null) {
      return Container(
        padding: const EdgeInsets.all(14),
        color: AppColors.paperDark,
        child: Row(
          children: [
            const Expanded(child: Text('Sign in to add a private note on this reading — only visible to you.', style: TextStyle(fontSize: 12, color: Colors.black54))),
            TextButton(
              onPressed: _signingIn ? null : _signIn,
              child: _signingIn ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Sign in'),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('My Notes', style: TextStyle(fontSize: 11, color: AppColors.brass, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
        const SizedBox(height: 6),
        TextField(
          controller: _ctrl,
          maxLines: 4,
          decoration: const InputDecoration(hintText: 'Private — only you can see this', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
            onPressed: _saving ? null : _save,
            child: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Save Note'),
          ),
        ),
      ],
    );
  }
}

/// Simple labeled text block - reused for Entrance Antiphon, Gospel
/// Acclamation, and Communion Antiphon, which all share the same visual
/// shape in a real missal.
class _AntiphonBlock extends StatelessWidget {
  final String label;
  final String text;
  const _AntiphonBlock({required this.label, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.brass, letterSpacing: 0.3)),
          const SizedBox(height: 2),
          Text(text, style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic, height: 1.4)),
        ],
      ),
    );
  }
}

/// When editMode is false, renders the child exactly as it always has -
/// zero visual difference for a regular user. When true, wraps it with a
/// dashed border and a small edit affordance; tapping opens a dialog to
/// change the text or hide/unhide this specific field, without touching
/// anything else on the reading document.
class _EditableField extends StatelessWidget {
  final bool editMode;
  final String dateKey;
  final String fieldKey;
  final String label;
  final String value;
  final bool isHidden;
  final VoidCallback onSaved;
  final Widget child;
  const _EditableField({
    required this.editMode,
    required this.dateKey,
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.isHidden,
    required this.onSaved,
    required this.child,
  });

  Future<void> _openEditor(BuildContext context) async {
    final ctrl = TextEditingController(text: value);
    bool hidden = isHidden;
    await showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.paper,
          title: Text(value.isEmpty ? 'Add — $label' : 'Edit — $label', style: const TextStyle(fontFamily: appSerif, fontSize: 17)),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(controller: ctrl, maxLines: 6, autofocus: value.isEmpty, decoration: const InputDecoration(border: OutlineInputBorder())),
                if (value.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: AppColors.brass,
                    title: const Text('Hide from readers', style: TextStyle(fontSize: 13)),
                    subtitle: const Text('Keeps the text saved - just stops it showing on this page.', style: TextStyle(fontSize: 11, color: Colors.black45)),
                    value: hidden,
                    onChanged: (v) => setDialogState(() => hidden = v),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
              onPressed: () async {
                if (ctrl.text.trim().isNotEmpty && ctrl.text.trim() != value) {
                  await FirestoreService().updateReadingFieldValue(dateKey, fieldKey, ctrl.text.trim());
                }
                if (hidden != isHidden) {
                  await FirestoreService().setReadingFieldHidden(dateKey, fieldKey, hidden);
                }
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                onSaved();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!editMode) {
      // Unchanged for a regular user: empty or hidden means nothing
      // renders here at all.
      if (value.isEmpty || isHidden) return const SizedBox.shrink();
      return child;
    }

    // The actual fix: an empty field used to simply never appear in
    // edit mode either, so there was no way to add it for the first
    // time - only ever edit something that already existed. Now shows
    // a real, tappable "+ Add [Label]" placeholder instead.
    if (value.isEmpty) {
      return Container(
        margin: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.black26, width: 1),
          borderRadius: BorderRadius.circular(4),
        ),
        child: InkWell(
          onTap: () => _openEditor(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(children: [
              const Icon(Icons.add_circle_outline, size: 16, color: AppColors.brass),
              const SizedBox(width: 8),
              Text('Add $label', style: const TextStyle(fontSize: 13, color: AppColors.brass, fontStyle: FontStyle.italic)),
            ]),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        border: Border.all(color: isHidden ? Colors.redAccent.withValues(alpha: 0.4) : AppColors.brass.withValues(alpha: 0.35), width: 1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: InkWell(
        onTap: () => _openEditor(context),
        child: Stack(
          children: [
            Padding(padding: const EdgeInsets.only(top: 4, right: 28), child: Opacity(opacity: isHidden ? 0.4 : 1, child: child)),
            Positioned(
              top: 2, right: 2,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (isHidden)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: Text('HIDDEN', style: TextStyle(fontSize: 9, color: Colors.redAccent, fontWeight: FontWeight.bold)),
                  ),
                const Icon(Icons.edit, size: 14, color: AppColors.brass),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

/// Table-style bulk editor for the whole vigil readings list at once -
/// matches "# / Reading / Psalm" as a real numbered list, pre-filled
/// with any rows already there. psalmResponse is deliberately left out
/// of this view (kept simple, matching what was actually asked for) -
/// still addable per-row through the single-item edit dialog afterward
/// if needed.
class _BulkVigilReadingsDialog extends StatefulWidget {
  final List<VigilReadingItem> initial;
  const _BulkVigilReadingsDialog({required this.initial});

  @override
  State<_BulkVigilReadingsDialog> createState() => _BulkVigilReadingsDialogState();
}

class _BulkVigilReadingsDialogState extends State<_BulkVigilReadingsDialog> {
  final List<TextEditingController> _readingCtrls = [];
  final List<TextEditingController> _psalmCtrls = [];
  // Preserved from the existing item when editing, so a response
  // entered earlier through the single-item dialog isn't silently
  // dropped just because this view doesn't show it.
  final List<String?> _existingResponses = [];

  @override
  void initState() {
    super.initState();
    for (final v in widget.initial) {
      _readingCtrls.add(TextEditingController(text: v.reading));
      _psalmCtrls.add(TextEditingController(text: v.psalm ?? ''));
      _existingResponses.add(v.psalmResponse);
    }
    if (_readingCtrls.isEmpty) _addRow();
  }

  void _addRow() {
    setState(() {
      _readingCtrls.add(TextEditingController());
      _psalmCtrls.add(TextEditingController());
      _existingResponses.add(null);
    });
  }

  void _removeRow(int i) {
    setState(() {
      _readingCtrls.removeAt(i);
      _psalmCtrls.removeAt(i);
      _existingResponses.removeAt(i);
    });
  }

  void _save() {
    final result = <VigilReadingItem>[];
    for (var i = 0; i < _readingCtrls.length; i++) {
      final reading = _readingCtrls[i].text.trim();
      if (reading.isEmpty) continue; // blank rows are skipped, not saved as empty entries
      result.add(VigilReadingItem(
        order: result.length,
        reading: reading,
        psalm: _psalmCtrls[i].text.trim().isEmpty ? null : _psalmCtrls[i].text.trim(),
        psalmResponse: _existingResponses[i],
      ));
    }
    Navigator.pop(context, result);
  }

  @override
  void dispose() {
    for (final c in _readingCtrls) {
      c.dispose();
    }
    for (final c in _psalmCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.paper,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Vigil Readings', style: TextStyle(fontFamily: appSerif, fontSize: 18)),
              const Text('Fill in as many rows as needed, then save once.', style: TextStyle(fontSize: 12, color: Colors.black45)),
              const SizedBox(height: 10),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (var i = 0; i < _readingCtrls.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 24,
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 14),
                                  child: Text('${i + 1}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.brass)),
                                ),
                              ),
                              Expanded(
                                child: TextField(
                                  controller: _readingCtrls[i],
                                  decoration: const InputDecoration(labelText: 'Reading', isDense: true),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _psalmCtrls[i],
                                  decoration: const InputDecoration(labelText: 'Psalm', isDense: true),
                                ),
                              ),
                              IconButton(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                icon: const Icon(Icons.remove_circle_outline, size: 18, color: Colors.redAccent),
                                onPressed: () => _removeRow(i),
                              ),
                            ],
                          ),
                        ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _addRow,
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Add Row'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
                    onPressed: _save,
                    child: const Text('Save All'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}