import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/hr_service.dart';
import '../theme/app_theme.dart';

void _say(BuildContext context, String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// "Is this person paid?" - asked right after somebody got a role, and from the list of admins. Many roles are volunteers,
/// so nobody is sent to eFundaHR without this answer. Asks nothing while no employer is connected.
Future<bool> askIfPaid(BuildContext context, {required String uid, required String name, required String parishId}) async {
  final status = await HrService.status(parishId);
  if (!context.mounted || status.connections.isEmpty) return false;
  return await showDialog<bool>(
        context: context,
        builder: (_) => PaidDialog(
          name: name,
          connections: status.connections,
          onSend: ({required conn, required firstName, required lastName, required workerType}) =>
              HrService.send(uid: uid, parishId: parishId, conn: conn, firstName: firstName, lastName: lastName, workerType: workerType),
        ),
      ) ??
      false;
}

class PaidDialog extends StatefulWidget {
  const PaidDialog({super.key, required this.name, required this.connections, required this.onSend});
  final String name;
  final List<Map<String, dynamic>> connections;
  final Future<Map<String, dynamic>> Function({required String conn, required String firstName, required String lastName, required String workerType}) onSend;

  @override
  State<PaidDialog> createState() => _PaidDialogState();
}

class _PaidDialogState extends State<PaidDialog> {
  late final _first = TextEditingController(text: splitName(widget.name).$1);
  late final _last = TextEditingController(text: splitName(widget.name).$2);
  late String _conn = '${widget.connections.first['id']}';
  String _type = 'employee';
  bool _paid = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_first.text.trim().isEmpty || _last.text.trim().isEmpty) {
      setState(() => _error = 'Fill in the first name and the surname.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final r = await widget.onSend(conn: _conn, firstName: _first.text.trim(), lastName: _last.text.trim(), workerType: _type);
      if (!mounted) return;
      _say(context, hrTextForAdmin(r));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = HrService.message(e); });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: AppColors.paper,
        title: const Text('Is this person paid?', style: TextStyle(fontFamily: appSerif, fontSize: 18)),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: !_paid
                  ? [Text('Does ${widget.name.isEmpty ? 'this person' : widget.name} get a salary, wages or an allowance for this role? A volunteer does not need this.')]
                  : [
                      const Text(
                        'The name, email address and role go to eFundaHR. There the person adds the ID, papers and bank account. CatholicSA never sees those. Tell the person first.',
                        style: TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: _conn,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Who pays'),
                        items: [for (final c in widget.connections) DropdownMenuItem(value: '${c['id']}', child: Text('${c['business']}', overflow: TextOverflow.ellipsis))],
                        onChanged: _busy ? null : (v) => _conn = v ?? _conn,
                      ),
                      const SizedBox(height: 8),
                      TextField(controller: _first, enabled: !_busy, decoration: const InputDecoration(labelText: 'First name, as on the ID')),
                      const SizedBox(height: 8),
                      TextField(controller: _last, enabled: !_busy, decoration: const InputDecoration(labelText: 'Surname')),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: _type,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'How'),
                        items: const [
                          DropdownMenuItem(value: 'employee', child: Text('Salary or wages', overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(value: 'contractor', child: Text('Sends an invoice', overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(value: 'clergy_volunteer', child: Text('Clergy, with an allowance', overflow: TextOverflow.ellipsis)),
                        ],
                        onChanged: _busy ? null : (v) => _type = v ?? _type,
                      ),
                      if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600))),
                    ],
            ),
          ),
        ),
        actions: !_paid
            ? [
                TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No, a volunteer')),
                FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.sage), onPressed: () => setState(() => _paid = true), child: const Text('Yes, paid')),
              ]
            : [
                TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
                FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.sage), onPressed: _busy ? null : _send, child: Text(_busy ? 'Sending...' : 'Send to eFundaHR')),
              ],
      );
}

/// Tells the employer that a role was taken away. Nothing to see for a volunteer.
Future<void> tellRoleEnded(BuildContext context, {required String uid, required String parishId}) async {
  final status = await HrService.status(parishId);
  if (!status.people.containsKey(uid)) return;
  String text;
  try {
    final r = await HrService.roleEnded(uid, parishId);
    if (r.told.isEmpty && r.failed.isEmpty) return;
    text = r.failed.isEmpty
        ? '${r.told.join(' and ')} got a message in eFundaHR. The person stays in the pay run there until an administrator changes the status to Left.'
        : 'eFundaHR could not be reached. Open eFundaHR yourself and change the status of this person at ${r.failed.join(' and ')}, or the pay goes on.';
  } catch (e) {
    text = '${HrService.message(e)} Open eFundaHR yourself and change the status of this person, or the pay goes on.';
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.paper,
      title: const Text('This was a paid role', style: TextStyle(fontFamily: appSerif, fontSize: 18)),
      content: Text(text),
      actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
    ),
  );
}

