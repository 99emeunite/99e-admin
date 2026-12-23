import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'members_screen.dart';
import 'section_screen.dart';

/// The délégués and suppléants délégués, grouped by role, each with the sections they lead.
class DelegatesScreen extends StatefulWidget {
  const DelegatesScreen({super.key});

  @override
  State<DelegatesScreen> createState() => _DelegatesScreenState();
}

class _DelegatesScreenState extends State<DelegatesScreen>
    with ReloadsWhenBack {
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
      final got = await context.readApp.delegates();
      if (!mounted) return;
      setState(() {
        _delegates = got;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _show(Person person) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => PersonDialog(person),
    );
    if (changed == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final delegates = _delegates;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Délégués')),
      body: delegates == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(
                children: [
                  Row(
                    children: [
                      const DelegatesLogo(),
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
                                child: const DuoIcon(DuoIcons.userCircle),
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

/// In place of a branch's logo: the délégués are no section of their own.
class DelegatesLogo extends StatelessWidget {
  const DelegatesLogo({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(size / 6),
      ),
      child: DuoIcon(
        DuoIcons.identificationBadge,
        color: scheme.onSecondaryContainer,
      ),
    );
  }
}
