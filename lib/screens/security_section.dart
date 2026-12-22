import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import '../services/security_log_service.dart';
import '../theme/app_theme.dart';

/// The project owner's own ask, 2026-12-22: "Audit logs, shows no logs, I
/// need everything to be audited, from log in to log out, unidentified
/// users on which page, IP Address, so that I can easy spot brut force."
/// Reached from the Super Admin hub, same AdminSectionHost wrapper every
/// other section there uses (see super_admin_hub_screen.dart).
///
/// Deliberately NOT built on ManageableLogList (widgets/manageable_log_list.
/// dart) the way LogsSection/AuditLogSection are - that widget always
/// offers Clear all/Clear selected, and this collection is meant to stay
/// tamper-proof: if someone malicious ever did get in, being able to also
/// erase the record of having done it would defeat the entire point of
/// this section. firestore.rules already blocks any client delete of
/// `securityEvents`/`sessions` regardless (see that file) - no "Clear"
/// button exists here to match.
///
/// Two tabs: the real append-only sign-in/out/failure trail (the actual
/// brute-force signal), and a live "who's on the site right now, and on
/// which page" view that also covers visitors who never signed in at all -
/// see SecurityLogService's own doc comment for why those are two
/// different shapes rather than one list.
class SecuritySection extends StatefulWidget {
  const SecuritySection({super.key});

  @override
  State<SecuritySection> createState() => _SecuritySectionState();
}

