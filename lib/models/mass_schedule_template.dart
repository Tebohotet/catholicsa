/// A recurring weekly Mass/Communion Service pattern for one church -
/// "Mass every Sunday at 07:30" - instead of the project owner having
/// to re-add the same entry by hand every single week. Project owner's
/// own ask (2026-12-06): "How do I make the mass times be kept Constant
/// and repeat unless they are off, like if the mass is always at 7:30
/// during Summer but during winter it starts at 11:00 lets make that
/// possible."
///
/// [seasonStartMonth]/[seasonStartDay]/[seasonEndMonth]/[seasonEndDay]
/// are all nullable together - null means this template applies all
/// year round. Set them to restrict a template to part of the year (so
/// a Winter 11:00 template and a separate Summer 07:30 template can
/// cover the same day of week without conflicting) - deliberately
/// month+day only, with no year, so "1 Nov - 28 Feb" keeps meaning the
/// same thing every year without ever needing to be re-entered, and a
/// range that wraps across New Year's (start month/day numerically
/// after end month/day) is handled correctly by [appliesOn].
///
/// This does NOT write out a real `ServiceEntry` document for every
/// future week - see `FirestoreService.getUpcomingServicesWithTemplates`
/// in `mass_schedule_service.dart`, which synthesizes occurrences from
/// these templates on read, for whatever window is actually being
/// displayed. A real one-off `ServiceEntry` already saved for a given
/// date (an explicit edit, addition, or a "Cancelled" entry - see the
/// new option added to Add/Edit Service) always overrides what a
/// template would otherwise generate for that same date, so a single
/// week can still be changed or called off without touching the
/// template itself.
class MassScheduleTemplate {
  final String id;
  final String churchId;
  final int dayOfWeek; // 1 = Monday ... 7 = Sunday, matching DateTime.weekday
  final String time; // "07:30"
  final String type; // "Mass" | "CommunionService"
  final String language; // "EN" | "AF"
  final int? seasonStartMonth;
  final int? seasonStartDay;
  final int? seasonEndMonth;
  final int? seasonEndDay;
  final bool active;
  final String? notes; // e.g. "Summer schedule"

  MassScheduleTemplate({
    required this.id,
    required this.churchId,
    required this.dayOfWeek,
    required this.time,
    this.type = 'Mass',
    this.language = 'EN',
    this.seasonStartMonth,
    this.seasonStartDay,
    this.seasonEndMonth,
    this.seasonEndDay,
    this.active = true,
    this.notes,
  });

  factory MassScheduleTemplate.fromFirestore(String id, String churchId, Map<String, dynamic> data) {
    return MassScheduleTemplate(
      id: id,
      churchId: churchId,
      dayOfWeek: (data['dayOfWeek'] as num?)?.toInt() ?? 7,
      time: data['time'] as String? ?? '09:00',
      type: data['type'] as String? ?? 'Mass',
      language: data['language'] as String? ?? 'EN',
      seasonStartMonth: (data['seasonStartMonth'] as num?)?.toInt(),
      seasonStartDay: (data['seasonStartDay'] as num?)?.toInt(),
      seasonEndMonth: (data['seasonEndMonth'] as num?)?.toInt(),
      seasonEndDay: (data['seasonEndDay'] as num?)?.toInt(),
      active: data['active'] as bool? ?? true,
      notes: data['notes'] as String?,
    );
  }

  Map<String, dynamic> toFirestore() => {
        'dayOfWeek': dayOfWeek,
        'time': time,
        'type': type,
        'language': language,
        'seasonStartMonth': seasonStartMonth,
        'seasonStartDay': seasonStartDay,
        'seasonEndMonth': seasonEndMonth,
        'seasonEndDay': seasonEndDay,
        'active': active,
        'notes': notes,
      };

  bool get hasSeason => seasonStartMonth != null && seasonEndMonth != null;

  /// Whether this template generates an occurrence on [date] - right day
  /// of the week, switched on, and (if a season is set) within it.
  bool appliesOn(DateTime date) {
    if (!active) return false;
    if (date.weekday != dayOfWeek) return false;
    if (!hasSeason) return true;
    final startKey = seasonStartMonth! * 100 + (seasonStartDay ?? 1);
    final endKey = seasonEndMonth! * 100 + (seasonEndDay ?? 31);
    final dateKey = date.month * 100 + date.day;
    if (startKey <= endKey) {
      return dateKey >= startKey && dateKey <= endKey;
    }
    // Wraps across New Year's, e.g. 1 Nov (1101) - 28 Feb (0228).
    return dateKey >= startKey || dateKey <= endKey;
  }

  /// "1 Nov - 28 Feb", for admin list display. Empty string when this
  /// template has no season set (applies all year).
  String get seasonLabel {
    if (!hasSeason) return '';
    const months = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${seasonStartDay ?? 1} ${months[seasonStartMonth!]} - ${seasonEndDay ?? 31} ${months[seasonEndMonth!]}';
  }
}
