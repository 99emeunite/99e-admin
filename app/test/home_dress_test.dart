import 'dart:math';

import 'package:admin_scouts/core/feasts.dart';
import 'package:admin_scouts/data/app_state.dart';
import 'package:admin_scouts/data/device_store.dart';
import 'package:admin_scouts/main.dart';
import 'package:admin_scouts/ui/home_dress.dart';
import 'package:admin_scouts/ui/home_rows.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// A drawing of a dress, by its name in assets/home: under the fold too, where a long page puts
/// its scene.
Finder _drawing(String name) => find.byWidgetPredicate(
  (w) =>
      w is SvgPicture &&
      (w.bytesLoader as SvgAssetLoader).assetName == 'assets/home/$name.svg',
  skipOffstage: false,
);

const _phone = Size(400, 800);
const _desk = Size(1100, 800);

/// The home page on [day], on a [screen] of that size.
Future<void> _open(
  WidgetTester tester,
  DateTime day, {
  Map<String, dynamic>? user,
  Size screen = _phone,
}) async {
  user ??= userJson(id: 2, name: 'Baloo', isAdmin: false);
  final server = FakeServer({
    'GET /api/me': (_) => (200, {'user': user}),
    'GET /api/auth/status': (_) => (200, status()),
  });
  tester.view.physicalSize = screen * tester.view.devicePixelRatio;
  addTearDown(tester.view.resetPhysicalSize);
  await pumpApp(tester, server, user: user, now: () => day);
  await tester.binding.setSurfaceSize(screen);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'on a feast, the home page greets the member for it, with a wish and its scene at the foot of the page: New Year’s Day, Epiphany, the Chinese New Year with the animal of its year, Candlemas, Saint Valentine’s Day, Shrove Tuesday, World Scout Day, International Women’s Day, Pi Day, Saint Patrick’s Day, World Water Day, April Fools’ Day, Earth Day, Saint George’s Day, 1 May, 4 May, the birthday of the Belgian railway, the International Day Against Homophobia, Transphobia and Biphobia, Mother’s Day on the second Sunday of May and Father’s Day on that of June, Dinosaur Day, the day of Waterloo, Belgium’s National Day, the birthday of Harry Potter, the night of the Perseids, a Friday the 13th, the International Day of Peace, Halloween, the two days of the Día de los Muertos, 11 November, World Children’s Day, the International Day of Persons with Disabilities, Christmas Jumper Day, Easter Sunday, Saint Nicholas, Christmas and New Year’s Eve',
    (tester) async {
      for (final (day, feast, greeting, wish) in [
        (DateTime(2027), 'nouvelAn', 'Bonne année', 'Cap sur 2027 !'),
        (
          DateTime(2027, 1, 6),
          'epiphanie',
          'Bonne fête des Rois',
          'Qui aura la fève cette année ?',
        ),
        (
          DateTime(2027, 2, 6),
          'nouvelAnChinois',
          'Xin nian kuai le',
          'Voici l’année de la Chèvre !',
        ),
        (
          DateTime(2028, 1, 26),
          'nouvelAnChinois',
          'Xin nian kuai le',
          'Voici l’année du Singe !',
        ),
        (
          DateTime(2027, 2, 2),
          'chandeleur',
          'Bonne Chandeleur',
          'À la Chandeleur, l’hiver se meurt ou prend vigueur.',
        ),
        (
          DateTime(2027, 2, 14),
          'valentin',
          'Bonne Saint-Valentin',
          'La 99e t’aime… et c’est réciproque, on espère.',
        ),
        (
          DateTime(2026, 2, 17),
          'carnaval',
          'Joyeux Carnaval',
          'Et toi, en quoi te déguises-tu ?',
        ),
        (
          DateTime(2027, 2, 9),
          'carnaval',
          'Joyeux Carnaval',
          'Et toi, en quoi te déguises-tu ?',
        ),
        (
          DateTime(2026, 2, 22),
          'scoutisme',
          'Bonne fête du scoutisme',
          'Le 22 février 1857 naissait Baden-Powell.',
        ),
        (
          DateTime(2027, 3, 8),
          'femmes',
          'C’est le 8 mars',
          'Sans elles, il manquerait la moitié des étoiles.',
        ),
        (
          DateTime(2027, 3, 14),
          'pi',
          'Bon jour de π',
          '3,14159 26535… tu connais la suite ?',
        ),
        (
          DateTime(2027, 3, 17),
          'patrick',
          'Bonne Saint-Patrick',
          'Aujourd’hui, tout le monde est un peu irlandais.',
        ),
        // In the week of the spring equinox.
        (
          DateTime(2027, 3, 22),
          'eau',
          'Il pleut, il mouille',
          'C’est la fête à la grenouille… et la journée mondiale de l’eau.',
        ),
        (
          DateTime(2027, 4, 1),
          'poissonAvril',
          'Poisson d’avril',
          'Aujourd’hui, on nage en plein n’importe quoi.',
        ),
        (
          DateTime(2027, 4, 22),
          'terre',
          'Bon Jour de la Terre',
          'On n’en a qu’une : prends-en soin.',
        ),
        (
          DateTime(2027, 4, 23),
          'georges',
          'Bonne Saint-Georges',
          'Bonne fête au patron des scouts… et à son dragon.',
        ),
        (
          DateTime(2027, 5, 1),
          'premierMai',
          'Bon 1er mai',
          'Aujourd’hui, même la compta fait relâche.',
        ),
        (
          DateTime(2027, 5, 4),
          'quatreMai',
          'Que la Force soit avec toi',
          'May the 4th be with you.',
        ),
        (
          DateTime(2027, 5, 5),
          'rail',
          'En voiture',
          '5 mai 1835 : le premier train du continent quitte Bruxelles.',
        ),
        (
          DateTime(2027, 5, 17),
          'dixSeptMai',
          'C’est le 17 mai',
          'Ici, tu peux être toi.',
        ),
        (
          DateTime(2027, 5, 9),
          'feteMeres',
          'C’est la fête des mères',
          'Un petit-déjeuner au lit, ça compte comme B.A.',
        ),
        (
          DateTime(2027, 6, 1),
          'dinosaures',
          'Rrrooaar',
          'Bonne journée mondiale des dinosaures !',
        ),
        (
          DateTime(2027, 6, 13),
          'fetePeres',
          'C’est la fête des pères',
          'Une pause dans le blocus pour appeler ton papa ?',
        ),
        (
          DateTime(2027, 6, 18),
          'waterloo',
          'Waterloo, morne plaine',
          '18 juin 1815, à deux pas d’ici.',
        ),
        (
          DateTime(2027, 7, 21),
          'feteNationale',
          'Bonne fête nationale',
          'Une frite, une gaufre, et vive la Belgique !',
        ),
        (
          DateTime(2027, 7, 31),
          'potter',
          'Méfait accompli',
          '31 juillet : bon anniversaire, Harry Potter !',
        ),
        (
          DateTime(2027, 8, 12),
          'perseides',
          'Belle nuit des Perséides',
          'Lève les yeux : une étoile filante, un vœu.',
        ),
        (
          DateTime(2027, 8, 13),
          'vendredi13',
          'Bon vendredi 13',
          'Un scout n’est pas superstitieux… ça porte malheur.',
        ),
        (
          DateTime(2027, 9, 21),
          'paix',
          'Bonne journée de la Paix',
          'Sème la paix autour de toi.',
        ),
        (
          DateTime(2027, 10, 31),
          'halloween',
          'Joyeux Halloween',
          'Des bonbons ou un sort ?',
        ),
        for (final day in [1, 2])
          (
            DateTime(2027, 11, day),
            'muertos',
            'Feliz Día de Muertos',
            'Aujourd’hui, on fête ceux qu’on n’oublie pas.',
          ),
        (
          DateTime(2027, 11, 11),
          'armistice',
          'N’oublions pas',
          '11 novembre 1918, 11 heures : les armes se taisent.',
        ),
        (
          DateTime(2027, 11, 20),
          'enfance',
          'Bonne journée de l’enfance',
          'Jouer est un droit. Merci de le faire vivre.',
        ),
        (
          DateTime(2027, 12, 3),
          'handicap',
          'C’est le 3 décembre',
          'Autour du feu, il y a une place pour chacun.',
        ),
        (
          DateTime(2027, 12, 17),
          'pullNoel',
          'Sors ton pull de Noël',
          'Plus il est moche, mieux c’est.',
        ),
        // The third Friday of December on the day of the winter solstice.
        (
          DateTime(2029, 12, 21),
          'pullNoel',
          'Sors ton pull de Noël',
          'Plus il est moche, mieux c’est.',
        ),
        // Easter Sunday on 1 April.
        (
          DateTime(2029, 4, 1),
          'paques',
          'Joyeuses Pâques',
          'Bonne chasse aux œufs !',
        ),
        (
          DateTime(2026, 4, 5),
          'paques',
          'Joyeuses Pâques',
          'Bonne chasse aux œufs !',
        ),
        (
          DateTime(2027, 3, 28),
          'paques',
          'Joyeuses Pâques',
          'Bonne chasse aux œufs !',
        ),
        (
          DateTime(2026, 12, 6),
          'nicolas',
          'Bonne Saint-Nicolas',
          'As-tu été sage cette année ?',
        ),
        (
          DateTime(2026, 12, 25),
          'noel',
          'Joyeux Noël',
          'Paix et joie à toi et aux tiens.',
        ),
        (
          DateTime(2026, 12, 31, 20),
          'sylvestre',
          'Bon réveillon',
          'Merci pour tout ce que tu as donné cette année.',
        ),
      ]) {
        await _open(tester, day);
        expect(find.text('$greeting, Baloo !'), findsOneWidget);
        expect(find.text(wish), findsOneWidget);
        expect(_drawing('${feast}_scene'), findsOneWidget);
      }
      // On the signpost of New Year's Day, the last of them.
      await _open(tester, DateTime(2027));
      expect(find.text('2027', skipOffstage: false), findsOneWidget);

      // The day after Easter, the first Sunday of May and the second Friday of December.
      for (final day in [
        DateTime(2026, 4, 6, 10),
        DateTime(2027, 5, 2, 10),
        DateTime(2027, 12, 10, 10),
      ]) {
        await _open(tester, day);
        expect(find.text('Bonjour Baloo'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'on a day without a feast the home page greets as ever and shows a scenery in the colours of the season; the nine sceneries pass, one a day, before any comes back, and a feast among those days takes none',
    (tester) async {
      var now = DateTime(2027, 7, 15, 10);
      final user = userJson(id: 2, name: 'Baloo', isAdmin: false);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': user}),
        'GET /api/auth/status': (_) => (200, status()),
      });
      tester.view.physicalSize = _phone * tester.view.devicePixelRatio;
      addTearDown(tester.view.resetPhysicalSize);
      await pumpApp(tester, server, user: user, now: () => now);
      await tester.binding.setSurfaceSize(_phone);
      await tester.pumpAndSettle();
      Future<void> comeBack(DateTime day) async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        now = day;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
      }

      HomeDress dress() => tester
          .widget<HomeScene>(find.byType(HomeScene, skipOffstage: false))
          .dress;

      final shown = <Enum>[];
      for (var day = 15; day <= 25; day++) {
        await comeBack(DateTime(2027, 7, day, 10));
        if (day == 21) {
          expect(_drawing('feteNationale_scene'), findsOneWidget);
          continue;
        }
        expect(find.text('Bonjour Baloo'), findsOneWidget);
        expect(dress().season, Season.ete);
        expect(_drawing('${dress().occasion.name}_ete_scene'), findsOneWidget);
        expect(_drawing('ete_jour_3'), findsWidgets);
        shown.add(dress().occasion);
      }
      expect(shown.take(9).toSet(), Scenery.values.toSet());
      expect(shown[9], isNot(shown[8]));

      await comeBack(DateTime(2027, 7, 25, 20));
      expect(find.text('Bonsoir Baloo'), findsOneWidget);
      expect(dress().occasion, shown[9]);

      await comeBack(DateTime(2027, 11, 18, 10));
      expect(
        _drawing('${dress().occasion.name}_automne_scene'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a season dresses the home page for a week from the day of its equinox or solstice',
    (tester) async {
      for (final (day, greeting) in [
        (DateTime(2026, 3, 19), 'Bonjour Baloo'),
        (DateTime(2026, 3, 20), 'Bon printemps, Baloo !'),
        (DateTime(2026, 3, 26), 'Bon printemps, Baloo !'),
        (DateTime(2026, 3, 27), 'Bonjour Baloo'),
        (DateTime(2026, 6, 23), 'Bon été, Baloo !'),
        (DateTime(2026, 9, 25), 'Bon automne, Baloo !'),
        (DateTime(2026, 12, 23), 'Bon hiver, Baloo !'),
        (DateTime(2027, 12, 24), 'Bon hiver, Baloo !'),
      ]) {
        await _open(tester, day.add(const Duration(hours: 10)));
        expect(find.text(greeting), findsOneWidget);
      }
    },
  );

  testWidgets(
    'the feast of the day comes before the season, and the birthday of the member the account is linked to before both: on 28 February for who was born on the 29th, in a year without one',
    (tester) async {
      Map<String, dynamic> born(String? birthday) =>
          userJson(id: 2, name: 'Baloo', isAdmin: false, birthday: birthday);
      for (final (day, birthday, greeting) in [
        (DateTime(2026, 12, 25, 10), null, 'Joyeux Noël, Baloo !'),
        (DateTime(2026, 12, 25, 10), '12-25', 'Bon anniversaire, Baloo !'),
        (DateTime(2026, 6, 22, 10), '06-22', 'Bon anniversaire, Baloo !'),
        (DateTime(2026, 6, 22, 10), '06-23', 'Bon été, Baloo !'),
        (DateTime(2027, 2, 28, 10), '02-29', 'Bon anniversaire, Baloo !'),
        (DateTime(2028, 2, 28, 10), '02-29', 'Bonjour Baloo'),
        (DateTime(2028, 2, 29, 10), '02-29', 'Bon anniversaire, Baloo !'),
      ]) {
        await _open(tester, day, user: born(birthday));
        expect(find.text(greeting), findsOneWidget);
      }
      expect(
        find.text('Toute la 99e te souhaite une belle journée.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'the day a section of the member leaves for camp, the home page wishes them a good camp: before the feast of the day, after their birthday, and on no other day',
    (tester) async {
      Map<String, dynamic> leaving(String? birthday) => userJson(
        id: 2,
        name: 'Baloo',
        isAdmin: false,
        birthday: birthday,
        campDays: ['2027-05-04', '2027-07-01'],
      );
      for (final (day, birthday, greeting) in [
        (DateTime(2027, 7, 1, 10), null, 'C’est le grand départ, Baloo !'),
        (DateTime(2027, 5, 4, 10), null, 'C’est le grand départ, Baloo !'),
        (DateTime(2027, 7, 1, 10), '07-01', 'Bon anniversaire, Baloo !'),
        (DateTime(2027, 7, 2, 10), null, 'Bonjour Baloo'),
        (DateTime(2028, 7, 1, 10), null, 'Bonjour Baloo'),
      ]) {
        await _open(tester, day, user: leaving(birthday));
        expect(find.text(greeting), findsOneWidget);
      }
      await _open(tester, DateTime(2027, 7, 1, 10), user: leaving(null));
      expect(find.text('Bon camp à toute la section !'), findsOneWidget);
      expect(_drawing('camp_scene'), findsOneWidget);
    },
  );

  testWidgets(
    'on the day of the unit’s passages the home page says « Ce n’est qu’un au revoir… »: before the feast of the day, after the departure for camp, and on no other day',
    (tester) async {
      Map<String, dynamic> member({List<String> campDays = const []}) =>
          userJson(
            id: 2,
            name: 'Baloo',
            isAdmin: false,
            campDays: campDays,
            passageDays: ['2027-09-25'],
          );
      // In the week of the autumn equinox.
      await _open(tester, DateTime(2027, 9, 25, 10), user: member());
      expect(find.text('Bons Passages, Baloo !'), findsOneWidget);
      expect(find.text('Ce n’est qu’un au revoir…'), findsOneWidget);
      expect(_drawing('passages_scene'), findsOneWidget);

      await _open(
        tester,
        DateTime(2027, 9, 25, 10),
        user: member(campDays: ['2027-09-25']),
      );
      expect(find.text('C’est le grand départ, Baloo !'), findsOneWidget);
      await _open(tester, DateTime(2027, 9, 26, 10), user: member());
      expect(find.text('Bon automne, Baloo !'), findsOneWidget);
    },
  );

  testWidgets(
    'on both days of the weekend of the Opération Arc-en-Ciel the home page goes from door to door, « Bonne récolte » and « Ding dong ! C’est pour l’opération Arc-en-Ciel. »: before the feast of the day and the season, after the unit’s passages, and on no other day',
    (tester) async {
      Map<String, dynamic> member({List<String> passageDays = const []}) =>
          userJson(
            id: 2,
            name: 'Baloo',
            isAdmin: false,
            passageDays: passageDays,
            arcEnCielDays: ['2027-03-20', '2027-03-21'],
          );
      // The first two days of spring.
      for (final day in [20, 21]) {
        await _open(tester, DateTime(2027, 3, day, 10), user: member());
        expect(find.text('Bonne récolte, Baloo !'), findsOneWidget);
        expect(
          find.text('Ding dong ! C’est pour l’opération Arc-en-Ciel.'),
          findsOneWidget,
        );
        expect(_drawing('arcEnCiel_scene'), findsOneWidget);
      }

      await _open(
        tester,
        DateTime(2027, 3, 20, 10),
        user: member(passageDays: ['2027-03-20']),
      );
      expect(find.text('Bons Passages, Baloo !'), findsOneWidget);
      await _open(tester, DateTime(2027, 3, 23, 10), user: member());
      expect(find.text('Bon printemps, Baloo !'), findsOneWidget);
    },
  );

  testWidgets(
    'the home page and its bar wear the colours of the dress, the same on a light and on a dark device; the other pages keep the app’s',
    (tester) async {
      Color ground() =>
          Theme.of(tester.element(find.byType(AppBar))).colorScheme.surface;
      for (final device in Brightness.values) {
        tester.platformDispatcher.platformBrightnessTestValue = device;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await _open(tester, DateTime(2026, 12, 25, 10));
        expect(ground(), const Color(0xFF0C1F45));
        expect(
          Theme.of(tester.element(find.text('Compta'))).brightness,
          Brightness.dark,
        );
        await tester.tap(find.byTooltip('Mon compte'));
        await tester.pumpAndSettle();
        expect(
          Theme.of(tester.element(find.byType(AppBar))).brightness,
          device,
        );
        expect(ground(), isNot(const Color(0xFF0C1F45)));
        await tester.tap(find.byTooltip('Modules'));
        await tester.pumpAndSettle();

        await _open(tester, DateTime(2026, 4, 5, 10));
        expect(ground(), const Color(0xFFDCEFF8));
        expect(
          Theme.of(tester.element(find.text('Compta'))).brightness,
          Brightness.light,
        );
      }
    },
  );

  testWidgets(
    'the ornament beside the greeting gives way when the greeting and the wish need the width',
    (tester) async {
      await _open(tester, DateTime(2026, 6, 22, 10), screen: _desk);
      expect(find.text('Bon été, Baloo !'), findsOneWidget);
      expect(_drawing('ete_header'), findsOneWidget);

      await _open(
        tester,
        DateTime(2026, 6, 22, 10),
        screen: _desk,
        user: userJson(
          id: 2,
          name: 'Baloo',
          isAdmin: false,
          totem: 'Ours brun attentif et patient',
        ),
      );
      expect(
        find.text('Bon été, Ours brun attentif et patient !'),
        findsOneWidget,
      );
      expect(_drawing('ete_header'), findsNothing);
    },
  );

  testWidgets(
    'a dress scatters its small things between the crests of each row and at its sides, as many rows and columns as the member has modules and the page is wide',
    (tester) async {
      Finder scattered() => find.byWidgetPredicate(
        (w) =>
            w is SvgPicture &&
            RegExp(
              r'assets/home/automne_\d\.svg',
            ).hasMatch((w.bytesLoader as SvgAssetLoader).assetName),
      );
      // Ten modules: three rows of three and one alone, each with a thing at both sides.
      await _open(tester, DateTime(2026, 9, 25, 10));
      expect(find.text('Cotisations'), findsNothing);
      expect(scattered(), findsNWidgets(4 * (2 + 2)));

      // Twelve modules six abreast, on a screen wide enough to leave room at both sides.
      await _open(
        tester,
        DateTime(2026, 9, 25, 10),
        screen: _desk,
        user: userJson(id: 2, name: 'Baloo', isAdmin: false, unitStaff: true),
      );
      expect(find.text('Cotisations'), findsOneWidget);
      expect(scattered(), findsNWidgets(2 * (5 + 2)));
    },
  );

  testWidgets(
    'on World Scout Day the profile of Baden-Powell stands behind the crests, down to the foot of the page where the hills hide its tip; another feast has nothing behind its crests',
    (tester) async {
      final profile = _drawing('scoutisme_backdrop');
      for (final screen in [_phone, _desk]) {
        await _open(tester, DateTime(2027, 2, 22, 10), screen: screen);
        final behind = tester.getRect(profile);
        expect(
          behind.bottom,
          tester.getRect(find.byType(HomeScene, skipOffstage: false)).bottom,
        );
        expect(behind.contains(tester.getCenter(find.text('Membres'))), isTrue);
        final drawings = tester
            .widgetList<SvgPicture>(find.byType(SvgPicture))
            .map((w) => (w.bytesLoader as SvgAssetLoader).assetName)
            .toList();
        expect(
          drawings.indexOf('assets/home/scoutisme_backdrop.svg'),
          lessThan(drawings.indexWhere((d) => d.startsWith('assets/modules/'))),
        );
        expect(
          drawings.indexOf('assets/home/scoutisme_backdrop.svg'),
          lessThan(drawings.indexOf('assets/home/scoutisme_scene.svg')),
        );
      }

      await _open(tester, DateTime(2027, 4, 23, 10));
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is SvgPicture &&
              (w.bytesLoader as SvgAssetLoader).assetName.endsWith(
                '_backdrop.svg',
              ),
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'the scene stands whole at the foot of the screen, under the modules, without scrolling: as drawn where the screen leaves it the room, smaller where it does not, and the strip under the bar smaller by as much; on a screen the modules alone run past, the dress is as drawn, its scene at the end of the page',
    (tester) async {
      double scrolled() => tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position
          .maxScrollExtent;
      Rect scene() =>
          tester.getRect(find.byType(HomeScene, skipOffstage: false));

      const drawn = 132 * 400 / 390;
      for (final (height, fits) in [
        (1000.0, true),
        (870.0, true),
        (500.0, false),
      ]) {
        await _open(
          tester,
          DateTime(2026, 12, 25, 10),
          screen: Size(400, height),
        );
        if (fits) {
          expect(scrolled(), 0);
          expect(scene().bottom, height);
          expect(
            scene().top,
            greaterThanOrEqualTo(tester.getRect(find.text('Explos π')).bottom),
          );
        } else {
          expect(scrolled(), greaterThan(0));
        }
        height == 870
            ? expect(scene().height, lessThan(drawn / 2))
            : expect(scene().height, closeTo(drawn, .01));
      }

      // Winter has a strip, 46 high as drawn, and a scene of 142.
      double strip() => tester.getSize(find.byType(HomeStrip)).height;
      await _open(
        tester,
        DateTime(2026, 12, 22, 10),
        screen: const Size(400, 1100),
      );
      expect(strip(), 46);
      expect(scene().height, closeTo(142 * 400 / 390, .01));

      await _open(
        tester,
        DateTime(2026, 12, 22, 10),
        screen: const Size(400, 900),
      );
      expect(scrolled(), 0);
      expect(scene().bottom, 900);
      expect(strip(), inExclusiveRange(10, 40));
      expect(strip() / 46, closeTo(scene().height / (142 * 400 / 390), .001));
    },
  );

  testWidgets(
    'the line a dress runs along the rows starts over the corner of the first row, not at the edge of a wide screen, and comes down from under the last row to the scene at the foot of a tall one: the decimals of π on Pi Day, the trail at Easter',
    (tester) async {
      final rows = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.foregroundPainter is RowDecorPainter,
      );
      // What the row and its decor draw, on the screen: a digit by where it is put, a dash of the
      // trail by its bounds.
      List<Rect> drawn(Finder row) {
        final marks = <Rect>[];
        expect(
          tester.renderObject(row),
          paints..everything((method, arguments) {
            if (method == #drawParagraph) {
              marks.add((arguments[1] as Offset) & Size.zero);
            } else if (method == #drawPath) {
              marks.add((arguments[0] as Path).getBounds());
            }
            return true;
          }),
        );
        return [for (final mark in marks) mark.shift(tester.getTopLeft(row))];
      }

      for (final day in [
        DateTime(2027, 3, 14, 10),
        DateTime(2027, 3, 28, 10),
      ]) {
        await _open(tester, day, screen: const Size(1600, 900));
        // Ten modules six abreast, in the middle 720 of the screen.
        expect(rows, findsNWidgets(2));
        final first = tester.getRect(rows.first);
        expect(first.left, 456);
        final marks = drawn(rows.first);
        expect(
          marks.map((mark) => mark.left).reduce(min),
          inInclusiveRange(first.left - 24, first.left),
        );
        expect(
          marks.map((mark) => mark.right).reduce(max),
          inInclusiveRange(first.right, first.right + 24),
        );

        final scene = tester.getRect(find.byType(HomeScene));
        expect(scene.top - tester.getRect(rows.last).bottom, greaterThan(200));
        expect(
          drawn(rows.last).map((mark) => mark.bottom).reduce(max),
          inInclusiveRange(scene.top - 20, scene.top),
        );
      }
    },
  );

  testWidgets(
    'on a screen wider than the scene, its hills go on level to both edges of the screen with no line down where the scene ends',
    (tester) async {
      // Saint Valentine's Day has three hills. At a pixel for a point, the scene ends between two
      // pixels of this screen.
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      await _open(tester, DateTime(2027, 2, 14, 10), screen: _desk);
      // The drawings load out of the test's clock.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();
      final scene = tester.getRect(find.byType(HomeScene));
      final side =
          (scene.width - scene.height * HomeDress.sceneWidth / 140) / 2;
      expect(side, 257.5);

      final pixels = (await tester.runAsync(() async {
        final layer = tester.binding.renderViews.single.debugLayer!;
        final image = await (layer as OffsetLayer).toImage(Offset.zero & _desk);
        return image.toByteData();
      }))!;
      int pixel(int x, int y) =>
          pixels.getUint32((y * _desk.width.toInt() + x) * 4);
      // A column that stands out of what is alike at both its sides, by how many pixels high.
      final lines = <int, int>{};
      for (final edge in [side, scene.width - side]) {
        for (var y = scene.top.ceil(); y < scene.bottom; y++) {
          for (var x = edge.round() - 4; x <= edge.round() + 4; x++) {
            if (pixel(x - 6, y) == pixel(x + 6, y) &&
                pixel(x, y) != pixel(x - 6, y)) {
              lines[x] = (lines[x] ?? 0) + 1;
            }
          }
        }
      }
      expect(lines, isEmpty);
    },
  );

  testWidgets(
    'on Epiphany, every crest wears a paper crown; at Candlemas, it lies on a crêpe',
    (tester) async {
      final rows = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.foregroundPainter is RowDecorPainter,
      );
      for (final day in [DateTime(2027, 1, 6, 10), DateTime(2027, 2, 2, 10)]) {
        await _open(tester, day);
        // Ten modules three abreast.
        expect(rows, findsNWidgets(4));
        for (final (row, crests) in [(0, 3), (3, 1)]) {
          expect(
            tester.renderObject(rows.at(row)),
            paintsExactlyCountTimes(#drawPath, 2 * crests),
          );
        }
      }
    },
  );

  testWidgets(
    'on April Fools’ Day the crests stand on their heads, under their names; on another feast they stand upright',
    (tester) async {
      final onTheirHeads = find.byWidgetPredicate(
        (w) => w is RotatedBox && w.quarterTurns == 2,
      );
      await _open(tester, DateTime(2027, 4, 1, 10));
      expect(onTheirHeads, findsNWidgets(10));
      expect(find.text('Compta'), findsOneWidget);

      await _open(tester, DateTime(2027, 3, 14, 10));
      expect(onTheirHeads, findsNothing);
    },
  );

  testWidgets(
    'an administrator chooses in Mon compte a feast, or a scenery in any of the four seasons, to see the home page dressed in, on this device until the day ends, when it wears the day’s own again; another member is not offered it',
    (tester) async {
      var now = DateTime(2026, 12, 25, 10);
      final admin = userJson();
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': admin}),
        'GET /api/auth/status': (_) => (200, status()),
      });
      await pumpApp(tester, server, user: admin, now: () => now);
      expect(find.text('Joyeux Noël, Akela !'), findsOneWidget);

      Future<void> choose(String theme) async {
        await tester.tap(find.byTooltip('Mon compte'));
        await tester.pumpAndSettle();
        await wholePage(tester);
        await tester.tap(find.byType(DropdownButtonFormField<DayTheme?>));
        await tester.pumpAndSettle();
        // The list opens on the theme tried, which may leave its first ones out above.
        final list = find.byType(Scrollable).last;
        tester.state<ScrollableState>(list).position.jumpTo(0);
        await tester.pump();
        await tester.scrollUntilVisible(
          find.descendant(of: list, matching: find.text(theme)),
          200,
          scrollable: list,
        );
        await tester.tap(find.descendant(of: list, matching: find.text(theme)));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Modules'));
        await tester.pumpAndSettle();
      }

      await choose('Pâques');
      expect(find.text('Joyeuses Pâques, Akela !'), findsOneWidget);

      now = DateTime(2026, 12, 25, 23, 59);
      final reopened = AppState(
        serverUrl: 'http://server.test',
        filePick: FakeFilePick([]),
        store: MemoryStore(),
        httpClient: server.client,
        now: () => now,
      );
      await tester.runAsync(reopened.init);
      await tester.pumpWidget(AdminApp(key: UniqueKey(), state: reopened));
      await tester.pumpAndSettle();
      expect(find.text('Joyeuses Pâques, Akela !'), findsOneWidget);

      // The day after Christmas, in the week of the winter solstice.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      now = DateTime(2026, 12, 26);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Bon hiver, Akela !'), findsOneWidget);

      await choose('Été');
      expect(find.text('Bon été, Akela !'), findsOneWidget);
      await choose('Rivière, en hiver');
      expect(find.text('Bonsoir Akela'), findsOneWidget);
      expect(_drawing('riviere_hiver_scene'), findsOneWidget);
      await choose('Carte et boussole, au printemps');
      expect(_drawing('orientation_printemps_scene'), findsOneWidget);
      await choose('Celui du jour');
      expect(find.text('Bon hiver, Akela !'), findsOneWidget);

      await _open(tester, DateTime(2026, 12, 26, 10));
      await tester.tap(find.byTooltip('Mon compte'));
      await tester.pumpAndSettle();
      await wholePage(tester);
      expect(find.text('Apparence'), findsOneWidget);
      expect(find.text('Thème de la page d’accueil'), findsNothing);
    },
  );

  testWidgets('every drawing a dress names is one the app draws', (
    tester,
  ) async {
    for (final feast in Feast.values) {
      final dress = HomeDress.of(feast);
      for (final part in [
        'scene',
        if (dress.header != null) 'header',
        if (dress.strip != null) 'top',
        if (dress.backdrop) 'backdrop',
        for (var i = 1; i <= dress.scattered; i++) '$i',
      ]) {
        final drawing = await tester.runAsync(
          () => vg.loadPicture(SvgAssetLoader(dress.asset(part)), null),
        );
        expect(drawing!.size.isEmpty, isFalse, reason: dress.asset(part));
      }
    }
    for (final scenery in Scenery.values) {
      for (final season in Season.values) {
        final dress = HomeDress.scenery(scenery, season);
        for (final part in [
          'scene',
          for (var i = 1; i <= dress.scattered; i++) '$i',
        ]) {
          final drawing = await tester.runAsync(
            () => vg.loadPicture(SvgAssetLoader(dress.asset(part)), null),
          );
          expect(drawing!.size.isEmpty, isFalse, reason: dress.asset(part));
        }
      }
    }
  });
}
