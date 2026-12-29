import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../person_picker.dart';
import '../scope.dart';
import '../shell.dart';
import 'article_image.dart';

/// « 3 × Calendrier ».
String lineText(SaleLine l) => '${l.quantity} × ${l.name}';

/// The articles on sale of one of the section's lists, each with how many the buyer takes, the chips
/// that go from a list to another, and the button that sells what the buyer takes of them all; then the
/// sales still waiting to be paid. [onChanged] once a sale is made, paid, sold on credit or
/// cancelled.
class SellTab extends StatefulWidget {
  const SellTab({super.key, required this.shop, required this.onChanged});

  final Shop shop;
  final Future<void> Function() onChanged;

  @override
  State<SellTab> createState() => _SellTabState();
}

class _SellTabState extends State<SellTab> {
  /// By article id.
  final _quantities = <int, int>{};
  int? _listId;
  var _busy = false;

  List<Article> get _onSale {
    final lists = {
      for (final l in widget.shop.lists)
        if (l.onSale) l.id,
    };
    return [
      for (final a in widget.shop.articles)
        if (a.onSale && a.listIds.any(lists.contains)) a,
    ];
  }

  String _chipText(ArticleList list, List<Article> articles) {
    final taken = articles
        .where((a) => a.listIds.contains(list.id))
        .fold(0, (sum, a) => sum + (_quantities[a.id] ?? 0));
    return taken == 0 ? list.name : '${list.name} · $taken';
  }

  void _change(Article a, int by) => setState(() {
    final n = (_quantities[a.id] ?? 0) + by;
    n > 0 ? _quantities[a.id] = n : _quantities.remove(a.id);
  });

  Future<void> _sell() async {
    setState(() => _busy = true);
    try {
      final sale = await context.readApp.sell(widget.shop, {
        for (final a in _onSale) a.id: ?_quantities[a.id],
      });
      if (!mounted) return;
      setState(() {
        _busy = false;
        _quantities.clear();
      });
      await collect(context, sale, widget.shop.members);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showError(context, e);
    }
    await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shop = widget.shop;
    final account = shop.account;
    final articles = _onSale;
    final lists = [
      for (final l in shop.lists)
        if (l.onSale && articles.any((a) => a.listIds.contains(l.id))) l,
    ];
    final list =
        lists.where((l) => l.id == _listId).firstOrNull ?? lists.firstOrNull;
    final total = articles.fold(
      0,
      (sum, a) => sum + a.price * (_quantities[a.id] ?? 0),
    );
    final unpaid = [
      for (final s in shop.sales)
        if (!s.over) s,
    ];
    return RefreshIndicator(
      onRefresh: widget.onChanged,
      child: PageBody(
        children: [
          if (account == null)
            const Text(
              'La section n’a pas de compte bancaire : ses ventes se paient en espèces. Un comptable du staff d’unité en ajoute un dans la Compta, onglet « Banque ».',
            )
          else if (account.holder == null)
            Text(
              'Le compte « ${account.name} » n’a pas encore de titulaire : sans lui, pas de QR code, et les ventes se paient en espèces. Un comptable du staff d’unité l’indique dans la Compta, onglet « Banque ».',
            ),
          if (articles.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                shop.articles.isEmpty
                    ? 'Aucun article pour l’instant : ajoute ceux que la section vend dans l’onglet « Articles ».'
                    : 'Aucun article en vente pour l’instant : mets en vente, dans l’onglet « Articles », une liste et ceux de ses articles que la section vend.',
              ),
            ),
          if (lists.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final l in lists)
                    ChoiceChip(
                      label: Text(_chipText(l, articles)),
                      selected: l.id == list?.id,
                      onSelected: (_) => setState(() => _listId = l.id),
                    ),
                ],
              ),
            ),
          for (final a in articles.where((a) => a.listIds.contains(list?.id)))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: ArticleImage(a.imageId),
              title: Text(a.name),
              subtitle: Text(euros(a.price)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Un de moins : ${a.name}',
                    icon: const Icon(LineIcons.minus),
                    onPressed: _quantities[a.id] == null
                        ? null
                        : () => _change(a, -1),
                  ),
                  SizedBox(
                    width: 32,
                    child: Text(
                      '${_quantities[a.id] ?? 0}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Un de plus : ${a.name}',
                    icon: const Icon(LineIcons.plus),
                    onPressed: () => _change(a, 1),
                  ),
                ],
              ),
            ),
          if (articles.isNotEmpty) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const AppIcon(AppIcons.qrCode),
              label: Text(
                total == 0 ? 'Encaisser' : 'Encaisser ${euros(total)}',
              ),
              onPressed: total == 0 || _busy ? null : _sell,
            ),
          ],
          if (unpaid.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text('En attente de paiement', style: theme.textTheme.titleSmall),
            for (final s in unpaid)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const AppIcon(AppIcons.qrCode),
                title: Text(s.lines.map(lineText).join(', ')),
                subtitle: Text(
                  '${frDate(s.date)} · Vente ${s.number}${s.seller == null ? '' : ' · ${s.seller}'}${s.waiting ? ' · En attente d’envoi' : ''}',
                ),
                trailing: Text(
                  euros(s.amount),
                  style: theme.textTheme.titleSmall,
                ),
                onTap: () async {
                  await collect(context, s, shop.members);
                  await widget.onChanged();
                },
              ),
          ],
        ],
      ),
    );
  }
}

