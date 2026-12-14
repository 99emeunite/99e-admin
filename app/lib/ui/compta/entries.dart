import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../scope.dart';
import 'entry_dialog.dart';

/// Lets a treasurer enter an expense or an income in [books], or change or delete [entry]; true
/// once done.
Future<bool> editEntry(
  BuildContext context,
  SectionBooks books,
  CategoryKind kind, [
  Entry? entry,
]) async {
  final app = context.readApp;
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => EntryDialog(
      kind: kind,
      entry: entry,
      activities: books.activities,
      categories: books.categories,
      bankAccounts: books.bankAccounts,
      counterparties: books.counterparties,
      save: (fields) => entry == null
          ? app.addEntry(books.section.id, kind, fields)
          : app.updateEntry(entry.id, fields),
      delete: entry == null ? null : () => app.deleteEntry(entry.id),
    ),
  );
  return saved == true;
}

/// An expense or an income of [books]: its date, activity, categories and how it was paid.
class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.books,
    required this.entry,
    required this.onTap,
  });

  final SectionBooks books;
  final Entry entry;
  final VoidCallback? onTap;

  String _categoriesText(List<EntryLine> lines) {
    String name(int? id) => id == null
        ? 'Autre'
        : books.categories.firstWhere((c) => c.id == id).name;
    return lines.length == 1
        ? name(lines.single.categoryId)
        : lines
              .map((l) => '${name(l.categoryId)} ${euros(l.amount)}')
              .join(' · ');
  }

  /// « en espèces », « sur Compte courant ».
  String _where(int? bankAccountId) => bankAccountId == null
      ? 'en espèces'
      : 'sur ${books.bankAccounts.firstWhere((a) => a.id == bankAccountId).name}';

  @override
  Widget build(BuildContext context) {
    final f = entry.fields;
    final expense = entry.kind == CategoryKind.expense;
    final activity = books.activities.firstWhere((a) => a.id == f.activityId);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        expense ? Icons.remove_circle_outline : Icons.add_circle_outline,
      ),
      title: Text(f.description),
      subtitle: Text(
        [
          '${frDate(f.date)} · ${activity.name}',
          _categoriesText(f.categories),
          if (entry.counterpartyName case final counterparty?)
            '${expense ? 'Avancée' : 'Due'} par $counterparty · ${f.repaidOn == null ? 'à rembourser' : 'remboursée le ${frDate(f.repaidOn!)} ${_where(f.bankAccountId)}'}'
          else
            '${expense ? 'Payée' : 'Reçue'} ${_where(f.bankAccountId)}',
        ].join('\n'),
      ),
      isThreeLine: true,
      trailing: Text(
        expense ? euros(-f.amount) : '+${euros(f.amount)}',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      onTap: onTap,
    );
  }
}
