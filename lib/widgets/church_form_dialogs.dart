import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show GeoPoint;
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import '../models/church.dart';
import '../services/firestore_service.dart';
import '../theme/app_theme.dart';
import 'location_picker_map.dart';

/// The "Add Church" / "Edit Church" dialog - originally lived only inside
/// AdminPanelScreen, pulled out here so it can ALSO open directly from
/// ParishDetailScreen (add) and ChurchDetailScreen (edit). That's the
/// whole point: an admin looking at their own parish or church page
/// shouldn't have to leave it and go hunting for the separate Admin
/// Panel just to fix a name or address - the same idea as the Readings
/// screen's inline edit button.
///
/// [onSaved] is called with the affected church's id once the write
/// succeeds, so each caller can refresh whatever it's showing (a
/// churches list, or the single church page currently open) however
/// makes sense for it - this file doesn't assume which.
Future<void> showChurchFormDialog(
  BuildContext context, {
  required String parishId,
  Church? existing,
  required void Function(String churchId) onSaved,
}) async {
  final isEdit = existing != null;
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final addressCtrl = TextEditingController(text: existing?.address ?? '');
  final phoneCtrl = TextEditingController(text: existing?.contactPhone ?? '');
  final emailCtrl = TextEditingController(text: existing?.contactEmail ?? '');
  // Round 9, project owner's own ask ("URL Links and ability to edit") -
  // these two previously had no edit UI anywhere, on Church or Parish;
  // see updateChurch's own comment in firestore_service.dart for the
  // leave-alone/clear convention these feed into. Only shown for an
  // existing church below (isEdit) - a brand new church doesn't have
  // its own yet and normally just shows the parish's (see church_detail_
  // screen.dart's fallback), so there's nothing useful to type here on
  // Add.
  final facebookCtrl = TextEditingController(text: existing?.socialLinks['facebook'] ?? '');
  final whatsappCtrl = TextEditingController(text: waNumberFromStored(existing?.socialLinks['whatsapp'] ?? ''));
  final capacityCtrl = TextEditingController(text: existing?.seatingCapacity?.toString() ?? '');
  final historyCtrl = TextEditingController(text: existing?.history ?? '');
  String buildingType = existing?.buildingType ?? 'Church';
  // Picked here, uploaded after the church doc itself is saved below - a
  // brand new church doesn't have a churchId (so nowhere to upload to)
  // until addChurch() returns one. existingPhotoUrl just reflects what's
  // already there until/unless a new photo is picked.
  XFile? pickedPhoto;
  Uint8List? pickedPhotoBytes;
  String? existingPhotoUrl = existing?.photoUrl;
  // (0,0) is the "not set yet" sentinel addChurch/the Church model use
  // (see firestore_service.dart's addChurch doc comment) - only treat an
  // existing church's geopoint as real if it isn't that sentinel.
  GeoPoint? pickedGeopoint = (existing != null && !(existing.geopoint.latitude == 0 && existing.geopoint.longitude == 0))
      ? existing.geopoint
      : null;
  bool gettingLocation = false;
  // How much the header photo gets darkened on the church's own page, so
  // the white name/address text on top of it stays readable - some
  // photos are already dark and barely need it, some are bright and
  // wash the text out without it. Live-previewed on the thumbnail below.
  double overlayOpacity = existing?.photoOverlayOpacity ?? 0.35;
  bool saving = false;

  // 2026-12-24 - root cause of "Edit freezes" (confirmed from the project
  // owner's own browser error log, not guessed at): a church with an
  // existing photo was starting that NetworkImage's download at the exact
  // same moment this dialog's own open animation (AnimatedPadding, inside
  // Dialog/AlertDialog) began. When the image's bytes finished decoding
  // mid-animation, Flutter tried to repaint a render box that hadn't
  // settled from the open transition yet - "Cannot hit test a render box
  // with no size", then every frame after that threw the same mouse-
  // tracker assertion again, which is what "frozen" actually was: not a
  // hang, a crash loop with nothing visibly drawn. Add rarely showed this
  // because a brand new church usually has no photo yet - nothing to race.
  // Fix: finish loading the photo BEFORE this dialog opens at all, so by
  // the time its animation starts the image is already decoded and sitting
  // in Flutter's cache - nothing arrives mid-transition to collide with.
  // A slow/broken connection here just makes the dialog take a moment
  // longer to open, never something that can crash it.
  //
  // 2026-12-24 follow-up - the project owner's own report, same day: Edit
  // stopped crashing, but now sometimes doesn't open AT ALL. Cause: the
  // original fix above awaited precacheImage with no time limit - that's
  // fine for an image that eventually errors (the catch below already
  // handled that), but a request that just hangs (never succeeds, never
  // throws - a slow connection, a flaky dev-server proxy, anything that
  // stalls instead of failing outright) left this whole function stuck
  // waiting forever, so the Edit button looked like it did nothing - worse
  // than the freeze this was fixing, since at least that one visibly
  // opened. A timeout turns "stuck forever" into "gives up after a few
  // seconds and opens the dialog anyway, same as any other broken photo" -
  // same pattern already used for the external calendar fetch in
  // firestore_service.dart.
  if (existingPhotoUrl != null) {
    try {
      await precacheImage(NetworkImage(existingPhotoUrl), context)
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Image failed to load, or didn't finish in time - same as any other
      // broken photo URL elsewhere in the app, just show the dialog
      // without it rather than block opening it indefinitely.
    }
    if (!context.mounted) return;
  }

  await showDialog(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        backgroundColor: AppColors.paper,
        title: Text(isEdit ? 'Edit Church' : 'Add Church', style: const TextStyle(fontFamily: appSerif, fontSize: 18)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: GestureDetector(
                  onTap: () async {
                    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
                    if (picked == null) return;
                    final bytes = await picked.readAsBytes();
                    setDialogState(() {
                      pickedPhoto = picked;
                      pickedPhotoBytes = bytes;
                    });
                  },
                  child: Container(
                    width: 96, height: 96,
                    decoration: BoxDecoration(
                      color: AppColors.paperDark,
                      borderRadius: BorderRadius.circular(12),
                      image: pickedPhotoBytes != null
                          ? DecorationImage(image: MemoryImage(pickedPhotoBytes!), fit: BoxFit.cover)
                          : (existingPhotoUrl != null ? DecorationImage(image: NetworkImage(existingPhotoUrl), fit: BoxFit.cover) : null),
                    ),
                    child: (pickedPhotoBytes == null && existingPhotoUrl == null)
                        ? const Icon(Icons.add_a_photo_outlined, color: AppColors.stone)
                        // Live preview of the "Darken photo" slider below -
                        // same idea as the real header on the church's own
                        // page, just small, so the admin can see straight
                        // away whether the text on top would stay readable.
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              alignment: Alignment.bottomCenter,
                              color: Colors.black.withValues(alpha: overlayOpacity),
                              padding: const EdgeInsets.only(bottom: 4),
                              child: const Text('Aa', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                            ),
                          ),
                  ),
                ),
              ),
              const Center(child: Padding(padding: EdgeInsets.only(top: 4, bottom: 10), child: Text('Tap to add/change photo (optional)', style: TextStyle(fontSize: 11, color: Colors.black45)))),
              if (pickedPhotoBytes != null || existingPhotoUrl != null) ...[
                const Text('Darken photo (so the name/address text stays readable)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                Slider(
                  value: overlayOpacity,
                  min: 0.0, max: 0.7, divisions: 14,
                  activeColor: AppColors.brass,
                  label: '${(overlayOpacity * 100).round()}%',
                  onChanged: (v) => setDialogState(() => overlayOpacity = v),
                ),
                const SizedBox(height: 6),
              ],
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Church name', hintText: 'e.g. St Jude Catholic Church')),
              TextField(controller: addressCtrl, decoration: const InputDecoration(labelText: 'Address')),
              TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Contact phone (optional)')),
              TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Contact email (optional)')),
              if (isEdit) ...[
                TextField(controller: facebookCtrl, decoration: const InputDecoration(labelText: 'Facebook page link (optional)', hintText: 'https://facebook.com/...')),
                TextField(controller: whatsappCtrl, decoration: const InputDecoration(labelText: 'WhatsApp number (optional)', hintText: 'e.g. 082 123 4567 - can differ from the contact phone above')),
                const Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: Text(
                    "Leave either blank to use the parish's own instead, once this church's own is cleared.",
                    style: TextStyle(fontSize: 11, color: Colors.black45, fontStyle: FontStyle.italic),
                  ),
                ),
              ],
              TextField(controller: capacityCtrl, decoration: const InputDecoration(labelText: 'Seating capacity (optional)', hintText: 'e.g. 250'), keyboardType: TextInputType.number),
              TextField(controller: historyCtrl, maxLines: 4, decoration: const InputDecoration(labelText: 'History (optional)', hintText: 'A short history of the church - when it was founded, notable events, etc.')),
              const SizedBox(height: 10),
              const Text('Building type', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              DropdownButton<String>(
                value: buildingType, isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'Church', child: Text('Church')),
                  DropdownMenuItem(value: 'Cathedral', child: Text('Cathedral')),
                  DropdownMenuItem(value: 'Basilica', child: Text('Basilica')),
                  DropdownMenuItem(value: 'Convent', child: Text('Convent')),
                  DropdownMenuItem(value: 'Chapel', child: Text('Chapel')),
                ],
                onChanged: (v) => setDialogState(() => buildingType = v!),
              ),
              const SizedBox(height: 10),
              // Same Geolocator flow as AdminPanelScreen's "I'm at the
              // church - use this location" button (see
              // _ChurchVerificationSection._useCurrentLocation) - just
              // reachable right here too, so adding/editing a church and
              // setting its real GPS can be one step instead of two when
              // you're standing at the location anyway. That separate
              // Admin Panel button still exists for setting it later, if
              // you're entering the church's details from a desk instead.
              Row(
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.brass, side: const BorderSide(color: AppColors.brass), minimumSize: const Size(0, 32)),
                    onPressed: gettingLocation ? null : () async {
                      setDialogState(() => gettingLocation = true);
                      try {
                        if (!await Geolocator.isLocationServiceEnabled()) {
                          throw 'Turn on Location Services on this device first.';
                        }
                        var permission = await Geolocator.checkPermission();
                        if (permission == LocationPermission.denied) {
                          permission = await Geolocator.requestPermission();
                        }
                        if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
                          throw 'Location permission was denied.';
                        }
                        final pos = await Geolocator.getCurrentPosition();
                        setDialogState(() => pickedGeopoint = GeoPoint(pos.latitude, pos.longitude));
                      } catch (e) {
                        if (dialogContext.mounted) {
                          ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text('Could not get location: $e')));
                        }
                      } finally {
                        setDialogState(() => gettingLocation = false);
                      }
                    },
                    icon: gettingLocation
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.my_location, size: 16),
                    label: Text(gettingLocation ? 'Getting location...' : "I'm here now - use this location", style: const TextStyle(fontSize: 12)),
                  ),
                  if (pickedGeopoint != null) ...[
                    const SizedBox(width: 8),
                    const Icon(Icons.check_circle, size: 16, color: AppColors.sage),
                  ],
                ],
              ),
              // Shows the point that's about to be saved on an actual map,
              // right here, instead of just trusting whatever the device's
              // GPS returned - the project owner reported a church saved
              // with a location that sent visitors' "Get Directions" to
              // the wrong building entirely. Also doubles as a manual way
              // to set/fix the location by tapping, for when nobody's
              // standing at the church to use the button above (there was
              // previously no way to do that at all). Tapping "I'm here
              // now" above re-centres this map on the fresh GPS fix.
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: LocationPickerMap(
                  initialLat: pickedGeopoint?.latitude,
                  initialLng: pickedGeopoint?.longitude,
                  onChanged: (lat, lng) => setDialogState(() => pickedGeopoint = GeoPoint(lat, lng)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  pickedGeopoint != null
                      ? 'Location set - it\'ll show on the Map once saved. Accessibility details and amenities can still be added afterward from the Admin Panel.'
                      : 'GPS is optional here - some churches aren\'t in a known location yet. Skip it and the church still gets listed in Browse; set it later from the Admin Panel once someone can stand at the actual building.',
                  style: const TextStyle(fontSize: 11, color: Colors.black45, fontStyle: FontStyle.italic),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
            onPressed: saving ? null : () async {
              if (nameCtrl.text.trim().isEmpty || addressCtrl.text.trim().isEmpty) return;
              final capacity = int.tryParse(capacityCtrl.text.trim());
              // Was previously fire-and-forget while the dialog just sat
              // there looking frozen - the project owner specifically
              // reported "when I add a picture, load, not just freeze."
              // This button now visibly shows it's working, covering both
              // the Firestore write and (when a new photo was picked) the
              // Storage upload that follows it, which is the slower part.
              setDialogState(() => saving = true);
              try {
                if (isEdit) {
                  await FirestoreService().updateChurch(
                    parishId: parishId, churchId: existing.id,
                    name: nameCtrl.text.trim(), address: addressCtrl.text.trim(),
                    geopoint: pickedGeopoint,
                    contactPhone: phoneCtrl.text.trim(), contactEmail: emailCtrl.text.trim(),
                    buildingType: buildingType, seatingCapacity: capacity,
                    photoOverlayOpacity: overlayOpacity,
                    history: historyCtrl.text.trim(),
                    facebookUrl: facebookCtrl.text.trim(),
                    whatsappUrl: waLinkFromInput(whatsappCtrl.text),
                  );
                  if (pickedPhoto != null) {
                    await FirestoreService().setChurchPhoto(parishId: parishId, churchId: existing.id, file: pickedPhoto!);
                  }
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  onSaved(existing.id);
                } else {
                  final newId = await FirestoreService().addChurch(
                    parishId: parishId,
                    name: nameCtrl.text.trim(), address: addressCtrl.text.trim(),
                    geopoint: pickedGeopoint,
                    contactPhone: phoneCtrl.text.trim(), contactEmail: emailCtrl.text.trim(),
                    buildingType: buildingType, seatingCapacity: capacity,
                    photoOverlayOpacity: overlayOpacity,
                    history: historyCtrl.text.trim(),
                  );
                  if (pickedPhoto != null) {
                    await FirestoreService().setChurchPhoto(parishId: parishId, churchId: newId, file: pickedPhoto!);
                  }
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  onSaved(newId);
                }
              } catch (e) {
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text('Could not save: $e')));
                  setDialogState(() => saving = false);
                }
              }
            },
            child: saving
                ? const SizedBox(
                    width: 16, height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : Text(isEdit ? 'Save' : 'Add Church'),
          ),
        ],
      ),
    ),
  );
}

