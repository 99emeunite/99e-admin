import 'package:material_ui/material_ui.dart';

import '../core/models.dart';

/// The unit's logo, round: its rope draws a circle around the middle.
class UnitLogo extends StatelessWidget {
  const UnitLogo({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => ClipOval(
    child: Image.asset(Branch.staff.logo, width: size, height: size),
  );
}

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
