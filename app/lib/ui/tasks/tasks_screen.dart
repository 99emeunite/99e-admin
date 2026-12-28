import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../data/api.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../planning/month_bar.dart';
import '../planning/month_list.dart';
import '../planning/month_loader.dart';
import '../planning/month_planning.dart';
import '../scope.dart';
import '../shell.dart';
import 'task_description.dart';
import 'task_dialog.dart';
import 'task_icons.dart';
import 'task_texts.dart';
import 'turn_bar.dart';
import 'turn_dialog.dart';
import 'turn_offer.dart';

/// The planning of the premises' tasks, a month at a time: the unit's meetings and each section's
/// turns, on a grid then in a list, those late first; a section ticks its turns done or proposes
/// them to another section, and the unit staff plans them.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> with ReloadsWhenBack {
  TasksPage? _page;
  Object? _error;

  /// Only the turns of the sections the member leads; chosen for them until they choose.
  bool? _mine;

  /// The month shown, by its first day: today's until the member turns to another.
  DateTime? _month;

  /// The month as a grid above its list.
  var _grid = true;

  /// The turn whose bar is open on what the member does with it.
  int? _open;

  /// Asks again while the calendar has yet to receive a turn: it does so seconds after a change.
  Timer? _again;

  /// Whether this device receives the notifications of the member's turns; null until it is known,
  /// and where the device shows none.
  bool? _notified;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    _again?.cancel();
    try {
      final page = await context.readApp.tasks();
      if (!mounted) return;
      setState(() {
        _page = page;
        _mine ??= !page.plans && page.sections.isNotEmpty;
        _month ??= DateTime(page.today.year, page.today.month);
        _error = null;
      });
      if (page.turns.any((t) => t.inCalendar == false)) {
        _again?.cancel();
        _again = Timer(const Duration(seconds: 5), _load);
      }
      if (page.sections.isNotEmpty && _notified == null) {
        final notified = await context.readApp.notified();
        if (mounted) setState(() => _notified = notified);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _notify(bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final done = await context.readApp.setNotified(on);
      if (!mounted) return;
      setState(() => _notified = on && done);
      if (!done) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Les notifications sont refusées sur cet appareil : autorise-les pour 99e Admin dans les réglages du navigateur, puis réessaie.',
            ),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) showError(context, e);
    } catch (_) {
      // The browser's own refusal: some block every push service.
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Ce navigateur n’a pas pu s’abonner aux notifications : il bloque peut-être son service de notifications.',
          ),
        ),
      );
    }
  }

  Future<void> _tryNotification() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final sent = await context.readApp.tryNotification();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            sent == 0
                ? 'La notification d’essai n’est pas partie : désactive puis réactive les notifications.'
                : 'Notification d’essai envoyée : elle arrive dans un instant.',
          ),
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// For whoever leads a section, on a device a push service reaches.
  List<Widget> _notifications(TasksPage page) {
    final push = context.readApp.push;
    if (push == null || page.sections.isEmpty) return [];
    final theme = Theme.of(context);
    if (!push.supported) {
      return [
        const SizedBox(height: 12),
        Text(
          'Ce navigateur n’affiche pas de notifications. Sur un iPhone, ajoute d’abord 99e Admin à l’écran d’accueil (Partager › Sur l’écran d’accueil), puis ouvre-le de là.',
          style: theme.textTheme.bodySmall,
        ),
      ];
    }
    final notified = _notified;
    if (notified == null) return [];
    return [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Notifications sur cet appareil'),
        subtitle: Text(
          'La veille à 18 h et le jour même à 8 h, pour les tâches de ${page.sections.length > 1 ? 'tes sections' : 'ta section'}, tant qu’elles ne sont pas cochées.',
        ),
        value: notified,
        onChanged: _notify,
      ),
      if (notified)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _tryNotification,
            child: const Text('Envoyer une notification d’essai'),
          ),
        ),
    ];
  }

  Future<void> _change(Future<void> Function() change) async {
    try {
      await change();
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) await _load();
  }

  Future<void> _edit([Task? task]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => TaskDialog(page: _page!, task: task),
    );
    if (saved == true) await _load();
  }

  Future<void> _changeDays(TaskTurn turn, Task task) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => TurnDaysDialog(page: _page!, turn: turn, task: task),
    );
    if (saved == true) await _load();
  }

  Future<void> _removeTask(Task task) async {
    if (!await confirm(
      context,
      title: 'Retirer « ${task.name} » ?',
      message:
          'Tous ses tours quittent le planning et le Google Agenda, ceux déjà faits aussi.',
      action: 'Retirer la tâche',
    )) {
      return;
    }
    if (mounted) await _change(() => context.readApp.removeTask(task.id));
  }

  Future<void> _removeTurn(TaskTurn turn, Task task) async {
    if (!await confirm(
      context,
      title: 'Retirer ce tour ?',
      message:
          '${task.name}, ${turnWhen(task, turn)}, pour ${turn.section} : personne n’aura plus à le faire.',
      action: 'Retirer le tour',
    )) {
      return;
    }
    if (mounted) await _change(() => context.readApp.removeTurn(turn.id));
  }

  Future<void> _give(TaskTurn turn) async {
    final sectionId = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Donner ce tour à…'),
        children: [
          for (final s in _page!.everySection)
            if (s.id != turn.sectionId)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, s.id),
                child: Text(s.name),
              ),
        ],
      ),
    );
    if (sectionId != null && mounted) {
      await _change(
        () => context.readApp.giveTurn(turn.id, sectionId: sectionId),
      );
    }
  }

  /// On the only day it may have been done, or the one the member picks among them.
  Future<void> _done(TaskTurn turn) async {
    final days = [
      for (final d in turn.days)
        if (!d.isAfter(_page!.today)) d,
    ];
    final day = days.length == 1
        ? days.single
        : await showDialog<DateTime>(
            context: context,
            builder: (context) => SimpleDialog(
              title: const Text('Faite quel jour ?'),
              children: [
                for (final d in days.reversed)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, d),
                    child: Text(frDayDate(d)),
                  ),
              ],
            ),
          );
    if (day != null && mounted) {
      await _change(() => context.readApp.turnDone(turn.id, day));
    }
  }

  Future<void> _offer(TaskTurn turn, Task task) async {
    await showDialog<void>(
      context: context,
      builder: (_) => OfferDialog(turn: turn, task: task),
    );
    if (!mounted) return;
    await _load();
    final now = _page!.turns.where((t) => t.id == turn.id).firstOrNull;
    if (mounted && now != null && now.sectionId != turn.sectionId) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${now.section} a repris ce tour.')),
      );
    }
  }

  Widget _note(String text, {IconData? icon, Color? color}) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: color);
    if (icon == null) return Text(text, style: style);
    return Row(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Expanded(child: Text(text, style: style)),
      ],
    );
  }

  /// What an open turn says and offers: when it is to do, and the member's buttons.
  Widget _details(TaskTurn turn, Task task) {
    final theme = Theme.of(context);
    final page = _page!;
    final done = turn.doneOn;
    final buttons = [
      if (turn.canDo && done == null && !turn.fromDay.isAfter(page.today))
        FilledButton.icon(
          icon: const Icon(LineIcons.check),
          label: const Text('Fait'),
          onPressed: () => _done(turn),
        ),
      if (turn.canDo && done != null)
        OutlinedButton(
          onPressed: () =>
              _change(() => context.readApp.turnDone(turn.id, null)),
          child: const Text('Décocher'),
        ),
      if (turn.canOffer)
        OutlinedButton.icon(
          icon: const DuoIcon(DuoIcons.arrowsLeftRight),
          label: Text(turn.offer == null ? 'Échanger' : 'Revoir le QR code'),
          onPressed: () => _offer(turn, task),
        ),
      if (task.description != null) TaskDescriptionButton(task),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(turnWhen(task, turn)),
              if (done != null)
                _note(
                  'Faite le ${frDate(done)}${turn.doneBy == null ? '' : ' par ${turn.doneBy}'}',
                  icon: LineIcons.check,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              if (turn.offer != null)
                _note(
                  'Proposée à une autre section',
                  color: theme.colorScheme.secondary,
                ),
              if (turn.inCalendar == false)
                _note(
                  'Pas encore synchronisée avec Google Agenda',
                  icon: LineIcons.arrowsClockwise,
                  color: theme.colorScheme.secondary,
                ),
              if (buttons.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: buttons,
                  ),
                ),
            ],
          ),
        ),
        if (page.plans)
          PopupMenuButton<VoidCallback>(
            icon: const Icon(LineIcons.dotsThreeVertical),
            tooltip: 'Changer ce tour',
            onSelected: (change) => change(),
            itemBuilder: (_) => [
              if (done == null)
                PopupMenuItem(
                  value: () => _changeDays(turn, task),
                  child: const Text('Changer les dates'),
                ),
              PopupMenuItem(
                value: () => _give(turn),
                child: const Text('Donner à une autre section'),
              ),
              PopupMenuItem(
                value: () => _edit(task),
                child: const Text('Modifier la tâche'),
              ),
              PopupMenuItem(
                value: () => _removeTurn(turn, task),
                child: const Text('Retirer ce tour'),
              ),
            ],
          ),
      ],
    );
  }

  Widget _bar(TaskTurn turn, Task task) => TurnBar(
    turn: turn,
    task: task,
    onTap: () => setState(() => _open = _open == turn.id ? null : turn.id),
    details: _open == turn.id ? _details(turn, task) : null,
  );

  Widget _task(Task task) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: TaskBadge(task.fixed, size: 40),
    title: Text(task.name),
    subtitle: Text(taskWhen(task)),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Modifier la tâche',
          icon: const DuoIcon(DuoIcons.pencilSimple),
          onPressed: () => _edit(task),
        ),
        IconButton(
          tooltip: 'Retirer la tâche',
          icon: const DuoIcon(DuoIcons.trash),
          onPressed: () => _removeTask(task),
        ),
      ],
    ),
  );

  bool _late(TaskTurn turn) =>
      turn.doneOn == null && turn.toDay.isBefore(_page!.today);

  /// The month shown, a turn on the day it was done, or on the first it may be; those late stand
  /// apart, whatever their month.
  Widget _monthPart(
    TasksPage page,
    MonthData<PeriodTurns> data,
    bool Function(TaskTurn) shows,
  ) {
    final theme = Theme.of(context);
    final month = _month!;
    final tasks = {
      for (final task in data.planned?.tasks ?? const <Task>[]) task.id: task,
    };
    final turns = [
      for (final turn in data.planned?.turns ?? const <TaskTurn>[])
        if (shows(turn)) (turn, tasks[turn.taskId]!),
    ];
    final late = page.turns.where((t) => shows(t) && _late(t)).toList();
    return MonthPlanning(
      month: month,
      today: page.today,
      grid: _grid,
      data: data,
      marks: [
        for (final (turn, task) in turns)
          turnMark(turn, task, theme.colorScheme),
      ],
      bars: [
        for (final (turn, task) in turns)
          if (!_late(turn))
            if (turn.shownOn
                    .where((d) => DateUtils.isSameMonth(d, month))
                    .firstOrNull
                case final day?)
              (
                fromDay: day,
                toDay: turn.doneOn == null ? turn.toDay : day,
                bar: _bar(turn, task),
              ),
      ],
      apart: [
        if (late.isNotEmpty) ...[
          Text(
            'En retard',
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
          const SizedBox(height: 4),
          for (final turn in late)
            DayRow(
              day: turn.toDay,
              inMonth: DateUtils.isSameMonth(turn.toDay, month),
              color: theme.colorScheme.error,
              children: [
                _bar(turn, page.tasks.firstWhere((t) => t.id == turn.taskId)),
              ],
            ),
        ],
      ],
      empty: page.turns.isEmpty
          ? 'Aucune tâche planifiée pour l’instant : le staff d’unité les planifie ici, à tour de rôle entre les sections.'
          : 'Rien de prévu ce mois-ci.',
    );
  }

  List<Widget> _body(TasksPage page) {
    final theme = Theme.of(context);
    if (!page.reads) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            page.linked
                ? 'Les tâches des locaux sont celles des sections : leurs animateurs et le staff d’unité les lisent ici.'
                : 'Ton compte n’est relié à aucun membre de l’unité, les Tâches ne savent donc pas encore quelle section est la tienne. Un administrateur le relie à ta fiche dans le mode admin, onglet « Utilisateurs ».',
          ),
        ),
      ];
    }
    final month = _month!;
    final mine = _mine! && page.sections.isNotEmpty;
    bool shows(TaskTurn turn) =>
        !mine || page.sections.any((s) => s.id == turn.sectionId);
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: page.plans
                    ? FilledButton.icon(
                        onPressed: _edit,
                        icon: const Icon(LineIcons.plus),
                        label: const Text('Planifier une tâche'),
                      )
                    : null,
              ),
            ),
            MonthViewButtons(
              grid: _grid,
              onChanged: (grid) => setState(() => _grid = grid),
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: MonthBar(
          month: month,
          today: page.today,
          onShow: (month) => setState(() => _month = month),
          trailing: page.sections.isEmpty
              ? null
              : InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _mine = !mine),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        visualDensity: VisualDensity.compact,
                        value: mine,
                        onChanged: (on) => setState(() => _mine = on),
                      ),
                      Text(
                        page.sections.length > 1
                            ? 'Mes sections'
                            : 'Ma section',
                      ),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
        ),
      ),
      MonthLoader(
        month: month,
        read: context.readApp.turnsBetween,
        meetings: page.meetingsLinked,
        stamp: page,
        builder: (_, data) => _monthPart(page, data, shows),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._notifications(page),
            if (page.plans && !page.calendarLinked) ...[
              const SizedBox(height: 12),
              Text(
                'Aucun Google Agenda n’est relié : les tâches ne sont pas synchronisées.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (page.plans && page.tasks.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text('Tâches planifiées', style: theme.textTheme.titleLarge),
              for (final task in page.tasks) _task(task),
            ],
          ],
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    if (page == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    return PlanningPage(onRefresh: _load, children: _body(page));
  }
}
