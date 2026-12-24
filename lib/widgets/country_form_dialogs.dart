import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/firestore_service.dart';
import '../theme/app_theme.dart';

/// "Add" / "Edit this country" - same reasoning as showProvinceFormDialog
/// one level down (see that file's own doc comment): the same photo-
/// picker/live-preview/darken-slider block showChurchFormDialog/
/// showParishFormDialog/showProvinceFormDialog already have, for the top
/// of the whole hierarchy. Reached from browse_screen.dart's own
/// _CountryListScreen - a country has no detail page of its own (see
/// FirestoreService.setCountryPhoto's own doc comment), so this photo
/// shows as that row's own thumbnail there rather than a full header
/// banner.
///
/// 2026-12-24, project owner's own report: there was no way to add a
/// NEW country at all, only edit an existing one - [country] null (the
/// "Add Country" call site) is the same nullable-[existing] pattern
/// showChurchFormDialog already uses, just with the field named for what
/// it holds here.
Future<void> showCountryFormDialog(
  BuildContext context, {
  Map<String, dynamic>? country,
  required VoidCallback onSaved,
}) async {
  final isEdit = country != null;
  final nameCtrl = TextEditingController(text: country?['name'] ?? '');
  XFile? pickedPhoto;
  Uint8List? pickedPhotoBytes;
  final existingPhotoUrl = country?['photoUrl'] as String?;
  double overlayOpacity = (country?['photoOverlayOpacity'] as num?)?.toDouble() ?? 0.35;
  bool saving = false;

  await showDialog(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        backgroundColor: AppColors.paper,
        title: Text(isEdit ? 'Edit Country' : 'Add Country', style: const TextStyle(fontFamily: appSerif, fontSize: 18)),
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
              const Center(child: Padding(padding: EdgeInsets.only(top: 4, bottom: 10), child: Text('Tap to add/change thumbnail photo (optional)', style: TextStyle(fontSize: 11, color: Colors.black45)))),
              if (pickedPhotoBytes != null || existingPhotoUrl != null) ...[
                const Text('Darken photo', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                Slider(
                  value: overlayOpacity,
                  min: 0.0, max: 0.7, divisions: 14,
                  activeColor: AppColors.brass,
                  label: '${(overlayOpacity * 100).round()}%',
                  onChanged: (v) => setDialogState(() => overlayOpacity = v),
                ),
                const SizedBox(height: 6),
              ],
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Country name')),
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
                final countryId = isEdit
                    ? country['id'] as String
                    : await FirestoreService().addCountry(nameCtrl.text.trim());
                // addCountry (above) already sets the name on a brand new
                // country, but not the overlay opacity - calling this either
                // way, instead of only when isEdit, keeps a custom slider
                // value on a new country (one picked a photo for) from
                // being silently dropped.
                await FirestoreService().updateCountry(
                  countryId,
                  nameCtrl.text.trim(),
                  photoOverlayOpacity: overlayOpacity,
                );
                if (pickedPhoto != null) {
                  await FirestoreService().setCountryPhoto(countryId: countryId, file: pickedPhoto!);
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
