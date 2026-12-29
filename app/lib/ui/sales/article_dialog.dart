import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/shrink.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import 'article_image.dart';

// A dropdown cannot select null: 0 stands for no activity, and for « Autre », sent as null.
const _none = 0;

const _imageSize = 96.0;

/// The activities an article of [shop] may have: its section's, open, of the current year.
List<SalesActivity> articleActivities(Shop shop) {
  final current = shop.years.where((y) => y.current).firstOrNull;
  return [
    for (final a in shop.activities)
      if (a.yearId == current?.id && !a.closed) a,
  ];
}

/// Why [article]'s activity is no longer one it may have.
String activityIssueText(Shop shop, Article article) {
  final activity = shop.activities
      .where((a) => a.id == article.activityId)
      .firstOrNull;
  return switch (article.activityIssue!) {
    ActivityIssue.closed => 'son activité, « ${activity!.name} », est clôturée',
    ActivityIssue.otherYear =>
      'son activité, « ${activity!.name} », est de ${shop.years.firstWhere((y) => y.id == activity.yearId).label}, pas de l’année en cours',
    ActivityIssue.notListed =>
      'son activité n’est plus une activité de ${shop.section.name}',
  };
}

/// Adds an article to [shop]'s section, or edits [article]; pops true once saved.
class ArticleDialog extends StatefulWidget {
  const ArticleDialog({
    super.key,
    required this.shop,
    this.article,
    required this.save,
  });

  final Shop shop;
  final Article? article;
  final Future<void> Function(ArticleFields fields) save;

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
  late final _activities = articleActivities(widget.shop);
  late final _listIds = {
    ...switch (widget.shop.lists) {
      _ when widget.article != null => widget.article!.listIds,
      [final only] => [only.id],
      _ => const <int>[],
    },
  };
  // An activity it may no longer have is to choose again.
  late var _activityId = switch (widget.article) {
    Article(activityIssue: null, activityId: final int id) => id,
    _ => _none,
  };
  late var _categoryId = widget.article?.categoryId ?? _none;
  late var _onSale = widget.article?.onSale ?? true;

  /// The image chosen or taken away; null while the article keeps its own.
  ({Uint8List? jpeg})? _image;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _chooseImage() async {
    final app = context.readApp;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picked = await app.filePick.image();
      if (picked == null) return;
      final jpeg = await app.shrink(picked, side: maxArticleSide, color: true);
      if (!mounted) return;
      jpeg == null
          ? _error = 'Ce fichier n’est pas une image lisible.'
          : _image = (jpeg: jpeg);
    } catch (e) {
      _error = errorText(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _imageField() {
    final chosen = _image;
    final has = chosen == null
        ? widget.article?.imageId != null
        : chosen.jpeg != null;
    return Row(
      children: [
        if (has) ...[
          chosen == null
              ? ArticleImage(widget.article?.imageId, size: _imageSize)
              : ArticlePicture(chosen.jpeg, _imageSize),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                icon: const AppIcon(AppIcons.fileArrowUp),
                label: Text(has ? 'Changer l’image' : 'Importer une image'),
                onPressed: _busy || !widget.shop.driveLinked
                    ? null
                    : _chooseImage,
              ),
              if (has)
                TextButton.icon(
                  icon: const AppIcon(AppIcons.trash),
                  label: const Text('Retirer l’image'),
                  onPressed: _busy
                      ? null
                      : () => setState(() => _image = (jpeg: null)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.save((
        listIds: [..._listIds],
        name: _name.text.trim(),
        price: parseCents(_price.text)!,
        activityId: _activityId == _none ? null : _activityId,
        categoryId: _categoryId == _none ? null : _categoryId,
        onSale: _onSale,
        image: _image,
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
    final theme = Theme.of(context);
    final article = widget.article;
    final ready =
        !_busy &&
        _listIds.isNotEmpty &&
        _name.text.trim().isNotEmpty &&
        parseCents(_price.text) != null;
    return AlertDialog(
      title: Text(
        article == null
            ? 'Nouvel article de ${widget.shop.section.name}'
            : 'Modifier l’article',
      ),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            autofocus: article == null,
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
          const SizedBox(height: 8),
          Text('Dans les listes', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final l in widget.shop.lists)
                FilterChip(
                  label: Text(l.name),
                  selected: _listIds.contains(l.id),
                  onSelected: (on) => setState(
                    () => on ? _listIds.add(l.id) : _listIds.remove(l.id),
                  ),
                ),
            ],
          ),
          if (widget.shop.lists.length > 1) ...[
            const SizedBox(height: 4),
            Text(
              'L’article a le même prix dans toutes ces listes. Pour un autre prix dans une autre liste, ajoutes-y un article du même nom.',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 16),
          _imageField(),
          if (!widget.shop.driveLinked)
            Text(
              'Les images vont dans le Google Drive de l’unité, et aucun n’est relié : un administrateur en relie un dans le mode admin, sous « Connexions ».',
              style: theme.textTheme.bodySmall,
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('En vente'),
            subtitle: const Text(
              'Sinon, l’article reste ici, mais on ne peut pas le vendre.',
            ),
            value: _onSale,
            onChanged: (onSale) => setState(() => _onSale = onSale),
          ),
          const SizedBox(height: 8),
          if (article?.activityIssue != null) ...[
            Text(
              'À éditer : ${activityIssueText(widget.shop, article!)}.',
              style: TextStyle(color: theme.colorScheme.error),
            ),
            const SizedBox(height: 8),
          ],
          DropdownButtonFormField<int>(
            initialValue: _activityId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Activité'),
            items: [
              const DropdownMenuItem(value: _none, child: Text('Aucune')),
              for (final a in _activities)
                DropdownMenuItem(value: a.id, child: Text(a.name)),
            ],
            onChanged: (id) => setState(() => _activityId = id!),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: _categoryId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Catégorie'),
            items: [
              const DropdownMenuItem(value: _none, child: Text('Autre')),
              for (final c in widget.shop.categories)
                DropdownMenuItem(value: c.id, child: Text(c.name)),
            ],
            onChanged: (id) => setState(() => _categoryId = id!),
          ),
          const SizedBox(height: 8),
          Text(
            'Une vente de l’article est d’office une recette de son activité (ouverte, de l’année en cours) et de sa catégorie ; le comptable peut les changer en la validant.',
            style: theme.textTheme.bodySmall,
          ),
          if (article != null) ...[
            const SizedBox(height: 8),
            Text(
              'Les ventes déjà faites gardent le nom, le prix, l’activité et la catégorie d’alors.',
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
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
