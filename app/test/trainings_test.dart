import 'package:admin_scouts/ui/icons.dart';
import 'package:admin_scouts/ui/members/section_screen.dart';
import 'package:admin_scouts/ui/trainings/training_dialogs.dart';
import 'package:admin_scouts/ui/trainings/training_path.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Route;

import 'support.dart';

final baloo = userJson(id: 2, name: 'Baloo', isAdmin: false);

const everything = ['t1', 't2', 't3', 'tu', 'tu', 'camp'];
const everythingOfUnit = [
  'bon_to_go',
  'janu',
  'relais',
  'relais',
  'relais',
  'relais',
  'more',
];

Map<String, dynamic> standing(
  String track,
  List<String> missing, {
  String? brevetBy,
  String? completedOn,
}) => {
  'track': track,
  'missing': missing,
  'brevetBy': brevetBy,
  'completedOn': completedOn,
};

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
  String? totem,
  String? cubTotem,
  bool canWrite = false,
  List<Map<String, dynamic>> steps = const [],
  List<String> missing = everything,
  String? brevetBy,
  String? completedOn,
  List<Map<String, dynamic>>? paths,
}) => {
  'id': id,
  'name': name,
  'totem': totem,
  'cubTotem': cubTotem,
  'canWrite': canWrite,
  'steps': steps,
  'paths':
      paths ??
      [
        standing(
          'leader',
          missing,
          brevetBy: brevetBy,
          completedOn: completedOn,
        ),
      ],
};

/// Hathi's training, of the unit staff.
Map<String, dynamic> hathiPath({
  bool canWrite = false,
  List<Map<String, dynamic>> steps = const [],
  List<String> missing = everythingOfUnit,
  String? completedOn,
}) => path(
  15,
  'Hathi Éléphant',
  canWrite: canWrite,
  steps: steps,
  paths: [standing('unit', missing, completedOn: completedOn)],
);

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
  'totem': 'Bison placide',
  'day': '2026-11-07',
};

/// The meute of Baloo and Raksha, the poste of Chil and the unit staff, Hathi, as Baloo reads them.
Map<String, dynamic> page({
  bool reads = true,
  bool linked = true,
  int? me = 11,
  Map<String, dynamic>? mine,
  Map<String, dynamic>? hathi,
  Map<String, dynamic>? poste,
  Map<String, dynamic>? raksha,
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
            'track': 'leader',
            'leaderIds': [11, 12],
            'inChargeIds': [11],
            'piDays': null,
          },
          {
            'id': 4,
            'name': 'Poste',
            'track': 'leader',
            'leaderIds': [14],
            'inChargeIds': <int>[],
            'piDays': poste ?? piDays(),
          },
          {
            'id': 3,
            'name': 'Staff d’unité',
            'track': 'unit',
            'leaderIds': [15],
            'inChargeIds': [15],
            'piDays': null,
          },
        ]
      : [],
  'people': reads
      ? [
          mine ?? balooPath(),
          raksha ?? rakshaPath,
          path(14, 'Chil Milan'),
          hathi ?? hathiPath(),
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
    '${pill.step.label}${pill.done ? ' ✓' : ''}',
];

