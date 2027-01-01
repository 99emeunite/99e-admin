import 'package:material_ui/material_ui.dart';

import '../dialogs.dart';
import '../messages.dart';
import '../rich_text.dart';
import '../scope.dart';

/// The meals of a day, as Belgium names them, at the usual hours of a camp.
enum CampMeal {
  breakfast('Petit déjeuner', '08:00', '09:00'),
  lunch('Dîner', '12:30', '13:30'),
  snack('Goûter', '16:00', '16:30'),
  supper('Souper', '18:30', '19:30');

  const CampMeal(this.title, this.startsAt, this.endsAt);

  final String title;
  final String startsAt;
  final String endsAt;
}

/// Plans a meal of the camp [campId], on [day] or in its day type [dayTypeId]: an activity like the
/// others once saved, its menu as its description.
class CampMealDialog extends StatefulWidget {
  const CampMealDialog({
    super.key,
    required this.campId,
    this.day,
    this.dayTypeId,
  });

  final int campId;
  final DateTime? day;
  final int? dayTypeId;

  @override
  State<CampMealDialog> createState() => _CampMealDialogState();
}

class _CampMealDialogState extends State<CampMealDialog> with SavesForm {
  final _menu = richTextController(null);
  CampMeal? _meal;
  late TimeOfDay _from;
  late TimeOfDay _to;

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  void _choose(CampMeal meal) => setState(() {
    _meal = meal;
    _from = hourOf(meal.startsAt);
    _to = hourOf(meal.endsAt);
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meal = _meal;
    final instant = meal != null && _to == _from;
    return FormDialog(
      title: 'Repas',
      save: busy || meal == null || instant
          ? null
          : () => save(
              () => context.readApp.saveCampActivity(
                widget.campId,
                day: widget.day,
                dayTypeId: widget.dayTypeId,
                title: meal.title,
                startsAt: hourText(_from),
                endsAt: hourText(_to),
                place: '',
                description: richTextOf(_menu),
                material: '',
                method: null,
                ambition: null,
                values: const [],
                leaderIds: const [],
              ),
            ),
      children: [
        if (error case final error?) FormError(error),
        if (widget.day case final day?) ...[
          Text(frDayDate(day), style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final m in CampMeal.values)
              ChoiceChip(
                label: Text(m.title),
                selected: m == meal,
                onSelected: (_) => _choose(m),
              ),
          ],
        ),
        if (meal != null) ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              HourButton('De', _from, (t) => setState(() => _from = t)),
              HourButton('À', _to, (t) => setState(() => _to = t)),
            ],
          ),
        ],
        if (instant)
          Text(
            'La fin doit différer du début.',
            style: TextStyle(color: theme.colorScheme.error),
          ),
        const SizedBox(height: 16),
        RichTextField(controller: _menu, label: 'Menu (facultatif)'),
      ],
    );
  }
}
