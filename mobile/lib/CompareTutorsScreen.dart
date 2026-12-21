import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:house_of_tutor/CompareWidgets.dart';
import 'package:house_of_tutor/TutorMyProfile.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/compare_selection_store.dart';

/// ------------------------------------------------------------------
/// MODEL
/// ------------------------------------------------------------------

/// One tutor column of the comparison table.
///
/// Every field comes from the API (`GET api/Student/compare-tutors`)
/// which reads real rows from Tutor / Users / Tutor_Course /
/// Tutor_Course_Rate / Feedback. Nothing here is hardcoded.
class CompareTutor {
  final int tutorId;
  final String name;

  /// The database has no profile-picture column, so a null value keeps
  /// the initials avatar that the rest of the app already uses.
  final String? profilePictureUrl;

  final String? qualification;
  final int? experience;
  final double? hourlyRate;
  final String? location;

  final double? distanceKm;
  final int? travelTimeMinutes;
  final bool isLocationAvailable;

  final double averageRating;
  final int totalReviews;

  final String? institute;
  final String? grade;
  final String? teachingMode;
  final bool labCompleted;
  final String? tutorStatus;

  const CompareTutor({
    required this.tutorId,
    required this.name,
    this.profilePictureUrl,
    this.qualification,
    this.experience,
    this.hourlyRate,
    this.location,
    this.distanceKm,
    this.travelTimeMinutes,
    this.isLocationAvailable = false,
    this.averageRating = 0,
    this.totalReviews = 0,
    this.institute,
    this.grade,
    this.teachingMode,
    this.labCompleted = false,
    this.tutorStatus,
  });

  factory CompareTutor.fromJson(Map<String, dynamic> json) {
    return CompareTutor(
      tutorId: _asInt(json['tutor_id'] ?? json['tutorId']) ?? 0,
      name: _asText(
        json['tutor_name'] ?? json['tutorName'] ?? json['name'],
        'Tutor',
      ),
      profilePictureUrl: _asNullableText(json['profile_picture_url']),
      qualification: _asNullableText(json['qualification']),
      experience: _asInt(json['experience']),
      hourlyRate: _asDouble(json['hourly_rate'] ?? json['hourlyRate']),
      location: _asNullableText(json['location']),
      distanceKm: _asDouble(
        json['distance_km'] ??
            json['distance'] ??
            json['straight_line_distance_km'],
      ),
      travelTimeMinutes: _asInt(
        json['travel_time_minutes'] ?? json['travelTimeMinutes'],
      ),
      isLocationAvailable: json['is_location_available'] == true,
      averageRating: _asDouble(json['average_rating']) ?? 0,
      totalReviews: _asInt(json['total_reviews']) ?? 0,
      institute: _asNullableText(json['institute']),
      grade: _asNullableText(json['grade']),
      teachingMode: _asNullableText(json['teaching_mode']),
      labCompleted: json['lab_completed'] == true,
      tutorStatus: _asNullableText(json['tutor_status']),
    );
  }

  String get initials {
    final String value = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((String word) => word.isNotEmpty)
        .map((String word) => word[0])
        .take(2)
        .join()
        .toUpperCase();

    return value.isEmpty ? 'T' : value;
  }

  String get qualificationText => qualification ?? 'Not provided';

  String get experienceText =>
      experience == null ? 'Not provided' : '$experience year(s)';

  String get feeText {
    if (hourlyRate == null) return 'Not provided';

    final bool wholeNumber = hourlyRate == hourlyRate!.roundToDouble();
    final String amount = wholeNumber
        ? hourlyRate!.toStringAsFixed(0)
        : hourlyRate!.toStringAsFixed(2);

    return 'Rs. $amount / hour';
  }

  String get ratingText =>
      totalReviews == 0 ? 'No reviews yet' : averageRating.toStringAsFixed(1);

  String get reviewsText => totalReviews == 0 ? '0 reviews' : '$totalReviews reviews';

  String get locationText =>
      (location == null || location!.trim().isEmpty)
          ? 'Location unavailable'
          : location!.trim();

  String get distanceText {
    if (distanceKm == null) return '';

    final String km = distanceKm!.toStringAsFixed(1);

    if (travelTimeMinutes == null) return '$km km away';

    return '$km km • $travelTimeMinutes min drive';
  }

