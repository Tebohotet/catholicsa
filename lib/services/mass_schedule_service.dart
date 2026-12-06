import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/church.dart';
import '../models/mass_schedule_template.dart';
import 'firestore_service.dart';

/// Recurring weekly Mass/Communion Service templates, with optional
/// Summer/Winter-style seasonal date ranges - see mass_schedule_
/// template.dart for the full reasoning and the project owner's own
/// request this answers.
///
/// `getUpcomingServicesWithTemplates` is the one new thing every screen
/// that shows a church's Mass times should call instead of the plain
/// `getUpcomingServices` (which still exists, completely unchanged, and
/// is what this method itself calls internally to find real one-off
/// entries) - it adds in whatever a church's active templates generate
/// for the requested window, skipping any date that already has a real
/// `ServiceEntry` (an edit, an addition, or an explicit "Cancelled" -
/// see the new option on Add/Edit Service), so one week can always be
/// changed or called off without touching the recurring template.
extension MassScheduleService on FirestoreService {
  FirebaseFirestore get _mssDb => FirebaseFirestore.instance;

  Future<List<MassScheduleTemplate>> getScheduleTemplates(String parishId, String churchId) async {
    final snap = await _mssDb
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('scheduleTemplates').get();
    return snap.docs.map((d) => MassScheduleTemplate.fromFirestore(d.id, churchId, d.data())).toList();
  }

  Future<void> addScheduleTemplate(String parishId, String churchId, MassScheduleTemplate template) async {
    await _mssDb
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('scheduleTemplates').add(template.toFirestore());
  }

  Future<void> updateScheduleTemplate(String parishId, String churchId, String templateId, MassScheduleTemplate template) async {
    await _mssDb
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('scheduleTemplates').doc(templateId)
        .set(template.toFirestore());
  }

  Future<void> deleteScheduleTemplate(String parishId, String churchId, String templateId) async {
    await _mssDb
        .collection('parishes').doc(parishId)
        .collection('churches').doc(churchId)
        .collection('scheduleTemplates').doc(templateId)
        .delete();
  }

  /// This church's real one-off services (same as getUpcomingServices)
  /// PLUS whatever its active recurring templates generate for the same
  /// window, for any date not already covered by a real entry. See the
  /// class doc comment above.
  Future<List<ServiceEntry>> getUpcomingServicesWithTemplates(String parishId, String churchId, {int daysAhead = 7, bool hidePast = true}) async {
    final real = await getUpcomingServices(parishId, churchId, daysAhead: daysAhead, hidePast: hidePast);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    // Same window math as getUpcomingServices itself - kept in sync
    // deliberately rather than asking that method to also return its
    // own window, since this is the one other place that needs it.
    final startDate = hidePast ? today : today.subtract(Duration(days: now.weekday % 7));
    final endDate = startDate.add(Duration(days: daysAhead));

    // Any date a real entry already exists on is fully "claimed" - no
    // template generates anything for that date, whatever time the real
    // entry is at. That's a deliberate, simple rule: once an admin has
    // entered *anything* for a given date, the template steps aside for
    // that date entirely, rather than trying to guess whether the real
    // entry was meant to replace, add to, or cancel the usual pattern.
    final overriddenDates = real.map((s) => DateTime(s.date.year, s.date.month, s.date.day)).toSet();

    final templates = await getScheduleTemplates(parishId, churchId);
    final synthesized = <ServiceEntry>[];
    if (templates.isNotEmpty) {
      for (var d = startDate; !d.isAfter(endDate); d = d.add(const Duration(days: 1))) {
        if (overriddenDates.contains(d)) continue;
        for (final t in templates) {
          if (!t.appliesOn(d)) continue;
          final dateKey = '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
          synthesized.add(ServiceEntry(
            id: 'template_${t.id}_$dateKey',
            churchId: churchId,
            date: d,
            time: t.time,
            type: t.type,
            language: t.language,
            notes: t.notes,
          ));
        }
      }
    }

    final merged = [...real, ...synthesized];
    final filtered = hidePast ? merged.where((s) => !s.isPast).toList() : merged;
    return filtered..sort((a, b) => a.dateTime.compareTo(b.dateTime));
  }
}
