import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';

/// The shirts of the branches that take pionniers in, as the pennants of the crest.
Color hostColor(Branch branch) => switch (branch) {
  Branch.baladins => const Color(0xFF33435C),
  Branch.louveteaux => const Color(0xFF1F7A54),
  _ => const Color(0xFF2E3FA6),
};

/// The best of a pionnier's explos in a section, done before planned; null without any that
/// holds an activity.
ExploState? exploStateIn(ExplosPage page, int personId, int sectionId) {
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
    final color = hostColor(host.branch);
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

/// What tells that pionniers explore a section at an activity, in the red of their shirts.
class ExploPill extends StatelessWidget {
  const ExploPill({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Des pionniers y viennent en explo',
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFB3261E),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'Explo',
        softWrap: false,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

/// A section under its name, in the colour of its branch.
class SectionPill extends StatelessWidget {
  const SectionPill(this.host, {super.key});

  final ExploHost host;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: hostColor(host.branch),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      host.name,
      softWrap: false,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: Colors.white,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
