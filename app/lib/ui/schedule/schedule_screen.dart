import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import '../year_bar.dart';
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
/// them; the Google Calendar of the meetings holds the same, and what changes there changes here.
/// What it plans for a year to come may be a draft, its own to read until it publishes it.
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
    final asked = _year;
    try {
      final page = await context.readApp.schedule(asked);
      // Another year may have been turned to meanwhile.
      if (!mounted || asked != _year) return;
      setState(() {
        _page = page;
        _year = page.year;
        _error = null;
      });
    } catch (e) {
      if (mounted && asked == _year) setState(() => _error = e);
    }
  }

  Future<void> _choose(int year) async {
    setState(() {
      _year = year;
      _error = null;
    });
    await _load();
  }

  /// Opens [form], then shows what it may have changed.
  Future<void> _open(Widget form) async {
    await showDialog<bool>(context: context, builder: (_) => form);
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

  Future<void> _publish(SchedulePage page, int drafts) async {
    final year = scoutYearLabel(page.year);
    final agenda = page.agenda.linked;
    final sure = await confirm(
      context,
      title: 'Publier $year ?',
      message: [
        switch (drafts) {
          0 => 'Aucune activité n’est en brouillon.',
          1 =>
            'L’activité en brouillon devient visible par tous les membres${agenda ? ' et passe dans l’agenda des réunions' : ''}.',
          _ =>
            'Les $drafts activités en brouillon deviennent visibles par tous les membres${agenda ? ' et passent dans l’agenda des réunions' : ''}.',
        },
        if (page.drafts)
          'Ce que tu planifies ensuite pour $year est publié directement.',
      ].join(' '),
      action: 'Publier',
    );
    if (!sure || !mounted) return;
    try {
      await context.readApp.publishSchedule(page.year);
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) await _load();
  }

  Widget _activity(SchedulePage page, ScheduleActivity a) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: AppIcon(switch (a.kind) {
      ActivityKind.meeting => AppIcons.usersThree,
      ActivityKind.souper => AppIcons.forkKnife,
      ActivityKind.christmas => AppIcons.christmasTree,
      ActivityKind.weekend => AppIcons.tent,
      ActivityKind.camp => AppIcons.campfire,
      ActivityKind.other => AppIcons.star,
    }),
    title: Text(a.title),
    subtitle: Text(
      [
        if (a.draft) 'Brouillon',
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
        'Ce calendrier n’est synchronisé avec aucun Google Agenda : un administrateur relie celui des réunions dans le mode admin, sous « Connexions ».',
        style: theme.textTheme.bodySmall,
      );
    }
    if (agenda.failed) {
      return Text(
        'Google Agenda n’a pas pu être lu : ce qui y a changé depuis la dernière fois manque ici.',
        style: TextStyle(color: theme.colorScheme.error),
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

  /// What tells the unit staff of the drafts of the year, and publishes them.
  Widget? _drafts(SchedulePage page) {
    final drafts = page.activities.where((a) => a.draft).length;
    if (!page.drafts && drafts == 0) return null;
    final theme = Theme.of(context);
    final year = scoutYearLabel(page.year);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          page.drafts
              ? '$year est en brouillon : ce que tu y planifies reste dans l’agenda brouillon, et seuls le staff d’unité et les administrateurs le voient, jusqu’à ce que l’année soit publiée.'
              : drafts == 1
              ? '1 activité est en brouillon : seuls le staff d’unité et les administrateurs la voient, jusqu’à ce qu’elle soit publiée.'
              : '$drafts activités sont en brouillon : seuls le staff d’unité et les administrateurs les voient, jusqu’à ce qu’elles soient publiées.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        FilledButton.tonal(
          onPressed: () => _publish(page, drafts),
          child: Text(page.drafts ? 'Publier $year' : 'Publier le brouillon'),
        ),
      ],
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
    final drafts = page.writes ? _drafts(page) : null;
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (page.years.length > 1) ...[
            YearBar(
              years: page.years,
              year: _year!,
              current: scoutYearOf(page.today),
              label: scoutYearLabel,
              onShow: _choose,
            ),
            const SizedBox(height: 16),
          ],
          if (page.year != _year)
            _error == null
                ? const Center(child: CircularProgressIndicator())
                : Text(errorText(_error!))
          else ...[
            if (page.writes) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    icon: const Icon(LineIcons.plus),
                    label: const Text('Planifier des réunions'),
                    onPressed: () => _open(
                      ScheduleActivityDialog(page: page, several: true),
                    ),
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
                ],
              ),
              if (agenda != null) ...[const SizedBox(height: 8), agenda],
              if (drafts != null) ...[const SizedBox(height: 16), drafts],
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
        ],
      ),
    );
  }
}
