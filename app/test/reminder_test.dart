import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'books_test.dart' show baloo, books, entry, openTab, raksha;
import 'support.dart';

const _path = '/api/compta/sections/1/years/1/counterparties/6/reminder';
const _debtorPage = '/compta/sections/1/years/1/counterparties/6';

final _mowgli = {'id': 6, 'name': 'Mowgli'};
final _own = {'kind': null, 'name': 'Mowgli', 'email': 'mowgli@example.be'};
final _father = {
  'kind': 'Père',
  'name': 'Shere Jungle',
  'email': 'shere@example.be',
};
const _preview = {
  'subject': 'Rappel de paiement : Mowgli (Meute)',
  'text':
      'Bonjour,\n\nSauf erreur de notre part, il reste à régler au nom de Mowgli (Meute, année scoute 2026-2027) :\n\n- 06/12/2026 · Camp · Camp de Mowgli : 770,00 €\n\nBien à vous,\nBaloo\n',
  'qr':
      'BCD\n002\n1\nSCT\n\nMeute Fleur Rouge\nBE62510007547061\nEUR770.00\n\n\nMowgli',
};

final _sent = [
  {
    'sentAt': DateTime(2026, 12, 15, 10).millisecondsSinceEpoch,
    'to': ['shere@example.be'],
    'sentBy': null,
  },
];

Map<String, dynamic> _reminder({
  bool mail = true,
  List<Map<String, dynamic>>? recipients,
  Map<String, dynamic>? preview = _preview,
  List<Map<String, dynamic>> sent = const [],
}) => {
  'mail': mail,
  'recipients': recipients ?? [_own, _father],
  'preview': preview,
  'sent': sent,
};

/// The meute's books, where Mowgli owes the camp, with what the server answers about his reminder.
FakeServer _server(
  Map<String, dynamic> Function() reminder, {
  bool canWrite = true,
  (int, Object) Function(Map<String, dynamic> body)? send,
}) => books(
  canWrite: canWrite,
  entries: () => [
    entry(
      15,
      'income',
      '2026-12-06',
      77000,
      'Camp de Mowgli',
      creditor: _mowgli,
    ),
    entry(12, 'expense', '2026-12-03', 40000, 'Terrain', creditor: raksha),
  ],
  more: {'GET $_path': (_) => (200, reminder()), 'POST $_path': ?send},
);

