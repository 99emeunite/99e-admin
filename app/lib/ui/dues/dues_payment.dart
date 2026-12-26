import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';

/// Records what [member], whose dues of [year] are generated, paid on a day: these dues, a solidarity
/// amount, [solidarity] at first, or both; or takes back what was recorded.
class PaymentDialog extends StatefulWidget {
  const PaymentDialog({
    super.key,
    required this.year,
    required this.member,
    required this.solidarity,
  });

  final ScoutYear year;
  final DuesMember member;
  final int solidarity;

  @override
  State<PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<PaymentDialog> {
  late final _amount = TextEditingController(
    text: typedEuros(widget.solidarity),
  );
  late bool _paysDues = widget.member.owes;
  var _paysSolidarity = false;
  var _date = DateUtils.dateOnly(DateTime.now());
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _record(Future<void> Function() record) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await record();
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

  Future<void> _save() {
    final app = context.readApp;
    return _record(() async {
      // Saved again after an error, the dues only take their day again.
      if (_paysDues) {
        for (final d in widget.member.dues) {
          if (d.repaidOn == null) {
            await app.updateRepaidOn(
              d.entryId,
              _date,
              of: 'Cotisation de ${widget.member.name}',
            );
          }
        }
      }
      if (_paysSolidarity) {
        await app.addSolidarity(
          widget.year.id,
          widget.member.id,
          _date,
          parseCents(_amount.text)!,
          of: widget.member.name,
        );
      }
    });
  }

  Future<void> _deleteSolidarity(SolidarityPayment p) async {
    final app = context.readApp;
    final sure = await confirm(
      context,
      title: 'Supprimer ce paiement ?',
      message:
          'La recette de ${euros(p.amount)} du ${frDate(p.paidOn)} est aussi supprimée de la Compta.',
      action: 'Supprimer',
    );
    if (sure && mounted) await _record(() => app.deleteEntry(p.entryId));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final member = widget.member;
    final paid = [
      for (final d in member.dues)
        if (d.repaidOn != null) d,
    ];
    final ready =
        !_busy &&
        (_paysDues || _paysSolidarity) &&
        (!_paysSolidarity || parseCents(_amount.text) != null);
    return FormDialog(
      title: 'Paiement de ${member.name}',
      save: ready ? _save : null,
      children: [
        if (_error != null) ...[
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 8),
        ],
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const DuoIcon(DuoIcons.calendarBlank),
          title: Text(frDate(_date)),
          subtitle: const Text('Date du paiement'),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _date,
              firstDate: DateTime(2000),
              lastDate: DateUtils.dateOnly(DateTime.now()),
            );
            if (picked != null) setState(() => _date = picked);
          },
        ),
        if (member.owes)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _paysDues,
            title: Text('Cotisation : ${euros(member.owed)}'),
            onChanged: _busy ? null : (on) => setState(() => _paysDues = on!),
          ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _paysSolidarity,
          title: const Text('Montant solidaire'),
          subtitle: const Text(
            'Une recette à part, dans la même activité que la cotisation',
          ),
          onChanged: _busy
              ? null
              : (on) => setState(() => _paysSolidarity = on!),
        ),
        if (_paysSolidarity)
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Montant solidaire reçu',
              suffixText: '€',
            ),
            onChanged: (_) => setState(() {}),
          ),
        if (paid.isNotEmpty || member.solidarity.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Déjà payé', style: theme.textTheme.titleSmall),
          for (final d in paid)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Cotisation : ${euros(d.amount)}'),
              subtitle: Text('Payée le ${frDate(d.repaidOn!)}'),
              trailing: TextButton(
                onPressed: _busy
                    ? null
                    : () => _record(
                        () => context.readApp.updateRepaidOn(
                          d.entryId,
                          null,
                          of: 'Cotisation de ${member.name}',
                        ),
                      ),
                child: const Text('Non payée'),
              ),
            ),
          for (final p in member.solidarity)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Montant solidaire : ${euros(p.amount)}'),
              subtitle: Text('Payé le ${frDate(p.paidOn)}'),
              trailing: IconButton(
                tooltip: 'Supprimer le montant solidaire',
                icon: const DuoIcon(DuoIcons.trash),
                onPressed: _busy ? null : () => _deleteSolidarity(p),
              ),
            ),
        ],
      ],
    );
  }
}
