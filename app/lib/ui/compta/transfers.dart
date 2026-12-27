import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import 'section_bank_accounts.dart';
import 'transfer_dialog.dart';

/// Lets a treasurer enter a deposit, a withdrawal or a transfer in [books], or change or delete
/// [transfer]; true once done. A new one may start from [from], and is then saved by [add].
Future<bool> editTransfer(
  BuildContext context,
  SectionBooks books, {
  Transfer? transfer,
  TransferFields? from,
  Future<void> Function(TransferFields fields)? add,
}) async {
  final app = context.readApp;
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => TransferDialog(
      transfer: transfer,
      from: from,
      year: books.year,
      bankAccounts: books.bankAccounts,
      save: (fields) => transfer == null
          ? (add?.call(fields) ?? app.addTransfer(books.section.id, fields))
          : app.updateTransfer(transfer.id, fields),
      delete: transfer == null ? null : () => app.deleteTransfer(transfer.id),
    ),
  );
  return saved == true;
}

/// A deposit, a withdrawal or a transfer of [books]: its date and the cash or the accounts it
/// moved money between.
class TransferTile extends StatelessWidget {
  const TransferTile({
    super.key,
    required this.books,
    required this.transfer,
    required this.onTap,
  });

  final SectionBooks books;
  final Transfer transfer;
  final VoidCallback? onTap;

  String _place(int? bankAccountId) => bankAccountId == null
      ? 'Caisse'
      : accountName(
          books.bankAccounts.firstWhere((a) => a.id == bankAccountId),
        );

  @override
  Widget build(BuildContext context) {
    final f = transfer.fields;
    final label = transferLabel(transfer.kind);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const DuoIcon(DuoIcons.arrowsLeftRight),
      title: Text(f.description ?? label),
      subtitle: Text(
        [
          frDate(f.date),
          if (f.description != null) label,
          '${_place(f.fromAccountId)} → ${_place(f.toAccountId)}',
        ].join(' · '),
      ),
      trailing: Text(
        euros(f.amount),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      onTap: onTap,
    );
  }
}
