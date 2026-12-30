import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../camps/camp_dialogs.dart' show campDayLabel;
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../planning/meeting_texts.dart';
import '../scope.dart';
import 'schedule_texts.dart';

/// As long as the server takes an activity, and as many as it plans at once (server/schedule.js).
const _maxDays = 62;
const _maxPlanned = 105;

int _minutes(TimeOfDay t) => t.hour * 60 + t.minute;

/// Days from one day to another, whatever the hour changes between them.
int _daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// Plans an activity in the schedule of [page], a meeting on each of the days chosen, all at the
/// same hours; or changes [activity].
class ScheduleActivityDialog extends StatefulWidget {
  const ScheduleActivityDialog({
    super.key,
    required this.page,
    required this.month,
    this.activity,
  });

  final SchedulePage page;

  /// The first day of the month the days of the meetings are first chosen in.
  final DateTime month;
  final ScheduleActivity? activity;

  @override
  State<ScheduleActivityDialog> createState() => _ScheduleActivityDialogState();
}

class _ScheduleActivityDialogState extends State<ScheduleActivityDialog>
    with SavesForm {
  late var _kind = widget.activity?.kind ?? ActivityKind.meeting;
  late var _from = widget.activity?.fromDay ?? widget.page.today;
  late var _to = widget.activity?.toDay ?? widget.page.today;
  late var _templates = widget.page.templates;
  final _days = <DateTime>{};
  late var _month = widget.month;
  late var _timed =
      widget.activity == null || widget.activity!.startsAt != null;
  late var _start = hourOf(
    widget.activity?.startsAt ??
        widget.page.templates.firstOrNull?.startsAt ??
        '14:00',
  );
  late var _end = hourOf(
    widget.activity?.endsAt ??
        widget.page.templates.firstOrNull?.endsAt ??
        '18:00',
  );
  late final _sectionIds = <int>{
    ...?widget.activity?.sectionIds,
    if (widget.activity == null)
      for (final s in widget.page.sections)
        if (s.usual) s.id,
  };

  /// Whether the title is the member's own, and no longer follows what the activity is.
  late var _typed =
      widget.activity != null && widget.activity!.title != _proposed;
  late final _title = TextEditingController(
    text: widget.activity?.title ?? _proposed,
  );

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  String? get _proposed => activityTitle(
    _kind,
    startsAt: _timed ? hourText(_start) : null,
    endsAt: _timed ? hourText(_end) : null,
    sections: widget.page.sections,
    sectionIds: _sectionIds,
  );

  /// Changes what the activity is, and its title with it unless the member wrote their own.
  void _change(VoidCallback set) => setState(() {
    set();
    if (!_typed) _title.text = _proposed ?? '';
  });

  /// One that Google Calendar ends on another day, past midnight, keeps its last day.
  bool get _single =>
      _kind.oneDay && widget.activity?.fromDay == widget.activity?.toDay;

  bool get _several => widget.activity == null && _kind == ActivityKind.meeting;

  List<(DateTime, DateTime)> get _periods => _several
      ? [for (final day in _days.toList()..sort()) (day, day)]
      : [(_from, _single ? _from : _to)];

  bool get _oneDay => _periods.every((p) => p.$1 == p.$2);

  bool _applied(MeetingTemplate t) =>
      _timed && _start == hourOf(t.startsAt) && _end == hourOf(t.endsAt);

  Future<void> _openTemplates() => showDialog<void>(
    context: context,
    builder: (_) => MeetingTemplatesDialog(
      year: widget.page.year,
      templates: _templates,
      onChanged: (templates) => setState(() => _templates = templates),
    ),
  );

  Widget _daysChosen(ThemeData theme) {
    final days = _days.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DaysPicker(
          month: _month,
          chosen: _days,
          onMonth: (month) => setState(() => _month = month),
          onToggle: (day) => setState(
            () => _days.contains(day) ? _days.remove(day) : _days.add(day),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          switch (days.length) {
            0 => 'Touche les jours des réunions, d’un mois à l’autre.',
            1 => '1 réunion : ${campDayLabel(days.first)}',
            final n => '$n réunions : ${days.map(campDayLabel).join(', ')}',
          },
          style: days.length > _maxPlanned
              ? TextStyle(color: theme.colorScheme.error)
              : theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final page = widget.page;
    final activity = widget.activity;
    final periods = _periods;
    final ordered = periods.every((p) => !p.$2.isBefore(p.$1));
    final short = periods.every((p) => _daysBetween(p.$1, p.$2) < _maxDays);
    final hoursOrdered =
        !_timed ||
        !_oneDay ||
        _minutes(_end) > _minutes(_start) ||
        _minutes(_end) == 0;
    final proposed = _proposed;
    final complete =
        periods.isNotEmpty &&
        periods.length <= _maxPlanned &&
        ordered &&
        short &&
        hoursOrdered &&
        _sectionIds.isNotEmpty &&
        _title.text.trim().isNotEmpty;
    return FormDialog(
      title: activity == null ? 'Ajouter une activité' : 'Modifier l’activité',
      save: busy || !complete
          ? null
          : () => save(
              () => context.readApp.saveScheduleActivity(
                id: activity?.id,
                kind: _kind,
                periods: periods,
                startsAt: _timed ? hourText(_start) : null,
                endsAt: _timed ? hourText(_end) : null,
                title: _title.text.trim(),
                sectionIds: [
                  for (final s in page.sections)
                    if (_sectionIds.contains(s.id)) s.id,
                ],
              ),
            ),
      children: [
        if (error case final error?) FormError(error),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final kind in ActivityKind.values)
              ChoiceChip(
                label: Text(kind.label),
                selected: kind == _kind,
                onSelected: (_) => _change(() {
                  _kind = kind;
                  _timed = kind == ActivityKind.meeting;
                }),
              ),
          ],
        ),
        if (_several) ...[
          const SizedBox(height: 8),
          _daysChosen(theme),
        ] else ...[
          // The last day follows the first: an activity put off keeps its length.
          DayTile(
            label: _single ? 'Jour' : 'Premier jour',
            day: _from,
            onPicked: (day) => setState(() {
              _to = DateTime(
                day.year,
                day.month,
                day.day + _daysBetween(_from, _to),
              );
              _from = day;
            }),
          ),
          if (!_single)
            DayTile(
              label: 'Dernier jour',
              day: _to,
              onPicked: (day) => setState(() => _to = day),
            ),
          if (!ordered)
            Text(
              'Le dernier jour doit venir après le premier.',
              style: TextStyle(color: theme.colorScheme.error),
            )
          else if (!short)
            Text(
              'Une activité dure deux mois au plus.',
              style: TextStyle(color: theme.colorScheme.error),
            ),
        ],
        if (_kind == ActivityKind.meeting) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Horaires types',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              TextButton(onPressed: _openTemplates, child: const Text('Gérer')),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final t in _templates)
                ChoiceChip(
                  label: Text(
                    '${t.name} · ${shortHours(t.startsAt, t.endsAt)}',
                  ),
                  selected: _applied(t),
                  onSelected: (_) => _change(() {
                    _timed = true;
                    _start = hourOf(t.startsAt);
                    _end = hourOf(t.endsAt);
                  }),
                ),
            ],
          ),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Avec des heures'),
          value: _timed,
          onChanged: (on) => _change(() => _timed = on),
        ),
        if (_timed)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              HourButton(
                _oneDay ? 'De' : 'Début à',
                _start,
                (t) => _change(() => _start = t),
              ),
              HourButton(
                _oneDay ? 'À' : 'Fin à',
                _end,
                (t) => _change(() => _end = t),
              ),
            ],
          ),
        if (!hoursOrdered)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'La fin doit venir après le début.',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 16),
        Text('Sections concernées', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final s in page.sections)
              FilterChip(
                label: Text(s.name),
                selected: _sectionIds.contains(s.id),
                onSelected: (on) => _change(
                  () => on ? _sectionIds.add(s.id) : _sectionIds.remove(s.id),
                ),
              ),
          ],
        ),
        if (_sectionIds.isEmpty)
          Text(
            'Choisis au moins une section.',
            style: TextStyle(color: theme.colorScheme.error),
          ),
        const SizedBox(height: 16),
        TextField(
          controller: _title,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: 'Texte dans Google Agenda',
            hintText: 'Fête d’unité, journée de passages…',
            helperText: proposed == null
                ? 'C’est aussi le nom de l’activité dans le calendrier.'
                : _typed
                ? null
                : 'Écrit d’après l’activité : tu peux le changer.',
            helperMaxLines: 2,
          ),
          onChanged: (text) => setState(
            () => _typed = text.trim().isNotEmpty && text.trim() != proposed,
          ),
        ),
        if (_typed && proposed != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() {
                _typed = false;
                _title.text = proposed;
              }),
              child: Text('Remettre « $proposed »'),
            ),
          ),
      ],
    );
  }
}

