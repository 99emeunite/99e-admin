import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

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
      await pumpApp(tester, server, user: userJson(), location: '/');
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Passer en mode admin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Années'));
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
        find.textContaining('Importez d’abord de Desk les membres'),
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
    },
  );
}
