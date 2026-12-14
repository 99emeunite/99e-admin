import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'compta/books_screen.dart';
import 'compta/categories_screen.dart';
import 'compta/common_activities_screen.dart';
import 'compta/compta_screen.dart';

/// [pages]: by their path under the module's, each opened over the module with a back button.
typedef Module = ({
  String path,
  IconData icon,
  String name,
  Widget page,
  Map<String, Widget Function(GoRouterState route)> pages,
});

/// What a member opens from the home page, each under its own address.
final modules = <Module>[
  (
    path: '/compta',
    icon: Icons.account_balance_wallet_outlined,
    name: 'Compta',
    page: const ComptaScreen(),
    pages: {
      'categories': (_) => const CategoriesScreen(),
      'years/:yearId/activities': (route) => CommonActivitiesScreen(
        yearId: int.parse(route.pathParameters['yearId']!),
      ),
      'sections/:id/years/:yearId': (route) => BooksScreen(
        sectionId: int.parse(route.pathParameters['id']!),
        yearId: int.parse(route.pathParameters['yearId']!),
      ),
    },
  ),
];