/// A month a week a line, from its Monday, where touching a day chooses it or leaves it out.
class _DaysPicker extends StatelessWidget {
  const _DaysPicker({
    required this.month,
    required this.chosen,
    required this.onMonth,
    required this.onToggle,
  });

  /// Its first day.
  final DateTime month;
  final Set<DateTime> chosen;
  final ValueChanged<DateTime> onMonth;
  final ValueChanged<DateTime> onToggle;

  Widget _day(DateTime day) {
    final label = Text('${day.day}');
    const compact = ButtonStyle(
      visualDensity: VisualDensity.compact,
      padding: WidgetStatePropertyAll(EdgeInsets.zero),
      minimumSize: WidgetStatePropertyAll(Size(36, 36)),
    );
    return Semantics(
      selected: chosen.contains(day),
      label: frDayDate(day),
      child: chosen.contains(day)
          ? FilledButton(
              style: compact,
              onPressed: () => onToggle(day),
              child: label,
            )
          : TextButton(
              style: compact,
              onPressed: () => onToggle(day),
              child: label,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final before = month.weekday - 1;
    final days = DateTime(month.year, month.month + 1, 0).day;
    return Column(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Mois précédent',
              icon: const Icon(LineIcons.caretLeft),
              onPressed: () => onMonth(DateTime(month.year, month.month - 1)),
            ),
            Expanded(
              child: Text(
                MaterialLocalizations.of(context).formatMonthYear(month),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: 'Mois suivant',
              icon: const Icon(LineIcons.caretRight),
              onPressed: () => onMonth(DateTime(month.year, month.month + 1)),
            ),
          ],
        ),
        Row(
          children: [
            for (var weekday = 1; weekday <= 7; weekday++)
              Expanded(
                child: Text(
                  frWeekday(weekday).substring(0, 3),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        ),
        for (var week = 0; week * 7 < before + days; week++)
          Row(
            children: [
              for (var cell = week * 7; cell < week * 7 + 7; cell++)
                Expanded(
                  child: cell < before || cell >= before + days
                      ? const SizedBox(height: 36)
                      : Padding(
                          padding: const EdgeInsets.all(2),
                          child: _day(
                            DateTime(
                              month.year,
                              month.month,
                              cell - before + 1,
                            ),
                          ),
                        ),
                ),
            ],
          ),
      ],
    );
  }
}

/// The meeting templates, added, changed and deleted; [onChanged] is given those there are then.
class MeetingTemplatesDialog extends StatefulWidget {
  const MeetingTemplatesDialog({
    super.key,
    required this.year,
    required this.templates,
    required this.onChanged,
  });

  /// The scout year of the page they are read with.
  final int year;
  final List<MeetingTemplate> templates;
  final ValueChanged<List<MeetingTemplate>> onChanged;

  @override
  State<MeetingTemplatesDialog> createState() => _MeetingTemplatesDialogState();
}

class _MeetingTemplatesDialogState extends State<MeetingTemplatesDialog> {
  late var _templates = widget.templates;

  Future<void> _do(Future<Object?> Function() change) async {
    final app = context.readApp;
    try {
      await change();
      final page = await app.schedule(widget.year);
      if (!mounted) return;
      setState(() => _templates = page.templates);
      widget.onChanged(page.templates);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<bool?> _open([MeetingTemplate? template]) => showDialog<bool>(
    context: context,
    builder: (_) => MeetingTemplateDialog(template: template),
  );

  @override
  Widget build(BuildContext context) => ScreenDialog(
    title: 'Horaires types',
    close: 'Fermer',
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Des heures sous un nom, à appliquer aux réunions que tu planifies : une grande réunion de 9h30 à 17h, une petite de 14h à 18h…',
        ),
        const SizedBox(height: 8),
        for (final t in _templates)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const AppIcon(AppIcons.clockClockwise),
            title: Text(t.name),
            subtitle: Text('de ${t.startsAt} à ${t.endsAt}'),
            onTap: () => _do(() => _open(t)),
            trailing: IconButton(
              tooltip: 'Supprimer ${t.name}',
              icon: const AppIcon(AppIcons.trash),
              onPressed: () =>
                  _do(() => context.readApp.deleteMeetingTemplate(t.id)),
            ),
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(LineIcons.plus),
            label: const Text('Ajouter un horaire type'),
            onPressed: () => _do(_open),
          ),
        ),
      ],
    ),
  );
}

