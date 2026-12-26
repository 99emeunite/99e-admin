import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../branch_logo.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';

/// The sections whose sales the member reads: those they lead, where they sell, first, then every
/// other for the unit staff; each with its sales waiting to be paid and to be validated.
class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> with ReloadsWhenBack {
  ({List<SalesSection> sections, bool linked})? _got;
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
      final got = await context.readApp.salesSections();
      if (!mounted) return;
      setState(() {
        _got = got;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(SalesSection s) async {
    await context.push('/sales/sections/${s.section.id}');
    await _load();
  }

  Widget _card(SalesSection s) {
    final theme = Theme.of(context);
    final waiting = [
      if (s.unpaid > 0) '${salesText(s.unpaid)} en attente de paiement',
      if (s.toValidate > 0) '${salesText(s.toValidate)} à valider',
    ];
    return Card.outlined(
      margin: const EdgeInsets.only(top: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(s),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              BranchLogo(s.section.branch, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.section.name, style: theme.textTheme.titleMedium),
                    Text(
                      '${s.section.branch.label} · ${s.canValidate
                          ? 'Comptable'
                          : s.canSell
                          ? 'Vente'
                          : 'Lecture seule'}',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (waiting.isNotEmpty)
                      Text(
                        waiting.join(' · '),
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
    final got = _got;
    if (got == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (got.sections.isEmpty && !got.linked) ...[
            const Text(
              'Votre compte n’est relié à aucun membre de l’unité, les Ventes ne savent donc pas encore quelle section est la vôtre. Un administrateur le relie à votre fiche dans le mode admin, onglet « Utilisateurs ».',
            ),
            if (context.app.user!.isAdmin) ...[
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  icon: const DuoIcon(DuoIcons.link),
                  label: const Text('Relier mon compte à un membre'),
                  onPressed: () => context.go('/admin/users'),
                ),
              ),
            ],
          ] else if (got.sections.isEmpty)
            const Text(
              'Vous n’avez accès aux ventes d’aucune section. Elles sont ouvertes aux animateurs de leur section et au staff d’unité.',
            )
          else
            for (final s in got.sections) _card(s),
        ],
      ),
    );
  }
}
