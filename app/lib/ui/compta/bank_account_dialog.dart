import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../messages.dart';

/// What a section's cash or account held before its first operation recorded, below zero for an
/// overdraft; left empty, nothing.
Widget openingBalanceField(
  TextEditingController controller,
  VoidCallback changed, {
  bool autofocus = false,
}) => TextField(
  controller: controller,
  autofocus: autofocus,
  keyboardType: const TextInputType.numberWithOptions(
    signed: true,
    decimal: true,
  ),
  decoration: InputDecoration(
    labelText: 'Solde initial',
    suffixText: '€',
    helperText: 'Avant la première opération enregistrée',
    errorText: parseBalance(controller.text) == null
        ? 'Un montant, précédé de « - » s’il est négatif'
        : null,
  ),
  onChanged: (_) => changed(),
);

/// Records a bank account of [section], or edits [account]; pops true once saved.
class BankAccountDialog extends StatefulWidget {
  const BankAccountDialog({
    super.key,
    required this.section,
    this.account,
    required this.save,
  });

  final Section section;
  final BankAccount? account;
  final Future<void> Function(BankAccountFields fields) save;

  @override
  State<BankAccountDialog> createState() => _BankAccountDialogState();
}

class _BankAccountDialogState extends State<BankAccountDialog> {
  late final _name = TextEditingController(text: widget.account?.name);
  late final _holder = TextEditingController(text: widget.account?.holder);
  late final _iban = TextEditingController(text: widget.account?.spacedIban);
  late final _opening = TextEditingController(
    text: typedEuros(widget.account?.openingBalance ?? 0),
  );
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _holder.dispose();
    _iban.dispose();
    _opening.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.save((
        name: _name.text.trim(),
        holder: _holder.text.trim(),
        iban: _iban.text.trim(),
        openingBalance: parseBalance(_opening.text)!,
      ));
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
        !_busy &&
        _name.text.trim().isNotEmpty &&
        _holder.text.trim().isNotEmpty &&
        _iban.text.trim().isNotEmpty &&
        parseBalance(_opening.text) != null;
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
            controller: _holder,
            // A payment QR code names the beneficiary in 70 characters at most.
            maxLength: 70,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Titulaire',
              hintText: 'Unité scoute 99e',
              helperText: 'Le nom sous lequel la banque connaît le compte',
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
          ),
          openingBalanceField(_opening, () => setState(() {})),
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

/// Sets what [section]'s cash held before its first operation recorded; pops true once saved.
class CashDialog extends StatefulWidget {
  const CashDialog({
    super.key,
    required this.section,
    required this.openingBalance,
    required this.save,
  });

  final Section section;
  final int openingBalance;
  final Future<void> Function(int openingBalance) save;

  @override
  State<CashDialog> createState() => _CashDialogState();
}

class _CashDialogState extends State<CashDialog> {
  late final _opening = TextEditingController(
    text: typedEuros(widget.openingBalance),
  );
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _opening.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.save(parseBalance(_opening.text)!);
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
    final ready = !_busy && parseBalance(_opening.text) != null;
    return AlertDialog(
      title: Text('Caisse de ${widget.section.name}'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          openingBalanceField(_opening, () => setState(() {}), autofocus: true),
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
