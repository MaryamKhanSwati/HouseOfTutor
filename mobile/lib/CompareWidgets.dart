import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/compare_selection_store.dart';

/// Shared colours so the Compare feature matches the existing
/// House of Tutor design used by the tutor search screens.
class CompareColors {
  CompareColors._();

  static const Color primary = Color(0xFF1E8E7E);
  static const Color darkPrimary = Color(0xFF176B60);
  static const Color background = Color(0xFFF4F6F8);
  static const Color text = Color(0xFF263238);
  static const Color highlight = Color(0xFFE6F6F1);
  static const Color warning = Color(0xFFB45309);
}

/// Small "Compare" toggle shown on every tutor card in the search
/// results (Compare Tutors - requirement 1).
class CompareToggleChip extends StatelessWidget {
  final bool selected;
  final VoidCallback? onTap;

  /// 1-based position inside the comparison list (null when the tutor
  /// is not selected).
  final int? position;

  const CompareToggleChip({
    super.key,
    required this.selected,
    required this.onTap,
    this.position,
  });

  @override
  Widget build(BuildContext context) {
    final Color background =
        selected ? CompareColors.primary : const Color(0xFFF1F4F5);
    final Color foreground =
        selected ? Colors.white : const Color(0xFF546E7A);

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected
                    ? Icons.check_box_outlined
                    : Icons.compare_arrows_rounded,
                size: 15,
                color: foreground,
              ),
              const SizedBox(width: 5),
              Text(
                selected ? 'Comparing' : 'Compare',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: foreground,
                ),
              ),
              if (selected && position != null) ...[
                const SizedBox(width: 4),
                Text(
                  '#$position',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white70,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom bar with the selected tutors and the Compare button.
///
/// Shown as soon as one tutor is picked; the button turns active when
/// [CompareSelectionStore.minTutors] tutors are selected and a clear
/// hint is displayed while only one tutor is selected
/// (Compare Tutors - requirements 2, 3, 10).
class CompareActionBar extends StatelessWidget {
  final List<Map<String, dynamic>> tutors; // raw tutor maps from the API
  final VoidCallback onCompare;
  final void Function(int tutorId) onRemove;
  final VoidCallback? onClear;

  const CompareActionBar({
    super.key,
    required this.tutors,
    required this.onCompare,
    required this.onRemove,
    this.onClear,
  });

  static const int maxTutors = CompareSelectionStore.maxTutors;
  static const int minTutors = CompareSelectionStore.minTutors;

  String _nameOf(Map<String, dynamic> tutor) {
    for (final String key in const [
      'tutor_name',
      'tutorName',
      'full_name',
      'fullName',
      'name',
    ]) {
      final dynamic value = tutor[key];

      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }

    return 'Tutor';
  }

  String _initialsOf(String name) {
    final String initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((String word) => word.isNotEmpty)
        .map((String word) => word[0])
        .take(2)
        .join()
        .toUpperCase();

    return initials.isEmpty ? 'T' : initials;
  }

  @override
  Widget build(BuildContext context) {
    final int count = tutors.length;
    final bool canCompare = count >= minTutors;
    final int missing = minTutors - count;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: Color(0xFFE3E8EA)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.compare_arrows_rounded,
                size: 18,
                color: CompareColors.primary,
              ),
              const SizedBox(width: 7),
              const Expanded(
                child: Text(
                  'Compare tutors',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: CompareColors.text,
                  ),
                ),
              ),
              Text(
                '$count / $maxTutors selected',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF607D8B),
                ),
              ),
              if (onClear != null && count > 0) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: onClear,
                  borderRadius: BorderRadius.circular(6),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Text(
                      'Clear',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: CompareColors.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (int i = 0; i < count; i++)
                _selectedTutorChip(
                  tutors[i],
                  position: i + 1,
                ),
            ],
          ),
          if (!canCompare) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.info_outline,
                  size: 14,
                  color: CompareColors.warning,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Select ${missing == 1 ? '1 more tutor' : '$missing more tutors'} '
                    'to compare side by side.',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: CompareColors.warning,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 45,
            child: ElevatedButton.icon(
              onPressed: canCompare ? onCompare : null,
              icon: const Icon(Icons.compare_arrows_rounded, size: 19),
              label: Text(
                canCompare
                    ? 'Compare $count Tutors'
                    : 'Compare (${count == 0 ? 'select 2' : 'select $missing more'})',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: CompareColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFFE0E6E8),
                disabledForegroundColor: const Color(0xFF90A4AE),
                elevation: 0,
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _selectedTutorChip(
    Map<String, dynamic> tutor, {
    required int position,
  }) {
    final String name = _nameOf(tutor);

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 4, 4),
      decoration: BoxDecoration(
        color: CompareColors.highlight,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFC9E7E0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 10,
            backgroundColor: Colors.white,
            child: Text(
              _initialsOf(name),
              style: const TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.bold,
                color: CompareColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 92),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: CompareColors.darkPrimary,
              ),
            ),
          ),
          const SizedBox(width: 2),
          InkWell(
            onTap: () => onRemove(_idOf(tutor, position)),
            borderRadius: BorderRadius.circular(20),
            child: const Padding(
              padding: EdgeInsets.all(3),
              child: Icon(
                Icons.close,
                size: 13,
                color: Color(0xFF607D8B),
              ),
            ),
          ),
        ],
      ),
    );
  }

  int _idOf(Map<String, dynamic> tutor, int fallbackPosition) {
    final dynamic raw = tutor['tutor_id'] ?? tutor['tutorId'] ?? tutor['id'];

    if (raw is num) return raw.toInt();

    return int.tryParse(raw?.toString() ?? '') ?? -fallbackPosition;
  }
}
