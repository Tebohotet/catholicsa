import 'package:cloud_firestore/cloud_firestore.dart';
import 'firestore_service.dart'; // also re-exports community_search_service.dart, so getNotices/getDevotions (used below) are already in scope via this one import

/// "Shared" content - a Prayer, Notice, or Devotion entered ONCE at the
/// Parish, Diocese, or Province level instead of separately on every
/// church underneath it. Project owner's own example (2026-12-06):
/// "Lesotho has prayers in Sesotho, I do not have to add them in every
/// church" - "if the province has a prayer, it shows in all the
/// churches under that province."
///
/// Stored as its own top-level subcollection at each level
/// (`provinces/{id}/sharedPrayers`, `dioceses/{id}/sharedPrayers`,
/// `parishes/{id}/sharedPrayers`, and the matching `sharedNotices`/
/// `sharedDevotions`) rather than reusing the per-church `prayers`/
/// `notices`/`devotions` collections, since a shared item isn't
/// attached to one specific church the way those are.
///
/// Two separate things read these, deliberately kept separate so fixing
/// one can never silently duplicate data in the other:
/// - The existing Parish/Diocese/Province rollup pages (getParishPrayers
///   etc. in content_courses_service.dart) were extended to add each
///   level's OWN shared items into what they already aggregate upward
///   from their children - done once per level there, so no duplication.
/// - A single church's own page (prayers_dialog.dart, devotions_
///   section.dart, notices_section.dart) now calls the `*ForChurch`
///   methods below instead of the old church-only `getPrayers`/
///   `getNotices`/`getDevotions` directly - those methods themselves are
///   UNCHANGED on purpose (still used internally by every rollup, which
///   must keep seeing only each church's own items, not its ancestors'
///   shared ones, or a parish-level shared item would appear once per
///   church under that parish in the parish's own rollup). `*ForChurch`
///   walks UP from that church (parish -> diocese -> province) and
///   merges in every ancestor's shared items on top of the church's own,
///   tagging each with a `source` label (e.g. "Lesotho (Province)") so
///   it's never a silent mystery why something shows on a church page
///   nobody added it to directly.
extension SharedContentService on FirestoreService {
  FirebaseFirestore get _scDb => FirebaseFirestore.instance;

  static const Map<String, String> _levelRoots = {
    'province': 'provinces',
    'diocese': 'dioceses',
    'parish': 'parishes',
  };

  static const Map<String, String> _levelLabels = {
    'province': 'Province',
    'diocese': 'Diocese',
    'parish': 'Parish',
  };

  CollectionReference<Map<String, dynamic>> _sharedCollection(String level, String levelId, String kind) {
    final root = _levelRoots[level]!;
    return _scDb.collection(root).doc(levelId).collection(kind);
  }