/// Shows [sale]'s payment QR code to the buyer, until the seller says it is paid, by the transfer
/// or in cash, sells it on credit to one of [members], or cancels it; closed, it waits to be paid.
Future<void> collect(
  BuildContext context,
  Sale sale,
  List<PersonSummary> members,
) => showDialog<void>(
  context: context,
  builder: (_) => PaymentDialog(sale: sale, members: members),
);

class PaymentDialog extends StatefulWidget {
  const PaymentDialog({super.key, required this.sale, required this.members});

  final Sale sale;
  final List<PersonSummary> members;

  @override
  State<PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<PaymentDialog> {
  var _busy = false;
  String? _error;

  Future<void> _do(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  Future<void> _sellOnCredit() async {
    final app = context.readApp;
    final choice = await showDialog<PersonChoice>(
      context: context,
      builder: (_) => PersonPicker(
        title: 'À crédit : à qui ?',
        intro:
            'Le membre choisi devra ${euros(widget.sale.amount)} à la section dès qu’un comptable aura validé la vente.',
        people: widget.members,
      ),
    );
    if (choice is PickedPerson) {
      await _do(() => app.sellOnCredit(widget.sale, choice.person));
    }
  }

  Future<void> _cancel() async {
    final app = context.readApp;
    if (await confirm(
      context,
      title: 'Annuler la vente ?',
      message:
          'La vente ${widget.sale.number} (${euros(widget.sale.amount)}) disparaîtra : l’acheteur ne doit pas la payer.',
      action: 'Annuler la vente',
    )) {
      await _do(() => app.cancelSale(widget.sale));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sale = widget.sale;
    final qr = sale.qr;
    final app = context.readApp;
    return ScreenDialog(
      title: 'Vente ${sale.number}',
      close: 'Fermer : la vente attend son paiement',
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              euros(sale.amount),
              textAlign: TextAlign.center,
              style: theme.textTheme.displaySmall,
            ),
            for (final l in sale.lines)
              Text(
                '${lineText(l)} · ${euros(l.price * l.quantity)}',
                textAlign: TextAlign.center,
              ),
            const SizedBox(height: 16),
            if (qr != null) ...[
              Center(
                // Dark on light whatever the theme: a banking app reads it so.
                child: QrImageView(
                  data: qr,
                  size: 240,
                  backgroundColor: Colors.white,
                  semanticsLabel: 'QR code de paiement',
                ),
              ),
              const SizedBox(height: 8),
              // « vous »: the buyer reads it, off the seller's phone.
              const Text(
                'Scannez-le avec l’application de votre banque : le virement est prérempli.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              // The holder and the IBAN, as the server writes them in the code (EPC069-12).
              if (qr.split('\n') case [
                _,
                _,
                _,
                _,
                _,
                final holder,
                final iban,
                ...,
              ])
                Text(
                  '$holder · ${spaced(iban)}\n${sale.description}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
            ] else
              Text(
                sale.bankAccountId == null
                    ? 'La section n’a pas de compte bancaire : cette vente se paie en espèces.'
                    : 'Le compte de la section n’a pas encore de titulaire : cette vente se paie en espèces.',
                textAlign: TextAlign.center,
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            const SizedBox(height: 24),
            if (qr != null) ...[
              FilledButton.icon(
                icon: const Icon(LineIcons.check),
                label: const Text('Virement reçu'),
                onPressed: _busy
                    ? null
                    : () => _do(() => app.salePaid(sale, cash: false)),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton.icon(
              icon: const AppIcon(AppIcons.money),
              label: const Text('Payé en espèces'),
              onPressed: _busy
                  ? null
                  : () => _do(() => app.salePaid(sale, cash: true)),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const AppIcon(AppIcons.user),
              label: const Text('À crédit, à un membre'),
              onPressed: _busy || widget.members.isEmpty ? null : _sellOnCredit,
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _busy ? null : _cancel,
              child: const Text('Annuler la vente'),
            ),
          ],
        ),
      ),
    );
  }
}
