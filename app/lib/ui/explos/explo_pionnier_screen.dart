import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../members/section_screen.dart';
import '../messages.dart';
import '../offline.dart';
import '../schedule/schedule_texts.dart';
import '../scope.dart';
import '../shell.dart';
import 'explo_part.dart';
import 'host_pill.dart';

String _branchName(Branch branch) => switch (branch) {
  Branch.baladins => 'les baladins',
  Branch.louveteaux => 'les louveteaux',
  _ => 'les éclaireurs',
};

/// The explos of a pionnier: the sections they explored, what is left to explore, then each
/// explo with its activities and what the section wrote of it.
class ExploPionnierScreen extends StatefulWidget {
  const ExploPionnierScreen({super.key, required this.personId});

  final int personId;

  @override
  State<ExploPionnierScreen> createState() => _ExploPionnierScreenState();
}

class _ExploPionnierScreenState extends State<ExploPionnierScreen>
    with ReloadsWhenBack {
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

  ExploPionnier? get _pionnier {
    for (final poste in _page?.postes ?? const <ExploPoste>[]) {
      for (final pionnier in poste.pionniers) {
        if (pionnier.id == widget.personId) return pionnier;
      }
    }
    return null;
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

  List<Widget> _body(ExplosPage page, ExploPionnier pionnier) {
    final theme = Theme.of(context);
    final hosts = {for (final host in page.hosts) host.id: host};
    final explos = [
      for (final explo in page.explos)
        if (explo.personId == pionnier.id) explo,
    ];
    return [
      DefaultTextStyle.merge(
        style: theme.textTheme.titleLarge,
        child: NameWithTotem(pionnier.name, pionnier.totem),
      ),
      Text(
        [
          for (final poste in page.postes)
            if (poste.pionniers.any((p) => p.id == pionnier.id)) poste.name,
          if (pionnier.year case final year?) '${ordinal(year)} année',
        ].join(' · '),
      ),
      if (page.hosts.isNotEmpty) ...[
        const SizedBox(height: 12),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final host in page.hosts)
              HostPill(host, state: exploStateIn(page, pionnier.id, host.id)),
          ],
        ),
        const SizedBox(height: 6),
        Text(_left(page, pionnier), style: theme.textTheme.bodySmall),
      ],
      const SizedBox(height: 24),
      Text('Explos', style: theme.textTheme.titleLarge),
      if (explos.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('Aucune explo pour l’instant.'),
        ),
      for (final explo in explos)
        ExploPart(
          explo,
          pionnier: pionnier,
          host: hosts[explo.sectionId]!,
          title: hosts[explo.sectionId]!.name,
          onChanged: _load,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final pionnier = _pionnier;
    return Scaffold(
      appBar: PageBar(title: Text(pionnier?.name ?? 'Explos')),
      body: page == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(
                children: pionnier == null
                    ? const [
                        Text(
                          'Ce membre n’est pas pionnier cette année : il n’a pas d’explo ici.',
                        ),
                      ]
                    : _body(page, pionnier),
              ),
            ),
    );
  }
}