  String get labText => labCompleted ? 'Completed' : 'Not confirmed';

  String get modeText =>
      (teachingMode == null || teachingMode!.trim().isEmpty)
          ? 'Not provided'
          : teachingMode!;
}

dynamic _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value == null) return null;
  return int.tryParse(value.toString().trim());
}

double? _asDouble(dynamic value) {
  if (value is num) return value.toDouble();
  if (value == null) return null;
  return double.tryParse(value.toString().trim());
}

String _asText(dynamic value, String fallback) {
  final String? text = _asNullableText(value);
  return text ?? fallback;
}

String? _asNullableText(dynamic value) {
  if (value == null) return null;

  final String text = value.toString().trim();

  if (text.isEmpty || text.toLowerCase() == 'null') return null;

  return text;
}

/// ------------------------------------------------------------------
/// DIFFERENCE HIGHLIGHTS
/// ------------------------------------------------------------------

/// Works out which tutor wins each important attribute so the row can
/// be highlighted (Compare Tutors - requirement 7).
class CompareHighlights {
  final int? cheapestTutorId;
  final int? mostExperiencedTutorId;
  final int? bestRatedTutorId;
  final int? mostReviewedTutorId;
  final int? nearestTutorId;

  const CompareHighlights({
    this.cheapestTutorId,
    this.mostExperiencedTutorId,
    this.bestRatedTutorId,
    this.mostReviewedTutorId,
    this.nearestTutorId,
  });

  factory CompareHighlights.from(List<CompareTutor> tutors) {
    return CompareHighlights(
      cheapestTutorId: _pick(
        tutors,
        (CompareTutor t) => t.hourlyRate,
        lowerIsBetter: true,
      ),
      mostExperiencedTutorId: _pick(
        tutors,
        (CompareTutor t) => t.experience?.toDouble(),
      ),
      bestRatedTutorId: _pick(
        tutors,
        (CompareTutor t) => t.totalReviews == 0 ? null : t.averageRating,
      ),
      mostReviewedTutorId: _pick(
        tutors,
        (CompareTutor t) => t.totalReviews == 0 ? null : t.totalReviews.toDouble(),
      ),
      nearestTutorId: _pick(
        tutors,
        (CompareTutor t) => t.distanceKm,
        lowerIsBetter: true,
      ),
    );
  }

  /// Returns the tutor id holding the best value, or null when the
  /// value is missing for everyone or identical for every tutor
  /// (nothing to highlight in that case).
  static int? _pick(
    List<CompareTutor> tutors,
    double? Function(CompareTutor) value, {
    bool lowerIsBetter = false,
  }) {
    final List<MapEntry<int, double>> entries = <MapEntry<int, double>>[];

    for (final CompareTutor tutor in tutors) {
      final double? current = value(tutor);

      if (current == null) continue;

      entries.add(MapEntry<int, double>(tutor.tutorId, current));
    }

    if (entries.length < 2) return null;

    final Set<double> distinct =
        entries.map((MapEntry<int, double> e) => e.value).toSet();

    if (distinct.length == 1) return null;

    entries.sort((MapEntry<int, double> a, MapEntry<int, double> b) {
      return lowerIsBetter
          ? a.value.compareTo(b.value)
          : b.value.compareTo(a.value);
    });

    return entries.first.key;
  }

  /// Short "why this tutor" badges shown under each name.
  List<String> badgesFor(int tutorId) {
    final List<String> badges = <String>[];

    if (cheapestTutorId == tutorId) badges.add('Lowest fee');
    if (mostExperiencedTutorId == tutorId) badges.add('Most experience');
    if (bestRatedTutorId == tutorId) badges.add('Top rated');
    if (mostReviewedTutorId == tutorId) badges.add('Most reviewed');
    if (nearestTutorId == tutorId) badges.add('Closest');

    return badges;
  }
}

/// ------------------------------------------------------------------
/// SCREEN
/// ------------------------------------------------------------------

class CompareTutorsScreen extends StatefulWidget {
  final int courseId;
  final String courseName;

  /// The 2 or 3 tutor ids picked on the search screen.
  final List<int> tutorIds;

  const CompareTutorsScreen({
    super.key,
    required this.courseId,
    required this.courseName,
    required this.tutorIds,
  });

  @override
  State<CompareTutorsScreen> createState() => _CompareTutorsScreenState();
}

