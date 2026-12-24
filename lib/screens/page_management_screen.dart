import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:go_router/go_router.dart';
import '../diagnostics/page_registry.dart';
import '../diagnostics/page_run_state.dart';
import '../theme/app_theme.dart';
import '../widgets/share_button.dart';

// Round 10, project owner's own asks: "please add that filter select
// thing, so that I can copy and paste pages to fix" and "something I can
// export so that I can share with you, in an excel grid thing." Deliberately
// kept to plain-text Clipboard (same approach already proven on the Logs
// screen for "I can not copy and paste" - see logs_section.dart's own
// _formatLog/_copyAll) rather than a real file download - this app also
// ships a Windows desktop build (see hymns_admin_section.dart's own
// kIsWeb check), so a web-only dart:html download would break that build;
// Clipboard works identically everywhere Flutter runs. A CSV string
// pasted into a blank Excel or Google Sheets cell splits into columns on
// its own - no real spreadsheet file needs to be generated here for that
// to work.
String _csvField(String s) {
  if (s.contains(',') || s.contains('"') || s.contains('\n')) {
    return '"${s.replaceAll('"', '""')}"';
  }
  return s;
}

String pagesToCsv(List<PageRegistryEntry> pages) {
  const header = [
    'Name', 'Route/URL', 'No route reason', 'Source file', 'Diagnostics wired',
    'Nav / centered', 'Description', 'Menu fixed on top', 'Access roles',
  ];
  final rows = <List<String>>[header];
  for (final p in pages) {
    rows.add([
      p.name,
      p.route ?? '',
      p.noRouteReason ?? '',
      p.sourceFile,
      p.diagnostics != null ? 'Yes' : 'No',
      p.navBasics ?? 'Not yet audited',
      p.hasDescription ?? 'Not yet audited',
      p.menuFixed ?? 'Not yet audited',
      p.accessRoles ?? 'Not yet audited',
    ]);
  }
  return rows.map((r) => r.map(_csvField).join(',')).join('\n');
}

String _formatPageForCopy(PageRegistryEntry p) {
  final buf = StringBuffer()
    ..writeln(p.name)
    ..writeln('URL: ${p.route ?? 'No link yet'}${p.noRouteReason != null ? ' (${p.noRouteReason})' : ''}')
    ..writeln('Source: ${p.sourceFile}')
    ..writeln('Nav / centered: ${p.navBasics ?? 'Not yet audited'}')
    ..writeln('Description: ${p.hasDescription ?? 'Not yet audited'}')
    ..writeln('Menu fixed on top: ${p.menuFixed ?? 'Not yet audited'}')
    ..writeln('Access roles: ${p.accessRoles ?? 'Not yet audited'}');
  return buf.toString();
}

enum _SortMode { catalogOrder, name, wiredFirst, linkedFirst }

/// "Page management, app navigation routes... with this, I can just run
/// them all to see what page is failing" - the project owner's own words,
/// 2026-12-14. Reads the single catalog in lib/diagnostics/page_registry.dart
/// and shows, for every real screen in the app, in one place: whether it
/// has a real URL today, whether it has page-specific diagnostics wired
/// up, and (via "Run all") a live, pass/fail sweep of every wired page.
///
/// 2026-12-15: rebuilt the run/results side of this screen entirely after
/// the project owner reported it genuinely stuck for an hour. Real,
/// confirmed cause: the old "Run all" button had no way to ever know a
/// sweep had finished - nothing in the old code ever set it back from
/// "Running...". Fixed by moving the whole run to a global, app-wide
/// state (`page_run_state.dart`) that tracks real per-test completion,
/// runs sequentially with live progress instead of firing every page's
/// checks simultaneously, and keeps going (and is still watchable from
/// here) even if this screen is closed and reopened - also directly
/// answering the project owner's next question in the same message,
/// "can I open other pages while the other is loading."
///
/// 2026-12-17: added the "why" half of the project owner's own ask -
/// "my navigation routes, I need to see if the app is universal, what
/// is missing and why." Expanding a page with no real URL today now
/// shows the actual, specific reason (from `PageRegistryEntry.
/// noRouteReason` in page_registry.dart), confirmed by reading that
/// screen's own constructor rather than guessed - not just the bare
/// "No link yet" the subtitle already showed.
class PageManagementScreen extends StatefulWidget {
  const PageManagementScreen({super.key});

  @override
  State<PageManagementScreen> createState() => _PageManagementScreenState();
}

class _PageManagementScreenState extends State<PageManagementScreen> {
  _SortMode _sort = _SortMode.catalogOrder;
  Timer? _ticker;
  // Round 10, project owner's own ask: "please add that filter select
  // thing, so that I can copy and paste pages to fix" - keyed by name
  // since PageRegistryEntry has no separate id.
  final Set<String> _selected = {};

