import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import 'section_bank_accounts.dart';

/// « Dépôt », « Retrait », « Transfert ».
String transferLabel(TransferKind kind) => switch (kind) {
  TransferKind.deposit => 'Dépôt',
  TransferKind.withdrawal => 'Retrait',
  TransferKind.betweenAccounts => 'Transfert',
};

/// Enters a deposit, a withdrawal or a transfer between two accounts of a section, in [year], or
/// edits [transfer]; pops true once saved or deleted. A new one starts from [from] if given.
/// [bankAccounts]: the section's, one at least.
class TransferDialog extends StatefulWidget {
  const TransferDialog({
    super.key,
    this.transfer,
    this.from,
    required this.year,
    required this.bankAccounts,
    required this.save,
    this.delete,
  });

  final Transfer? transfer;
  final TransferFields? from;
  final ScoutYear year;
  final List<BankAccount> bankAccounts;
  final Future<void> Function(TransferFields fields) save;
  final Future<void> Function()? delete;

  @override
  State<TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends State<TransferDialog> {
  late final _fields = widget.transfer?.fields ?? widget.from;
  late var _kind = _fields == null
      ? TransferKind.deposit
      : transferKindOf(_fields.fromAccountId, _fields.toAccountId);
  // A transfer is in the scout year its date falls in: a date out of it would leave the page.
  late final _first = DateTime(widget.year.startYear, 9);
  late final _last = DateTime(widget.year.startYear + 1, 8, 31);
  late var _date = _fields?.date ?? _today();
  late final _amount = TextEditingController(
    text: _fields == null ? '' : typedEuros(_fields.amount),
  );

  /// The deposit's account, the withdrawal's, or the one a transfer leaves.
  late int _account =
      _fields?.fromAccountId ??
      _fields?.toAccountId ??
      (widget.bankAccounts.where((a) => a.isDefault).firstOrNull ??
              widget.bankAccounts.first)
          .id;

  /// The account a transfer goes to.
  late int? _to = _kind == TransferKind.betweenAccounts
      ? _fields!.toAccountId
      : widget.bankAccounts.where((a) => a.id != _account).firstOrNull?.id;
  late final _description = TextEditingController(text: _fields?.description);
  var _busy = false;
  String? _error;

  DateTime _today() {
    final today = DateUtils.dateOnly(DateTime.now());
    if (today.isBefore(_first)) return _first;
    if (today.isAfter(_last)) return _last;
    return today;
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save(TransferFields fields) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.save(fields);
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
      title: 'Supprimer ce ${transferLabel(_kind).toLowerCase()} ?',
      message: 'Il disparaîtra de la comptabilité de la section.',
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

  Widget _accountField(String label, int? value, void Function(int) changed) =>
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: DropdownButtonFormField<int>(
          // Another kind's field may stand where this one was.
          key: ValueKey(label),
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [
            for (final a in widget.bankAccounts)
              DropdownMenuItem(value: a.id, child: Text(accountChoice(a))),
          ],
          onChanged: (id) => setState(() => changed(id!)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final amount = parseCents(_amount.text);
    final to = _to;
    final between = _kind == TransferKind.betweenAccounts;
    final sameAccount = between && to == _account;
    final ready =
        !_busy && amount != null && !sameAccount && (!between || to != null);
    final label = transferLabel(_kind).toLowerCase();
    return FormDialog(
      title: widget.transfer == null ? 'Nouveau $label' : 'Modifier le $label',
      save: ready
          ? () => _save((
              date: _date,
              amount: amount,
              fromAccountId: _kind == TransferKind.deposit ? null : _account,
              toAccountId: switch (_kind) {
                TransferKind.deposit => _account,
                TransferKind.withdrawal => null,
                TransferKind.betweenAccounts => to,
              },
              description: _description.text.trim().isEmpty
                  ? null
                  : _description.text.trim(),
            ))
          : null,
      children: [
        SegmentedButton<TransferKind>(
          segments: [
            for (final k in TransferKind.values)
              ButtonSegment(
                value: k,
                label: Text(transferLabel(k)),
                enabled:
                    k != TransferKind.betweenAccounts ||
                    widget.bankAccounts.length > 1,
              ),
          ],
          selected: {_kind},
          onSelectionChanged: (kinds) => setState(() => _kind = kinds.single),
        ),
        const SizedBox(height: 8),
        Text(switch (_kind) {
          TransferKind.deposit =>
            'De la caisse de la section vers l’un de ses comptes.',
          TransferKind.withdrawal =>
            'De l’un des comptes de la section vers sa caisse.',
          TransferKind.betweenAccounts =>
            'D’un compte de la section vers un autre.',
        }, style: theme.textTheme.bodySmall),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const AppIcon(AppIcons.calendarBlank),
          title: Text(frDate(_date)),
          subtitle: const Text('Date'),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _date,
              firstDate: _first,
              lastDate: _last,
            );
            if (picked != null) setState(() => _date = picked);
          },
        ),
        TextField(
          controller: _amount,
          autofocus: widget.transfer == null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Montant',
            suffixText: '€',
          ),
          onChanged: (_) => setState(() {}),
        ),
        ...switch (_kind) {
          TransferKind.deposit => [
            _accountField('Déposé sur', _account, (id) => _account = id),
          ],
          TransferKind.withdrawal => [
            _accountField('Retiré de', _account, (id) => _account = id),
          ],
          TransferKind.betweenAccounts => [
            _accountField('Depuis', _account, (id) => _account = id),
            _accountField('Vers', to, (id) => _to = id),
          ],
        },
        if (sameAccount)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Choisis deux comptes différents.',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 8),
        TextField(
          controller: _description,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Description (facultative)',
          ),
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
              icon: const AppIcon(AppIcons.trash),
              label: Text('Supprimer le $label'),
              onPressed: _busy ? null : _delete,
            ),
          ),
        ],
      ],
    );
  }
}
