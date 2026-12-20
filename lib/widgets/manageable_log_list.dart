import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import '../theme/app_theme.dart';

/// A reusable "list of log-like Firestore docs, with Refresh / Select /
/// Clear selected / Clear all / filter-by-date / sort-by-time" toolbar -
/// built 2026-12-20 for item 9's "clean the audit" ask, then generalized
/// on the project owner's own follow-up request ("A Full Clear Method, I
/// can reuse again even for other Items") so the SAME widget now also
/// powers the separate crash/error Logs page - see
/// super_admin_panel_screen.dart's `AuditLogSection` and
/// `logs_section.dart`'s `LogsSection` for the two current callers, and
/// reach for this widget again (rather than hand-rolling another
/// Refresh/Clear-all block) for any future "a list of timestamped admin
/// records, newest first, that someone should be able to tidy up" screen.
///
/// Deliberately NOT Firestore-query-aware - there's no server-side date
/// filter or sort here. It works purely on whatever list `fetch` already
/// returned (capped at `fetch`'s own limit, same as
/// AuditLogService.getRecentLogs/LogService.getRecentLogs already do),
/// filtering/sorting that one in-memory list instead. Same honest
/// "fine at current scale, would need a real index/search service well
/// before this app reaches thousands" tradeoff already accepted elsewhere
/// in this codebase (searchUsers, getParishesUserAdministers) - simplest
/// thing that actually works for "a few hundred recent entries", not
/// pretending to scale further than that.
class ManageableLogList<T> extends StatefulWidget {
  /// Loads the current page of entries - same Future each caller's own
  /// service already exposed (getRecentLogs) before this widget existed.
  final Future<List<T>> Function() fetch;

  /// Deletes everything matching the caller's own "clear all" rule (e.g.
  /// up to the 500 most recent) - same AuditLogService.clearAll()/
  /// LogService.clearAll() methods that existed before this widget, now
  /// just reached through here instead of a hand-rolled button.
  final Future<void> Function() clearAll;

  /// Deletes exactly the given ids - backs "Clear selected".
  final Future<void> Function(List<String> ids) deleteByIds;

  final String Function(T item) idOf;
  final Timestamp? Function(T item) timestampOf;

  /// Renders one entry - whatever the caller already had (AuditLogSection's
  /// plain Row, LogsSection's padded/colored Container) keeps rendering
  /// exactly as before; this widget only adds a checkbox in front of it
  /// while "Select" mode is on.
  final Widget Function(BuildContext context, T item) rowBuilder;

  final String emptyMessage;
  final String entryNounSingular;
  final String entryNounPlural;
  final String clearAllConfirmMessage;

  /// Extra buttons shown alongside the built-in toolbar (e.g. LogsSection's
  /// own "Copy all" button, which this widget has no opinion about).
  final List<Widget> extraActions;

  /// Reports the currently visible (filtered + sorted) list back to the
  /// caller after every rebuild - lets a caller like LogsSection's own
  /// "Copy all" act on exactly what's on screen, including the active
  /// date filter, without this widget needing to know anything about
  /// clipboard/copy logic itself.
  final void Function(List<T> visibleItems)? onVisibleItemsChanged;

  const ManageableLogList({
    super.key,
    required this.fetch,
    required this.clearAll,
    required this.deleteByIds,
    required this.idOf,
    required this.timestampOf,
    required this.rowBuilder,
    required this.emptyMessage,
    required this.entryNounSingular,
    required this.entryNounPlural,
    required this.clearAllConfirmMessage,
    this.extraActions = const [],
    this.onVisibleItemsChanged,
  });

  @override
  State<ManageableLogList<T>> createState() => _ManageableLogListState<T>();
}

class _ManageableLogListState<T> extends State<ManageableLogList<T>> {
  late Future<List<T>> _future;
  bool _busy = false;
  bool _selecting = false;
  final Set<String> _selectedIds = {};
  bool _sortDescending = true; // newest first - matches every existing getRecentLogs(descending: true)
  DateTimeRange? _dateFilter;

  @override
  void initState() {
    super.initState();
    _future = widget.fetch();
  }

  void _refresh() => setState(() {
        _future = widget.fetch();
        _selectedIds.clear();
      });

  void _toggleSelecting() => setState(() {
        _selecting = !_selecting;
        if (!_selecting) _selectedIds.clear();
      });

  void _toggleOne(String id) => setState(() {
        if (_selectedIds.contains(id)) {
          _selectedIds.remove(id);
        } else {
          _selectedIds.add(id);
        }
      });

