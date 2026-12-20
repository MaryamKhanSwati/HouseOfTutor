import 'package:flutter/foundation.dart';

/// Result of tapping the Compare toggle of a tutor card.
enum CompareToggleResult {
  /// The tutor was added to the comparison list.
  selected,

  /// The tutor was removed from the comparison list.
  unselected,

  /// The comparison list already holds [CompareSelectionStore.maxTutors]
  /// tutors, so the tutor could not be added.
  limitReached,
}

/// Holds the tutors the student picked for comparison.
///
/// The store is intentionally lightweight and in-memory only:
///   * no database table / column is added for this feature,
///   * the full comparison is always re-read from the API
///     (`GET api/Student/compare-tutors`) so the screen never shows
///     stale or hardcoded tutor data,
///   * it is a [ChangeNotifier] so the tutor search screen and the
///     comparison screen stay in sync when a tutor is removed.
class CompareSelectionStore extends ChangeNotifier {
  CompareSelectionStore._();

  /// Single shared instance used by every tutor search screen.
  static final CompareSelectionStore instance = CompareSelectionStore._();

  /// A student can compare a maximum of 3 tutors.
  static const int maxTutors = 3;

  /// At least 2 tutors are required to open the comparison screen.
  static const int minTutors = 2;

  int? _courseId;

  /// Insertion order is kept so the comparison columns follow the
  /// order in which the student picked the tutors.
  final Map<int, Map<String, dynamic>> _selected =
      <int, Map<String, dynamic>>{};

  int? get courseId => _courseId;

  int get count => _selected.length;

  bool get isEmpty => _selected.isEmpty;

  bool get canCompare => _selected.length >= minTutors;

  bool get isFull => _selected.length >= maxTutors;

  List<int> get tutorIds => List<int>.unmodifiable(_selected.keys);

  List<Map<String, dynamic>> get selectedTutors =>
      List<Map<String, dynamic>>.unmodifiable(_selected.values);

  /// Starts a comparison session for [courseId].
  ///
  /// Comparisons only make sense inside one course, so switching to a
  /// different course clears the previous selection.
  void startSession(int courseId) {
    if (_courseId == courseId) return;

    _courseId = courseId;

    if (_selected.isNotEmpty) {
      _selected.clear();
      notifyListeners();
    }
  }

  bool contains(int tutorId) => _selected.containsKey(tutorId);

  /// 1-based position of the tutor in the comparison list, or null.
  int? positionOf(int tutorId) {
    final int index = _selected.keys.toList().indexOf(tutorId);
    return index < 0 ? null : index + 1;
  }

  /// Adds / removes [tutorId]. Returns what happened so the caller can
  /// show the right message (e.g. the 3 tutors limit).
  CompareToggleResult toggle(int tutorId, Map<String, dynamic> tutor) {
    if (_selected.containsKey(tutorId)) {
      _selected.remove(tutorId);
      notifyListeners();
      return CompareToggleResult.unselected;
    }

    if (_selected.length >= maxTutors) {
      return CompareToggleResult.limitReached;
    }

    _selected[tutorId] = Map<String, dynamic>.from(tutor);
    notifyListeners();
    return CompareToggleResult.selected;
  }

  /// Removes a tutor (used by the Remove button on the compare screen).
  bool remove(int tutorId) {
    final bool removed = _selected.remove(tutorId) != null;

    if (removed) {
      notifyListeners();
    }

    return removed;
  }

  void clear() {
    if (_selected.isEmpty) return;

    _selected.clear();
    notifyListeners();
  }
}
