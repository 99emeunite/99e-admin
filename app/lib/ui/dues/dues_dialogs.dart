import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../compta/activity_dialog.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';

/// « 1 cotisation », « 3 cotisations ».
String duesText(int n) => '$n cotisation${n > 1 ? 's' : ''}';

/// Changes a scout year's dues; pops true once saved.
class RatesDialog extends StatefulWidget {
  const RatesDialog({super.key, required this.year, required this.rates});

  final ScoutYear year;
  final DuesRates rates;

  @override
  State<RatesDialog> createState() => _RatesDialogState();
}

class _RatesDialogState extends State<RatesDialog> {
  late final _fields = [
    for (final cents in [
      widget.rates.one,
      widget.rates.two,
      widget.rates.three,
      widget.rates.leader,
      widget.rates.route,
      widget.rates.solidarity,
    ])
      TextEditingController(text: typedEuros(cents)),
  ];
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final f in _fields) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final [one, two, three, leader, route, solidarity] = [
      for (final f in _fields) parseCents(f.text)!,
    ];
    try {
      await context.readApp.setDuesRates(widget.year.id, (
        one: one,
        two: two,
        three: three,
        leader: leader,
        route: route,
        solidarity: solidarity,
      ));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ready = !_busy && _fields.every((f) => parseCents(f.text) != null);
    const labels = [
      'Un animé dans l’unité',
      'Deux animés dans l’unité, chacun',
      'Trois animés et plus, chacun',
      'Un animateur',
      'Un membre de la Route',
      'Montant solidaire proposé',
    ];
    return AlertDialog(
      title: Text('Cotisations de ${widget.year.label}'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, label) in labels.indexed)
            TextField(
              controller: _fields[i],
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(labelText: label, suffixText: '€'),
              onChanged: (_) => setState(() {}),
            ),
          const SizedBox(height: 8),
          Text(
            'Les animés d’une famille sont ceux qui partagent dans Desk une adresse e-mail, un téléphone ou une adresse ; un membre de la Route n’en est pas. Les cotisations déjà générées gardent leur montant.',
            style: theme.textTheme.bodySmall,
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: ready ? _save : null,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

/// Changes what [member] owes for [year], their dues not paid yet; pops true once saved.
class AmountDialog extends StatefulWidget {
  const AmountDialog({super.key, required this.year, required this.member});

  final ScoutYear year;
  final DuesMember member;

  @override
  State<AmountDialog> createState() => _AmountDialogState();
}

class _AmountDialogState extends State<AmountDialog> {
  late final _amount = TextEditingController(
    text: typedEuros(widget.member.asked),
  );
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.readApp.setDuesAmount(
        widget.year.id,
        widget.member.id,
        parseCents(_amount.text, orZero: true)!,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final member = widget.member;
    final cents = parseCents(_amount.text, orZero: true);
    return AlertDialog(
      title: Text('Cotisation de ${member.name}'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Montant pour ${widget.year.label}',
              suffixText: '€',
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (cents != member.amount)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(
                        () => _amount.text = typedEuros(member.amount),
                      ),
                child: Text(
                  'Reprendre celui de la règle : ${euros(member.amount)}',
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            [
              'Pour ce membre et cette année seulement.',
              if (member.owes)
                cents == 0
                    ? 'La recette est supprimée de la Compta.'
                    : 'La recette change aussi dans la Compta.',
              if (member.emailedAt != null || member.remindedAt != null)
                'L’e-mail déjà envoyé demande l’ancien montant.',
            ].join(' '),
            style: theme.textTheme.bodySmall,
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _busy || cents == null ? null : _save,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

// A dropdown cannot select null: 0 stands for « Autre », sent as null.
const _other = 0;

/// The one of [named] whose name speaks of dues, as the treasurer most likely named it.
int? _duesOne(Iterable<({int id, String name})> named) => named
    .where((n) => n.name.toLowerCase().contains('cotisation'))
    .firstOrNull
    ?.id;

/// Makes the dues of [members] incomes of the unit staff's books, in the activity and the category
/// chosen; pops true once done.
class GenerateDialog extends StatefulWidget {
  const GenerateDialog({super.key, required this.dues, required this.members});

  final YearDues dues;
  final List<DuesMember> members;

  @override
  State<GenerateDialog> createState() => _GenerateDialogState();
}

class _GenerateDialogState extends State<GenerateDialog> {
  late final _activities = [...widget.dues.activities];
  late int? _activityId = _activities.length == 1
      ? _activities.single.id
      : _duesOne(_activities);
  late int _categoryId =
      _duesOne([
        for (final c in widget.dues.categories) (id: c.id, name: c.name),
      ]) ??
      _other;
  var _busy = false;
  String? _error;

  Future<void> _addActivity() async {
    final books = widget.dues.books!;
    final year = widget.dues.year;
    final app = context.readApp;
    await showDialog<bool>(
      context: context,
      builder: (_) => ActivityDialog(
        title: 'Nouvelle activité de ${books.name}',
        year: year,
        save: (name, _) async {
          final id = await app.addActivity(books.id, year.id, name);
          if (!mounted) return;
          setState(() {
            _activities.add((id: id, name: name));
            _activityId = id;
          });
        },
      ),
    );
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.readApp.generateDues(
        widget.dues.year.id,
        activityId: _activityId!,
        categoryId: _categoryId == _other ? null : _categoryId,
        personIds: [for (final m in widget.members) m.id],
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final books = widget.dues.books!;
    final year = widget.dues.year;
    final n = widget.members.length;
    final total = widget.members.fold(0, (sum, m) => sum + m.asked);
    return AlertDialog(
      title: Text('Générer ${duesText(n)}'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${euros(total)} en tout : chaque cotisation devient une recette de ${books.name}, datée d’aujourd’hui, que le membre doit jusqu’à ce qu’il la paie.',
          ),
          const SizedBox(height: 8),
          if (_activities.isEmpty)
            Text(
              '${books.name} n’a encore aucune activité ouverte en ${year.label} : chaque recette est celle d’une activité.',
            )
          else
            DropdownButtonFormField<int>(
              // Built again to select the activity just added.
              key: ValueKey(_activities.length),
              initialValue: _activityId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Activité'),
              items: [
                for (final a in _activities)
                  DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
              onChanged: (id) => setState(() => _activityId = id),
            ),
          DropdownButtonFormField<int>(
            initialValue: _categoryId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Catégorie'),
            items: [
              const DropdownMenuItem(value: _other, child: Text('Autre')),
              for (final c in widget.dues.categories)
                DropdownMenuItem(value: c.id, child: Text(c.name)),
            ],
            onChanged: (id) => setState(() => _categoryId = id!),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(LineIcons.plus),
              label: const Text('Nouvelle activité'),
              onPressed: _busy ? null : _addActivity,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _busy || _activityId == null ? null : _save,
          child: const Text('Générer'),
        ),
      ],
    );
  }
}
