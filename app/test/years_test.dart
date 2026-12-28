import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// The Membres of the unit staff or of an administrator, without a section yet: the current one of
/// [years], if any.
Map<String, dynamic> registry(List<Map<String, dynamic>> years) => {
  'year': years.where((y) => y['current'] == true).firstOrNull,
  'years': years,
  'sections': [],
  'people': [],
  'delegates': 0,
  'canImport': true,
  'linked': true,
  'lastDeskImport': null,
};

void main() {
  testWidgets(
    'an administrator adds the scout year after the latest, one already there being refused, makes it the current one, and deletes another',
    (tester) async {
      var imported = false;
      var years = [
        {
          'id': 1,
          'startYear': 2026,
          'current': true,
          'activities': 0,
          'members': 6,
        },
      ];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/members': (_) => (200, registry(years)),
        'GET /api/admin/years': (_) => (200, {'years': years}),
        'POST /api/admin/years': (body) {
          if (years.any((y) => y['startYear'] == body['startYear'])) {
            return (409, {'error': 'scout_year_taken'});
          }
          years = [
            {
              'id': 2,
              'startYear': body['startYear'] as int,
              'current': false,
              'activities': 0,
              'members': 0,
            },
            ...years,
          ];
          return (201, years.first);
        },
        'POST /api/admin/years/2/current': (_) {
          if (!imported) return (409, {'error': 'scout_year_without_members'});
          years = [
            for (final y in years) {...y, 'current': y['id'] == 2},
          ];
          return (200, {'ok': true});
        },
        'DELETE /api/admin/years/1': (_) {
          years = years.where((y) => y['id'] != 1).toList();
          return (200, {'ok': true});
        },
      });
      await pumpApp(tester, server, user: userJson(), location: '/members');
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Années scoutes'));
      await tester.pumpAndSettle();
      expect(find.text('Année scoute 2026-2027 (en cours)'), findsOneWidget);
      expect(find.text('Aucune activité · 6 membres'), findsOneWidget);
      expect(find.byTooltip('Supprimer 2026-2027'), findsNothing);

      await tester.tap(find.text('Nouvelle année scoute'));
      await tester.pumpAndSettle();
      expect(find.text('2027-2028'), findsOneWidget);
      expect(find.text('De septembre 2027 à septembre 2028.'), findsOneWidget);
      await tester.tap(find.byTooltip('Année précédente'));
      await tester.pump();
      await tester.tap(find.text('Ajouter'));
      await tester.pumpAndSettle();
      expect(find.text('Cette année scoute existe déjà.'), findsOneWidget);

      await tester.tap(find.byTooltip('Année suivante'));
      await tester.pump();
      await tester.tap(find.text('Ajouter'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/admin/years'), [
        {'startYear': 2026},
        {'startYear': 2027},
      ]);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Année scoute 2027-2028'), findsOneWidget);

      await tester.tap(
        find.byTooltip('Choisir 2027-2028 comme année en cours'),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Importe d’abord de Desk les membres'),
        findsOneWidget,
      );
      expect(find.text('Année scoute 2026-2027 (en cours)'), findsOneWidget);

      imported = true;
      await tester.tap(
        find.byTooltip('Choisir 2027-2028 comme année en cours'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Année scoute 2027-2028 (en cours)'), findsOneWidget);
      expect(find.byTooltip('Supprimer 2027-2028'), findsNothing);

      await tester.tap(find.byTooltip('Supprimer 2026-2027'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
      await tester.pumpAndSettle();
      expect(find.text('Année scoute 2026-2027'), findsNothing);
      expect(find.text('Année scoute 2027-2028 (en cours)'), findsOneWidget);

      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, '2027-2028'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, '2026-2027'), findsNothing);
    },
  );

  testWidgets(
    'without a scout year yet, an administrator is led to add the first; the unit staff reads that an administrator does, and finds no way to the years',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/members': (_) => (200, registry([])),
        'GET /api/admin/years': (_) => (200, {'years': []}),
      });
      await pumpApp(tester, server, user: userJson(), location: '/members');
      await tester.tap(find.text('Ajouter une année scoute'));
      await tester.pumpAndSettle();
      expect(find.text('Aucune année scoute pour l’instant.'), findsOneWidget);
      expect(find.text('Nouvelle année scoute'), findsOneWidget);

      final hathi = userJson(name: 'Hathi', isAdmin: false, unitStaff: true);
      final seen = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/members': (_) => (200, registry([])),
      });
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, seen, user: hathi, location: '/members');
      expect(
        find.text(
          'Aucune année scoute pour l’instant : un administrateur les ajoute ici, puis les membres s’y importent de Desk.',
        ),
        findsOneWidget,
      );
      expect(find.text('Ajouter une année scoute'), findsNothing);
    },
  );

  testWidgets(
    'the unit staff reads the years of the Membres, and finds no way to change them',
    (tester) async {
      final hathi = userJson(name: 'Hathi', isAdmin: false, unitStaff: true);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/members': (_) => (
          200,
          registry([
            {'id': 1, 'startYear': 2026, 'current': true},
          ]),
        ),
      });
      await pumpApp(tester, server, user: hathi, location: '/members');
      expect(find.widgetWithText(ChoiceChip, '2026-2027'), findsOneWidget);
      expect(find.text('Années scoutes'), findsNothing);
    },
  );
}
