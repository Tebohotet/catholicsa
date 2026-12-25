import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import '../models/church.dart';
import '../models/parish.dart';
import 'firestore_service.dart';


/// This file was split into pieces to reduce its size - it had grown
/// large enough to be the direct, repeated cause of real edit mistakes
/// this session (a str_replace clobbering a neighboring method's
/// declaration, caught only by checking method counts after every edit).
/// The other pieces are extension methods on FirestoreService, not
/// separate classes - exporting them here is what makes every existing
/// `import '../services/firestore_service.dart'` across the whole app
/// keep working completely unchanged, with zero call-site edits needed
/// anywhere.
export 'content_courses_service.dart';
export 'marketplace_admin_service.dart';
export 'community_search_service.dart';
export 'church_checkin_service.dart';
export 'messaging_service.dart';
export 'marketplace_payment_service.dart';
export 'know_your_stuff_service.dart';
export 'shared_content_service.dart';
export 'mass_schedule_service.dart';
export 'public_profile_service.dart';

/// "Where to look" for search - national is the original full scan,
/// everything else resolves to a real scoped query rather than filtering
/// a full fetch client-side. See the search methods below for the honest
/// scaling ceiling of the diocese/province cases.
enum SearchScope { national, province, diocese, parish }

class FirestoreService {
  final _db = FirebaseFirestore.instance;

  // ---------- Browse hierarchy: Province > Diocese > Parish > Church ----------

