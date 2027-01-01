import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../camps/scheduled_camp.dart';
import '../dialogs.dart';
import '../explos/host_pill.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../planning/month_bar.dart';
import '../planning/month_grid.dart';
import '../planning/month_list.dart';
import '../planning/month_planning.dart';
import '../planning/month_swipe.dart';
import '../rooms/event_colors.dart';
import '../scope.dart';
import '../shell.dart';
import '../year_bar.dart';
import 'schedule_dialogs.dart';
import 'schedule_pdf.dart';
import 'schedule_texts.dart';

enum _ActivityAction { edit, delete }

const _councilTitle = 'Pour les staffs, CU';

/// What a line of the schedule shows: an activity, or a council added in the CU.
typedef _Entry = ({
  DateTime fromDay,
  DateTime toDay,
  String? startsAt,
  ScheduleActivity? activity,
  ScheduleCouncil? council,
});

/// The unit's schedule, a scout year at a time: its meetings, weekends, camps and other activities
/// among the councils of the CU, in a list by month, those to come then those over, or a month at a
/// time on a grid. The unit staff plans them; the Google Calendar of the meetings holds the same,
/// and what changes there changes here.
/// What it plans for a year to come may be a draft, its own to read until it publishes it.
/// A pill tells the activities pionniers explore a section at. A weekend or a camp opens on the
/// camp of a section, in the Camps; another activity on its own page, with what its sections plan
/// of it.
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> with ReloadsWhenBack {
  SchedulePage? _page;
  int? _year;
  Object? _error;

  /// The month the grid shows, by its first day: one of the scout year shown, or the September
  /// after it.
  DateTime? _month;

  /// A month on a grid, instead of the list of the year.
  var _grid = false;

  /// The activity whose bar is open, under the grid, on what the unit staff does with it.
  int? _opened;

  var _exporting = false;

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
        _month ??= DateTime(page.today.year, page.today.month);
        _error = null;
      });
    } catch (e) {
      if (mounted && asked == _year) setState(() => _error = e);
    }
  }

  Future<void> _choose(int year) async {
    final month = _month!;
    setState(() {
      _year = year;
      _month = DateTime(year + month.year - scoutYearOf(month), month.month);
      _error = null;
    });
    await _load();
  }

  void _show(DateTime month) {
    setState(() => _month = month);
    // The unit's year ends about the middle of September: the month is of the year before it too.
    if (month.month == 9 && month.year - 1 == _year) return;
    final year = scoutYearOf(month);
    if (year != _year) _choose(year);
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
        await _open(
          ScheduleActivityDialog(page: page, month: _month!, activity: a),
        );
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

  /// What a tap on [a] opens, null when the member has nothing to open there: for a weekend or a
  /// camp, the camp of a section, among those they may open and those they have yet to make; for
  /// another activity, its page, for who reads what the sections plan.
  VoidCallback? _opens(SchedulePage page, ScheduleActivity a) {
    if (a.kind != ActivityKind.weekend && a.kind != ActivityKind.camp) {
      return page.reads
          ? () => _openPage('/schedule/activities/${a.id}')
          : null;
    }
    String names(List<int> sectionIds) => listed([
      for (final s in page.sections)
        if (sectionIds.contains(s.id)) s.name,
    ]);
    final camps = [
      for (final c in a.camps) (id: c.id, sections: names(c.sectionIds)),
    ];
    final toPlan = [
      for (final s in page.sections)
        if (a.sectionIds.contains(s.id) &&
            (page.writes || s.led) &&
            !a.camps.any((c) => c.sectionIds.contains(s.id)))
          (id: s.id, name: s.name),
    ];
    if (camps.isEmpty && toPlan.isEmpty) return null;
    return () async {
      final id = await scheduledCampId(
        context,
        activityId: a.id,
        camps: camps,
        toPlan: toPlan,
      );
      if (id != null && mounted) await _openPage('/camps/$id');
    };
  }

  Future<void> _openPage(String path) async {
    await context.push(path);
    if (mounted) await _load();
  }

  Future<void> _export(SchedulePage page) async {
    final app = context.readApp;
    setState(() => _exporting = true);
    try {
      final asOf = app.keptSince ?? DateTime.now();
      await app.filePick.savePdf(
        'Calendrier ${scoutYearLabel(page.year)} - ${isoDate(asOf)}.pdf',
        await schedulePdf(page, asOf: asOf),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _exporting = false);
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
    title: a.explo
        ? Row(
            spacing: 8,
            children: [
              Flexible(child: Text(a.title)),
              const ExploPill(),
            ],
          )
        : Text(a.title),
    subtitle: Text(
      [
        if (a.draft) 'Brouillon',
        scheduleWhen(a.fromDay, a.toDay, a.startsAt, a.endsAt),
        ?unusualSections(a, page.sections),
      ].join(' · '),
    ),
    onTap: _opens(page, a),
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
    title: const Text(_councilTitle),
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

  EventColors _colors(_Entry e, ColorScheme scheme) => switch (e.activity) {
    ScheduleActivity(draft: true) => (
      ground: scheme.surface,
      ink: scheme.onSurface,
      outline: scheme.primary,
    ),
    final activity => meetingColors(
      scheme,
      souper: activity?.kind == ActivityKind.souper,
      forLeaders: activity == null,
    ),
  };

  /// The first one first.
  List<_Entry> _entries(
    List<ScheduleActivity> activities,
    List<ScheduleCouncil> councils,
  ) =>
      [
        for (final a in activities)
          (
            fromDay: a.fromDay,
            toDay: a.toDay,
            startsAt: a.startsAt,
            activity: a,
            council: null,
          ),
        for (final c in councils)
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

  /// What a bar says of when it is, beside its day.
  String? _hours(DateTime from, DateTime to, String? startsAt, String? endsAt) {
    if (to != from) return scheduleWhen(from, to, startsAt, endsAt);
    return startsAt == null ? null : '$startsAt – $endsAt';
  }

  Widget _bar(SchedulePage page, _Entry e) {
    final colors = _colors(e, Theme.of(context).colorScheme);
    final a = e.activity;
    if (a == null) {
      final c = e.council!;
      return EventBar(
        colors: colors,
        title: _councilTitle,
        detail: [
          ?_hours(c.day, c.day, c.startsAt, c.endsAt),
          ?c.place,
        ].join(' · '),
      );
    }
    final opens = _opens(page, a);
    return EventBar(
      colors: colors,
      title: a.title,
      detail: [
        if (a.draft) 'Brouillon',
        ?_hours(a.fromDay, a.toDay, a.startsAt, a.endsAt),
        ?unusualSections(a, page.sections),
      ].join(' · '),
      trailing: a.explo ? const ExploPill() : null,
      // The unit staff's tap opens what it does with the activity, the page among the rest.
      onTap: page.writes
          ? () => setState(() => _opened = _opened == a.id ? null : a.id)
          : opens,
      details: page.writes && _opened == a.id
          ? Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (opens != null)
                  FilledButton.tonal(
                    onPressed: opens,
                    child: const Text('Ouvrir'),
                  ),
                FilledButton(
                  onPressed: () => _act(_ActivityAction.edit, page, a),
                  child: const Text('Modifier'),
                ),
                OutlinedButton(
                  onPressed: () => _act(_ActivityAction.delete, page, a),
                  child: const Text('Supprimer'),
                ),
              ],
            )
          : null,
    );
  }

  /// The month shown; [read] is false until its scout year is.
  Widget _monthPart(SchedulePage page, {required bool read}) {
    final scheme = Theme.of(context).colorScheme;
    final month = _month!;
    final lastDay = DateTime(month.year, month.month + 1, 0);
    final shown = [
      for (final e in _entries(
        [...page.activities, ...page.beside.activities],
        [...page.councils, ...page.beside.councils],
      ))
        if (read && !e.toDay.isBefore(month) && !e.fromDay.isAfter(lastDay)) e,
    ];
    return MonthPlanning(
      month: month,
      today: page.today,
      grid: true,
      data: (
        planned: read ? shown : null,
        meetings: const [],
        error: switch (_error) {
          final error? when !read => errorText(error),
          _ => null,
        },
        meetingsError: null,
      ),
      marks: [
        for (final e in shown)
          MonthMark(
            days: daysBetween(e.fromDay, e.toDay, null),
            unbroken: true,
            colors: _colors(e, scheme),
            text: e.activity?.title ?? 'CU',
            said: [
              e.activity?.title ?? _councilTitle,
              if (e.activity?.draft ?? false) 'brouillon',
              if (e.activity?.explo ?? false) 'des pionniers en explo',
            ].join(', '),
          ),
      ],
      bars: [
        for (final e in shown)
          (fromDay: e.fromDay, toDay: e.toDay, bar: _bar(page, e)),
      ],
      apart: const [],
      empty: 'Rien de prévu ce mois-ci.',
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
    final entries = _entries(page.activities, page.councils);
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
    final read = page.year == _year;
    // The months turn through a year that holds nothing, which the page does not name.
    final years = {...page.years, _year!}.toList()
      ..sort((a, b) => b.compareTo(a));
    final first = DateTime(years.last, 9);
    final last = DateTime(years.first + 1, 9);
    Widget padded(Widget child, {double side = 16}) => Padding(
      padding: EdgeInsets.symmetric(horizontal: side),
      child: child,
    );
    Widget body(List<Widget> shown) => PlanningPage(
      onRefresh: _load,
      children: [
        padded(
          Row(
            children: [
              Expanded(
                child: years.length > 1
                    ? YearBar(
                        years: years,
                        year: _year!,
                        current: scoutYearOf(page.today),
                        label: scoutYearLabel,
                        onShow: _choose,
                      )
                    : const SizedBox.shrink(),
              ),
              if (context.app.user?.isAdmin ?? false)
                IconButton(
                  tooltip: 'Années scoutes',
                  visualDensity: VisualDensity.compact,
                  icon: const AppIcon(AppIcons.pencilSimple),
                  onPressed: () => _openPage('/members/years'),
                ),
              IconButton(
                tooltip: 'Exporter en PDF',
                // The bar of the years keeps its line on a phone of 320 px.
                visualDensity: VisualDensity.compact,
                icon: const AppIcon(AppIcons.filePdf),
                onPressed: read && !_exporting ? () => _export(page) : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        padded(
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: page.writes && read
                      ? FilledButton.icon(
                          icon: const Icon(LineIcons.plus),
                          label: const Text('Ajouter une activité'),
                          onPressed: () => _open(
                            ScheduleActivityDialog(page: page, month: _month!),
                          ),
                        )
                      : null,
                ),
              ),
              MonthViewButtons(
                grid: _grid,
                list: 'Liste de l’année',
                onChanged: (grid) => setState(() => _grid = grid),
              ),
            ],
          ),
        ),
        if (page.writes && read) ...[
          if (agenda != null) ...[const SizedBox(height: 8), padded(agenda)],
          if (drafts != null) ...[const SizedBox(height: 16), padded(drafts)],
        ],
        ...shown,
      ],
    );
    if (_grid) {
      return MonthSwipe(
        month: _month!,
        onShow: _show,
        first: first,
        last: last,
        builder: (_, slide) => body([
          const SizedBox(height: 8),
          padded(
            MonthBar(
              month: _month!,
              today: page.today,
              onShow: _show,
              first: first,
              last: last,
            ),
            side: 8,
          ),
          slide(_monthPart(page, read: read)),
        ]),
      );
    }
    return body([
      const SizedBox(height: 16),
      if (!read)
        padded(
          _error == null
              ? const Center(child: CircularProgressIndicator())
              : Text(errorText(_error!)),
        )
      else ...[
        if (entries.isEmpty)
          padded(
            Text(
              'Rien n’est planifié en ${scoutYearLabel(page.year)} pour l’instant.',
            ),
          ),
        for (final line in _byMonth(page, toCome)) padded(line),
        if (over.isNotEmpty) ...[
          SizedBox(height: toCome.isEmpty ? 0 : 24),
          padded(Text('Déjà passé', style: theme.textTheme.titleLarge)),
          const SizedBox(height: 8),
          for (final line in _byMonth(page, over)) padded(line),
        ],
      ],
    ]);
  }
}
