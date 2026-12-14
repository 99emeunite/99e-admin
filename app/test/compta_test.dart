import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

Map<String, dynamic> comptaSection(
  int id,
  String name,
  String branch, {
  bool canWrite = false,
  List<Map<String, dynamic>> bankAccounts = const [],
}) => {
  'id': id,
  'name': name,
  'branch': branch,
  'deskCode': null,
  'deskName': null,
  'canWrite': canWrite,
  'bankAccounts': bankAccounts,
};

final raksha = userJson(id: 3, name: 'Raksha', isAdmin: false);

void main() {
  testWidgets(
    'an animateur reads their section’s bank accounts, its IBAN spaced, without changing them',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/compta': (_) => (
          200,
          {
            'sections': [
              comptaSection(
                1,
                'Meute Fleur Rouge',
                'louveteaux',
                bankAccounts: [
                  {
                    'id': 7,
                    'name': 'Compte courant',
                    'iban': 'BE68539007547034',
                  },
                ],
              ),
            ],
            'canEditBankAccounts': false,
          },
        ),
      });
      await pumpApp(tester, server, user: raksha, location: '/compta');
      expect(find.text('Meute Fleur Rouge'), findsOneWidget);
      expect(find.text('Louveteaux · Lecture seule'), findsOneWidget);
      expect(find.text('Compte courant'), findsOneWidget);
      expect(find.text('BE68 5390 0754 7034'), findsOneWidget);
      expect(find.textContaining('Ajouter un compte'), findsNothing);
      expect(find.byTooltip('Modifier Compte courant'), findsNothing);
    },
  );

  testWidgets('a section’s treasurer reads « Comptable » beside it', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': raksha}),
      'GET /api/compta': (_) => (
        200,
        {
          'sections': [comptaSection(1, 'Meute', 'louveteaux', canWrite: true)],
          'canEditBankAccounts': false,
        },
      ),
    });
    await pumpApp(tester, server, user: raksha, location: '/compta');
    expect(find.text('Louveteaux · Comptable'), findsOneWidget);
    expect(find.text('Aucun compte bancaire enregistré.'), findsOneWidget);
  });

  testWidgets(
    'a member who leads no section is told who sees the Compta, and how',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/compta': (_) =>
            (200, {'sections': [], 'canEditBankAccounts': false}),
      });
      await pumpApp(tester, server, user: raksha, location: '/compta');
      expect(
        find.textContaining(
          'Vous n’avez accès à la comptabilité d’aucune section.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a unit staff treasurer adds a section’s bank account, is told when its IBAN is wrong, then edits and deletes it',
    (tester) async {
      final hathi = userJson(id: 4, name: 'Hathi', isAdmin: false);
      var accounts = <Map<String, dynamic>>[];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/compta': (_) => (
          200,
          {
            'sections': [
              comptaSection(1, 'Meute', 'louveteaux', bankAccounts: accounts),
              comptaSection(2, 'Staff', 'staff', canWrite: true),
            ],
            'canEditBankAccounts': true,
          },
        ),
        'POST /api/compta/sections/1/bank-accounts': (body) {
          if (body['iban'] == 'BE00 1234') {
            return (400, {'error': 'invalid', 'field': 'iban'});
          }
          accounts = [
            {'id': 7, 'name': body['name'], 'iban': 'BE68539007547034'},
          ];
          return (201, accounts.first);
        },
        'PATCH /api/compta/bank-accounts/7': (body) {
          accounts = [
            {'id': 7, 'name': body['name'], 'iban': 'BE68539007547034'},
          ];
          return (200, accounts.first);
        },
        'DELETE /api/compta/bank-accounts/7': (_) {
          accounts = [];
          return (200, {'ok': true});
        },
      });
      await pumpApp(tester, server, user: hathi, location: '/compta');

      await tester.tap(find.text('Ajouter un compte à Meute'));
      await tester.pumpAndSettle();
      expect(find.text('Nouveau compte de Meute'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Intitulé'),
        ' Compte courant ',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'IBAN'),
        'BE00 1234',
      );
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(
        find.text('Cet IBAN n’est pas valable : vérifiez-le.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'IBAN'),
        'be68 5390 0754 7034',
      );
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(
        server.bodiesOf('POST /api/compta/sections/1/bank-accounts').last,
        {'name': 'Compte courant', 'iban': 'be68 5390 0754 7034'},
      );
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('BE68 5390 0754 7034'), findsOneWidget);

      await tester.tap(find.byTooltip('Modifier Compte courant'));
      await tester.pumpAndSettle();
      expect(find.text('BE68 5390 0754 7034'), findsNWidgets(2));
      await tester.enterText(
        find.widgetWithText(TextField, 'Intitulé'),
        'Compte de la meute',
      );
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/compta/bank-accounts/7'), [
        {'name': 'Compte de la meute', 'iban': 'BE68 5390 0754 7034'},
      ]);
      expect(find.text('Compte de la meute'), findsOneWidget);

      await tester.tap(find.byTooltip('Supprimer Compte de la meute'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
      await tester.pumpAndSettle();
      expect(
        server.bodiesOf('DELETE /api/compta/bank-accounts/7'),
        hasLength(1),
      );
      expect(find.text('Aucun compte bancaire enregistré.'), findsNWidgets(2));
    },
  );
}