  Future<List<Map<String, dynamic>>> _getShared(String level, String levelId, String kind) async {
    final snap = await _sharedCollection(level, levelId, kind).get();
    return snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  // ---------- Shared Prayers ----------
  Future<List<Map<String, dynamic>>> getSharedPrayers(String level, String levelId) => _getShared(level, levelId, 'sharedPrayers');

  Future<void> addSharedPrayer({required String level, required String levelId, required String title, required String text, String language = 'EN'}) =>
      _sharedCollection(level, levelId, 'sharedPrayers').add({'title': title, 'text': text, 'language': language});

  Future<void> updateSharedPrayer(String level, String levelId, String id, Map<String, dynamic> data) =>
      _sharedCollection(level, levelId, 'sharedPrayers').doc(id).update(data);

  Future<void> deleteSharedPrayer(String level, String levelId, String id) =>
      _sharedCollection(level, levelId, 'sharedPrayers').doc(id).delete();

  // ---------- Shared Notices ----------
  Future<List<Map<String, dynamic>>> getSharedNotices(String level, String levelId) => _getShared(level, levelId, 'sharedNotices');

  Future<void> addSharedNotice({required String level, required String levelId, required String title, required String body}) =>
      _sharedCollection(level, levelId, 'sharedNotices').add({'title': title, 'body': body});

  Future<void> updateSharedNotice(String level, String levelId, String id, Map<String, dynamic> data) =>
      _sharedCollection(level, levelId, 'sharedNotices').doc(id).update(data);

  Future<void> deleteSharedNotice(String level, String levelId, String id) =>
      _sharedCollection(level, levelId, 'sharedNotices').doc(id).delete();

  // ---------- Shared Devotions ----------
  Future<List<Map<String, dynamic>>> getSharedDevotions(String level, String levelId) => _getShared(level, levelId, 'sharedDevotions');

  Future<void> addSharedDevotion({required String level, required String levelId, required String name, required String dayOfWeek, required String time}) =>
      _sharedCollection(level, levelId, 'sharedDevotions').add({'name': name, 'dayOfWeek': dayOfWeek, 'time': time});

  Future<void> updateSharedDevotion(String level, String levelId, String id, Map<String, dynamic> data) =>
      _sharedCollection(level, levelId, 'sharedDevotions').doc(id).update(data);

  Future<void> deleteSharedDevotion(String level, String levelId, String id) =>
      _sharedCollection(level, levelId, 'sharedDevotions').doc(id).delete();

  /// Walks up from a church's parish to its diocese and province,
  /// nearest first. A diocese with no provinceId set yet (shouldn't
  /// happen in practice, but nothing enforces it at the database level)
  /// just means the chain stops one level early rather than throwing.
  Future<List<Map<String, String>>> _ancestryChain(String parishId) async {
    final chain = <Map<String, String>>[];
    final parish = await getParish(parishId);
    chain.add({'level': 'parish', 'levelId': parishId, 'levelName': parish.name});
    final diocese = await getDioceseById(parish.dioceseId);
    chain.add({'level': 'diocese', 'levelId': parish.dioceseId, 'levelName': (diocese['name'] ?? '').toString()});
    final provinceId = diocese['provinceId'] as String?;
    if (provinceId != null) {
      final province = await getProvinceById(provinceId);
      chain.add({'level': 'province', 'levelId': provinceId, 'levelName': (province['name'] ?? '').toString()});
    }
    return chain;
  }

  String _sourceLabel(Map<String, String> a) => '${a['levelName']} (${_levelLabels[a['level']]})';

  /// What a church's own Prayers list should actually display - this
  /// church's own prayers, plus every ancestor's shared prayers merged
  /// in on top, each tagged with where it came from.
  Future<List<Map<String, dynamic>>> getPrayersForChurch(String parishId, String churchId) async {
    final own = await getPrayers(parishId, churchId);
    final results = own.map((p) => <String, dynamic>{...p, 'source': null}).toList();
    for (final a in await _ancestryChain(parishId)) {
      final shared = await getSharedPrayers(a['level']!, a['levelId']!);
      for (final s in shared) {
        results.add({...s, 'source': _sourceLabel(a)});
      }
    }
    return results;
  }

  Future<List<Map<String, dynamic>>> getNoticesForChurch(String parishId, String churchId) async {
    final own = await getNotices(parishId, churchId);
    final results = own.map((n) => <String, dynamic>{...n, 'source': null}).toList();
    for (final a in await _ancestryChain(parishId)) {
      final shared = await getSharedNotices(a['level']!, a['levelId']!);
      for (final s in shared) {
        results.add({...s, 'source': _sourceLabel(a)});
      }
    }
    return results;
  }

  Future<List<Map<String, dynamic>>> getDevotionsForChurch(String parishId, String churchId) async {
    final own = await getDevotions(parishId, churchId);
    final results = own.map((d) => <String, dynamic>{...d, 'source': null}).toList();
    for (final a in await _ancestryChain(parishId)) {
      final shared = await getSharedDevotions(a['level']!, a['levelId']!);
      for (final s in shared) {
        results.add({...s, 'source': _sourceLabel(a)});
      }
    }
    return results;
  }
}
