import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../members_field.dart';
import '../messages.dart';
import '../rich_text.dart';
import '../scope.dart';
import 'camp_pass.dart';

/// As long as the server takes a camp (server/camps.js).
const _maxDays = 62;

/// « jeu. 01/07 ».
String campDayLabel(DateTime d) =>
    '${frWeekday(d.weekday).substring(0, 3)}. ${frDate(d).substring(0, 5)}';

/// « Du 01/07/2027 au 10/07/2027 », « Le 03/04/2027 ».
String campDays(DateTime fromDay, DateTime toDay) => fromDay == toDay
    ? 'Le ${frDate(fromDay)}'
    : 'Du ${frDate(fromDay)} au ${frDate(toDay)}';

String campPeriod(Camp c) => campDays(c.fromDay, c.toDay);

/// The names of those of [sections] that organize [c].
String campSections(Camp c, List<CampSection> sections) => [
  for (final s in sections)
    if (c.sectionIds.contains(s.id)) s.name,
].join(', ');

/// « 14:00 – 16:30 », « 07:30 ».
String activityHours(CampActivity a) => switch (a.endsAt) {
  null => a.startsAt,
  final end => '${a.startsAt} – $end',
};

DateTime _later(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);

/// Days from one day to another, whatever the hour changes between them.
int _daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// Makes a camp among [sections] and pops its id, or changes [camp] and pops true. [planned]:
/// whether [camp] has activities on its days, to move or not with its first day.
class CampDialog extends StatefulWidget {
  const CampDialog({
    super.key,
    this.camp,
    required this.today,
    required this.sections,
    required this.decides,
    this.planned = false,
  });

  final Camp? camp;
  final DateTime today;
  final List<CampSection> sections;
  final bool decides;
  final bool planned;

  @override
  State<CampDialog> createState() => _CampDialogState();
}

class _CampDialogState extends State<CampDialog> {
  late final _name = TextEditingController(text: widget.camp?.name);
  late final _place = TextEditingController(text: widget.camp?.place);
  late final _address = TextEditingController(text: widget.camp?.address);
  late var _from = widget.camp?.fromDay ?? widget.today;
  late var _to = widget.camp?.toDay ?? widget.today;

  /// An animateur of one section starts from a camp of that section.
  late final _sectionIds = <int>{
    ...?widget.camp?.sectionIds,
    if (widget.camp == null)
      if (widget.sections.where((s) => s.led).toList() case [final only])
        only.id,
  };

