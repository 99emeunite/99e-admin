import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../branch_logo.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'members_screen.dart';
import 'members_year.dart';
import 'section_screen.dart';

/// The délégués and suppléants délégués of a scout year, grouped by role, each with the sections they lead.
class DelegatesScreen extends StatefulWidget {
  const DelegatesScreen({super.key, this.yearId});

  final int? yearId;

  @override
  State<DelegatesScreen> createState() => _DelegatesScreenState();
}

class _DelegatesScreenState extends State<DelegatesScreen>
    with ReloadsWhenBack {
  ScoutYear? _year;
  List<PersonInSections>? _delegates;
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
      final got = await context.readApp.delegates(widget.yearId);
      if (!mounted) return;
      setState(() {
        _year = got.year;
        _delegates = got.people;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _show(Person person) async {
    await context.push(membersPath('people/${person.id}', widget.yearId));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final delegates = _delegates;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: PageBar(title: const Text('Délégués')),
      body: delegates == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(
                children: [
                  OtherYear(_year),
                  Row(
                    children: [
                      const BranchLogo(Branch.staff),
                      const SizedBox(width: 16),
                      Expanded(child: Text(membersText(delegates.length))),
                    ],
                  ),
                  if (delegates.isEmpty) ...[
                    const SizedBox(height: 16),
                    const Text('Desk ne compte encore aucun délégué.'),
                  ],
                  for (final (function, members) in byFunction(
                    delegates,
                    (d) => d.person.functions,
                  )) ...[
                    const SizedBox(height: 16),
                    Text(
                      '$function (${members.length})',
                      style: theme.textTheme.titleSmall,
                    ),
                    for (final (:person, :sections) in members)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: NameWithTotem(person.name, person.shownTotem),
                        subtitle: Text(
                          sections.isEmpty
                              ? 'Dans aucune section'
                              : sections.join(', '),
                        ),
                        trailing: person.userName == null
                            ? null
                            : Tooltip(
                                message: 'Compte : ${person.userName}',
                                child: const AppIcon(AppIcons.userCircle),
                              ),
                        onTap: () => _show(person),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}