class _SecuritySectionState extends State<SecuritySection> with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this);
  bool _loading = true;
  List<Map<String, dynamic>> _events = const [];
  List<Map<String, dynamic>> _sessions = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final events = await SecurityLogService.getRecentEvents();
    final sessions = await SecurityLogService.getActiveSessions();
    if (!mounted) return;
    setState(() {
      _events = events;
      _sessions = sessions;
      _loading = false;
    });
  }

  /// A plain, honest heuristic, not a real intrusion-detection system:
  /// counts `login_failure` rows from the last hour, grouped by whichever
  /// of ip/email each one actually has, and flags anything at
  /// [threshold] or more. Good enough for "easy to spot", which is what
  /// was actually asked for - a security team wanting more would reach
  /// for Firebase/Google Cloud's own abuse-detection tooling instead,
  /// not a hand-rolled count on top of this.
  List<MapEntry<String, int>> _bruteForceCandidates({int threshold = 5}) {
    final cutoff = DateTime.now().subtract(const Duration(hours: 1));
    final counts = <String, int>{};
    for (final e in _events) {
      if (e['event'] != 'login_failure') continue;
      final ts = (e['timestamp'] as Timestamp?)?.toDate();
      if (ts == null || ts.isBefore(cutoff)) continue;
      final key = (e['ip'] as String?) ?? (e['email'] as String?) ?? 'unknown';
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final flagged = counts.entries.where((e) => e.value >= threshold).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return flagged;
  }

  String _timeAgo(Timestamp? ts) {
    if (ts == null) return '';
    final diff = DateTime.now().difference(ts.toDate());
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  Color _eventColor(String? event) {
    switch (event) {
      case 'login_failure':
        return Colors.redAccent;
      case 'logout':
        return Colors.black45;
      default:
        return AppColors.sage;
    }
  }

  String _eventLabel(String? event) {
    switch (event) {
      case 'login_success':
        return 'Signed in';
      case 'login_failure':
        return 'Failed sign-in';
      case 'logout':
        return 'Signed out';
      default:
        return event ?? '';
    }
  }

  Future<void> _copyAll(List<Map<String, dynamic>> items, String Function(Map<String, dynamic>) format) async {
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nothing to copy.')));
      return;
    }
    await Clipboard.setData(ClipboardData(text: items.map(format).join('\n')));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied ${items.length} rows to the clipboard.')));
    }
  }

  String _formatEvent(Map<String, dynamic> e) {
    final ts = e['timestamp'] as Timestamp?;
    return '[${_eventLabel(e['event'] as String?)}] ${ts != null ? ts.toDate() : '(no timestamp)'} '
        'email=${e['email'] ?? '-'} ip=${e['ip'] ?? '-'} reason=${e['reason'] ?? '-'}';
  }

  String _formatSession(Map<String, dynamic> s) {
    final ts = s['lastSeenAt'] as Timestamp?;
    return 'lastSeen=${ts != null ? ts.toDate() : '(none)'} email=${s['email'] ?? '(not signed in)'} '
        'page=${s['page'] ?? '-'} ip=${s['ip'] ?? '-'}';
  }

  @override
  Widget build(BuildContext context) {
    final flagged = _bruteForceCandidates();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Every sign-in, failed sign-in, and sign-out this app itself handled, plus who is on the '
          'site right now (signed in or not) and which page they\'re on. Read-only, on purpose - '
          'nothing here can be cleared or deleted, even by a Super Admin.',
          style: TextStyle(fontSize: 11, color: Colors.black54),
        ),
        const SizedBox(height: 10),
        if (flagged.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.redAccent)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Possible brute force - 5+ failed sign-ins in the last hour',
                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent, fontSize: 12)),
                const SizedBox(height: 4),
                ...flagged.map((e) => Text('${e.key} — ${e.value} failed attempts', style: const TextStyle(fontSize: 12))),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: TabBar(
                controller: _tab,
                isScrollable: true,
                labelColor: AppColors.stone,
                tabs: const [Tab(text: 'Sign-in events'), Tab(text: 'Active sessions')],
              ),
            ),
            IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh), onPressed: _load),
          ],
        ),
        SizedBox(
          height: 520,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tab,
                  children: [
                    _eventsList(),
                    _sessionsList(),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _eventsList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
            onPressed: () => _copyAll(_events, _formatEvent),
            icon: const Icon(Icons.copy_all_outlined, size: 16),
            label: Text('Copy all${_events.isNotEmpty ? ' ${_events.length}' : ''}'),
          ),
        ),
        Expanded(
          child: _events.isEmpty
              ? const Center(child: Text("No sign-in activity recorded yet."))
              : ListView.builder(
                  itemCount: _events.length,
                  itemBuilder: (context, i) {
                    final e = _events[i];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: AppColors.paperDark, borderRadius: BorderRadius.circular(6)),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(padding: const EdgeInsets.only(top: 3), child: Icon(Icons.circle, size: 8, color: _eventColor(e['event'] as String?))),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SelectableText(_eventLabel(e['event'] as String?), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                if ((e['email'] as String?)?.isNotEmpty == true)
                                  Text('Email: ${e['email']}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                                if ((e['ip'] as String?)?.isNotEmpty == true)
                                  Text('IP: ${e['ip']}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                                if ((e['reason'] as String?)?.isNotEmpty == true)
                                  Text('Reason: ${e['reason']}', style: const TextStyle(fontSize: 10, color: Colors.black38)),
                              ],
                            ),
                          ),
                          Text(_timeAgo(e['timestamp'] as Timestamp?), style: const TextStyle(fontSize: 10, color: Colors.black38)),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _sessionsList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
            onPressed: () => _copyAll(_sessions, _formatSession),
            icon: const Icon(Icons.copy_all_outlined, size: 16),
            label: Text('Copy all${_sessions.isNotEmpty ? ' ${_sessions.length}' : ''}'),
          ),
        ),
        Expanded(
          child: _sessions.isEmpty
              ? const Center(child: Text("No sessions recorded yet."))
              : ListView.builder(
                  itemCount: _sessions.length,
                  itemBuilder: (context, i) {
                    final s = _sessions[i];
                    final email = s['email'] as String?;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: AppColors.paperDark, borderRadius: BorderRadius.circular(6)),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.circle, size: 8, color: email != null ? AppColors.sage : Colors.black38),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SelectableText(email ?? 'Not signed in', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                Text('Page: ${s['page'] ?? '-'}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                                Text('IP: ${s['ip'] ?? '-'}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                              ],
                            ),
                          ),
                          Text(_timeAgo(s['lastSeenAt'] as Timestamp?), style: const TextStyle(fontSize: 10, color: Colors.black38)),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
