import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../branch_logo.dart';
import '../dialogs.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';

/// The books of the sections the member may read: their own section's for an animateur, every
/// section's for the unit staff.
class ComptaScreen extends StatefulWidget {
  const ComptaScreen({super.key});

  @override
  State<ComptaScreen> createState() => _ComptaScreenState();
}

class _ComptaScreenState extends State<ComptaScreen> {
  List<ComptaSection>? _sections;
  var _canEditBankAccounts = false;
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
      setState(() {
        _sections = got.sections;
        _canEditBankAccounts = got.canEditBankAccounts;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit(Section section, [BankAccount? account]) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _BankAccountDialog(
        section: section,
        account: account,
        save: (name, iban) => account == null
            ? app.addBankAccount(section.id, name, iban)
            : app.updateBankAccount(account.id, name, iban),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete(Section section, BankAccount account) async {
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

  @override
  Widget build(BuildContext context) {
    final sections = _sections;
    if (sections == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (sections.isEmpty)
            const Text(
              'Vous n’avez accès à la comptabilité d’aucune section. Les animateurs voient celle de leur section, le staff d’unité celle de toutes, une fois leur compte relié à leur fiche de membre par un administrateur.',
            ),
          for (final c in sections) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: BranchLogo(c.section.branch),
              title: Text(c.section.name, style: theme.textTheme.titleMedium),
              subtitle: Text(
                '${c.section.branch.label} · ${c.canWrite ? 'Comptable' : 'Lecture seule'}',
              ),
            ),
            Text('Comptes bancaires', style: theme.textTheme.titleSmall),
            if (c.bankAccounts.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('Aucun compte bancaire enregistré.'),
              ),
            for (final a in c.bankAccounts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.account_balance_outlined),
                title: Text(a.name),
                subtitle: SelectableText(a.spacedIban),
                trailing: _canEditBankAccounts
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Modifier ${a.name}',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _edit(c.section, a),
                          ),
                          IconButton(
                            tooltip: 'Supprimer ${a.name}',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _delete(c.section, a),
                          ),
                        ],
                      )
                    : null,
              ),
            if (_canEditBankAccounts)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: Text('Ajouter un compte à ${c.section.name}'),
                  onPressed: () => _edit(c.section),
                ),
              ),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}

class _BankAccountDialog extends StatefulWidget {
  const _BankAccountDialog({
    required this.section,
    this.account,
    required this.save,
  });

  final Section section;
  final BankAccount? account;
  final Future<void> Function(String name, String iban) save;

  @override
  State<_BankAccountDialog> createState() => _BankAccountDialogState();
}

class _BankAccountDialogState extends State<_BankAccountDialog> {
  late final _name = TextEditingController(text: widget.account?.name);
  late final _iban = TextEditingController(text: widget.account?.spacedIban);
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _iban.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.save(_name.text.trim(), _iban.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready =
        !_busy && _name.text.trim().isNotEmpty && _iban.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text(
        widget.account == null
            ? 'Nouveau compte de ${widget.section.name}'
            : 'Modifier le compte',
      ),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            autofocus: widget.account == null,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Intitulé',
              hintText: 'Compte courant',
            ),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            controller: _iban,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'IBAN',
              hintText: 'BE00 0000 0000 0000',
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => ready ? _save() : null,
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: ready ? _save : null,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
