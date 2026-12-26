import 'package:catholicsa/services/hr_service.dart';
import 'package:catholicsa/widgets/hr_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('names: the small words belong to the surname', () {
    expect(splitName('Anna Maria Botha'), ('Anna Maria', 'Botha'));
    expect(splitName('Jan van der Merwe'), ('Jan', 'van der Merwe'));
    expect(splitName(' Thabo '), ('Thabo', ''));
    expect(splitName(''), ('', ''));
  });

  test('what the person and the administrator read', () {
    Map<String, dynamic> w(String status, int person, int business, [bool invited = true]) => {'business': 'St Jude', 'status': status, 'forPerson': person, 'forBusiness': business, 'invited': invited};
    expect(hrTextForPerson(w('draft', 3, 1)), '3 things before you can be paid.');
    expect(hrTextForPerson(w('onboarding', 0, 2)), 'Your details are being checked.');
    expect(hrTextForPerson(w('active', 0, 0)), 'Everything is in order. You can be paid.');
    expect([hrTextForPerson(w('left', 0, 0)), hrTextForPerson(w('draft', 3, 1, false))], [null, null]);
    expect(hrTextForAdmin(w('left', 0, 0)), contains('has left'));
    expect(hrTextForAdmin(w('active', 0, 0)), 'Paid by St Jude: ready to be paid');
  });

  testWidgets('a volunteer is never sent, a paid person only after the names', (tester) async {
    tester.view.physicalSize = const Size(340, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sent = <String>[];
    Future<void> open() async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<bool>(
                context: context,
                builder: (_) => PaidDialog(
                  name: 'Thabo',
                  connections: const [
                    {'id': 'parish_p1', 'business': 'St Jude Parish with a long name'},
                    {'id': 'platform', 'business': 'CatholicSA'},
                  ],
                  onSend: ({required conn, required firstName, required lastName, required workerType}) async {
                    sent.add('$conn $firstName $lastName $workerType');
                    return {'business': 'St Jude', 'status': 'draft', 'forPerson': 3, 'invited': true};
                  },
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await open();
    await tester.tap(find.text('No, a volunteer'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    await open();
    await tester.tap(find.text('Yes, paid'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send to eFundaHR'));
    await tester.pump();
    expect(find.text('Fill in the first name and the surname.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Surname'), 'Mokoena');
    await tester.tap(find.text('Send to eFundaHR'));
    await tester.pumpAndSettle();
    expect(sent, ['parish_p1 Thabo Mokoena employee']);
    expect(tester.takeException(), isNull);
  });
}
