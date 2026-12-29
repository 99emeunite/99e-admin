import 'package:admin_scouts/ui/icons.dart';
import 'package:admin_scouts/ui/trainings/training_dialogs.dart';
import 'package:admin_scouts/ui/trainings/training_path.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Route;

import 'support.dart';

final baloo = userJson(id: 2, name: 'Baloo', isAdmin: false);

const everything = ['t1', 't2', 't3', 'tu', 'tu', 'camp'];

Map<String, dynamic> step(
  int id,
  String kind,
  String day, {
  int? days,
  String? title,
}) => {'id': id, 'kind': kind, 'day': day, 'days': days, 'title': title};

Map<String, dynamic> path(
  int id,
  String name, {
  bool canWrite = false,
  List<Map<String, dynamic>> steps = const [],
  List<String> missing = everything,
  String? brevetBy,
  String? completedOn,
}) => {
  'id': id,
  'name': name,
  'canWrite': canWrite,
  'steps': steps,
  'missing': missing,
  'brevetBy': brevetBy,
  'completedOn': completedOn,
};

/// Baloo's own path: a T1, a TU, a camp of 7 days and a T2 to come.
Map<String, dynamic> balooPath({List<Map<String, dynamic>>? steps}) => path(
  11,
  'Baloo Ours',
  canWrite: true,
  steps:
      steps ??
      [
        step(1, 'tu', '2024-10-05'),
        step(2, 't1', '2024-11-01'),
        step(3, 'camp', '2025-07-01', days: 7),
        step(4, 'other', '2025-08-23', title: 'Scoutopia'),
        step(5, 't2', '2027-02-12'),
      ],
  missing: ['t2', 't3', 'tu', 'second_camp'],
  brevetBy: '2027-11-01',
);

/// Raksha's path, whole, with her brevet and her bûchettes.
final rakshaPath = path(
  12,
  'Raksha Louve',
  steps: [
    step(11, 'pi_days', '2021-11-06'),
    step(12, 'tu', '2022-10-01'),
    step(13, 't2', '2023-02-10'),
    step(14, 'camp', '2023-07-01', days: 12),
    step(15, 'tu', '2023-10-07'),
    step(16, 't3', '2024-04-05'),
    step(17, 'brevet', '2024-06-01'),
    step(18, 'buchettes', '2024-09-21'),
  ],
  missing: [],
  brevetBy: '2024-11-06',
  completedOn: '2024-04-05',
);

Map<String, dynamic> piDays({
  bool notes = false,
  List<Map<String, dynamic>> noted = const [],
  List<Map<String, dynamic>> pionniers = const [],
}) => {'notes': notes, 'noted': noted, 'pionniers': pionniers};

const ramaNoted = {
  'id': 31,
  'personId': 21,
  'name': 'Rama Buffle',
  'day': '2026-11-07',
};

/// The meute of Baloo and Raksha, the poste of Chil and the unit staff, Hathi, as Baloo reads them.
Map<String, dynamic> page({
  bool reads = true,
  bool linked = true,
  int? me = 11,
  Map<String, dynamic>? mine,
  Map<String, dynamic>? poste,
}) => {
  'reads': reads,
  'linked': linked,
  'today': '2026-12-29',
  'me': reads ? me : null,
  'sections': reads
      ? [
          {
            'id': 1,
            'name': 'Meute',
            'leaderIds': [11, 12],
            'piDays': null,
          },
          {
            'id': 4,
            'name': 'Poste',
            'leaderIds': [14],
            'piDays': poste ?? piDays(),
          },
          {
            'id': 3,
            'name': 'Staff d’unité',
            'leaderIds': [15],
            'piDays': null,
          },
        ]
      : [],
  'people': reads
      ? [
          mine ?? balooPath(),
          rakshaPath,
          path(14, 'Chil Milan'),
          path(15, 'Hathi Éléphant'),
        ]
      : [],
};

FakeServer server({
  Map<String, dynamic> Function()? trainings,
  Map<String, Route> more = const {},
}) => FakeServer({
  'GET /api/me': (_) => (200, {'user': baloo}),
  'GET /api/trainings': (_) => (200, (trainings ?? page)()),
  ...more,
});

