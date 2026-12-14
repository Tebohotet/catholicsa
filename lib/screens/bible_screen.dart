import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../services/firestore_service.dart';
import '../services/engagement_service.dart';
import '../providers/page_diagnostics_provider.dart';
import '../theme/app_theme.dart';
import '../utils/bible_citation_parser.dart';
import '../utils/psalm_numbering.dart';
import '../widgets/share_button.dart';
import '../widgets/profile_menu_button.dart';
import '../widgets/quick_nav_icons.dart';

/// Works two ways now - opened from a reading citation (book/chapter
/// parsed automatically, verses highlighted), or opened directly with no
/// citation at all for genuine standalone browsing (pick a book, pick a
/// chapter). Same screen, same data, just a different starting point.
class BibleScreen extends StatefulWidget {
  final String? citation;
  final String? label;
  // Defaults to false: most pushes of this screen happen from inside a
  // bottom-nav tab (Map, Readings, Browse and everything reached by
  // drilling into Browse - Province/Diocese/Course), where HomeShell's
  // own Scaffold (outside the tab's own Navigator) already shows a real
  // bottom nav underneath, tracking the real current tab correctly.
  // Added this flag 2026-12-13 after the project owner's own screenshot
  // showed TWO stacked bottom nav bars on a perfectly normal Readings ->
  // Bible push - the real HomeShell one underneath, plus a second,
  // always-on copy this screen had just grown for a DIFFERENT, genuinely
  // bottom-nav-less case (reached from ChurchDetailScreen/
  // ParishDetailScreen, both plain top-level go_router routes with no
  // HomeShell anywhere in the tree - see those files' own comments).
  // Only set true at those two specific call sites (via QuickNavIcons'
  // own `bibleShowsOwnBottomNav`); every other call site leaves this at
  // its default.
  final bool showBottomNav;
  const BibleScreen({super.key, this.citation, this.label, this.showBottomNav = false});

  @override
  State<BibleScreen> createState() => _BibleScreenState();
}

class _BibleScreenState extends State<BibleScreen> {
  List<Map<String, dynamic>> _manifestBooks = [];
  ParsedCitation? _parsed;
  String? _selectedBookCode;
  String? _selectedBookName;
  int? _selectedChapter;
  String? _selectedTranslation;
  Future<List<Map<String, dynamic>>>? _translationsFuture;
  Future<Map<String, dynamic>?>? _chapterFuture;
  Future<Map<int, Map<String, dynamic>>>? _verseNotesFuture;
  Future<List<Map<String, dynamic>>>? _readingHistoryFuture;

  bool get _isBrowseMode => widget.citation == null;

  @override
  void initState() {
    super.initState();
    _init();
    registerPageDiagnostics('Bible', [
      TestCase('getBibleTranslations', () => FirestoreService().getBibleTranslations()),
      TestCase('searchBibleVerses (test query)', () async {
        final translations = await FirestoreService().getBibleTranslations();
        if (translations.isEmpty) return 'No translations exist yet - nothing to search';
        return FirestoreService().searchBibleVerses(translationCode: translations.first['id'], query: 'god');
      }),
    ]);
  }

