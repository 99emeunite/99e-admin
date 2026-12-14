import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../messages.dart';
import '../scope.dart';
import 'bank_account_dialog.dart';
import 'edit_buttons.dart';

/// A section's bank accounts, which the unit staff's treasurers record.
class SectionBankAccounts extends StatelessWidget {
  const SectionBankAccounts({
    super.key,
    required this.section,
    required this.accounts,
    required this.unitTreasurer,
    required this.onChanged,
  });

  final Section section;
  final List<BankAccount> accounts;
  final bool unitTreasurer;
  final Future<void> Function() onChanged;

  Future<void> _edit(BuildContext context, [BankAccount? account]) async {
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
    if (saved == true) await onChanged();
  }

  Future<void> _setDefault(BuildContext context, BankAccount account) async {
    try {
      await context.readApp.setDefaultBankAccount(account.id);
      await onChanged();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _delete(BuildContext context, BankAccount account) async {
    if (!await confirm(
      context,
      title: 'Supprimer le compte ${account.name} ?',
      message:
          'Il disparaîtra de la comptabilité de la section ${section.name}.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!context.mounted) return;
    try {
      await context.readApp.deleteBankAccount(account.id);
      await onChanged();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Comptes bancaires', style: Theme.of(context).textTheme.titleSmall),
      if (accounts.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('Aucun compte bancaire enregistré.'),
        ),
      for (final a in accounts)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.account_balance_outlined),
          title: Text(a.isDefault ? '${a.name} (par défaut)' : a.name),
          subtitle: SelectableText(a.spacedIban),
          trailing: unitTreasurer
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!a.isDefault)
                      IconButton(
                        tooltip: 'Choisir ${a.name} par défaut',
                        icon: const Icon(Icons.star_border),
                        onPressed: () => _setDefault(context, a),
                      ),
                    editButtons(
                      a.name,
                      () => _edit(context, a),
                      () => _delete(context, a),
                    ),
                  ],
                )
              : null,
        ),
      if (unitTreasurer)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.add),
            label: Text('Ajouter un compte à ${section.name}'),
            onPressed: () => _edit(context),
          ),
        ),
    ],
  );
}