Future<void> press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> pick(WidgetTester tester, String label, String day) async {
  await press(tester, find.text(label));
  await press(
    tester,
    find.descendant(
      of: find.byType(DatePickerDialog),
      matching: find.text(day),
    ),
  );
  await press(tester, find.text('OK'));
}

Finder field(String label) => find.widgetWithText(TextField, label);

bool enabled(WidgetTester tester, String button) =>
    tester
        .widget<ButtonStyleButton>(
          find.ancestor(
            of: find.text(button),
            matching: find.bySubtype<ButtonStyleButton>(),
          ),
        )
        .onPressed !=
    null;

/// « T1 ✓ », « T2 »: the pills of whatever [within] holds, the done ones ticked.
List<String> pills(WidgetTester tester, Finder within) => [
  for (final pill in tester.widgetList<StepPill>(
    find.descendant(of: within, matching: find.byType(StepPill)),
  ))
    '${trainingPillLabel(pill.kind)}${pill.done ? ' ✓' : ''}',
];

Finder row(String title) => find.byWidgetPredicate(
  (w) => w is ListTile && w.title is Text && (w.title! as Text).data == title,
);

/// What the row of a step says under its title.
String told(WidgetTester tester, String title) =>
    (tester.widget<ListTile>(row(title)).subtitle! as Text).data!;