  Future<List<Map<String, dynamic>>> getProvinces() async {
    final snap = await _db.collection('provinces').get();
    return snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  // ---------- Country - the top of the whole hierarchy, added above
  // provinces without restructuring the existing province-first browse
  // flow. countryId on a province is optional so this is purely
  // additive. ----------

  Future<List<Map<String, dynamic>>> getCountries() async {
    final snap = await _db.collection('countries').get();
    return snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  // 2026-12-24, added alongside CountryProvincesScreen (browse_screen.dart)
  // so a single country can be reached by its own go_router route
  // (/country/:countryId), same reasoning as getProvinceById just below -
  // a route builder only ever gets handed the id, never the whole list.
  Future<Map<String, dynamic>> getCountryById(String countryId) async {
    final doc = await _db.collection('countries').doc(countryId).get();
    return {'id': doc.id, ...doc.data()!};
  }

  Future<String> addCountry(String name) async {
    final ref = await _db.collection('countries').add({'name': name});
    return ref.id;
  }

  // photoOverlayOpacity optional (2026-12-23, project owner's own ask:
  // "Province, country also have a[n] open to add a banner like a
  // church") - same leave-alone-unless-passed convention as updateChurch/
  // updateParish's own optional fields: a plain rename (the only call
  // site before this round, super_admin_panel_screen.dart's
  // CountryManagementSection) doesn't touch whatever opacity was already
  // set.
  Future<void> updateCountry(String countryId, String name, {double? photoOverlayOpacity}) async {
    await _db.collection('countries').doc(countryId).update({
      'name': name,
      if (photoOverlayOpacity != null) 'photoOverlayOpacity': photoOverlayOpacity,
    });
  }

  /// Same shape/reasoning as setChurchPhoto/setParishPhoto below, one
  /// level further up - a country has no detail page of its own (Browse
  /// just lists countries as rows, see _CountryListScreen in
  /// browse_screen.dart), so this shows as that row's own thumbnail
  /// instead of a full header banner.
  Future<void> setCountryPhoto({required String countryId, required XFile file}) async {
    final bytes = await file.readAsBytes();
    final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
    final storagePath = 'countries/$countryId/photo.$ext';
    final ref = FirebaseStorage.instance.ref(storagePath);
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    final url = await ref.getDownloadURL();
    await _db.collection('countries').doc(countryId).update({'photoUrl': url});
  }

  // 2026-12-24, project owner's own ask ("Add a Image round for the
  // parish to country like the church to make it look the same... if
  // different to the banner") - a separate round icon, distinct from the
  // banner photo above (`photoUrl`): a country can have one without
  // needing a banner photo set, and vice versa. Same upload shape as
  // setCountryPhoto just above, own storage path/field so the two never
  // collide.
  Future<void> setCountryIcon({required String countryId, required XFile file}) async {
    final bytes = await file.readAsBytes();
    final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
    final storagePath = 'countries/$countryId/icon.$ext';
    final ref = FirebaseStorage.instance.ref(storagePath);
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    final url = await ref.getDownloadURL();
    await _db.collection('countries').doc(countryId).update({'iconUrl': url});
  }

  /// Same cascade caveat as every level below it, at the very top of the
  /// tree now - every province (and everything under every province)
  /// that pointed to this country keeps its countryId pointing at
  /// nothing, not automatically cleaned up.
  Future<void> deleteCountry(String countryId) async {
    await _db.collection('countries').doc(countryId).delete();
  }

  Future<String> addProvince(String name, {String? countryId}) async {
    final ref = await _db.collection('provinces').add({'name': name, 'countryId': countryId});
    return ref.id;
  }

  // photoOverlayOpacity optional, same leave-alone-unless-passed
  // convention as updateCountry's own copy just above - see that one's
  // doc comment.
  Future<void> updateProvince(String provinceId, String name, {String? countryId, double? photoOverlayOpacity}) async {
    await _db.collection('provinces').doc(provinceId).update({
      'name': name,
      'countryId': countryId,
      if (photoOverlayOpacity != null) 'photoOverlayOpacity': photoOverlayOpacity,
    });
  }

  /// Same shape as setChurchPhoto - see that one's own doc comment.
  Future<void> setProvincePhoto({required String provinceId, required XFile file}) async {
    final bytes = await file.readAsBytes();
    final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
    final storagePath = 'provinces/$provinceId/photo.$ext';
    final ref = FirebaseStorage.instance.ref(storagePath);
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    final url = await ref.getDownloadURL();
    await _db.collection('provinces').doc(provinceId).update({'photoUrl': url});
  }

  // 2026-12-24 - same separate-round-icon ask as setCountryIcon's own doc
  // comment above, one level down.
  Future<void> setProvinceIcon({required String provinceId, required XFile file}) async {
    final bytes = await file.readAsBytes();
    final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
    final storagePath = 'provinces/$provinceId/icon.$ext';
    final ref = FirebaseStorage.instance.ref(storagePath);
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    final url = await ref.getDownloadURL();
    await _db.collection('provinces').doc(provinceId).update({'iconUrl': url});
  }

  /// Same shape as Parish/Church's own `isActive` - absent means visible
  /// (nothing already public vanishes just from this field being added),
  /// explicitly set to false to hide one. Added 2026-11-28 so a training/
  /// sandbox province (or any other not ready for the public) can be
  /// taken out of the public Browse list and every notice/prayer/course/
  /// product rollup that would otherwise surface its content - see
  /// getNationalNotices and friends in content_courses_service.dart and
  /// marketplace_admin_service.dart for where that filtering actually
  /// happens. A Super Admin keeps seeing every province regardless
  /// (same `includeHidden` convention used one level down for parishes/
  /// churches), since this only hides something from the *public*.
  Future<void> setProvinceActive(String provinceId, bool isActive) async {
    await _db.collection('provinces').doc(provinceId).update({'isActive': isActive});
  }

  /// The root of the whole hierarchy - every diocese, parish, church, and
  /// everything nested under all of them sits below a province. Deleting
  /// one orphans more than deleting a parish or a church does, not less -
  /// same honest cascade caveat as those, just at the top of the tree
  /// instead of partway down it.
  Future<void> deleteProvince(String provinceId) async {
    await _db.collection('provinces').doc(provinceId).delete();
  }

  Future<List<Map<String, dynamic>>> getDioceses(String provinceId) async {
    final snap = await _db.collection('dioceses').where('provinceId', isEqualTo: provinceId).get();
    return snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  /// Public-facing only - an empty parish (no churches yet) is a
  /// work-in-progress entry, not something a visitor should be able to
  /// browse into and find nothing. Admin-facing listings (like
  /// getAllParishesFlat, used for role assignment) deliberately don't
  /// use this - an admin needs to see an empty parish specifically in
  /// order to add its first church.
  ///
  /// Two real bugs fixed here, found live, 2026-11-28 (project owner: "I
  /// did hide the demo parish ... It should take me to the parish, but
  /// there it has no info, so it should hide till we have information
  /// about it"):
  /// 1. This never checked the parish's own `isActive` flag at all - the
  ///    exact "Visible in public Browse" toggle on the Admin Panel/Parish
  ///    page (see `setParishActive`) had zero effect here, so turning a
  ///    parish off there didn't actually remove it from this list.
  /// 2. The old church check only asked "does this parish's churches
  ///    subcollection have anything in it at all" - so a parish whose
  ///    only church was itself hidden (`isActive: false` - same
  ///    hidden-from-public flag `ChurchListScreen`/`ParishDetailScreen`
  ///    already filter on when actually showing a parish's churches, see
  ///    those screens' own `.where((c) => c.isActive)`) still counted as
  ///    "has a church" and stayed visible here, even though opening it
  ///    showed nothing. A parish with only hidden churches is the same
  ///    work-in-progress case this function already exists to hide, not
  ///    a different one.
  Future<List<Map<String, dynamic>>> getParishes(String dioceseId) async {
    final snap = await _db.collection('parishes').where('dioceseId', isEqualTo: dioceseId).get();
    final parishes = snap.docs
        .map((d) => {'id': d.id, ...d.data()})
        .where((p) => (p['isActive'] as bool?) ?? true)
        .toList();
    final withChurchCheck = await Future.wait(parishes.map((p) async {
      final churchesSnap = await _db.collection('parishes').doc(p['id']).collection('churches').get();
      final hasActiveChurch = churchesSnap.docs.any((c) => (c.data()['isActive'] as bool?) ?? true);
      return {'parish': p, 'hasChurch': hasActiveChurch};
    }));
    return withChurchCheck.where((e) => e['hasChurch'] == true).map((e) => e['parish'] as Map<String, dynamic>).toList();
  }

  Future<List<Church>> getChurches(String parishId) async {
    final snap = await _db
        .collection('parishes').doc(parishId)
        .collection('churches').get();
    return snap.docs.map((d) => Church.fromFirestore(d.id, d.data())).toList();
  }

  // ---------- Church verification ----------
  // A church starts unverified. Verification is a deliberate step a
  // priest confirms, not an automatic status - but most of the
  // underlying conditions ARE checked automatically here, so a priest
  // is confirming real, checked facts, not just trusting a form.

  Future<Map<String, dynamic>?> getAdminTrainingConfig() async {
    final doc = await _db.collection('platformConfig').doc('adminTraining').get();
    return doc.data();
  }

  Future<void> setAdminTrainingCourse({required String parishId, required String churchId, required String courseId}) async {
    await _db.collection('platformConfig').doc('adminTraining').set({
      'parishId': parishId, 'churchId': churchId, 'courseId': courseId,
    });
  }

  /// Checks enrollment completion against the designated training course
  /// specifically - reuses the exact same enrollment/completedLessonIds
  /// mechanism every other course already uses, not a parallel
  /// certification system built just for this.
  Future<bool> hasCompletedAdminTraining(String uid) async {
    final config = await getAdminTrainingConfig();
    if (config == null) return false;
    final courseId = config['courseId'] as String?;
    if (courseId == null) return false;
    final parishId = config['parishId'] as String;
    final churchId = config['churchId'] as String;

    final lessons = await getLessons(parishId, churchId, courseId);
    if (lessons.isEmpty) return false;

    final enrollmentDoc = await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('courses').doc(courseId)
        .collection('enrollments').doc(uid).get();
    if (!enrollmentDoc.exists) return false;

    final completed = List<String>.from(enrollmentDoc.data()?['completedLessonIds'] ?? []);
    return lessons.every((l) => completed.contains(l['id']));
  }

  /// Every condition from the verification schema, checked for real
  /// rather than trusted. hasAtLeastOneAdmin and adminCompletedTraining
  /// are checked together - specifically, at least one of the church's
  /// admins has to have completed training, not just that an admin
  /// exists at all.
  Future<Map<String, bool>> checkVerificationEligibility(String parishId, String churchId) async {
    final church = await getChurch(parishId, churchId);
    final servicesSnap = await _db
        .collection('parishes').doc(parishId).collection('churches').doc(churchId)
        .collection('services').limit(1).get();
    final admins = await getParishAdmins(parishId);

    bool anyAdminTrained = false;
    for (final admin in admins) {
      if (await hasCompletedAdminTraining(admin['uid'])) { anyAdminTrained = true; break; }
    }

    final gpsSet = !(church.geopoint.latitude == 0 && church.geopoint.longitude == 0);
    final churchDoc = await _db.collection('parishes').doc(parishId).collection('churches').doc(churchId).get();
    final gpsDeferred = churchDoc.data()?['gpsExplicitlyDeferred'] == true;

    return {
      'hasConfirmedMassTime': servicesSnap.docs.isNotEmpty,
      'hasAtLeastOneAdmin': admins.isNotEmpty,
      'adminCompletedTraining': anyAdminTrained,
      'gpsLocationSet': gpsSet || gpsDeferred,
      'associationsReviewed': churchDoc.data()?['associationsReviewed'] == true,
    };
  }

  Future<void> setGpsExplicitlyDeferred(String parishId, String churchId, bool deferred) async {
    await _db.collection('parishes').doc(parishId).collection('churches').doc(churchId)
        .update({'gpsExplicitlyDeferred': deferred});
  }

  Future<void> setAssociationsReviewed(String parishId, String churchId, bool reviewed) async {
    await _db.collection('parishes').doc(parishId).collection('churches').doc(churchId)
        .update({'associationsReviewed': reviewed});
  }

  /// Sets the church's real GPS point directly - typically from
  /// standing inside the actual building and tapping "Use my current
  /// location" rather than typing coordinates by hand. Separate from
  /// `updateChurch` so the admin screen doesn't have to re-send name/
  /// address/etc just to fix the one field that's wrong.
  Future<void> setChurchGeopoint(String parishId, String churchId, GeoPoint point) async {
    await _db.collection('parishes').doc(parishId).collection('churches').doc(churchId)
        .update({'geopoint': point});
  }

  /// Shows/hides a single church on the public map and church lists,
  /// without touching anything else about it - stays fully visible and
  /// editable from the admin panel either way.
  Future<void> setChurchActive(String parishId, String churchId, bool isActive) async {
    await _db.collection('parishes').doc(parishId).collection('churches').doc(churchId)
        .update({'isActive': isActive});
  }

  /// One-tap "take everything off the public map while I go confirm it
  /// in person" - sets isActive:false on every church in every parish.
  /// Parishes themselves are untouched; this only hides individual
  /// church buildings, and any of them can be switched back on
  /// one-by-one (or re-run in reverse by calling setChurchActive) once
  /// it's actually been checked. Firestore batches cap at 500 writes,
  /// so this chunks if there are ever more churches than that.
  Future<int> hideAllChurches() async {
    final parishesSnap = await _db.collection('parishes').get();
    final refs = <DocumentReference>[];
    for (final parishDoc in parishesSnap.docs) {
      final churchesSnap = await parishDoc.reference.collection('churches').get();
      refs.addAll(churchesSnap.docs.map((d) => d.reference));
    }
    for (var i = 0; i < refs.length; i += 500) {
      final chunk = refs.sublist(i, i + 500 > refs.length ? refs.length : i + 500);
      final batch = _db.batch();
      for (final ref in chunk) {
        batch.update(ref, {'isActive': false});
      }
      await batch.commit();
    }
    return refs.length;
  }

  /// The actual verification action - deliberately not checked again
  /// here client-side; the rule itself requires isPriestForParish, and
  /// the UI only shows this button once checkVerificationEligibility
  /// says every condition passed, so a priest is confirming something
  /// real, not overriding a check.
  Future<void> verifyChurch(String parishId, String churchId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    await _db.collection('parishes').doc(parishId).collection('churches').doc(churchId).update({
      'verificationStatus': 'verified',
      'verifiedAt': FieldValue.serverTimestamp(),
      'verifiedBy': uid,
    });
  }

  Future<Church> getChurch(String parishId, String churchId) async {
    final doc = await _db.collection('parishes').doc(parishId).collection('churches').doc(churchId).get();
    return Church.fromFirestore(doc.id, doc.data()!);
  }

  /// GPS is genuinely optional at creation - (0,0) is used as an
  /// explicit "not set yet" sentinel rather than making the field
  /// nullable throughout the whole model, which would have meant
  /// touching ~14 call sites across the map, directions links, and
  /// detail screen. A church starts unverified regardless of what's
  /// filled in here - verification is a separate, deliberate step.
  Future<String> addChurch({
    required String parishId,
    required String name,
    required String address,
    GeoPoint? geopoint,
    String contactPhone = '',
    String contactEmail = '',
    List<String> supportedLanguages = const ['en'],
    String buildingType = 'Church',
    int? seatingCapacity,
    String venueType = 'church',
    double photoOverlayOpacity = 0.35,
    String history = '',
  }) async {
    final slug = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    final ref = await _db.collection('parishes').doc(parishId).collection('churches').add({
      'parishId': parishId,
      'name': name,
      'slug': slug,
      'address': address,
      'geopoint': geopoint ?? const GeoPoint(0, 0),
      'contactPhone': contactPhone,
      'contactEmail': contactEmail,
      'socialLinks': <String, String>{},
      'supportedLanguages': supportedLanguages,
      'seatingCapacity': seatingCapacity,
      'venueType': venueType,
      'buildingType': buildingType,
      'verificationStatus': 'unverified',
      'photoOverlayOpacity': photoOverlayOpacity,
      'history': history,
      'accessibility': {
        'wheelchairAccessible': 'unknown',
        'steps': 'unknown',
        'hasRamp': false,
        'accessibleParking': false,
        'hasAccessibleToilet': false,
        'notes': null,
        'assistanceContactPhone': null,
      },
      'amenities': {
        'hasCryRoom': false,
        'offersWeddingBooking': false,
        'offersFuneralServices': true,
        'offersBaptism': true,
        'offersConfirmationPrep': false,
        'hasParkingOnsite': false,
        'hasSoundLoop': false,
      },
    });
    return ref.id;
  }

  Future<void> updateChurch({
    required String parishId,
    required String churchId,
    required String name,
    required String address,
    GeoPoint? geopoint,
    String contactPhone = '',
    String contactEmail = '',
    List<String> supportedLanguages = const ['en'],
    String buildingType = 'Church',
    int? seatingCapacity,
    double? photoOverlayOpacity,
    String? history,
    // Round 9, project owner's own ask ("URL Links and ability to
    // edit"): this church's own Facebook/WhatsApp were readable
    // (church_detail_screen.dart already falls back to the parish's
    // own socialLinks when these are unset) but had no edit UI
    // anywhere - the only way to set them was editing Firestore
    // directly. Null here means "leave whatever's already saved
    // alone" (so every other caller of updateChurch that doesn't know
    // about these two fields keeps working unchanged); an empty
    // string means "clear it" (falls back to the parish's own again),
    // via FieldValue.delete() rather than storing '' so the existing
    // `church.socialLinks['facebook'] ?? parish...` null-check fallback
    // logic keeps working - storing '' would have made that check see
    // a non-null empty value and never fall back.
    String? facebookUrl,
    String? whatsappUrl,
  }) async {
    final data = {
      'name': name,
      'address': address,
      if (geopoint != null) 'geopoint': geopoint,
      'contactPhone': contactPhone,
      'contactEmail': contactEmail,
      'supportedLanguages': supportedLanguages,
      'buildingType': buildingType,
      if (seatingCapacity != null) 'seatingCapacity': seatingCapacity,
      if (photoOverlayOpacity != null) 'photoOverlayOpacity': photoOverlayOpacity,
      if (history != null) 'history': history,
      if (facebookUrl != null) 'socialLinks.facebook': facebookUrl.trim().isEmpty ? FieldValue.delete() : facebookUrl.trim(),
      if (whatsappUrl != null) 'socialLinks.whatsapp': whatsappUrl.trim().isEmpty ? FieldValue.delete() : whatsappUrl.trim(),
    };
    // TEMP diagnostic 2026-12-24 - project owner's own ask ("put the logs
    // for this, to see what is skipped"): several of this method's own
    // params (geopoint/seatingCapacity/photoOverlayOpacity/history/
    // facebookUrl/whatsappUrl) only make it into `data` - and so only ever
    // get written to Firestore - when the caller passed something non-null;
    // a null one is silently left exactly as it already was, which can
    // look from the UI like "I edited this and it didn't save." This
    // prints which of those optional fields actually went into the write
    // and which were skipped (left untouched) for this specific save, so a
    // "my edit didn't take" report can be matched against what the app
    // actually sent instead of guessed at. Safe no-op otherwise - remove
    // once this isn't needed for diagnosis anymore, same as
    // page_header.dart's own [header-debug] prints.
    // ignore: avoid_print
    print('[church-edit-debug] updateChurch($churchId) sending: ${data.keys.toList()}');
    // ignore: avoid_print
    print('[church-edit-debug] updateChurch($churchId) skipped (left unchanged): '
        '${[
          if (geopoint == null) 'geopoint',
          if (seatingCapacity == null) 'seatingCapacity',
          if (photoOverlayOpacity == null) 'photoOverlayOpacity',
          if (history == null) 'history',
          if (facebookUrl == null) 'facebookUrl',
          if (whatsappUrl == null) 'whatsappUrl',
        ]}');
    await _db.collection('parishes').doc(parishId).collection('churches').doc(churchId).update(data);
    // ignore: avoid_print
    print('[church-edit-debug] updateChurch($churchId) write completed.');
  }

  /// Display photo for a church's own page / Browse thumbnail - a single
  /// admin-curated photo, deliberately separate from the moderated
  /// `media` gallery (uploadMedia below): no pending/approved workflow,
  /// since this is the admin setting their own church's photo, not a
  /// visitor submitting one. Re-uploading overwrites the same storage
  /// path, so old photos don't pile up in Storage every time it's changed.
  /// Same XFile.readAsBytes()+putData() approach as uploadMedia - putFile
  /// doesn't work on Flutter web.
  Future<void> setChurchPhoto({
    required String parishId,
    required String churchId,
    required XFile file,
  }) async {
    final bytes = await file.readAsBytes();
    final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
    final storagePath = 'churches/$parishId/$churchId/photo.$ext';
    final ref = FirebaseStorage.instance.ref(storagePath);
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    final url = await ref.getDownloadURL();
    await _db.collection('parishes').doc(parishId).collection('churches').doc(churchId)
        .update({'photoUrl': url});
  }

  Future<void> updateChurchAccessibility(String parishId, String churchId, Map<String, dynamic> accessibility) async {
    await _db.collection('parishes').doc(parishId).collection('churches').doc(churchId)
        .update({'accessibility': accessibility});
  }

  Future<void> updateChurchAmenities(String parishId, String churchId, Map<String, dynamic> amenities) async {
    await _db.collection('parishes').doc(parishId).collection('churches').doc(churchId)
        .update({'amenities': amenities});
  }

  /// Deletes the church document itself only - Firestore doesn't cascade
  /// delete subcollections (services, notices, associations, and every
  /// other piece a church accumulates), so those would remain as orphaned
  /// data. A real, honest limitation worth knowing before deleting a
  /// church that's had real activity, not something silently handled.
  Future<void> deleteChurch(String parishId, String churchId) async {
    await _db.collection('parishes').doc(parishId).collection('churches').doc(churchId).delete();
  }

  // ---------- Event RSVP + capacity (accessibility seat booking) ----------
  // Deliberately count-based, not a visual seat chart - "reserved" is a
  // tag on a person's own RSVP, not a specific physical seat number. A
  // real seating chart is a much bigger feature; this answers the actual
  // question asked - how many are coming, how many need a guaranteed
  // accessible seat, and is the church full - without over-building.

  Future<void> rsvpToEvent({
    required String parishId, required String churchId, required String eventId,
    required String name, String? contactPhone,
    String? accessibilityNeed, // null | 'hearing' | 'vision' | 'mobility'
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw Exception('Sign in to RSVP');
    await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('events').doc(eventId)
        .collection('attendees').doc(uid)
        .set({
      'name': name,
      'contactPhone': contactPhone,
      'accessibilityNeed': accessibilityNeed,
      'seatTag': accessibilityNeed != null ? 'reserved' : null,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> cancelEventRsvp(String parishId, String churchId, String eventId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('events').doc(eventId)
        .collection('attendees').doc(uid).delete();
  }

  Future<bool> isRsvpedToEvent(String parishId, String churchId, String eventId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return false;
    final doc = await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('events').doc(eventId)
        .collection('attendees').doc(uid).get();
    return doc.exists;
  }

  /// Attendee count plus how many of those are reserved (accessibility)
  /// seats specifically - an admin planning for the day needs both
  /// numbers, not just a total.
  Future<Map<String, int>> getEventAttendanceSummary(String parishId, String churchId, String eventId) async {
    final snap = await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('events').doc(eventId)
        .collection('attendees').get();
    final reserved = snap.docs.where((d) => d.data()['seatTag'] == 'reserved').length;
    return {'total': snap.docs.length, 'reserved': reserved};
  }

  /// Admin-only detail view - who's coming and what they each need,
  /// not just the count.
  Future<List<Map<String, dynamic>>> getEventAttendees(String parishId, String churchId, String eventId) async {
    final snap = await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('events').doc(eventId)
        .collection('attendees').get();
    return snap.docs.map((d) => {'uid': d.id, ...d.data()}).toList();
  }

  // ---------- Schedule: services for a church, upcoming only ----------

  /// Returns this church's services in the given window. By default hides
  /// anything already in the past (for "what can I still attend" views like
  /// the map cards) - pass hidePast: false to show the full published week
  /// regardless of today's date (for the Horarium, which is meant to read
  /// like the printed bulletin, not just what's left to attend).
  Future<List<ServiceEntry>> getUpcomingServices(String parishId, String churchId, {int daysAhead = 7, bool hidePast = true}) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    // Full-week view starts from this week's Sunday, not from today, so
    // earlier days already passed this week still show in the Horarium.
    final startDate = hidePast ? today : today.subtract(Duration(days: now.weekday % 7));
    final endDate = startDate.add(Duration(days: daysAhead));
    final snap = await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('services')
        .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(startDate))
        .where('date', isLessThanOrEqualTo: Timestamp.fromDate(endDate))
        .orderBy('date')
        .get();

    final all = snap.docs.map((d) => ServiceEntry.fromFirestore(d.id, churchId, d.data())).toList();
    final filtered = hidePast ? all.where((s) => !s.isPast).toList() : all;
    return filtered..sort((a, b) => a.dateTime.compareTo(b.dateTime));
  }

  Future<List<ConfessionTime>> getConfessionTimes(String parishId, String churchId) async {
    final snap = await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('confessionTimes').get();
    return snap.docs.map((d) => ConfessionTime.fromFirestore(d.id, d.data())).toList();
  }

  Future<Parish> getParish(String parishId) async {
    final doc = await _db.collection('parishes').doc(parishId).get();
    return Parish.fromFirestore(doc.id, doc.data()!);
  }

  Future<void> setParishActive(String parishId, bool isActive) async {
    await _db.collection('parishes').doc(parishId).update({'isActive': isActive});
  }

  // 2026-12-25, project owner's own ask ("Do I have an option to hide
  // it?" re: the Christmas & New Year's Mass Times section) - same
  // single-field toggle shape as setParishActive just above.
  Future<void> setParishHideChristmasSection(String parishId, bool hide) async {
    await _db.collection('parishes').doc(parishId).update({'hideChristmasSection': hide});
  }

  /// Public-facing only, across every diocese/province at once - what lets
  /// Browse skip straight to the one parish that actually has real data
  /// while the rest are still placeholders, instead of making a visitor
  /// click through Province -> Diocese -> Parish to find the only one
  /// worth opening. Deliberately does NOT also require `hasChurch` like
  /// `getParishes` does - a parish can be "active" (ready to show) before
  /// its first church is even added, which is exactly today's state for
  /// St Jude Parish.
  Future<List<Map<String, dynamic>>> getActiveParishes() async {
    final snap = await _db.collection('parishes').where('isActive', isEqualTo: true).get();
    return snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  /// Every parish, id and name only - what the Super Admin Panel's role
  /// assignment dropdown actually needs to stay current as new parishes
  /// get created, rather than a hardcoded list that silently goes stale.
  Future<List<Map<String, String>>> getAllParishesFlat() async {
    final snap = await _db.collection('parishes').get();
    return snap.docs.map((d) => {'id': d.id, 'name': (d.data()['name'] as String?) ?? d.id}).toList();
  }

  /// Super Admin only, matching the rule - creating a brand new parish is
  /// a platform-level structural decision, unlike adding a second church
  /// within an existing parish, which any parish admin can already do.
  Future<String> addParish({
    required String dioceseId,
    required String name,
    String contactPhone = '',
    String contactEmail = '',
  }) async {
    final slug = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    final ref = await _db.collection('parishes').add({
      'dioceseId': dioceseId,
      'name': name,
      'slug': slug,
      'featureFlags': {'finances': false, 'shop': false, 'comments': true, 'associations': true},
      'contactPhone': contactPhone,
      'contactEmail': contactEmail,
      'socialLinks': <String, String>{},
    });
    return ref.id;
  }

  /// General fields only - deliberately doesn't touch featureFlags or
  /// bankDetails, which already have their own narrower, priest-gated
  /// methods (updateFinanceFlag, savePaymentGatewayConfig). Keeping this
  /// method to the fields the rule actually opens to any parish admin
  /// avoids it silently failing if a secretary tries to use it.
  // Round 9: facebookUrl/whatsappUrl added, same reasoning and same
  // null-means-leave-alone / empty-means-clear-via-FieldValue.delete()
  // convention as updateChurch's own copy of these two params above -
  // this method already existed but had never been wired to any real
  // edit screen (parish_detail_screen.dart had no "Edit this parish"
  // button until this round), so Parish's own Facebook/WhatsApp could
  // only ever be set by editing Firestore directly.
  // photoOverlayOpacity optional (2026-12-23, project owner's own ask:
  // "I want to be able add the banner for the parish") - same
  // leave-alone-unless-passed convention as facebookUrl/whatsappUrl/
  // websiteUrl just above; the photo itself is set separately via
  // setParishPhoto below, same split as Church's own updateChurch/
  // setChurchPhoto pair.
  Future<void> updateParish({
    required String parishId,
    required String name,
    String contactPhone = '',
    String contactEmail = '',
    String description = '',
    String? facebookUrl,
    String? whatsappUrl,
    String? websiteUrl,
    double? photoOverlayOpacity,
  }) async {
    await _db.collection('parishes').doc(parishId).update({
      'name': name,
      'contactPhone': contactPhone,
      'contactEmail': contactEmail,
      'description': description,
      if (facebookUrl != null) 'socialLinks.facebook': facebookUrl.trim().isEmpty ? FieldValue.delete() : facebookUrl.trim(),
      if (whatsappUrl != null) 'socialLinks.whatsapp': whatsappUrl.trim().isEmpty ? FieldValue.delete() : whatsappUrl.trim(),
      if (websiteUrl != null) 'socialLinks.website': websiteUrl.trim().isEmpty ? FieldValue.delete() : websiteUrl.trim(),
      if (photoOverlayOpacity != null) 'photoOverlayOpacity': photoOverlayOpacity,
    });
  }

  /// Same shape as setChurchPhoto above - see that one's own doc comment.
  Future<void> setParishPhoto({required String parishId, required XFile file}) async {
    final bytes = await file.readAsBytes();
    final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
    final storagePath = 'parishes/$parishId/photo.$ext';
    final ref = FirebaseStorage.instance.ref(storagePath);
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    final url = await ref.getDownloadURL();
    await _db.collection('parishes').doc(parishId).update({'photoUrl': url});
  }

  // 2026-12-24 - same separate-round-icon ask as setCountryIcon's own doc
  // comment, two levels up.
  Future<void> setParishIcon({required String parishId, required XFile file}) async {
    final bytes = await file.readAsBytes();
    final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
    final storagePath = 'parishes/$parishId/icon.$ext';
    final ref = FirebaseStorage.instance.ref(storagePath);
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    final url = await ref.getDownloadURL();
    await _db.collection('parishes').doc(parishId).update({'iconUrl': url});
  }

  /// Deletes the parish document itself only - same honest limitation as
  /// deleteChurch, at a larger scale: every church, course, product, and
  /// comment nested under this parish becomes orphaned data, not
  /// automatically cleaned up. The rule restricts this to Super Admin
  /// specifically because of that scale, not as a formality.
  Future<void> deleteParish(String parishId) async {
    await _db.collection('parishes').doc(parishId).delete();
  }

  Future<Map<String, dynamic>?> getDioceseLeadership(String dioceseId) async {
    final doc = await _db.collection('dioceses').doc(dioceseId).collection('leadership').doc('main').get();
    return doc.exists ? doc.data() : null;
  }

  Future<Map<String, dynamic>> getDioceseById(String dioceseId) async {
    final doc = await _db.collection('dioceses').doc(dioceseId).get();
    return {'id': doc.id, ...doc.data()!};
  }

  /// dioceseType drives the default bishopTitle when leadership is first
  /// set up ('archdiocese' -> 'Archbishop', 'diocese' -> 'Bishop'), but
  /// bishopTitle itself stays independently editable - a newly-elevated
  /// archdiocese can have an Apostolic Administrator temporarily, and
  /// that shouldn't be blocked by an assumption baked into the type.
  Future<String> addDiocese({
    required String provinceId,
    required String name,
    String dioceseType = 'diocese', // 'diocese' | 'archdiocese'
    String? metropolitanSeeId, // for a suffragan diocese, points to its archdiocese
  }) async {
    final ref = await _db.collection('dioceses').add({
      'provinceId': provinceId,
      'name': name,
      'dioceseType': dioceseType,
      'metropolitanSeeId': metropolitanSeeId,
    });
    return ref.id;
  }

  Future<void> updateDiocese({
    required String dioceseId,
    required String name,
    String dioceseType = 'diocese',
    String? metropolitanSeeId,
    double? photoOverlayOpacity,
  }) async {
    await _db.collection('dioceses').doc(dioceseId).update({
      'name': name,
      'dioceseType': dioceseType,
      'metropolitanSeeId': metropolitanSeeId,
      if (photoOverlayOpacity != null) 'photoOverlayOpacity': photoOverlayOpacity,
    });
  }

  /// Same shape as setProvincePhoto/setChurchPhoto - see those ones' own doc comments.
  Future<void> setDiocesePhoto({required String dioceseId, required XFile file}) async {
    final bytes = await file.readAsBytes();
    final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
    final storagePath = 'dioceses/$dioceseId/photo.$ext';
    final ref = FirebaseStorage.instance.ref(storagePath);
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    final url = await ref.getDownloadURL();
    await _db.collection('dioceses').doc(dioceseId).update({'photoUrl': url});
  }

  // 2026-12-24 - same separate-round-icon ask as setCountryIcon's own doc
  // comment, three levels up.
  Future<void> setDioceseIcon({required String dioceseId, required XFile file}) async {
    final bytes = await file.readAsBytes();
    final ext = file.name.contains('.') ? file.name.split('.').last : 'jpg';
    final storagePath = 'dioceses/$dioceseId/icon.$ext';
    final ref = FirebaseStorage.instance.ref(storagePath);
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    final url = await ref.getDownloadURL();
    await _db.collection('dioceses').doc(dioceseId).update({'iconUrl': url});
  }

  /// Every diocese below it (in the same province) loses its
  /// metropolitanSeeId reference if this was itself an archdiocese with
  /// suffragans pointing to it - not automatically cleaned up, same
  /// honest orphaned-reference caveat as deleting a parish or church.
  Future<void> deleteDiocese(String dioceseId) async {
    await _db.collection('dioceses').doc(dioceseId).delete();
  }

  /// The write side of DioceseLeadership - the model and the rule
  /// permitting this have existed the whole time; nothing could ever
  /// actually call it until now.
  Future<void> updateDioceseLeadership(String dioceseId, Map<String, dynamic> data) async {
    await _db.collection('dioceses').doc(dioceseId).collection('leadership').doc('main').set(data, SetOptions(merge: true));
  }

  Future<Map<String, dynamic>> getProvinceById(String provinceId) async {
    final doc = await _db.collection('provinces').doc(provinceId).get();
    return {'id': doc.id, ...doc.data()!};
  }

  Future<List<Map<String, dynamic>>> getPriests(String parishId) async {
    final snap = await _db.collection('parishes').doc(parishId).collection('priests').get();
    return snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  Future<Map<String, dynamic>> getPriest(String parishId, String priestId) async {
    final doc = await _db.collection('parishes').doc(parishId).collection('priests').doc(priestId).get();
    return {'id': doc.id, ...doc.data()!};
  }

  Future<void> addService({
    required String parishId,
    required String churchId,
    required DateTime date,
    required String time,
    required String type,
    required String language,
  }) async {
    final dateStr = '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final docId = '${dateStr}_$time';
    await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('services').doc(docId)
        .set({
      'date': Timestamp.fromDate(DateTime(date.year, date.month, date.day)),
      'time': time,
      'type': type,
      'language': language,
    });
  }

  /// A service's document id is derived from its own date+time (see
  /// addService above: `${dateStr}_$time`) - so changing either of those
  /// is a genuinely different id, not an in-place field update. Writes
  /// the new/changed entry FIRST, then only removes the old one if the
  /// id actually changed - never the other way round, so a failure
  /// partway through never loses the entry entirely (worst case is a
  /// harmless duplicate the admin can just delete, not a vanished Mass
  /// time). The project owner's own ask: "Be able to edit the service,
  /// the time and date even the language" - previously only Add/Delete
  /// existed, so changing anything meant deleting and re-adding by hand.
  Future<void> updateService({
    required String parishId,
    required String churchId,
    required String oldServiceId,
    required DateTime date,
    required String time,
    required String type,
    required String language,
  }) async {
    await addService(parishId: parishId, churchId: churchId, date: date, time: time, type: type, language: language);
    final dateStr = '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final newId = '${dateStr}_$time';
    if (newId != oldServiceId) {
      await deleteService(parishId, churchId, oldServiceId);
    }
  }

  Future<void> deleteService(String parishId, String churchId, String serviceId) async {
    await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('services').doc(serviceId)
        .delete();
  }

  /// Dotted field path updates only that one nested key, leaving the other
  /// featureFlags (shop, comments, associations) untouched.
  Future<void> updateFinanceFlag(String parishId, bool enabled) async {
    await _db.collection('parishes').doc(parishId).update({'featureFlags.finances': enabled});
  }

  /// Same walk-every-church pattern as getAllCommentsForParish, filtered
  /// to comment reports specifically - generic issue reports already have
  /// their own section (Reported Issues), this is just the comment-shaped
  /// subset of the same underlying reports collection.
  Future<List<Map<String, dynamic>>> getCommentReportsForParish(String parishId) async {
    final churchesSnap = await _db.collection('parishes').doc(parishId).collection('churches').get();
    final results = <Map<String, dynamic>>[];
    for (final churchDoc in churchesSnap.docs) {
      final reportsSnap = await churchDoc.reference.collection('reports')
          .where('reportType', isEqualTo: 'comment').orderBy('createdAt', descending: true).get();
      for (final r in reportsSnap.docs) {
        results.add({'id': r.id, 'churchId': churchDoc.id, 'churchName': churchDoc.data()['name'], ...r.data()});
      }
    }
    return results;
  }

  Future<List<Map<String, dynamic>>> getAllCommentsForParish(String parishId) async {
    final churchesSnap = await _db.collection('parishes').doc(parishId).collection('churches').get();
    final results = <Map<String, dynamic>>[];
    for (final churchDoc in churchesSnap.docs) {
      final commentsSnap = await churchDoc.reference.collection('comments').orderBy('createdAt', descending: true).get();
      for (final c in commentsSnap.docs) {
        results.add({'id': c.id, 'churchId': churchDoc.id, 'churchName': churchDoc.data()['name'], ...c.data()});
      }
    }
    return results;
  }

  Future<void> replyToComment({
    required String parishId,
    required String churchId,
    required String commentId,
    required String from,
    required String text,
  }) async {
    await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('comments').doc(commentId)
        .update({
      'reply': {'from': from, 'text': text, 'repliedAt': FieldValue.serverTimestamp()},
    });
  }
  Future<List<Map<String, dynamic>>> getMedia(String parishId, String churchId, {bool onlyApproved = true}) async {
    final snap = await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('media')
        .orderBy('uploadedAt', descending: true)
        .get();
    final all = snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
    if (!onlyApproved) return all;
    return all.where((m) => m['status'] == 'approved').toList();
  }

  /// Uses XFile.readAsBytes() + putData() rather than putFile(), since
  /// putFile doesn't work on Flutter web - this keeps the same upload code
  /// working across every platform without a separate web path.
  Future<void> uploadMedia({
    required String parishId,
    required String churchId,
    required XFile file,
    required String caption,
    required bool isVideo,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final uploaderName = FirebaseAuth.instance.currentUser?.displayName ?? 'Parish Admin';
    final bytes = await file.readAsBytes();
    final ext = file.name.contains('.') ? file.name.split('.').last : (isVideo ? 'mp4' : 'jpg');
    final storagePath = 'churches/$parishId/$churchId/media/${DateTime.now().millisecondsSinceEpoch}.$ext';
    final ref = FirebaseStorage.instance.ref(storagePath);
    await ref.putData(bytes, SettableMetadata(contentType: isVideo ? 'video/mp4' : 'image/jpeg'));
    final url = await ref.getDownloadURL();

    await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('media')
        .add({
      'kind': isVideo ? 'video' : 'image',
      'url': url,
      'caption': caption,
      'uploadedBy': uid,
      'uploadedByName': uploaderName,
      'uploadedAt': FieldValue.serverTimestamp(),
      'status': 'pending',
    });
  }

  /// Only the parish priest (or superAdmin) can change status - enforced
  /// server-side in firestore.rules, this is just the client call.
  Future<void> updateMediaStatus({
    required String parishId,
    required String churchId,
    required String mediaId,
    required String status,
  }) async {
    await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('media').doc(mediaId)
        .update({'status': status});
  }

  Future<List<Map<String, dynamic>>> getPrayers(String parishId, String churchId) async {
    final snap = await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('prayers').get();
    return snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  Future<void> addPrayer({
    required String parishId,
    required String churchId,
    required String title,
    required String text,
    String language = 'EN',
  }) async {
    await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('prayers')
        .doc(title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-'))
        .set({'title': title, 'text': text, 'language': language});
  }

  Future<void> deletePrayer(String parishId, String churchId, String prayerId) async {
    await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('prayers').doc(prayerId)
        .delete();
  }

  Future<Map<String, dynamic>?> getSongByNumber(String parishId, String churchId, int number) async {
    final snap = await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('songs')
        .where('number', isEqualTo: number)
        .limit(1)
        .get();
    if (snap.docs.isEmpty) return null;
    return {'id': snap.docs.first.id, ...snap.docs.first.data()};
  }

  Future<List<Map<String, dynamic>>> getSongs(String parishId, String churchId) async {
    final snap = await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('songs')
        .orderBy('number')
        .get();
    return snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  Future<void> addSong({
    required String parishId,
    required String churchId,
    required int number,
    required String title,
    String? hymnal,
    String language = 'EN',
    String? lyrics,
  }) async {
    await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('songs')
        .doc('song-$number')
        .set({
      'number': number,
      'title': title,
      'hymnal': hymnal,
      'language': language,
      'lyrics': lyrics,
    });
  }

  Future<void> deleteSong(String parishId, String churchId, String songId) async {
    await _db
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('songs').doc(songId)
        .delete();
  }

  Future<String?> getReadingNote(String date) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    final doc = await _db.collection('users').doc(uid).collection('readingNotes').doc(date).get();
    return doc.data()?['text'] as String?;
  }

  Future<void> saveReadingNote(String date, String text) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw Exception('Sign in to add a note');
    await _db.collection('users').doc(uid).collection('readingNotes').doc(date).set({
      'text': text,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Free, no-key Church Calendar API - tells us which saint/feast is
  /// celebrated on a date. Picks the highest-ranked celebration with an
  /// actual title (an ordinary weekday often has an empty-title "ferial"
  /// entry alongside an optional memorial - we want the memorial).
  Future<String?> getSaintOfDay(DateTime date) async {
    final url = Uri.parse(
        'http://calapi.inadiutorium.cz/api/v0/en/calendars/general-en/${date.year}/${date.month}/${date.day}');
    try {
      final response = await http.get(url).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body);
      final celebrations = (data['celebrations'] as List<dynamic>? ?? [])
          .where((c) => (c['title'] as String? ?? '').isNotEmpty)
          .toList();
      if (celebrations.isEmpty) return null;
      celebrations.sort((a, b) => (a['rank_num'] as num).compareTo(b['rank_num'] as num));
      return celebrations.first['title'] as String;
    } catch (_) {
      return null; // API hiccup - the day's readings still work fine without this
    }
  }

  /// Only a handful of saints have real curated profiles - matches the
  /// day's celebration title against each curated saint's key phrase.
  /// Looks up a saint by fixed calendar date (MM-DD), entirely from our own
  /// data - no network call. Replaces the earlier live-API approach, which
  /// also solves the mixed-content risk that API carried once deployed to
  /// HTTPS, since there's simply no HTTP call being made anymore.
  Future<Map<String, dynamic>?> getSaintByMonthDay(String monthDay) async {
    final snap = await _db.collection('saints').where('feastMonthDay', isEqualTo: monthDay).limit(1).get().timeout(
      const Duration(seconds: 10),
      onTimeout: () => throw Exception('Timed out looking up the saint for $monthDay - check your connection or Firebase config.'),
    );
    if (snap.docs.isEmpty) return null;
    return {'id': snap.docs.first.id, ...snap.docs.first.data()};
  }

  Future<Map<String, dynamic>?> getCuratedSaintInfo(String celebrationTitle) async {
    final snap = await _db.collection('saints').get();
    for (final doc in snap.docs) {
      final matchPhrase = doc.data()['matchPhrase'] as String? ?? '';
      if (matchPhrase.isNotEmpty && celebrationTitle.toLowerCase().contains(matchPhrase.toLowerCase())) {
        return {'id': doc.id, ...doc.data()};
      }
    }
    return null;
  }
}
