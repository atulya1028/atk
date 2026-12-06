import 'package:atk/common/theme/atk_palette.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';

/// Standard clinical specializations offered for multi-choice selection.
const List<String> kDoctorSpecializations = [
  'General Practitioner',
  'Psychiatrist',
  'Addiction Specialist',
  'Clinical Psychologist',
  'Neurologist',
  'Counselor',
];

/// Parses either a JSON list (`specializations`) or comma-separated string
/// (`specialization`) into a deduplicated list of specialization labels.
List<String> parseDoctorSpecializations(
  dynamic rawList, [
  dynamic rawString,
]) {
  final source = rawList is Iterable
      ? rawList.map((e) => e?.toString() ?? '')
      : (rawString ?? rawList ?? '')
          .toString()
          .split(',');
  final seen = <String>{};
  final result = <String>[];
  for (final item in source) {
    final trimmed = item.trim();
    if (trimmed.isEmpty) continue;
    final key = trimmed.toLowerCase();
    if (seen.add(key)) {
      result.add(trimmed);
    }
  }
  return result;
}

/// Multi-choice clinical specialization selector backed by a list of strings.
class DoctorSpecializationPicker extends StatelessWidget {
  const DoctorSpecializationPicker({
    super.key,
    required this.selected,
    required this.customController,
    required this.onChanged,
    this.errorText,
    this.enabled = true,
    this.accentColor = AtkPalette.clinical,
  });

  final List<String> selected;
  final TextEditingController customController;
  final ValueChanged<List<String>> onChanged;
  final String? errorText;
  final bool enabled;
  final Color accentColor;

  void _toggleSpec(String spec) {
    final next = List<String>.from(selected);
    final idx = next.indexWhere(
      (item) => item.toLowerCase() == spec.toLowerCase(),
    );
    if (idx >= 0) {
      next.removeAt(idx);
    } else {
      next.add(spec);
    }
    onChanged(next);
  }

  void _addCustom() {
    final custom = customController.text.trim();
    if (custom.length < 2) return;
    final exists = selected.any(
      (item) => item.toLowerCase() == custom.toLowerCase(),
    );
    if (!exists) {
      onChanged([...selected, custom]);
    }
    customController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final allOptions = <String>[
      ...kDoctorSpecializations,
      for (final item in selected)
        if (!kDoctorSpecializations.any(
          (std) => std.toLowerCase() == item.toLowerCase(),
        ))
          item,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: allOptions.map((spec) {
            final isSelected = selected.any(
              (item) => item.toLowerCase() == spec.toLowerCase(),
            );
            return FilterChip(
              label: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(spec, softWrap: true),
              ),
              selected: isSelected,
              elevation: 0,
              pressElevation: 0,
              surfaceTintColor: Colors.transparent,
              checkmarkColor: Colors.white,
              selectedColor: accentColor,
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                fontSize: 12,
                color: isSelected ? Colors.white : Colors.grey.shade800,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: isSelected ? accentColor : Colors.grey.shade300,
                ),
              ),
              onSelected: enabled ? (_) => _toggleSpec(spec) : null,
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: customController,
                enabled: enabled,
                decoration: const InputDecoration(
                  hintText: 'Add another specialization (optional)',
                  isDense: true,
                ),
                onSubmitted: enabled ? (_) => _addCustom() : null,
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: enabled ? _addCustom : null,
              icon: const AtkCopyableIcon(LucideIcons.plus, size: 16),
              label: const Text('Add'),
            ),
          ],
        ),
        if (errorText != null) ...[
          const SizedBox(height: 6),
          Text(
            errorText!,
            style: TextStyle(
              color: Colors.red.shade700,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }
}
