import 'package:cloud_firestore/cloud_firestore.dart';
import 'firestore_service.dart';
import '../models/know_your_stuff.dart';

/// Firestore-backed CRUD for the "Know Your Stuff" reference section
/// under Readings. See `know_your_stuff_screen.dart` (the renderer, and
/// its live fallback to the built-in content whenever this collection is
/// still empty) and `models/know_your_stuff.dart` (the shared body-text
/// convention and the default content this seeds).
///
/// Added 2026-12-03 at the project owner's own request, after the
/// screen first shipped as hardcoded content: "Please make know your
/// stuff editable by admin, Remember these can be added." Edited from
/// Super Admin Panel -> Designer -> Know Your Stuff.
///
/// See content_courses_service.dart for why this is its own small file
/// (exported from firestore_service.dart, same as every other slice) -
/// same reasoning, kept new work out of the already-large existing
/// service files rather than adding to the pile.
extension KnowYourStuffService on FirestoreService {
  FirebaseFirestore get _kysDb => FirebaseFirestore.instance;

  Future<List<Map<String, dynamic>>> getKnowYourStuffSections() async {
    final snap = await _kysDb.collection('knowYourStuffSections').orderBy('createdAt').get();
    return snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  Future<void> addKnowYourStuffSection(Map<String, dynamic> data) async {
    await _kysDb.collection('knowYourStuffSections').add({
      ...data,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateKnowYourStuffSection(String id, Map<String, dynamic> data) async {
    await _kysDb.collection('knowYourStuffSections').doc(id).update(data);
  }

  Future<void> deleteKnowYourStuffSection(String id) async {
    await _kysDb.collection('knowYourStuffSections').doc(id).delete();
  }

  /// Safe to call more than once - a no-op whenever the collection
  /// already has anything in it at all, so it can never clobber a real
  /// admin edit. Seeds the exact 3 topics this screen originally shipped
  /// with, from `knowYourStuffDefaultSections`.
  Future<void> seedDefaultKnowYourStuffContent() async {
    final existing = await _kysDb.collection('knowYourStuffSections').limit(1).get();
    if (existing.docs.isNotEmpty) return;
    final batch = _kysDb.batch();
    for (final section in knowYourStuffDefaultSections) {
      final ref = _kysDb.collection('knowYourStuffSections').doc();
      batch.set(ref, {...section, 'createdAt': FieldValue.serverTimestamp()});
    }
    await batch.commit();
  }
}
