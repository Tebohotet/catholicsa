import 'dart:math';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// The project owner's own ask, 2026-12-22: "I need everything to be
/// audited, from log in to log out, unidentified users on which page, IP
/// Address, so that I can easy spot brut force." Neither LogService
/// (crashes/errors) nor AuditLogService (sensitive admin actions) cover any
/// of this, and PresenceService's own `lastSeen`/`lastPage` tracking
/// deliberately only ever covers signed-in accounts (see that file's own
/// doc comment) - a visitor who never signs in, which is most of this
/// app's real traffic, left no trace anywhere.
///
/// Every call here goes through the `recordSecurityEvent` Cloud Function
/// (functions/index.js), never a direct Firestore write like LogService/
/// AuditLogService use - a Flutter Web client can't read its own public IP
/// reliably, and even if it could, a client-reported IP couldn't be
/// trusted (anyone could just lie about it). Only the server, reading the
/// request itself, sees the real one - see firestore.rules' own
/// `securityEvents`/`sessions` rules, which block a direct client write
/// entirely for exactly this reason.
///
/// Honest limit, worth knowing: this only ever sees what happens through
/// this app's own sign-in screens. Someone hitting Firebase Auth's REST
/// API directly, bypassing the app entirely, never reaches this at all -
/// that is Google's own abuse protection to catch, not this.
class SecurityLogService {
  // One id per time the app loads, kept only in memory - good enough to
  // answer "who's on the site right now, and on which page", which is the
  // actual point (see recordSecurityEvent's own doc comment on why this is
  // a single upserted doc per session rather than an ever-growing log of
  // every past page view).
  static final String _sessionId = _randomId();

  static String _randomId() {
    final rnd = Random.secure();
    return List.generate(24, (_) => rnd.nextInt(16).toRadixString(16)).join();
  }

  static Future<void> _call(String event, {String? email, String? reason, String? page}) async {
    try {
      await FirebaseFunctions.instance.httpsCallable('recordSecurityEvent').call({
        'event': event,
        'sessionId': _sessionId,
        if (email != null) 'email': email,
        if (reason != null) 'reason': reason,
        if (page != null) 'page': page,
      });
    } catch (_) {
      // Same rule LogService.log()/PresenceService.touch() already follow:
      // watching for problems must never itself cause one - a blocked or
      // offline call here should never stop a real sign-in, sign-out, or
      // navigation from completing.
    }
  }

  // No email passed for success/logout - the function reads it off the
  // caller's own verified ID token (context.auth.token.email) once signed
  // in, which is trustworthy in a way nothing the client sends ever is.
  static Future<void> recordLoginSuccess() => _call('login_success');

  static Future<void> recordLogout() => _call('logout');

  /// [email] is whatever the person just typed into the sign-in form - by
  /// definition there's no verified identity for a FAILED attempt, so this
  /// is the only way to see which account is being targeted. [reason] is
  /// the FirebaseAuthException's own `code` (e.g. 'wrong-password',
  /// 'user-not-found', 'too-many-requests').
  static Future<void> recordLoginFailure({String? email, required String reason}) =>
      _call('login_failure', email: email, reason: reason);

  // Throttled the same way PresenceService.touch() already is - only a
  // real page change writes anything. Called from the exact same spot as
  // PresenceService.touch() (home_screen.dart's _HomeShellState.build()),
  // but with no signed-in check at all - the whole point here is to also
  // see unidentified visitors, which PresenceService deliberately never
  // did.
  static String? _lastPage;
  static Future<void> recordPageView(String page) {
    if (page == _lastPage) return Future.value();
    _lastPage = page;
    return _call('page_view', page: page);
  }

  /// Super Admin/Developer only (firestore.rules) - the real sign-in/
  /// sign-out/failed-attempt trail, newest first. Group these by `ip` or
  /// `email` to spot brute force: many `login_failure` rows for the same
  /// one in a short time is exactly what an attack looks like.
  static Future<List<Map<String, dynamic>>> getRecentEvents({int limit = 300}) async {
    final snap = await FirebaseFirestore.instance
        .collection('securityEvents')
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .get();
    return snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  /// Who's on the site right now (or was, in the last little while), and
  /// on which page - one doc per session, most recently active first.
  /// Includes visitors who never signed in at all.
  static Future<List<Map<String, dynamic>>> getActiveSessions({int limit = 300}) async {
    final snap = await FirebaseFirestore.instance
        .collection('sessions')
        .orderBy('lastSeenAt', descending: true)
        .limit(limit)
        .get();
    return snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }
}
