import 'dart:convert';

import 'package:admin_scouts/core/models.dart';
import 'package:admin_scouts/ui/messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Route;

import 'pdf_text.dart';
import 'schedule_test.dart' show activity, baloo, hathi, page, server;
import 'support.dart';

/// The name, the text and the sheets of the PDF the schedule saves of the scout year it shows,
/// [before] it is asked for.
Future<({String name, String text, int sheets})> export(
  WidgetTester tester,
  FakeServer server, {
  Map<String, dynamic>? user,
  Future<void> Function()? before,
}) async {
  final files = FakeFilePick([]);
  await pumpApp(
    tester,
    server,
    user: user ?? baloo,
    files: files,
    location: '/schedule',
  );
  await before?.call();
  // The fonts are read from the disk.
  await tester.runAsync(() async {
    await tester.tap(find.byTooltip('Exporter en PDF'));
    while (files.saved.isEmpty) {
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  });
  await tester.pumpAndSettle();
  final (:name, :pdf) = files.saved.single;
  return (
    name: name,
    text: pdfText(pdf),
    // A4, laid flat.
    sheets: '/MediaBox[0 0 841.88976 595.27559]'
        .allMatches(latin1.decode(pdf))
        .length,
  );
}

void main() {
  final now = DateUtils.dateOnly(DateTime.now());

  testWidgets(
    'a member exports the scout year shown as a PDF, on one A4 sheet laid flat: a column a month from September to August under its year, a line a day, each activity and each council of the CU on the day it starts, again in each month it goes on in, and what the colours stand for',
    (tester) async {
      final (:name, :text, :sheets) = await export(
        tester,
        server(
          schedule: () => page(
            activities: [
              ...page()['activities'] as List<Map<String, dynamic>>,
              activity(
                5,
                '2027-07-28',
                kind: 'camp',
                toDay: '2027-08-05',
                startsAt: null,
                endsAt: null,
                title: 'Grand camp (Troupe)',
                sectionIds: [3],
              ),
            ],
          ),
        ),
      );
      expect(name, 'Calendrier 2026-2027 - ${isoDate(now)}.pdf');
      expect(sheets, 1);
      expect(
        text,
        startsWith(
          'Calendrier de l’unité Année scoute 2026-2027 · situation au ${frDate(now)} '
          '2026 2027 '
          'Septembre Octobre Novembre Décembre Janvier Février Mars Avril Mai Juin Juillet Août '
          '1 Ma 2 Me 3 Je 4 Ve 5 Sa 6 Di 7 Lu ',
        ),
      );
      // September has no 31st.
      expect(
        text,
        contains('29 Ma 30 Me 1 Je 2 Ve 3 Sa 4 Di Réunion 14-18 5 Lu'),
      );
      expect(
        text,
        contains('15 Je 16 Ve Weekend de Toussaint 17 Sa 18 Di 19 Lu'),
      );
      expect(text, contains('9 Sa 10 Di Réunion 9h30-17 11 Lu'));
      expect(text, contains('19 Ma 20 Me CU 21 Je'));
      expect(text, contains('30 Me 1 Je Grand camp (Meute) 2 Ve'));
      expect(
        text,
        contains(
          '27 Ma 28 Me Grand camp (Troupe) 29 Je 30 Ve 31 Sa '
          '1 Di Grand camp (Troupe) 2 Lu',
        ),
      );
      expect(
        text,
        endsWith('Réunion Weekend Grand camp CU Samedi Dimanche Jour férié'),
      );
    },
  );

  testWidgets(
    'the PDF names the public holidays of Belgium on their days, Easter and Pentecost where the year has them, but for one something is planned on',
    (tester) async {
      final (name: _, :text, sheets: _) = await export(
        tester,
        server(
          schedule: () => page(
            activities: [
              activity(
                1,
                '2026-11-11',
                kind: 'other',
                startsAt: null,
                endsAt: null,
                title: 'Relais sacré',
              ),
            ],
          ),
        ),
      );
      for (final days in [
        '31 Sa 1 Di Toussaint 2 Lu',
        '11 Me Relais sacré 12 Je',
        '25 Ve Noël 26 Sa',
        '1 Ve Jour de l’an 2 Sa',
        '28 Di Pâques 29 Lu Lundi de Pâques 30 Ma',
        '1 Sa Fête du travail 2 Di',
        '6 Je Ascension 7 Ve',
        '16 Di Pentecôte 17 Lu Lundi de Pentecôte 18 Ma',
        '21 Me Fête nationale 22 Je',
        '15 Di Assomption 16 Lu',
      ]) {
        expect(text, contains(days));
      }
      expect(text, isNot(contains('Armistice')));
    },
  );

  testWidgets(
    'the year exported is the one the schedule shows, once another is turned to',
    (tester) async {
      var read = 2026;
      final fake = server(
        schedule: () => page(
          year: read,
          activities: [activity(1, read == 2026 ? '2026-10-04' : '2026-03-08')],
        ),
      );
      final (:name, :text, sheets: _) = await export(
        tester,
        fake,
        before: () async {
          read = 2025;
          await tester.tap(find.byTooltip('Année précédente'));
          await tester.pumpAndSettle();
        },
      );
      expect(fake.requests.last.query, {'year': '2025'});
      expect(name, 'Calendrier 2025-2026 - ${isoDate(now)}.pdf');
      expect(text, contains('Année scoute 2025-2026'));
      expect(text, contains('2025 2026 Septembre'));
      // 8 March 2026 is a Sunday.
      expect(text, contains('7 Sa 8 Di Réunion 14-18 9 Lu'));
    },
  );

  testWidgets(
    'the unit staff exports a year in draft with its drafts, said to be so',
    (tester) async {
      final (name: _, :text, sheets: _) = await export(
        tester,
        server(
          schedule: () => page(
            writes: true,
            drafts: true,
            activities: [activity(1, '2026-10-04', draft: true)],
          ),
        ),
        user: hathi,
      );
      expect(
        text,
        contains(
          'Année scoute 2026-2027 · situation au ${frDate(now)} · brouillon',
        ),
      );
      expect(text, contains('4 Di Réunion 14-18 5 Lu'));
      expect(text, endsWith('Réunion CU Brouillon Samedi Dimanche Jour férié'));
    },
  );

  testWidgets(
    'a title longer than its day holds is cut short, and what the PDF’s font cannot write, as an emoji, is left out of it',
    (tester) async {
      final (name: _, :text, sheets: _) = await export(
        tester,
        server(
          schedule: () => page(
            activities: [
              activity(
                1,
                '2026-10-03',
                kind: 'other',
                title:
                    'Journée des parents, jeux, barbecue et remise des badges de fin d’année au local',
              ),
              activity(2, '2026-10-04', kind: 'other', title: '24h vélo 🚲'),
            ],
          ),
        ),
      );
      expect(
        text,
        matches(RegExp(r'3 Sa Journée des parents, jeux,[^0-9]*… 4 Di')),
      );
      expect(text, contains('4 Di 24h vélo 5 Lu'));
    },
  );
}
