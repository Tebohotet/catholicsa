import 'package:cloud_functions/cloud_functions.dart';

/// eFundaHR: "Is this person paid?". Every call goes through functions/hr.js - the key of an employer never reaches the app,
/// and ID papers, tax numbers and bank details never reach CatholicSA at all.
class HrService {
  // The Roles screen asks this for every row, so one parish is loaded once until something changes.
  static final Map<String, Future<HrStatus>> _status = {};

  static Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> data) async {
    final r = await FirebaseFunctions.instance.httpsCallable(name).call(data);
    return Map<String, dynamic>.from(r.data as Map);
  }

  /// Which employers are connected, and who was sent. Empty when it could not be loaded: then the roles still work, and
  /// nobody is asked about pay.
  static Future<HrStatus> status(String parishId) => _status[parishId] ??= _call('hrStatus', {'parishId': parishId}).then(HrStatus.new).catchError((_) {
        _status.remove(parishId);
        return HrStatus(const {});
      });
  static void refresh() => _status.clear();

  /// Null [parishId]: CatholicSA itself. Returns the name of the business in eFundaHR.
  static Future<String> connect(String? parishId, String key) async {
    final r = await _call('hrConnect', {if (parishId != null) 'parishId': parishId, 'key': key});
    refresh();
    return '${r['business']}';
  }

  static Future<void> disconnect(String conn) async {
    await _call('hrDisconnect', {'conn': conn});
    refresh();
  }

  static Future<Map<String, dynamic>> send({required String uid, required String parishId, required String conn, required String firstName, required String lastName, required String workerType}) async {
    final r = await _call('hrSend', {'uid': uid, 'parishId': parishId, 'conn': conn, 'firstName': firstName, 'lastName': lastName, 'workerType': workerType});
    refresh();
    return r;
  }

  /// Which employers were told that a role ended, and which could not be told.
  static Future<({List<String> told, List<String> failed})> roleEnded(String uid, String parishId) async {
    final r = await _call('hrRoleEnded', {'uid': uid, 'parishId': parishId});
    refresh();
    return (told: [...(r['told'] as List).cast<String>()], failed: [...(r['failed'] as List).cast<String>()]);
  }

  /// The signed-in person's own paid work. Empty for nearly everybody, and when it could not be loaded.
  static Future<List<Map<String, dynamic>>> mine() async {
    try {
      final r = await _call('hrMine', const {});
      return [for (final w in r['work'] as List) Map<String, dynamic>.from(w as Map)];
    } catch (_) {
      return const [];
    }
  }

  static String message(Object e) => e is FirebaseFunctionsException ? (e.message ?? 'That did not work.') : 'That did not work. Check your connection.';
}

class HrStatus {
  HrStatus(Map<String, dynamic> d)
      : connections = [for (final c in d['connections'] as List? ?? const []) Map<String, dynamic>.from(c as Map)],
        people = {for (final p in (d['people'] as Map? ?? const {}).entries) '${p.key}': Map<String, dynamic>.from(p.value as Map)};

  /// {id, own, business, last4}. [own]: the parish itself, and not CatholicSA.
  final List<Map<String, dynamic>> connections;

  /// uid -> {business, status, forPerson, forBusiness, invited}
  final Map<String, Map<String, dynamic>> people;
}

/// What the person sees. Null: nothing, an administrator must look in eFundaHR.
String? hrTextForPerson(Map<String, dynamic> w) {
  final status = '${w['status']}', person = (w['forPerson'] as num? ?? 0).toInt(), business = (w['forBusiness'] as num? ?? 0).toInt();
  if (status == 'left' || status == 'archived' || w['invited'] != true) return null;
  if (status == 'active') return 'Everything is in order. You can be paid.';
  if (person > 0) return person == 1 ? '1 thing before you can be paid.' : '$person things before you can be paid.';
  return business > 0 ? 'Your details are being checked.' : 'Your details are complete.';
}

/// What an administrator sees. How far somebody is, never what is on the papers.
String hrTextForAdmin(Map<String, dynamic> w) {
  final by = 'Paid by ${w['business']}';
  final status = '${w['status']}';
  if (status == 'left' || status == 'archived') return '$by: has left there. Look in eFundaHR.';
  if (status == 'active') return '$by: ready to be paid';
  if (w['invited'] != true) return '$by: has no login there. Look in eFundaHR.';
  final person = (w['forPerson'] as num? ?? 0).toInt();
  return person > 0 ? '$by: $person still to do by this person' : '$by: waiting for a check in eFundaHR';
}

/// "Anna Maria Botha" -> ("Anna Maria", "Botha"). Only a suggestion: the administrator can change it.
(String, String) splitName(String name) {
  final parts = name.trim().split(RegExp(r'\s+'))..removeWhere((p) => p.isEmpty);
  if (parts.length < 2) return (parts.join(), '');
  // Van der Merwe, De Klerk, Du Plessis: the small words belong to the surname.
  const small = {'van', 'von', 'der', 'den', 'de', 'du', 'la', 'le', 'dos', 'da', 'janse'};
  var from = parts.length - 1;
  while (from > 1 && small.contains(parts[from - 1].toLowerCase())) {
    from--;
  }
  return (parts.sublist(0, from).join(' '), parts.sublist(from).join(' '));
}