Finder row(String title) => find.byWidgetPredicate(
  (w) =>
      w is ListTile &&
      switch (w.title) {
        Text(:final data) => data == title,
        NameWithTotem(:final name) => name == title,
        _ => false,
      },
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
      expect(pills(tester, card('Hathi Éléphant')), [
        'Bon to go',
        'JANU',
        'Relais',
        'Relais',
        'Relais',
        'Relais',
        'En plus',
      ]);
      expect(find.text('Pi-days des pionniers'), findsNothing);
    },
  );

  /// The names on the cards and the rows of the page, from its top.
  List<String> names(WidgetTester tester) => [
    for (final w in tester.widgetList<NameWithTotem>(
      find.byType(NameWithTotem),
    ))
      w.name,
  ];
  Map<String, dynamic> withTotems() => page(
    mine: {...balooPath(), 'totem': 'Ours brun', 'cubTotem': 'Akela'},
    raksha: {...rakshaPath, 'totem': 'Lynx', 'cubTotem': 'Chikaï'},
    hathi: hathiPath(),
    poste: piDays(
      notes: true,
      noted: [ramaNoted],
      pionniers: [
        {'id': 22, 'name': 'Ikki Porc-épic', 'totem': null},
      ],
    ),
  );

  testWidgets(
    'each animateur is listed with their totem and their louveteau totem, and whoever leads the section or the unit is told; their page tells the totems too',
    (tester) async {
      await pumpApp(
        tester,
        server(trainings: withTotems),
        user: baloo,
        location: '/trainings',
      );
      await wholePage(tester);
      expect(find.text('Raksha Louve · Lynx · Chikaï'), findsOneWidget);
      expect(find.text('Chil Milan'), findsOneWidget);
      expect(find.text('Rama Buffle · Bison placide'), findsOneWidget);
      Finder told(String name, String function) => find.descendant(
        of: find.widgetWithText(Card, name),
        matching: find.text(function),
      );
      expect(
        told('Baloo Ours · Ours brun · Akela', 'Animateur responsable'),
        findsOneWidget,
      );
      expect(find.text('Animateur responsable'), findsOneWidget);
      expect(told('Hathi Éléphant', 'Animateur d’unité'), findsOneWidget);

      await press(tester, find.text('Raksha Louve · Lynx · Chikaï'));
      expect(find.text('Totem : Lynx'), findsOneWidget);
      expect(find.text('Totem louveteau : Chikaï'), findsOneWidget);
    },
  );

  testWidgets(
    'a search finds by first name, by last name, by totem and by louveteau totem, whatever the accents, among the animateurs and the pi-days noted; cleared, the whole page is back',
    (tester) async {
      await pumpApp(
        tester,
        server(trainings: withTotems),
        user: baloo,
        location: '/trainings',
      );
      await wholePage(tester);
      final all = names(tester);
      for (final (typed, found) in [
        ('raksha', ['Raksha Louve']),
        ('elephant', ['Hathi Éléphant']),
        ('ours brun', ['Baloo Ours']),
        ('chikai', ['Raksha Louve']),
        ('bison', ['Rama Buffle']),
        ('zèbre', <String>[]),
      ]) {
        await tester.enterText(field('Rechercher par nom ou par totem'), typed);
        await tester.pumpAndSettle();
        expect(names(tester), found, reason: typed);
        expect(find.text('Mon parcours'), findsNothing);
        expect(find.text('Noter un pi-days'), findsNothing);
        expect(
          find.text('Personne ne correspond.'),
          found.isEmpty ? findsOneWidget : findsNothing,
        );
      }
      await press(tester, find.byTooltip('Effacer'));
      expect(names(tester), all);
      expect(find.text('Mon parcours'), findsOneWidget);
      expect(find.text('Noter un pi-days'), findsOneWidget);
    },
  );

  testWidgets(
    'the T1, the T2 and the T3 keep those who followed every one chosen: the pi-days stand for the T1, a T2 to come does not count, and the T1 the unit staff followed before is shown',
    (tester) async {
      await pumpApp(
        tester,
        server(
          trainings: () => {
            ...withTotems(),
            'people': [
              balooPath(),
              rakshaPath,
              path(14, 'Chil Milan'),
              path(
                15,
                'Hathi Éléphant',
                steps: [step(41, 't1', '2015-11-01')],
                paths: [
                  standing('leader', ['t2', 't3', 'tu', 'tu', 'camp']),
                  standing('unit', everythingOfUnit),
                ],
              ),
            ],
          },
        ),
        user: baloo,
        location: '/trainings',
      );
      await wholePage(tester);
      final all = names(tester);
      Finder chip(String label) => find.widgetWithText(FilterChip, label);
      final hathi = find.widgetWithText(Card, 'Hathi Éléphant');
      expect(pills(tester, hathi), isNot(contains('T1 ✓')));

      await press(tester, chip('T1'));
      expect(names(tester), ['Baloo Ours', 'Raksha Louve', 'Hathi Éléphant']);
      expect(pills(tester, hathi), contains('T1 ✓'));
      await press(tester, chip('T2'));
      expect(names(tester), ['Raksha Louve']);
      await tester.enterText(field('Rechercher par nom ou par totem'), 'baloo');
      await tester.pumpAndSettle();
      expect(find.text('Personne ne correspond.'), findsOneWidget);

      await press(tester, find.byTooltip('Effacer'));
      await press(tester, chip('T1'));
      await press(tester, chip('T2'));
      expect(names(tester), all);
      await press(tester, chip('T3'));
      expect(names(tester), ['Raksha Louve']);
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
    'the unit staff follows a path of its own, without a brevet: a Bon to go day, a JANU, four relais and, more, a JANU or two relais, of which what is still to do is told',
    (tester) async {
      var hathi = hathiPath();
      await pumpApp(
        tester,
        server(trainings: () => page(hathi: hathi)),
        user: baloo,
        location: '/trainings',
      );
      await wholePage(tester);
      await press(tester, find.text('Hathi Éléphant'));
      await wholePage(tester);
      expect(find.text('Parcours'), findsOneWidget);
      expect(told(tester, 'Journée Bon to go'), 'À faire');
      expect(told(tester, 'JANU'), 'À faire');
      expect(told(tester, 'Relais'), 'À faire : encore 4 sur 4');
      expect(told(tester, 'En plus'), 'À faire : une JANU ou deux relais');
      expect(told(tester, 'Bûchettes'), 'À la fin du parcours');
      expect(row('Brevet d’animateur'), findsNothing);
      expect(row('T1 ou pi-days'), findsNothing);

      hathi = hathiPath(
        steps: [
          step(1, 'bon_to_go', '2024-10-12'),
          step(2, 'relais', '2024-11-20'),
          step(3, 'relais', '2025-01-22'),
          step(4, 'janu', '2025-03-15'),
          step(5, 'relais', '2025-04-23'),
          step(6, 'relais', '2025-06-18'),
          step(7, 'relais', '2025-10-22'),
          step(8, 'janu', '2027-03-13'),
        ],
        missing: ['more_relais'],
      );
      await press(tester, find.byTooltip('Retour'));
      await wholePage(tester);
      expect(pills(tester, find.widgetWithText(Card, 'Hathi Éléphant')), [
        'Bon to go ✓',
        'JANU ✓',
        'Relais ✓',
        'Relais ✓',
        'Relais ✓',
        'Relais ✓',
        'En plus',
      ]);
      await press(tester, find.text('Hathi Éléphant'));
      await wholePage(tester);
      expect(told(tester, 'Journée Bon to go'), 'Le 12/10/2024');
      expect(
        [
          for (final tile in tester.widgetList<ListTile>(row('JANU')))
            (tile.subtitle! as Text).data,
        ],
        ['Le 15/03/2025', 'Prévu le 13/03/2027'],
      );
      expect(row('Relais'), findsNWidgets(5));
      expect(told(tester, 'En plus'), 'À faire : une JANU ou un relais');
    },
  );

  testWidgets(
    'a member of the unit staff notes a step of their path, the first one it lacks to start with, on its date; once whole, the bûchettes are to receive',
    (tester) async {
      var hathi = hathiPath(canWrite: true);
      final asked = server(
        trainings: () => page(hathi: hathi),
        more: {
          'POST /api/trainings/people/15/steps': (_) => (201, {'id': 9}),
        },
      );
      await pumpApp(
        tester,
        asked,
        user: baloo,
        location: '/trainings/people/15',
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
          'Journée Bon to go ✓',
          'JANU',
          'Relais',
          'Bûchettes',
          'Autre formation',
        ],
      );
      await pick(tester, 'Date', '12');
      hathi = hathiPath(
        canWrite: true,
        steps: [
          step(9, 'bon_to_go', '2026-12-12'),
          step(1, 'janu', '2025-03-15'),
          step(2, 'janu', '2026-03-14'),
          for (var n = 0; n < 4; n++)
            step(3 + n, 'relais', '2026-0${n + 1}-21'),
        ],
        missing: [],
        completedOn: '2026-12-12',
      );
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('POST /api/trainings/people/15/steps'), [
        {'kind': 'bon_to_go', 'day': '2026-12-12', 'days': null, 'title': ''},
      ]);
      expect(row('En plus'), findsNothing);
      expect(
        told(tester, 'Bûchettes'),
        'À recevoir : parcours terminé le 12/12/2026',
      );

      await press(tester, find.text('Noter une étape'));
      expect(
        find.widgetWithText(ChoiceChip, 'Journée Bon to go'),
        findsNothing,
      );
      expect(
        tester
            .widgetList<ChoiceChip>(find.byType(ChoiceChip))
            .any((chip) => chip.selected),
        isFalse,
      );
    },
  );

  testWidgets(
    'a member of the unit staff who was an animateur notes a step of the path they followed then, a T2 as well as a T1: that path then stands above the unit staff’s; an animateur is offered no such step',
    (tester) async {
      var hathi = hathiPath(canWrite: true);
      final asked = server(
        trainings: () => page(hathi: hathi),
        more: {
          'POST /api/trainings/people/15/steps': (_) => (201, {'id': 9}),
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/trainings');
      await wholePage(tester);
      await press(tester, find.text('Baloo Ours').first);
      await wholePage(tester);
      expect(find.text('Noter une étape'), findsOneWidget);
      expect(
        find.text('Noter une étape du parcours d’animateur'),
        findsNothing,
      );
      await press(tester, find.byTooltip('Retour'));

      await press(tester, find.text('Hathi Éléphant'));
      await wholePage(tester);
      await press(tester, find.text('Noter une étape du parcours d’animateur'));
      expect(
        [
          for (final chip in tester.widgetList<ChoiceChip>(
            find.byType(ChoiceChip),
          ))
            '${(chip.label as Text).data}${chip.selected ? ' ✓' : ''}',
        ],
        [
          'T1',
          'Pi-days',
          'Équivalence au brevet',
          'T2',
          'T3',
          'TU',
          'Camp',
          'Brevet d’animateur',
        ],
      );
      expect(enabled(tester, 'Enregistrer'), isFalse);
      await press(tester, find.widgetWithText(ChoiceChip, 'T2'));
      hathi = path(
        15,
        'Hathi Éléphant',
        canWrite: true,
        steps: [step(9, 't2', '2026-12-29')],
        paths: [
          standing('leader', ['t1', 't3', 'tu', 'tu', 'camp']),
          standing('unit', everythingOfUnit),
        ],
      );
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('POST /api/trainings/people/15/steps'), [
        {'kind': 't2', 'day': '2026-12-29', 'days': null, 'title': ''},
      ]);
      expect(find.text('Parcours d’animateur'), findsOneWidget);
      expect(told(tester, 'T2'), 'Le 29/12/2026');
      expect(told(tester, 'T1 ou pi-days'), 'À faire');
      expect(
        find.text('Noter une étape du parcours d’animateur'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'whoever has both paths reads each under its name, each with its pills in the list, and notes a step of either',
    (tester) async {
      final both = path(
        11,
        'Baloo Ours',
        canWrite: true,
        steps: [
          step(1, 't1', '2024-11-01'),
          step(2, 'bon_to_go', '2026-10-10'),
          step(3, 'buchettes', '2026-09-19'),
        ],
        paths: [
          standing('leader', [
            't2',
            't3',
            'tu',
            'tu',
            'camp',
          ], brevetBy: '2027-11-01'),
          standing('unit', everythingOfUnit.sublist(1)),
        ],
      );
      final asked = server(trainings: () => page(mine: both));
      await pumpApp(tester, asked, user: baloo, location: '/trainings');
      await wholePage(tester);
      Finder card(String name) => find.widgetWithText(Card, name);
      expect(pills(tester, card('Baloo Ours').first), [
        'T1 ✓',
        'T2',
        'Camp',
        'T3',
        'TU',
        'TU',
        'Bon to go ✓',
        'JANU',
        'Relais',
        'Relais',
        'Relais',
        'Relais',
        'En plus',
      ]);
      expect(pills(tester, card('Baloo Ours').last), [
        'T1 ✓',
        'T2',
        'Camp',
        'T3',
        'TU',
        'TU',
      ]);

      await press(tester, find.text('Baloo Ours').first);
      await wholePage(tester);
      expect(find.text('Parcours d’animateur'), findsOneWidget);
      expect(find.text('Parcours du staff d’unité'), findsOneWidget);
      expect(find.text('Parcours'), findsNothing);
      expect(told(tester, 'T1'), 'Le 01/11/2024');
      expect(told(tester, 'Journée Bon to go'), 'Le 10/10/2026');
      expect(
        [
          for (final tile in tester.widgetList<ListTile>(row('Bûchettes')))
            (tile.subtitle! as Text).data,
        ],
        ['Reçues le 19/09/2026', 'Reçues le 19/09/2026'],
      );
      await press(tester, find.text('Noter une étape'));
      expect(
        [
          for (final chip in tester.widgetList<ChoiceChip>(
            find.byType(ChoiceChip),
          ))
            '${(chip.label as Text).data}${chip.selected ? ' ✓' : ''}',
        ],
        [
          'T2 ✓',
          'T3',
          'TU',
          'Camp',
          'Brevet d’animateur',
          'JANU',
          'Relais',
          'Autre formation',
        ],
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
              {'id': 22, 'name': 'Ikki Porc-épic', 'totem': 'Hérisson'},
              {'id': 23, 'name': 'Tabaqui Chacal', 'totem': null},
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
      await press(tester, find.text('Ikki Porc-épic · Hérisson').last);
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
