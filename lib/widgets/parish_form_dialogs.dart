import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/parish.dart';
import '../services/firestore_service.dart';
import '../theme/app_theme.dart';

/// "Edit this parish" - round 9, project owner's own ask ("URL Links and
/// ability to edit"). Parish never had an edit form at all before this -
/// FirestoreService().updateParish() already existed (added earlier for
/// name/contactPhone/contactEmail) but nothing in the app actually called
/// it, so a parish's own contact details and social links could only ever
/// be changed by editing Firestore directly. Deliberately scoped to just
/// the general fields updateParish's own rule-abiding comment already
/// covers (name, contact info, social links) - NOT featureFlags or
/// bankDetails, which already have their own narrower, priest-gated
/// screens (see firestore.rules' own comment on the parish update rule).
///
/// Same shape as showChurchFormDialog in church_form_dialogs.dart
/// (the closest existing pattern).
///
/// 2026-12-23, project owner's own ask ("I want to be able add the
/// banner for the parish, So please have that option even on parish
/// page"): added the same photo-picker/live-preview/darken-slider block
/// showChurchFormDialog already has, word for word - see that file's own
/// comments for why each piece is there (the slider in particular, so the
/// white title text parish_detail_screen.dart's own header draws on top
/// of this photo stays readable).
Future<void> showParishFormDialog(
  BuildContext context, {
  required Parish parish,
  required VoidCallback onSaved,
}) async {
  final nameCtrl = TextEditingController(text: parish.name);
  final phoneCtrl = TextEditingController(text: parish.contactPhone);
  final emailCtrl = TextEditingController(text: parish.contactEmail);
  final descriptionCtrl = TextEditingController(text: parish.description);
  final websiteCtrl = TextEditingController(text: parish.socialLinks['website'] ?? '');
  final facebookCtrl = TextEditingController(text: parish.socialLinks['facebook'] ?? '');
  final whatsappCtrl = TextEditingController(text: waNumberFromStored(parish.socialLinks['whatsapp'] ?? ''));
  // Picked here, uploaded after the parish doc itself is saved below -
  // same two-step reasoning as showChurchFormDialog's own copy of these.
  XFile? pickedPhoto;
  Uint8List? pickedPhotoBytes;
  final existingPhotoUrl = parish.photoUrl;
  double overlayOpacity = parish.photoOverlayOpacity;
  bool saving = false;

  await showDialog(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        backgroundColor: AppColors.paper,
        title: const Text('Edit Parish', style: TextStyle(fontFamily: appSerif, fontSize: 18)),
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
                        // same idea as the real header on the parish's own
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
              const Center(child: Padding(padding: EdgeInsets.only(top: 4, bottom: 10), child: Text('Tap to add/change banner photo (optional)', style: TextStyle(fontSize: 11, color: Colors.black45)))),
              if (pickedPhotoBytes != null || existingPhotoUrl != null) ...[
                const Text('Darken photo (so the title text stays readable)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                Slider(
                  value: overlayOpacity,
                  min: 0.0, max: 0.7, divisions: 14,
                  activeColor: AppColors.brass,
                  label: '${(overlayOpacity * 100).round()}%',
                  onChanged: (v) => setDialogState(() => overlayOpacity = v),
                ),
                const SizedBox(height: 6),
              ],
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Parish name')),
              TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Contact phone (optional)')),
              TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Contact email (optional)')),
              TextField(
                controller: descriptionCtrl,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Description (optional)', hintText: 'A short "about this parish" blurb shown on its page'),
              ),
              TextField(controller: websiteCtrl, decoration: const InputDecoration(labelText: 'Website link (optional)', hintText: 'https://...')),
              TextField(controller: facebookCtrl, decoration: const InputDecoration(labelText: 'Facebook page link (optional)', hintText: 'https://facebook.com/...')),
              TextField(controller: whatsappCtrl, decoration: const InputDecoration(labelText: 'WhatsApp number (optional)', hintText: 'e.g. 082 123 4567 - can differ from the contact phone above')),
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  "Every church in this parish shares these automatically unless it has its own set (see each church's own Edit form).",
                  style: TextStyle(fontSize: 11, color: Colors.black45, fontStyle: FontStyle.italic),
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
              if (nameCtrl.text.trim().isEmpty) return;
              setDialogState(() => saving = true);
              try {
                await FirestoreService().updateParish(
                  parishId: parish.id,
                  name: nameCtrl.text.trim(),
                  contactPhone: phoneCtrl.text.trim(),
                  contactEmail: emailCtrl.text.trim(),
                  description: descriptionCtrl.text.trim(),
                  facebookUrl: facebookCtrl.text.trim(),
                  whatsappUrl: waLinkFromInput(whatsappCtrl.text),
                  websiteUrl: websiteCtrl.text.trim(),
                  photoOverlayOpacity: overlayOpacity,
                );
                if (pickedPhoto != null) {
                  await FirestoreService().setParishPhoto(parishId: parish.id, file: pickedPhoto!);
                }
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                onSaved();
              } catch (e) {
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text('Could not save: $e')));
                  setDialogState(() => saving = false);
                }
              }
            },
            child: saving
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Save'),
          ),
        ],
      ),
    ),
  );
}
