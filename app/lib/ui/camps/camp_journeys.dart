import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../detail_row.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../map_button.dart';
import '../messages.dart';
import '../scope.dart';

String _wayLabel(CampWay way) => switch (way) {
  CampWay.outward => 'Départ',
  CampWay.homeward => 'Retour',
};

DateTime _dayOf(Camp camp, CampWay way) => switch (way) {
  CampWay.outward => camp.fromDay,
  CampWay.homeward => camp.toDay,
};

String _modeText(CampJourneyMode mode, CampWay way) => switch ((mode, way)) {
  (CampJourneyMode.parents, CampWay.outward) =>
    'Les parents conduisent sur place',
  (CampJourneyMode.parents, CampWay.homeward) =>
    'Les parents viennent rechercher sur place',
  (CampJourneyMode.train, _) => 'En train',
  (CampJourneyMode.coach, _) => 'En car',
};

AppIcons _modeIcon(CampJourneyMode mode) => switch (mode) {
  CampJourneyMode.parents => AppIcons.usersFour,
  CampJourneyMode.train => AppIcons.train,
  CampJourneyMode.coach => AppIcons.coach,
};

/// How the participants get to the camp of [planning] and back. Whoever only takes part reads what
/// is settled; an organizer changes each way, even one not settled yet.
class CampJourneys extends StatelessWidget {
  const CampJourneys({super.key, required this.planning, required this.onEdit});

  final CampPlanning planning;
  final ValueChanged<CampWay> onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final camp = planning.camp;
    final shown = [
      for (final way in CampWay.values)
        if (camp.organizes || planning.journeys.containsKey(way)) way,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 32),
        Text('Départ et retour', style: theme.textTheme.titleLarge),
        for (final way in shown) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_wayLabel(way)} · ${frDayDate(_dayOf(camp, way))}',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (camp.organizes)
                IconButton(
                  tooltip: 'Modifier le ${_wayLabel(way).toLowerCase()}',
                  icon: const AppIcon(AppIcons.pencilSimple),
                  onPressed: () => onEdit(way),
                ),
            ],
          ),
          if (planning.journeys[way] case final journey?) ...[
            if (journey.mode case final mode?)
              DetailRow(_modeIcon(mode), _modeText(mode, way)),
            if (journey.meetsAt case final hour?)
              DetailRow(AppIcons.clockClockwise, 'Rendez-vous à $hour'),
            if (journey.meetingPlace case final place?)
              DetailRow(
                AppIcons.usersThree,
                'Rendez-vous : $place',
                trailing: googleMapsButton(place),
              ),
            if (journey.note case final note?) SelectableText(note),
          ] else
            const Text('Pas encore défini.'),
        ],
      ],
    );
  }
}

/// Settles how the participants get to the camp of [planning] or back; pops true once saved.
class CampJourneyDialog extends StatefulWidget {
  const CampJourneyDialog({
    super.key,
    required this.planning,
    required this.way,
  });

  final CampPlanning planning;
  final CampWay way;

  @override
  State<CampJourneyDialog> createState() => _CampJourneyDialogState();
}

class _CampJourneyDialogState extends State<CampJourneyDialog> with SavesForm {
  late final _journey = widget.planning.journeys[widget.way];
  late var _mode = _journey?.mode;
  late final _place = TextEditingController(text: _journey?.meetingPlace);
  late final _note = TextEditingController(text: _journey?.note);
  late var _timed = _journey?.meetsAt != null;
  late var _at = hourOf(
    _journey?.meetsAt ??
        switch (widget.way) {
          CampWay.outward => '09:00',
          CampWay.homeward => '16:00',
        },
  );

  @override
  void dispose() {
    _place.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final camp = widget.planning.camp;
    return FormDialog(
      title: _wayLabel(widget.way),
      save: busy
          ? null
          : () => save(
              () => context.readApp.saveCampJourney(
                camp.id,
                widget.way,
                mode: _mode,
                meetingPlace: _place.text.trim(),
                meetsAt: _timed ? hourText(_at) : null,
                note: _note.text.trim(),
              ),
            ),
      children: [
        if (error case final error?) FormError(error),
        Text(
          frDayDate(_dayOf(camp, widget.way)),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final mode in CampJourneyMode.values)
              ChoiceChip(
                label: Text(_modeText(mode, widget.way)),
                selected: _mode == mode,
                onSelected: (on) => setState(() => _mode = on ? mode : null),
              ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _place,
          maxLength: 300,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: 'Lieu du rendez-vous (facultatif)',
            hintText: 'Gare de Bruxelles-Central, adresse du local…',
            helperText: _mode == CampJourneyMode.parents
                ? 'À laisser vide si c’est à l’adresse du camp.'
                : null,
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Avec une heure de rendez-vous'),
          value: _timed,
          onChanged: (on) => setState(() => _timed = on),
        ),
        if (_timed)
          Align(
            alignment: Alignment.centerLeft,
            child: HourButton('À', _at, (t) => setState(() => _at = t)),
          ),
        const SizedBox(height: 16),
        TextField(
          controller: _note,
          maxLength: 2000,
          minLines: 2,
          maxLines: null,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Précisions (facultatif)',
            hintText: 'Heure du train, pique-nique à prévoir, bagages…',
          ),
        ),
        Text(
          'Les participants voient tout ceci dès que tu l’enregistres.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
