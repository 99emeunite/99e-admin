import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/search.dart';
import '../icons.dart';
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
import '../scope.dart';
import '../search_field.dart';
import '../shell.dart';
import 'explo_dialogs.dart';
import 'explo_part.dart';
import 'host_pill.dart';

/// The explos of the pionniers: for the animateurs of a section, the pionniers it takes in; for
/// who plans, the month's meetings, weekends and camps, each to send pionniers to; then the
/// pionniers, searched by name and by totem, each with the sections they explored and opening on
/// their explos.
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

  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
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

  Future<void> _open(ExploPionnier pionnier) async {
    await context.push('/explos/people/${pionnier.id}');
    if (mounted) await _load();
  }

  /// A pionnier at a glance: their totem, their year and the sections as pills; a tap opens their
  /// explos.
  Widget _card(ExplosPage page, ExploPionnier pionnier) {
    final theme = Theme.of(context);
    return Card.outlined(
      margin: const EdgeInsets.only(top: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(pionnier),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DefaultTextStyle.merge(
                      style: theme.textTheme.titleMedium,
                      child: NameWithTotem(pionnier.name, pionnier.totem),
                    ),
                    if (pionnier.year case final year?)
                      Text(
                        '${ordinal(year)} année',
                        style: theme.textTheme.bodySmall,
                      ),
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
                    ],
                  ],
                ),
              ),
              const Icon(LineIcons.caretRight),
            ],
          ),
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
                ExploPart(
                  explo,
                  pionnier: pionniers[explo.personId]!,
                  host: host,
                  title: pionniers[explo.personId]!.name,
                  onChanged: _load,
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
    // Who explores each section there, the youngest branch first.
    List<(ExploHost, String)> sent(ExploActivity a) {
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
            (host, names.join(', ')),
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
                final sections => [
                  for (final (host, names) in sections) '${host.name} : $names',
                ],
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
              detail: hours(a) ?? '',
              action: 'Planifier',
              onTap: () => _plan(page, a),
              details: switch (sent(a)) {
                [] => null,
                final sections => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    for (final (host, names) in sections)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [
                          SectionPill(host),
                          Expanded(child: Text(names)),
                        ],
                      ),
                  ],
                ),
              },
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
    List<ExploPionnier> shown(ExploPoste poste) => [
      for (final p in poste.pionniers)
        if (matches([p.name, ?p.totem].join(' '), _search.text)) p,
    ];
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
        if (page.postes.any((poste) => poste.pionniers.isNotEmpty)) ...[
          padded(
            SearchField(
              _search,
              label: 'Rechercher un pionnier par nom ou par totem',
              onChanged: () => setState(() {}),
            ),
          ),
          const SizedBox(height: 16),
          if (!page.postes.any((poste) => shown(poste).isNotEmpty))
            padded(
              const Padding(
                padding: EdgeInsets.only(bottom: 24),
                child: Text('Aucun pionnier ne correspond.'),
              ),
            ),
        ],
        for (final poste in page.postes)
          if (poste.pionniers.isEmpty || shown(poste).isNotEmpty) ...[
            padded(Text(poste.name, style: theme.textTheme.titleLarge)),
            if (poste.pionniers.isEmpty)
              padded(
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('Aucun pionnier dans cette section cette année.'),
                ),
              ),
            for (final pionnier in shown(poste)) padded(_card(page, pionnier)),
            const SizedBox(height: 24),
          ],
        padded(
          Text(
            'Une explo est un stage d’un pionnier dans une autre section, à des réunions, des weekends ou des camps de son calendrier, pour apprendre à animer. L’objectif : passer dans chaque branche, puis dans chaque section. Les animateurs des pionniers et le staff d’unité y envoient les pionniers depuis le calendrier ; la section qui accueille écrit ensuite comment ça s’est passé. Touche un pionnier pour voir ses explos et les retours.',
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
