import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../members/section_screen.dart';
import '../messages.dart';
import '../scope.dart';

/// What the server takes as a camp's length (server/trainings.js).
const _campDays = 6;
const _maxCampDays = 62;

String trainingKindLabel(TrainingKind kind) => switch (kind) {
  TrainingKind.t1 => 'T1',
  TrainingKind.piDays => 'Pi-days',
  TrainingKind.equivalence => 'Équivalence au brevet',
  TrainingKind.t2 => 'T2',
  TrainingKind.t3 => 'T3',
  TrainingKind.tu => 'TU',
  TrainingKind.camp => 'Camp',
  TrainingKind.brevet => 'Brevet d’animateur',
  TrainingKind.bonToGo => 'Journée Bon to go',
  TrainingKind.janu => 'JANU',
  TrainingKind.relais => 'Relais',
  TrainingKind.buchettes => 'Bûchettes',
  TrainingKind.other => 'Autre formation',
};

/// « Le 01/11/2024 », or « Prévu le 13/02/2027 » for a step to come.
String trainingDayText(DateTime day, DateTime today) =>
    day.isAfter(today) ? 'Prévu le ${frDate(day)}' : 'Le ${frDate(day)}';

/// Notes a step of one of [kinds] for one of [people], or changes or deletes [step], of the only
/// one of each. Pops true once done.
class TrainingStepDialog extends StatefulWidget {
  const TrainingStepDialog({
    super.key,
    required this.today,
    required this.people,
    required this.kinds,
    this.kind,
    this.step,
  });

  final DateTime today;
  final List<({int id, String name, String? totem})> people;
  final List<TrainingKind> kinds;

  /// The one a new step starts as.
  final TrainingKind? kind;
  final TrainingStep? step;

  @override
  State<TrainingStepDialog> createState() => _TrainingStepDialogState();
}

class _TrainingStepDialogState extends State<TrainingStepDialog> {
  late int? _personId = widget.people.length == 1
      ? widget.people.single.id
      : null;
  late TrainingKind? _kind =
      widget.step?.kind ??
      widget.kind ??
      (widget.kinds.length == 1 ? widget.kinds.single : null);
  late var _day = widget.step?.day ?? widget.today;
  late final _days = TextEditingController(text: widget.step?.days?.toString());
  late final _title = TextEditingController(text: widget.step?.title);
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _days.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() change) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await change();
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

  Future<void> _save() => _run(
    () => context.readApp.saveTrainingStep(
      id: widget.step?.id,
      personId: _personId!,
      kind: _kind!,
      day: _day,
      days: _kind == TrainingKind.camp ? int.parse(_days.text) : null,
      title: _kind == TrainingKind.other ? _title.text.trim() : '',
    ),
  );

  Future<void> _delete() async {
    final sure = await confirm(
      context,
      title: 'Supprimer cette étape ?',
      message:
          '« ${trainingKindLabel(widget.step!.kind)} » du ${frDate(widget.step!.day)} ne sera plus dans le parcours de ${widget.people.single.name}.',
      action: 'Supprimer',
    );
    if (!sure || !mounted) return;
    await _run(() => context.readApp.deleteTrainingStep(widget.step!.id));
  }

  String get _dayLabel => switch (_kind) {
    TrainingKind.brevet => 'Reçu le',
    TrainingKind.buchettes => 'Reçues le',
    TrainingKind.equivalence => 'Obtenue le',
    TrainingKind.camp => 'Premier jour du camp',
    TrainingKind.bonToGo || TrainingKind.janu || TrainingKind.relais => 'Date',
    _ => 'Premier jour',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = int.tryParse(_days.text);
    final complete =
        _personId != null &&
        switch (_kind) {
          null => false,
          TrainingKind.camp =>
            days != null && days >= _campDays && days <= _maxCampDays,
          TrainingKind.other => _title.text.trim().isNotEmpty,
          _ => true,
        };
    return FormDialog(
      title: widget.step == null ? 'Noter une étape' : 'Modifier l’étape',
      save: !_busy && complete ? _save : null,
      children: [
        if (_error case final error?) FormError(error),
        if (widget.people.length > 1)
          DropdownButtonFormField<int>(
            initialValue: _personId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Pionnier'),
            items: [
              for (final p in widget.people)
                DropdownMenuItem(
                  value: p.id,
                  child: NameWithTotem(p.name, p.totem),
                ),
            ],
            onChanged: (id) => setState(() => _personId = id),
          )
        else
          DefaultTextStyle.merge(
            style: theme.textTheme.titleMedium,
            child: NameWithTotem(
              widget.people.single.name,
              widget.people.single.totem,
            ),
          ),
        const SizedBox(height: 12),
        if (widget.step == null && widget.kinds.length > 1)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final kind in widget.kinds)
                ChoiceChip(
                  label: Text(trainingKindLabel(kind)),
                  selected: _kind == kind,
                  onSelected: (_) => setState(() => _kind = kind),
                ),
            ],
          )
        else
          Text(trainingKindLabel(_kind!), style: theme.textTheme.titleSmall),
        if (_kind == TrainingKind.other) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _title,
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Formation',
              hintText: 'Scoutopia, JANIM, ForInter, secourisme…',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
        DayTile(
          label: _dayLabel,
          day: _day,
          onPicked: (day) => setState(() => _day = day),
        ),
        if (_kind == TrainingKind.camp)
          TextField(
            controller: _days,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Nombre de jours',
              helperText:
                  'Un camp de 10 jours suffit ; sinon il en faut deux, de 6 jours au moins.',
              helperMaxLines: 2,
              errorText: days == null || complete
                  ? null
                  : days < _campDays
                  ? 'Un camp compte à partir de $_campDays jours.'
                  : 'Un camp dure deux mois au plus.',
            ),
            onChanged: (_) => setState(() {}),
          ),
        if (_day.isAfter(widget.today)) ...[
          const SizedBox(height: 8),
          Text(
            'Ce jour est à venir : l’étape comptera dans le parcours une fois ce jour arrivé.',
            style: theme.textTheme.bodySmall,
          ),
        ],
        if (widget.step != null) ...[
          const SizedBox(height: 24),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const AppIcon(AppIcons.trash),
              label: const Text('Supprimer cette étape'),
              onPressed: _busy ? null : _delete,
            ),
          ),
        ],
      ],
    );
  }
}
