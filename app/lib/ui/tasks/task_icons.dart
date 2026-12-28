import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../rooms/event_colors.dart';

/// The icons a fixed task may have, by the names the server knows (server/fixed-tasks.js).
const taskIcons = <String, ({String name, AppIcons icon})>{
  'broom': (name: 'Balai', icon: AppIcons.broom),
  'trash': (name: 'Poubelle', icon: AppIcons.trash),
  'recycle': (name: 'Tri des déchets', icon: AppIcons.recycle),
  'sprayBottle': (name: 'Produit de nettoyage', icon: AppIcons.sprayBottle),
  'toilet': (name: 'Toilettes', icon: AppIcons.toilet),
  'toiletPaper': (name: 'Papier toilette', icon: AppIcons.toiletPaper),
  'shower': (name: 'Douche', icon: AppIcons.shower),
  'washingMachine': (name: 'Lessive', icon: AppIcons.washingMachine),
  'forkKnife': (name: 'Couverts', icon: AppIcons.forkKnife),
  'cookingPot': (name: 'Cuisine', icon: AppIcons.cookingPot),
  'beerBottle': (name: 'Bouteille', icon: AppIcons.beerBottle),
  'shoppingCart': (name: 'Courses', icon: AppIcons.shoppingCart),
  'package': (name: 'Caisse de matériel', icon: AppIcons.package),
  'tent': (name: 'Tente', icon: AppIcons.tent),
  'campfire': (name: 'Feu de camp', icon: AppIcons.campfire),
  'axe': (name: 'Hache', icon: AppIcons.axe),
  'tree': (name: 'Arbre', icon: AppIcons.tree),
  'plant': (name: 'Plante', icon: AppIcons.plant),
  'shovel': (name: 'Pelle', icon: AppIcons.shovel),
  'wrench': (name: 'Clé à molette', icon: AppIcons.wrench),
  'hammer': (name: 'Marteau', icon: AppIcons.hammer),
  'paintBrush': (name: 'Pinceau', icon: AppIcons.paintBrush),
  'lightbulb': (name: 'Ampoule', icon: AppIcons.lightbulb),
  'thermometer': (name: 'Thermomètre', icon: AppIcons.thermometer),
  'drop': (name: 'Goutte d’eau', icon: AppIcons.drop),
  'key': (name: 'Clé', icon: AppIcons.key),
  'door': (name: 'Porte', icon: AppIcons.door),
};

/// The icon of a fixed task; the one of every other task when null.
AppIcons taskIcon(FixedTask? fixed) =>
    fixed == null ? AppIcons.calendarCheck : taskIcons[fixed.icon]!.icon;

/// The colour of a fixed task; grey for every other task, when null.
Color taskColor(FixedTask? fixed, ColorScheme scheme) => fixed == null
    ? scheme.surfaceContainerHighest
    : eventColors[fixed.color]!.color;

/// The icon of a task on the white of a patch: its colours would be lost on the task's own.
class TaskPatch extends StatelessWidget {
  const TaskPatch(this.icon, {super.key, required this.size});

  final AppIcons icon;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(size / 12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(size / 5),
    ),
    child: AppIcon(icon, size: size * 5 / 6),
  );
}

/// The icon of a task on its colour.
class TaskBadge extends StatelessWidget {
  const TaskBadge(this.fixed, {super.key, this.size = 28});

  final FixedTask? fixed;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: taskColor(fixed, Theme.of(context).colorScheme),
      borderRadius: BorderRadius.circular(size / 4),
    ),
    child: TaskPatch(taskIcon(fixed), size: size * 0.8),
  );
}