/// A new meeting template, or [template] with another name or other hours.
class MeetingTemplateDialog extends StatefulWidget {
  const MeetingTemplateDialog({super.key, this.template});

  final MeetingTemplate? template;

  @override
  State<MeetingTemplateDialog> createState() => _MeetingTemplateDialogState();
}

class _MeetingTemplateDialogState extends State<MeetingTemplateDialog>
    with SavesForm {
  late final _name = TextEditingController(text: widget.template?.name);
  late var _start = hourOf(widget.template?.startsAt ?? '14:00');
  late var _end = hourOf(widget.template?.endsAt ?? '18:00');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ordered = _minutes(_end) > _minutes(_start);
    return FormDialog(
      title: widget.template == null
          ? 'Ajouter un horaire type'
          : 'Modifier l’horaire type',
      save: busy || !ordered || _name.text.trim().isEmpty
          ? null
          : () => save(
              () => context.readApp.saveMeetingTemplate(
                widget.template?.id,
                name: _name.text.trim(),
                startsAt: hourText(_start),
                endsAt: hourText(_end),
              ),
            ),
      children: [
        if (error case final error?) FormError(error),
        TextField(
          controller: _name,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Nom',
            hintText: 'Grande réunion, petite réunion…',
          ),
          onChanged: (_) => setState(() {}),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            HourButton('De', _start, (t) => setState(() => _start = t)),
            HourButton('À', _end, (t) => setState(() => _end = t)),
          ],
        ),
        if (!ordered)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'La fin doit venir après le début.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }
}
