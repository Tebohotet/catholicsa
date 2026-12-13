/// Parses the numeric "verse groups" portion of a citation already known
/// to be within a SINGLE chapter (everything after the "chapter:" prefix,
/// e.g. "2-7, 15-17a" or "1 and 9, 10-11, 12-13ab") into a flat list of
/// individual verse numbers, in citation order (not deduplicated or
/// sorted - nothing here needs either, and sorting would lose the
/// original order if a future caller ever wanted it).
///
/// Shared by [BibleCitationParser.parse] (below, for highlighting a full
/// chapter's worth of verses) and readings_screen.dart's own inline-
/// scripture preview, which used to carry an independent copy of this
/// exact logic. Consolidated here 2026-12-13 after the same two gaps -
/// the comma-only split missing the word "and" ("1 and 9"), and a
/// trailing-letter regex that only allowed ONE letter, missing Vulgate-
/// style multi-letter sub-verse markers ("12-13ab", "18bcde") - were
/// found and fixed independently in two different places this same week
/// (readings_screen.dart's Psalm 145 fix, then this file's own Isaiah 45
/// fix), which is exactly the kind of drift a single shared function
/// prevents going forward.
List<int> parseVerseGroups(String versesText) {
  final verseNumbers = <int>[];
  for (final raw in versesText.split(',')) {
    for (final part in raw.split(RegExp(r'\s+and\s+', caseSensitive: false))) {
      final seg = part.trim();
      if (seg.isEmpty) continue;
      final rangeMatch = RegExp(r'^(\d+)[a-zA-Z]*\s*[-—–]\s*(\d+)[a-zA-Z]*$').firstMatch(seg);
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
  return verseNumbers;
}

/// Parses a reading citation like "Genesis 1:1-5" or "1 Corinthians 9:16-19,
/// 22-23" into a book code, chapter, and every verse the citation actually
/// covers within that chapter. Book/chapter navigation is reliable; a
/// genuinely cross-chapter citation ("Isaiah 52:13-53:12") is still not
/// supported here at all (never was) - readings_screen.dart's own inline-
/// preview parser is the one place in this app that handles that shape.
class ParsedCitation {
  final String bookCode;
  final String bookName;
  final int chapter;
  // Every verse number the citation covers within [chapter], in citation
  // order - e.g. "2-7, 15-17a" on Numbers 24 produces
  // [2, 3, 4, 5, 6, 7, 15, 16, 17]. Widened 2026-12-13 from a single
  // startVerse/endVerse pair (which only ever covered the FIRST
  // comma-separated group) - project owner's own screenshot, "Numbers
  // 24:2-7, 15-17a" opened to its full chapter only highlighted 2-7, not
  // 15-17 - after he confirmed he wanted the fuller fix built rather than
  // left as the documented, deliberate simplification it had been.
  final List<int> highlightVerses;
  const ParsedCitation({required this.bookCode, required this.bookName, required this.chapter, this.highlightVerses = const []});
}

class BibleCitationParser {
  /// Loaded once from the manifest and reused - matching by name is
  /// cheap, but no need to redo it per citation.
  static List<Map<String, dynamic>>? _books;

  static bool get booksLoaded => _books != null;

  static void loadBooks(List<Map<String, dynamic>> books) {
    _books = books;
  }

  /// Alternate spellings a citation might actually use instead of the
  /// manifest's plain English names - confirmed real from an actual
  /// reading in this app ("Lucam 24:1-12", the Latin accusative form of
  /// Luke). Covers the other Gospels and a few other commonly-seen
  /// alternate forms for the same reason; genuinely new names for a
  /// book already in the manifest, not new books.
  static const Map<String, String> _nameAliases = {
    'lucam': 'luke',
    'lucas': 'luke',
    'marcum': 'mark',
    'marcus': 'mark',
    'matthaeum': 'matthew',
    'matthaeus': 'matthew',
    'ioannem': 'john',
    'joannem': 'john',
    'ioannes': 'john',
    'joannes': 'john',
    'psalmo': 'psalms',
    'psalmus': 'psalms',
    'psalmi': 'psalms',
  };

  static ParsedCitation? parse(String rawCitation) {
    final books = _books;
    if (books == null) return null;

    // A citation field can genuinely hold more than one alternate
    // reading joined with "|" (confirmed from real data - the Easter
    // Vigil allows an optional alternate psalm, and both ended up
    // stored together in the same field). Only the first is used as
    // the anchor for inline scripture and navigation - showing all of
    // them would need the vigilReadings structure, not a single
    // citation string.
    final citation = rawCitation.split('|').first.trim();

    // "Genesis 1:1-5" -> book name group, chapter group, everything else
    // (the full verses text, handed to parseVerseGroups below - used to
    // stop at the FIRST verse number only, which is why this parser only
    // ever highlighted one verse or one range before 2026-12-13).
    final match = RegExp(r'^(.+?)\s+(\d+):(.+)$').firstMatch(citation);
    if (match == null) return null;

    var rawName = match.group(1)!.trim().toLowerCase();
    rawName = _nameAliases[rawName] ?? rawName;
    final chapter = int.tryParse(match.group(2)!);
    if (chapter == null) return null;

    // Only the first semicolon-separated group is used, same long-
    // standing single-chapter scope as before - a genuinely cross-
    // chapter citation was never supported here and still isn't.
    final versesText = match.group(3)!.split(';').first.trim();
    final highlightVerses = parseVerseGroups(versesText);

    Map<String, dynamic>? book;
    for (final b in books) {
      final name = (b['name'] as String).toLowerCase();
      if (name == rawName || rawName.startsWith(name) || name.startsWith(rawName)) {
        book = b;
        break;
      }
    }
    if (book == null) return null;

    return ParsedCitation(
      bookCode: book['code'] as String,
      bookName: book['name'] as String,
      chapter: chapter,
      highlightVerses: highlightVerses,
    );
  }
}