void main() {
  testWidgets(
    'a treasurer reads a debtor’s recap as it will leave, adds a contact to its recipients and sends it; the page then says when it was sent',
    (tester) async {
      var sent = <Map<String, dynamic>>[];
      final server = _server(
        () => _reminder(sent: sent),
        send: (body) {
          sent = [
            {
              'sentAt': DateTime(2026, 12, 15, 10).millisecondsSinceEpoch,
              'to': body['to'],
              'sentBy': 'Baloo',
            },
          ];
          return (201, sent.single);
        },
      );
      await pumpApp(tester, server, user: baloo, location: _debtorPage);
      expect(find.textContaining('Récapitulatif envoyé le'), findsNothing);

      await tester.tap(find.text('Envoyer un récapitulatif'));
      await tester.pumpAndSettle();
      expect(find.text('Récapitulatif à Mowgli'), findsOneWidget);
      expect(find.text('Mowgli'), findsWidgets);
      expect(find.text('Père · Shere Jungle'), findsOneWidget);
      expect(
        find.text('Les réponses arrivent à votre adresse, akela@example.be.'),
        findsOneWidget,
      );
      expect(find.text('Rappel de paiement : Mowgli (Meute)'), findsOneWidget);
      expect(
        find.text((_preview['text'] as String).trimRight()),
        findsOneWidget,
      );
      expect(
        tester.widget<QrImageView>(find.byType(QrImageView)).semanticsLabel,
        'QR code de paiement',
      );
      expect(
        find.text(
          'L’e-mail montre aussi ce QR code de paiement, du solde dû : ce qui reste dû, moins ce que la section doit.',
        ),
        findsOneWidget,
      );
      final checked = [
        for (final c in tester.widgetList<CheckboxListTile>(
          find.byType(CheckboxListTile),
        ))
          c.value,
      ];
      expect(checked, [true, false], reason: 'the debtor’s own address only');

      await tester.tap(find.text('shere@example.be'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Envoyer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST $_path'), [
        {
          'to': ['mowgli@example.be', 'shere@example.be'],
        },
      ]);
      expect(find.text('Récapitulatif à Mowgli'), findsNothing);
      expect(
        find.text(
          'Récapitulatif envoyé à mowgli@example.be, shere@example.be.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Récapitulatif envoyé le 15/12/2026 à mowgli@example.be, shere@example.be, par Baloo',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a reminder with no recipient checked cannot be sent, and a debtor without any address is told how to give one',
    (tester) async {
      var recipients = [_own];
      final server = _server(() => _reminder(recipients: recipients));
      await pumpApp(tester, server, user: baloo, location: _debtorPage);
      await tester.tap(find.text('Envoyer un récapitulatif'));
      await tester.pumpAndSettle();
      FilledButton send() =>
          tester.widget(find.widgetWithText(FilledButton, 'Envoyer'));
      expect(send().onPressed, isNotNull);
      await tester.tap(find.text('mowgli@example.be'));
      await tester.pumpAndSettle();
      expect(send().onPressed, isNull);

      await tester.tap(find.byTooltip('Annuler'));
      await tester.pumpAndSettle();
      recipients = [];
      await tester.drag(find.text('Reste dû'), const Offset(0, 300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Envoyer un récapitulatif'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Aucune adresse e-mail n’est connue pour Mowgli : ajoutez-la depuis une de ses opérations, en modifiant le débiteur ou le créditeur.',
        ),
        findsOneWidget,
      );
      expect(send().onPressed, isNull);
      expect(server.bodiesOf('POST $_path'), isEmpty);
    },
  );

  testWidgets(
    'the reminder of a section without a bank account shows no QR code',
    (tester) async {
      final server = _server(
        () => _reminder(preview: {..._preview, 'qr': null}),
      );
      await pumpApp(tester, server, user: baloo, location: _debtorPage);
      await tester.tap(find.text('Envoyer un récapitulatif'));
      await tester.pumpAndSettle();
      expect(find.text('Rappel de paiement : Mowgli (Meute)'), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing);
    },
  );

  testWidgets('a reminder the server refuses stays open, with the reason', (
    tester,
  ) async {
    final server = _server(
      _reminder,
      send: (_) => (
        409,
        {
          'error': 'mail_tests_only',
          'emails': ['mowgli@example.be'],
        },
      ),
    );
    await pumpApp(tester, server, user: baloo, location: _debtorPage);
    await tester.tap(find.text('Envoyer un récapitulatif'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Envoyer'));
    await tester.pumpAndSettle();
    expect(find.text('Récapitulatif à Mowgli'), findsOneWidget);
    expect(
      find.text(
        'Ce serveur n’écrit qu’à ses adresses de test : mowgli@example.be n’en est pas.',
      ),
      findsOneWidget,
    );
  });

  for (final (rule, reminder) in [
    ('on a server that sends no e-mail', _reminder(mail: false, sent: _sent)),
    ('once nothing is due', _reminder(preview: null, sent: _sent)),
  ]) {
    testWidgets('$rule, the page offers no reminder and still lists those sent', (
      tester,
    ) async {
      final server = _server(() => reminder);
      await pumpApp(tester, server, user: baloo, location: _debtorPage);
      expect(find.text('Reste dû'), findsOneWidget);
      expect(find.text('Envoyer un récapitulatif'), findsNothing);
      expect(
        find.text(
          'Récapitulatif envoyé le 15/12/2026 à shere@example.be, par un compte supprimé',
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets(
    'the page of a debtor asks for no reminder for who only reads the books',
    (tester) async {
      final server = _server(_reminder, canWrite: false);
      await pumpApp(tester, server, user: baloo, location: _debtorPage);
      expect(find.text('Reste dû'), findsOneWidget);
      expect(find.text('Envoyer un récapitulatif'), findsNothing);
      expect(server.bodiesOf('GET $_path'), isEmpty);
    },
  );

  testWidgets(
    'a creditor’s page offers to send them what the section owes them',
    (tester) async {
      const path = '/api/compta/sections/1/years/1/counterparties/4/reminder';
      final server = books(
        canWrite: true,
        entries: () => [
          entry(
            12,
            'expense',
            '2026-12-03',
            40000,
            'Terrain',
            creditor: raksha,
          ),
        ],
        more: {
          'GET $path': (_) => (
            200,
            _reminder(
              recipients: [
                {'kind': null, 'name': 'Raksha', 'email': 'raksha@example.be'},
              ],
              preview: {
                'subject': 'Remboursement : Raksha (Meute)',
                'text': 'Bonjour,\n',
                'qr': null,
              },
            ),
          ),
          'POST $path': (body) =>
              (201, {'sentAt': 0, 'to': body['to'], 'sentBy': 'Baloo'}),
        },
      );
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1/counterparties/${raksha['id']}',
      );
      expect(find.text('Reste à rembourser'), findsOneWidget);
      await tester.tap(find.text('Envoyer un récapitulatif'));
      await tester.pumpAndSettle();
      expect(find.text('Remboursement : Raksha (Meute)'), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Envoyer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST $path'), [
        {
          'to': ['raksha@example.be'],
        },
      ]);
    },
  );

  testWidgets(
    'a treasurer sends someone their recap from the « Tiers » list, without opening their page',
    (tester) async {
      final server = _server(
        _reminder,
        send: (body) =>
            (201, {'sentAt': 0, 'to': body['to'], 'sentBy': 'Baloo'}),
      );
      await openTab(tester, server, baloo, 'Tiers');
      final send = find.byTooltip('Envoyer un récapitulatif');
      expect(send, findsNWidgets(2), reason: 'Mowgli and Raksha');
      await tester.tap(
        find.descendant(
          of: find.ancestor(
            of: find.text('Mowgli'),
            matching: find.byType(ListTile),
          ),
          matching: send,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Récapitulatif à Mowgli'), findsOneWidget);
      expect(find.text('Rappel de paiement : Mowgli (Meute)'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Envoyer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST $_path'), [
        {
          'to': ['mowgli@example.be'],
        },
      ]);
      expect(
        find.text('Récapitulatif envoyé à mowgli@example.be.'),
        findsOneWidget,
      );
      expect(find.text('Débiteur · Meute · 2026-2027'), findsNothing);
    },
  );

  testWidgets(
    'from the « Tiers » list, a server that sends no e-mail says so instead of a recap',
    (tester) async {
      final server = _server(() => _reminder(mail: false));
      await openTab(tester, server, baloo, 'Tiers');
      await tester.tap(
        find.descendant(
          of: find.ancestor(
            of: find.text('Mowgli'),
            matching: find.byType(ListTile),
          ),
          matching: find.byTooltip('Envoyer un récapitulatif'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ce serveur n’envoie pas d’e-mails.'), findsOneWidget);
      expect(find.text('Récapitulatif à Mowgli'), findsNothing);
    },
  );
}