  /// Real, confirmed bug - project owner's own backlog item: "The tap-
  /// through BibleScreen (opened from a reading citation) doesn't
  /// convert psalm numbers at all - 'Psalm 51' opens Douay-Rheims Psalm
  /// 51, the wrong psalm." Confirmed directly in this file: `_init()`
  /// took `BibleCitationParser.parse(...)`'s chapter/verse straight from
  /// the citation text with no conversion at all, even though the
  /// citation is always in modern Hebrew/NABRE numbering (what USCCB's
  /// sync and every reading on the Readings page use) while the synced
  /// Douay-Rheims text is stored under the older Vulgate numbering -
  /// readings_screen.dart's own inline-scripture widget already does
  /// this exact conversion (via the same [PsalmNumbering] used here) for
  /// the text shown directly on the Readings page; this brings the Bible
  /// tab's own tap-through in line with it. Every other book passes
  /// through completely unchanged - this only ever touches a 'psa'
  /// citation.
  static ParsedCitation? _applyPsalmNumbering(ParsedCitation? parsed) {
    if (parsed == null || parsed.bookCode != 'psa') return parsed;
    if (parsed.highlightVerses.isEmpty) {
      return ParsedCitation(
        bookCode: parsed.bookCode,
        bookName: parsed.bookName,
        chapter: PsalmNumbering.hebrewToDouayRheimsChapter(parsed.chapter),
      );
    }
    // Widened 2026-12-13 alongside ParsedCitation's own move from a single
    // start/end pair to a full verse list (see that class's own comment).
    // Each cited verse is still mapped individually here, same reasoning
    // as before - one Hebrew psalm can land in two different Douay-Rheims
    // chapters (Hebrew 116:1-9 is Douay-Rheims 114, 116:10-19 is 115),
    // same as readings_screen.dart's own inline-scripture widget already
    // handles. This screen only ever shows one chapter at a time, so the
    // resolved chapter is wherever the FIRST cited verse actually lands;
    // a later verse that maps to a DIFFERENT chapter (only possible for
    // Psalm 116/147's own split) can't be highlighted on this page at
    // all and is dropped here rather than highlighting the wrong
    // chapter's verse number by mistake.
    final mapped = parsed.highlightVerses.map((v) => PsalmNumbering.hebrewToDouayRheims(parsed.chapter, v)).toList();
    final resolvedChapter = mapped.first.chapter;
    final verses = mapped.where((m) => m.chapter == resolvedChapter).map((m) => m.verse).toList();
    return ParsedCitation(
      bookCode: parsed.bookCode,
      bookName: parsed.bookName,
      chapter: resolvedChapter,
      highlightVerses: verses,
    );
  }

  Future<void> _init() async {
    final raw = await rootBundle.loadString('assets/bible/manifest.json');
    final manifest = json.decode(raw) as Map<String, dynamic>;
    final books = (manifest['books'] as List).cast<Map<String, dynamic>>();
    if (BibleCitationParser.booksLoaded == false) BibleCitationParser.loadBooks(books);
    if (!mounted) return;
    setState(() {
      _manifestBooks = books;
      _translationsFuture = FirestoreService().getBibleTranslations();
      // Only loaded for genuine standalone browsing, not when opened
      // from a reading citation - "continue reading" only makes sense
      // as a shortcut back into free browsing.
      if (_isBrowseMode) _readingHistoryFuture = FirestoreService().getMyBibleReadingHistory();
    });

    if (widget.citation != null) {
      final parsed = _applyPsalmNumbering(BibleCitationParser.parse(widget.citation!));
      if (!mounted) return;
      setState(() {
        _parsed = parsed;
        if (parsed != null) { _selectedBookCode = parsed.bookCode; _selectedChapter = parsed.chapter; }
      });
    } else if (_isBrowseMode) {
      // Default to Genesis 1 on a genuinely first-ever visit - project
      // owner's own ask, 2026-12-13: "the bible must open as genesis 1 if
      // there is none that was open before." Before this, a visitor with
      // no reading history yet (confirmed from the project owner's own
      // screenshot: a brand new "Browse Scripture" with nothing read yet)
      // landed on a blank "Choose a book and chapter above to start
      // reading" instead of anything to actually read. Only applies when
      // there's truly no history at all - a return visitor with real
      // reading history still sees the existing "Continue reading" card
      // exactly as before, and still has to tap it themselves to resume;
      // that deliberate choice isn't changed here.
      final history = await (_readingHistoryFuture ?? Future.value(const <Map<String, dynamic>>[]));
      if (history.isEmpty && mounted && _selectedBookCode == null) {
        final genesis = _manifestBooks.firstWhere((b) => b['code'] == 'gen', orElse: () => const {});
        if (genesis.isNotEmpty) {
          setState(() {
            _selectedBookCode = 'gen';
            _selectedBookName = genesis['name'] as String?;
            _selectedChapter = 1;
          });
        }
      }
    }

    final translations = await FirestoreService().getBibleTranslations();
    if (translations.isEmpty || !mounted) return;
    final preferred = translations.firstWhere((t) => t['id'] == 'douayRheims', orElse: () => translations.first);
    setState(() => _selectedTranslation = preferred['id'] as String?);
    if (_selectedBookCode != null && _selectedChapter != null) _loadChapter();
  }

  int? get _chapterCountForSelectedBook {
    if (_selectedBookCode == null) return null;
    final book = _manifestBooks.firstWhere((b) => b['code'] == _selectedBookCode, orElse: () => {});
    return book['chapters'] as int?;
  }

