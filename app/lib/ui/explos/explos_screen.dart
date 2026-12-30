import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../members/section_screen.dart';
import '../messages.dart';
import '../offline.dart';
import '../planning/meeting_texts.dart';
import '../planning/month_bar.dart';
import '../planning/month_grid.dart';
import '../planning/month_list.dart';
import '../planning/month_planning.dart';
import '../planning/month_swipe.dart';
import '../rooms/event_colors.dart';
import '../schedule/schedule_texts.dart';
import '../scope.dart';
import '../shell.dart';
import 'explo_dialogs.dart';
import 'host_pill.dart';

String _branchName(Branch branch) => switch (branch) {
  Branch.baladins => 'les baladins',
  Branch.louveteaux => 'les louveteaux',
  _ => 'les éclaireurs',
};

String _stateLabel(ExploState state) => switch (state) {
  ExploState.planned => 'prévue',
  ExploState.done => 'faite',
  ExploState.undated => 'à replanifier',
};

/// The explos of the pionniers: for the animateurs of a section, the pionniers it takes in; for
/// who plans, the month's meetings, weekends and camps, each to send pionniers to; then each
/// pionnier with the sections they explored, those still to explore and their explos.
class ExplosScreen extends StatefulWidget {
  const ExplosScreen({super.key});

  @override
  State<ExplosScreen> createState() => _ExplosScreenState();
}

class _ExplosScreenState extends State<ExplosScreen> with ReloadsWhenBack {
  ExplosPage? _page;
  Object? _error;

  /// The month shown, by its first day: today's until the member turns to another.
  DateTime? _month;

