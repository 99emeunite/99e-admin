import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../messages.dart';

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
  final Future<void> Function(String name, String iban) save;

  @override
  State<BankAccountDialog> createState() => _BankAccountDialogState();
}

class _BankAccountDialogState extends State<BankAccountDialog> {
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