  void _toggleSelected(String name, bool? value) {
    setState(() {
      if (value ?? false) {
        _selected.add(name);
      } else {
        _selected.remove(name);
      }
    });
  }

  Future<void> _copySelected() async {
    final pages = appPages.where((p) => _selected.contains(p.name)).toList();
    final text = pages.map(_formatPageForCopy).join('\n${'-' * 40}\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Copied ${pages.length} page${pages.length == 1 ? '' : 's'} to the clipboard.')),
      );
    }
  }

  Future<void> _exportAllAsCsv() async {
    await Clipboard.setData(ClipboardData(text: pagesToCsv(appPages)));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Copied all pages as CSV - paste into a blank Excel or Google Sheets cell and it\'ll split into columns.')),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    // Purely cosmetic - forces a rebuild once a second while a sweep is
    // running, so the elapsed-time text keeps moving even between two
    // test completions (one single check, searchBibleVerses, has been
    // seen taking 7+ seconds on its own).
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && pageRunState.value.running) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  List<PageRegistryEntry> _sorted() {
    final list = List.of(appPages);
    switch (_sort) {
      case _SortMode.catalogOrder:
        break;
      case _SortMode.name:
        list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        break;
      case _SortMode.wiredFirst:
        list.sort((a, b) => (b.diagnostics != null ? 1 : 0).compareTo(a.diagnostics != null ? 1 : 0));
        break;
      case _SortMode.linkedFirst:
        list.sort((a, b) => (b.route != null ? 1 : 0).compareTo(a.route != null ? 1 : 0));
        break;
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final wiredCount = appPages.where((p) => p.diagnostics != null).length;
    final routedCount = appPages.where((p) => p.route != null).length;
    // 2026-12-20, project owner's own ask - "add a basics label." Counted
    // separately from wiredCount/routedCount above since this audit is
    // newer and far less complete - honest about that in the banner text
    // below rather than implying every page has been checked.
    final navAuditedCount = appPages.where((p) => p.navBasics != null).length;
    final accessAuditedCount = appPages.where((p) => p.accessRoles != null).length;
    final flaggedCount = appPages.where((p) => p.accessRoles?.startsWith('**') ?? false).length;
    // Round 10, project owner's own ask: "Description and URL please,
    // Menu fixed on top on every page, please add that to be check on
    // page Management." Same honest "not yet audited" counting as the
    // two fields above - most pages genuinely haven't been checked for
    // these two yet.
    final descriptionAuditedCount = appPages.where((p) => p.hasDescription != null).length;
    final menuFixedAuditedCount = appPages.where((p) => p.menuFixed != null).length;

    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(
        backgroundColor: AppColors.stone,
        foregroundColor: Colors.white,
        title: const Text('Page Management'),
        actions: [
          // Round 10, project owner's own ask: "something I can export so
          // that I can share with you, in an excel grid thing." See this
          // file's own top comment for why this is Clipboard+CSV rather
          // than a real file download.
          IconButton(
            tooltip: 'Copy all pages as CSV (paste into Excel/Sheets)',
            icon: const Icon(Icons.table_chart_outlined),
            onPressed: _exportAllAsCsv,
          ),
          PopupMenuButton<_SortMode>(
            tooltip: 'Order',
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (context) => const [
              PopupMenuItem(value: _SortMode.catalogOrder, child: Text('App order (default)')),
              PopupMenuItem(value: _SortMode.name, child: Text('Name, A-Z')),
              PopupMenuItem(value: _SortMode.wiredFirst, child: Text('Checks wired up first')),
              PopupMenuItem(value: _SortMode.linkedFirst, child: Text('Has a link first')),
            ],
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            color: Colors.amber.shade50,
            padding: const EdgeInsets.all(12),
            child: Text(
              '${appPages.length} real pages catalogued · $routedCount have a real URL today · '
              '$wiredCount have page-specific diagnostics wired up (everything else falls back to the '
              'generic checks on Our Item Page). Open any page below with no link to see why.\n'
              'Basics audit (new, ongoing): $navAuditedCount/${appPages.length} have their nav/centering '
              'checked, $descriptionAuditedCount/${appPages.length} have their description checked, '
              '$menuFixedAuditedCount/${appPages.length} have their "menu fixed on top" checked, '
              '$accessAuditedCount/${appPages.length} have their access roles confirmed'
              '${flaggedCount > 0 ? " - $flaggedCount flagged for a real gap" : ""}. Tick pages to copy a '
              'worklist, or use the grid icon above to copy everything as CSV. Expand any page below to see '
              'what\'s been found so far; "Not yet audited" means genuinely not checked yet, not "fine."',
              style: const TextStyle(fontSize: 12, color: Colors.black87),
            ),
          ),
          ValueListenableBuilder<PageRunSnapshot>(
            valueListenable: pageRunState,
            builder: (context, snap, _) => _RunControls(snapshot: snap, wiredCount: wiredCount),
          ),
          // Round 10, project owner's own ask: "please add that filter
          // select thing, so that I can copy and paste pages to fix" -
          // only shown once at least one page is ticked, so it doesn't
          // clutter the screen the rest of the time.
          if (_selected.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                children: [
                  Text('${_selected.length} selected', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
                    onPressed: _copySelected,
                    icon: const Icon(Icons.copy_all_outlined, size: 16),
                    label: const Text('Copy Selected'),
                  ),
                  const SizedBox(width: 10),
                  TextButton(onPressed: () => setState(() => _selected.clear()), child: const Text('Clear')),
                ],
              ),
            ),
          Expanded(
            child: ValueListenableBuilder<PageRunSnapshot>(
              valueListenable: pageRunState,
              builder: (context, snap, _) {
                final entries = _sorted();
                return CenteredContent(
                  child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                  itemCount: entries.length,
                  itemBuilder: (context, i) => _PageEntryTile(
                    entry: entries[i],
                    snapshot: snap,
                    selected: _selected.contains(entries[i].name),
                    onSelectedChanged: (v) => _toggleSelected(entries[i].name, v),
                  ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _RunControls extends StatelessWidget {
  final PageRunSnapshot snapshot;
  final int wiredCount;
  const _RunControls({required this.snapshot, required this.wiredCount});

  @override
  Widget build(BuildContext context) {
    final elapsedSecs = snapshot.startedAt == null
        ? 0
        : (snapshot.finishedAt ?? DateTime.now()).difference(snapshot.startedAt!).inSeconds;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: snapshot.running ? null : runAllPageDiagnostics,
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.sage, foregroundColor: Colors.white),
                  icon: Icon(snapshot.running ? Icons.hourglass_top : Icons.play_arrow),
                  label: Text(snapshot.running
                      ? 'Running ${snapshot.completed} of ${snapshot.total}... (${elapsedSecs}s)'
                      : 'Run all ($wiredCount pages)'),
                ),
              ),
              if (snapshot.hasRun) ...[
                const SizedBox(width: 8),
                ShareButton(
                  title: 'CatholicSA page diagnostics report',
                  body: formatPageRunReport(snapshot),
                  iconColor: AppColors.stone,
                ),
              ],
            ],
          ),
          if (snapshot.hasRun) ...[
            const SizedBox(height: 10),
            // A simple pass/fail/pending proportion bar - "graphs to check
            // which ones failed," kept deliberately lightweight (no
            // charting library) since this is a utility screen, not a
            // designed dashboard.
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 10,
                child: Row(
                  children: [
                    if (snapshot.passedCount > 0) Expanded(flex: snapshot.passedCount, child: Container(color: AppColors.sage)),
                    if (snapshot.failedCount > 0) Expanded(flex: snapshot.failedCount, child: Container(color: Colors.redAccent)),
                    if (snapshot.total - snapshot.completed > 0)
                      Expanded(flex: snapshot.total - snapshot.completed, child: Container(color: Colors.black12)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              snapshot.running
                  ? '${snapshot.passedCount} passed, ${snapshot.failedCount} failed so far, ${snapshot.total - snapshot.completed} still to go.'
                  : 'Done in ${elapsedSecs}s - ${snapshot.passedCount} passed, ${snapshot.failedCount} failed, out of ${snapshot.total}.',
              style: const TextStyle(fontSize: 12, color: Colors.black87, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _PageEntryTile extends StatelessWidget {
  final PageRegistryEntry entry;
  final PageRunSnapshot snapshot;
  final bool selected;
  final ValueChanged<bool?> onSelectedChanged;
  const _PageEntryTile({required this.entry, required this.snapshot, required this.selected, required this.onSelectedChanged});

  // A route with a `:something` segment needs a real id this screen has
  // no way to know (which church, which parish) - shown honestly instead
  // of guessed at or silently broken.
  bool get _isOpenable => entry.route != null && !entry.route!.contains(':');

  @override
  Widget build(BuildContext context) {
    final hasDiagnostics = entry.diagnostics != null;
    final results = hasDiagnostics ? snapshot.forPage(entry.name) : const <PageTestOutcome>[];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: AppColors.paperDark,
      elevation: 0,
      child: ExpansionTile(
        // Round 10, project owner's own ask: "please add that filter
        // select thing, so that I can copy and paste pages to fix."
        leading: Checkbox(value: selected, onChanged: onSelectedChanged),
        title: Text(entry.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        subtitle: Text(
          '${entry.route ?? 'No link yet'} · ${entry.sourceFile}',
          style: const TextStyle(fontSize: 11, color: Colors.black54),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isOpenable)
              IconButton(
                tooltip: 'Open this page',
                icon: const Icon(Icons.open_in_new, size: 18, color: AppColors.stone),
                onPressed: () => context.go(entry.route!),
              ),
            Icon(
              hasDiagnostics ? Icons.fact_check_outlined : Icons.help_outline,
              color: hasDiagnostics ? AppColors.sage : Colors.black38,
              size: 18,
            ),
          ],
        ),
        children: [
          // 2026-12-20, project owner's own ask - "add a basics label, I
          // want to see if every page has the basics, nav on center, URL,
          // Access Roles." URL is already shown in the subtitle above;
          // this adds the other two, honestly - null means genuinely not
          // yet audited, shown as such rather than hidden or guessed at.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.black12)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Basics', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black87)),
                  const SizedBox(height: 6),
                  _BasicsRow(label: 'Nav / centered', value: entry.navBasics),
                  const SizedBox(height: 4),
                  // URL itself is already shown in the subtitle above -
                  // this line is just the plain yes/no the project owner
                  // asked for ("Description and URL please"), so it's
                  // visible at a glance without reading the subtitle.
                  _BasicsRow(
                    label: 'Real URL',
                    value: entry.route != null
                        ? 'Yes - ${entry.route}'
                        : '** No real URL yet${entry.noRouteReason != null ? ' - ${entry.noRouteReason}' : ''}',
                  ),
                  const SizedBox(height: 4),
                  _BasicsRow(label: 'Description', value: entry.hasDescription),
                  const SizedBox(height: 4),
                  _BasicsRow(label: 'Menu fixed on top', value: entry.menuFixed),
                  const SizedBox(height: 4),
                  _BasicsRow(label: 'Access roles', value: entry.accessRoles),
                ],
              ),
            ),
          ),
          // 2026-12-17, project owner's own ask - "what is missing and
          // why." Shown second, above the diagnostics area below, since a
          // page with no real URL today is the bigger gap of the two.
          if (entry.route == null && entry.noRouteReason != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.amber.shade50, borderRadius: BorderRadius.circular(6)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('No real URL today - why:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black87)),
                    const SizedBox(height: 4),
                    Text(entry.noRouteReason!, style: const TextStyle(fontSize: 12, color: Colors.black87)),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: !hasDiagnostics
                ? const Text(
                    'No page-specific diagnostics wired up yet for this page - see lib/diagnostics/page_registry.dart.',
                    style: TextStyle(fontSize: 12, color: Colors.black54, fontStyle: FontStyle.italic),
                  )
                : results.isEmpty
                    ? const Text(
                        'Not run yet - press "Run all" above.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: results.map((o) => _OutcomeRow(outcome: o)).toList(),
                      ),
          ),
        ],
      ),
    );
  }
}

class _BasicsRow extends StatelessWidget {
  final String label;
  final String? value;
  const _BasicsRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final flagged = value?.startsWith('**') ?? false;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          value == null ? Icons.help_outline : (flagged ? Icons.warning_amber : Icons.check_circle_outline),
          size: 14,
          color: value == null ? Colors.black38 : (flagged ? Colors.redAccent : AppColors.sage),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: const TextStyle(fontSize: 12, color: Colors.black87),
              children: [
                TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w600)),
                TextSpan(
                  text: value ?? 'Not yet audited.',
                  style: TextStyle(
                    fontStyle: value == null ? FontStyle.italic : FontStyle.normal,
                    color: value == null ? Colors.black45 : (flagged ? Colors.redAccent : Colors.black87),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _OutcomeRow extends StatelessWidget {
  final PageTestOutcome outcome;
  const _OutcomeRow({required this.outcome});

  @override
  Widget build(BuildContext context) {
    Widget statusIcon;
    String statusText;
    Color statusColor;
    if (outcome.pending) {
      statusIcon = const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2));
      statusText = 'Pending...';
      statusColor = Colors.black54;
    } else if (!outcome.passed) {
      statusIcon = const Icon(Icons.error, color: Colors.redAccent, size: 16);
      statusText = 'FAILED after ${outcome.elapsedMs}ms: ${outcome.detail}';
      statusColor = Colors.redAccent;
    } else {
      statusIcon = const Icon(Icons.check_circle, color: AppColors.sage, size: 16);
      statusText = 'OK after ${outcome.elapsedMs}ms';
      statusColor = AppColors.sage;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          statusIcon,
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(outcome.testLabel, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                Text(statusText, style: TextStyle(fontSize: 11, color: statusColor)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
