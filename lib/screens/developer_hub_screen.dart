import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../services/dev_log_service.dart';
import '../theme/app_theme.dart';
import '../providers/page_help_menu.dart';
import '../widgets/app_page_header.dart';

/// The project owner's own ask, 2026-12-22, verbatim: "I want to view the
/// Current on app as a developer, to see the progress... what we did, for
/// how longs, what is still need to be done... take notes there so that
/// when we code somethings I am clue up on what is more priority, and flag
/// that too, something like clickup, but for the app."
///
/// Three things on one screen: the real progress log (devlog.json, via
/// DevLogService), live status read straight from GitHub (which build is
/// actually live vs staging, and any PR open right now - including the
/// daily automated bot's own, flagged if it says it's stuck), and a place
/// to leave yourself a note or priority flag on any entry.
class DeveloperHubScreen extends StatefulWidget {
  const DeveloperHubScreen({super.key});

  @override
  State<DeveloperHubScreen> createState() => _DeveloperHubScreenState();
}

class _DeveloperHubScreenState extends State<DeveloperHubScreen> {
  List<Map<String, dynamic>> _entries = [];
  Map<String, Map<String, dynamic>> _notes = {};
  bool _loadingLog = true;

  Map<String, dynamic>? _liveStatus;
  bool _loadingLive = true;
  String? _liveError;

  @override
  void initState() {
    super.initState();
    _loadLog();
    _refreshLive();
  }

