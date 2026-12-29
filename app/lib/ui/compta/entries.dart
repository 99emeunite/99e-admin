import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/invoice_reading.dart';
import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import 'add_receipts.dart';
import 'entry_dialog.dart';
import 'section_bank_accounts.dart';

/// Lets a treasurer enter an expense or an income in [books], [activity]'s if given, or change or
/// delete [entry], only its repayment date if the section closed its activity; true once done. A new expense
/// entered from [receipt] starts from what it says and is linked to it; one from [invoice], from what
/// was read on its file, which is sent with it; one from [bankLine], from what a statement says of
/// it, and is saved by its [add].
Future<bool> editEntry(
  BuildContext context,
  SectionBooks books,
  CategoryKind kind, {
  Entry? entry,
  Activity? activity,
  ({int id, ReceiptFields fields})? receipt,
  ({Uint8List file, InvoiceReading? read})? invoice,
  ({
    ReceiptFields fields,
    int accountId,
    Future<void> Function(EntryFields fields) add,
  })?
  bankLine,
}) async {
  final app = context.readApp;
  // Saved again after the server refused the expense, the file is not sent twice.
  Receipt? sent;
  final closedIn = entry == null
      ? null
      : books.activities
            .where(
              (a) =>
                  a.id == entry.fields.activityId &&
                  a.closedIn(books.section.id),
            )
            .firstOrNull;
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => EntryDialog(
      kind: kind,
      sectionName: books.section.name,
      yearId: books.year.id,
      entry: entry,
      closed: closedIn != null,
      activities: closedIn != null
          ? [closedIn]
          : activity == null
          ? openActivities(books)
          : [activity],
      categories: books.categories,
      bankAccounts: books.bankAccounts,
      counterparties: books.counterparties,
      totems: books.totems,
      members: books.members,
      from: receipt?.fields ?? invoice?.read?.fields ?? bankLine?.fields,
      paid: bankLine == null
          ? null
          : (on: bankLine.fields.date!, accountId: bankLine.accountId),
      invoice: invoice,
      save: bankLine != null
          ? bankLine.add
          : entry == null
          ? (fields) => app.addEntry(
              books.section.id,
              kind,
              fields,
              receiptId: receipt?.id,
            )
          : closedIn != null
          ? (fields) => app.updateRepaidOn(
              entry.id,
              fields.repaidOn,
              of: kind == CategoryKind.income
                  ? 'Recette : ${fields.description}'
                  : null,
            )
          : (fields) => app.updateEntry(entry.id, fields),
      saveInvoice: invoice == null
          ? null
          : (fields, supplier) async {
              final file = sent ??= await app.addReceipt(
                books.section.id,
                invoice.file,
                checked: (
                  name: supplier,
                  date: fields.date,
                  amount: fields.amount,
                ),
              );
              await app.addEntry(
                books.section.id,
                kind,
                fields,
                receiptId: file.id,
              );
            },
      saveForMembers:
          entry == null && bankLine == null && kind == CategoryKind.income
          ? (fields, personIds) =>
                app.addMemberIncomes(books.section.id, fields, personIds)
          : null,
      delete: entry == null || closedIn != null
          ? null
          : () => app.deleteEntry(entry.id),
    ),
  );
  return saved == true;
}

/// A treasurer's buttons to enter an expense or an income, unless [enter] is null, a deposit, a
/// withdrawal or a transfer, if [transfer] is given, and a receipt or an invoice, whichever of
/// [addReceipt] and [addInvoice] is given.
class EntryButtons extends StatelessWidget {
  const EntryButtons({
    super.key,
    required this.enter,
    this.transfer,
    this.addReceipt,
    this.addInvoice,
    this.filled = false,
  });

  final void Function(CategoryKind kind)? enter;
  final VoidCallback? transfer;
  final void Function(ReceiptSource source)? addReceipt;
  final void Function(ReceiptSource source)? addInvoice;

