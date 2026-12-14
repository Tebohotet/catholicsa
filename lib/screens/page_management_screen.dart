import 'package:flutter/material.dart';
import '../diagnostics/page_registry.dart';
import '../providers/page_diagnostics_provider.dart';
import '../theme/app_theme.dart';

/// "Page management, app navigation routes... with this, I can just run
/// them all to see what page is failing" - the project owner's own words,
/// 2026-12-14. Reads the single catalog in lib/diagnostics/page_registry.dart
/// (the same list that already feeds Map/Browse/Readings/Hymns/Bible's own
/// registerPageDiagnostics calls) and shows, for every real screen in the
/// app, in one place:
///   - whether it has a real URL today (the "every page have its own link"
///     gap - shown honestly as "No link yet" rather than hidden)
///   - whether it has real, page-specific diagnostics wired up yet, or is
///     still one of the pages Our Item Page falls back to its generic
///     checks for
///   - a "Run All" sweep that runs every wired page's checks at once and
///     shows a pass/fail per page, without needing to visit each page
///     first to see its own diagnostics.
///
/// Dev-only, reached the same way Our Item Page already is - see
/// developer_debug_overlay.dart.
class PageManagementScreen extends StatefulWidget {
  const PageManagementScreen({super.key});

  @override
  State<PageManagementScreen> createState() => _PageManagementScreenState();
}

class _PageManagementScreenState extends State<PageManagementScreen> {
  bool _running = false;

  @override
  Widget build(BuildContext context) {
    final wiredCount = appPages.where((p) => p.diagnostics != null).length;
    final routedCount = appPages.where((p) => p.route != null).length;

    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(
        backgroundColor: AppColors.stone,
        foregroundColor: Colors.white,
        title: const Text('Page Management'),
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
              'generic checks on Our Item Page).',
              style: const TextStyle(fontSize: 12, color: Colors.black87),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _running ? null : () => setState(() => _running = true),
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.sage, foregroundColor: Colors.white),
                icon: Icon(_running ? Icons.hourglass_top : Icons.play_arrow),
                label: Text(_running ? 'Running every wired page\'s checks...' : 'Run all ($wiredCount pages)'),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
              itemCount: appPages.length,
              itemBuilder: (context, i) => _PageEntryTile(entry: appPages[i], running: _running),
            ),
          ),
        ],
      ),
    );
  }
}

class _PageEntryTile extends StatelessWidget {
  final PageRegistryEntry entry;
  final bool running;
  const _PageEntryTile({required this.entry, required this.running});

  @override
  Widget build(BuildContext context) {
    final hasDiagnostics = entry.diagnostics != null;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: AppColors.paperDark,
      elevation: 0,
      child: ExpansionTile(
        initiallyExpanded: running && hasDiagnostics,
        title: Text(entry.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        subtitle: Text(
          '${entry.route ?? 'No link yet'} · ${entry.sourceFile}',
          style: const TextStyle(fontSize: 11, color: Colors.black54),
        ),
        trailing: Icon(
          hasDiagnostics ? Icons.fact_check_outlined : Icons.help_outline,
          color: hasDiagnostics ? AppColors.sage : Colors.black38,
          size: 18,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: hasDiagnostics
                ? (running
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: entry.diagnostics!().map((tc) => _TestResultRow(testCase: tc)).toList(),
                      )
                    : const Text(
                        'Press "Run all" above to run this page\'s checks.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ))
                : const Text(
                    'No page-specific diagnostics wired up yet for this page - see lib/diagnostics/page_registry.dart.',
                    style: TextStyle(fontSize: 12, color: Colors.black54, fontStyle: FontStyle.italic),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Same shape as Our Item Page's own per-check tile (that one's private
/// to our_item_page.dart, so this is a deliberate, small, independent
/// copy rather than a shared export) - both read the exact same TestCase
/// type from page_diagnostics_provider.dart, so they can never disagree
/// about what a pass or a fail means, only how it's laid out.
class _TestResultRow extends StatefulWidget {
  final TestCase testCase;
  const _TestResultRow({required this.testCase});

  @override
  State<_TestResultRow> createState() => _TestResultRowState();
}

class _TestResultRowState extends State<_TestResultRow> {
  late Future<dynamic> _future;
  final _stopwatch = Stopwatch();

  @override
  void initState() {
    super.initState();
    _stopwatch.start();
    _future = widget.testCase.run().timeout(
      const Duration(seconds: 15),
      onTimeout: () => throw Exception('No response after 15s - this is very likely the actual problem.'),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: FutureBuilder<dynamic>(
        future: _future,
        builder: (context, snap) {
          _stopwatch.stop();
          final elapsed = _stopwatch.elapsedMilliseconds;
          Widget statusIcon;
          String statusText;
          Color statusColor;

          if (snap.connectionState != ConnectionState.done) {
            statusIcon = const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2));
            statusText = 'Pending...';
            statusColor = Colors.black54;
            _stopwatch.start();
          } else if (snap.hasError) {
            statusIcon = const Icon(Icons.error, color: Colors.redAccent, size: 16);
            statusText = 'FAILED after ${elapsed}ms: ${snap.error}';
            statusColor = Colors.redAccent;
          } else {
            statusIcon = const Icon(Icons.check_circle, color: AppColors.sage, size: 16);
            statusText = 'OK after ${elapsed}ms';
            statusColor = AppColors.sage;
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              statusIcon,
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.testCase.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                    Text(statusText, style: TextStyle(fontSize: 11, color: statusColor)),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
