import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../data/app_state.dart';
import '../compta/edit_buttons.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
import 'article_dialog.dart';
import 'article_image.dart';

/// The section's lists, each put on sale or withdrawn at once, and their articles, on sale or not, at
/// their price, with the activity and the category their sales go into by default. Its animateurs add,
/// change and delete them.
class ArticlesTab extends StatelessWidget {
  const ArticlesTab({super.key, required this.shop, required this.onChanged});

  final Shop shop;
  final Future<void> Function() onChanged;

  Future<void> _editList(BuildContext context, [ArticleList? list]) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => NameDialog(
        title: list == null
            ? 'Nouvelle liste de ${shop.section.name}'
            : 'Modifier la liste',
        name: list?.name,
        maxLength: 60,
        save: (name) => list == null
            ? app.addList(shop.section.id, name)
            : app.updateList(list, name: name, onSale: list.onSale),
      ),
    );
    if (saved == true) await onChanged();
  }

  /// The eye, open on what is on sale, that puts [name], a list or an article, on sale or withdraws it.
  Widget _eye(
    BuildContext context,
    String name,
    bool onSale,
    Future<void> Function(AppState app, bool onSale) put,
  ) => IconButton(
    tooltip: onSale ? 'Retirer de la vente : $name' : 'Mettre en vente : $name',
    icon: AppIcon(onSale ? AppIcons.eye : AppIcons.eyeSlash),
    onPressed: () async {
      try {
        await put(context.readApp, !onSale);
      } catch (e) {
        if (context.mounted) showError(context, e);
      }
      await onChanged();
    },
  );

  Future<void> _deleteList(BuildContext context, ArticleList list) async {
    if (!await confirm(
      context,
      title: 'Supprimer la liste ${list.name} ?',
      message:
          'Ses articles restent dans leurs autres listes ; tant qu’un article n’est que dans celle-ci, elle ne se supprime pas.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!context.mounted) return;
    try {
      await context.readApp.deleteList(list.id);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
    await onChanged();
  }

  Future<void> _edit(BuildContext context, [Article? article]) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ArticleDialog(
        shop: shop,
        article: article,
        save: (fields) => article == null
            ? app.addArticle(shop.section.id, fields)
            : app.updateArticle(article.id, fields),
      ),
    );
    if (saved == true) await onChanged();
  }

  Future<void> _move(BuildContext context) async {
    final moved = await showDialog<bool>(
      context: context,
      builder: (_) => MoveArticlesDialog(shop: shop),
    );
    if (moved == true) await onChanged();
  }

  Future<void> _delete(BuildContext context, Article article) async {
    if (!await confirm(
      context,
      title: 'Supprimer ${article.name} ?',
      message: article.listIds.length > 1
          ? 'La section ne le vendra plus, dans aucune de ses ${article.listIds.length} listes ; les ventes déjà faites le gardent. Pour le retirer d’une seule liste, modifie-le.'
          : 'La section ne le vendra plus ; les ventes déjà faites le gardent.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!context.mounted) return;
    try {
      await context.readApp.deleteArticle(article.id);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
    await onChanged();
  }

  Widget _listHeader(BuildContext context, ArticleList list) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(list.name, style: Theme.of(context).textTheme.titleMedium),
    subtitle: Text(list.onSale ? 'Liste en vente' : 'Liste pas en vente'),
    trailing: shop.canSell
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _eye(
                context,
                list.name,
                list.onSale,
                (app, onSale) =>
                    app.updateList(list, name: list.name, onSale: onSale),
              ),
              editButtons(
                list.name,
                () => _editList(context, list),
                () => _deleteList(context, list),
              ),
            ],
          )
        : null,
  );

  Widget _articleTile(BuildContext context, Article a) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: ArticleImage(a.imageId),
    title: Text(a.name),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          [
            euros(a.price),
            ?activityName(shop, a.activityId),
            categoryName(shop, a.categoryId),
          ].join(' · '),
        ),
        if (!a.onSale) const Text('Pas en vente'),
        if (a.activityIssue != null)
          Text(
            'À éditer : ${activityIssueText(shop, a)}',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
    trailing: shop.canSell
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _eye(
                context,
                a.name,
                a.onSale,
                (app, onSale) => app.putArticleOnSale(a.id, onSale),
              ),
              editButtons(
                a.name,
                () => _edit(context, a),
                () => _delete(context, a),
              ),
            ],
          )
        : null,
  );

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onChanged,
      child: PageBody(
        children: [
          if (shop.lists.isEmpty)
            Text(
              shop.canSell
                  ? 'Aucune liste pour l’instant : ajoute celle où ranger tes premiers articles.'
                  : 'Aucun article pour l’instant.',
            ),
          for (final l in shop.lists) ...[
            _listHeader(context, l),
            if (!shop.articles.any((a) => a.listIds.contains(l.id)))
              const Text('Aucun article dans cette liste.'),
            for (final a in shop.articles)
              if (a.listIds.contains(l.id)) _articleTile(context, a),
            const Divider(),
          ],
          if (shop.canSell)
            Wrap(
              spacing: 8,
              children: [
                if (shop.lists.isNotEmpty)
                  TextButton.icon(
                    icon: const Icon(LineIcons.plus),
                    label: const Text('Ajouter un article'),
                    onPressed: () => _edit(context),
                  ),
                TextButton.icon(
                  icon: const Icon(LineIcons.plus),
                  label: const Text('Ajouter une liste'),
                  onPressed: () => _editList(context),
                ),
                if (shop.articles.isNotEmpty)
                  TextButton.icon(
                    icon: const AppIcon(AppIcons.arrowsLeftRight),
                    label: const Text('Changer l’activité d’articles'),
                    onPressed: () => _move(context),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// « Sans activité » for none; null for one that is no longer the section's.
String? activityName(Shop shop, int? activityId) => activityId == null
    ? 'Sans activité'
    : shop.activities.where((a) => a.id == activityId).firstOrNull?.name;

String categoryName(Shop shop, int? categoryId) => categoryId == null
    ? 'Autre'
    : shop.categories.firstWhere((c) => c.id == categoryId).name;

/// Moves the articles checked, those to edit at first, into one activity, those of a year gone
/// into the new one's; pops true once done.
class MoveArticlesDialog extends StatefulWidget {
  const MoveArticlesDialog({super.key, required this.shop});

  final Shop shop;

  @override
  State<MoveArticlesDialog> createState() => _MoveArticlesDialogState();
}

class _MoveArticlesDialogState extends State<MoveArticlesDialog> {
  late final _activities = articleActivities(widget.shop);
  late final _checked = {
    for (final a in widget.shop.articles)
      if (a.activityIssue != null) a.id,
  };
  int? _activityId;
  var _busy = false;
  String? _error;

  Future<void> _save(int activityId) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.readApp.moveArticles(widget.shop.section.id, [
        for (final a in widget.shop.articles)
          if (_checked.contains(a.id)) a.id,
      ], activityId);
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
    final shop = widget.shop;
    final activityId = _activityId;
    final current = shop.years.where((y) => y.current).firstOrNull;
    return AlertDialog(
      title: const Text('Changer l’activité d’articles'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_activities.isEmpty)
            Text(
              current == null
                  ? 'Aucune année scoute pour l’instant : un administrateur les ajoute dans Membres.'
                  : '${shop.section.name} n’a aucune activité ouverte en ${current.label}, l’année en cours : un comptable de la section l’ajoute dans la Compta.',
            )
          else
            DropdownButtonFormField<int>(
              initialValue: activityId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Activité'),
              items: [
                for (final a in _activities)
                  DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
              onChanged: (id) => setState(() => _activityId = id),
            ),
          const SizedBox(height: 8),
          for (final a in shop.articles)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _checked.contains(a.id),
              title: Text(a.name),
              subtitle: Text(
                [
                  euros(a.price),
                  for (final l in shop.lists)
                    if (a.listIds.contains(l.id)) l.name,
                  a.activityIssue != null
                      ? 'À éditer'
                      : activityName(shop, a.activityId)!,
                ].join(' · '),
                style: a.activityIssue != null
                    ? TextStyle(color: theme.colorScheme.error)
                    : null,
              ),
              onChanged: (on) => setState(
                () => on! ? _checked.add(a.id) : _checked.remove(a.id),
              ),
            ),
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
          onPressed: _busy || activityId == null || _checked.isEmpty
              ? null
              : () => _save(activityId),
          child: Text('Changer ${articlesText(_checked.length)}'),
        ),
      ],
    );
  }
}