  /// Filled, as on the Compta's cards, rather than tonal.
  final bool filled;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, space) {
      final enter = this.enter;
      // Four labels do not fit across a phone: beside the two entries, the others keep their icon.
      final compact = enter != null && space.maxWidth < 640;
      final entries = [
        if (enter != null)
          for (final (kind, icon, text) in const [
            (CategoryKind.expense, LineIcons.minus, 'Dépense'),
            (CategoryKind.income, LineIcons.plus, 'Recette'),
          ])
            (filled ? FilledButton.icon : FilledButton.tonalIcon)(
              style: compact
                  ? FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    )
                  : null,
              icon: Icon(icon),
              // Smaller on the narrowest phones rather than broken in two.
              label: FittedBox(fit: BoxFit.scaleDown, child: Text(text)),
              onPressed: () => enter(kind),
            ),
      ];
      final others = [
        if (transfer case final transfer?)
          _button(
            compact: compact,
            filled: filled,
            icon: const AppIcon(AppIcons.arrowsLeftRight),
            text: 'Dépôt ou retrait',
            onPressed: transfer,
          ),
        if (addReceipt != null || addInvoice != null)
          _FileMenu(
            compact: compact,
            filled: filled,
            addReceipt: addReceipt,
            addInvoice: addInvoice,
          ),
      ];
      return compact
          ? Row(
              spacing: 8,
              children: [
                for (final entry in entries) Expanded(child: entry),
                ...others,
              ],
            )
          : Wrap(spacing: 8, runSpacing: 8, children: [...entries, ...others]);
    },
  );
}

/// [text] beside [icon], or under it as a tooltip when [compact]; [menu] adds the chevron of a
/// button that opens one.
Widget _button({
  required bool compact,
  required bool filled,
  required Widget icon,
  required String text,
  required VoidCallback onPressed,
  bool menu = false,
}) {
  const chevron = Icon(LineIcons.caretDown, size: 18);
  if (!compact) {
    return (filled ? FilledButton.icon : FilledButton.tonalIcon)(
      icon: icon,
      label: menu
          ? Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [Text(text), chevron],
            )
          : Text(text),
      onPressed: onPressed,
    );
  }
  return Tooltip(
    message: text,
    child: (filled ? FilledButton.new : FilledButton.tonal)(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(48, 48),
      ),
      onPressed: onPressed,
      child: menu
          ? Row(mainAxisSize: MainAxisSize.min, children: [icon, chevron])
          : icon,
    ),
  );
}

/// A treasurer's button for a new receipt or a new invoice: its menu offers each from the camera,
/// where the device has one, and from the files.
class _FileMenu extends StatelessWidget {
  const _FileMenu({
    required this.compact,
    required this.filled,
    required this.addReceipt,
    required this.addInvoice,
  });

  final bool compact;
  final bool filled;
  final void Function(ReceiptSource source)? addReceipt;
  final void Function(ReceiptSource source)? addInvoice;

