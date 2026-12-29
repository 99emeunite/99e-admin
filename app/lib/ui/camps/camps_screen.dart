import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'camp_dialogs.dart';

/// The camps the member organizes, every camp for the unit staff and the administrators, and those
/// they take part in: those under way and to come, then those over. Each opens on its planning.
class CampsScreen extends StatefulWidget {
  const CampsScreen({super.key});

  @override
  State<CampsScreen> createState() => _CampsScreenState();
}

class _CampsScreenState extends State<CampsScreen> with ReloadsWhenBack {
  CampsPage? _page;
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
      final page = await context.readApp.camps();
      if (!mounted) return;
      setState(() {
        _page = page;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(int id) async {
    await context.push('/camps/$id');
    if (mounted) await _load();
  }

  Future<void> _add(CampsPage page) async {
    final id = await showDialog<int>(
      context: context,
      builder: (_) => CampDialog(
        today: page.today,
        sections: page.sections,
        decides: page.decides,
      ),
    );
    if (id != null && mounted) await _open(id);
  }

  Widget _card(CampsPage page, Camp c) {
    final theme = Theme.of(context);
    return Card.outlined(
      margin: const EdgeInsets.only(top: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(c.id),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const AppIcon(AppIcons.tent, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.name, style: theme.textTheme.titleMedium),
                    Text(
                      [campPeriod(c), ?c.place].join(' · '),
                      style: theme.textTheme.bodySmall,
                    ),
                    Text(
                      campSections(c, page.sections),
                      style: theme.textTheme.bodySmall,
                    ),
                    if (!c.organizes)
                      Text(
                        'Tu participes',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.secondary,
                        ),
                      ),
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

  @override
  Widget build(BuildContext context) {
    final page = _page;
    if (page == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    if (!page.reads && page.camps.isEmpty) {
      return PageBody(
        children: [
          Text(
            page.linked
                ? 'Les camps auxquels tu participes s’afficheront ici, une fois que leurs organisateurs t’y auront ajouté.'
                : 'Ton compte n’est relié à aucun membre de l’unité, le module Camps ne sait donc pas encore quels camps sont les tiens. Un administrateur le relie à ta fiche dans le mode admin, onglet « Utilisateurs ».',
          ),
        ],
      );
    }
    final theme = Theme.of(context);
    final toCome = [
      for (final c in page.camps)
        if (!c.toDay.isBefore(page.today)) c,
    ];
    final over = [
      for (final c in page.camps.reversed)
        if (c.toDay.isBefore(page.today)) c,
    ];
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (page.reads) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                icon: const Icon(LineIcons.plus),
                label: const Text('Nouveau camp'),
                onPressed: () => _add(page),
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (page.camps.isEmpty)
            Text(
              page.decides
                  ? 'Aucun camp pour l’instant.'
                  : 'Aucun camp pour tes sections pour l’instant.',
            ),
          for (final c in toCome) _card(page, c),
          if (over.isNotEmpty) ...[
            SizedBox(height: toCome.isEmpty ? 0 : 24),
            Text('Camps passés', style: theme.textTheme.titleLarge),
            for (final c in over) _card(page, c),
          ],
        ],
      ),
    );
  }
}
