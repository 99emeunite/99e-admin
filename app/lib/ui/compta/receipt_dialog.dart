import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../messages.dart';

/// A receipt: its photo, and the name of the place, the date and the amount, which a treasurer
/// enters with [save]; without it, to read only. Pops true once saved or deleted.
class ReceiptDialog extends StatefulWidget {
  const ReceiptDialog({
    super.key,
    required this.receipt,
    required this.photo,
    this.save,
    this.delete,
  });

  final Receipt receipt;
  final Future<Uint8List> Function() photo;
  final Future<void> Function(ReceiptFields fields)? save;
  final Future<void> Function()? delete;

  @override
  State<ReceiptDialog> createState() => _ReceiptDialogState();
}

class _ReceiptDialogState extends State<ReceiptDialog> {
  late final _fields = widget.receipt.fields;
  late final _photo = widget.photo();
  late final _name = TextEditingController(text: _fields.name);
  late final _amount = TextEditingController(
    text: _fields.amount == null ? '' : typedEuros(_fields.amount!),
  );
  late var _date = _fields.date;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save(ReceiptFields fields) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.save!(fields);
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

  Future<void> _delete() async {
    if (!await confirm(
      context,
      title: 'Supprimer ce ticket ?',
      message: 'Sa photo ira dans la corbeille du Google Drive.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await widget.delete!();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Widget _photoBox() => SizedBox(
    height: 360,
    child: FutureBuilder(
      future: _photo,
      builder: (context, photo) {
        if (photo.hasError) return Center(child: Text(errorText(photo.error!)));
        final bytes = photo.data;
        if (bytes == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return InteractiveViewer(
          maxScale: 6,
          child: Image.memory(
            bytes,
            fit: BoxFit.contain,
            semanticLabel: 'Photo du ticket',
          ),
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (widget.save == null) {
      return ScreenDialog(
        title: _fields.name ?? 'Ticket',
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _photoBox(),
            const SizedBox(height: 16),
            Text(
              [
                _fields.date == null ? 'Sans date' : frDate(_fields.date!),
                _fields.amount == null
                    ? 'sans montant'
                    : euros(_fields.amount!),
              ].join(' · '),
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
      );
    }
    final typed = _amount.text.trim();
    final amount = parseCents(typed);
    final date = _date;
    return FormDialog(
      title: 'Ticket',
      save: _busy || (typed.isNotEmpty && amount == null)
          ? null
          : () {
              final name = _name.text.trim();
              _save((
                name: name.isEmpty ? null : name,
                date: date,
                amount: amount,
              ));
            },
      children: [
        _photoBox(),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Nom',
            hintText: 'Le magasin, le fournisseur…',
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event),
          title: Text(date == null ? 'Sans date' : frDate(date)),
          subtitle: const Text('Date'),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: date ?? DateUtils.dateOnly(DateTime.now()),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (picked != null) setState(() => _date = picked);
          },
          trailing: date == null
              ? null
              : IconButton(
                  tooltip: 'Sans date',
                  icon: const Icon(Icons.clear),
                  onPressed: () => setState(() => _date = null),
                ),
        ),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Montant',
            suffixText: '€',
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        if (widget.delete != null) ...[
          const SizedBox(height: 24),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.delete_outline),
              label: const Text('Supprimer le ticket'),
              onPressed: _busy ? null : _delete,
            ),
          ),
        ],
      ],
    );
  }
}
