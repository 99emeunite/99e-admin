import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'schedule_dialogs.dart';
import 'schedule_texts.dart';

enum _ActivityAction { edit, delete }

/// What a line of the schedule shows: an activity, or a council added in the CU.
typedef _Entry = ({
  DateTime fromDay,
  DateTime toDay,
  String? startsAt,
  ScheduleActivity? activity,
  ScheduleCouncil? council,
});

/// The unit's schedule, a scout year at a time: its meetings, weekends, camps and other activities
/// among the councils of the CU, those to come by month, then those over. The unit staff plans
/// them, and takes those the Google Calendar of the meetings already holds.
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> with ReloadsWhenBack {
  SchedulePage? _page;
  int? _year;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    try {
      final page = await context.readApp.schedule(_year);
      if (!mounted) return;
      setState(() {
        _page = page;
        _year = page.year;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _choose(int year) async {
    _year = year;
    await _load();
  }

  /// Opens [form], then shows what it may have changed.
  Future<void> _open(Widget form) async {
    await showDialog<bool>(context: context, builder: (_) => form);
    if (mounted) await _load();
  }

  Future<void> _take(SchedulePage page) async {
    final sure = await confirm(
      context,
      title: 'Reprendre Google Agenda ?',
      message:
          'Chaque événement de l’agenda des réunions en ${scoutYearLabel(page.year)} devient une activité du calendrier, sous son titre. Ceux qui y sont déjà ne sont pas repris une seconde fois. Tu peux ensuite corriger le type et les sections de chacune.',
      action: 'Reprendre',
    );
    if (!sure || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final taken = await context.readApp.takeAgenda(page.year);
      messenger.showSnackBar(
        SnackBar(
          content: Text(switch (taken) {
            0 => 'L’agenda n’a aucun événement à reprendre.',
            1 => '1 activité reprise de l’agenda.',
            final n => '$n activités reprises de l’agenda.',
          }),
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) await _load();
  }

  Future<void> _act(
    _ActivityAction action,
    SchedulePage page,
    ScheduleActivity a,
  ) async {
    switch (action) {
      case _ActivityAction.edit:
        await _open(ScheduleActivityDialog(page: page, activity: a));
      case _ActivityAction.delete:
        final sure = await confirm(
          context,
          title: 'Supprimer « ${a.title} » ?',
          message:
              '${scheduleWhen(a.fromDay, a.toDay, a.startsAt, a.endsAt)}. L’activité quitte le calendrier${page.agenda.linked ? ' et Google Agenda' : ''}.',
          action: 'Supprimer',
        );
        if (!sure || !mounted) return;
        try {
          await context.readApp.deleteScheduleActivity(a.id);
        } catch (e) {
          if (mounted) showError(context, e);
        }
        if (mounted) await _load();
    }
  }

  Widget _activity(SchedulePage page, ScheduleActivity a) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: AppIcon(switch (a.kind) {
      ActivityKind.meeting => AppIcons.usersThree,
      ActivityKind.weekend => AppIcons.tent,
      ActivityKind.camp => AppIcons.campfire,
      ActivityKind.other => AppIcons.star,
    }),
    title: Text(a.title),
    subtitle: Text(
      [
        scheduleWhen(a.fromDay, a.toDay, a.startsAt, a.endsAt),
        ?unusualSections(a, page.sections),
      ].join(' · '),
    ),
    trailing: page.writes
        ? PopupMenuButton<_ActivityAction>(
            icon: const Icon(LineIcons.dotsThreeVertical),
            tooltip: 'Actions pour ${a.title} du ${frDate(a.fromDay)}',
            onSelected: (action) => _act(action, page, a),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _ActivityAction.edit,
                child: Text('Modifier'),
              ),
              PopupMenuItem(
                value: _ActivityAction.delete,
                child: Text('Supprimer'),
              ),
            ],
          )
        : null,
  );

  Widget _council(ScheduleCouncil c) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const AppIcon(AppIcons.calendarDots),
    title: const Text('Pour les staffs, CU'),
    subtitle: Text(
      [scheduleWhen(c.day, c.day, c.startsAt, c.endsAt), ?c.place].join(' · '),
    ),
  );

  Widget _line(SchedulePage page, _Entry e) => switch (e.activity) {
    final activity? => _activity(page, activity),
    null => _council(e.council!),
  };

  /// [entries] under the name of the month each starts in.
  List<Widget> _byMonth(SchedulePage page, List<_Entry> entries) {
    final theme = Theme.of(context);
    final months = MaterialLocalizations.of(context);
    return [
      for (final (i, e) in entries.indexed) ...[
        if (i == 0 ||
            entries[i - 1].fromDay.month != e.fromDay.month ||
            entries[i - 1].fromDay.year != e.fromDay.year)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 16),
            child: Text(
              months.formatMonthYear(e.fromDay),
              style: theme.textTheme.titleMedium,
            ),
          ),
        _line(page, e),
      ],
    ];
  }

  Widget? _agenda(SchedulePage page) {
    final theme = Theme.of(context);
    final agenda = page.agenda;
    if (!agenda.linked) {
      return Text(
        'Aucun Google Agenda ne reçoit ce calendrier : un administrateur relie celui des réunions dans le mode admin, sous « Connexions ».',
        style: theme.textTheme.bodySmall,
      );
    }
    if (!agenda.receives) {
      return Text(
        'L’agenda des réunions est relié pour être lu seulement, et ne reçoit pas encore ce calendrier : un administrateur relie à nouveau son compte Google dans le mode admin, sous « Connexions ».',
        style: theme.textTheme.bodySmall,
      );
    }
    if (agenda.due == 0) return null;
    return Text(
      agenda.due == 1
          ? '1 changement n’est pas encore dans Google Agenda.'
          : '${agenda.due} changements ne sont pas encore dans Google Agenda.',
      style: theme.textTheme.bodySmall,
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    if (page == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    final theme = Theme.of(context);
    final entries =
        <_Entry>[
          for (final a in page.activities)
            (
              fromDay: a.fromDay,
              toDay: a.toDay,
              startsAt: a.startsAt,
              activity: a,
              council: null,
            ),
          for (final c in page.councils)
            (
              fromDay: c.day,
              toDay: c.day,
              startsAt: c.startsAt,
              activity: null,
              council: c,
            ),
        ]..sort((a, b) {
          final days = a.fromDay.compareTo(b.fromDay);
          return days != 0
              ? days
              : (a.startsAt ?? '').compareTo(b.startsAt ?? '');
        });
    final toCome = [
      for (final e in entries)
        if (!e.toDay.isBefore(page.today)) e,
    ];
    final over = [
      for (final e in entries.reversed)
        if (e.toDay.isBefore(page.today)) e,
    ];
    final agenda = page.writes ? _agenda(page) : null;
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (page.years.length > 1) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final y in page.years)
                  ChoiceChip(
                    label: Text(scoutYearLabel(y)),
                    selected: y == page.year,
                    onSelected: (_) => _choose(y),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          if (page.writes) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  icon: const Icon(LineIcons.plus),
                  label: const Text('Planifier des réunions'),
                  onPressed: () =>
                      _open(ScheduleActivityDialog(page: page, several: true)),
                ),
                OutlinedButton.icon(
                  icon: const Icon(LineIcons.plus),
                  label: const Text('Ajouter une activité'),
                  onPressed: () => _open(ScheduleActivityDialog(page: page)),
                ),
                OutlinedButton(
                  onPressed: () => _open(MeetingTemplatesDialog(page: page)),
                  child: const Text('Horaires types'),
                ),
                OutlinedButton(
                  onPressed: page.agenda.linked ? () => _take(page) : null,
                  child: const Text('Reprendre Google Agenda'),
                ),
              ],
            ),
            if (agenda != null) ...[const SizedBox(height: 8), agenda],
            const SizedBox(height: 16),
          ],
          if (entries.isEmpty)
            Text(
              'Rien n’est planifié en ${scoutYearLabel(page.year)} pour l’instant.',
            ),
          ..._byMonth(page, toCome),
          if (over.isNotEmpty) ...[
            SizedBox(height: toCome.isEmpty ? 0 : 24),
            Text('Déjà passé', style: theme.textTheme.titleLarge),
            for (final e in over) _line(page, e),
          ],
        ],
      ),
    );
  }
}