void main() {
  testWidgets(
    'the path of each animateur is listed section by section, the member’s own first: each of its six parts is a pill, full once done, beside the brevet and the bûchettes once received',
    (tester) async {
      await pumpApp(tester, server(), user: baloo, location: '/trainings');
      await wholePage(tester);
      final titles = [
        for (final title in ['Mon parcours', 'Meute', 'Poste', 'Staff d’unité'])
          tester.getTopLeft(find.text(title)).dy,
      ];
      expect(titles, orderedEquals([...titles]..sort()));
      expect(find.text('Baloo Ours'), findsNWidgets(2));

      Finder card(String name) => find.widgetWithText(Card, name);
      expect(pills(tester, card('Baloo Ours').first), [
        'T1 ✓',
        'T2',
        'Camp',
        'T3',
        'TU ✓',
        'TU',
      ]);
      expect(pills(tester, card('Raksha Louve')), [
        'T1 ✓',
        'T2 ✓',
        'Camp ✓',
        'T3 ✓',
        'TU ✓',
        'TU ✓',
      ]);
      expect(pills(tester, card('Chil Milan')), [
        'T1',
        'T2',
        'Camp',
        'T3',
        'TU',
        'TU',
      ]);
      for (final icon in [AppIcons.certificate, AppIcons.woodBadge]) {
        expect(
          find.descendant(of: card('Raksha Louve'), matching: findIcon(icon)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card('Chil Milan'), matching: findIcon(icon)),
          findsNothing,
        );
      }
      expect(find.text('Pi-days des pionniers'), findsNothing);
    },
  );

  testWidgets(
    'an administrator linked to no animateur has no path of their own above the sections',
    (tester) async {
      await pumpApp(
        tester,
        server(trainings: () => page(me: null)),
        user: baloo,
        location: '/trainings',
      );
      expect(find.text('Mon parcours'), findsNothing);
      expect(find.text('Baloo Ours'), findsOneWidget);
    },
  );

  for (final linked in [true, false]) {
    testWidgets(
      'whoever leads no section reads why the page is closed to them${linked ? '' : ', or that their account is linked to no member'}',
      (tester) async {
        await pumpApp(
          tester,
          server(trainings: () => page(reads: false, linked: linked)),
          user: baloo,
          location: '/trainings',
        );
        expect(
          find.textContaining(
            linked
                ? 'ouvertes aux animateurs, à la Route et au staff d’unité'
                : 'relié à aucun membre',
          ),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets(
    'a path opens on its steps, each with its day or still to do: a step to come is planned, a camp tells its days, and a second one is asked for after a short one; then the other trainings',
    (tester) async {
      await pumpApp(tester, server(), user: baloo, location: '/trainings');
      await press(tester, find.text('Baloo Ours').first);
      await wholePage(tester);
      expect(find.text('Meute'), findsOneWidget);
      expect(told(tester, 'T1'), 'Le 01/11/2024');
      expect(told(tester, 'T2'), 'Prévu le 12/02/2027');
      expect(told(tester, 'T3'), 'À faire');
      expect(
        [
          for (final tile in tester.widgetList<ListTile>(
            row('TU (temps d’unité)'),
          ))
            (tile.subtitle! as Text).data,
        ],
        ['Le 05/10/2024', 'À faire'],
      );
      expect(told(tester, 'Camp de 7 jours'), 'Le 01/07/2025');
      expect(told(tester, 'Second camp'), 'À faire : 6 jours au moins');
      expect(
        told(tester, 'Brevet d’animateur'),
        'Parcours à terminer pour le 01/11/2027',
      );
      expect(told(tester, 'Bûchettes'), 'À la fin du parcours');
      expect(told(tester, 'Scoutopia'), 'Le 23/08/2025');
      expect(pills(tester, row('T2')), ['T2']);
      expect(pills(tester, row('T1')), ['T1 ✓']);

      await press(tester, find.byTooltip('Retour'));
      await press(tester, find.text('Chil Milan'));
      await wholePage(tester);
      expect(told(tester, 'T1 ou pi-days'), 'À faire');
      expect(
        told(tester, 'Camp'),
        'À faire : un camp de 10 jours, ou deux de 6 à 9 jours',
      );
      expect(
        told(tester, 'Brevet d’animateur'),
        'À la fin du parcours, s’il est terminé dans les 3 ans',
      );
      expect(find.text('Aucune autre formation notée.'), findsOneWidget);
    },
  );

  final whole = [
    step(1, 't1', '2023-11-01'),
    step(2, 't2', '2024-02-09'),
    step(3, 't3', '2025-04-11'),
    step(4, 'tu', '2023-10-07'),
    step(5, 'tu', '2024-10-05'),
    step(6, 'camp', '2024-07-01', days: 10),
  ];
  for (final (rule, mine, brevet, buchettes) in [
    (
      'the brevet and the bûchettes are to receive once the path is whole within three years of its start',
      path(
        11,
        'Baloo Ours',
        steps: whole,
        missing: [],
        brevetBy: '2026-11-01',
        completedOn: '2025-04-11',
      ),
      'À recevoir : parcours terminé le 11/04/2025',
      'À recevoir : parcours terminé le 11/04/2025',
    ),
    (
      'a path whole after its three years asks the federation for a dispensation for the brevet, and gives the bûchettes',
      path(
        11,
        'Baloo Ours',
        steps: whole,
        missing: [],
        brevetBy: '2025-01-01',
        completedOn: '2025-04-11',
      ),
      'Parcours terminé après le délai de 3 ans (01/01/2025) : une dérogation se demande à la fédération',
      'À recevoir : parcours terminé le 11/04/2025',
    ),
    (
      'a path still to finish past its three years tells since when',
      path(
        11,
        'Baloo Ours',
        steps: [step(1, 't1', '2023-11-01')],
        missing: ['t2', 't3', 'tu', 'tu', 'camp'],
        brevetBy: '2026-11-01',
      ),
      'Le délai de 3 ans est dépassé depuis le 01/11/2026 : une dérogation se demande à la fédération',
      'À la fin du parcours',
    ),
  ]) {
    testWidgets(rule, (tester) async {
      await pumpApp(
        tester,
        server(trainings: () => page(mine: mine)),
        user: baloo,
        location: '/trainings/people/11',
      );
      await wholePage(tester);
      expect(told(tester, 'Brevet d’animateur'), brevet);
      expect(told(tester, 'Bûchettes'), buchettes);
    });
  }

  testWidgets(
    'an equivalence to the brevet starts a path in place of a T1, and stands for the brevet; the brevet and the bûchettes received tell their day',
    (tester) async {
      await pumpApp(
        tester,
        server(
          trainings: () => page(
            mine: path(
              11,
              'Baloo Ours',
              steps: [step(1, 'equivalence', '2025-09-01')],
              missing: ['t2', 't3', 'tu', 'tu', 'camp'],
            ),
          ),
        ),
        user: baloo,
        location: '/trainings/people/11',
      );
      await wholePage(tester);
      expect(told(tester, 'Équivalence au brevet'), 'Le 01/09/2025');
      expect(row('Brevet d’animateur'), findsNothing);
      expect(pills(tester, row('Équivalence au brevet')), ['T1 ✓']);

      await press(tester, find.byTooltip('Retour'));
      await press(tester, find.text('Raksha Louve'));
      await wholePage(tester);
      expect(told(tester, 'Pi-days'), 'Le 06/11/2021');
      expect(told(tester, 'Brevet d’animateur'), 'Reçu le 01/06/2024');
      expect(told(tester, 'Bûchettes'), 'Reçues le 21/09/2024');
    },
  );

  testWidgets(
    'an animateur notes a step of their own path, to start with the first one it lacks and has not planned: a camp with its days, from 6 on, another training under its name; what is noted once is no longer offered, and another’s path is only read',
    (tester) async {
      final asked = server(
        more: {
          'POST /api/trainings/people/11/steps': (_) => (201, {'id': 9}),
        },
      );
      await pumpApp(
        tester,
        asked,
        user: baloo,
        location: '/trainings/people/11',
      );
      await wholePage(tester);
      await press(tester, find.text('Noter une étape'));
      expect(
        [
          for (final chip in tester.widgetList<ChoiceChip>(
            find.byType(ChoiceChip),
          ))
            '${(chip.label as Text).data}${chip.selected ? ' ✓' : ''}',
        ],
        [
          'T3 ✓',
          'TU',
          'Camp',
          'Brevet d’animateur',
          'Bûchettes',
          'Autre formation',
        ],
      );
      await press(tester, find.text('Enregistrer'));

      await press(tester, find.text('Noter une étape'));
      await press(tester, find.widgetWithText(ChoiceChip, 'Camp'));
      expect(enabled(tester, 'Enregistrer'), isFalse);
      await tester.enterText(field('Nombre de jours'), '5');
      await tester.pumpAndSettle();
      expect(find.text('Un camp compte à partir de 6 jours.'), findsOneWidget);
      expect(enabled(tester, 'Enregistrer'), isFalse);
      await tester.enterText(field('Nombre de jours'), '63');
      await tester.pumpAndSettle();
      expect(find.text('Un camp dure deux mois au plus.'), findsOneWidget);
      await tester.enterText(field('Nombre de jours'), '8');
      await tester.pumpAndSettle();
      await pick(tester, 'Premier jour du camp', '15');
      expect(find.textContaining('Ce jour est à venir'), findsNothing);
      await press(tester, find.text('Enregistrer'));
      expect(find.text('Noter une étape'), findsOneWidget);

      await press(tester, find.text('Noter une étape'));
      await press(tester, find.widgetWithText(ChoiceChip, 'Autre formation'));
      expect(enabled(tester, 'Enregistrer'), isFalse);
      await tester.enterText(field('Formation'), ' JANIM ');
      await tester.pumpAndSettle();
      await pick(tester, 'Premier jour', '30');
      expect(find.textContaining('Ce jour est à venir'), findsOneWidget);
      await press(tester, find.text('Enregistrer'));

      await press(tester, find.text('Noter une étape'));
      await press(tester, find.widgetWithText(ChoiceChip, 'Bûchettes'));
      expect(find.text('Reçues le'), findsOneWidget);
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('POST /api/trainings/people/11/steps'), [
        {'kind': 't3', 'day': '2026-12-29', 'days': null, 'title': ''},
        {'kind': 'camp', 'day': '2026-12-15', 'days': 8, 'title': ''},
        {'kind': 'other', 'day': '2026-12-30', 'days': null, 'title': 'JANIM'},
        {'kind': 'buchettes', 'day': '2026-12-29', 'days': null, 'title': ''},
      ]);

      await press(tester, find.byTooltip('Retour'));
      await press(tester, find.text('Raksha Louve'));
      await wholePage(tester);
      expect(find.text('Noter une étape'), findsNothing);
      await press(tester, row('T2'));
      expect(find.text('Modifier l’étape'), findsNothing);
    },
  );

  testWidgets(
    'a step of one’s own path is changed, or deleted once confirmed; the server’s refusal stays in the form',
    (tester) async {
      var refuses = true;
      final asked = server(
        more: {
          'PATCH /api/trainings/steps/3': (_) => refuses
              ? (409, {'error': 'training_step_noted'})
              : (200, {'ok': true}),
          'DELETE /api/trainings/steps/4': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(
        tester,
        asked,
        user: baloo,
        location: '/trainings/people/11',
      );
      await wholePage(tester);
      await press(tester, row('Camp de 7 jours'));
      expect(find.text('Modifier l’étape'), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNothing);
      await tester.enterText(field('Nombre de jours'), '10');
      await tester.pumpAndSettle();
      await press(tester, find.text('Enregistrer'));
      expect(
        find.text('Cette étape est déjà notée dans ce parcours.'),
        findsOneWidget,
      );
      refuses = false;
      await press(tester, find.text('Enregistrer'));
      expect(find.text('Modifier l’étape'), findsNothing);
      expect(asked.bodiesOf('PATCH /api/trainings/steps/3').last, {
        'kind': 'camp',
        'day': '2025-07-01',
        'days': 10,
        'title': '',
      });

      await press(tester, row('Scoutopia'));
      expect(field('Formation'), findsOneWidget);
      await press(tester, find.text('Supprimer cette étape'));
      expect(
        find.textContaining(
          '« Autre formation » du 23/08/2025 ne sera plus dans le parcours de Baloo Ours',
        ),
        findsOneWidget,
      );
      await press(tester, find.text('Annuler'));
      expect(
        asked.requests.where((r) => r.route.startsWith('DELETE')),
        isEmpty,
      );
      await press(tester, find.text('Supprimer cette étape'));
      await press(tester, find.text('Supprimer'));
      expect(find.text('Modifier l’étape'), findsNothing);
      expect(
        asked.requests.where((r) => r.route == 'DELETE /api/trainings/steps/4'),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'the pi-days noted for the pionniers are read under their section by the other animateurs, who note none',
    (tester) async {
      await pumpApp(
        tester,
        server(
          trainings: () => page(poste: piDays(noted: [ramaNoted])),
        ),
        user: baloo,
        location: '/trainings',
      );
      await wholePage(tester);
      expect(find.text('Pi-days des pionniers'), findsOneWidget);
      expect(told(tester, 'Rama Buffle'), 'Le 07/11/2026');
      expect(pills(tester, row('Rama Buffle')), ['Pi-days ✓']);
      expect(find.text('Noter un pi-days'), findsNothing);
      await press(tester, row('Rama Buffle'));
      expect(find.text('Modifier l’étape'), findsNothing);
    },
  );

  testWidgets(
    'the animateurs of the pionniers note the pi-days of a pionnier chosen among those who have none, and change its day or delete it',
    (tester) async {
      final asked = server(
        trainings: () => page(
          poste: piDays(
            notes: true,
            noted: [ramaNoted],
            pionniers: [
              {'id': 22, 'name': 'Ikki Porc-épic'},
              {'id': 23, 'name': 'Tabaqui Chacal'},
            ],
          ),
        ),
        more: {
          'POST /api/trainings/people/22/steps': (_) => (201, {'id': 32}),
          'PATCH /api/trainings/steps/31': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/trainings');
      await wholePage(tester);
      await press(tester, find.text('Noter un pi-days'));
      expect(
        find.descendant(
          of: find.byType(TrainingStepDialog),
          matching: find.text('Pi-days'),
        ),
        findsOneWidget,
      );
      expect(enabled(tester, 'Enregistrer'), isFalse);
      await press(tester, find.text('Pionnier'));
      await press(tester, find.text('Ikki Porc-épic').last);
      await pick(tester, 'Premier jour', '12');
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('POST /api/trainings/people/22/steps'), [
        {'kind': 'pi_days', 'day': '2026-12-12', 'days': null, 'title': ''},
      ]);

      await press(tester, row('Rama Buffle'));
      expect(find.text('Modifier l’étape'), findsOneWidget);
      expect(find.text('Supprimer cette étape'), findsOneWidget);
      await pick(tester, 'Premier jour', '14');
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('PATCH /api/trainings/steps/31'), [
        {'kind': 'pi_days', 'day': '2026-11-14', 'days': null, 'title': ''},
      ]);
    },
  );
}