  @override
  Widget build(BuildContext context) {
    final camera = context.readApp.takePhotos != null;
    const cameraIcon = AppIcon(AppIcons.camera);
    const fileIcon = AppIcon(AppIcons.fileArrowUp);
    return MenuAnchor(
      menuChildren: [
        for (final source in [
          if (camera) ReceiptSource.camera,
          ReceiptSource.files,
        ])
          for (final (what, add) in [
            ('un ticket', addReceipt),
            ('une facture', addInvoice),
          ])
            if (add != null)
              MenuItemButton(
                leadingIcon: source == ReceiptSource.camera
                    ? cameraIcon
                    : fileIcon,
                onPressed: () => add(source),
                child: Text(
                  '${source == ReceiptSource.camera ? 'Photographier' : 'Importer'} $what',
                ),
              ),
      ],
      builder: (context, menu, _) => _button(
        compact: compact,
        filled: filled,
        icon: camera ? cameraIcon : fileIcon,
        text: addInvoice == null
            ? 'Ticket'
            : addReceipt == null
            ? 'Facture'
            : 'Ticket ou facture',
        menu: true,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}

/// « Autre » for none of the unit's categories.
String categoryName(SectionBooks books, int? id) =>
    id == null ? 'Autre' : books.categories.firstWhere((c) => c.id == id).name;

/// The categories of an entry, each with its part of the amount when there are several.
String categoriesText(SectionBooks books, List<EntryLine> lines) =>
    lines.length == 1
    ? categoryName(books, lines.single.categoryId)
    : lines
          .map((l) => '${categoryName(books, l.categoryId)} ${euros(l.amount)}')
          .join(' · ');

/// « en espèces », « sur Compte 99e Unité ».
String _where(SectionBooks books, int? bankAccountId) => bankAccountId == null
    ? 'en espèces'
    : 'sur ${accountName(books.bankAccounts.firstWhere((a) => a.id == bankAccountId))}';

/// « à rembourser », « remboursée le 05/12/2026 sur Compte courant ».
String _repayment(SectionBooks books, EntryFields f) => f.repaidOn == null
    ? 'à rembourser'
    : 'remboursée le ${frDate(f.repaidOn!)} ${_where(books, f.bankAccountId)}';

/// « non payée », « non payée, échéance le 04/11/2026 », « non payée, en retard, échéance le
/// 04/11/2026 », « payée le 02/11/2026 sur Compte courant ».
String _payment(SectionBooks books, EntryFields f) => switch (f.repaidOn) {
  null => f.dueOn == null ? 'non payée' : _unpaid(f.dueOn!),
  final on => 'payée le ${frDate(on)} ${_where(books, f.bankAccountId)}',
};

String _unpaid(DateTime dueOn) =>
    'non payée, ${dueOn.isBefore(DateUtils.dateOnly(DateTime.now())) ? 'en retard, ' : ''}échéance le ${frDate(dueOn)}';

/// « Payée en espèces », « Avancée par Raksha · à rembourser », « Due par Mowgli · non payée »,
/// « Facture de Colruyt · payée le 02/11/2026 sur Compte courant ».
String howPaid(SectionBooks books, Entry entry) {
  final f = entry.fields;
  final expense = entry.kind == CategoryKind.expense;
  if (entry.invoice) {
    return 'Facture de ${entry.counterpartyName} · ${_payment(books, f)}';
  }
  return switch (entry.counterpartyName) {
    null => '${expense ? 'Payée' : 'Reçue'} ${_where(books, f.bankAccountId)}',
    final counterparty =>
      expense
          ? 'Avancée par $counterparty · ${_repayment(books, f)}'
          : 'Due par $counterparty · ${_payment(books, f)}',
  };
}

/// The date, the activity unless [withActivity] is false, and the categories of [f].
List<String> _whenAndWhat(
  SectionBooks books,
  EntryFields f, {
  required bool withActivity,
}) => withActivity
    ? [
        '${frDate(f.date)} · ${books.activities.firstWhere((a) => a.id == f.activityId).name}',
        categoriesText(books, f.categories),
      ]
    : ['${frDate(f.date)} · ${categoriesText(books, f.categories)}'];

/// The entries a treasurer ticks to move or delete them together.
class EntrySelection {
  const EntrySelection({required this.ids, required this.tick});

  /// Null until they start selecting, which a long press on an entry does.
  final Set<int>? ids;
  final void Function(List<Entry> entries, {required bool on}) tick;

  /// The server does not know yet those that wait to be sent.
  static List<Entry> among(List<Entry> entries) => [
    for (final e in entries)
      if (!e.waiting) e,
  ];
}

/// Ticks [entries] together, dashed when only some of them are; null while nothing is being selected.
Widget? _checkbox(EntrySelection? selection, List<Entry> entries) {
  final ids = selection?.ids;
  if (ids == null) return null;
  final among = EntrySelection.among(entries);
  final ticked = among.where((e) => ids.contains(e.id)).length;
  final all = among.isNotEmpty && ticked == among.length;
  return Checkbox(
    tristate: entries.length > 1,
    value: all
        ? true
        : ticked == 0
        ? false
        : null,
    onChanged: among.isEmpty ? null : (_) => selection!.tick(among, on: !all),
  );
}

/// What a tap on [entry] does: ticks it while selecting, else opens it with [edit].
VoidCallback? _onTap(
  EntrySelection? selection,
  Entry entry,
  void Function(Entry entry)? edit,
) {
  final ids = selection?.ids;
  if (ids == null) return edit == null ? null : () => edit(entry);
  return entry.waiting
      ? null
      : () => selection!.tick([entry], on: !ids.contains(entry.id));
}

/// Starts selecting with [entries].
VoidCallback? _onLongPress(EntrySelection? selection, List<Entry> entries) {
  final among = EntrySelection.among(entries);
  return selection == null || selection.ids != null || among.isEmpty
      ? null
      : () => selection.tick(among, on: true);
}

/// An expense or an income of [books]: its date, its activity unless [withActivity] is false, its
/// categories and how it was paid.
class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.books,
    required this.entry,
    required this.withActivity,
    required this.onTap,
    this.selection,
  });

