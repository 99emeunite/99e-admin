import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../data/api.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'month_loader.dart';
import 'planning_grid.dart';
import 'planning_list.dart';
import 'task_description.dart';
import 'task_dialog.dart';
import 'task_icons.dart';
import 'task_texts.dart';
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

  /// The rows of the month's list, by their day, for a tap on the grid to bring one into view.
  final _rows = <DateTime, GlobalKey>{};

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

  void _show(DateTime month) => setState(() {
    _month = DateTime(month.year, month.month);
    _rows.clear();
  });

  bool _late(TaskTurn turn) =>
      turn.doneOn == null && turn.toDay.isBefore(_page!.today);

  /// The grid of the month shown, if the member has it, then the turns late, whatever their
  /// month, and what each day of the month holds: a meeting on its first day of the month, a turn
  /// on the day it was done, or on the first it may be.
  Widget _monthPart(
    TasksPage page,
    MonthData data,
    bool Function(TaskTurn) shows,
  ) {
    final theme = Theme.of(context);
    final month = _month!;
    final error = TextStyle(color: theme.colorScheme.error);
    final tasks = {
      for (final task in data.turns?.tasks ?? const <Task>[]) task.id: task,
    };
    final turns = [
      for (final turn in data.turns?.turns ?? const <TaskTurn>[])
        if (shows(turn)) (turn, tasks[turn.taskId]!),
    ];
    final late = page.turns.where((t) => shows(t) && _late(t)).toList();

    final days =
        <
          DateTime,
          ({
            List<Meeting> meetings,
            List<(TaskTurn, Task)> turns,
            DateTime until,
          })
        >{};
    void add(
      DateTime day,
      DateTime last, {
      Meeting? meeting,
      (TaskTurn, Task)? turn,
    }) {
      final held = days[day];
      days[day] = (
        meetings: [...?held?.meetings, ?meeting],
        turns: [...?held?.turns, ?turn],
        until: held != null && held.until.isAfter(last) ? held.until : last,
      );
    }

    for (final meeting in data.meetings) {
      add(
        meeting.fromDay.isBefore(month) ? month : meeting.fromDay,
        meeting.toDay,
        meeting: meeting,
      );
    }
    for (final (turn, task) in turns) {
      if (_late(turn)) continue;
      final shown = turn.shownOn.where((d) => DateUtils.isSameMonth(d, month));
      if (shown.isEmpty) continue;
      add(
        shown.first,
        turn.doneOn == null ? turn.toDay : shown.first,
        turn: (turn, task),
      );
    }
    final listed = days.keys.toList()..sort();

    // The row of the day itself, or the one of what goes on until then.
    VoidCallback? onDay(DateTime day) {
      final row = listed
          .where((d) => !d.isAfter(day) && !days[d]!.until.isBefore(day))
          .lastOrNull;
      return row == null
          ? null
          : () => Scrollable.ensureVisible(
              _rows[row]!.currentContext!,
              duration: const Duration(milliseconds: 300),
            );
    }

    Widget padded(Widget child, {double side = 16}) => Padding(
      padding: EdgeInsets.symmetric(horizontal: side),
      child: child,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_grid)
          // A phone's days are narrow for a section's name: the grid goes nearer the edges.
          padded(
            MonthGrid(
              month: month,
              today: page.today,
              turns: turns,
              meetings: data.meetings,
              onDay: onDay,
            ),
            side: 8,
          ),
        const SizedBox(height: 8),
        if (data.error case final message?) padded(Text(message, style: error)),
        if (data.meetingsError case final message?)
          padded(
            Text('Les réunions ne s’affichent pas. $message', style: error),
          ),
        if (late.isNotEmpty) ...[
          padded(
            Text(
              'En retard',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
          const SizedBox(height: 4),
          for (final turn in late)
            padded(
              DayRow(
                day: turn.toDay,
                inMonth: DateUtils.isSameMonth(turn.toDay, month),
                color: theme.colorScheme.error,
                children: [
                  _bar(turn, page.tasks.firstWhere((t) => t.id == turn.taskId)),
                ],
              ),
            ),
          const Divider(height: 16, indent: 16, endIndent: 16),
        ],
        if (data.turns == null && data.error == null)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (listed.isEmpty && late.isEmpty)
          padded(
            Text(
              page.turns.isEmpty
                  ? 'Aucune tâche planifiée pour l’instant : le staff d’unité les planifie ici, à tour de rôle entre les sections.'
                  : 'Rien de prévu ce mois-ci.',
            ),
          ),
        for (final day in listed)
          padded(
            DayRow(
              key: _rows.putIfAbsent(day, GlobalKey.new),
              day: day,
              until: days[day]!.until.isAfter(day) ? days[day]!.until : null,
              children: [
                for (final meeting in days[day]!.meetings) MeetingBar(meeting),
                for (final (turn, task) in days[day]!.turns) _bar(turn, task),
              ],
            ),
          ),
      ],
    );
  }

  /// Back to the month of [today]. A phone's line has no room for the [words]: the day's number on a
  /// calendar stands for them.
  Widget _todayButton(DateTime today, {required bool words}) => words
      ? TextButton(
          onPressed: () => _show(today),
          child: const Text('Aujourd’hui'),
        )
      : IconButton(
          tooltip: 'Aujourd’hui',
          visualDensity: VisualDensity.compact,
          onPressed: () => _show(today),
          icon: Stack(
            alignment: Alignment.center,
            children: [
              const Icon(LineIcons.calendarBlank),
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(
                  '${today.day}',
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(
                    fontSize: 10,
                    height: 1,
                    letterSpacing: 0,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );

  List<Widget> _body(TasksPage page) {
    final theme = Theme.of(context);
    if (!page.reads) {
      return [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            page.linked
                ? 'Les tâches des locaux sont celles des sections : leurs animateurs et le staff d’unité les lisent ici.'
                : 'Ton compte n’est relié à aucun membre de l’unité, les Locaux ne savent donc pas encore quelle section est la tienne. Un administrateur le relie à ta fiche dans le mode admin, onglet « Utilisateurs ».',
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
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: LayoutBuilder(
          builder: (context, box) => Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Mois précédent',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(LineIcons.caretLeft),
                      onPressed: () =>
                          _show(DateTime(month.year, month.month - 1)),
                    ),
                    Flexible(
                      child: Text(
                        MaterialLocalizations.of(
                          context,
                        ).formatMonthYear(month),
                        softWrap: false,
                        overflow: TextOverflow.fade,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Mois suivant',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(LineIcons.caretRight),
                      onPressed: () =>
                          _show(DateTime(month.year, month.month + 1)),
                    ),
                    if (!DateUtils.isSameMonth(month, page.today))
                      _todayButton(page.today, words: box.maxWidth >= 500),
                  ],
                ),
              ),
              if (page.sections.isNotEmpty)
                InkWell(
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
            ],
          ),
        ),
      ),
      MonthLoader(
        month: month,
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
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, box) => Scaffold(
        appBar: PageBar(
          title: const Text('Tâches des locaux'),
          actions: [
            if (page != null && page.reads)
              // Narrower than the buttons of a choice in words: a phone's bar holds the title too.
              ToggleButtons(
                isSelected: [_grid, !_grid],
                onPressed: (i) => setState(() => _grid = i == 0),
                constraints: const BoxConstraints(minWidth: 40, minHeight: 36),
                borderRadius: BorderRadius.circular(18),
                borderWidth: 1.5,
                borderColor: scheme.outline,
                selectedBorderColor: scheme.outline,
                fillColor: scheme.primaryContainer,
                children: const [
                  Tooltip(
                    message: 'Grille du mois',
                    child: DuoIcon(DuoIcons.calendarDots),
                  ),
                  Tooltip(
                    message: 'Liste du mois',
                    child: DuoIcon(DuoIcons.listBullets),
                  ),
                ],
              ),
            if (page != null && page.plans) ...[
              // A phone's bar has no room for the words beside the title.
              if (box.maxWidth < 600)
                IconButton.filled(
                  tooltip: 'Planifier une tâche',
                  // The bar gives its buttons its own ink, a filled one's too.
                  style: IconButton.styleFrom(
                    foregroundColor: scheme.onPrimary,
                  ),
                  icon: const Icon(LineIcons.plus),
                  onPressed: _edit,
                )
              else
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: FilledButton.icon(
                    onPressed: _edit,
                    icon: const Icon(LineIcons.plus),
                    label: const Text('Planifier une tâche'),
                  ),
                ),
            ],
            const SizedBox(width: 4),
          ],
        ),
        body: page == null
            ? _error == null
                  ? const Center(child: CircularProgressIndicator())
                  : PageBody(children: [Text(errorText(_error!))])
            : RefreshIndicator(
                onRefresh: _load,
                // Not a list: every row is built, for a tap on the grid to bring any into view.
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 16),
                  child: PageWidth(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _body(page),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