/// In the list of admins: how far somebody is, or a button to say that this person is paid. Empty without an employer.
class HrAdminLine extends StatelessWidget {
  const HrAdminLine({super.key, required this.parishId, required this.uid, required this.name, required this.onChanged});
  final String parishId, uid, name;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => FutureBuilder<HrStatus>(
        future: HrService.status(parishId),
        builder: (context, s) {
          final status = s.data;
          if (status == null || status.connections.isEmpty) return const SizedBox.shrink();
          final p = status.people[uid];
          if (p != null) return Text(hrTextForAdmin(p), style: const TextStyle(fontSize: 12, color: AppColors.sage, fontWeight: FontWeight.w600));
          return Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 28), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              onPressed: () async {
                if (await askIfPaid(context, uid: uid, name: name, parishId: parishId)) onChanged();
              },
              child: const Text('Is this person paid?', style: TextStyle(fontSize: 12)),
            ),
          );
        },
      );
}

/// Connects an employer: this parish, or CatholicSA itself.
Future<void> showHrConnections(BuildContext context, {required String parishId, required String parishName}) =>
    showDialog<void>(context: context, builder: (_) => _HrConnections(parishId: parishId, parishName: parishName));

class _HrConnections extends StatefulWidget {
  const _HrConnections({required this.parishId, required this.parishName});
  final String parishId, parishName;

  @override
  State<_HrConnections> createState() => _HrConnectionsState();
}

class _HrConnectionsState extends State<_HrConnections> {
  final _key = TextEditingController();
  bool _platform = false;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    HrService.refresh();
  }

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String> Function() action) async {
    setState(() { _busy = true; _message = null; });
    String text;
    try {
      text = await action();
      _key.clear();
    } catch (e) {
      text = HrService.message(e);
    }
    if (mounted) setState(() { _busy = false; _message = text; });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: AppColors.paper,
        title: const Text('Who pays? (eFundaHR)', style: TextStyle(fontFamily: appSerif, fontSize: 18)),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('An employer that pays people through eFundaHR. After connecting, you are asked "Is this person paid?" when somebody gets a role.', style: TextStyle(fontSize: 13)),
              const SizedBox(height: 12),
              FutureBuilder<HrStatus>(
                future: HrService.status(widget.parishId),
                builder: (context, s) => Column(children: [
                  if (!s.hasData) const Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()),
                  if (s.hasData && s.data!.connections.isEmpty) const Text('Nothing is connected yet.'),
                  for (final c in s.data?.connections ?? const <Map<String, dynamic>>[])
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.business, color: AppColors.stone),
                      title: Text('${c['business']}'),
                      subtitle: Text('${c['own'] == true ? 'For ${widget.parishName}' : 'For CatholicSA itself, in every parish'} · key ends in ${c['last4']}'),
                      trailing: IconButton(
                        tooltip: 'Disconnect',
                        icon: const Icon(Icons.link_off, color: Colors.redAccent),
                        onPressed: _busy
                            ? null
                            : () => _run(() async {
                                  await HrService.disconnect('${c['id']}');
                                  return 'Disconnected. Nobody in eFundaHR changed. Stop the key there too.';
                                }),
                      ),
                    ),
                ]),
              ),
              const Divider(height: 28),
              const Text('Connect', style: TextStyle(fontWeight: FontWeight.bold)),
              RadioGroup<bool>(
                groupValue: _platform,
                onChanged: (v) => setState(() => _platform = v ?? false),
                child: Column(children: [
                  RadioListTile<bool>(contentPadding: EdgeInsets.zero, dense: true, value: false, title: Text('${widget.parishName} pays its own people')),
                  const RadioListTile<bool>(contentPadding: EdgeInsets.zero, dense: true, value: true, title: Text('CatholicSA itself pays')),
                ]),
              ),
              TextField(
                controller: _key,
                enabled: !_busy,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Key from eFundaHR', helperText: 'eFundaHR, account menu, Connected apps, app CatholicSA. Never send it in a chat.', helperMaxLines: 3),
              ),
              if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_message!, style: const TextStyle(fontWeight: FontWeight.w600))),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.brass),
            onPressed: _busy ? null : () => _run(() async => 'Connected to ${await HrService.connect(_platform ? null : widget.parishId, _key.text.trim())}.'),
            child: Text(_busy ? 'Please wait...' : 'Connect'),
          ),
        ],
      );
}

/// On the Account page, only for somebody with paid work: what is left before the first pay.
class MyWorkCard extends StatefulWidget {
  const MyWorkCard({super.key});

  @override
  State<MyWorkCard> createState() => _MyWorkCardState();
}

class _MyWorkCardState extends State<MyWorkCard> {
  late final Future<List<Map<String, dynamic>>> _work = HrService.mine();

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(future: _work, builder: (context, s) => MyWorkView(work: s.data ?? const []));
}

class MyWorkView extends StatelessWidget {
  const MyWorkView({super.key, required this.work});
  final List<Map<String, dynamic>> work;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final w in work)
          if (hrTextForPerson(w) != null)
            Container(
              margin: const EdgeInsets.only(bottom: 20),
              padding: const EdgeInsets.all(14),
              color: AppColors.paperDark,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${w['role']} at ${w['business']}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(hrTextForPerson(w)!, style: const TextStyle(fontSize: 13)),
                if (w['link'] != null)
                  TextButton.icon(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () => launchUrl(Uri.parse('${w['link']}'), mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('Open eFundaHR'),
                  ),
                const Text('Sign in there with the same email address.', style: TextStyle(fontSize: 11, color: Colors.black54)),
              ]),
            ),
      ]);
}
