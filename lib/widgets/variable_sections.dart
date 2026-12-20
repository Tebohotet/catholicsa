import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// One row's worth of "is there actually anything here" plus the already-
/// built widget to show if so. The Future passed as [isEmptyFuture] and
/// the one backing [content] (e.g. a SummarySection's own `future:` prop)
/// must be the exact same Future *instance* for the same logical section,
/// not two separate calls to the same service method - a Future can be
/// listened to more than once without re-running the query (`.then()`
/// just chains another listener onto it), but calling the service method
/// a second time would genuinely fetch the data twice.
class VariableSection {
  final String title;
  final Future<bool> isEmptyFuture;
  final Widget content;
  final Widget? trailing;
  const VariableSection({required this.title, required this.isEmptyFuture, required this.content, this.trailing});
}

/// 2026-12-20, project owner's own ask (item 10 of the big list): "Can we
/// hide all the empty items, the numbering will be automated... if the
/// item is null, hide it, show only what the user need to see, not empty
/// headings?" Used for a page's own run of OPTIONAL sections (Notices/
/// Prayers/Courses/Gallery/Marketplace on ParishDetailScreen, so far) -
/// the sections that always have something (like a parish's own list of
/// Churches) stay as plain, hand-numbered SectionLabels, untouched; only
/// the ones that can genuinely come back empty depending on what a
/// parish/church has actually added go through this widget instead.
///
/// Waits for every section's own emptiness check together (`Future.wait`),
/// not one at a time, specifically so the numeral assigned to each
/// VISIBLE section is correct from the very first frame it appears -
/// numbering them one at a time as each future happened to resolve would
/// flash a wrong/changing numeral while a slower one was still loading.
class VariableSections extends StatelessWidget {
  final List<VariableSection> sections;
  // The roman-numeral number the first VISIBLE section here should get -
  // pass whatever number comes after this page's own last fixed,
  // always-shown SectionLabel (e.g. 3 if "I" and "II" are fixed sections
  // directly above this widget).
  final int startNumeral;
  const VariableSections({super.key, required this.sections, required this.startNumeral});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<bool>>(
      future: Future.wait(sections.map((s) => s.isEmptyFuture)),
      builder: (context, snap) {
        if (snap.hasError) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('Could not load this: ${snap.error}', style: const TextStyle(fontSize: 12, color: Colors.redAccent)),
          );
        }
        if (!snap.hasData) {
          return const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: LinearProgressIndicator());
        }
        final isEmptyList = snap.data!;
        final children = <Widget>[];
        var numeral = startNumeral;
        var first = true;
        for (var i = 0; i < sections.length; i++) {
          if (isEmptyList[i]) continue;
          if (!first) children.add(const SizedBox(height: 28));
          first = false;
          children.add(SectionLabel(numeral: _toRoman(numeral), title: sections[i].title, trailing: sections[i].trailing));
          children.add(sections[i].content);
          numeral++;
        }
        if (children.isEmpty) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
      },
    );
  }
}

String _toRoman(int n) {
  const values = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
  const numerals = ['M', 'CM', 'D', 'CD', 'C', 'XC', 'L', 'XL', 'X', 'IX', 'V', 'IV', 'I'];
  final buffer = StringBuffer();
  var remaining = n;
  for (var i = 0; i < values.length; i++) {
    while (remaining >= values[i]) {
      buffer.write(numerals[i]);
      remaining -= values[i];
    }
  }
  return buffer.toString();
}
