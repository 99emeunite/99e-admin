import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';

const _parameter = 'year';

/// The address of [page] of the Membres in the scout year [yearId], the current one if null.
String membersPath(String page, int? yearId) =>
    yearId == null ? '/members/$page' : '/members/$page?$_parameter=$yearId';

/// The scout year of such an address; null for the current one.
int? yearIn(GoRouterState route) =>
    int.tryParse(route.uri.queryParameters[_parameter] ?? '');

/// Says which scout year a page of the Membres shows, unless it is the current one.
class OtherYear extends StatelessWidget {
  const OtherYear(this.year, {super.key});

  final ScoutYear? year;

  @override
  Widget build(BuildContext context) => switch (year) {
    ScoutYear(current: false, :final label) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text(
        'Année scoute $label',
        style: Theme.of(context).textTheme.titleSmall,
      ),
    ),
    _ => const SizedBox.shrink(),
  };
}
