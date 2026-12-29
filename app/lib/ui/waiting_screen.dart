import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../data/api.dart';
import '../data/outbox.dart';
import 'dialogs.dart';
import 'icons.dart';
import 'messages.dart';
import 'scope.dart';
import 'shell.dart';

/// « 2 saisies », « 1 saisie ».
String entered(int count) => count == 1 ? '1 saisie' : '$count saisies';

/// What [w] is, as the member entered it.
String _what(Waiting w) {
  final s = w.shown;
  return switch (w.kind) {
    WaitingKind.sale =>
      'Vente ${s['reference']} · ${euros(s['amount'] as int)}',
    WaitingKind.salePaid =>
      'Vente ${s['number']} payée ${s['cash'] == true ? 'en espèces' : 'par virement'}',
    WaitingKind.saleOnCredit =>
      'Vente ${s['number']} à crédit : ${s['debtor']}',
    WaitingKind.saleCancelled => 'Vente ${s['number']} annulée',
    WaitingKind.counterparty => 'Tiers : ${s['name']}',
    WaitingKind.receipt => [
      s['name'] == null ? 'Ticket' : 'Ticket : ${s['name']}',
      if (s['amount'] case final int amount) euros(amount),
    ].join(' · '),
    WaitingKind.entry =>
      '${s['dueOn'] != null
          ? 'Facture'
          : s['kind'] == CategoryKind.expense.name
          ? 'Dépense'
          : 'Recette'} : ${s['description']} · ${euros(s['amount'] as int)}',
    WaitingKind.repaid => [
      s['of'] ?? 'Remboursement',
      s['repaidOn'] == null
          ? 'paiement retiré'
          : 'paiement du ${frDate(DateTime.parse(s['repaidOn'] as String))}',
    ].join(' · '),
    WaitingKind.solidarity =>
      'Montant solidaire de ${s['of']} · ${euros(s['amount'] as int)}',
  };
}

/// What the member entered that the server has not received: what waits for a connection, and what
/// the server refused, to try again or to give up.
class WaitingScreen extends StatelessWidget {
  const WaitingScreen({super.key});

  Future<void> _drop(BuildContext context, Waiting w) async {
    final app = context.readApp;
    if (await confirm(
      context,
      title: 'Abandonner cette saisie ?',
      message: '« ${_what(w)} » ne sera pas envoyée au serveur.',
      action: 'Abandonner',
    )) {
      await app.dropWaiting(w);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final theme = Theme.of(context);
    final waiting = app.waiting;
    return Scaffold(
      appBar: PageBar(title: const Text('En attente d’envoi')),
      body: PageBody(
        children: [
          Text(
            waiting.isEmpty
                ? 'Tout ce que tu as saisi est sur le serveur.'
                : 'Ces saisies sont gardées sur cet appareil. Elles partent d’elles-mêmes, dans l’ordre, dès que le serveur répond.',
          ),
          if (waiting.any((w) => w.refused == null)) ...[
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonal(
                onPressed: app.sending ? null : app.sendWaiting,
                child: Text(app.sending ? 'Envoi…' : 'Envoyer maintenant'),
              ),
            ),
          ],
          const SizedBox(height: 8),
          for (final w in waiting)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_what(w)),
              subtitle: switch (w.refused) {
                null => const Text('En attente d’envoi'),
                final refused => Text(
                  'Refusée : ${errorText(ApiException(refused['status'] as int, refused['error'] as String, refused))}',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              },
              trailing: w.refused == null
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () => app.retryWaiting(w),
                          child: const Text('Réessayer'),
                        ),
                        IconButton(
                          tooltip: 'Abandonner cette saisie',
                          icon: const AppIcon(AppIcons.trash),
                          onPressed: () => _drop(context, w),
                        ),
                      ],
                    ),
            ),
        ],
      ),
    );
  }
}
