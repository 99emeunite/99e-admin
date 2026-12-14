import 'package:flutter/material.dart';

/// Beside a line of the books its treasurer may change.
Widget editButtons(String name, VoidCallback edit, VoidCallback delete) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    IconButton(
      tooltip: 'Modifier $name',
      icon: const Icon(Icons.edit_outlined),
      onPressed: edit,
    ),
    IconButton(
      tooltip: 'Supprimer $name',
      icon: const Icon(Icons.delete_outline),
      onPressed: delete,
    ),
  ],
);
