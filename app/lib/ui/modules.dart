import 'package:flutter/material.dart';

import 'compta/compta_screen.dart';

typedef Module = ({String path, IconData icon, String name, Widget page});

/// What a member opens from the home page, each under its own address.
const modules = <Module>[
  (
    path: '/compta',
    icon: Icons.account_balance_wallet_outlined,
    name: 'Compta',
    page: ComptaScreen(),
  ),
];
