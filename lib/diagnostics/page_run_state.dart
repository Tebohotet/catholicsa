import 'package:flutter/foundation.dart';
import 'page_registry.dart';

/// One test's result inside a sweep - `pending` is true until it finishes,
/// at which point `passed`/`detail`/`elapsedMs` become meaningful.
class PageTestOutcome {
  final String pageName;
  final String testLabel;
  final bool pending;
  final bool passed;
  final String detail;
  final int elapsedMs;
  const PageTestOutcome({
    required this.pageName,
    required this.testLabel,
    this.pending = true,
    this.passed = false,
    this.detail = '',
    this.elapsedMs = 0,
  });

  PageTestOutcome finished({required bool passed, required String detail, required int elapsedMs}) => PageTestOutcome(
        pageName: pageName,
        testLabel: testLabel,
        pending: false,
        passed: passed,
        detail: detail,
        elapsedMs: elapsedMs,
      );
}

/// A snapshot of one whole "Run All" sweep - immutable, so every widget
/// reading `pageRunState.value` sees one consistent picture rather than
/// fields that could change out from under it mid-build.
class PageRunSnapshot {
  final bool running;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final List<PageTestOutcome> outcomes;
  const PageRunSnapshot({this.running = false, this.startedAt, this.finishedAt, this.outcomes = const []});

  int get total => outcomes.length;
  int get completed => outcomes.where((o) => !o.pending).length;
  int get passedCount => outcomes.where((o) => !o.pending && o.passed).length;
  int get failedCount => outcomes.where((o) => !o.pending && !o.passed).length;
  bool get hasRun => outcomes.isNotEmpty;

  List<PageTestOutcome> forPage(String pageName) => outcomes.where((o) => o.pageName == pageName).toList();
}

/// Global, app-wide "Run All" state - 2026-12-15, fixing a real, confirmed
/// bug the project owner hit directly: the Page Management screen's "Run
/// All" button used to say "Running every wired page's checks..." forever,
/// because nothing in the old code ever flipped it back - there was no
/// real completion tracking at all, so it looked (and was) permanently
/// stuck. Also answers the project owner's very next question in the same
/// message - "can I open other pages while the other is loading... run
/// these tests in the background" - by living here, outside any one
/// screen's widget tree: leaving the Page Management screen no longer
/// abandons the sweep, and coming back just re-reads wherever it got to.
///
/// Runs every wired page's checks ONE AT A TIME, not all at once - the
/// old version fired every page's tests simultaneously (dozens of real
/// Firestore/Cloud Function calls at the same moment, one of which -
/// Bible's own `searchBibleVerses` - alone took over 7 seconds), with no
/// way to tell how many had actually finished. Sequential is slower
/// end-to-end but gives an honest "X of Y done" instead of an unreadable
/// pile of simultaneous spinners, and is gentler on the database.
final ValueNotifier<PageRunSnapshot> pageRunState = ValueNotifier(const PageRunSnapshot());

bool _runInFlight = false;

Future<void> runAllPageDiagnostics() async {
  // Already running (from this screen or one left running elsewhere) -
  // don't start a second, overlapping sweep on top of it.
  if (_runInFlight) return;
  _runInFlight = true;

  final wired = appPages.where((p) => p.diagnostics != null).toList();
  final outcomes = <PageTestOutcome>[];
  for (final page in wired) {
    for (final tc in page.diagnostics!()) {
      outcomes.add(PageTestOutcome(pageName: page.name, testLabel: tc.label));
    }
  }
  final startedAt = DateTime.now();
  pageRunState.value = PageRunSnapshot(running: true, startedAt: startedAt, outcomes: List.of(outcomes));

  var i = 0;
  for (final page in wired) {
    for (final tc in page.diagnostics!()) {
      final sw = Stopwatch()..start();
      try {
        final data = await tc.run().timeout(
          const Duration(seconds: 15),
          onTimeout: () => throw Exception('No response after 15s - this is very likely the actual problem.'),
        );
        outcomes[i] = outcomes[i].finished(passed: true, detail: data?.toString() ?? '(no data)', elapsedMs: sw.elapsedMilliseconds);
      } catch (e) {
        outcomes[i] = outcomes[i].finished(passed: false, detail: e.toString(), elapsedMs: sw.elapsedMilliseconds);
      }
      pageRunState.value = PageRunSnapshot(running: true, startedAt: startedAt, outcomes: List.of(outcomes));
      i++;
    }
  }
  pageRunState.value = PageRunSnapshot(running: false, startedAt: startedAt, finishedAt: DateTime.now(), outcomes: List.of(outcomes));
  _runInFlight = false;
}

/// Plain-text report of the last/current sweep - the project owner's own
/// ask: "an export for the testers to send to developers." Deliberately
/// plain text, not JSON/CSV - this is meant to be pasted straight into a
/// WhatsApp message or an email to a developer, the same spirit as the
/// Logs page's own existing "Copy all to clipboard" feature.
String formatPageRunReport(PageRunSnapshot snap) {
  final buf = StringBuffer();
  buf.writeln('CatholicSA - Page diagnostics report');
  if (snap.startedAt != null) buf.writeln('Started: ${snap.startedAt}');
  if (snap.finishedAt != null) {
    final secs = snap.finishedAt!.difference(snap.startedAt!).inSeconds;
    buf.writeln('Finished: ${snap.finishedAt} (${secs}s)');
  } else if (snap.running) {
    buf.writeln('Still running - ${snap.completed} of ${snap.total} done so far.');
  }
  buf.writeln('${snap.passedCount} passed, ${snap.failedCount} failed, out of ${snap.total}.');
  buf.writeln('');
  String? currentPage;
  for (final o in snap.outcomes) {
    if (o.pageName != currentPage) {
      currentPage = o.pageName;
      buf.writeln('-- $currentPage --');
    }
    final status = o.pending ? 'PENDING' : (o.passed ? 'OK' : 'FAILED');
    buf.writeln('  [$status] ${o.testLabel}${o.pending ? '' : ' (${o.elapsedMs}ms)'}');
    if (!o.pending && !o.passed) buf.writeln('    ${o.detail}');
  }
  return buf.toString();
}