  /// Null until the member chooses: what is planned then follows a camp put off as it is.
  bool? _moves;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _place.dispose();
    _address.dispose();
    super.dispose();
  }

  bool get _putOff {
    final camp = widget.camp;
    return camp != null && widget.planned && camp.fromDay != _from;
  }

  bool get _moveActivities {
    final camp = widget.camp!;
    return _moves ??
        _daysBetween(_from, _to) == _daysBetween(camp.fromDay, camp.toDay);
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await context.readApp.saveCamp(
        id: widget.camp?.id,
        name: _name.text.trim(),
        place: _place.text.trim(),
        address: _address.text.trim(),
        fromDay: _from,
        toDay: _to,
        sectionIds: [
          for (final s in widget.sections)
            if (_sectionIds.contains(s.id)) s.id,
        ],
        moveActivities: _putOff && _moveActivities,
      );
      if (mounted) Navigator.pop(context, widget.camp == null ? id : true);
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
    final ordered = !_to.isBefore(_from);
    final short = _daysBetween(_from, _to) < _maxDays;
    final own =
        widget.decides ||
        widget.sections.any((s) => s.led && _sectionIds.contains(s.id));
    final complete =
        _name.text.trim().isNotEmpty &&
        ordered &&
        short &&
        _sectionIds.isNotEmpty &&
        own;
    return FormDialog(
      title: widget.camp == null ? 'Nouveau camp' : 'Modifier le camp',
      save: !_busy && complete ? _save : null,
      children: [
        if (_error case final error?) FormError(error),
        TextField(
          controller: _name,
          maxLength: 100,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Nom',
            hintText: 'Grand camp, camp de Pâques…',
          ),
          onChanged: (_) => setState(() {}),
        ),
        TextField(
          controller: _place,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Lieu (facultatif)',
            hintText: 'Chevetogne, gîte des Hiboux…',
          ),
        ),
        TextField(
          controller: _address,
          maxLength: 300,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Adresse complète (facultatif)',
            hintText: 'Rue et numéro, code postal, localité',
            helperText: 'Le lien vers Google Maps se crée tout seul.',
          ),
        ),
        if (widget.camp case Camp(scheduleActivityId: _?) && final camp)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              '${campPeriod(camp)} : les dates sont celles du Calendrier, où le staff d’unité les change.',
            ),
          )
        else ...[
          // The last day follows the first: a camp put off keeps its length.
          DayTile(
            label: 'Premier jour',
            day: _from,
            onPicked: (day) => setState(() {
              _to = _later(day, _daysBetween(_from, _to));
              _from = day;
            }),
          ),
          DayTile(
            label: 'Dernier jour',
            day: _to,
            onPicked: (day) => setState(() => _to = day),
          ),
        ],
        if (!ordered)
          Text(
            'Le dernier jour doit venir après le premier.',
            style: TextStyle(color: theme.colorScheme.error),
          )
        else if (!short)
          Text(
            'Un camp dure deux mois au plus.',
            style: TextStyle(color: theme.colorScheme.error),
          ),
        if (_putOff)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Déplacer aussi les activités'),
            subtitle: const Text(
              'Le planning suit le premier jour. Sinon, chaque activité reste à sa date.',
            ),
            value: _moveActivities,
            onChanged: (on) => setState(() => _moves = on),
          ),
        const SizedBox(height: 16),
        Text('Sections qui organisent', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final s in widget.sections)
              FilterChip(
                label: Text(s.name),
                selected: _sectionIds.contains(s.id),
                onSelected: (on) => setState(
                  () => on ? _sectionIds.add(s.id) : _sectionIds.remove(s.id),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          own || _sectionIds.isEmpty
              ? 'Les animateurs de ces sections planifient le camp ensemble, et le staff d’unité aussi. Les participants se choisissent ensuite, dans toute l’unité.'
              : 'Choisis au moins une de tes sections : sans elle, tu ne pourrais plus ouvrir ce camp.',
          style: own || _sectionIds.isEmpty
              ? theme.textTheme.bodySmall
              : TextStyle(color: theme.colorScheme.error),
        ),
      ],
    );
  }
}

/// Plans an activity of [camp], on [day] or in its day type [dayTypeId], or changes [activity].
/// [after]: the activities already there, the new one starting where the last one ends.
class CampActivityDialog extends StatefulWidget {
  const CampActivityDialog({
    super.key,
    required this.camp,
    required this.leaders,
    this.activity,
    this.day,
    this.dayTypeId,
    this.after = const [],
  });

  final Camp camp;
  final List<CampLeader> leaders;
  final CampActivity? activity;
  final DateTime? day;
  final int? dayTypeId;
  final List<CampActivity> after;

  @override
  State<CampActivityDialog> createState() => _CampActivityDialogState();
}

