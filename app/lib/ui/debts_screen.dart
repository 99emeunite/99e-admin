import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/models.dart';
import 'branch_logo.dart';
import 'messages.dart';
import 'offline.dart';
import 'scope.dart';
import 'shell.dart';

/// What the member still owes each section, how to pay it, and what each still owes them.
class DebtsScreen extends StatefulWidget {
  const DebtsScreen({super.key});

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> with ReloadsWhenBack {
  List<Debt>? _debts;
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
      final debts = await context.readApp.debts();
      if (!mounted) return;
      setState(() {
        _debts = debts;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  List<Widget> _lines(String title, List<DebtLine> lines) => [
    const SizedBox(height: 12),
    Text(title, style: Theme.of(context).textTheme.titleSmall),
    for (final l in lines)
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                '${frDate(l.date)} · ${l.activity} · ${l.description}',
              ),
            ),
            const SizedBox(width: 12),
            Text(euros(l.amount)),
          ],
        ),
      ),
  ];

  Widget _card(Debt d) {
    final theme = Theme.of(context);
    final account = d.account;
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                BranchLogo(d.section.branch, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    d.section.name,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(switch (d.balance) {
              > 0 => 'Tu dois ${euros(d.balance)}',
              < 0 => 'La section te doit ${euros(-d.balance)}',
              _ => 'L’un compense l’autre : plus rien n’est dû',
            }, style: theme.textTheme.titleLarge),
            if (d.due.isNotEmpty) ..._lines('Ce que tu dois', d.due),
            if (d.owed.isNotEmpty)
              ..._lines('Ce que la section te doit', d.owed),
            if (d.balance > 0) ...[
              const SizedBox(height: 16),
              if (account == null)
                const Text(
                  'Demande au comptable de la section comment la payer : son compte n’est pas dans 99e Admin.',
                )
              else ...[
                Center(
                  // Dark on light whatever the theme: a phone's camera reads it so.
                  child: QrImageView(
                    data: d.qr!,
                    size: 200,
                    backgroundColor: Colors.white,
                    semanticsLabel: 'QR code de paiement',
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Scanne ce QR code avec l’application de ta banque, ou fais un virement :',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                SelectableText(
                  '${spaced(account.iban)}\n${account.holder}\nCommunication : ${d.name}',
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final debts = _debts;
    return Scaffold(
      appBar: PageBar(title: const Text('Ce que je dois')),
      body: debts == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(
                children: [
                  if (debts.isEmpty)
                    const Text(
                      'Tu ne dois rien à aucune section, et aucune ne te doit rien.',
                    )
                  else
                    const Padding(
                      padding: EdgeInsets.only(bottom: 16),
                      child: Text(
                        'Un paiement reste affiché ici jusqu’à ce que le comptable de la section le note.',
                      ),
                    ),
                  for (final d in debts) _card(d),
                ],
              ),
            ),
    );
  }
}
