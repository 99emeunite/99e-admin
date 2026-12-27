import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import 'event_colors.dart';

/// The icons a fixed task may have, by the names the server knows (server/fixed-tasks.js).
const taskIcons = <String, ({String name, DuoIconData icon})>{
  'broom': (name: 'Balai', icon: DuoIcons.broom),
  'trash': (name: 'Poubelle', icon: DuoIcons.trash),
  'recycle': (name: 'Tri des déchets', icon: DuoIcons.recycle),
  'sprayBottle': (name: 'Produit de nettoyage', icon: DuoIcons.sprayBottle),
  'toilet': (name: 'Toilettes', icon: DuoIcons.toilet),
  'toiletPaper': (name: 'Papier toilette', icon: DuoIcons.toiletPaper),
  'shower': (name: 'Douche', icon: DuoIcons.shower),
  'washingMachine': (name: 'Lessive', icon: DuoIcons.washingMachine),
  'forkKnife': (name: 'Couverts', icon: DuoIcons.forkKnife),
  'cookingPot': (name: 'Cuisine', icon: DuoIcons.cookingPot),
  'beerBottle': (name: 'Bouteille', icon: DuoIcons.beerBottle),
  'shoppingCart': (name: 'Courses', icon: DuoIcons.shoppingCart),
  'package': (name: 'Caisse de matériel', icon: DuoIcons.package),
  'tent': (name: 'Tente', icon: DuoIcons.tent),
  'campfire': (name: 'Feu de camp', icon: DuoIcons.campfire),
  'axe': (name: 'Hache', icon: DuoIcons.axe),
  'tree': (name: 'Arbre', icon: DuoIcons.tree),
  'plant': (name: 'Plante', icon: DuoIcons.plant),
  'shovel': (name: 'Pelle', icon: DuoIcons.shovel),
  'wrench': (name: 'Clé à molette', icon: DuoIcons.wrench),
  'hammer': (name: 'Marteau', icon: DuoIcons.hammer),
  'paintBrush': (name: 'Pinceau', icon: DuoIcons.paintBrush),
  'lightbulb': (name: 'Ampoule', icon: DuoIcons.lightbulb),
  'thermometer': (name: 'Thermomètre', icon: DuoIcons.thermometer),
  'drop': (name: 'Goutte d’eau', icon: DuoIcons.drop),
  'key': (name: 'Clé', icon: DuoIcons.key),
  'door': (name: 'Porte', icon: DuoIcons.door),
};

/// The icon of a fixed task on its colour; the one of every other task, on grey, when null.
class TaskBadge extends StatelessWidget {
  const TaskBadge(this.fixed, {super.key, this.size = 28});

  final FixedTask? fixed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, ground, ink) = switch (fixed) {
      null => (
        DuoIcons.calendarCheck,
        scheme.surfaceContainerHighest,
        scheme.onSurface,
      ),
      final f => (
        taskIcons[f.icon]!.icon,
        eventColors[f.color]!.color,
        inkOn(eventColors[f.color]!.color),
      ),
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: ground,
        borderRadius: BorderRadius.circular(size / 4),
      ),
      child: Icon(icon.line, size: size * 0.7, color: ink),
    );
  }
}