  Future<void> _loadLog() async {
    final entries = await DevLogService.getEntries();
    final notes = await DevLogService.getNotes();
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _notes = notes;
      _loadingLog = false;
    });
  }

  Future<void> _refreshLive() async {
    setState(() {
      _loadingLive = true;
      _liveError = null;
    });
    try {
      final status = await DevLogService.getLiveStatus();
      if (!mounted) return;
      setState(() {
        _liveStatus = status;
        _loadingLive = false;
      });
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingLive = false;
        _liveError = e.code == 'failed-precondition'
            ? "GitHub access isn't set up yet - see below."
            : (e.message ?? "Couldn't reach GitHub.");
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingLive = false;
        _liveError = "Couldn't reach GitHub.";
      });
    }
  }

  Future<void> _editNote(String entryId) async {
    final current = _notes[entryId] ?? {};
    final controller = TextEditingController(text: current['note'] as String? ?? '');
    String priority = current['priority'] as String? ?? 'medium';
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Your notes'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButton<String>(
                value: priority,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'high', child: Text('High priority')),
                  DropdownMenuItem(value: 'medium', child: Text('Medium priority')),
                  DropdownMenuItem(value: 'low', child: Text('Low priority')),
                ],
                onChanged: (v) => setDialogState(() => priority = v ?? priority),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: "Notes for yourself - what's next, what to ask about, etc.",
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (result == true) {
      await DevLogService.setNote(entryId, priority: priority, note: controller.text);
      await _loadLog();
    }
  }

  Color _priorityColor(String? priority) {
    switch (priority) {
      case 'high':
        return Colors.red;
      case 'low':
        return Colors.grey;
      default:
        return Colors.orange;
    }
  }

  Widget _statusChip(String status) {
    final label = status == 'done' ? 'Done' : (status == 'in_progress' ? 'In progress' : 'Open');
    final color = status == 'done' ? Colors.green : (status == 'in_progress' ? Colors.blue : Colors.grey);
    return Chip(
      label: Text(label, style: const TextStyle(fontSize: 11, color: Colors.white)),
      backgroundColor: color,
      padding: EdgeInsets.zero,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _deployRow(String label, Map? run) {
    if (run == null) {
      return Row(children: [
        Expanded(child: Text(label)),
        Text('No recent build', style: TextStyle(color: Colors.grey[600])),
      ]);
    }
    final conclusion = run['conclusion'] as String?;
    final ok = conclusion == 'success';
    return Row(children: [
      Icon(ok ? Icons.check_circle : Icons.error, color: ok ? Colors.green : Colors.red, size: 18),
      const SizedBox(width: 8),
      Expanded(child: Text(label)),
      Text(conclusion ?? (run['status'] as String? ?? '-')),
    ]);
  }

  Widget _buildLiveStatusCard() {
    if (_loadingLive) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Row(children: [
            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            SizedBox(width: 12),
            Text('Checking GitHub...'),
          ]),
        ),
      );
    }
    if (_liveError != null) {
      return Card(
        color: Colors.orange[50],
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.info_outline, color: Colors.orange),
                const SizedBox(width: 8),
                Expanded(child: Text(_liveError!)),
                TextButton(onPressed: _refreshLive, child: const Text('Retry')),
              ]),
              const SizedBox(height: 8),
              const Text(
                'One-time setup, done on your own machine (the token never '
                'passes through chat): on GitHub, Settings -> Developer '
                'settings -> Personal access tokens -> Fine-grained, '
                'read-only access to Actions and Pull requests on this one '
                'repo. Then in your terminal:\n\n'
                'firebase functions:secrets:set GITHUB_TOKEN\n\n'
                'and paste the token when it prompts you.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }
    final status = _liveStatus;
    if (status == null) return const SizedBox.shrink();
    final live = status['live'] as Map?;
    final staging = status['staging'] as Map?;
    final pulls = (status['openPulls'] as List?) ?? const [];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Expanded(child: Text('Live vs staging', style: TextStyle(fontWeight: FontWeight.bold))),
              IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _refreshLive),
            ]),
            const SizedBox(height: 4),
            _deployRow('Live (main)', live),
            const SizedBox(height: 6),
            _deployRow('Staging (dev)', staging),
            if (pulls.isNotEmpty) ...[
              const Divider(height: 24),
              const Text('Open pull requests', style: TextStyle(fontWeight: FontWeight.bold)),
              ...pulls.map((p) {
                final needsInput = p['needsInput'] == true;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(needsInput ? Icons.flag : Icons.merge_type, color: needsInput ? Colors.red : null),
                  title: Text('#${p['number']} ${p['title'] ?? ''}'),
                  subtitle: Text(needsInput ? 'Needs your input' : (p['branch'] as String? ?? '')),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEntryCard(Map<String, dynamic> entry) {
    final id = entry['id'] as String? ?? '';
    final notes = _notes[id] ?? {};
    final status = entry['status'] as String? ?? 'open';
    final nextSteps = entry['nextSteps'] as String?;
    final note = notes['note'] as String?;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: _priorityColor(notes['priority'] as String?), shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(entry['title'] as String? ?? '', style: const TextStyle(fontWeight: FontWeight.bold))),
              _statusChip(status),
            ]),
            const SizedBox(height: 4),
            Text(
              id.startsWith('pending') ? entry['date'] as String? ?? '' : '${entry['date']} - PR #$id',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Text(entry['summary'] as String? ?? ''),
            if (nextSteps != null && nextSteps.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Still open: $nextSteps', style: const TextStyle(fontStyle: FontStyle.italic)),
            ],
            if (note != null && note.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(6)),
                child: Text(note, style: const TextStyle(fontSize: 13)),
              ),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _editNote(id),
                icon: const Icon(Icons.edit_note, size: 16),
                label: const Text('Note / priority'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 2026-12-27, bringing this in line with developer-site/design/page-standard.md
  // (this app's own cross-app page standard): used to be a bare
  // Scaffold(appBar: AppBar(title: Text('Developer Hub'))) - Flutter's
  // plain default app bar, no stone theme, no subtitle, no profile
  // menu, and nothing registered for the Help rail - a real gap,
  // flagged in that doc rather than carried forward unfixed. Same
  // AppPageHeader + PageHelpMenuRegistrar pattern every other page
  // uses now; the subtitle/summary text is the same one line already
  // written for this page's own AdminMenuCard tile on the Super Admin
  // hub (see super_admin_hub_screen.dart), reused rather than invented.
  static const _subtitle =
      'The progress log, live GitHub build/PR status, and your own notes and priority flags - '
      'the project owner\'s own "something like ClickUp, but for the app" ask.';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AppPageHeader(title: 'Developer Hub', subtitle: _subtitle),
            const PageHelpMenuRegistrar(pageName: 'Developer Hub', items: [], summary: _subtitle),
            Expanded(
              child: _loadingLog
                  ? const Center(child: CircularProgressIndicator())
                  : CenteredContent(
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          _buildLiveStatusCard(),
                          const SizedBox(height: 16),
                          const Text('Progress log', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          const SizedBox(height: 8),
                          ..._entries.map(_buildEntryCard),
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