/// Same reasoning as showChurchFormDialog above - deliberately minimal,
/// for a school hall or community hall used for Mass occasionally,
/// sometimes only once. Name, address, capacity, and basic accessibility
/// notes are the only real questions; everything heavier (building
/// type, verification, church history) genuinely doesn't apply here
/// and isn't asked.
Future<void> showVenueFormDialog(
  BuildContext context, {
  required String parishId,
  required void Function(String churchId) onSaved,
}) async {
  final nameCtrl = TextEditingController();
  final addressCtrl = TextEditingController();
  final capacityCtrl = TextEditingController();
  final accessibilityNotesCtrl = TextEditingController();

  await showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.paper,
      title: const Text('Add Mass Venue', style: TextStyle(fontFamily: appSerif, fontSize: 18)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('For a school hall, community hall, or similar - not a full parish church.', style: TextStyle(fontSize: 11, color: Colors.black45, fontStyle: FontStyle.italic)),
            const SizedBox(height: 10),
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Venue name', hintText: 'e.g. Vredenburg Primary School Hall')),
            TextField(controller: addressCtrl, decoration: const InputDecoration(labelText: 'Address')),
            TextField(controller: capacityCtrl, decoration: const InputDecoration(labelText: 'How many people can it seat?', hintText: 'e.g. 80'), keyboardType: TextInputType.number),
            TextField(controller: accessibilityNotesCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Accessibility notes (optional)', hintText: 'e.g. Ramp at side entrance, no steps')),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
          onPressed: () async {
            if (nameCtrl.text.trim().isEmpty || addressCtrl.text.trim().isEmpty) return;
            final newId = await FirestoreService().addChurch(
              parishId: parishId,
              name: nameCtrl.text.trim(), address: addressCtrl.text.trim(),
              seatingCapacity: int.tryParse(capacityCtrl.text.trim()),
              venueType: 'venue',
            );
            if (accessibilityNotesCtrl.text.trim().isNotEmpty) {
              await FirestoreService().updateChurchAccessibility(parishId, newId, {
                'wheelchairAccessible': 'unknown',
                'steps': 'unknown',
                'hasRamp': false,
                'accessibleParking': false,
                'hasAccessibleToilet': false,
                'notes': accessibilityNotesCtrl.text.trim(),
                'assistanceContactPhone': null,
              });
            }
            if (dialogContext.mounted) Navigator.pop(dialogContext);
            onSaved(newId);
          },
          child: const Text('Add Venue'),
        ),
      ],
    ),
  );
}