  final SectionBooks books;
  final Entry entry;
  final bool withActivity;
  final VoidCallback? onTap;
  final EntrySelection? selection;

  @override
  Widget build(BuildContext context) {
    final f = entry.fields;
    final expense = entry.kind == CategoryKind.expense;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading:
          _checkbox(selection, [entry]) ??
          AppIcon(expense ? AppIcons.minusCircle : AppIcons.plusCircle),
      title: Text(f.description),
      subtitle: Text(
        [
          ..._whenAndWhat(books, f, withActivity: withActivity),
          howPaid(books, entry),
          if (entry.waiting) 'En attente d’envoi',
        ].join('\n'),
      ),
      isThreeLine: true,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (entry.receipts > 0)
            AppIcon(
              AppIcons.paperclip,
              size: 18,
              semanticLabel: entry.invoice ? 'Avec facture' : 'Avec ticket',
            ),
          Text(
            expense ? euros(-f.amount) : '+${euros(f.amount)}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ],
      ),
      onTap: onTap,
      onLongPress: _onLongPress(selection, [entry]),
    );
  }
}

/// [entries] in their order, each alone, but the incomes charged at once to members together, where
/// the first of them is.
List<List<Entry>> batchesOf(Iterable<Entry> entries) {
  final batches = <int, List<Entry>>{};
  final groups = <List<Entry>>[];
  for (final e in entries) {
    if (e.batchId case final batch?) {
      if (batches[batch] case final group?) {
        group.add(e);
        continue;
      }
      groups.add(batches[batch] = [e]);
    } else {
      groups.add([e]);
    }
  }
  return groups;
}

/// [entries] in their order, a tile each, but one for the incomes charged at once to members;
/// [edit] opens one for a treasurer, who may tick several with [selection].
List<({DateTime date, Widget tile})> entryTiles(
  SectionBooks books,
  List<Entry> entries, {
  required bool withActivity,
  required void Function(Entry entry)? edit,
  EntrySelection? selection,
}) => [
  for (final group in batchesOf(entries))
    (
      date: group.first.fields.date,
      tile: group.length == 1
          ? EntryTile(
              books: books,
              entry: group.single,
              withActivity: withActivity,
              onTap: _onTap(selection, group.single, edit),
              selection: selection,
            )
          : EntryBatch(
              books: books,
              entries: group,
              withActivity: withActivity,
              edit: edit,
              selection: selection,
            ),
    ),
];

/// The description of [entries], or when they differ what precedes « - », where the server puts what
/// is particular to each member (« Cotisation 2026-2027 - Mowgli Jungle (3) »), or « : » in the dues
/// generated before (« Cotisation 2026-2027 : animateur »).
String sharedDescription(List<Entry> entries) {
  final description = entries.first.fields.description;
  return entries.every((e) => e.fields.description == description)
      ? description
      : description.split(RegExp(' [-:] ')).first;
}

