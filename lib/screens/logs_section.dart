import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import '../services/log_service.dart';
import '../theme/app_theme.dart';
import '../widgets/manageable_log_list.dart';

/// The project owner's "Logs" page - same spot AuditLogSection already
/// has in super_admin_panel_screen.dart, but for real crashes/errors
/// (LogService) rather than admin actions (AuditLogService). Reached from
/// the Super Admin hub, same AdminSectionHost wrapper every other section
/// there uses.
///
/// 2026-12-20: the hand-rolled Refresh/Clear-all toolbar this used to have
/// is now `ManageableLogList` (widgets/manageable_log_list.dart) - built
/// for AuditLogSection's own "clean the audit" ask, then generalized on
/// the project owner's own follow-up request ("A Full Clear Method, I can
/// reuse again even for other Items"). This screen's own "Copy all"/
/// per-row "Copy" buttons (the project owner's other own ask - "For logs,
/// I can not copy and paste") stay exactly as they were; `onVisibleItems
/// Changed` just keeps `_visibleLogs` in sync with whatever
/// ManageableLogList is currently showing (respecting its own date filter)
/// so "Copy all" always copies exactly what's on screen.
class LogsSection extends StatefulWidget {
  const LogsSection({super.key});

  @override
  State<LogsSection> createState() => _LogsSectionState();
}

class _LogsSectionState extends State<LogsSection> {
  List<Map<String, dynamic>> _visibleLogs = const [];

  // The project owner's own ask: "For logs, I can not copy and paste" -
  // Flutter Web's plain Text widgets below aren't selectable at all, so
  // there was genuinely no way to get a log out of this page before this.
  // Builds one plain-text block (newest first, same order shown on
  // screen) and puts it straight on the clipboard - works the same for
  // "copy everything to send to the bot" as it does for a single entry
  // via each row's own Copy icon below.
  String _formatLog(Map<String, dynamic> l) {
    final ts = l['timestamp'] as Timestamp?;
    final buf = StringBuffer()
      ..writeln('[${(l['level'] ?? 'info').toString().toUpperCase()}] ${ts != null ? ts.toDate().toString() : '(no timestamp)'}');
    if ((l['source'] as String?)?.isNotEmpty == true) buf.writeln('Source: ${l['source']}');
    if ((l['userEmail'] as String?)?.isNotEmpty == true) buf.writeln('User: ${l['userEmail']}');
    buf.writeln(l['message'] ?? '');
    if ((l['stack'] as String?)?.isNotEmpty == true) {
      buf.writeln('--- stack ---');
      buf.writeln(l['stack']);
    }
    return buf.toString();
  }

  Future<void> _copyOne(Map<String, dynamic> l) async {
    await Clipboard.setData(ClipboardData(text: _formatLog(l)));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied that log entry.')));
  }

  Future<void> _copyAll() async {
    if (_visibleLogs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nothing to copy.')));
      return;
    }
    final text = _visibleLogs.map(_formatLog).join('\n${'-' * 40}\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Copied ${_visibleLogs.length} log entr${_visibleLogs.length == 1 ? 'y' : 'ies'} to the clipboard.'),
      ));
    }
  }

  String _timeAgo(Timestamp? ts) {
    if (ts == null) return '';
    final diff = DateTime.now().difference(ts.toDate());
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  Color _levelColor(String? level) {
    switch (level) {
      case 'error':
        return Colors.redAccent;
      case 'warning':
        return Colors.orange;
      default:
        return AppColors.sage;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Every crash and error the app itself caught - signed in or not, newest first. Nothing here means nothing's failed since it was last cleared.",
          style: TextStyle(fontSize: 11, color: Colors.black54),
        ),
        const SizedBox(height: 12),
        ManageableLogList<Map<String, dynamic>>(
          fetch: () => LogService.getRecentLogs(),
          clearAll: () => LogService.clearAll(),
          deleteByIds: (ids) => LogService.deleteByIds(ids),
          idOf: (l) => l['id'] as String,
          timestampOf: (l) => l['timestamp'] as Timestamp?,
          emptyMessage: "No errors logged. Either everything's working, or nothing's been tried yet.",
          entryNounSingular: 'log entry',
          entryNounPlural: 'log entries',
          clearAllConfirmMessage: "This permanently deletes up to the 500 most recent log entries. This can't be undone.",
          onVisibleItemsChanged: (items) {
            if (mounted) setState(() => _visibleLogs = items);
          },
          extraActions: [
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
              onPressed: _copyAll,
              icon: const Icon(Icons.copy_all_outlined, size: 16),
              label: Text('Copy all${_visibleLogs.isNotEmpty ? ' ${_visibleLogs.length}' : ''}'),
            ),
          ],
          rowBuilder: (context, l) => Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: AppColors.paperDark, borderRadius: BorderRadius.circular(6)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Icon(Icons.circle, size: 8, color: _levelColor(l['level'] as String?)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Selectable, not plain Text - on Flutter Web a
                      // plain Text can't be selected/copied at all,
                      // which was the whole reason "copy all" above
                      // was needed in the first place. Kept alongside
                      // Copy all since sometimes it's just one line
                      // worth grabbing by hand.
                      SelectableText(l['message'] ?? '', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      if ((l['source'] as String?)?.isNotEmpty == true)
                        Text(l['source'], style: const TextStyle(fontSize: 11, color: Colors.black54)),
                      if ((l['userEmail'] as String?)?.isNotEmpty == true)
                        Text('by ${l['userEmail']}', style: const TextStyle(fontSize: 10, color: Colors.black38)),
                      if ((l['stack'] as String?)?.isNotEmpty == true) ...[
                        const SizedBox(height: 4),
                        SelectableText(
                          l['stack'],
                          style: const TextStyle(fontSize: 10, color: Colors.black45, fontFamily: 'monospace'),
                          maxLines: 4,
                        ),
                      ],
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(_timeAgo(l['timestamp'] as Timestamp?), style: const TextStyle(fontSize: 10, color: Colors.black38)),
                    IconButton(
                      tooltip: 'Copy this entry',
                      icon: const Icon(Icons.copy, size: 15, color: AppColors.stone),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      onPressed: () => _copyOne(l),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