  void _loadChapter() {
    if (_selectedBookCode == null || _selectedChapter == null || _selectedTranslation == null) return;
    _chapterFuture = FirestoreService().getBibleChapter(
      translationCode: _selectedTranslation!,
      bookCode: _selectedBookCode!,
      chapter: _selectedChapter!,
    );
    _verseNotesFuture = FirestoreService().getBibleVerseNotesForChapter(
      translationCode: _selectedTranslation!,
      bookCode: _selectedBookCode!,
      chapter: _selectedChapter!,
    );
    _checkBookmarkStatus();
    EngagementService().recordActivity('bibleChapterRead');
    // "Continue reading" / "Recently read" - project owner's own ask
    // ("be taken to when last they open"). Only recorded for a real
    // book+chapter the user actually landed on, same moment the
    // existing engagement ping fires.
    final bookName = _selectedBookName ?? _parsed?.bookName ?? _manifestBooks.firstWhere((b) => b['code'] == _selectedBookCode, orElse: () => {'name': ''})['name'];
    FirestoreService().recordBibleReadingHistory(
      translationCode: _selectedTranslation!,
      bookCode: _selectedBookCode!,
      bookName: bookName ?? '',
      chapter: _selectedChapter!,
    );
  }

  Future<void> _clearReadingHistory() async {
    await FirestoreService().clearBibleReadingHistory();
    if (mounted) setState(() => _readingHistoryFuture = FirestoreService().getMyBibleReadingHistory());
  }

  void _refreshVerseNotes() {
    if (_selectedBookCode == null || _selectedChapter == null || _selectedTranslation == null) return;
    setState(() {
      _verseNotesFuture = FirestoreService().getBibleVerseNotesForChapter(
        translationCode: _selectedTranslation!,
        bookCode: _selectedBookCode!,
        chapter: _selectedChapter!,
      );
    });
  }

  static const Map<String, Color> _highlightColors = {
    'yellow': Color(0xFFFCE588),
    'green': Color(0xFFBCE0C6),
    'blue': Color(0xFFBFD7EA),
    'pink': Color(0xFFF3C6D8),
  };

