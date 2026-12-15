import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../compta/edit_buttons.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
import 'article_dialog.dart';

/// The articles the section sells, at their price, which its animateurs add, change and delete.
class ArticlesTab extends StatelessWidget {
  const ArticlesTab({super.key, required this.shop, required this.onChanged});

  final Shop shop;
  final Future<void> Function() onChanged;

  Future<void> _edit(BuildContext context, [Article? article]) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ArticleDialog(
        section: shop.section,
        article: article,
        save: (name, price) => article == null
            ? app.addArticle(shop.section.id, name, price)
            : app.updateArticle(article.id, name, price),
      ),
    );
    if (saved == true) await onChanged();
  }

  Future<void> _delete(BuildContext context, Article article) async {
    if (!await confirm(
      context,
      title: 'Supprimer ${article.name} ?',
      message:
          'La section ne le vendra plus ; les ventes déjà faites le gardent.',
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

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: onChanged,
    child: PageBody(
      children: [
        if (shop.articles.isEmpty) const Text('Aucun article pour l’instant.'),
        for (final a in shop.articles)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const DuoIcon(DuoIcons.tag),
            title: Text(a.name),
            subtitle: Text(euros(a.price)),
            trailing: shop.canSell
                ? editButtons(
                    a.name,
                    () => _edit(context, a),
                    () => _delete(context, a),
                  )
                : null,
          ),
        if (shop.canSell)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(LineIcons.plus),
              label: const Text('Ajouter un article'),
              onPressed: () => _edit(context),
            ),
          ),
      ],
    ),
  );
}
