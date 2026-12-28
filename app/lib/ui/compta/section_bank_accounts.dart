import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import 'bank_account_dialog.dart';
import 'edit_buttons.dart';

/// « Compte 99e Unité »; « Compte courant », not « Compte Compte courant ».
String accountName(BankAccount a) =>
    a.name.toLowerCase().startsWith('compte ') ? a.name : 'Compte ${a.name}';

/// « Compte 99e Unité (BE68 5390 0754 7034) », as a treasurer picks it.
String accountChoice(BankAccount a) => '${accountName(a)} (${a.spacedIban})';

/// A section's cash and bank accounts, each with what it holds on [balancesOn]; the unit staff's
/// treasurers record the accounts, and what each and the cash held at first. They and the
/// section's own open the statements of each with [openStatements], null for anyone else.
class SectionBankAccounts extends StatelessWidget {
  const SectionBankAccounts({
    super.key,
    required this.section,
    required this.accounts,
    required this.balances,
    required this.balancesOn,
    required this.cashOpeningBalance,
    required this.unitTreasurer,
    required this.openStatements,
    required this.onChanged,
  });

  final Section section;
  final List<BankAccount> accounts;

  /// The cash's under null.
  final Map<int?, int> balances;
  final DateTime balancesOn;
  final int cashOpeningBalance;
  final bool unitTreasurer;
  final void Function(BankAccount account)? openStatements;
  final Future<void> Function() onChanged;

  Future<void> _edit(BuildContext context, [BankAccount? account]) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => BankAccountDialog(
        section: section,
        account: account,
        save: (fields) => account == null
            ? app.addBankAccount(section.id, fields)
            : app.updateBankAccount(account.id, fields),
      ),
    );
    if (saved == true) await onChanged();
  }

  Future<void> _editCash(BuildContext context) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => CashDialog(
        section: section,
        openingBalance: cashOpeningBalance,
        save: (opening) => app.setCashOpeningBalance(section.id, opening),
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

  Widget _title(BuildContext context, String name, int? accountId) {
    final theme = Theme.of(context);
    final balance = balances[accountId]!;
    return Row(
      children: [
        Expanded(child: Text(name)),
        Text(
          euros(balance),
          style: theme.textTheme.titleSmall?.copyWith(
            color: balance < 0 ? theme.colorScheme.error : null,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Soldes au ${frDate(balancesOn)} : le solde initial, puis toutes les opérations enregistrées jusque-là',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const AppIcon(AppIcons.money),
        title: _title(context, 'Caisse', null),
        subtitle: Text(
          cashOpeningBalance == 0
              ? 'Espèces'
              : 'Espèces · solde initial : ${euros(cashOpeningBalance)}',
        ),
        trailing: unitTreasurer
            ? IconButton(
                tooltip: 'Modifier le solde initial de la caisse',
                icon: const AppIcon(AppIcons.pencilSimple),
                onPressed: () => _editCash(context),
              )
            : null,
      ),
      if (accounts.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('Aucun compte bancaire enregistré.'),
        ),
      for (final a in accounts)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const AppIcon(AppIcons.bank),
          title: _title(
            context,
            a.isDefault ? '${a.name} (par défaut)' : a.name,
            a.id,
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(a.spacedIban),
              Text(
                a.holder == null
                    ? 'Titulaire à indiquer'
                    : 'Titulaire : ${a.holder}',
              ),
              if (a.openingBalance != 0)
                Text('Solde initial : ${euros(a.openingBalance)}'),
              if (openStatements case final open?)
                TextButton.icon(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  icon: const AppIcon(AppIcons.listBullets),
                  label: const Text('Extraits de compte'),
                  onPressed: () => open(a),
                ),
            ],
          ),
          trailing: unitTreasurer
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!a.isDefault)
                      IconButton(
                        tooltip: 'Choisir ${a.name} par défaut',
                        icon: const AppIcon(AppIcons.star),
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
            icon: const Icon(LineIcons.plus),
            label: Text('Ajouter un compte à ${section.name}'),
            onPressed: () => _edit(context),
          ),
        ),
    ],
  );
}
