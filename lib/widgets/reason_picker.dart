import 'package:flutter/material.dart';

import '../config.dart';

/// Optional "reason for visit" chips (tap again to clear).
class ReasonPicker extends StatelessWidget {
  const ReasonPicker({super.key, required this.selected, required this.onChanged});

  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final reason in kVisitReasons)
          ChoiceChip(
            label: Text(reason),
            selected: selected == reason,
            onSelected: (on) => onChanged(on ? reason : null),
          ),
      ],
    );
  }
}
