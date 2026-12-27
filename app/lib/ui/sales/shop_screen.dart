import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'articles.dart';
import 'results.dart';
import 'sell.dart';

/// A section's page in the Ventes, under tabs: selling, for its animateurs; what it sold in each
/// scout year, which its treasurers make incomes of; its articles.
class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key, required this.sectionId});

  final int sectionId;

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> with ReloadsWhenBack {
  Shop? _shop;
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
      final got = await context.readApp.shop(widget.sectionId);
      if (!mounted) return;
      setState(() {
        _shop = got;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shop = _shop;
    if (shop == null) {
      return Scaffold(
        appBar: PageBar(title: const Text('Ventes')),
        body: _error == null
            ? const Center(child: CircularProgressIndicator())
            : PageBody(children: [Text(errorText(_error!))]),
      );
    }
    final tabs = [
      if (shop.canSell)
        (name: 'Vendre', page: SellTab(shop: shop, onChanged: _load)),
      (name: 'Ventes', page: ResultsTab(shop: shop, onChanged: _load)),
      (name: 'Articles', page: ArticlesTab(shop: shop, onChanged: _load)),
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: PageBar(
          title: Text(shop.section.name),
          bottom: TabBar(tabs: [for (final t in tabs) Tab(text: t.name)]),
        ),
        body: TabBarView(children: [for (final t in tabs) t.page]),
      ),
    );
  }
}