class _CampActivityDialogState extends State<CampActivityDialog>
    with SavesForm {
  late final _title = TextEditingController(text: widget.activity?.title);
  late final _place = TextEditingController(text: widget.activity?.place);
  late final _material = TextEditingController(text: widget.activity?.material);
  late final _description = richTextController(widget.activity?.description);
  late var _day = widget.activity?.day ?? widget.day;
  late var _from = hourOf(
    widget.activity?.startsAt ??
        widget.after.lastOrNull?.endsAt ??
        widget.after.lastOrNull?.startsAt ??
        '08:00',
  );
  late var _to = switch (widget.activity?.endsAt) {
    final end? => hourOf(end),
    null => TimeOfDay(hour: (_from.hour + 1) % 24, minute: _from.minute),
  };
  late var _ends = widget.activity == null || widget.activity!.endsAt != null;
  late final _leaderIds = <int>{...?widget.activity?.leaders.map((l) => l.id)};
  late var _method = widget.activity?.method;
  late var _ambition = widget.activity?.ambition;
  late final _values = {...?widget.activity?.values};

  /// Those of the camp's sections, and those already in charge who left them.
  late final _leaders = [
    ...widget.leaders,
    for (final l in widget.activity?.leaders ?? const <CampLeader>[])
      if (!widget.leaders.any((known) => known.id == l.id)) l,
  ];

  @override
  void dispose() {
    _title.dispose();
    _place.dispose();
    _material.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final instant = _ends && _to == _from;
    return FormDialog(
      title: widget.activity == null
          ? 'Ajouter une activité'
          : 'Modifier l’activité',
      save: busy || _title.text.trim().isEmpty || instant
          ? null
          : () => save(
              () => context.readApp.saveCampActivity(
                widget.camp.id,
                id: widget.activity?.id,
                day: _day,
                dayTypeId: widget.activity?.dayTypeId ?? widget.dayTypeId,
                title: _title.text.trim(),
                startsAt: hourText(_from),
                endsAt: _ends ? hourText(_to) : null,
                place: _place.text.trim(),
                description: richTextOf(_description),
                material: _material.text.trim(),
                method: _method,
                ambition: _ambition,
                values: [
                  for (final v in ScoutValue.values)
                    if (_values.contains(v)) v,
                ],
                leaderIds: [
                  for (final l in _leaders)
                    if (_leaderIds.contains(l.id)) l.id,
                ],
              ),
            ),
      children: [
        if (error case final error?) FormError(error),
        TextField(
          controller: _title,
          maxLength: 100,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Activité',
            hintText: 'Lever, grand jeu, veillée…',
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (_day case final day? when widget.camp.days.length > 1) ...[
          DropdownButtonFormField<DateTime>(
            initialValue: day,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Jour'),
            items: [
              for (final d in widget.camp.days)
                DropdownMenuItem(value: d, child: Text(frDayDate(d))),
            ],
            onChanged: (d) => setState(() => _day = d),
          ),
          const SizedBox(height: 16),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            HourButton('De', _from, (t) => setState(() => _from = t)),
            if (_ends) HourButton('À', _to, (t) => setState(() => _to = t)),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Avec une heure de fin'),
          value: _ends,
          onChanged: (on) => setState(() => _ends = on),
        ),
        if (instant)
          Text(
            'La fin doit différer du début.',
            style: TextStyle(color: theme.colorScheme.error),
          )
        else if (_ends &&
            _to.hour * 60 + _to.minute < _from.hour * 60 + _from.minute)
          Text(
            'L’activité se termine le lendemain.',
            style: theme.textTheme.bodySmall,
          ),
        const SizedBox(height: 8),
        TextField(
          controller: _place,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Lieu (facultatif)'),
        ),
        Text('Responsables', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        if (_leaders.isEmpty)
          Text(
            'Les sections du camp n’ont pas d’animateur cette année scoute.',
            style: theme.textTheme.bodySmall,
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final l in _leaders)
                FilterChip(
                  label: Text(l.name),
                  selected: _leaderIds.contains(l.id),
                  onSelected: (on) => setState(
                    () => on ? _leaderIds.add(l.id) : _leaderIds.remove(l.id),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 16),
        Text('PASS', style: theme.textTheme.titleSmall),
        Text(
          'Ce que l’activité fait vivre du scoutisme : le choix le plus évident, et une ou plusieurs valeurs. Rien à choisir pour un lever ou un repas.',
          style: theme.textTheme.bodySmall,
        ),
        const PassLinks(),
        PassField(
          name: scoutMethodName,
          all: ScoutMethod.values,
          text: scoutMethodText,
          chosen: _method,
          onChanged: (method) => setState(() => _method = method),
        ),
        PassField(
          name: scoutAmbitionName,
          helper: 'Nous voulons une personne…',
          all: ScoutAmbition.values,
          text: scoutAmbitionText,
          chosen: _ambition,
          onChanged: (ambition) => setState(() => _ambition = ambition),
        ),
        const SizedBox(height: 16),
        Text(scoutValuesName, style: theme.textTheme.bodySmall),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final v in ScoutValue.values)
              FilterChip(
                label: Text(scoutValueText(v)),
                selected: _values.contains(v),
                onSelected: (on) =>
                    setState(() => on ? _values.add(v) : _values.remove(v)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        RichTextField(controller: _description, label: 'Description'),
        const SizedBox(height: 16),
        TextField(
          controller: _material,
          maxLength: 2000,
          minLines: 2,
          maxLines: null,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Matériel (facultatif)'),
        ),
      ],
    );
  }
}

enum CampActivityAction { edit, delete }

/// All of an activity; pops what the member asks to do with it. [publishes]: whether it is one to
/// show to participants, or not.
class CampActivityView extends StatelessWidget {
  const CampActivityView(this.activity, {super.key, required this.publishes});

  final CampActivity activity;
  final bool publishes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = activity;
    Widget row(AppIcons icon, String text) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: AppIcon(icon),
      title: Text(text),
    );
    return ScreenDialog(
      title: a.title,
      close: 'Fermer',
      actions: [
        IconButton(
          tooltip: 'Modifier l’activité',
          icon: const AppIcon(AppIcons.pencilSimple),
          onPressed: () => Navigator.pop(context, CampActivityAction.edit),
        ),
        IconButton(
          tooltip: 'Supprimer l’activité',
          icon: const AppIcon(AppIcons.trash),
          onPressed: () => Navigator.pop(context, CampActivityAction.delete),
        ),
      ],
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            row(
              AppIcons.clockClockwise,
              [
                if (a.day case final day?) frDayDate(day),
                activityHours(a),
              ].join(' · '),
            ),
            if (a.place case final place?) row(AppIcons.mapPin, place),
            if (a.leaders.isNotEmpty)
              row(
                AppIcons.circlesThree,
                'Responsables : ${a.leaders.map((l) => l.name).join(', ')}',
              ),
            if (publishes)
              row(
                a.published ? AppIcons.eye : AppIcons.eyeSlash,
                a.published
                    ? 'Publiée : les participants voient son titre et ses heures, rien d’autre.'
                    : 'Pas publiée : les participants ne la voient pas.',
              ),
            if (passWords(a).isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('PASS', style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              if (a.method case final method?)
                Text('$scoutMethodName : ${scoutMethodText(method)}'),
              if (a.ambition case final ambition?)
                Text('$scoutAmbitionName : ${scoutAmbitionText(ambition)}'),
              if (a.values.isNotEmpty)
                Text(
                  '$scoutValuesName : ${a.values.map(scoutValueText).join(', ')}',
                ),
              const SizedBox(height: 8),
            ],
            if (a.description case final description?) ...[
              const SizedBox(height: 8),
              Text('Description', style: theme.textTheme.titleSmall),
              RichTextView(description),
            ],
            if (a.material case final material?) ...[
              const SizedBox(height: 16),
              Text('Matériel', style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              SelectableText(material),
            ],
          ],
        ),
      ),
    );
  }
}

/// Puts some of [leaders], the animateurs of a camp's sections, in charge of it, with those who
/// already are ([inCharge]) though they left them. [campId] gives the camp, made by then if it was
/// not. Pops true once saved.
class CampLeadersDialog extends StatefulWidget {
  const CampLeadersDialog({
    super.key,
    required this.campId,
    required this.leaders,
    required this.inCharge,
  });

  final Future<int> Function() campId;
  final List<CampLeader> leaders;
  final List<CampLeader> inCharge;

  @override
  State<CampLeadersDialog> createState() => _CampLeadersDialogState();
}

class _CampLeadersDialogState extends State<CampLeadersDialog> with SavesForm {
  late final _leaders = [
    ...widget.leaders,
    for (final l in widget.inCharge)
      if (!widget.leaders.any((known) => known.id == l.id)) l,
  ];
  late final _leaderIds = {for (final l in widget.inCharge) l.id};

  @override
  Widget build(BuildContext context) {
    final app = context.readApp;
    return FormDialog(
      title: 'Animateurs responsables',
      save: busy
          ? null
          : () => save(
              () async => app.setCampLeaders(await widget.campId(), [
                for (final l in _leaders)
                  if (_leaderIds.contains(l.id)) l.id,
              ]),
            ),
      children: [
        if (error case final error?) FormError(error),
        if (_leaders.isEmpty)
          const Text('La section n’a pas d’animateur cette année scoute.')
        else
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final l in _leaders)
                FilterChip(
                  label: Text(l.name),
                  selected: _leaderIds.contains(l.id),
                  onSelected: (on) => setState(
                    () => on ? _leaderIds.add(l.id) : _leaderIds.remove(l.id),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Chooses who takes part in the camp of [planning] among [members], the whole unit. Starts from the
/// members of the section that organizes it, or for the unit staff from the animateurs of them all.
class CampParticipantsDialog extends StatefulWidget {
  const CampParticipantsDialog({
    super.key,
    required this.planning,
    required this.members,
  });

  final CampPlanning planning;
  final List<SectionMember> members;

  @override
  State<CampParticipantsDialog> createState() => _CampParticipantsDialogState();
}

class _CampParticipantsDialogState extends State<CampParticipantsDialog>
    with SavesForm {
  late final _choice = switch ([
    for (final s in widget.planning.sections)
      if (widget.planning.camp.sectionIds.contains(s.id)) s,
  ]) {
    [final only] when only.branch == Branch.staff => MembersChoice(
      widget.members,
      role: MemberRole.leaders,
    ),
    [final only] => MembersChoice(widget.members, section: only.name),
    _ => MembersChoice(widget.members),
  }..ids.addAll(widget.planning.participants.map((m) => m.id));

  @override
  Widget build(BuildContext context) {
    final chosen = _choice.ids.length;
    final hidden = _choice.hidden;
    return FormDialog(
      title: 'Participants',
      save: busy
          ? null
          : () => save(
              () => context.readApp.setCampParticipants(
                widget.planning.camp.id,
                [..._choice.ids],
              ),
            ),
      children: [
        if (error case final error?) FormError(error),
        const Text(
          'Coche ceux qui participent, un par un, par sizaine ou patrouille, ou par section entière. Avec un compte relié à leur fiche, ils voient le camp dans leur module Camps, et les activités que tu publies.',
        ),
        const SizedBox(height: 8),
        Text(
          '${participantsText(chosen)}${hidden == 0 ? '' : ', dont $hidden hors du filtre'}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        MembersField(_choice, onChanged: () => setState(() {})),
      ],
    );
  }
}

/// Copies the activities of a day type of [planning] onto the days chosen, [days] to start with:
/// [dayType] when given, else the one chosen here. Pops true once applied.
class ApplyDayTypeDialog extends StatefulWidget {
  const ApplyDayTypeDialog({
    super.key,
    required this.planning,
    this.dayType,
    this.days = const [],
  });

  final CampPlanning planning;
  final CampDayType? dayType;
  final List<DateTime> days;

  @override
  State<ApplyDayTypeDialog> createState() => _ApplyDayTypeDialogState();
}

class _ApplyDayTypeDialogState extends State<ApplyDayTypeDialog>
    with SavesForm {
  /// Those that have activities to copy.
  late final _dayTypes = [
    for (final t in widget.planning.dayTypes)
      if (widget.planning.activities.any((a) => a.dayTypeId == t.id)) t,
  ];
  late var _dayTypeId =
      widget.dayType?.id ??
      switch (_dayTypes) {
        [final only] => only.id,
        _ => null,
      };
  late final _days = {...widget.days};
  var _replace = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final camp = widget.planning.camp;
    final busyDays = _days
        .where((d) => widget.planning.activities.any((a) => a.day == d))
        .length;
    final dayTypeId = _dayTypeId;
    return ScreenDialog(
      title: 'Journée type',
      actions: [
        FilledButton(
          onPressed: busy || dayTypeId == null || _days.isEmpty
              ? null
              : () => save(
                  () => context.readApp.applyCampDayType(camp.id, dayTypeId, [
                    for (final d in camp.days)
                      if (_days.contains(d)) d,
                  ], replace: _replace),
                ),
          child: const Text('Appliquer'),
        ),
      ],
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error case final error?) FormError(error),
            if (widget.dayType case final dayType?)
              Text('« ${dayType.name} »', style: theme.textTheme.titleMedium)
            else
              DropdownButtonFormField<int>(
                initialValue: _dayTypeId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Journée type'),
                items: [
                  for (final t in _dayTypes)
                    DropdownMenuItem(value: t.id, child: Text(t.name)),
                ],
                onChanged: (id) => setState(() => _dayTypeId = id),
              ),
            const SizedBox(height: 16),
            Text('Jours du camp', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final d in camp.days)
                  FilterChip(
                    label: Text(campDayLabel(d)),
                    selected: _days.contains(d),
                    onSelected: (on) =>
                        setState(() => on ? _days.add(d) : _days.remove(d)),
                  ),
              ],
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(
                  () => _days.length == camp.days.length
                      ? _days.clear()
                      : _days.addAll(camp.days),
                ),
                child: Text(
                  _days.length == camp.days.length
                      ? 'Aucun jour'
                      : 'Tous les jours',
                ),
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('Ajouter')),
                ButtonSegment(value: true, label: Text('Remplacer')),
              ],
              selected: {_replace},
              onSelectionChanged: (to) => setState(() => _replace = to.single),
            ),
            const SizedBox(height: 8),
            Text(
              _replace
                  ? 'Les activités de la journée type prennent la place de celles que ces jours ont déjà.'
                  : 'Les activités de la journée type s’ajoutent à celles que ces jours ont déjà.',
              style: theme.textTheme.bodySmall,
            ),
            if (_replace && busyDays > 0) ...[
              const SizedBox(height: 8),
              Text(
                busyDays == 1
                    ? 'Un des jours choisis a déjà des activités : elles seront supprimées.'
                    : '$busyDays des jours choisis ont déjà des activités : elles seront supprimées.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Chaque jour se modifie ensuite sans changer la journée type.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
