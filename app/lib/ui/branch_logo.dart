import 'package:flutter/material.dart';

import '../core/models.dart';

class BranchLogo extends StatelessWidget {
  const BranchLogo(this.branch, {super.key, this.size = 48});

  final Branch branch;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(size / 6),
      child: Image.asset(branch.logo, fit: BoxFit.contain),
    ),
  );
}