  /// The month as a grid above its list.
  var _grid = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    try {
      final page = await context.readApp.explos();
      if (!mounted) return;
      setState(() {
        _page = page;
        _month ??= DateTime(page.today.year, page.today.month);
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _show(DateTime month) => setState(() => _month = month);

  Future<void> _plan(ExplosPage page, ExploActivity activity) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ExploPlanDialog(page: page, activity: activity),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _evaluate(Explo explo, String name, String section) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) =>
          ExploFeedbackDialog(explo: explo, name: name, section: section),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _remove(Explo explo, String name, String section) async {
    final sure = await confirm(
      context,
      title: 'Retirer cette explo ?',
      message:
          'L’explo de $name ($section) n’a plus d’activité dans le calendrier : elle ne sera plus à replanifier.',
      action: 'Retirer',
    );
    if (!sure || !mounted) return;
    try {
      await context.readApp.deleteExplo(explo.id);
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) await _load();
  }

  String _left(ExplosPage page, ExploPionnier pionnier) {
    if (pionnier.missingBranches.isNotEmpty) {
      return 'Reste à explorer : ${listed(pionnier.missingBranches.map(_branchName).toList())}.';
    }
    if (pionnier.missingSectionIds.isEmpty) {
      return 'Toutes les sections explorées.';
    }
    return 'Toutes les branches explorées ; reste ${listed([for (final host in page.hosts)
      if (pionnier.missingSectionIds.contains(host.id)) host.name])}.';
  }

  /// An explo under [title], the pionnier's name or the section's: its activities, what the
  /// section wrote of it, and what the member may do with it.
  Widget _explo(
    ExploPionnier pionnier,
    ExploHost host,
    Explo explo, {
    required String title,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$title · ${_stateLabel(explo.state)}',
            style: theme.textTheme.titleSmall,
          ),
          for (final m in explo.meetings)
            Text(
              '${exploWhen(m)} · ${m.title}',
              style: theme.textTheme.bodySmall,
            ),
          if (explo.state == ExploState.undated) ...[
            Text(
              'Ses activités ont quitté le calendrier.',
              style: theme.textTheme.bodySmall,
            ),
            if (explo.canPlan)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => _remove(explo, pionnier.name, host.name),
                  child: const Text('Retirer'),
                ),
              ),
          ],
          if (explo.feedback case final feedback?)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Retour de ${feedback.by ?? host.name}, le ${frDate(feedback.on)}',
                    style: theme.textTheme.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(feedback.text),
                ],
              ),
            )
          else if (explo.evaluated)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'La section a écrit son retour : ses animateurs, ceux des pionniers et le staff d’unité le lisent.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (explo.canEvaluate)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _evaluate(explo, pionnier.name, host.name),
                child: Text(
                  explo.evaluated ? 'Modifier le retour' : 'Écrire un retour',
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// A pionnier at a glance: the sections as pills, what is left to explore, then their explos.
  Widget _card(ExplosPage page, ExploPionnier pionnier) {
    final theme = Theme.of(context);
    final hosts = {for (final host in page.hosts) host.id: host};
    return Card.outlined(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DefaultTextStyle.merge(
              style: theme.textTheme.titleMedium,
              child: NameWithTotem(pionnier.name, pionnier.totem),
            ),
            if (pionnier.year case final year?)
              Text('${ordinal(year)} année', style: theme.textTheme.bodySmall),
            if (page.hosts.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final host in page.hosts)
                    HostPill(
                      host,
                      state: exploStateIn(page, pionnier.id, host.id),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(_left(page, pionnier), style: theme.textTheme.bodySmall),
            ],
            for (final explo in page.explos)
              if (explo.personId == pionnier.id)
                _explo(
                  pionnier,
                  hosts[explo.sectionId]!,
                  explo,
                  title: hosts[explo.sectionId]!.name,
                ),
          ],
        ),
      ),
    );
  }

  Map<int, ExploPionnier> _pionniers(ExplosPage page) => {
    for (final poste in page.postes)
      for (final pionnier in poste.pionniers) pionnier.id: pionnier,
  };

  /// What a section the member leads takes in: the explos to come, and those done it has yet to
  /// write of.
  List<Widget> _hosted(ExplosPage page, ExploHost host) {
    final theme = Theme.of(context);
    final pionniers = _pionniers(page);
    final explos =
        [
          for (final explo in page.explos)
            if (explo.sectionId == host.id &&
                (explo.state == ExploState.planned ||
                    explo.state == ExploState.done && !explo.evaluated))
              explo,
        ]..sort(
          (a, b) =>
              a.meetings.first.fromDay.compareTo(b.meetings.first.fromDay),
        );
    if (explos.isEmpty) return const [];
    return [
      Text('${host.name} accueille', style: theme.textTheme.titleLarge),
      Card.outlined(
        margin: const EdgeInsets.only(top: 8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final explo in explos)
                _explo(
                  pionniers[explo.personId]!,
                  host,
                  explo,
                  title: pionniers[explo.personId]!.name,
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 24),
    ];
  }

  /// The month's meetings, weekends and camps, on a grid then in a list: full once pionniers
  /// explore a section there, each to tap to send some.
  Widget _monthPart(ExplosPage page) {
    final scheme = Theme.of(context).colorScheme;
    final month = _month!;
    final lastDay = DateTime(month.year, month.month + 1, 0);
    final pionniers = _pionniers(page);
    final activities = [
      for (final a in page.activities)
        if (!a.toDay.isBefore(month) && !a.fromDay.isAfter(lastDay)) a,
    ];
    // « Meute : Ikki Porc-épic, Rama Buffle », section by section.
    List<String> sent(ExploActivity a) {
      final there = {
        for (final explo in page.explos)
          if (explo.meetings.any((m) => m.activityId == a.id))
            explo.personId: explo.sectionId,
      };
      return [
        for (final host in page.hosts)
          if ([
                for (final pionnier in pionniers.values)
                  if (there[pionnier.id] == host.id) pionnier.name,
              ]
              case final names when names.isNotEmpty)
            '${host.name} : ${names.join(', ')}',
      ];
    }

    EventColors colors(ExploActivity a) => sent(a).isEmpty
        ? (
            ground: scheme.surface,
            ink: scheme.onSurface,
            outline: scheme.primary,
          )
        : (ground: scheme.primary, ink: scheme.onPrimary, outline: null);
    String? hours(ExploActivity a) => a.startsAt == null || a.toDay != a.fromDay
        ? null
        : shortHours(a.startsAt!, a.endsAt!);
    return MonthPlanning(
      month: month,
      today: page.today,
      grid: _grid,
      data: (
        planned: activities,
        meetings: const [],
        error: null,
        meetingsError: null,
      ),
      marks: [
        for (final a in activities)
          MonthMark(
            days: daysBetween(a.fromDay, a.toDay, null),
            unbroken: true,
            colors: colors(a),
            text: a.title,
            said: [
              a.title,
              ...switch (sent(a)) {
                [] => const ['personne en explo'],
                final names => names,
              },
            ].join(', '),
          ),
      ],
      bars: [
        for (final a in activities)
          (
            fromDay: a.fromDay,
            toDay: a.toDay,
            bar: EventBar(
              colors: colors(a),
              title: a.title,
              detail: [?hours(a), ...sent(a)].join(' · '),
              onTap: () => _plan(page, a),
            ),
          ),
      ],
      apart: const [],
      empty: 'Ni réunion, ni weekend, ni camp ce mois-ci.',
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
    if (!page.reads) {
      return PageBody(
        children: [
          Text(
            page.linked
                ? 'Les explos sont ouvertes aux animateurs, à la Route et au staff d’unité.'
                : 'Ton compte n’est relié à aucun membre de l’unité, le module Explos π ne sait donc pas encore qui tu es. Un administrateur le relie à ta fiche dans le mode admin, onglet « Utilisateurs ».',
          ),
        ],
      );
    }
    final theme = Theme.of(context);
    final plans = page.postes.any((poste) => poste.plans);
    Widget padded(Widget child, {double side = 16}) => Padding(
      padding: EdgeInsets.symmetric(horizontal: side),
      child: child,
    );
    Widget body(Widget Function(Widget) slide) => PlanningPage(
      onRefresh: _load,
      children: [
        for (final host in page.hosts)
          if (host.led)
            for (final part in _hosted(page, host)) padded(part),
        if (plans && page.hosts.isNotEmpty) ...[
          padded(
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Envoyer en explo',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                MonthViewButtons(
                  grid: _grid,
                  onChanged: (grid) => setState(() => _grid = grid),
                ),
              ],
            ),
          ),
          padded(
            Text(
              'Touche une réunion, un weekend ou un camp du mois pour y envoyer des pionniers, section par section.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 8),
          padded(
            MonthBar(month: _month!, today: page.today, onShow: _show),
            side: 8,
          ),
          slide(_monthPart(page)),
          const SizedBox(height: 24),
        ],
        if (page.postes.isEmpty)
          padded(
            const Padding(
              padding: EdgeInsets.only(bottom: 24),
              child: Text(
                'L’unité n’a pas de section de pionniers cette année.',
              ),
            ),
          ),
        for (final poste in page.postes) ...[
          padded(Text(poste.name, style: theme.textTheme.titleLarge)),
          if (poste.pionniers.isEmpty)
            padded(
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Aucun pionnier dans cette section cette année.'),
              ),
            ),
          for (final pionnier in poste.pionniers) padded(_card(page, pionnier)),
          const SizedBox(height: 24),
        ],
        padded(
          Text(
            'Une explo est un stage d’un pionnier dans une autre section, à des réunions, des weekends ou des camps de son calendrier, pour apprendre à animer. L’objectif : passer dans chaque branche, puis dans chaque section. Les animateurs des pionniers et le staff d’unité y envoient les pionniers depuis le calendrier ; la section qui accueille écrit ensuite comment ça s’est passé.',
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
    return plans
        ? MonthSwipe(
            month: _month!,
            onShow: _show,
            builder: (context, slide) => body(slide),
          )
        : body((child) => child);
  }
}
