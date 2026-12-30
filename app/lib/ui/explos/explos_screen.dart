import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../schedule/schedule_texts.dart';
import '../scope.dart';
import '../shell.dart';
import 'explo_dialogs.dart';

/// The shirts of the branches that take pionniers in, as the pennants of the crest.
Color _colorOf(Branch branch) => switch (branch) {
  Branch.baladins => const Color(0xFF33435C),
  Branch.louveteaux => const Color(0xFF1F7A54),
  _ => const Color(0xFF2E3FA6),
};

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

/// A section a pionnier is to explore: in the colour of its branch once it is, tinted while an
/// explo is planned there, an outline until then.
class HostPill extends StatelessWidget {
  const HostPill(this.host, {super.key, required this.state});

  final ExploHost host;

  /// Null without an explo there, done or to come.
  final ExploState? state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _colorOf(host.branch);
    final done = state == ExploState.done;
    return Semantics(
      label: switch (state) {
        ExploState.done => '${host.name} : explorée',
        ExploState.planned => '${host.name} : explo prévue',
        _ => '${host.name} : à explorer',
      },
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: switch (state) {
            ExploState.done => color,
            ExploState.planned => color.withValues(alpha: .18),
            _ => null,
          },
          border: Border.all(
            color: state == null ? theme.colorScheme.outlineVariant : color,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          host.name,
          softWrap: false,
          style: theme.textTheme.labelMedium?.copyWith(
            color: done
                ? Colors.white
                : state == null
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// The explos of the pionniers: for the animateurs of a section, the pionniers it takes in, then
/// each pionnier with the sections they explored, those still to explore and their explos.
class ExplosScreen extends StatefulWidget {
  const ExplosScreen({super.key});

  @override
  State<ExplosScreen> createState() => _ExplosScreenState();
}

class _ExplosScreenState extends State<ExplosScreen> with ReloadsWhenBack {
  ExplosPage? _page;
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
      final page = await context.readApp.explos();
      if (!mounted) return;
      setState(() {
        _page = page;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _plan(
    ExplosPage page,
    ExploPionnier pionnier, [
    Explo? explo,
  ]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ExploDialog(
        today: page.today,
        pionnier: pionnier,
        hosts: page.hosts,
        activities: page.activities,
        taken: {
          for (final other in page.explos)
            if (other.personId == pionnier.id && other.id != explo?.id)
              for (final m in other.meetings) ?m.activityId,
        },
        explo: explo,
      ),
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

  /// The best of a pionnier's explos in a section: done before planned.
  ExploState? _stateIn(ExplosPage page, int personId, int sectionId) {
    final states = {
      for (final e in page.explos)
        if (e.personId == personId && e.sectionId == sectionId) e.state,
    };
    return states.contains(ExploState.done)
        ? ExploState.done
        : states.contains(ExploState.planned)
        ? ExploState.planned
        : null;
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

  /// An explo under [title], the pionnier's name or the section's: its meetings, what the section
  /// wrote of it, and what the member may do with it.
  Widget _explo(
    ExplosPage page,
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
          Row(
            children: [
              Expanded(
                child: Text(
                  '$title · ${_stateLabel(explo.state)}',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              if (explo.canPlan)
                IconButton(
                  tooltip: 'Modifier l’explo',
                  visualDensity: VisualDensity.compact,
                  icon: const AppIcon(AppIcons.pencilSimple, size: 20),
                  onPressed: () => _plan(page, pionnier, explo),
                ),
            ],
          ),
          for (final m in explo.meetings)
            Text(
              '${exploWhen(m)} · ${m.title}',
              style: theme.textTheme.bodySmall,
            ),
          if (explo.state == ExploState.undated)
            Text(
              'Ses activités ont quitté le calendrier.',
              style: theme.textTheme.bodySmall,
            ),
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
  Widget _card(ExplosPage page, ExploPoste poste, ExploPionnier pionnier) {
    final theme = Theme.of(context);
    final hosts = {for (final host in page.hosts) host.id: host};
    return Card.outlined(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(pionnier.name, style: theme.textTheme.titleMedium),
            if (page.hosts.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final host in page.hosts)
                    HostPill(host, state: _stateIn(page, pionnier.id, host.id)),
                ],
              ),
              const SizedBox(height: 6),
              Text(_left(page, pionnier), style: theme.textTheme.bodySmall),
            ],
            for (final explo in page.explos)
              if (explo.personId == pionnier.id)
                _explo(
                  page,
                  pionnier,
                  hosts[explo.sectionId]!,
                  explo,
                  title: hosts[explo.sectionId]!.name,
                ),
            if (poste.plans && page.hosts.isNotEmpty) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(LineIcons.plus),
                label: const Text('Planifier une explo'),
                onPressed: () => _plan(page, pionnier),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// What a section the member leads takes in: the explos to come, and those done it has yet to
  /// write of.
  List<Widget> _hosted(ExplosPage page, ExploHost host) {
    final theme = Theme.of(context);
    final pionniers = {
      for (final poste in page.postes)
        for (final pionnier in poste.pionniers) pionnier.id: pionnier,
    };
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
                  page,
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
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          for (final host in page.hosts)
            if (host.led) ..._hosted(page, host),
          if (page.postes.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 24),
              child: Text(
                'L’unité n’a pas de section de pionniers cette année.',
              ),
            ),
          for (final poste in page.postes) ...[
            Text(poste.name, style: theme.textTheme.titleLarge),
            if (poste.pionniers.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Aucun pionnier dans cette section cette année.'),
              ),
            for (final pionnier in poste.pionniers)
              _card(page, poste, pionnier),
            const SizedBox(height: 24),
          ],
          Text(
            'Une explo est un stage d’un pionnier dans une autre section, à des réunions, des weekends ou des camps de son calendrier, pour apprendre à animer. L’objectif : passer dans chaque branche, puis dans chaque section. Les animateurs des pionniers et le staff d’unité planifient les explos ; la section qui accueille écrit ensuite comment ça s’est passé.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
