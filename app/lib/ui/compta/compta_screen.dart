import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/models.dart';
import '../branch_logo.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';

/// The sections whose books the member may read, by scout year: their own section's for an
/// animateur, every section's for the unit staff.
class ComptaScreen extends StatefulWidget {
  const ComptaScreen({super.key});

  @override
  State<ComptaScreen> createState() => _ComptaScreenState();
}

class _ComptaScreenState extends State<ComptaScreen> {
  List<ScoutYear>? _years;
  List<ComptaSection> _sections = [];
  var _unitTreasurer = false;
  var _linked = false;
  int? _yearId;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final got = await context.readApp.compta();
      if (!mounted) return;
      final current = scoutYearOf(DateTime.now());
      setState(() {
        _years = got.years;
        _sections = got.sections;
        _unitTreasurer = got.unitTreasurer;
        _linked = got.linked;
        if (!got.years.any((y) => y.id == _yearId)) {
          _yearId =
              (got.years.where((y) => y.startYear == current).firstOrNull ??
                      got.years.firstOrNull)
                  ?.id;
        }
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final years = _years;
    if (years == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    final theme = Theme.of(context);
    final year = years.where((y) => y.id == _yearId).firstOrNull;
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (_sections.isEmpty && !_linked) ...[
            const Text(
              'Votre compte n’est relié à aucun membre de l’unité, la Compta ne sait donc pas encore quelle section est la vôtre. Un administrateur le relie à votre fiche dans le mode admin, onglet « Utilisateurs ».',
            ),
            if (context.app.user!.isAdmin) ...[
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  icon: const Icon(Icons.link),
                  label: const Text('Relier mon compte à un membre'),
                  onPressed: () => context.go('/admin/users'),
                ),
              ),
            ],
          ] else if (_sections.isEmpty)
            const Text(
              'Vous n’avez accès à la comptabilité d’aucune section. Elle est ouverte aux animateurs de leur section et au staff d’unité.',
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final y in years)
                        ChoiceChip(
                          label: Text(y.label),
                          selected: y.id == year?.id,
                          onSelected: (_) => setState(() => _yearId = y.id),
                        ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Catégories et activités communes',
                  onSelected: context.go,
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: '/compta/categories',
                      child: Text('Catégories'),
                    ),
                    if (_unitTreasurer && year != null)
                      PopupMenuItem(
                        value: '/compta/years/${year.id}/activities',
                        child: const Text('Activités communes'),
                      ),
                  ],
                ),
              ],
            ),
            if (year == null)
              const Text(
                'Aucune année scoute pour l’instant : un administrateur les ajoute en mode admin.',
              ),
            for (final c in _sections)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: BranchLogo(c.section.branch),
                title: Text(c.section.name, style: theme.textTheme.titleMedium),
                subtitle: Text(
                  '${c.section.branch.label} · ${c.canWrite ? 'Comptable' : 'Lecture seule'}',
                ),
                trailing: year == null ? null : const Icon(Icons.chevron_right),
                onTap: year == null
                    ? null
                    : () => context.go(
                        '/compta/sections/${c.section.id}/years/${year.id}',
                      ),
              ),
          ],
        ],
      ),
    );
  }
}