  Future<void> _showVerseActions(int verseNum, String verseText, Map<String, dynamic>? existing) async {
    final noteCtrl = TextEditingController(text: existing?['noteText'] as String? ?? '');
    String? selectedColor = existing?['highlightColor'] as String?;
    await showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.paper,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 16, right: 16, top: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Verse $verseNum', style: const TextStyle(fontFamily: appSerif, fontSize: 17)),
                  const SizedBox(height: 4),
                  Text(verseText, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Colors.black54)),
                  const SizedBox(height: 14),
                  const Text('Highlight', style: TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      ..._highlightColors.entries.map((entry) => Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: InkWell(
                              onTap: () => setSheetState(() => selectedColor = selectedColor == entry.key ? null : entry.key),
                              child: Container(
                                width: 32, height: 32,
                                decoration: BoxDecoration(
                                  color: entry.value,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: selectedColor == entry.key ? AppColors.ink : Colors.transparent, width: 2.5),
                                ),
                                child: selectedColor == entry.key ? const Icon(Icons.check, size: 16) : null,
                              ),
                            ),
                          )),
                      InkWell(
                        onTap: () => setSheetState(() => selectedColor = null),
                        child: Container(
                          width: 32, height: 32,
                          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.black26)),
                          child: const Icon(Icons.close, size: 16, color: Colors.black45),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('Note', style: TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(hintText: 'Write a note on this verse...', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Share.share('$verseNum $verseText'),
                          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.ios_share, size: 15), SizedBox(width: 6), Text('Share verse')]),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(backgroundColor: AppColors.brass, foregroundColor: Colors.white),
                          onPressed: () async {
                            final bookName = _selectedBookName ?? _parsed?.bookName ?? '';
                            await FirestoreService().saveBibleVerseNote(
                              translationCode: _selectedTranslation!,
                              bookCode: _selectedBookCode!,
                              bookName: bookName,
                              chapter: _selectedChapter!,
                              verse: verseNum,
                              highlightColor: selectedColor,
                              noteText: noteCtrl.text,
                            );
                            if (sheetContext.mounted) Navigator.pop(sheetContext);
                            _refreshVerseNotes();
                          },
                          child: const Text('Save'),
                        ),
                      ),
                    ],
                  ),
                  if (existing != null) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () async {
                        await FirestoreService().saveBibleVerseNote(
                          translationCode: _selectedTranslation!,
                          bookCode: _selectedBookCode!,
                          bookName: _selectedBookName ?? _parsed?.bookName ?? '',
                          chapter: _selectedChapter!,
                          verse: verseNum,
                          highlightColor: null,
                          noteText: null,
                        );
                        if (sheetContext.mounted) Navigator.pop(sheetContext);
                        _refreshVerseNotes();
                      },
                      child: const Text('Remove highlight & note', style: TextStyle(color: Colors.redAccent)),
                    ),
                  ],
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  bool _bookmarked = false;

  Future<void> _checkBookmarkStatus() async {
    if (_selectedBookCode == null || _selectedChapter == null || _selectedTranslation == null) return;
    final result = await FirestoreService().isBibleBookmarked(_selectedTranslation!, _selectedBookCode!, _selectedChapter!);
    if (mounted) setState(() => _bookmarked = result);
  }

  Future<void> _toggleBookmark() async {
    if (_selectedBookCode == null || _selectedChapter == null || _selectedTranslation == null) return;
    final bookName = _selectedBookName ?? _parsed?.bookName ?? _manifestBooks.firstWhere((b) => b['code'] == _selectedBookCode, orElse: () => {'name': ''})['name'];
    if (_bookmarked) {
      await FirestoreService().removeBibleBookmark(_selectedTranslation!, _selectedBookCode!, _selectedChapter!);
    } else {
      await FirestoreService().addBibleBookmark(
        translationCode: _selectedTranslation!, bookCode: _selectedBookCode!, bookName: bookName ?? '', chapter: _selectedChapter!,
      );
    }
    if (mounted) setState(() => _bookmarked = !_bookmarked);
  }

  Future<void> _showSearch() async {
    if (_selectedTranslation == null) return;
    final searchCtrl = TextEditingController();
    var recentSearchesFuture = FirestoreService().getMyBibleSearchHistory();
    // Deliberately declared out here, not inside StatefulBuilder's own
    // builder function - a variable declared inside that closure is a
    // fresh local on every single rebuild (Dart doesn't persist locals
    // across separate calls to the same function), so setting it from
    // inside setSheetState would get silently thrown away the moment
    // the next rebuild ran, and the search results would never actually
    // appear. Same reason searchCtrl and recentSearchesFuture above are
    // also declared out here rather than inside the builder.
    Future<Map<String, dynamic>>? searchFuture;
    await showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.paper,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          void runSearch(String v) {
            if (v.trim().isEmpty) return;
            searchCtrl.text = v;
            FirestoreService().recordBibleSearch(_selectedTranslation!, v);
            setSheetState(() {
              searchFuture = FirestoreService().searchBibleVerses(translationCode: _selectedTranslation!, query: v);
              recentSearchesFuture = FirestoreService().getMyBibleSearchHistory();
            });
          }
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 16, right: 16, top: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Search Scripture', style: TextStyle(fontFamily: appSerif, fontSize: 17)),
                  const SizedBox(height: 4),
                  const Text('Searches whatever\'s actually been added for this translation so far.', style: TextStyle(fontSize: 11, color: Colors.black45, fontStyle: FontStyle.italic)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: searchCtrl, autofocus: true,
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'e.g. shepherd'),
                    onSubmitted: runSearch,
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.5),
                    child: searchFuture == null
                        ? FutureBuilder<List<Map<String, dynamic>>>(
                            future: recentSearchesFuture,
                            builder: (context, histSnap) {
                              final history = histSnap.data ?? [];
                              if (history.isEmpty) return const SizedBox.shrink();
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text('Recent searches', style: TextStyle(fontSize: 11, color: Colors.black45, fontWeight: FontWeight.w600)),
                                      TextButton(
                                        onPressed: () async {
                                          await FirestoreService().clearBibleSearchHistory();
                                          setSheetState(() => recentSearchesFuture = FirestoreService().getMyBibleSearchHistory());
                                        },
                                        child: const Text('Clear', style: TextStyle(fontSize: 12)),
                                      ),
                                    ],
                                  ),
                                  Wrap(
                                    spacing: 6, runSpacing: 6,
                                    children: history.map((h) => ActionChip(
                                      label: Text(h['query'] ?? '', style: const TextStyle(fontSize: 12)),
                                      onPressed: () => runSearch(h['query'] ?? ''),
                                    )).toList(),
                                  ),
                                ],
                              );
                            },
                          )
                        : FutureBuilder<Map<String, dynamic>>(
                            future: searchFuture,
                            builder: (context, snap) {
                              if (snap.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Center(child: CircularProgressIndicator()));
                              final results = List<Map<String, dynamic>>.from(snap.data?['results'] ?? []);
                              if (results.isEmpty) return const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Text('No matches found in what\'s populated so far.', style: TextStyle(fontSize: 13, color: Colors.black54)));
                              return ListView.builder(
                                shrinkWrap: true,
                                itemCount: results.length,
                                itemBuilder: (context, i) {
                                  final r = results[i];
                                  final bookName = _manifestBooks.firstWhere((b) => b['code'] == r['bookCode'], orElse: () => {'name': r['bookCode']})['name'];
                                  return ListTile(
                                    title: Text('$bookName ${r['chapter']}:${r['verse']}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                    subtitle: Text(r['text'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                                    onTap: () {
                                      Navigator.pop(sheetContext);
                                      setState(() {
                                        _selectedBookCode = r['bookCode'];
                                        _selectedBookName = bookName;
                                        _selectedChapter = r['chapter'];
                                        _loadChapter();
                                      });
                                    },
                                  );
                                },
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showBookPicker() async {
    final searchCtrl = TextEditingController();
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: AppColors.paper,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final query = searchCtrl.text.trim().toLowerCase();
          final filtered = query.isEmpty
              ? _manifestBooks
              : _manifestBooks.where((b) => (b['name'] as String).toLowerCase().contains(query)).toList();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 16, right: 16, top: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Choose a book', style: TextStyle(fontFamily: appSerif, fontSize: 17)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: searchCtrl, autofocus: true,
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search books...'),
                    onChanged: (_) => setSheetState(() {}),
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.5),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      itemBuilder: (context, i) {
                        final b = filtered[i];
                        return ListTile(
                          title: Text(b['name'] ?? ''),
                          subtitle: Text(b['testament'] == 'OT' ? 'Old Testament' : 'New Testament', style: const TextStyle(fontSize: 11)),
                          onTap: () => Navigator.pop(sheetContext, b),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (selected != null) {
      setState(() {
        _selectedBookCode = selected['code'] as String;
        _selectedBookName = selected['name'] as String;
        _selectedChapter = null;
        _chapterFuture = null;
      });
    }
  }

  Future<void> _showTranslationSearch(List<Map<String, dynamic>> translations) async {
    final searchCtrl = TextEditingController();
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.paper,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final query = searchCtrl.text.trim().toLowerCase();
          final filtered = query.isEmpty
              ? translations
              : translations.where((t) => (t['name'] as String? ?? '').toLowerCase().contains(query)).toList();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 16, right: 16, top: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Choose a translation', style: TextStyle(fontFamily: appSerif, fontSize: 17)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: searchCtrl,
                    autofocus: true,
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search translations...'),
                    onChanged: (_) => setSheetState(() {}),
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.4),
                    child: filtered.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Text('No translations match that search.', style: TextStyle(fontSize: 13, color: Colors.black54)),
                          )
                        : ListView.builder(
                            shrinkWrap: true,
                            itemCount: filtered.length,
                            itemBuilder: (context, i) {
                              final t = filtered[i];
                              return ListTile(
                                title: Text(t['name'] ?? ''),
                                subtitle: t['isPublicDomain'] == true ? const Text('Public domain', style: TextStyle(fontSize: 11, color: AppColors.sage)) : null,
                                trailing: t['id'] == _selectedTranslation ? const Icon(Icons.check, color: AppColors.brass) : null,
                                onTap: () => Navigator.pop(sheetContext, t['id'] as String),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (selected != null) setState(() { _selectedTranslation = selected; _loadChapter(); });
  }

  @override
  Widget build(BuildContext context) {
    final headerLabel = widget.label ?? 'Bible';
    final headerTitle = widget.citation ?? (_selectedBookName != null && _selectedChapter != null ? '$_selectedBookName $_selectedChapter' : 'Browse Scripture');

    return Scaffold(
      backgroundColor: AppColors.paper,
      // bottomNavigationBar - added 2026-12-13, project owner's own
      // screenshot: "Menu and icons to go to profile and messages"
      // missing here. **Corrected the same day, same project owner's
      // next screenshot**: this screen is pushed from two genuinely
      // different places, not one. Pushed from inside a bottom-nav tab
      // (Map, Readings, Browse and anything reached by drilling into
      // Browse), HomeShell's own Scaffold - which sits OUTSIDE that
      // tab's own Navigator, wrapping its whole IndexedStack - already
      // shows a real bottom nav underneath, correctly tracking whichever
      // tab is actually current; a pushed screen's own Scaffold does NOT
      // cover that (wrong assumption made in the first version of this
      // comment, corrected here). Pushed from a plain top-level page like
      // Parish/Church instead (which replace the whole HomeShell tree),
      // there is genuinely nothing underneath - that was the original
      // screenshot's real case. Showing a bar unconditionally gave every
      // normal tab-nested Bible screen (like the Readings -> Bible path
      // in that first screenshot's own follow-up) two stacked bars
      // instead of one. Now conditional on `widget.showBottomNav`, which
      // only the Parish/Church call sites set true - see the field's own
      // doc comment above.
      bottomNavigationBar: widget.showBottomNav
          ? NavigationBar(
              selectedIndex: 0,
              onDestinationSelected: (i) => context.go(['/map', '/browse', '/readings', '/hymns'][i]),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'Map'),
                NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore), label: 'Browse'),
                NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Readings'),
                NavigationDestination(icon: Icon(Icons.library_music_outlined), selectedIcon: Icon(Icons.library_music), label: 'Hymns'),
              ],
            )
          : null,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              color: AppColors.stone,
              padding: const EdgeInsets.fromLTRB(4, 12, 16, 20),
              child: Row(
                children: [
                  IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => Navigator.pop(context)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(headerLabel, style: const TextStyle(color: Colors.white70, fontSize: 11, letterSpacing: 0.4)),
                        Text(headerTitle, style: const TextStyle(fontFamily: appSerif, fontSize: 22, color: Colors.white)),
                      ],
                    ),
                  ),
                  if (_selectedBookCode != null && _selectedChapter != null && _selectedTranslation != null)
                    IconButton(
                      icon: Icon(_bookmarked ? Icons.bookmark : Icons.bookmark_border, color: Colors.white),
                      tooltip: _bookmarked ? 'Remove bookmark' : 'Bookmark this chapter',
                      onPressed: _toggleBookmark,
                    ),
                  if (_selectedTranslation != null)
                    IconButton(
                      icon: const Icon(Icons.search, color: Colors.white),
                      tooltip: 'Search scripture',
                      onPressed: _showSearch,
                    ),
                  // Forwards this screen's own showBottomNav rather than a
                  // fixed value: if the CURRENT Bible screen has no
                  // HomeShell underneath it (Parish/Church entry), the
                  // fresh one this icon pushes won't either, and needs its
                  // own bar too; if HomeShell is already there, so is the
                  // new push, same as this one.
                  QuickNavIcons(bibleShowsOwnBottomNav: widget.showBottomNav),
                  const ProfileMenuButton(embedded: true),
                ],
              ),
            ),
            if (_isBrowseMode)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
                        onPressed: _showBookPicker,
                        icon: const Icon(Icons.menu_book_outlined, size: 16),
                        label: Text(_selectedBookName ?? 'Choose a book', overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (_chapterCountForSelectedBook != null)
                      Expanded(
                        child: DropdownButton<int>(
                          value: _selectedChapter,
                          isExpanded: true,
                          hint: const Text('Ch.', style: TextStyle(fontSize: 13)),
                          items: List.generate(_chapterCountForSelectedBook!, (i) => i + 1).map((c) => DropdownMenuItem(value: c, child: Text('$c'))).toList(),
                          onChanged: (v) => setState(() { _selectedChapter = v; _loadChapter(); }),
                        ),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: _translationsFuture,
                builder: (context, snap) {
                  final translations = snap.data ?? [];
                  if (translations.isEmpty) return const SizedBox.shrink();
                  final selectedName = translations.firstWhere(
                    (t) => t['id'] == _selectedTranslation,
                    orElse: () => {'name': 'Select a translation'},
                  )['name'];
                  return InkWell(
                    onTap: () => _showTranslationSearch(translations),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(border: Border.all(color: Colors.black26), borderRadius: BorderRadius.circular(6)),
                      child: Row(
                        children: [
                          const Icon(Icons.search, size: 18, color: Colors.black45),
                          const SizedBox(width: 8),
                          Expanded(child: Text(selectedName, style: const TextStyle(fontSize: 14))),
                          const Icon(Icons.arrow_drop_down, color: Colors.black45),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Expanded(
              child: (_selectedBookCode == null || _selectedChapter == null)
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isBrowseMode
                                ? 'Choose a book and chapter above to start reading.'
                                : 'This citation couldn\'t be matched to a specific book and chapter automatically - the citation text is shown above, but the full passage isn\'t available here yet.',
                            style: const TextStyle(fontSize: 14, color: Colors.black54),
                          ),
                          if (_isBrowseMode) _ReadingHistoryBlock(
                            future: _readingHistoryFuture,
                            onTapEntry: (h) => setState(() {
                              _selectedBookCode = h['bookCode'] as String?;
                              _selectedBookName = h['bookName'] as String?;
                              _selectedChapter = h['chapter'] as int?;
                              _loadChapter();
                            }),
                            onClear: _clearReadingHistory,
                          ),
                        ],
                      ),
                    )
                  : FutureBuilder<Map<String, dynamic>?>(
                      future: _chapterFuture,
                      builder: (context, snap) {
                        if (_selectedTranslation == null || snap.connectionState != ConnectionState.done) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        final data = snap.data;
                        if (data == null) {
                          return Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              '${_selectedBookName ?? _parsed?.bookName ?? ''} chapter $_selectedChapter hasn\'t been added for this translation yet.',
                              style: const TextStyle(fontSize: 14, color: Colors.black54),
                            ),
                          );
                        }
                        final verses = Map<String, String>.from(data['verses'] ?? {});
                        final sortedKeys = verses.keys.toList()..sort((a, b) => (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0));
                        final fullText = sortedKeys.map((k) => '$k ${verses[k]}').join(' ');
                        return SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Align(alignment: Alignment.centerRight, child: ShareButton(title: headerTitle, body: fullText)),
                              const SizedBox(height: 8),
                              FutureBuilder<Map<int, Map<String, dynamic>>>(
                                future: _verseNotesFuture,
                                builder: (context, notesSnap) {
                                  final verseNotes = notesSnap.data ?? {};
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: sortedKeys.map((k) {
                                      final verseNum = int.tryParse(k) ?? 0;
                                      // Widened 2026-12-13 from a single
                                      // start/end range to every verse the
                                      // citation actually covers - project
                                      // owner's own ask, after his own
                                      // screenshot of "Numbers 24:2-7,
                                      // 15-17a" only highlighting 2-7, not
                                      // 15-17 (see ParsedCitation's own
                                      // comment in bible_citation_parser.dart).
                                      final isCitationHighlighted = _parsed?.highlightVerses.contains(verseNum) ?? false;
                                      final verseNote = verseNotes[verseNum];
                                      final personalColor = _highlightColors[verseNote?['highlightColor']];
                                      final hasNote = (verseNote?['noteText'] as String?)?.isNotEmpty == true;
                                      return InkWell(
                                        onLongPress: () => _showVerseActions(verseNum, verses[k] ?? '', verseNote),
                                        child: Container(
                                          color: personalColor ?? (isCitationHighlighted ? AppColors.brass.withValues(alpha: 0.12) : null),
                                          padding: const EdgeInsets.symmetric(vertical: 2),
                                          child: RichText(
                                            text: TextSpan(
                                              style: const TextStyle(fontSize: 17, color: Colors.black87, height: 1.6),
                                              children: [
                                                TextSpan(text: '$k ', style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.brass)),
                                                TextSpan(text: verses[k]),
                                                if (hasNote) const WidgetSpan(
                                                  alignment: PlaceholderAlignment.middle,
                                                  child: Padding(padding: EdgeInsets.only(left: 4), child: Icon(Icons.sticky_note_2, size: 14, color: AppColors.brass)),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  );
                                },
                              ),
                              _CrossReferencesBlock(bookCode: _selectedBookCode!, chapter: _selectedChapter!, manifestBooks: _manifestBooks, showBottomNav: widget.showBottomNav),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows nothing at all when no cross-references exist for this
/// chapter, rather than an empty "Related Passages" heading - most
/// chapters won't have any curated yet, and an empty section header
/// would look like a bug rather than an honest absence of content.
class _CrossReferencesBlock extends StatelessWidget {
  final String bookCode;
  final int chapter;
  final List<Map<String, dynamic>> manifestBooks;
  // Real compile error caught by the project owner's own `flutter analyze`,
  // 2026-12-14: "Undefined name 'widget'." This class is a plain
  // StatelessWidget, not part of _BibleScreenState - the showBottomNav
  // forwarding added alongside the multi-range highlighting work wrongly
  // assumed `widget` (only ever valid inside a State) was reachable here.
  // Fixed by threading the value through as a real constructor field
  // instead, same as every other field this class already takes.
  final bool showBottomNav;
  const _CrossReferencesBlock({required this.bookCode, required this.chapter, required this.manifestBooks, required this.showBottomNav});

  String _bookName(String? code) => manifestBooks.firstWhere((b) => b['code'] == code, orElse: () => {'name': code ?? ''})['name'];

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: FirestoreService().getCrossReferencesForChapter(bookCode, chapter),
      builder: (context, snap) {
        final refs = snap.data ?? [];
        if (refs.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Related Passages', style: TextStyle(fontFamily: appSerif, fontSize: 15)),
              const SizedBox(height: 6),
              ...refs.map((r) {
                final isFrom = r['direction'] == 'to';
                final otherBook = isFrom ? r['toBookCode'] : r['fromBookCode'];
                final otherChapter = isFrom ? r['toChapter'] : r['fromChapter'];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                      // Same showBottomNav forwarding as the QuickNavIcons
                      // push on the main BibleScreen header - this is the
                      // constructor field version of that, since this
                      // class has no `widget` of its own to read.
                      builder: (_) => BibleScreen(citation: '${_bookName(otherBook)} $otherChapter:1', label: 'Related Passage', showBottomNav: showBottomNav),
                    )),
                    child: Row(
                      children: [
                        const Icon(Icons.link, size: 14, color: AppColors.brass),
                        const SizedBox(width: 6),
                        Text('${_bookName(otherBook)} $otherChapter', style: const TextStyle(fontSize: 13, color: AppColors.brass, decoration: TextDecoration.underline)),
                        if (r['note'] != null) Expanded(child: Padding(padding: const EdgeInsets.only(left: 8), child: Text(r['note'], style: const TextStyle(fontSize: 12, color: Colors.black54), overflow: TextOverflow.ellipsis))),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}

/// "Continue reading" (most recent entry) + "Recently read" list, shown
/// only on the browse-mode landing area before a book/chapter is
/// picked. Shows nothing at all when there's no history yet, same
/// honest-absence pattern as [_CrossReferencesBlock] above.
class _ReadingHistoryBlock extends StatelessWidget {
  final Future<List<Map<String, dynamic>>>? future;
  final void Function(Map<String, dynamic> entry) onTapEntry;
  final Future<void> Function() onClear;
  const _ReadingHistoryBlock({required this.future, required this.onTapEntry, required this.onClear});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: future,
      builder: (context, snap) {
        final history = snap.data ?? [];
        if (history.isEmpty) return const SizedBox.shrink();
        final mostRecent = history.first;
        return Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () => onTapEntry(mostRecent),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppColors.brass.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                  child: Row(
                    children: [
                      const Icon(Icons.play_circle_outline, color: AppColors.brass),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Continue reading', style: TextStyle(fontSize: 11, color: Colors.black54)),
                            Text('${mostRecent['bookName'] ?? ''} ${mostRecent['chapter']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: AppColors.brass),
                    ],
                  ),
                ),
              ),
              if (history.length > 1) ...[
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Recently read', style: TextStyle(fontSize: 11, color: Colors.black45, fontWeight: FontWeight.w600)),
                    TextButton(onPressed: onClear, child: const Text('Clear history', style: TextStyle(fontSize: 12))),
                  ],
                ),
                ...history.skip(1).map((h) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: InkWell(
                        onTap: () => onTapEntry(h),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              const Icon(Icons.history, size: 15, color: Colors.black45),
                              const SizedBox(width: 8),
                              Text('${h['bookName'] ?? ''} ${h['chapter']}', style: const TextStyle(fontSize: 13)),
                            ],
                          ),
                        ),
                      ),
                    )),
              ] else
                Align(alignment: Alignment.centerRight, child: TextButton(onPressed: onClear, child: const Text('Clear history', style: TextStyle(fontSize: 12)))),
            ],
          ),
        );
      },
    );
  }
}