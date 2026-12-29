import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'edit_buttons.dart';

String _plural(CategoryKind kind) => switch (kind) {
  CategoryKind.expense => 'dépenses',
  CategoryKind.income => 'recettes',
};

/// The unit's categories of expenses and of income, which the unit staff's treasurers alone change.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen>
    with ReloadsWhenBack {
  List<ComptaCategory>? _categories;
  var _unitTreasurer = false;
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
      final got = await context.readApp.categories();
      if (!mounted) return;
      setState(() {
        _categories = got.categories;
        _unitTreasurer = got.unitTreasurer;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit(CategoryKind kind, [ComptaCategory? category]) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => NameDialog(
        title: category == null
            ? 'Nouvelle catégorie de ${_plural(kind)}'
            : 'Modifier la catégorie',
        name: category?.name,
        maxLength: 80,
        save: (name) => category == null
            ? app.addCategory(kind, name)
            : app.renameCategory(category.id, name),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete(ComptaCategory category) async {
    if (!await confirm(
      context,
      title: 'Supprimer la catégorie ${category.name} ?',
      message:
          'Elle disparaîtra de la liste des ${_plural(category.kind)} de l’unité.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.deleteCategory(category.id);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  List<Widget> _list(CategoryKind kind, List<ComptaCategory> all) {
    final categories = [
      for (final c in all)
        if (c.kind == kind) c,
    ];
    return [
      const SizedBox(height: 16),
      Text(switch (kind) {
        CategoryKind.expense => 'Dépenses',
        CategoryKind.income => 'Recettes',
      }, style: Theme.of(context).textTheme.titleMedium),
      if (categories.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('Aucune catégorie.'),
        ),
      for (final c in categories)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const AppIcon(AppIcons.tag),
          title: Text(c.name),
          trailing: _unitTreasurer
              ? editButtons(c.name, () => _edit(kind, c), () => _delete(c))
              : null,
        ),
      if (_unitTreasurer)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(LineIcons.plus),
            label: Text('Ajouter une catégorie de ${_plural(kind)}'),
            onPressed: () => _edit(kind),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final categories = _categories;
    return Scaffold(
      appBar: PageBar(title: const Text('Catégories')),
      body: categories == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(
                children: [
                  Text(
                    'Les catégories de dépenses et de recettes de l’unité, communes à toutes les sections et à toutes les années scoutes.${_unitTreasurer ? '' : ' Les comptables du staff d’unité les définissent.'}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  for (final kind in CategoryKind.values)
                    ..._list(kind, categories),
                ],
              ),
            ),
    );
  }
}