class _CompareTutorsScreenState extends State<CompareTutorsScreen> {
  static const Color primaryColor = CompareColors.primary;
  static const Color darkPrimaryColor = CompareColors.darkPrimary;
  static const Color backgroundColor = CompareColors.background;

  late List<int> _selectedIds;

  List<CompareTutor> _tutors = <CompareTutor>[];
  bool _isLoading = true;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _selectedIds = List<int>.from(widget.tutorIds);
    _loadComparison();
  }

  // ============================================================
  // DATA
  // ============================================================

  Future<void> _loadComparison() async {
    if (_selectedIds.length < CompareSelectionStore.minTutors) {
      setState(() {
        _isLoading = false;
        _tutors = <CompareTutor>[];
        _errorMessage = '';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final String endpoint =
          '/api/Student/compare-tutors'
          '?courseId=${widget.courseId}'
          '&tutorIds=${_selectedIds.join(',')}';

      final response = await ApiClient.get(endpoint);
      final dynamic data = await ApiClient.decodeJson(response);

      if (!mounted) return;

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final List<dynamic> rawTutors =
            (data is Map && data['tutors'] is List)
                ? data['tutors'] as List<dynamic>
                : <dynamic>[];

        final List<CompareTutor> parsed = rawTutors
            .whereType<Map>()
            .map(
              (Map item) =>
                  CompareTutor.fromJson(Map<String, dynamic>.from(item)),
            )
            .toList();

        setState(() {
          _tutors = parsed;
          _isLoading = false;
          _errorMessage = parsed.length < CompareSelectionStore.minTutors
              ? 'Only ${parsed.length} of the selected tutor(s) can be '
                    'compared for this course.'
              : '';
        });

        return;
      }

      setState(() {
        _isLoading = false;
        _tutors = <CompareTutor>[];
        _errorMessage = _extractErrorMessage(
          data,
          'Unable to load the comparison. Please try again.',
        );
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _tutors = <CompareTutor>[];
        _errorMessage = error
            .toString()
            .replaceFirst('Exception: ', '')
            .replaceFirst('Exception', 'Unable to load the comparison.');
      });
    }
  }

  String _extractErrorMessage(dynamic data, String fallback) {
    if (data is Map) {
      final dynamic message = data['message'] ?? data['error'];

      if (message != null && message.toString().trim().isNotEmpty) {
        return message.toString();
      }
    }

    return fallback;
  }

  // ============================================================
  // REMOVE / PROFILE
  // ============================================================

  void _removeTutor(CompareTutor tutor) {
    // Keep the shared selection (used by the tutor search screen) in sync.
    CompareSelectionStore.instance.remove(tutor.tutorId);

    setState(() {
      _selectedIds.remove(tutor.tutorId);
      _tutors.removeWhere((CompareTutor item) => item.tutorId == tutor.tutorId);
    });

    if (_tutors.length < CompareSelectionStore.minTutors) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${tutor.name} removed. Select at least '
            '${CompareSelectionStore.minTutors} tutors to compare.',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${tutor.name} removed from the comparison.'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _openProfile(CompareTutor tutor) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TutorProfile(
          tutorId: tutor.tutorId,
          courseId: widget.courseId,
          courseName: widget.courseName,
          initialTutorName: tutor.name,
        ),
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: CompareColors.text,
        centerTitle: true,
        title: Column(
          children: [
            const Text(
              'COMPARE TUTORS',
              style: TextStyle(
                color: primaryColor,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              widget.courseName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: CompareColors.text,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _isLoading ? null : _loadComparison,
            icon: const Icon(Icons.refresh, color: primaryColor),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: primaryColor),
      );
    }

    if (_selectedIds.length < CompareSelectionStore.minTutors) {
      return _buildNotEnoughView();
    }

    if (_errorMessage.isNotEmpty || _tutors.length < CompareSelectionStore.minTutors) {
      return _buildMessageView(
        icon: Icons.error_outline,
        title: 'Comparison not available',
        message: _errorMessage.isNotEmpty
            ? _errorMessage
            : 'At least ${CompareSelectionStore.minTutors} tutors are required '
                  'to compare. Please add another tutor.',
        showRetry: _tutors.isEmpty,
      );
    }

    return _buildComparisonTable();
  }

  /// Clear message shown when the student removed tutors until fewer
  /// than 2 were left (requirement 10).
  Widget _buildNotEnoughView() {
    final int count = _selectedIds.length;

    return _buildMessageView(
      icon: Icons.compare_arrows_rounded,
      title: 'Select at least ${CompareSelectionStore.minTutors} tutors',
      message: count == 0
          ? 'You have not selected any tutor yet. Go back to the tutor list '
                'and tap Compare on 2 or 3 tutors to see them side by side.'
          : 'Only $count tutor is selected. Add at least one more tutor to '
                'compare qualifications, experience, fees, ratings and '
                'location side by side.',
    );
  }

  Widget _buildMessageView({
    required IconData icon,
    required String title,
    required String message,
    bool showRetry = false,
  }) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 88,
              width: 88,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 40, color: Colors.grey.shade400),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: CompareColors.text,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Colors.black54,
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('Back to tutor list'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                ),
                if (showRetry)
                  OutlinedButton.icon(
                    onPressed: _loadComparison,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Try again'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryColor,
                      side: const BorderSide(color: primaryColor),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // COMPARISON TABLE
  // ============================================================

  static const double _labelWidth = 118;
  static const double _headerHeight = 216;
  static const double _actionsHeight = 104;

  Widget _buildComparisonTable() {
    final CompareHighlights highlights = CompareHighlights.from(_tutors);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double available = constraints.maxWidth - 24 - _labelWidth;
        final double columnWidth = math.max(
          122,
          available / _tutors.length,
        );

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildLegend(),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE3E8EA)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.03),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeaderRow(columnWidth, highlights),
                      _attributeRow(
                        label: 'Qualification',
                        icon: Icons.school_outlined,
                        columnWidth: columnWidth,
                        height: 66,
                        valueOf: (CompareTutor t) => t.qualificationText,
                        bestTutorId: null,
                        bestLabel: '',
                        highlights: highlights,
                      ),
                      _attributeRow(
                        label: 'Experience',
                        icon: Icons.workspace_premium_outlined,
                        columnWidth: columnWidth,
                        height: 60,
                        valueOf: (CompareTutor t) => t.experienceText,
                        bestTutorId: highlights.mostExperiencedTutorId,
                        bestLabel: 'Most experience',
                        highlights: highlights,
                      ),
                      _attributeRow(
                        label: 'Hourly Fee',
                        icon: Icons.payments_outlined,
                        columnWidth: columnWidth,
                        height: 60,
                        valueOf: (CompareTutor t) => t.feeText,
                        bestTutorId: highlights.cheapestTutorId,
                        bestLabel: 'Lowest fee',
                        highlights: highlights,
                        emphasize: true,
                      ),
                      _attributeRow(
                        label: 'Rating',
                        icon: Icons.star_rounded,
                        columnWidth: columnWidth,
                        height: 60,
                        valueOf: (CompareTutor t) => t.ratingText,
                        bestTutorId: highlights.bestRatedTutorId,
                        bestLabel: 'Top rated',
                        highlights: highlights,
                      ),
                      _attributeRow(
                        label: 'Total Reviews',
                        icon: Icons.rate_review_outlined,
                        columnWidth: columnWidth,
                        height: 60,
                        valueOf: (CompareTutor t) => t.reviewsText,
                        bestTutorId: highlights.mostReviewedTutorId,
                        bestLabel: 'Most reviewed',
                        highlights: highlights,
                      ),
                      _attributeRow(
                        label: 'Location',
                        icon: Icons.location_on_outlined,
                        columnWidth: columnWidth,
                        height: 84,
                        valueOf: (CompareTutor t) => t.locationText,
                        secondaryOf: (CompareTutor t) => t.distanceText,
                        bestTutorId: highlights.nearestTutorId,
                        bestLabel: 'Closest',
                        highlights: highlights,
                      ),
                      _attributeRow(
                        label: 'Institute',
                        icon: Icons.account_balance_outlined,
                        columnWidth: columnWidth,
                        height: 66,
                        valueOf: (CompareTutor t) => t.institute ?? 'Not provided',
                        bestTutorId: null,
                        bestLabel: '',
                        highlights: highlights,
                      ),
                      _attributeRow(
                        label: 'Grade',
                        icon: Icons.grade_outlined,
                        columnWidth: columnWidth,
                        height: 58,
                        valueOf: (CompareTutor t) => t.grade ?? 'Not provided',
                        bestTutorId: null,
                        bestLabel: '',
                        highlights: highlights,
                      ),
                      _attributeRow(
                        label: 'Teaching Mode',
                        icon: Icons.groups_outlined,
                        columnWidth: columnWidth,
                        height: 58,
                        valueOf: (CompareTutor t) => t.modeText,
                        bestTutorId: null,
                        bestLabel: '',
                        highlights: highlights,
                      ),
                      _attributeRow(
                        label: 'Course Lab',
                        icon: Icons.science_outlined,
                        columnWidth: columnWidth,
                        height: 58,
                        valueOf: (CompareTutor t) => t.labText,
                        bestTutorId: null,
                        bestLabel: '',
                        highlights: highlights,
                        isLast: true,
                      ),
                      _buildActionsRow(columnWidth),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _buildFootnote(),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLegend() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _legendChip(
          color: CompareColors.highlight,
          borderColor: primaryColor,
          textColor: darkPrimaryColor,
          icon: Icons.emoji_events_outlined,
          label: 'Highlighted = best value',
        ),
        _legendChip(
          color: const Color(0xFFF3F5F6),
          borderColor: const Color(0xFFDDE3E6),
          textColor: const Color(0xFF546E7A),
          icon: Icons.drag_handle_rounded,
          label: '“Same for all” = no difference',
        ),
      ],
    );
  }

  Widget _legendChip({
    required Color color,
    required Color borderColor,
    required Color textColor,
    required IconData icon,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: textColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // HEADER (photo + name + rating + badges)
  // ------------------------------------------------------------

  Widget _buildHeaderRow(double columnWidth, CompareHighlights highlights) {
    return SizedBox(
      height: _headerHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: _labelWidth,
            padding: const EdgeInsets.fromLTRB(12, 14, 8, 10),
            color: const Color(0xFFFAFCFC),
            child: const Align(
              alignment: Alignment.topLeft,
              child: Text(
                'TUTOR',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                  color: Color(0xFF78909C),
                ),
              ),
            ),
          ),
          for (final CompareTutor tutor in _tutors)
            Container(
              width: columnWidth,
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  left: BorderSide(color: Color(0xFFEDF1F2)),
                ),
              ),
              child: _tutorHeaderCell(tutor, highlights),
            ),
        ],
      ),
    );
  }

  Widget _tutorHeaderCell(CompareTutor tutor, CompareHighlights highlights) {
    final List<String> badges = highlights.badgesFor(tutor.tutorId);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _avatar(tutor),
        const SizedBox(height: 7),

        // Fixed height so every column stays aligned even when a name
        // needs two lines.
        SizedBox(
          height: 34,
          child: Center(
            child: Text(
              tutor.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: CompareColors.text,
                height: 1.25,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 16,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.star_rounded, size: 14, color: Colors.amber),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  tutor.totalReviews == 0
                      ? 'No reviews yet'
                      : '${tutor.ratingText} (${tutor.totalReviews})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.black54,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 7),

        // Badges are clipped instead of overflowing on very narrow
        // columns (small phones / 3 tutors).
        Flexible(
          child: ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                alignment: WrapAlignment.center,
                children: [
                  for (final String badge in badges.take(2))
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: CompareColors.highlight,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFC9E7E0)),
                      ),
                      child: Text(
                        badge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: darkPrimaryColor,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Profile picture of the tutor. The schema has no image column, so
  /// the initials avatar already used by the app is drawn when the API
  /// returns no picture.
  Widget _avatar(CompareTutor tutor) {
    final double size = 58;

    if (tutor.profilePictureUrl != null &&
        tutor.profilePictureUrl!.isNotEmpty) {
      return ClipOval(
        child: Image.network(
          tutor.profilePictureUrl!,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _initialsAvatar(tutor, size),
        ),
      );
    }

    return _initialsAvatar(tutor, size);
  }

  Widget _initialsAvatar(CompareTutor tutor, double size) {
    return Container(
      height: size,
      width: size,
      decoration: BoxDecoration(
        color: const Color(0xFFE8F5F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFC9E7E0)),
      ),
      child: Center(
        child: Text(
          tutor.initials,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.bold,
            color: primaryColor,
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // ATTRIBUTE ROWS
  // ------------------------------------------------------------

  Widget _attributeRow({
    required String label,
    required IconData icon,
    required double columnWidth,
    required double height,
    required String Function(CompareTutor) valueOf,
    required int? bestTutorId,
    required String bestLabel,
    required CompareHighlights highlights,
    String Function(CompareTutor)? secondaryOf,
    bool emphasize = false,
    bool isLast = false,
  }) {
    final List<String> values = _tutors.map(valueOf).toList();
    final bool allSame = values.toSet().length == 1;

    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: _labelWidth,
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFAFCFC),
              border: Border(
                top: const BorderSide(color: Color(0xFFEDF1F2)),
                bottom: isLast
                    ? const BorderSide(color: Color(0xFFEDF1F2))
                    : BorderSide.none,
              ),
            ),
            // NeverScrollableScrollPhysics keeps the label inside the
            // fixed row height on very small screens / long labels
            // instead of throwing a layout overflow.
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 14, color: const Color(0xFF78909C)),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF546E7A),
                            height: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (allSame) ...[
                    const SizedBox(height: 4),
                    const Text(
                      'Same for all',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF9E9E9E),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          for (final CompareTutor tutor in _tutors)
            _valueCell(
              columnWidth: columnWidth,
              isBest: bestTutorId == tutor.tutorId,
              value: valueOf(tutor),
              secondary: secondaryOf?.call(tutor),
              bestLabel: bestLabel,
              emphasize: emphasize,
            ),
        ],
      ),
    );
  }

  Widget _valueCell({
    required double columnWidth,
    required bool isBest,
    required String value,
    required String? secondary,
    required String bestLabel,
    required bool emphasize,
  }) {
    final bool hasSecondary = secondary != null && secondary.isNotEmpty;

    return Container(
      width: columnWidth,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: isBest ? CompareColors.highlight : Colors.white,
        border: Border(
          left: const BorderSide(color: Color(0xFFEDF1F2)),
          top: const BorderSide(color: Color(0xFFEDF1F2)),
        ),
      ),
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              maxLines: hasSecondary ? 2 : 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: emphasize ? 12.5 : 12,
                height: 1.25,
                fontWeight:
                    isBest || emphasize ? FontWeight.bold : FontWeight.w500,
                color: emphasize ? darkPrimaryColor : CompareColors.text,
              ),
            ),
            if (hasSecondary) ...[
              const SizedBox(height: 2),
              Text(
                secondary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  color: Color(0xFF78909C),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (isBest && bestLabel.isNotEmpty) ...[
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: primaryColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  bestLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // ACTIONS (View Profile / Remove)
  // ------------------------------------------------------------

  Widget _buildActionsRow(double columnWidth) {
    return SizedBox(
      height: _actionsHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: _labelWidth,
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: const BoxDecoration(
              color: Color(0xFFFAFCFC),
              border: Border(
                top: BorderSide(color: Color(0xFFEDF1F2)),
              ),
            ),
            child: const Align(
              alignment: Alignment.topLeft,
              child: Text(
                'ACTIONS',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                  color: Color(0xFF78909C),
                ),
              ),
            ),
          ),
          for (final CompareTutor tutor in _tutors)
            Container(
              width: columnWidth,
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  left: BorderSide(color: Color(0xFFEDF1F2)),
                  top: BorderSide(color: Color(0xFFEDF1F2)),
                ),
              ),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 38,
                    child: ElevatedButton.icon(
                      onPressed: () => _openProfile(tutor),
                      icon: const Icon(Icons.person_outline, size: 16),
                      label: const Text(
                        'View Profile',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    height: 34,
                    child: OutlinedButton.icon(
                      onPressed: () => _removeTutor(tutor),
                      icon: const Icon(Icons.remove_circle_outline, size: 15),
                      label: const Text(
                        'Remove',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red.shade600,
                        side: BorderSide(color: Colors.red.shade100),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFootnote() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline, size: 14, color: Colors.grey),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'Fees, ratings and reviews are read live from the House of Tutor '
            'database for ${widget.courseName}. Use “View Profile” to see the '
            'complete record of a tutor before sending a request.',
            style: const TextStyle(
              fontSize: 10.5,
              height: 1.45,
              color: Colors.black54,
            ),
          ),
        ),
      ],
    );
  }
}
