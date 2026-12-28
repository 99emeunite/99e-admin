import 'package:admin_scouts/ui/icons.dart';
import 'package:admin_scouts/ui/search_field.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  testWidgets('every icon is drawn, in a square', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Wrap(children: [for (final i in AppIcons.values) AppIcon(i)]),
      ),
    );
    for (final icon in AppIcons.values) {
      final picture = tester.widget<SvgPicture>(
        find.descendant(of: findIcon(icon), matching: find.byType(SvgPicture)),
      );
      final drawing = await tester.runAsync(
        () => vg.loadPicture(picture.bytesLoader, null),
      );
      expect(drawing!.size, const Size(96, 96), reason: icon.name);
      drawing.picture.dispose();
    }
  });

  testWidgets(
    'the icon of a button that cannot be tapped is faint, as its text is',
    (tester) async {
      Future<double> opacity(VoidCallback? onPressed) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: FilledButton.icon(
                onPressed: onPressed,
                icon: const AppIcon(AppIcons.paperPlaneTilt),
                label: const Text('Envoyer les e-mails'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return tester
            .widget<Opacity>(
              find.descendant(
                of: find.byType(AppIcon),
                matching: find.byType(Opacity),
              ),
            )
            .opacity;
      }

      expect(await opacity(() {}), 1);
      expect(await opacity(null), closeTo(0.38, 0.01));
    },
  );

  testWidgets('the magnifying glass of a search is no larger than an icon', (
    tester,
  ) async {
    final typed = TextEditingController();
    addTearDown(typed.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SearchField(typed, label: 'Rechercher', onChanged: () {}),
        ),
      ),
    );
    expect(tester.getSize(find.byType(SvgPicture)), const Size(24, 24));
  });
}
