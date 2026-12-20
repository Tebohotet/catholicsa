import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// One central place sensitive admin actions report to - deliberately
/// starting with the highest-stakes actions (role grants/revokes), not
/// every single CRUD operation across the whole app at once. That would
/// be a genuinely large undertaking touching dozens of call sites;
/// wiring the most security-critical ones first, then expanding
/// coverage deliberately, is the honest way to build this rather than
/// claiming comprehensive coverage that isn't actually there yet.
class AuditLogService {
  final _db = FirebaseFirestore.instance;

  Future<void> log({
    required String action, // e.g. 'user.grantSuperAdmin', 'church.delete'
    required String targetId,
    String? targetPath,
    String? detail,
    // 2026-12-20, project owner's own ask on the Page Management "Basics"
    // audit: "Now on Audits without the url, how will we know where the
    // user went? Which page they access?" Confirmed by reading every real
    // call site (all 4, in super_admin_panel_screen.dart) that none of
    // them passed `targetPath` either - this field genuinely didn't record
    // which page the actor was actually on when they took the logged
    // action. Pass the current page's real URL (e.g. via GoRouterState.of
    // (context).uri.toString()) from the call site - left optional rather
    // than required so existing callers keep compiling while they're
    // updated one at a time, same incremental approach this class's own
    // doc comment above already describes for action coverage.
    String? pageRoute,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return; // nothing to attribute this to - skip rather than log an anonymous action
    await _db.collection('auditLogs').add({
      'actorUid': user.uid,
      'actorEmail': user.email,
      'action': action,
      'targetId': targetId,
      'targetPath': targetPath,
      'detail': detail,
      'pageRoute': pageRoute,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  Future<List<Map<String, dynamic>>> getRecentLogs({int limit = 100}) async {
    final snap = await _db.collection('auditLogs').orderBy('timestamp', descending: true).limit(limit).get();
    return snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  /// Deletes up to 500 of the most recent audit entries in one batch -
  /// same pattern as LogService.clearAll() (log_service.dart). Added
  /// 2026-12-20 for item 9's "a 'clean the audit' option" - this is a
  /// genuine policy change, not just a bug fix: this class's own log()
  /// above exists specifically to record sensitive admin actions
  /// (role grants/revokes and similar) for accountability, and until now
  /// nothing anywhere could delete from it. Adding a working "clear it"
  /// button means that accountability record is no longer tamper-proof -
  /// any Super Admin who did something they'd rather not have on record
  /// could now also erase the record of having done it. Flagged here and
  /// in PROJECT_STATUS.md on purpose, not left as a quiet side-effect of
  /// the UI change in super_admin_panel_screen.dart's AuditLogSection.
  Future<void> clearAll() async {
    final snap = await _db.collection('auditLogs').limit(500).get();
    final batch = _db.batch();
    for (final d in snap.docs) {
      batch.delete(d.reference);
    }
    await batch.commit();
  }

  /// Deletes exactly the given ids - backs "Clear selected" in
  /// ManageableLogList (widgets/manageable_log_list.dart), added on the
  /// project owner's own follow-up ask alongside clearAll() above.
  /// Firestore's batch limit is 500 writes - never hit in practice here,
  /// since a person can only select from whatever getRecentLogs' own
  /// `limit` already capped the page at.
  Future<void> deleteByIds(List<String> ids) async {
    if (ids.isEmpty) return;
    final batch = _db.batch();
    for (final id in ids) {
      batch.delete(_db.collection('auditLogs').doc(id));
    }
    await batch.commit();
  }
}