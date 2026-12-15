import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../messages.dart';

/// Adds an article to [section], or edits [article]; pops true once saved.
class ArticleDialog extends StatefulWidget {
  const ArticleDialog({
    super.key,
    required this.section,
    this.article,
    required this.save,
  });

  final Section section;
  final Article? article;
  final Future<void> Function(String name, int price) save;

  @override
  State<ArticleDialog> createState() => _ArticleDialogState();
}

class _ArticleDialogState extends State<ArticleDialog> {
  late final _name = TextEditingController(text: widget.article?.name);
  late final _price = TextEditingController(
    text: switch (widget.article?.price) {
      null => '',
      final price => typedEuros(price),
    },
  );
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.save(_name.text.trim(), parseCents(_price.text)!);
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
        parseCents(_price.text) != null;
    return AlertDialog(
      title: Text(
        widget.article == null
            ? 'Nouvel article de ${widget.section.name}'
            : 'Modifier l’article',
      ),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            autofocus: widget.article == null,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Nom',
              hintText: 'Calendrier',
            ),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Prix',
              suffixText: '€',
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => ready ? _save() : null,
          ),
          if (widget.article != null) ...[
            const SizedBox(height: 8),
            Text(
              'Les ventes déjà faites gardent le nom et le prix d’alors.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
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
