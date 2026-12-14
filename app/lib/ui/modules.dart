import 'package:flutter/material.dart';

import 'compta/categories_screen.dart';
import 'compta/compta_screen.dart';

/// [pages]: by their path under the module's, each opened over the module with a back button.
typedef Module = ({
  String path,
  IconData icon,
  String name,
  Widget page,
  Map<String, Widget> pages,
});

/// What a member opens from the home page, each under its own address.
const modules = <Module>[
  (
    path: '/compta',
    icon: Icons.account_balance_wallet_outlined,
    name: 'Compta',
    page: ComptaScreen(),
    pages: {'categories': CategoriesScreen()},
  ),
];