/// « 12 membres · 3 non payées », of incomes charged at once.
String batchText(List<Entry> entries) {
  final due = entries
      .where((e) => e.counterpartyName != null && e.fields.repaidOn == null)
      .length;
  return '${entries.length} membres · ${switch (due) {
    0 => 'toutes payées',
    1 => '1 non payée',
    _ => '$due non payées',
  }}';
}

/// The incomes charged at once to members of the section, on one line that opens on each of them.
class EntryBatch extends StatefulWidget {
  const EntryBatch({
    super.key,
    required this.books,
    required this.entries,
    required this.withActivity,
    required this.edit,
    required this.selection,
  });

  final SectionBooks books;
  final List<Entry> entries;
  final bool withActivity;
  final void Function(Entry entry)? edit;
  final EntrySelection? selection;

  @override
  State<EntryBatch> createState() => _EntryBatchState();
}

class _EntryBatchState extends State<EntryBatch> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final books = widget.books;
    final selection = widget.selection;
    final entries = [...widget.entries]
      // A treasurer may have taken the debtor off one of them since.
      ..sort(
        (a, b) =>
            (a.counterpartyName ?? '').compareTo(b.counterpartyName ?? ''),
      );
    final first = entries.first;
    final title = sharedDescription(entries);
    final total = entries.fold(0, (sum, e) => sum + e.fields.amount);
    final titleSmall = Theme.of(context).textTheme.titleSmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading:
              _checkbox(selection, entries) ??
              const AppIcon(AppIcons.plusCircle),
          title: Text(title),
          subtitle: Text(
            [
              ..._whenAndWhat(
                books,
                first.fields,
                withActivity: widget.withActivity,
              ),
              batchText(entries),
            ].join('\n'),
          ),
          isThreeLine: true,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('+${euros(total)}', style: titleSmall),
              Icon(_open ? LineIcons.caretUp : LineIcons.caretDown),
            ],
          ),
          onTap: () => setState(() => _open = !_open),
          onLongPress: _onLongPress(selection, entries),
        ),
        if (_open)
          for (final e in entries)
            ListTile(
              contentPadding: const EdgeInsets.only(left: 40),
              dense: true,
              leading: _checkbox(selection, [e]),
              title: Text(e.counterpartyName ?? 'Aucun débiteur'),
              subtitle: Text(
                [
                  if (e.fields.description != title)
                    e.fields.description
                        .replaceFirst('$title - ${e.counterpartyName} ', '')
                        .replaceFirst('$title : ', ''),
                  e.counterpartyName == null
                      ? 'Reçue ${_where(books, e.fields.bankAccountId)}'
                      : _payment(books, e.fields),
                ].join(' · '),
              ),
              trailing: Text('+${euros(e.fields.amount)}', style: titleSmall),
              onTap: _onTap(selection, e, widget.edit),
              onLongPress: _onLongPress(selection, [e]),
            ),
      ],
    );
  }
}

/// An income someone owes, or an expense they advanced, of any section: when, for what, where, and
/// whether they repaid it or were repaid.
class UnitEntryTile extends StatelessWidget {
  const UnitEntryTile(this.entry, {super.key, required this.onTap});

  final UnitEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final f = entry.entry.fields;
    final expense = entry.entry.kind == CategoryKind.expense;
    final status = switch ((expense, f.repaidOn)) {
      (true, null) when f.dueOn != null => 'Facture ${_unpaid(f.dueOn!)}',
      (true, final on?) when f.dueOn != null =>
        'Facture payée le ${frDate(on)}',
      (false, null) => 'Due, pas encore reçue',
      (false, final on?) => 'Reçue le ${frDate(on)}',
      (true, null) => 'Avancée, à rembourser',
      (true, final on?) => 'Remboursée le ${frDate(on)}',
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: AppIcon(expense ? AppIcons.minusCircle : AppIcons.plusCircle),
      title: Text(f.description),
      subtitle: Text(
        '${frDate(f.date)} · ${entry.activity} · ${entry.section}\n$status',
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