  Future<void> _pickDateFilter() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
      initialDateRange: _dateFilter,
    );
    if (picked != null) setState(() => _dateFilter = picked);
  }

  Future<bool> _confirm(String title, String message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _runClearAll() async {
    if (!await _confirm('Clear all ${widget.entryNounPlural}?', widget.clearAllConfirmMessage)) return;
    setState(() => _busy = true);
    try {
      await widget.clearAll();
      _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runClearSelected() async {
    if (_selectedIds.isEmpty) return;
    final count = _selectedIds.length;
    final noun = count == 1 ? widget.entryNounSingular : widget.entryNounPlural;
    if (!await _confirm(
      'Clear $count selected $noun?',
      "This permanently deletes the $count selected $noun you've picked. This can't be undone.",
    )) {
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.deleteByIds(_selectedIds.toList());
      setState(() {
        _selecting = false;
        _selectedIds.clear();
      });
      _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<T> _applyFilterAndSort(List<T> items) {
    var list = items;
    final filter = _dateFilter;
    if (filter != null) {
      final start = DateTime(filter.start.year, filter.start.month, filter.start.day);
      final end = DateTime(filter.end.year, filter.end.month, filter.end.day, 23, 59, 59);
      list = list.where((item) {
        final ts = widget.timestampOf(item)?.toDate();
        return ts != null && !ts.isBefore(start) && !ts.isAfter(end);
      }).toList();
    }
    list = List.of(list);
    list.sort((a, b) {
      final ta = widget.timestampOf(a)?.toDate();
      final tb = widget.timestampOf(b)?.toDate();
      if (ta == null && tb == null) return 0;
      if (ta == null) return 1;
      if (tb == null) return -1;
      return _sortDescending ? tb.compareTo(ta) : ta.compareTo(tb);
    });
    return list;
  }

  String _fmtDate(DateTime d) => '${d.day}/${d.month}/${d.year}';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
              onPressed: _busy ? null : _refresh,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Refresh'),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
              onPressed: _busy ? null : _toggleSelecting,
              icon: Icon(_selecting ? Icons.close : Icons.checklist, size: 16),
              label: Text(_selecting ? 'Cancel selecting' : 'Select'),
            ),
            if (_selecting)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent, side: const BorderSide(color: Colors.redAccent)),
                onPressed: (_busy || _selectedIds.isEmpty) ? null : _runClearSelected,
                icon: const Icon(Icons.delete_outline, size: 16),
                label: Text('Clear selected (${_selectedIds.length})'),
              ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.redAccent, side: const BorderSide(color: Colors.redAccent)),
              onPressed: _busy ? null : _runClearAll,
              icon: _busy
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.delete_sweep_outlined, size: 16),
              label: const Text('Clear all'),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
              onPressed: _pickDateFilter,
              icon: const Icon(Icons.date_range, size: 16),
              label: Text(_dateFilter == null ? 'Filter by date' : '${_fmtDate(_dateFilter!.start)} - ${_fmtDate(_dateFilter!.end)}'),
            ),
            if (_dateFilter != null)
              IconButton(
                tooltip: 'Clear date filter',
                icon: const Icon(Icons.clear, size: 16),
                onPressed: () => setState(() => _dateFilter = null),
              ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.stone, side: const BorderSide(color: AppColors.stone)),
              onPressed: () => setState(() => _sortDescending = !_sortDescending),
              icon: Icon(_sortDescending ? Icons.arrow_downward : Icons.arrow_upward, size: 16),
              label: Text(_sortDescending ? 'Newest first' : 'Oldest first'),
            ),
            ...widget.extraActions,
          ],
        ),
        const SizedBox(height: 12),
        FutureBuilder<List<T>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
            }
            if (snap.hasError) {
              return Text('Could not load: ${snap.error}', style: const TextStyle(fontSize: 12, color: Colors.redAccent));
            }
            final items = _applyFilterAndSort(snap.data ?? []);
            if (widget.onVisibleItemsChanged != null) {
              final callback = widget.onVisibleItemsChanged!;
              WidgetsBinding.instance.addPostFrameCallback((_) => callback(items));
            }
            if (items.isEmpty) {
              return Text(widget.emptyMessage, style: const TextStyle(fontSize: 12, color: Colors.black54));
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: items.map((item) {
                final id = widget.idOf(item);
                final row = widget.rowBuilder(context, item);
                if (!_selecting) return row;
                final selected = _selectedIds.contains(id);
                return InkWell(
                  onTap: () => _toggleOne(id),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 10, right: 4),
                        child: Checkbox(value: selected, onChanged: (_) => _toggleOne(id)),
                      ),
                      Expanded(child: row),
                    ],
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}
