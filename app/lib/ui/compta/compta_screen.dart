import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/models.dart';
import '../branch_logo.dart';
import '../dialogs.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
import 'activity_dialog.dart';
import 'bank_account_dialog.dart';

/// The books of the sections the member may read, by scout year and activity: their own section's
/// for an animateur, every section's for the unit staff.
class ComptaScreen extends StatefulWidget {
  const ComptaScreen({super.key});

  @override
  State<ComptaScreen> createState() => _ComptaScreenState();
}

class _ComptaScreenState extends State<ComptaScreen> {
  List<ScoutYear>? _years;
  List<Activity> _activities = [];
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
        _activities = got.activities;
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

  Future<void> _editActivity(
    ScoutYear year, {
    Section? section,
    Activity? activity,
  }) async {
    final app = context.readApp;
    final common = section == null;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ActivityDialog(
        title: activity != null
            ? 'Modifier l’activité'
            : common
            ? 'Nouvelle activité commune'
            : 'Nouvelle activité de ${section.name}',
        year: year,
        activity: activity,
        sections: common ? [for (final c in _sections) c.section] : null,
        save: (name, sectionIds) => switch ((activity, common)) {
          (null, true) => app.addCommonActivity(year.id, name, sectionIds),
          (null, false) => app.addActivity(section!.id, year.id, name),
          (final a?, true) => app.updateActivity(
            a.id,
            name,
            sectionIds: sectionIds,
          ),
          (final a?, false) => app.updateActivity(a.id, name),
        },
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _copyCommon(
    ScoutYear from,
    ScoutYear to,
    List<Activity> common,
  ) async {
    if (!await confirm(
      context,
      title: 'Recopier les activités communes de ${from.label} ?',
      message:
          '${common.map((a) => '« ${a.name} »').join(', ')} ${common.length > 1 ? 'seront ajoutées' : 'sera ajoutée'} à ${to.label}, avec les mêmes sections. Une activité dont le nom existe déjà dans l’une de ses sections en ${to.label} n’est pas recopiée.',
      action: 'Recopier',
    )) {
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final done = await context.readApp.copyCommonActivities(from.id, to.id);
      await _load();
      final n = done.copied.length;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            [
              n == 0
                  ? 'Aucune activité commune recopiée.'
                  : '$n activité${n > 1 ? 's communes recopiées' : ' commune recopiée'} dans ${to.label}.',
              if (done.kept.isNotEmpty)
                'Déjà là : ${done.kept.map((k) => '« $k »').join(', ')}.',
            ].join(' '),
          ),
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _deleteActivity(Section section, Activity activity) async {
    if (!await confirm(
      context,
      title: 'Supprimer l’activité ${activity.name} ?',
      message: activity.common
          ? 'Elle disparaîtra de la comptabilité de toutes ses sections.'
          : 'Elle disparaîtra de la comptabilité de la section ${section.name}.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.deleteActivity(activity.id);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _editBankAccount(Section section, [BankAccount? account]) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => BankAccountDialog(
        section: section,
        account: account,
        save: (name, iban) => account == null
            ? app.addBankAccount(section.id, name, iban)
            : app.updateBankAccount(account.id, name, iban),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _setDefault(BankAccount account) async {
    try {
      await context.readApp.setDefaultBankAccount(account.id);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _deleteBankAccount(Section section, BankAccount account) async {
    if (!await confirm(
      context,
      title: 'Supprimer le compte ${account.name} ?',
      message:
          'Il disparaîtra de la comptabilité de la section ${section.name}.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.deleteBankAccount(account.id);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  List<Widget> _activitiesOf(ComptaSection c, ScoutYear year) {
    final activities = [
      for (final a in _activities)
        if (a.yearId == year.id && a.sectionIds.contains(c.section.id)) a,
    ];
    return [
      Text(
        'Activités ${year.label}',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      if (activities.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('Aucune activité.'),
        ),
      for (final a in activities)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(a.common ? Icons.diversity_3_outlined : Icons.event),
          title: Text(a.name),
          subtitle: a.common ? const Text('Activité commune') : null,
          trailing: a.canEdit
              ? editButtons(
                  a.name,
                  () => _editActivity(
                    year,
                    section: a.common ? null : c.section,
                    activity: a,
                  ),
                  () => _deleteActivity(c.section, a),
                )
              : null,
        ),
      if (c.canWrite)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.add),
            label: Text('Ajouter une activité à ${c.section.name}'),
            onPressed: () => _editActivity(year, section: c.section),
          ),
        ),
    ];
  }

  List<Widget> _bankAccountsOf(ComptaSection c) => [
    Text('Comptes bancaires', style: Theme.of(context).textTheme.titleSmall),
    if (c.bankAccounts.isEmpty)
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text('Aucun compte bancaire enregistré.'),
      ),
    for (final a in c.bankAccounts)
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.account_balance_outlined),
        title: Text(a.isDefault ? '${a.name} (par défaut)' : a.name),
        subtitle: SelectableText(a.spacedIban),
        trailing: _unitTreasurer
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!a.isDefault)
                    IconButton(
                      tooltip: 'Choisir ${a.name} par défaut',
                      icon: const Icon(Icons.star_border),
                      onPressed: () => _setDefault(a),
                    ),
                  editButtons(
                    a.name,
                    () => _editBankAccount(c.section, a),
                    () => _deleteBankAccount(c.section, a),
                  ),
                ],
              )
            : null,
      ),
    if (_unitTreasurer)
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          icon: const Icon(Icons.add),
          label: Text('Ajouter un compte à ${c.section.name}'),
          onPressed: () => _editBankAccount(c.section),
        ),
      ),
  ];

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
    final previous = year == null
        ? null
        : years.where((y) => y.startYear == year.startYear - 1).firstOrNull;
    final previousCommon = [
      for (final a in _activities)
        if (a.common && a.yearId == previous?.id) a,
    ];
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
          else if (year == null)
            const Text(
              'Aucune année scoute pour l’instant : un administrateur les ajoute en mode admin.',
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final y in years)
                  ChoiceChip(
                    label: Text(y.label),
                    selected: y.id == year.id,
                    onSelected: (_) => setState(() => _yearId = y.id),
                  ),
              ],
            ),
            if (_unitTreasurer) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.add),
                      label: const Text('Nouvelle activité commune'),
                      onPressed: () => _editActivity(year),
                    ),
                    if (previousCommon.isNotEmpty)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.content_copy),
                        label: Text(
                          'Recopier les activités communes de ${previous!.label}',
                        ),
                        onPressed: () =>
                            _copyCommon(previous, year, previousCommon),
                      ),
                  ],
                ),
              ),
            ],
          ],
          if (_sections.isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.category_outlined),
                label: const Text('Catégories de dépenses et de recettes'),
                onPressed: () => context.go('/compta/categories'),
              ),
            ),
          ],
          for (final c in _sections) ...[
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: BranchLogo(c.section.branch),
              title: Text(c.section.name, style: theme.textTheme.titleMedium),
              subtitle: Text(
                '${c.section.branch.label} · ${c.canWrite ? 'Comptable' : 'Lecture seule'}',
              ),
            ),
            if (year != null) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: Text('Dépenses et recettes ${year.label}'),
                  onPressed: () => context.go(
                    '/compta/sections/${c.section.id}/years/${year.id}',
                  ),
                ),
              ),
              ..._activitiesOf(c, year),
            ],
            ..._bankAccountsOf(c),
          ],
        ],
      ),
    );
  }
}

/// Beside a line of the books its treasurer may change.
Widget editButtons(String name, VoidCallback edit, VoidCallback delete) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    IconButton(
      tooltip: 'Modifier $name',
      icon: const Icon(Icons.edit_outlined),
      onPressed: edit,
    ),
    IconButton(
      tooltip: 'Supprimer $name',
      icon: const Icon(Icons.delete_outline),
      onPressed: delete,
    ),
  ],
);
