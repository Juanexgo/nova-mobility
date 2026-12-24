import 'package:flutter/material.dart';

Widget buildWebMap({
  required Listenable controller,
  required Map<String, Object?> Function() configuration,
  required VoidCallback onExplore,
  required ValueChanged<String> onFailure,
  ValueChanged<List<double>>? onPick,
}) => const SizedBox.shrink();
