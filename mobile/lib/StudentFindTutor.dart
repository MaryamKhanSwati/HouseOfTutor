import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:house_of_tutor/CompareTutorsScreen.dart';
import 'package:house_of_tutor/CompareWidgets.dart';
import 'package:house_of_tutor/FavouriteTutorWidgets.dart';
import 'package:house_of_tutor/MapLocationScreen.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/auth_store.dart';
import 'package:house_of_tutor/services/compare_selection_store.dart';
import 'package:latlong2/latlong.dart';

class StudentFindTutor extends StatefulWidget {
  final int courseId;
  final String courseName;
  final double? userLat;
  final double? userLng;
  final int? recommendedTutorId;

  const StudentFindTutor({
    super.key,
    required this.courseId,
    required this.courseName,
    this.userLat,
    this.userLng,
    this.recommendedTutorId,
  });

  @override
  State<StudentFindTutor> createState() => _StudentFindTutorState();
}

class _StudentFindTutorState extends State<StudentFindTutor> {
  // ============================================================
  // COLORS
  // ============================================================

  static const Color primaryColor = Color(0xFF1E8E7E);
  static const Color darkPrimaryColor = Color(0xFF176B60);
  static const Color backgroundColor = Color(0xFFF4F6F8);
  static const Color textColor = Color(0xFF263238);

  // ============================================================
  // STATE
  // ============================================================

  bool isLoading = true;
  bool isSubmitting = false;

  List<dynamic> tutorsList = [];
  List<dynamic> filteredTutors = [];

  String errorMessage = '';
  String sortBy = 'feedback';
  // Advanced tutor filters (values are applied together with name search).
  double? minRating, minFee, maxFee;
  int? minExperience;
  String qualificationFilter = '';
  bool labOnly = false;
  double? maxDistance;
  final maxDistanceController = TextEditingController();
  final minRatingController = TextEditingController();
  final minFeeController = TextEditingController();
  final maxFeeController = TextEditingController();
  final experienceController = TextEditingController();
  final qualificationController = TextEditingController();

  final TextEditingController searchController =
      TextEditingController();

  final TextEditingController learningDurationController =
      TextEditingController();

  // Each tutor has its OWN selected weekly slots.
  // Key = tutorId, Value = list of {'day': ..., 'time': ...}
  // The enrolled course plan decides how many slots per week
  // each tutor needs (Normal = 1, Fast Track 8w/2 = 2, Fast
  // Track 4w/4 = 4). The backend rejects the request when a
  // tutor does not have exactly that many slots.
  // Map literal is a LinkedHashMap, so selection order
  // (queue order) is preserved.
  final Map<int, List<Map<String, String>>> selectedSlots =
      <int, List<Map<String, String>>>{};

  // Filled from the search response wrapper (plan_type /
  // required_slots_per_week) so the dialog and the pre-submit
  // check can enforce the enrolled plan. The backend takes
  // the plan from the student's enrollment, NOT from the
  // request body, so there is no plan selector anymore.
  String enrolledPlanType = '';
  int requiredSlotsPerWeek = 0;

  String learningMode = 'FullTime';
  String learningDurationUnit = 'Days';

  DateTime startDate = DateTime.now();

  double? activeUserLat;
  double? activeUserLng;

  @override
  void initState() {
    super.initState();
    activeUserLat = widget.userLat;
    activeUserLng = widget.userLng;
    searchController.addListener(_filterTutors);

    // Compare Tutors: a comparison only makes sense inside one course,
    // so starting a session for this course clears a previous selection.
    CompareSelectionStore.instance.startSession(widget.courseId);
    CompareSelectionStore.instance.addListener(_onCompareSelectionChanged);

    fetchTutors();
  }

  // ============================================================
  // COMPARE TUTORS
  // ============================================================

  void _onCompareSelectionChanged() {
    if (!mounted) return;

    setState(() {});
  }

  /// Adds / removes a tutor from the comparison list (max 3).
  void _toggleCompare(dynamic tutor) {
    if (tutor is! Map) return;

    final int? tutorId = _getTutorId(tutor);

    if (tutorId == null) return;

    final CompareToggleResult result = CompareSelectionStore.instance.toggle(
      tutorId,
      Map<String, dynamic>.from(tutor),
    );

    if (!mounted) return;

    if (result == CompareToggleResult.limitReached) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'You can compare a maximum of '
            '${CompareSelectionStore.maxTutors} tutors. Remove one to add '
            'another tutor.',
          ),
        ),
      );
      return;
    }
  }

  /// Opens the side-by-side comparison screen for the selected tutors.
  Future<void> _openCompareScreen() async {
    final CompareSelectionStore store = CompareSelectionStore.instance;

    if (!store.canCompare) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Select at least 2 tutors to compare them side by side.',
          ),
        ),
      );
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CompareTutorsScreen(
          courseId: widget.courseId,
          courseName: widget.courseName,
          tutorIds: store.tutorIds,
        ),
      ),
    );

    if (!mounted) return;

    // The comparison screen can remove tutors; rebuild so the search
    // results and the compare bar show the current selection.
    setState(() {});
  }

  @override
  void dispose() {
    CompareSelectionStore.instance.removeListener(_onCompareSelectionChanged);
    searchController.dispose();
    learningDurationController.dispose();
    minRatingController.dispose();
    minFeeController.dispose();
    maxFeeController.dispose();
    experienceController.dispose();
    qualificationController.dispose();
    maxDistanceController.dispose();
    super.dispose();
  }

  // ============================================================
  // LOCATION
  // ============================================================

  bool _isValidLatitude(double value) =>
      !value.isNaN && !value.isInfinite && value >= -90 && value <= 90;

  bool _isValidLongitude(double value) =>
      !value.isNaN && !value.isInfinite && value >= -180 && value <= 180;

  bool _isValidCoordinates(double? lat, double? lng) {
    if (lat == null || lng == null) return false;
    if (!_isValidLatitude(lat) || !_isValidLongitude(lng)) return false;
    if (lat.abs() < 1e-6 && lng.abs() < 1e-6) return false;
    return true;
  }

  Future<Map<String, double>?> _syncStudentLocationFromProfile() async {
    try {
      final response = await ApiClient.get('/api/Student/my-profile');
      if (response.statusCode == 200) {
        final decoded = await ApiClient.decodeJson(response);
        final dynamic data = decoded is Map && decoded['data'] is Map
            ? decoded['data']
            : decoded;
        if (data is Map) {
          final dynamic rawLat = data['latitude'];
          final dynamic rawLng = data['longitude'];
          final double? lat = rawLat is num
              ? rawLat.toDouble()
              : double.tryParse(rawLat?.toString() ?? '');
          final double? lng = rawLng is num
              ? rawLng.toDouble()
              : double.tryParse(rawLng?.toString() ?? '');

          if (_isValidCoordinates(lat, lng)) {
            await AuthStore.instance.saveLocation(
              latitude: lat!,
              longitude: lng!,
            );
            activeUserLat = lat;
            activeUserLng = lng;
            return {'latitude': lat, 'longitude': lng};
          }
        }
      }
    } catch (e) {
      debugPrint('StudentFindTutor profile location sync skipped: $e');
    }
    return null;
  }

  Future<Map<String, double>?> _getUserLocation({
    bool syncFromProfile = false,
  }) async {
    if (syncFromProfile) {
      final synced = await _syncStudentLocationFromProfile();
      if (synced != null) return synced;
    }

    await AuthStore.instance.hydrate();
    final storedLat = AuthStore.instance.lastLat;
    final storedLng = AuthStore.instance.lastLng;

    // Prefer AuthStore if updated more recently than widget arguments,
    // or fall back to widget arguments when AuthStore is empty.
    if (_isValidCoordinates(storedLat, storedLng)) {
      activeUserLat = storedLat;
      activeUserLng = storedLng;
      return {
        'latitude': storedLat!,
        'longitude': storedLng!,
      };
    }

    if (_isValidCoordinates(activeUserLat, activeUserLng)) {
      return {
        'latitude': activeUserLat!,
        'longitude': activeUserLng!,
      };
    }

    return await _syncStudentLocationFromProfile();
  }

  Future<void> _pickAndSaveStudentLocation() async {
    final LatLng? picked = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(
        builder: (_) => const MapLocationScreen(),
      ),
    );

    if (picked == null || !mounted) return;

    await AuthStore.instance.hydrate();
    final int? userId = AuthStore.instance.userId;

    if (userId != null) {
      try {
        await ApiClient.post('/api/Auth/update-location', {
          'userId': userId,
          'latitude': picked.latitude,
          'longitude': picked.longitude,
        });
      } catch (e) {
        debugPrint('Update location API skipped: $e');
      }
    }

    await AuthStore.instance.saveLocation(
      latitude: picked.latitude,
      longitude: picked.longitude,
    );

    if (!mounted) return;

    setState(() {
      activeUserLat = picked.latitude;
      activeUserLng = picked.longitude;
    });

    await fetchTutors();
  }

  // ============================================================
  // GENERAL HELPERS
  // ============================================================

  String _displayValue(
    dynamic value, [
    String fallback = 'Not provided',
  ]) {
    if (value == null) return fallback;

    final result = value.toString().trim();

    if (result.isEmpty || result.toLowerCase() == 'null') {
      return fallback;
    }

    return result;
  }

  dynamic _firstValue(Map item, List<String> keys) {
    for (final key in keys) {
      final value = item[key];

      if (value != null &&
          value.toString().trim().isNotEmpty) {
        return value;
      }
    }

    return null;
  }

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString().trim() ?? '') ?? 0;
  }

  int _toInt(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString().trim() ?? '') ?? 0;
  }

  int? _toIntNullable(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString().trim() ?? '');
  }

  bool _toBool(dynamic value) {
    if (value == true) return true;
    if (value == false || value == null) return false;

    return value.toString().toLowerCase() == 'true' ||
        value.toString() == '1';
  }

  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');

    return '$year-$month-$day';
  }

  String _formatDisplayDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  String _extractErrorMessage(dynamic data, String fallback) {
    if (data is Map) {
      final message = data['message'] ?? data['error'];

      if (message != null &&
          message.toString().trim().isNotEmpty) {
        return message.toString();
      }
    }

    return fallback;
  }

  // ============================================================
  // TUTOR INFORMATION
  // ============================================================

  int? _getTutorId(dynamic tutor) {
    if (tutor is! Map) return null;

    return _toIntNullable(
      _firstValue(tutor, [
        'tutor_id',
        'tutorId',
        'id',
      ]),
    );
  }

  String _getTutorName(dynamic tutor) {
    if (tutor is! Map) return 'Tutor';

    return _displayValue(
      _firstValue(tutor, [
        'tutor_name',
        'tutorName',
        'name',
        'full_name',
        'fullName',
      ]),
      'Tutor',
    );
  }

  String _getTutorNameById(int tutorId) {
    for (final tutor in tutorsList) {
      if (_getTutorId(tutor) == tutorId) {
        return _getTutorName(tutor);
      }
    }
    return 'Tutor #$tutorId';
  }

  String _getInstitute(dynamic tutor) {
    if (tutor is! Map) return 'Not provided';

    return _displayValue(
      _firstValue(tutor, ['institute', 'Institute']),
    );
  }

  String _getGrade(dynamic tutor) {
    if (tutor is! Map) return 'Not provided';

    return _displayValue(
      _firstValue(tutor, ['grade', 'Grade']),
    );
  }

  String _getHourlyPrice(dynamic tutor) {
    if (tutor is! Map) return 'Not provided';

    final value = _firstValue(tutor, [
      'hourly_rate',
      'hourlyRate',
    ]);

    if (value == null) return 'Not provided';

    final amount = double.tryParse(value.toString());

    if (amount == null) return 'Not provided';

    final formatted = amount == amount.roundToDouble()
        ? amount.toStringAsFixed(0)
        : amount.toStringAsFixed(2);

    return 'Rs. $formatted / hour';
  }

  double _getRating(dynamic tutor) {
    if (tutor is! Map) return 0;

    return _toDouble(
      _firstValue(tutor, [
        'average_rating',
        'averageRating',
      ]),
    );
  }

  int _getReviewCount(dynamic tutor) {
    if (tutor is! Map) return 0;

    return _toInt(
      _firstValue(tutor, [
        'total_reviews',
        'totalReviews',
      ]),
    );
  }

  String _getLocation(dynamic tutor) {
    if (tutor is! Map) return 'Location unavailable';

    return _displayValue(
      _firstValue(tutor, ['location', 'address']),
      'Location unavailable',
    );
  }

  bool _isTutorLocationAvailable(dynamic tutor) {
    if (tutor is! Map) return false;

    final dynamic flag = tutor['is_location_available'] ?? tutor['isLocationAvailable'];
    if (flag is bool) return flag;
    if (flag != null) {
      final str = flag.toString().trim().toLowerCase();
      if (str == 'false' || str == '0') return false;
      if (str == 'true' || str == '1') return true;
    }

    final status = tutor['travel_status']?.toString().trim().toLowerCase() ?? '';
    if (status == 'location_unavailable') return false;

    return _getDistanceKm(tutor) != null || _getLocation(tutor) != 'Location unavailable';
  }

  double? _getDistanceKm(dynamic tutor) {
    if (tutor is! Map) return null;
    final raw = tutor['distance_km'] ?? tutor['distanceKm'] ?? tutor['distance'];
    if (raw == null) return null;
    if (raw is num) {
      final v = raw.toDouble();
      return (v.isNaN || v.isInfinite) ? null : v;
    }
    final parsed = double.tryParse(raw.toString().trim());
    return (parsed == null || parsed.isNaN || parsed.isInfinite) ? null : parsed;
  }

  int? _getTravelTimeMinutes(dynamic tutor) {
    if (tutor is! Map) return null;
    final raw = tutor['travel_time_minutes'] ?? tutor['travelTimeMinutes'];
    if (raw == null) return null;
    if (raw is num) return raw.round();
    final parsed = double.tryParse(raw.toString().trim());
    return parsed?.round();
  }

  String _getTravelStatus(dynamic tutor) {
    if (tutor is! Map) return 'location_unavailable';

    final explicit = (tutor['travel_status'] ?? tutor['travelStatus'])
            ?.toString()
            .trim()
            .toLowerCase() ??
        '';
    if (explicit.isNotEmpty) return explicit;

    if (!_isTutorLocationAvailable(tutor)) return 'location_unavailable';
    if (_getDistanceKm(tutor) != null && _getTravelTimeMinutes(tutor) != null) {
      return 'ok';
    }
    return 'routing_error';
  }

  String _getTravelMessage(dynamic tutor) {
    if (tutor is! Map) return '';
    return (tutor['travel_message'] ?? tutor['travelMessage'])?.toString().trim() ?? '';
  }

  String _formatTravelSummary(double distanceKm, int travelTimeMinutes) {
    final distanceText = distanceKm.toStringAsFixed(1);
    final minuteUnit = travelTimeMinutes == 1 ? 'minute' : 'minutes';
    return 'Distance: $distanceText KM | Travel Time: $travelTimeMinutes $minuteUnit';
  }

  List<dynamic> _getPreviousTeachers(dynamic tutor) {
    if (tutor is! Map) return [];

    final data = tutor['previous_teachers'];
    return data is List ? data : [];
  }

  List<dynamic> _getProgrammingLanguages(dynamic tutor) {
    if (tutor is! Map) return [];

    final data = tutor['programming_languages'];
    return data is List ? data : [];
  }

  bool _getLabCompleted(dynamic tutor) {
    if (tutor is! Map) return false;
    return _toBool(tutor['lab_completed']);
  }

  // ============================================================
  // AVAILABLE SLOTS
  // ============================================================

  List<dynamic> _getSlots(dynamic tutor) {
    if (tutor is! Map) return [];

    final rawSlots = tutor['common_slots'];

    if (rawSlots is! List) return [];

    return rawSlots.where((slot) {
      if (slot is! Map) return false;

      final day = slot['day']?.toString().trim() ?? '';
      final time = slot['time']?.toString().trim() ?? '';

      // If the backend supplies is_available, respect its value.
      // If the property is absent, the slot is treated as available.
      final availability = slot['is_available'];

      final available =
          availability == null || _toBool(availability);

      return available && day.isNotEmpty && time.isNotEmpty;
    }).toList();
  }

  // ============================================================
  // FETCH VISITING TUTORS
  // ============================================================

  Future<void> fetchTutors({bool syncProfileLocation = false}) async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
      errorMessage = '';
    });

    try {
      final location = await _getUserLocation(
        syncFromProfile: syncProfileLocation,
      );

      if (location == null) {
        throw Exception(
          'Your location is not available. Please update your location and try again.',
        );
      }

      final userLat = location['latitude']!;
      final userLng = location['longitude']!;

      final endpoint =
          '/api/Student/search-by-time-location-visiting-tutor'
          '?userLat=$userLat'
          '&userLng=$userLng'
          '&courseId=${widget.courseId}'
          '&sortBy=$sortBy';

      debugPrint('VISITING TUTOR SEARCH: $endpoint');

      final response = await ApiClient.get(endpoint);

      debugPrint('Search Status: ${response.statusCode}');
      debugPrint('Search Response: ${response.body}');

      final data = await ApiClient.decodeJson(response);

      if (!mounted) return;

      if (response.statusCode >= 200 &&
          response.statusCode < 300) {
        List<dynamic> tutors = [];

        if (data is Map && data['tutors'] is List) {
          tutors = data['tutors'];
        } else if (data is List) {
          tutors = data;
        }

        if (data is Map) {
          enrolledPlanType =
              data['plan_type']?.toString() ?? '';

          final dynamic required =
              data['required_slots_per_week'];

          requiredSlotsPerWeek =
              required is num ? required.toInt() : 0;
        }

        final recommendedId = widget.recommendedTutorId;
        if (recommendedId != null) {
          final index = tutors.indexWhere(
            (tutor) => _getTutorId(tutor) == recommendedId,
          );
          if (index > 0) {
            final selectedTutor = tutors.removeAt(index);
            tutors.insert(0, selectedTutor);
          }
        }

        setState(() {
          tutorsList = tutors;
          filteredTutors = List.from(tutors);
          errorMessage = '';
          isLoading = false;
        });

        _filterTutors();
      } else {
        setState(() {
          tutorsList = [];
          filteredTutors = [];
          errorMessage = _extractErrorMessage(
            data,
            'No tutors available.',
          );
          isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('StudentFindTutor Error: $e');

      if (!mounted) return;

      setState(() {
        isLoading = false;
        tutorsList = [];
        filteredTutors = [];
        errorMessage = e.toString().replaceFirst(
              'Exception: ',
              '',
            );
      });
    }
  }

  // ============================================================
  // SEARCH AND SORT
  // ============================================================

  Widget _filterInput(TextEditingController controller, String label, String hint, {bool decimal = false}) =>
      SizedBox(width: 125, child: TextField(controller: controller,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        decoration: InputDecoration(labelText: label, hintText: hint, isDense: true)));

  double? _parseFilterNumber(String value) {
    final cleaned = value.trim().replaceAll(',', '');
    return cleaned.isEmpty ? null : double.tryParse(cleaned);
  }

  void _applyAdvancedFilters(BuildContext sheetContext) {
    final minRatingValue = _parseFilterNumber(minRatingController.text);
    final minFeeValue = _parseFilterNumber(minFeeController.text);
    final maxFeeValue = _parseFilterNumber(maxFeeController.text);
    final maxDistanceValue = _parseFilterNumber(maxDistanceController.text);
    final experienceText = experienceController.text.trim();
    final experienceValue = experienceText.isEmpty ? null : int.tryParse(experienceText);
    final invalidNumber = (minRatingController.text.trim().isNotEmpty && minRatingValue == null) ||
        (minFeeController.text.trim().isNotEmpty && minFeeValue == null) ||
        (maxFeeController.text.trim().isNotEmpty && maxFeeValue == null) ||
        (maxDistanceController.text.trim().isNotEmpty && maxDistanceValue == null) ||
        (experienceText.isNotEmpty && experienceValue == null);
    String? error;
    if (invalidNumber) error = 'Enter valid numeric values in the filters.';
    if (minRatingValue != null && (minRatingValue < 0 || minRatingValue > 5)) error = 'Rating must be between 0 and 5.';
    if (minFeeValue != null && maxFeeValue != null && minFeeValue > maxFeeValue) error = 'Minimum fee cannot exceed maximum fee.';
    if (experienceValue != null && experienceValue < 0) error = 'Experience cannot be negative.';
    if (maxDistanceValue != null && maxDistanceValue < 0) error = 'Maximum distance cannot be negative.';
    if (error != null) {
      ScaffoldMessenger.of(this.context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    setState(() {
      minRating = minRatingValue;
      minFee = minFeeValue;
      maxFee = maxFeeValue;
      minExperience = experienceValue;
      maxDistance = maxDistanceValue;
      qualificationFilter = qualificationController.text.trim();
    });
    _filterTutors();
    Navigator.of(sheetContext).pop();
  }

  Future<void> _showAdvancedFilters() async {
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, useSafeArea: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.82),
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [const Expanded(child: Text('Advanced filters', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),), IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))]),
          Wrap(spacing: 10, runSpacing: 8, children: [
            _filterInput(minRatingController, 'Min rating', '0–5', decimal: true),
            _filterInput(minFeeController, 'Min fee', 'PKR', decimal: true),
            _filterInput(maxFeeController, 'Max fee', 'PKR', decimal: true),
            _filterInput(experienceController, 'Experience (years)', 'e.g. 3'),
            _filterInput(maxDistanceController, 'Max distance', 'km', decimal: true),
            SizedBox(width: (MediaQuery.sizeOf(context).width - 48).clamp(190.0, 300.0).toDouble(), child: TextField(controller: qualificationController, decoration: const InputDecoration(labelText: 'Qualification contains', isDense: true))),
          ]),
          StatefulBuilder(builder: (context, setSheetState) => CheckboxListTile(contentPadding: EdgeInsets.zero, title: const Text('Lab completed only'), value: labOnly, onChanged: (v) { setState(() => labOnly = v ?? false); setSheetState(() {}); })),
          const SizedBox(height: 12),
          Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [TextButton(onPressed: () { setState(() { minRating = minFee = maxFee = maxDistance = null; minExperience = null; qualificationFilter = ''; labOnly = false; minRatingController.clear(); minFeeController.clear(); maxFeeController.clear(); experienceController.clear(); qualificationController.clear(); maxDistanceController.clear(); }); _filterTutors(); Navigator.pop(context); }, child: const Text('Clear filters')), FilledButton(onPressed: () => _applyAdvancedFilters(context), child: const Text('Apply filters'))]),
        ])),
      ),
    );
  }

  void _filterTutors() {
    if (!mounted) return;

    final query = searchController.text.trim().toLowerCase();

    final results = tutorsList.where((tutor) {
      final name = _getTutorName(tutor).toLowerCase();
      final institute = _getInstitute(tutor).toLowerCase();

      final searchMatch = name.contains(query) || institute.contains(query);
      double number(dynamic value) => value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0;
      final rating = number(tutor is Map ? (tutor['average_rating'] ?? tutor['averageRating']) : null);
      final fee = number(tutor is Map ? (tutor['hourly_rate'] ?? tutor['hourlyRate'] ?? tutor['hourly_fee']) : null);
      final bool feeMatches;
      if (minFee == null && maxFee == null) {
        feeMatches = true;
      } else if (minFee != null && maxFee != null) {
        feeMatches = fee >= minFee! && fee <= maxFee!;
      } else if (minFee != null) {
        feeMatches = (fee - minFee!).abs() < 0.01;
      } else {
        feeMatches = (fee - maxFee!).abs() < 0.01;
      }
      final experience = number(tutor is Map ? (tutor['experience'] ?? tutor['Experience']) : null);
      final qualification = (tutor is Map ? (tutor['qualification'] ?? tutor['Qualification']) : null)?.toString().toLowerCase() ?? '';
      final labValue = tutor is Map ? (tutor['lab_completed'] ?? tutor['LabCompleted'] ?? tutor['labCompleted']) : null;
      final labDone = labValue == true || labValue?.toString().toLowerCase() == 'true' || labValue?.toString() == '1';
      final distanceKm = _getDistanceKm(tutor);
      return searchMatch &&
          (minRating == null || rating >= minRating!) &&
          feeMatches &&
          (minExperience == null || experience == minExperience!.toDouble()) &&
          (maxDistance == null || (distanceKm != null && distanceKm <= maxDistance!)) &&
          (qualificationFilter.isEmpty || qualification.contains(qualificationFilter.toLowerCase())) &&
          (!labOnly || labDone);
    }).toList();

    setState(() {
      filteredTutors = results;
    });
  }

  void _changeSort(String? value) {
    if (value == null || value == sortBy) return;

    // Selections are kept because they are stored by tutor ID.
    setState(() {
      sortBy = value;
    });

    fetchTutors();
  }

  // ============================================================
  // SLOT / TUTOR SELECTION (PER TUTOR)
  // ============================================================

  bool _isSlotSelected(int tutorId, String day, String time) {
    final slots = selectedSlots[tutorId];

    if (slots == null) return false;

    return slots.any(
      (slot) =>
          slot['day']!.trim().toLowerCase() ==
              day.trim().toLowerCase() &&
          slot['time']!.trim().toLowerCase() ==
              time.trim().toLowerCase(),
    );
  }

  // Tap a slot -> the slot is added to this tutor's weekly
  // slots (a tutor may get 1, 2 or 4 slots depending on the
  // enrolled plan). Tap the same slot again -> only that
  // slot is removed; when the last slot goes, the tutor is
  // removed too.
  void _toggleSlot(int tutorId, String day, String time) {
    setState(() {
      final slots = selectedSlots.putIfAbsent(
        tutorId,
        () => <Map<String, String>>[],
      );

      final int existing = slots.indexWhere(
        (slot) =>
            slot['day']!.trim().toLowerCase() ==
                day.trim().toLowerCase() &&
            slot['time']!.trim().toLowerCase() ==
                time.trim().toLowerCase(),
      );

      if (existing >= 0) {
        slots.removeAt(existing);

        if (slots.isEmpty) {
          selectedSlots.remove(tutorId);
        }
      } else {
        slots.add({'day': day.trim(), 'time': time.trim()});
      }
    });
  }

  void _removeTutor(int tutorId) {
    setState(() {
      selectedSlots.remove(tutorId);
    });
  }

  void _clearSelection() {
    setState(() {
      selectedSlots.clear();
    });
  }

  // ============================================================
  // CREATE REQUEST
  // Backend: POST /api/Student/create-request
  // ============================================================

  Future<void> bookClassRequest() async {
    if (selectedSlots.isEmpty) {
      _showError(
        'Please select at least one tutor with a time slot.',
      );
      return;
    }

    final now = DateTime.now();

    final today = DateTime(now.year, now.month, now.day);

    final selectedDate = DateTime(
      startDate.year,
      startDate.month,
      startDate.day,
    );

    if (selectedDate.isBefore(today)) {
      _showError('Start date cannot be in the past.');
      return;
    }

    // ----------------------------------------------------------
    // LEARNING DURATION
    // ----------------------------------------------------------

    int? learningDuration;

    if (learningMode == 'SpecificTime') {
      learningDuration = int.tryParse(
        learningDurationController.text.trim(),
      );

      if (learningDuration == null || learningDuration <= 0) {
        _showError('Enter a valid learning duration.');
        return;
      }

      if (!['Days', 'Weeks', 'Months']
          .contains(learningDurationUnit)) {
        _showError('Please select a valid duration unit.');
        return;
      }
    }

    // ----------------------------------------------------------
    // ACCELERATED PLAN
    // ----------------------------------------------------------

    // The enrolled plan (not the request body) decides how
    // many slots each tutor must have. The backend rejects
    // the whole request when the count does not match, so
    // check it here first and show a clear message.
    if (requiredSlotsPerWeek > 0) {
      for (final entry in selectedSlots.entries) {
        if (entry.value.length != requiredSlotsPerWeek) {
          _showError(
            '${_getTutorNameById(entry.key)}: your course plan '
            'needs exactly $requiredSlotsPerWeek slot(s) per week '
            'for every tutor, but this tutor has '
            '${entry.value.length} selected.',
          );
          return;
        }
      }
    }

    if (!mounted) return;

    setState(() {
      isSubmitting = true;
    });

    try {
      // --------------------------------------------------------
      // TUTOR REQUESTS (each tutor has its own weekly slots)
      // Order = queue order (first selected = first in queue)
      // "slots" holds ALL weekly slots for that tutor; the
      // backend requires exactly required_slots_per_week of
      // them (Normal = 1, Fast Track = 2 or 4).
      // --------------------------------------------------------

      final tutorRequests = selectedSlots.entries
          .map((entry) => {
                'tutor_id': entry.key,

                // Primary slot = first selected slot.
                // CreateTutorRequestDto.day/time are NON-NULLABLE
                // strings and the project has nullable reference
                // types enabled, so model binding treats them as
                // implicitly required — they must always be sent
                // (same shape as the group's React reference app).
                'day': entry.value.first['day'],
                'time': entry.value.first['time'],

                // ALL weekly slots selected for this tutor
                // (exactly required_slots_per_week of them).
                'slots': entry.value
                    .map(
                      (slot) => {
                        'day': slot['day'],
                        'time': slot['time'],
                      },
                    )
                    .toList(),
              })
          .toList();

      // --------------------------------------------------------
      // BACKEND REQUEST BODY — identical to the group's React
      // reference implementation (StudentFindTutor.js):
      // course_id, tutor_requests[{tutor_id, day, time, slots}],
      // learning_mode, learning_duration, learning_duration_unit.
      // plan_type / requested_duration_weeks /
      // requested_classes_per_week are NOT sent: the backend
      // reads the plan from the student's enrollment.
      // --------------------------------------------------------

      final requestBody = <String, dynamic>{
        'course_id': widget.courseId,

        'tutor_requests': tutorRequests,

        'learning_mode': learningMode,

        // Always sent (null for FullTime), exactly like the
        // React reference — the backend only reads them for
        // SpecificTime.
        'learning_duration':
            learningMode == 'SpecificTime' ? learningDuration : null,
        'learning_duration_unit':
            learningMode == 'SpecificTime' ? learningDurationUnit : null,

        // Optional field. The React reference omits it (the
        // backend then defaults to today); this screen keeps its
        // Course Start Date picker, so the chosen date is sent.
        'start_date': _formatDate(startDate),
      };

      debugPrint('====================================');
      debugPrint('CREATE TUTOR REQUEST');
      debugPrint('Request Body: ${jsonEncode(requestBody)}');
      debugPrint('====================================');

      final response = await ApiClient.post(
        '/api/Student/create-request',
        requestBody,
      );

      debugPrint('Create Status: ${response.statusCode}');
      debugPrint('Create Response: ${response.body}');

      final data = await ApiClient.decodeJson(response);

      if (!mounted) return;

      if (response.statusCode >= 200 &&
          response.statusCode < 300) {
        setState(() {
          isSubmitting = false;
          selectedSlots.clear();

          learningDurationController.clear();
        });

        _showSuccessDialog(
          _extractErrorMessage(
            data,
            'Tutor request created successfully.',
          ),
          data,
        );
      } else {
        setState(() {
          isSubmitting = false;
        });

        _showError(
          _extractErrorMessage(
            data,
            'Failed to create tutor request.',
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isSubmitting = false;
      });

      _showError(
        'Error creating request: ${e.toString().replaceFirst('Exception: ', '')}',
      );
    }
  }

  // ============================================================
  // SUCCESS DIALOG
  // ============================================================

  void _showSuccessDialog(String message, dynamic data) {
    final requestGroupId =
        data is Map ? data['request_group_id'] : null;

    final requestId =
        data is Map ? data['request_id'] : null;

    final totalTutors =
        data is Map ? data['total_tutors'] : null;

    final plan =
        data is Map ? data['plan_type'] : '';

    final deadline =
        data is Map ? data['response_deadline'] : null;

    final originalWeeks =
        data is Map ? data['original_duration_weeks'] : null;

    final originalClasses =
        data is Map ? data['original_classes_per_week'] : null;

    final requestedWeeks =
        data is Map ? data['requested_duration_weeks'] : null;

    final requestedClasses =
        data is Map ? data['requested_classes_per_week'] : null;

    final totalClasses =
        data is Map ? data['total_classes'] : null;

    final responseStartDate =
        data is Map ? data['start_date'] : null;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 76,
                  width: 76,
                  decoration: BoxDecoration(
                    color: Colors.teal.shade50,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_circle_rounded,
                    color: primaryColor,
                    size: 53,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Request Submitted!',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.black54,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 18),

                if (requestGroupId != null)
                  _successDetail(
                    'Request Group',
                    '#$requestGroupId',
                  ),

                if (requestId != null)
                  _successDetail(
                    'Request ID',
                    '$requestId',
                  ),

                if (totalTutors != null)
                  _successDetail(
                    'Selected Tutors',
                    '$totalTutors',
                  ),

                _successDetail('Course Plan', '$plan'),

                if (originalWeeks != null)
                  _successDetail(
                    'Original Duration',
                    '$originalWeeks weeks',
                  ),

                if (originalClasses != null)
                  _successDetail(
                    'Original Classes/Week',
                    '$originalClasses',
                  ),

                if (requestedWeeks != null)
                  _successDetail(
                    'Requested Duration',
                    '$requestedWeeks weeks',
                  ),

                if (requestedClasses != null)
                  _successDetail(
                    'Requested Classes/Week',
                    '$requestedClasses',
                  ),

                if (totalClasses != null)
                  _successDetail(
                    'Total Course Classes',
                    '$totalClasses',
                  ),

                if (responseStartDate != null)
                  _successDetail(
                    'Start Date',
                    '$responseStartDate',
                  ),

                if (deadline != null)
                  _successDetail(
                    'Response Deadline',
                    '$deadline',
                  ),

                const SizedBox(height: 14),

                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: Colors.teal.shade50,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Text(
                    'The first tutor receives your request first. '
                    'They have 2 minutes to respond before the queue proceeds.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: darkPrimaryColor,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                },
                style: _primaryButtonStyle(),
                child: const Text('Done'),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _successDetail(String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.black54,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // BOOKING CONFIRMATION DIALOG
  // ============================================================

  
void _showBookingDialog() {
  if (selectedSlots.isEmpty) {
    _showError('Select a tutor and time slot first.');
    return;
  }

  // Always select FullTime by default whenever dialog opens.
  String dialogLearningMode = 'FullTime';

  // Default duration unit.
  String dialogDurationUnit = 'Days';

  // Start with an empty duration.
  final learningDurationDialog = TextEditingController();

  DateTime dialogStartDate = startDate;

  showDialog(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            title: Row(
              children: [
                Container(
                  height: 42,
                  width: 42,
                  decoration: BoxDecoration(
                    color: Colors.teal.shade50,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.assignment_outlined,
                    color: primaryColor,
                  ),
                ),
                const SizedBox(width: 11),
                const Expanded(
                  child: Text(
                    'Confirm Request',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _dialogSectionTitle(
                      'Request Summary (Queue Order)',
                    ),

                    ...selectedSlots.entries
                        .toList()
                        .asMap()
                        .entries
                        .map((item) {
                      final position = item.key + 1;
                      final tutorId = item.value.key;
                      final slots = item.value.value;

                      final slotsText = slots
                          .map(
                            (slot) =>
                                '${slot['day']} - ${slot['time']}',
                          )
                          .join('\n');

                      return _dialogInfo(
                        Icons.person_outline,
                        '#$position ${_getTutorNameById(tutorId)}\n'
                        '$slotsText',
                      );
                    }),

                    const SizedBox(height: 20),

                    _dialogSectionTitle('Course Plan'),

                    const SizedBox(height: 9),

                    _informationBox(
                      enrolledPlanType.isNotEmpty
                          ? '$enrolledPlanType Plan'
                          : 'Your Course Plan',
                      requiredSlotsPerWeek > 0
                          ? 'This plan needs exactly '
                              '$requiredSlotsPerWeek slot(s) per '
                              'week for every tutor. The plan is '
                              'fixed by your enrollment and cannot '
                              'be changed here.'
                          : 'The plan is fixed by your enrollment '
                              'and cannot be changed here.',
                      Colors.teal,
                    ),

                    const SizedBox(height: 20),

                    // _dialogSectionTitle('Course Start Date'),

                    // const SizedBox(height: 9),

                    // InkWell(
                    //   borderRadius: BorderRadius.circular(12),
                    //   onTap: () async {
                    //     final now = DateTime.now();

                    //     final today = DateTime(
                    //       now.year,
                    //       now.month,
                    //       now.day,
                    //     );

                    //     final selected = await showDatePicker(
                    //       context: dialogContext,
                    //       initialDate:
                    //           dialogStartDate.isBefore(today)
                    //               ? today
                    //               : dialogStartDate,
                    //       firstDate: today,
                    //       lastDate: DateTime(2100),
                    //       builder: (context, child) {
                    //         return Theme(
                    //           data: Theme.of(context).copyWith(
                    //             colorScheme:
                    //                 const ColorScheme.light(
                    //               primary: primaryColor,
                    //             ),
                    //           ),
                    //           child: child!,
                    //         );
                    //       },
                    //     );

                    //     if (selected != null) {
                    //       setDialogState(() {
                    //         dialogStartDate = selected;
                    //       });
                    //     }
                    //   },
                    //   child: Container(
                    //     width: double.infinity,
                    //     padding: const EdgeInsets.all(14),
                    //     decoration: BoxDecoration(
                    //       border: Border.all(
                    //         color: Colors.grey.shade300,
                    //       ),
                    //       borderRadius: BorderRadius.circular(12),
                    //     ),
                    //     child: Row(
                    //       children: [
                    //         const Icon(
                    //           Icons.date_range_outlined,
                    //           color: primaryColor,
                    //         ),
                    //         const SizedBox(width: 10),
                    //         Expanded(
                    //           child: Text(
                    //             _formatDisplayDate(dialogStartDate),
                    //             style: const TextStyle(
                    //               fontWeight: FontWeight.w600,
                    //             ),
                    //           ),
                    //         ),
                    //         const Icon(
                    //           Icons.keyboard_arrow_down,
                    //           color: Colors.grey,
                    //         ),
                    //       ],
                    //     ),
                    //   ),
                    // ),

                    const SizedBox(height: 20),

                    // _dialogSectionTitle('Learning Mode'),

                    // const SizedBox(height: 9),

                    // DropdownButtonFormField<String>(
                    //   // FullTime is ALWAYS selected initially.
                    //   value: 'FullTime',
                    //   isExpanded: true,
                    //   decoration: _inputDecoration(
                    //     'Select learning mode',
                    //     Icons.access_time,
                    //   ),
                    //   items: const [
                    //     DropdownMenuItem(
                    //       value: 'FullTime',
                    //       child: Text('Full Time'),
                    //     ),
                    //     DropdownMenuItem(
                    //       value: 'SpecificTime',
                    //       child: Text('Specific Time'),
                    //     ),
                    //   ],
                    //   onChanged: (value) {
                    //     if (value == null) return;

                    //     setDialogState(() {
                    //       dialogLearningMode = value;
                    //     });
                    //   },
                    // ),

                    // if (dialogLearningMode == 'SpecificTime') ...[
                    //   const SizedBox(height: 12),

                    //   TextField(
                    //     controller: learningDurationDialog,
                    //     keyboardType: TextInputType.number,
                    //     decoration: _inputDecoration(
                    //       'Learning duration',
                    //       Icons.timelapse,
                    //     ),
                    //   ),

                    //   const SizedBox(height: 12),

                    //   DropdownButtonFormField<String>(
                    //     value: dialogDurationUnit,
                    //     isExpanded: true,
                    //     decoration: _inputDecoration(
                    //       'Duration unit',
                    //       Icons.schedule,
                    //     ),
                    //     items: const [
                    //       DropdownMenuItem(
                    //         value: 'Days',
                    //         child: Text('Days'),
                    //       ),
                    //       DropdownMenuItem(
                    //         value: 'Weeks',
                    //         child: Text('Weeks'),
                    //       ),
                    //       DropdownMenuItem(
                    //         value: 'Months',
                    //         child: Text('Months'),
                    //       ),
                    //     ],
                    //     onChanged: (value) {
                    //       if (value == null) return;

                    //       setDialogState(() {
                    //         dialogDurationUnit = value;
                    //       });
                    //     },
                    //   ),
                    // ],
                  ],
                ),
              ),
            ),
            actionsPadding: const EdgeInsets.fromLTRB(
              18,
              0,
              18,
              16,
            ),
            actions: [
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: isSubmitting
                          ? null
                          : () {
                              Navigator.pop(dialogContext);
                            },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: Colors.black54,
                        side: BorderSide(
                          color: Colors.grey.shade300,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),

                  const SizedBox(width: 10),

                  Expanded(
                    child: ElevatedButton(
                      onPressed: isSubmitting
                          ? null
                          : () async {
                              // Save selected learning mode.
                              learningMode = dialogLearningMode;

                              learningDurationUnit =
                                  dialogDurationUnit;

                              startDate = dialogStartDate;

                              if (learningMode == 'SpecificTime') {
                                learningDurationController.text =
                                    learningDurationDialog.text.trim();
                              } else {
                                learningDurationController.clear();
                              }

                              Navigator.pop(dialogContext);

                              await bookClassRequest();
                            },
                      style: _primaryButtonStyle(),
                      child: const Text('Send Request'),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      );
    },
  ).then((_) {
    learningDurationDialog.dispose();
  });
}


  // ============================================================
  // DIALOG HELPERS
  // ============================================================

  Widget _dialogSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 14,
        color: textColor,
      ),
    );
  }

  Widget _dialogInfo(IconData icon, String text) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.teal.shade50,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          Icon(icon, color: primaryColor, size: 19),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: darkPrimaryColor,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _informationBox(
    String title,
    String description,
    MaterialColor color,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.shade100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: color.shade800,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            style: TextStyle(
              color: color.shade800,
              fontSize: 11,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(
    String hint,
    IconData icon,
  ) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon, size: 19, color: primaryColor),
      filled: true,
      fillColor: Colors.grey.shade50,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: primaryColor,
          width: 1.5,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 14,
      ),
    );
  }

  // ============================================================
  // BUTTON STYLE
  // ============================================================

  ButtonStyle _primaryButtonStyle() {
    return ElevatedButton.styleFrom(
      backgroundColor: primaryColor,
      foregroundColor: Colors.white,
      disabledBackgroundColor: Colors.grey.shade400,
      elevation: 0,
      minimumSize: const Size(double.infinity, 48),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
    );
  }

  // ============================================================
  // ERROR MESSAGE
  // ============================================================

  void _showError(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
  }

  // ============================================================
  // MAIN SCREEN
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: textColor,
        centerTitle: true,
        title: Column(
          children: [
            const Text(
              'FIND YOUR TUTOR',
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
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Update Location',
            onPressed: isLoading ? null : _pickAndSaveStudentLocation,
            icon: const Icon(Icons.edit_location_alt_outlined),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed:
                isLoading ? null : () => fetchTutors(syncProfileLocation: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          // SEARCH AND SORTING
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 15),
            child: Column(
              children: [
                TextField(
                  controller: searchController,
                  decoration: InputDecoration(
                    hintText: 'Search tutor by name or institute...',
                    prefixIcon: const Icon(
                      Icons.search,
                      color: primaryColor,
                    ),
                    filled: true,
                    fillColor: backgroundColor,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(13),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 13,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(children: [OutlinedButton.icon(onPressed: _showAdvancedFilters, icon: const Icon(Icons.tune), label: const Text('Advanced filters')), const SizedBox(width: 12), Expanded(child: Text('${filteredTutors.length} matching tutors', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600))) ]),
                const SizedBox(height: 11),
                Row(
                  children: [
                    const Icon(
                      Icons.sort,
                      color: primaryColor,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Sort by',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: sortBy,
                        isExpanded: true,
                        decoration: InputDecoration(
                          contentPadding:
                              const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          filled: true,
                          fillColor: backgroundColor,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'feedback',
                            child: Text('Feedback'),
                          ),
                          DropdownMenuItem(
                            value: 'institute',
                            child: Text('Institute'),
                          ),
                          DropdownMenuItem(
                            value: 'grade',
                            child: Text('Grade'),
                          ),
                          DropdownMenuItem(
                            value: 'fee',
                            child: Text('Lowest Fee'),
                          ),
                        ],
                        onChanged: isLoading ? null : _changeSort,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // SELECTED TUTORS SUMMARY
          if (selectedSlots.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.teal.shade50,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: Colors.teal.shade100),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.event_available,
                        color: primaryColor,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${selectedSlots.length} tutor(s) selected',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: darkPrimaryColor,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _clearSelection,
                        child: const Text(
                          'Clear',
                          style: TextStyle(color: primaryColor),
                        ),
                      ),
                    ],
                  ),
                  ...selectedSlots.entries
                      .toList()
                      .asMap()
                      .entries
                      .map((item) {
                    final position = item.key + 1;
                    final tutorId = item.value.key;
                    final slots = item.value.value;

                    final String slotsText = slots
                        .map(
                          (slot) =>
                              '${slot['day']} ${slot['time']}',
                        )
                        .join(', ');

                    return Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '#$position  ${_getTutorNameById(tutorId)} | '
                              '$slotsText',
                              style: const TextStyle(
                                fontSize: 11,
                                color: darkPrimaryColor,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => _removeTutor(tutorId),
                            child: const Icon(
                              Icons.close,
                              size: 16,
                              color: Colors.black45,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),

          // INSTRUCTIONS
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline,
                  size: 17,
                  color: Colors.grey,
                ),
                const SizedBox(width: 7),
                const Expanded(
                  child: Text(
                    'Select a time slot on each tutor you want. '
                    'You can choose multiple tutors, each with their own day and time. '
                    'The first selected tutor gets your request first.',
                    style: TextStyle(
                      color: Colors.black54,
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // TUTOR LIST
          Expanded(
            child: isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: primaryColor,
                    ),
                  )
                : filteredTutors.isEmpty
                    ? _buildEmptyView()
                    : RefreshIndicator(
                        color: primaryColor,
                        onRefresh: () =>
                            fetchTutors(syncProfileLocation: true),
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(
                            16,
                            8,
                            16,
                            20,
                          ),
                          itemCount: filteredTutors.length,
                          itemBuilder: (context, index) {
                            return _buildTutorCard(
                              filteredTutors[index],
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),

      // BOTTOM BARS: compare bar + request button
      bottomNavigationBar: _buildBottomBars(),
    );
  }

  // ============================================================
  // BOTTOM BARS (COMPARE TUTORS + BOOKING)
  // ============================================================

  Widget? _buildBottomBars() {
    final CompareSelectionStore compareStore =
        CompareSelectionStore.instance;

    final bool showCompareBar = compareStore.count > 0;
    final bool showBookingBar = selectedSlots.isNotEmpty;

    if (!showCompareBar && !showBookingBar) return null;

    return SafeArea(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 12,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showCompareBar)
              CompareActionBar(
                tutors: compareStore.selectedTutors,
                onCompare: _openCompareScreen,
                onRemove: (int tutorId) {
                  compareStore.remove(tutorId);
                  setState(() {});
                },
                onClear: () {
                  compareStore.clear();
                  setState(() {});
                },
              ),
            if (showBookingBar)
              Padding(
                padding: const EdgeInsets.all(14),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed:
                        isSubmitting ? null : _showBookingDialog,
                    icon: const Icon(Icons.send_rounded),
                    label: Text(
                      'Continue with ${selectedSlots.length} Tutor(s)',
                    ),
                    style: _primaryButtonStyle(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // EMPTY / ERROR VIEW
  // ============================================================

  Widget _buildEmptyView() {
    final hasError = errorMessage.isNotEmpty;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              height: 90,
              width: 90,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                shape: BoxShape.circle,
              ),
              child: Icon(
                hasError
                    ? Icons.location_off_outlined
                    : Icons.person_search_outlined,
                size: 43,
                color: Colors.grey.shade400,
              ),
            ),
            const SizedBox(height: 17),
            Text(
              hasError ? 'Unable to Load Tutors' : 'No Tutors Found',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasError
                  ? errorMessage
                  : 'No tutors are currently available for this course.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.black54,
                fontSize: 13,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: () => fetchTutors(syncProfileLocation: true),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try Again'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                ),
                if (hasError &&
                    errorMessage.toLowerCase().contains('location'))
                  OutlinedButton.icon(
                    onPressed: _pickAndSaveStudentLocation,
                    icon: const Icon(Icons.edit_location_alt_outlined),
                    label: const Text('Set Location'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryColor,
                      side: const BorderSide(color: primaryColor),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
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
  // TUTOR CARD
  // ============================================================

  Widget _buildTutorCard(dynamic tutor) {
    if (tutor is! Map) {
      return const SizedBox.shrink();
    }

    final tutorId = _getTutorId(tutor);
    final tutorName = _getTutorName(tutor);

    final initials = tutorName
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .map((word) => word[0])
        .take(2)
        .join()
        .toUpperCase();

    final rating = _getRating(tutor);
    final reviews = _getReviewCount(tutor);
    final locationAvailable = _isTutorLocationAvailable(tutor);
    final distanceKm = _getDistanceKm(tutor);
    final travelTimeMinutes = _getTravelTimeMinutes(tutor);
    final travelStatus = _getTravelStatus(tutor);
    final travelMessage = _getTravelMessage(tutor);

    final grade = _getGrade(tutor);
    final institute = _getInstitute(tutor);
    final price = _getHourlyPrice(tutor);
    final location = _getLocation(tutor);

    final slots = _getSlots(tutor);

    final isSelected =
        tutorId != null && selectedSlots.containsKey(tutorId);

    final bool isComparing =
        tutorId != null && CompareSelectionStore.instance.contains(tutorId);

    final selectedSlotsOfTutor =
        isSelected ? selectedSlots[tutorId] : null;

    final teachers = _getPreviousTeachers(tutor);
    final languages = _getProgrammingLanguages(tutor);
    final labCompleted = _getLabCompleted(tutor);

    // NOTE: no "tutorId!" and no "tutorId == null" here —
    // the analyzer promotes tutorId through the isSelected
    // boolean, so both would be flagged. indexWhere()
    // compares safely under every analyzer version and
    // keeps the badge null unless the tutor is selected.
    final selectionNumber = isSelected
        ? selectedSlots.keys.toList().indexWhere((id) => id == tutorId) + 1
        : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isSelected
              ? primaryColor
              : isComparing
                  ? const Color(0xFF7FC8BC)
                  : Colors.grey.shade200,
          width: isSelected ? 1.6 : (isComparing ? 1.3 : 1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.035),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // TUTOR HEADER
          Row(
            children: [
              Container(
                height: 52,
                width: 52,
                decoration: BoxDecoration(
                  color: Colors.teal.shade50,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Text(
                    initials.isEmpty ? 'T' : initials,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: primaryColor,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tutorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          color: Colors.amber,
                          size: 17,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '${rating.toStringAsFixed(1)} ($reviews reviews)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.black54,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (selectionNumber != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: primaryColor,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    '#$selectionNumber',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              if (selectionNumber != null) const SizedBox(width: 6),

              // FAVOURITE TUTORS: save / remove this tutor from the
              // student's favourite list (heart icon).
              FavouriteHeartButton(
                key: ValueKey('favourite-heart-$tutorId'),
                tutorId: tutorId,
                tutorName: tutorName,
              ),

              // COMPARE TUTORS: add / remove this tutor from the
              // side-by-side comparison (maximum 3 tutors).
              CompareToggleChip(
                key: ValueKey('compare-toggle-$tutorId'),
                selected: isComparing,
                position: CompareSelectionStore.instance.positionOf(
                  tutorId ?? -1,
                ),
                onTap: isSubmitting ? null : () => _toggleCompare(tutor),
              ),
            ],
          ),

          if (isSelected &&
              selectedSlotsOfTutor != null &&
              selectedSlotsOfTutor.isNotEmpty) ...[
            const SizedBox(height: 10),
            _statusLabel(
              'Selected: '
              '${selectedSlotsOfTutor.map((slot) => '${slot['day']} ${slot['time']}').join(', ')}'
              ' — queue position $selectionNumber',
              Icons.check_circle,
              Colors.green,
            ),
          ],

          const SizedBox(height: 15),

          // LOCATION & TRAVEL TIME
          Row(
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: 17,
                color: primaryColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  locationAvailable ? location : 'Tutor location unavailable',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.black54,
                  ),
                ),
              ),
              if (travelStatus == 'ok' &&
                  distanceKm != null &&
                  travelTimeMinutes != null) ...[
                const Icon(
                  Icons.directions_car_outlined,
                  size: 15,
                  color: primaryColor,
                ),
                const SizedBox(width: 4),
                const Text(
                  'Driving',
                  style: TextStyle(
                    fontSize: 11,
                    color: primaryColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 8),

          if (travelStatus == 'ok' &&
              distanceKm != null &&
              travelTimeMinutes != null)
            _statusLabel(
              _formatTravelSummary(distanceKm, travelTimeMinutes),
              Icons.directions_car_outlined,
              primaryColor,
            )
          else if (!locationAvailable ||
              travelStatus == 'location_unavailable')
            _statusLabel(
              travelMessage.isNotEmpty
                  ? travelMessage
                  : 'Tutor location is unavailable.',
              Icons.location_off_outlined,
              Colors.orange.shade800,
            )
          else if (travelStatus == 'route_unavailable')
            _statusLabel(
              travelMessage.isNotEmpty
                  ? travelMessage
                  : 'No drivable road route available.',
              Icons.alt_route_outlined,
              Colors.orange.shade800,
            )
          else
            _statusLabel(
              travelMessage.isNotEmpty
                  ? travelMessage
                  : 'Unable to calculate road travel time right now.',
              Icons.warning_amber_rounded,
              Colors.red.shade700,
            ),

          const SizedBox(height: 14),

          _buildDetailRow(
            Icons.school_outlined,
            'Grade',
            grade,
          ),

          _buildDetailRow(
            Icons.account_balance_outlined,
            'Institute',
            institute,
          ),

          _buildDetailRow(
            Icons.payments_outlined,
            'Hourly Fee',
            price,
            valueColor: primaryColor,
          ),

          const SizedBox(height: 15),

          // PREVIOUS TEACHERS
          _buildSectionHeading(
            Icons.person_search_outlined,
            'Previously Studied Under',
          ),

          const SizedBox(height: 9),

          if (teachers.isEmpty)
            _emptyDetail(
              'No previous teacher information provided.',
            )
          else
            ...teachers.map((teacher) {
              if (teacher is! Map) {
                return const SizedBox.shrink();
              }

              final name = _displayValue(
                teacher['teacher_name'],
                'Unknown Teacher',
              );

              final teacherInstitute = _displayValue(
                teacher['institute'],
              );

              final year = _displayValue(
                teacher['study_year'],
              );

              final description = _displayValue(
                teacher['description'],
                '',
              );

              return Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 7),
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Institute: $teacherInstitute',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black54,
                      ),
                    ),
                    if (year != 'Not provided')
                      Text(
                        'Study year: $year',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.black54,
                        ),
                      ),
                    if (description.isNotEmpty)
                      Text(
                        'Details: $description',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.black54,
                        ),
                      ),
                  ],
                ),
              );
            }),

          const SizedBox(height: 12),

          // LAB STATUS
          _buildSectionHeading(
            Icons.science_outlined,
            'Course Lab',
          ),

          const SizedBox(height: 8),

          _statusLabel(
            labCompleted
                ? 'Lab Completed'
                : 'Lab Not Completed / Not Confirmed',
            labCompleted
                ? Icons.check_circle
                : Icons.info_outline,
            labCompleted ? Colors.green : Colors.orange,
          ),

          const SizedBox(height: 15),

          // PROGRAMMING LANGUAGES
          _buildSectionHeading(
            Icons.code,
            'Programming Languages',
          ),

          const SizedBox(height: 8),

          if (languages.isEmpty)
            _emptyDetail(
              'No programming languages provided for this course.',
            )
          else
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: languages.map((language) {
                final name = language is Map
                    ? _displayValue(
                        language['language_name'],
                        'Unknown',
                      )
                    : language.toString();

                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.deepPurple.shade50,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    name,
                    style: TextStyle(
                      color: Colors.deepPurple.shade700,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              }).toList(),
            ),

          const SizedBox(height: 17),

          // AVAILABLE SLOTS
          _buildSectionHeading(
            Icons.schedule,
            'Available Time Slots',
          ),

          const SizedBox(height: 10),

          if (slots.isEmpty)
            _emptyDetail('No available time slots.')
          else
            ...slots.map((slot) {
              return _buildAvailableSlot(
                tutorId: tutorId,
                day: slot['day'].toString(),
                time: slot['time'].toString(),
              );
            }),
        ],
      ),
    );
  }

  // ============================================================
  // SECTION HEADING
  // ============================================================

  Widget _buildSectionHeading(
    IconData icon,
    String title,
  ) {
    return Row(
      children: [
        Icon(
          icon,
          color: primaryColor,
          size: 18,
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: textColor,
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // DETAIL ROW
  // ============================================================

  Widget _buildDetailRow(
    IconData icon,
    String title,
    String value, {
    Color? valueColor,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(
        horizontal: 11,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: primaryColor,
          ),
          const SizedBox(width: 9),
          SizedBox(
            width: 75,
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.black54,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: valueColor ?? textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // STATUS LABEL
  // ============================================================

  Widget _statusLabel(
    String title,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(0.09),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // EMPTY DETAIL
  // ============================================================

  Widget _emptyDetail(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        message,
        style: const TextStyle(
          fontSize: 11,
          color: Colors.grey,
        ),
      ),
    );
  }

  // ============================================================
  // AVAILABLE SLOT (PER TUTOR)
  // ============================================================

  Widget _buildAvailableSlot({
    required int? tutorId,
    required String day,
    required String time,
  }) {
    final isSelected = tutorId != null &&
        _isSlotSelected(tutorId, day, time);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 9,
      ),
      decoration: BoxDecoration(
        color: isSelected
            ? Colors.teal.shade50
            : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: isSelected
              ? primaryColor
              : Colors.grey.shade200,
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.calendar_today_outlined,
            size: 15,
            color: primaryColor,
          ),
          const SizedBox(width: 7),
          Expanded(
            flex: 3,
            child: Text(
              day,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Icon(
            Icons.access_time,
            size: 15,
            color: primaryColor,
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 4,
            child: Text(
              time,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 5),
          SizedBox(
            height: 34,
            child: ElevatedButton(
              onPressed: tutorId == null
                  ? null
                  : () => _toggleSlot(tutorId, day, time),
              style: ElevatedButton.styleFrom(
                backgroundColor: isSelected
                    ? darkPrimaryColor
                    : primaryColor,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                isSelected ? 'Selected' : 'Select',
                style: const TextStyle(fontSize: 10),
              ),
            ),
          ),
        ],
      ),
    );
  }
}










































// import 'dart:convert';
// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/CompareTutorsScreen.dart';
// import 'package:house_of_tutor/CompareWidgets.dart';
// import 'package:house_of_tutor/MapLocationScreen.dart';
// import 'package:house_of_tutor/services/api_client.dart';
// import 'package:house_of_tutor/services/auth_store.dart';
// import 'package:house_of_tutor/services/compare_selection_store.dart';
// import 'package:latlong2/latlong.dart';

// class StudentFindTutor extends StatefulWidget {
//   final int courseId;
//   final String courseName;
//   final double? userLat;
//   final double? userLng;
//   final int? recommendedTutorId;

//   const StudentFindTutor({
//     super.key,
//     required this.courseId,
//     required this.courseName,
//     this.userLat,
//     this.userLng,
//     this.recommendedTutorId,
//   });

//   @override
//   State<StudentFindTutor> createState() => _StudentFindTutorState();
// }

// class _StudentFindTutorState extends State<StudentFindTutor> {
//   // ============================================================
//   // COLORS
//   // ============================================================

//   static const Color primaryColor = Color(0xFF1E8E7E);
//   static const Color darkPrimaryColor = Color(0xFF176B60);
//   static const Color backgroundColor = Color(0xFFF4F6F8);
//   static const Color textColor = Color(0xFF263238);

//   // ============================================================
//   // STATE
//   // ============================================================

//   bool isLoading = true;
//   bool isSubmitting = false;

//   List<dynamic> tutorsList = [];
//   List<dynamic> filteredTutors = [];

//   String errorMessage = '';
//   String sortBy = 'feedback';
//   // Advanced tutor filters (values are applied together with name search).
//   double? minRating, minFee, maxFee;
//   int? minExperience;
//   String qualificationFilter = '';
//   bool labOnly = false;
//   double? maxDistance;
//   final maxDistanceController = TextEditingController();
//   final minRatingController = TextEditingController();
//   final minFeeController = TextEditingController();
//   final maxFeeController = TextEditingController();
//   final experienceController = TextEditingController();
//   final qualificationController = TextEditingController();

//   final TextEditingController searchController =
//       TextEditingController();

//   final TextEditingController learningDurationController =
//       TextEditingController();

//   // Each tutor has its OWN selected weekly slots.
//   // Key = tutorId, Value = list of {'day': ..., 'time': ...}
//   // The enrolled course plan decides how many slots per week
//   // each tutor needs (Normal = 1, Fast Track 8w/2 = 2, Fast
//   // Track 4w/4 = 4). The backend rejects the request when a
//   // tutor does not have exactly that many slots.
//   // Map literal is a LinkedHashMap, so selection order
//   // (queue order) is preserved.
//   final Map<int, List<Map<String, String>>> selectedSlots =
//       <int, List<Map<String, String>>>{};

//   // Filled from the search response wrapper (plan_type /
//   // required_slots_per_week) so the dialog and the pre-submit
//   // check can enforce the enrolled plan. The backend takes
//   // the plan from the student's enrollment, NOT from the
//   // request body, so there is no plan selector anymore.
//   String enrolledPlanType = '';
//   int requiredSlotsPerWeek = 0;

//   String learningMode = 'FullTime';
//   String learningDurationUnit = 'Days';

//   DateTime startDate = DateTime.now();

//   double? activeUserLat;
//   double? activeUserLng;

//   @override
//   void initState() {
//     super.initState();
//     activeUserLat = widget.userLat;
//     activeUserLng = widget.userLng;
//     searchController.addListener(_filterTutors);

//     // Compare Tutors: a comparison only makes sense inside one course,
//     // so starting a session for this course clears a previous selection.
//     CompareSelectionStore.instance.startSession(widget.courseId);
//     CompareSelectionStore.instance.addListener(_onCompareSelectionChanged);

//     fetchTutors();
//   }

//   // ============================================================
//   // COMPARE TUTORS
//   // ============================================================

//   void _onCompareSelectionChanged() {
//     if (!mounted) return;

//     setState(() {});
//   }

//   /// Adds / removes a tutor from the comparison list (max 3).
//   void _toggleCompare(dynamic tutor) {
//     if (tutor is! Map) return;

//     final int? tutorId = _getTutorId(tutor);

//     if (tutorId == null) return;

//     final CompareToggleResult result = CompareSelectionStore.instance.toggle(
//       tutorId,
//       Map<String, dynamic>.from(tutor),
//     );

//     if (!mounted) return;

//     if (result == CompareToggleResult.limitReached) {
//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text(
//             'You can compare a maximum of '
//             '${CompareSelectionStore.maxTutors} tutors. Remove one to add '
//             'another tutor.',
//           ),
//         ),
//       );
//       return;
//     }
//   }

//   /// Opens the side-by-side comparison screen for the selected tutors.
//   Future<void> _openCompareScreen() async {
//     final CompareSelectionStore store = CompareSelectionStore.instance;

//     if (!store.canCompare) {
//       ScaffoldMessenger.of(context).showSnackBar(
//         const SnackBar(
//           content: Text(
//             'Select at least 2 tutors to compare them side by side.',
//           ),
//         ),
//       );
//       return;
//     }

//     await Navigator.push(
//       context,
//       MaterialPageRoute(
//         builder: (_) => CompareTutorsScreen(
//           courseId: widget.courseId,
//           courseName: widget.courseName,
//           tutorIds: store.tutorIds,
//         ),
//       ),
//     );

//     if (!mounted) return;

//     // The comparison screen can remove tutors; rebuild so the search
//     // results and the compare bar show the current selection.
//     setState(() {});
//   }

//   @override
//   void dispose() {
//     CompareSelectionStore.instance.removeListener(_onCompareSelectionChanged);
//     searchController.dispose();
//     learningDurationController.dispose();
//     minRatingController.dispose();
//     minFeeController.dispose();
//     maxFeeController.dispose();
//     experienceController.dispose();
//     qualificationController.dispose();
//     maxDistanceController.dispose();
//     super.dispose();
//   }

//   // ============================================================
//   // LOCATION
//   // ============================================================

//   bool _isValidLatitude(double value) =>
//       !value.isNaN && !value.isInfinite && value >= -90 && value <= 90;

//   bool _isValidLongitude(double value) =>
//       !value.isNaN && !value.isInfinite && value >= -180 && value <= 180;

//   bool _isValidCoordinates(double? lat, double? lng) {
//     if (lat == null || lng == null) return false;
//     if (!_isValidLatitude(lat) || !_isValidLongitude(lng)) return false;
//     if (lat.abs() < 1e-6 && lng.abs() < 1e-6) return false;
//     return true;
//   }

//   Future<Map<String, double>?> _syncStudentLocationFromProfile() async {
//     try {
//       final response = await ApiClient.get('/api/Student/my-profile');
//       if (response.statusCode == 200) {
//         final decoded = await ApiClient.decodeJson(response);
//         final dynamic data = decoded is Map && decoded['data'] is Map
//             ? decoded['data']
//             : decoded;
//         if (data is Map) {
//           final dynamic rawLat = data['latitude'];
//           final dynamic rawLng = data['longitude'];
//           final double? lat = rawLat is num
//               ? rawLat.toDouble()
//               : double.tryParse(rawLat?.toString() ?? '');
//           final double? lng = rawLng is num
//               ? rawLng.toDouble()
//               : double.tryParse(rawLng?.toString() ?? '');

//           if (_isValidCoordinates(lat, lng)) {
//             await AuthStore.instance.saveLocation(
//               latitude: lat!,
//               longitude: lng!,
//             );
//             activeUserLat = lat;
//             activeUserLng = lng;
//             return {'latitude': lat, 'longitude': lng};
//           }
//         }
//       }
//     } catch (e) {
//       debugPrint('StudentFindTutor profile location sync skipped: $e');
//     }
//     return null;
//   }

//   Future<Map<String, double>?> _getUserLocation({
//     bool syncFromProfile = false,
//   }) async {
//     if (syncFromProfile) {
//       final synced = await _syncStudentLocationFromProfile();
//       if (synced != null) return synced;
//     }

//     await AuthStore.instance.hydrate();
//     final storedLat = AuthStore.instance.lastLat;
//     final storedLng = AuthStore.instance.lastLng;

//     // Prefer AuthStore if updated more recently than widget arguments,
//     // or fall back to widget arguments when AuthStore is empty.
//     if (_isValidCoordinates(storedLat, storedLng)) {
//       activeUserLat = storedLat;
//       activeUserLng = storedLng;
//       return {
//         'latitude': storedLat!,
//         'longitude': storedLng!,
//       };
//     }

//     if (_isValidCoordinates(activeUserLat, activeUserLng)) {
//       return {
//         'latitude': activeUserLat!,
//         'longitude': activeUserLng!,
//       };
//     }

//     return await _syncStudentLocationFromProfile();
//   }

//   Future<void> _pickAndSaveStudentLocation() async {
//     final LatLng? picked = await Navigator.push<LatLng>(
//       context,
//       MaterialPageRoute(
//         builder: (_) => const MapLocationScreen(),
//       ),
//     );

//     if (picked == null || !mounted) return;

//     await AuthStore.instance.hydrate();
//     final int? userId = AuthStore.instance.userId;

//     if (userId != null) {
//       try {
//         await ApiClient.post('/api/Auth/update-location', {
//           'userId': userId,
//           'latitude': picked.latitude,
//           'longitude': picked.longitude,
//         });
//       } catch (e) {
//         debugPrint('Update location API skipped: $e');
//       }
//     }

//     await AuthStore.instance.saveLocation(
//       latitude: picked.latitude,
//       longitude: picked.longitude,
//     );

//     if (!mounted) return;

//     setState(() {
//       activeUserLat = picked.latitude;
//       activeUserLng = picked.longitude;
//     });

//     await fetchTutors();
//   }

//   // ============================================================
//   // GENERAL HELPERS
//   // ============================================================

//   String _displayValue(
//     dynamic value, [
//     String fallback = 'Not provided',
//   ]) {
//     if (value == null) return fallback;

//     final result = value.toString().trim();

//     if (result.isEmpty || result.toLowerCase() == 'null') {
//       return fallback;
//     }

//     return result;
//   }

//   dynamic _firstValue(Map item, List<String> keys) {
//     for (final key in keys) {
//       final value = item[key];

//       if (value != null &&
//           value.toString().trim().isNotEmpty) {
//         return value;
//       }
//     }

//     return null;
//   }

//   double _toDouble(dynamic value) {
//     if (value is num) return value.toDouble();
//     return double.tryParse(value?.toString().trim() ?? '') ?? 0;
//   }

//   int _toInt(dynamic value) {
//     if (value is num) return value.toInt();
//     return int.tryParse(value?.toString().trim() ?? '') ?? 0;
//   }

//   int? _toIntNullable(dynamic value) {
//     if (value is num) return value.toInt();
//     return int.tryParse(value?.toString().trim() ?? '');
//   }

//   bool _toBool(dynamic value) {
//     if (value == true) return true;
//     if (value == false || value == null) return false;

//     return value.toString().toLowerCase() == 'true' ||
//         value.toString() == '1';
//   }

//   String _formatDate(DateTime date) {
//     final year = date.year.toString().padLeft(4, '0');
//     final month = date.month.toString().padLeft(2, '0');
//     final day = date.day.toString().padLeft(2, '0');

//     return '$year-$month-$day';
//   }

//   String _formatDisplayDate(DateTime date) {
//     return '${date.day.toString().padLeft(2, '0')}/'
//         '${date.month.toString().padLeft(2, '0')}/'
//         '${date.year}';
//   }

//   String _extractErrorMessage(dynamic data, String fallback) {
//     if (data is Map) {
//       final message = data['message'] ?? data['error'];

//       if (message != null &&
//           message.toString().trim().isNotEmpty) {
//         return message.toString();
//       }
//     }

//     return fallback;
//   }

//   // ============================================================
//   // TUTOR INFORMATION
//   // ============================================================

//   int? _getTutorId(dynamic tutor) {
//     if (tutor is! Map) return null;

//     return _toIntNullable(
//       _firstValue(tutor, [
//         'tutor_id',
//         'tutorId',
//         'id',
//       ]),
//     );
//   }

//   String _getTutorName(dynamic tutor) {
//     if (tutor is! Map) return 'Tutor';

//     return _displayValue(
//       _firstValue(tutor, [
//         'tutor_name',
//         'tutorName',
//         'name',
//         'full_name',
//         'fullName',
//       ]),
//       'Tutor',
//     );
//   }

//   String _getTutorNameById(int tutorId) {
//     for (final tutor in tutorsList) {
//       if (_getTutorId(tutor) == tutorId) {
//         return _getTutorName(tutor);
//       }
//     }
//     return 'Tutor #$tutorId';
//   }

//   String _getInstitute(dynamic tutor) {
//     if (tutor is! Map) return 'Not provided';

//     return _displayValue(
//       _firstValue(tutor, ['institute', 'Institute']),
//     );
//   }

//   String _getGrade(dynamic tutor) {
//     if (tutor is! Map) return 'Not provided';

//     return _displayValue(
//       _firstValue(tutor, ['grade', 'Grade']),
//     );
//   }

//   String _getHourlyPrice(dynamic tutor) {
//     if (tutor is! Map) return 'Not provided';

//     final value = _firstValue(tutor, [
//       'hourly_rate',
//       'hourlyRate',
//     ]);

//     if (value == null) return 'Not provided';

//     final amount = double.tryParse(value.toString());

//     if (amount == null) return 'Not provided';

//     final formatted = amount == amount.roundToDouble()
//         ? amount.toStringAsFixed(0)
//         : amount.toStringAsFixed(2);

//     return 'Rs. $formatted / hour';
//   }

//   double _getRating(dynamic tutor) {
//     if (tutor is! Map) return 0;

//     return _toDouble(
//       _firstValue(tutor, [
//         'average_rating',
//         'averageRating',
//       ]),
//     );
//   }

//   int _getReviewCount(dynamic tutor) {
//     if (tutor is! Map) return 0;

//     return _toInt(
//       _firstValue(tutor, [
//         'total_reviews',
//         'totalReviews',
//       ]),
//     );
//   }

//   String _getLocation(dynamic tutor) {
//     if (tutor is! Map) return 'Location unavailable';

//     return _displayValue(
//       _firstValue(tutor, ['location', 'address']),
//       'Location unavailable',
//     );
//   }

//   bool _isTutorLocationAvailable(dynamic tutor) {
//     if (tutor is! Map) return false;

//     final dynamic flag = tutor['is_location_available'] ?? tutor['isLocationAvailable'];
//     if (flag is bool) return flag;
//     if (flag != null) {
//       final str = flag.toString().trim().toLowerCase();
//       if (str == 'false' || str == '0') return false;
//       if (str == 'true' || str == '1') return true;
//     }

//     final status = tutor['travel_status']?.toString().trim().toLowerCase() ?? '';
//     if (status == 'location_unavailable') return false;

//     return _getDistanceKm(tutor) != null || _getLocation(tutor) != 'Location unavailable';
//   }

//   double? _getDistanceKm(dynamic tutor) {
//     if (tutor is! Map) return null;
//     final raw = tutor['distance_km'] ?? tutor['distanceKm'] ?? tutor['distance'];
//     if (raw == null) return null;
//     if (raw is num) {
//       final v = raw.toDouble();
//       return (v.isNaN || v.isInfinite) ? null : v;
//     }
//     final parsed = double.tryParse(raw.toString().trim());
//     return (parsed == null || parsed.isNaN || parsed.isInfinite) ? null : parsed;
//   }

//   int? _getTravelTimeMinutes(dynamic tutor) {
//     if (tutor is! Map) return null;
//     final raw = tutor['travel_time_minutes'] ?? tutor['travelTimeMinutes'];
//     if (raw == null) return null;
//     if (raw is num) return raw.round();
//     final parsed = double.tryParse(raw.toString().trim());
//     return parsed?.round();
//   }

//   String _getTravelStatus(dynamic tutor) {
//     if (tutor is! Map) return 'location_unavailable';

//     final explicit = (tutor['travel_status'] ?? tutor['travelStatus'])
//             ?.toString()
//             .trim()
//             .toLowerCase() ??
//         '';
//     if (explicit.isNotEmpty) return explicit;

//     if (!_isTutorLocationAvailable(tutor)) return 'location_unavailable';
//     if (_getDistanceKm(tutor) != null && _getTravelTimeMinutes(tutor) != null) {
//       return 'ok';
//     }
//     return 'routing_error';
//   }

//   String _getTravelMessage(dynamic tutor) {
//     if (tutor is! Map) return '';
//     return (tutor['travel_message'] ?? tutor['travelMessage'])?.toString().trim() ?? '';
//   }

//   String _formatTravelSummary(double distanceKm, int travelTimeMinutes) {
//     final distanceText = distanceKm.toStringAsFixed(1);
//     final minuteUnit = travelTimeMinutes == 1 ? 'minute' : 'minutes';
//     return 'Distance: $distanceText KM | Travel Time: $travelTimeMinutes $minuteUnit';
//   }

//   List<dynamic> _getPreviousTeachers(dynamic tutor) {
//     if (tutor is! Map) return [];

//     final data = tutor['previous_teachers'];
//     return data is List ? data : [];
//   }

//   List<dynamic> _getProgrammingLanguages(dynamic tutor) {
//     if (tutor is! Map) return [];

//     final data = tutor['programming_languages'];
//     return data is List ? data : [];
//   }

//   bool _getLabCompleted(dynamic tutor) {
//     if (tutor is! Map) return false;
//     return _toBool(tutor['lab_completed']);
//   }

//   // ============================================================
//   // AVAILABLE SLOTS
//   // ============================================================

//   List<dynamic> _getSlots(dynamic tutor) {
//     if (tutor is! Map) return [];

//     final rawSlots = tutor['common_slots'];

//     if (rawSlots is! List) return [];

//     return rawSlots.where((slot) {
//       if (slot is! Map) return false;

//       final day = slot['day']?.toString().trim() ?? '';
//       final time = slot['time']?.toString().trim() ?? '';

//       // If the backend supplies is_available, respect its value.
//       // If the property is absent, the slot is treated as available.
//       final availability = slot['is_available'];

//       final available =
//           availability == null || _toBool(availability);

//       return available && day.isNotEmpty && time.isNotEmpty;
//     }).toList();
//   }

//   // ============================================================
//   // FETCH VISITING TUTORS
//   // ============================================================

//   Future<void> fetchTutors({bool syncProfileLocation = false}) async {
//     if (!mounted) return;

//     setState(() {
//       isLoading = true;
//       errorMessage = '';
//     });

//     try {
//       final location = await _getUserLocation(
//         syncFromProfile: syncProfileLocation,
//       );

//       if (location == null) {
//         throw Exception(
//           'Your location is not available. Please update your location and try again.',
//         );
//       }

//       final userLat = location['latitude']!;
//       final userLng = location['longitude']!;

//       final endpoint =
//           '/api/Student/search-by-time-location-visiting-tutor'
//           '?userLat=$userLat'
//           '&userLng=$userLng'
//           '&courseId=${widget.courseId}'
//           '&sortBy=$sortBy';

//       debugPrint('VISITING TUTOR SEARCH: $endpoint');

//       final response = await ApiClient.get(endpoint);

//       debugPrint('Search Status: ${response.statusCode}');
//       debugPrint('Search Response: ${response.body}');

//       final data = await ApiClient.decodeJson(response);

//       if (!mounted) return;

//       if (response.statusCode >= 200 &&
//           response.statusCode < 300) {
//         List<dynamic> tutors = [];

//         if (data is Map && data['tutors'] is List) {
//           tutors = data['tutors'];
//         } else if (data is List) {
//           tutors = data;
//         }

//         if (data is Map) {
//           enrolledPlanType =
//               data['plan_type']?.toString() ?? '';

//           final dynamic required =
//               data['required_slots_per_week'];

//           requiredSlotsPerWeek =
//               required is num ? required.toInt() : 0;
//         }

//         final recommendedId = widget.recommendedTutorId;
//         if (recommendedId != null) {
//           final index = tutors.indexWhere(
//             (tutor) => _getTutorId(tutor) == recommendedId,
//           );
//           if (index > 0) {
//             final selectedTutor = tutors.removeAt(index);
//             tutors.insert(0, selectedTutor);
//           }
//         }

//         setState(() {
//           tutorsList = tutors;
//           filteredTutors = List.from(tutors);
//           errorMessage = '';
//           isLoading = false;
//         });

//         _filterTutors();
//       } else {
//         setState(() {
//           tutorsList = [];
//           filteredTutors = [];
//           errorMessage = _extractErrorMessage(
//             data,
//             'No tutors available.',
//           );
//           isLoading = false;
//         });
//       }
//     } catch (e) {
//       debugPrint('StudentFindTutor Error: $e');

//       if (!mounted) return;

//       setState(() {
//         isLoading = false;
//         tutorsList = [];
//         filteredTutors = [];
//         errorMessage = e.toString().replaceFirst(
//               'Exception: ',
//               '',
//             );
//       });
//     }
//   }

//   // ============================================================
//   // SEARCH AND SORT
//   // ============================================================

//   Widget _filterInput(TextEditingController controller, String label, String hint, {bool decimal = false}) =>
//       SizedBox(width: 125, child: TextField(controller: controller,
//         keyboardType: TextInputType.numberWithOptions(decimal: decimal),
//         decoration: InputDecoration(labelText: label, hintText: hint, isDense: true)));

//   double? _parseFilterNumber(String value) {
//     final cleaned = value.trim().replaceAll(',', '');
//     return cleaned.isEmpty ? null : double.tryParse(cleaned);
//   }

//   void _applyAdvancedFilters(BuildContext sheetContext) {
//     final minRatingValue = _parseFilterNumber(minRatingController.text);
//     final minFeeValue = _parseFilterNumber(minFeeController.text);
//     final maxFeeValue = _parseFilterNumber(maxFeeController.text);
//     final maxDistanceValue = _parseFilterNumber(maxDistanceController.text);
//     final experienceText = experienceController.text.trim();
//     final experienceValue = experienceText.isEmpty ? null : int.tryParse(experienceText);
//     final invalidNumber = (minRatingController.text.trim().isNotEmpty && minRatingValue == null) ||
//         (minFeeController.text.trim().isNotEmpty && minFeeValue == null) ||
//         (maxFeeController.text.trim().isNotEmpty && maxFeeValue == null) ||
//         (maxDistanceController.text.trim().isNotEmpty && maxDistanceValue == null) ||
//         (experienceText.isNotEmpty && experienceValue == null);
//     String? error;
//     if (invalidNumber) error = 'Enter valid numeric values in the filters.';
//     if (minRatingValue != null && (minRatingValue < 0 || minRatingValue > 5)) error = 'Rating must be between 0 and 5.';
//     if (minFeeValue != null && maxFeeValue != null && minFeeValue > maxFeeValue) error = 'Minimum fee cannot exceed maximum fee.';
//     if (experienceValue != null && experienceValue < 0) error = 'Experience cannot be negative.';
//     if (maxDistanceValue != null && maxDistanceValue < 0) error = 'Maximum distance cannot be negative.';
//     if (error != null) {
//       ScaffoldMessenger.of(this.context).showSnackBar(SnackBar(content: Text(error)));
//       return;
//     }
//     setState(() {
//       minRating = minRatingValue;
//       minFee = minFeeValue;
//       maxFee = maxFeeValue;
//       minExperience = experienceValue;
//       maxDistance = maxDistanceValue;
//       qualificationFilter = qualificationController.text.trim();
//     });
//     _filterTutors();
//     Navigator.of(sheetContext).pop();
//   }

//   Future<void> _showAdvancedFilters() async {
//     await showModalBottomSheet<void>(
//       context: context, isScrollControlled: true, useSafeArea: true,
//       constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.82),
//       builder: (context) => Padding(
//         padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
//         child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
//           Row(children: [const Expanded(child: Text('Advanced filters', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),), IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))]),
//           Wrap(spacing: 10, runSpacing: 8, children: [
//             _filterInput(minRatingController, 'Min rating', '0–5', decimal: true),
//             _filterInput(minFeeController, 'Min fee', 'PKR', decimal: true),
//             _filterInput(maxFeeController, 'Max fee', 'PKR', decimal: true),
//             _filterInput(experienceController, 'Experience (years)', 'e.g. 3'),
//             _filterInput(maxDistanceController, 'Max distance', 'km', decimal: true),
//             SizedBox(width: (MediaQuery.sizeOf(context).width - 48).clamp(190.0, 300.0).toDouble(), child: TextField(controller: qualificationController, decoration: const InputDecoration(labelText: 'Qualification contains', isDense: true))),
//           ]),
//           StatefulBuilder(builder: (context, setSheetState) => CheckboxListTile(contentPadding: EdgeInsets.zero, title: const Text('Lab completed only'), value: labOnly, onChanged: (v) { setState(() => labOnly = v ?? false); setSheetState(() {}); })),
//           const SizedBox(height: 12),
//           Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [TextButton(onPressed: () { setState(() { minRating = minFee = maxFee = maxDistance = null; minExperience = null; qualificationFilter = ''; labOnly = false; minRatingController.clear(); minFeeController.clear(); maxFeeController.clear(); experienceController.clear(); qualificationController.clear(); maxDistanceController.clear(); }); _filterTutors(); Navigator.pop(context); }, child: const Text('Clear filters')), FilledButton(onPressed: () => _applyAdvancedFilters(context), child: const Text('Apply filters'))]),
//         ])),
//       ),
//     );
//   }

//   void _filterTutors() {
//     if (!mounted) return;

//     final query = searchController.text.trim().toLowerCase();

//     final results = tutorsList.where((tutor) {
//       final name = _getTutorName(tutor).toLowerCase();
//       final institute = _getInstitute(tutor).toLowerCase();

//       final searchMatch = name.contains(query) || institute.contains(query);
//       double number(dynamic value) => value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0;
//       final rating = number(tutor is Map ? (tutor['average_rating'] ?? tutor['averageRating']) : null);
//       final fee = number(tutor is Map ? (tutor['hourly_rate'] ?? tutor['hourlyRate'] ?? tutor['hourly_fee']) : null);
//       final bool feeMatches;
//       if (minFee == null && maxFee == null) {
//         feeMatches = true;
//       } else if (minFee != null && maxFee != null) {
//         feeMatches = fee >= minFee! && fee <= maxFee!;
//       } else if (minFee != null) {
//         feeMatches = (fee - minFee!).abs() < 0.01;
//       } else {
//         feeMatches = (fee - maxFee!).abs() < 0.01;
//       }
//       final experience = number(tutor is Map ? (tutor['experience'] ?? tutor['Experience']) : null);
//       final qualification = (tutor is Map ? (tutor['qualification'] ?? tutor['Qualification']) : null)?.toString().toLowerCase() ?? '';
//       final labValue = tutor is Map ? (tutor['lab_completed'] ?? tutor['LabCompleted'] ?? tutor['labCompleted']) : null;
//       final labDone = labValue == true || labValue?.toString().toLowerCase() == 'true' || labValue?.toString() == '1';
//       final distanceKm = _getDistanceKm(tutor);
//       return searchMatch &&
//           (minRating == null || rating >= minRating!) &&
//           feeMatches &&
//           (minExperience == null || experience == minExperience!.toDouble()) &&
//           (maxDistance == null || (distanceKm != null && distanceKm <= maxDistance!)) &&
//           (qualificationFilter.isEmpty || qualification.contains(qualificationFilter.toLowerCase())) &&
//           (!labOnly || labDone);
//     }).toList();

//     setState(() {
//       filteredTutors = results;
//     });
//   }

//   void _changeSort(String? value) {
//     if (value == null || value == sortBy) return;

//     // Selections are kept because they are stored by tutor ID.
//     setState(() {
//       sortBy = value;
//     });

//     fetchTutors();
//   }

//   // ============================================================
//   // SLOT / TUTOR SELECTION (PER TUTOR)
//   // ============================================================

//   bool _isSlotSelected(int tutorId, String day, String time) {
//     final slots = selectedSlots[tutorId];

//     if (slots == null) return false;

//     return slots.any(
//       (slot) =>
//           slot['day']!.trim().toLowerCase() ==
//               day.trim().toLowerCase() &&
//           slot['time']!.trim().toLowerCase() ==
//               time.trim().toLowerCase(),
//     );
//   }

//   // Tap a slot -> the slot is added to this tutor's weekly
//   // slots (a tutor may get 1, 2 or 4 slots depending on the
//   // enrolled plan). Tap the same slot again -> only that
//   // slot is removed; when the last slot goes, the tutor is
//   // removed too.
//   void _toggleSlot(int tutorId, String day, String time) {
//     setState(() {
//       final slots = selectedSlots.putIfAbsent(
//         tutorId,
//         () => <Map<String, String>>[],
//       );

//       final int existing = slots.indexWhere(
//         (slot) =>
//             slot['day']!.trim().toLowerCase() ==
//                 day.trim().toLowerCase() &&
//             slot['time']!.trim().toLowerCase() ==
//                 time.trim().toLowerCase(),
//       );

//       if (existing >= 0) {
//         slots.removeAt(existing);

//         if (slots.isEmpty) {
//           selectedSlots.remove(tutorId);
//         }
//       } else {
//         slots.add({'day': day.trim(), 'time': time.trim()});
//       }
//     });
//   }

//   void _removeTutor(int tutorId) {
//     setState(() {
//       selectedSlots.remove(tutorId);
//     });
//   }

//   void _clearSelection() {
//     setState(() {
//       selectedSlots.clear();
//     });
//   }

//   // ============================================================
//   // CREATE REQUEST
//   // Backend: POST /api/Student/create-request
//   // ============================================================

//   Future<void> bookClassRequest() async {
//     if (selectedSlots.isEmpty) {
//       _showError(
//         'Please select at least one tutor with a time slot.',
//       );
//       return;
//     }

//     final now = DateTime.now();

//     final today = DateTime(now.year, now.month, now.day);

//     final selectedDate = DateTime(
//       startDate.year,
//       startDate.month,
//       startDate.day,
//     );

//     if (selectedDate.isBefore(today)) {
//       _showError('Start date cannot be in the past.');
//       return;
//     }

//     // ----------------------------------------------------------
//     // LEARNING DURATION
//     // ----------------------------------------------------------

//     int? learningDuration;

//     if (learningMode == 'SpecificTime') {
//       learningDuration = int.tryParse(
//         learningDurationController.text.trim(),
//       );

//       if (learningDuration == null || learningDuration <= 0) {
//         _showError('Enter a valid learning duration.');
//         return;
//       }

//       if (!['Days', 'Weeks', 'Months']
//           .contains(learningDurationUnit)) {
//         _showError('Please select a valid duration unit.');
//         return;
//       }
//     }

//     // ----------------------------------------------------------
//     // ACCELERATED PLAN
//     // ----------------------------------------------------------

//     // The enrolled plan (not the request body) decides how
//     // many slots each tutor must have. The backend rejects
//     // the whole request when the count does not match, so
//     // check it here first and show a clear message.
//     if (requiredSlotsPerWeek > 0) {
//       for (final entry in selectedSlots.entries) {
//         if (entry.value.length != requiredSlotsPerWeek) {
//           _showError(
//             '${_getTutorNameById(entry.key)}: your course plan '
//             'needs exactly $requiredSlotsPerWeek slot(s) per week '
//             'for every tutor, but this tutor has '
//             '${entry.value.length} selected.',
//           );
//           return;
//         }
//       }
//     }

//     if (!mounted) return;

//     setState(() {
//       isSubmitting = true;
//     });

//     try {
//       // --------------------------------------------------------
//       // TUTOR REQUESTS (each tutor has its own weekly slots)
//       // Order = queue order (first selected = first in queue)
//       // "slots" holds ALL weekly slots for that tutor; the
//       // backend requires exactly required_slots_per_week of
//       // them (Normal = 1, Fast Track = 2 or 4).
//       // --------------------------------------------------------

//       final tutorRequests = selectedSlots.entries
//           .map((entry) => {
//                 'tutor_id': entry.key,

//                 // Primary slot = first selected slot.
//                 // CreateTutorRequestDto.day/time are NON-NULLABLE
//                 // strings and the project has nullable reference
//                 // types enabled, so model binding treats them as
//                 // implicitly required — they must always be sent
//                 // (same shape as the group's React reference app).
//                 'day': entry.value.first['day'],
//                 'time': entry.value.first['time'],

//                 // ALL weekly slots selected for this tutor
//                 // (exactly required_slots_per_week of them).
//                 'slots': entry.value
//                     .map(
//                       (slot) => {
//                         'day': slot['day'],
//                         'time': slot['time'],
//                       },
//                     )
//                     .toList(),
//               })
//           .toList();

//       // --------------------------------------------------------
//       // BACKEND REQUEST BODY — identical to the group's React
//       // reference implementation (StudentFindTutor.js):
//       // course_id, tutor_requests[{tutor_id, day, time, slots}],
//       // learning_mode, learning_duration, learning_duration_unit.
//       // plan_type / requested_duration_weeks /
//       // requested_classes_per_week are NOT sent: the backend
//       // reads the plan from the student's enrollment.
//       // --------------------------------------------------------

//       final requestBody = <String, dynamic>{
//         'course_id': widget.courseId,

//         'tutor_requests': tutorRequests,

//         'learning_mode': learningMode,

//         // Always sent (null for FullTime), exactly like the
//         // React reference — the backend only reads them for
//         // SpecificTime.
//         'learning_duration':
//             learningMode == 'SpecificTime' ? learningDuration : null,
//         'learning_duration_unit':
//             learningMode == 'SpecificTime' ? learningDurationUnit : null,

//         // Optional field. The React reference omits it (the
//         // backend then defaults to today); this screen keeps its
//         // Course Start Date picker, so the chosen date is sent.
//         'start_date': _formatDate(startDate),
//       };

//       debugPrint('====================================');
//       debugPrint('CREATE TUTOR REQUEST');
//       debugPrint('Request Body: ${jsonEncode(requestBody)}');
//       debugPrint('====================================');

//       final response = await ApiClient.post(
//         '/api/Student/create-request',
//         requestBody,
//       );

//       debugPrint('Create Status: ${response.statusCode}');
//       debugPrint('Create Response: ${response.body}');

//       final data = await ApiClient.decodeJson(response);

//       if (!mounted) return;

//       if (response.statusCode >= 200 &&
//           response.statusCode < 300) {
//         setState(() {
//           isSubmitting = false;
//           selectedSlots.clear();

//           learningDurationController.clear();
//         });

//         _showSuccessDialog(
//           _extractErrorMessage(
//             data,
//             'Tutor request created successfully.',
//           ),
//           data,
//         );
//       } else {
//         setState(() {
//           isSubmitting = false;
//         });

//         _showError(
//           _extractErrorMessage(
//             data,
//             'Failed to create tutor request.',
//           ),
//         );
//       }
//     } catch (e) {
//       if (!mounted) return;

//       setState(() {
//         isSubmitting = false;
//       });

//       _showError(
//         'Error creating request: ${e.toString().replaceFirst('Exception: ', '')}',
//       );
//     }
//   }

//   // ============================================================
//   // SUCCESS DIALOG
//   // ============================================================

//   void _showSuccessDialog(String message, dynamic data) {
//     final requestGroupId =
//         data is Map ? data['request_group_id'] : null;

//     final requestId =
//         data is Map ? data['request_id'] : null;

//     final totalTutors =
//         data is Map ? data['total_tutors'] : null;

//     final plan =
//         data is Map ? data['plan_type'] : '';

//     final deadline =
//         data is Map ? data['response_deadline'] : null;

//     final originalWeeks =
//         data is Map ? data['original_duration_weeks'] : null;

//     final originalClasses =
//         data is Map ? data['original_classes_per_week'] : null;

//     final requestedWeeks =
//         data is Map ? data['requested_duration_weeks'] : null;

//     final requestedClasses =
//         data is Map ? data['requested_classes_per_week'] : null;

//     final totalClasses =
//         data is Map ? data['total_classes'] : null;

//     final responseStartDate =
//         data is Map ? data['start_date'] : null;

//     showDialog(
//       context: context,
//       barrierDismissible: false,
//       builder: (dialogContext) {
//         return AlertDialog(
//           backgroundColor: Colors.white,
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(22),
//           ),
//           content: SingleChildScrollView(
//             child: Column(
//               mainAxisSize: MainAxisSize.min,
//               children: [
//                 Container(
//                   height: 76,
//                   width: 76,
//                   decoration: BoxDecoration(
//                     color: Colors.teal.shade50,
//                     shape: BoxShape.circle,
//                   ),
//                   child: const Icon(
//                     Icons.check_circle_rounded,
//                     color: primaryColor,
//                     size: 53,
//                   ),
//                 ),
//                 const SizedBox(height: 16),
//                 const Text(
//                   'Request Submitted!',
//                   style: TextStyle(
//                     fontSize: 21,
//                     fontWeight: FontWeight.bold,
//                     color: textColor,
//                   ),
//                 ),
//                 const SizedBox(height: 9),
//                 Text(
//                   message,
//                   textAlign: TextAlign.center,
//                   style: const TextStyle(
//                     color: Colors.black54,
//                     height: 1.5,
//                   ),
//                 ),
//                 const SizedBox(height: 18),

//                 if (requestGroupId != null)
//                   _successDetail(
//                     'Request Group',
//                     '#$requestGroupId',
//                   ),

//                 if (requestId != null)
//                   _successDetail(
//                     'Request ID',
//                     '$requestId',
//                   ),

//                 if (totalTutors != null)
//                   _successDetail(
//                     'Selected Tutors',
//                     '$totalTutors',
//                   ),

//                 _successDetail('Course Plan', '$plan'),

//                 if (originalWeeks != null)
//                   _successDetail(
//                     'Original Duration',
//                     '$originalWeeks weeks',
//                   ),

//                 if (originalClasses != null)
//                   _successDetail(
//                     'Original Classes/Week',
//                     '$originalClasses',
//                   ),

//                 if (requestedWeeks != null)
//                   _successDetail(
//                     'Requested Duration',
//                     '$requestedWeeks weeks',
//                   ),

//                 if (requestedClasses != null)
//                   _successDetail(
//                     'Requested Classes/Week',
//                     '$requestedClasses',
//                   ),

//                 if (totalClasses != null)
//                   _successDetail(
//                     'Total Course Classes',
//                     '$totalClasses',
//                   ),

//                 if (responseStartDate != null)
//                   _successDetail(
//                     'Start Date',
//                     '$responseStartDate',
//                   ),

//                 if (deadline != null)
//                   _successDetail(
//                     'Response Deadline',
//                     '$deadline',
//                   ),

//                 const SizedBox(height: 14),

//                 Container(
//                   padding: const EdgeInsets.all(13),
//                   decoration: BoxDecoration(
//                     color: Colors.teal.shade50,
//                     borderRadius: BorderRadius.circular(13),
//                   ),
//                   child: const Text(
//                     'The first tutor receives your request first. '
//                     'They have 2 minutes to respond before the queue proceeds.',
//                     textAlign: TextAlign.center,
//                     style: TextStyle(
//                       color: darkPrimaryColor,
//                       fontSize: 12,
//                       height: 1.5,
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ),
//           actions: [
//             SizedBox(
//               width: double.infinity,
//               child: ElevatedButton(
//                 onPressed: () {
//                   Navigator.pop(dialogContext);
//                 },
//                 style: _primaryButtonStyle(),
//                 child: const Text('Done'),
//               ),
//             ),
//           ],
//         );
//       },
//     );
//   }

//   Widget _successDetail(String title, String value) {
//     return Padding(
//       padding: const EdgeInsets.symmetric(vertical: 5),
//       child: Row(
//         children: [
//           Expanded(
//             child: Text(
//               title,
//               style: const TextStyle(
//                 color: Colors.black54,
//                 fontSize: 12,
//               ),
//             ),
//           ),
//           const SizedBox(width: 8),
//           Flexible(
//             child: Text(
//               value,
//               textAlign: TextAlign.end,
//               style: const TextStyle(
//                 fontWeight: FontWeight.bold,
//                 fontSize: 12,
//                 color: textColor,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // ============================================================
//   // BOOKING CONFIRMATION DIALOG
//   // ============================================================

  
// void _showBookingDialog() {
//   if (selectedSlots.isEmpty) {
//     _showError('Select a tutor and time slot first.');
//     return;
//   }

//   // Always select FullTime by default whenever dialog opens.
//   String dialogLearningMode = 'FullTime';

//   // Default duration unit.
//   String dialogDurationUnit = 'Days';

//   // Start with an empty duration.
//   final learningDurationDialog = TextEditingController();

//   DateTime dialogStartDate = startDate;

//   showDialog(
//     context: context,
//     builder: (dialogContext) {
//       return StatefulBuilder(
//         builder: (context, setDialogState) {
//           return AlertDialog(
//             backgroundColor: Colors.white,
//             shape: RoundedRectangleBorder(
//               borderRadius: BorderRadius.circular(22),
//             ),
//             title: Row(
//               children: [
//                 Container(
//                   height: 42,
//                   width: 42,
//                   decoration: BoxDecoration(
//                     color: Colors.teal.shade50,
//                     borderRadius: BorderRadius.circular(12),
//                   ),
//                   child: const Icon(
//                     Icons.assignment_outlined,
//                     color: primaryColor,
//                   ),
//                 ),
//                 const SizedBox(width: 11),
//                 const Expanded(
//                   child: Text(
//                     'Confirm Request',
//                     style: TextStyle(
//                       fontSize: 19,
//                       fontWeight: FontWeight.bold,
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//             content: SizedBox(
//               width: double.maxFinite,
//               child: SingleChildScrollView(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   mainAxisSize: MainAxisSize.min,
//                   children: [
//                     _dialogSectionTitle(
//                       'Request Summary (Queue Order)',
//                     ),

//                     ...selectedSlots.entries
//                         .toList()
//                         .asMap()
//                         .entries
//                         .map((item) {
//                       final position = item.key + 1;
//                       final tutorId = item.value.key;
//                       final slots = item.value.value;

//                       final slotsText = slots
//                           .map(
//                             (slot) =>
//                                 '${slot['day']} - ${slot['time']}',
//                           )
//                           .join('\n');

//                       return _dialogInfo(
//                         Icons.person_outline,
//                         '#$position ${_getTutorNameById(tutorId)}\n'
//                         '$slotsText',
//                       );
//                     }),

//                     const SizedBox(height: 20),

//                     _dialogSectionTitle('Course Plan'),

//                     const SizedBox(height: 9),

//                     _informationBox(
//                       enrolledPlanType.isNotEmpty
//                           ? '$enrolledPlanType Plan'
//                           : 'Your Course Plan',
//                       requiredSlotsPerWeek > 0
//                           ? 'This plan needs exactly '
//                               '$requiredSlotsPerWeek slot(s) per '
//                               'week for every tutor. The plan is '
//                               'fixed by your enrollment and cannot '
//                               'be changed here.'
//                           : 'The plan is fixed by your enrollment '
//                               'and cannot be changed here.',
//                       Colors.teal,
//                     ),

//                     const SizedBox(height: 20),

//                     // _dialogSectionTitle('Course Start Date'),

//                     // const SizedBox(height: 9),

//                     // InkWell(
//                     //   borderRadius: BorderRadius.circular(12),
//                     //   onTap: () async {
//                     //     final now = DateTime.now();

//                     //     final today = DateTime(
//                     //       now.year,
//                     //       now.month,
//                     //       now.day,
//                     //     );

//                     //     final selected = await showDatePicker(
//                     //       context: dialogContext,
//                     //       initialDate:
//                     //           dialogStartDate.isBefore(today)
//                     //               ? today
//                     //               : dialogStartDate,
//                     //       firstDate: today,
//                     //       lastDate: DateTime(2100),
//                     //       builder: (context, child) {
//                     //         return Theme(
//                     //           data: Theme.of(context).copyWith(
//                     //             colorScheme:
//                     //                 const ColorScheme.light(
//                     //               primary: primaryColor,
//                     //             ),
//                     //           ),
//                     //           child: child!,
//                     //         );
//                     //       },
//                     //     );

//                     //     if (selected != null) {
//                     //       setDialogState(() {
//                     //         dialogStartDate = selected;
//                     //       });
//                     //     }
//                     //   },
//                     //   child: Container(
//                     //     width: double.infinity,
//                     //     padding: const EdgeInsets.all(14),
//                     //     decoration: BoxDecoration(
//                     //       border: Border.all(
//                     //         color: Colors.grey.shade300,
//                     //       ),
//                     //       borderRadius: BorderRadius.circular(12),
//                     //     ),
//                     //     child: Row(
//                     //       children: [
//                     //         const Icon(
//                     //           Icons.date_range_outlined,
//                     //           color: primaryColor,
//                     //         ),
//                     //         const SizedBox(width: 10),
//                     //         Expanded(
//                     //           child: Text(
//                     //             _formatDisplayDate(dialogStartDate),
//                     //             style: const TextStyle(
//                     //               fontWeight: FontWeight.w600,
//                     //             ),
//                     //           ),
//                     //         ),
//                     //         const Icon(
//                     //           Icons.keyboard_arrow_down,
//                     //           color: Colors.grey,
//                     //         ),
//                     //       ],
//                     //     ),
//                     //   ),
//                     // ),

//                     const SizedBox(height: 20),

//                     // _dialogSectionTitle('Learning Mode'),

//                     // const SizedBox(height: 9),

//                     // DropdownButtonFormField<String>(
//                     //   // FullTime is ALWAYS selected initially.
//                     //   value: 'FullTime',
//                     //   isExpanded: true,
//                     //   decoration: _inputDecoration(
//                     //     'Select learning mode',
//                     //     Icons.access_time,
//                     //   ),
//                     //   items: const [
//                     //     DropdownMenuItem(
//                     //       value: 'FullTime',
//                     //       child: Text('Full Time'),
//                     //     ),
//                     //     DropdownMenuItem(
//                     //       value: 'SpecificTime',
//                     //       child: Text('Specific Time'),
//                     //     ),
//                     //   ],
//                     //   onChanged: (value) {
//                     //     if (value == null) return;

//                     //     setDialogState(() {
//                     //       dialogLearningMode = value;
//                     //     });
//                     //   },
//                     // ),

//                     // if (dialogLearningMode == 'SpecificTime') ...[
//                     //   const SizedBox(height: 12),

//                     //   TextField(
//                     //     controller: learningDurationDialog,
//                     //     keyboardType: TextInputType.number,
//                     //     decoration: _inputDecoration(
//                     //       'Learning duration',
//                     //       Icons.timelapse,
//                     //     ),
//                     //   ),

//                     //   const SizedBox(height: 12),

//                     //   DropdownButtonFormField<String>(
//                     //     value: dialogDurationUnit,
//                     //     isExpanded: true,
//                     //     decoration: _inputDecoration(
//                     //       'Duration unit',
//                     //       Icons.schedule,
//                     //     ),
//                     //     items: const [
//                     //       DropdownMenuItem(
//                     //         value: 'Days',
//                     //         child: Text('Days'),
//                     //       ),
//                     //       DropdownMenuItem(
//                     //         value: 'Weeks',
//                     //         child: Text('Weeks'),
//                     //       ),
//                     //       DropdownMenuItem(
//                     //         value: 'Months',
//                     //         child: Text('Months'),
//                     //       ),
//                     //     ],
//                     //     onChanged: (value) {
//                     //       if (value == null) return;

//                     //       setDialogState(() {
//                     //         dialogDurationUnit = value;
//                     //       });
//                     //     },
//                     //   ),
//                     // ],
//                   ],
//                 ),
//               ),
//             ),
//             actionsPadding: const EdgeInsets.fromLTRB(
//               18,
//               0,
//               18,
//               16,
//             ),
//             actions: [
//               Row(
//                 children: [
//                   Expanded(
//                     child: OutlinedButton(
//                       onPressed: isSubmitting
//                           ? null
//                           : () {
//                               Navigator.pop(dialogContext);
//                             },
//                       style: OutlinedButton.styleFrom(
//                         minimumSize: const Size(0, 48),
//                         foregroundColor: Colors.black54,
//                         side: BorderSide(
//                           color: Colors.grey.shade300,
//                         ),
//                         shape: RoundedRectangleBorder(
//                           borderRadius: BorderRadius.circular(12),
//                         ),
//                       ),
//                       child: const Text('Cancel'),
//                     ),
//                   ),

//                   const SizedBox(width: 10),

//                   Expanded(
//                     child: ElevatedButton(
//                       onPressed: isSubmitting
//                           ? null
//                           : () async {
//                               // Save selected learning mode.
//                               learningMode = dialogLearningMode;

//                               learningDurationUnit =
//                                   dialogDurationUnit;

//                               startDate = dialogStartDate;

//                               if (learningMode == 'SpecificTime') {
//                                 learningDurationController.text =
//                                     learningDurationDialog.text.trim();
//                               } else {
//                                 learningDurationController.clear();
//                               }

//                               Navigator.pop(dialogContext);

//                               await bookClassRequest();
//                             },
//                       style: _primaryButtonStyle(),
//                       child: const Text('Send Request'),
//                     ),
//                   ),
//                 ],
//               ),
//             ],
//           );
//         },
//       );
//     },
//   ).then((_) {
//     learningDurationDialog.dispose();
//   });
// }


//   // ============================================================
//   // DIALOG HELPERS
//   // ============================================================

//   Widget _dialogSectionTitle(String title) {
//     return Text(
//       title,
//       style: const TextStyle(
//         fontWeight: FontWeight.bold,
//         fontSize: 14,
//         color: textColor,
//       ),
//     );
//   }

//   Widget _dialogInfo(IconData icon, String text) {
//     return Container(
//       width: double.infinity,
//       margin: const EdgeInsets.only(top: 8),
//       padding: const EdgeInsets.all(12),
//       decoration: BoxDecoration(
//         color: Colors.teal.shade50,
//         borderRadius: BorderRadius.circular(11),
//       ),
//       child: Row(
//         children: [
//           Icon(icon, color: primaryColor, size: 19),
//           const SizedBox(width: 9),
//           Expanded(
//             child: Text(
//               text,
//               style: const TextStyle(
//                 color: darkPrimaryColor,
//                 fontWeight: FontWeight.w600,
//                 fontSize: 12,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _informationBox(
//     String title,
//     String description,
//     MaterialColor color,
//   ) {
//     return Container(
//       width: double.infinity,
//       padding: const EdgeInsets.all(12),
//       decoration: BoxDecoration(
//         color: color.shade50,
//         borderRadius: BorderRadius.circular(12),
//         border: Border.all(color: color.shade100),
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             title,
//             style: TextStyle(
//               color: color.shade800,
//               fontWeight: FontWeight.bold,
//               fontSize: 12,
//             ),
//           ),
//           const SizedBox(height: 4),
//           Text(
//             description,
//             style: TextStyle(
//               color: color.shade800,
//               fontSize: 11,
//               height: 1.45,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   InputDecoration _inputDecoration(
//     String hint,
//     IconData icon,
//   ) {
//     return InputDecoration(
//       hintText: hint,
//       prefixIcon: Icon(icon, size: 19, color: primaryColor),
//       filled: true,
//       fillColor: Colors.grey.shade50,
//       border: OutlineInputBorder(
//         borderRadius: BorderRadius.circular(12),
//         borderSide: BorderSide(color: Colors.grey.shade300),
//       ),
//       enabledBorder: OutlineInputBorder(
//         borderRadius: BorderRadius.circular(12),
//         borderSide: BorderSide(color: Colors.grey.shade300),
//       ),
//       focusedBorder: OutlineInputBorder(
//         borderRadius: BorderRadius.circular(12),
//         borderSide: const BorderSide(
//           color: primaryColor,
//           width: 1.5,
//         ),
//       ),
//       contentPadding: const EdgeInsets.symmetric(
//         horizontal: 12,
//         vertical: 14,
//       ),
//     );
//   }

//   // ============================================================
//   // BUTTON STYLE
//   // ============================================================

//   ButtonStyle _primaryButtonStyle() {
//     return ElevatedButton.styleFrom(
//       backgroundColor: primaryColor,
//       foregroundColor: Colors.white,
//       disabledBackgroundColor: Colors.grey.shade400,
//       elevation: 0,
//       minimumSize: const Size(double.infinity, 48),
//       shape: RoundedRectangleBorder(
//         borderRadius: BorderRadius.circular(12),
//       ),
//     );
//   }

//   // ============================================================
//   // ERROR MESSAGE
//   // ============================================================

//   void _showError(String message) {
//     if (!mounted) return;

//     ScaffoldMessenger.of(context)
//       ..hideCurrentSnackBar()
//       ..showSnackBar(
//         SnackBar(
//           content: Text(message),
//           backgroundColor: Colors.red.shade700,
//           behavior: SnackBarBehavior.floating,
//           duration: const Duration(seconds: 4),
//         ),
//       );
//   }

//   // ============================================================
//   // MAIN SCREEN
//   // ============================================================

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: backgroundColor,
//       appBar: AppBar(
//         elevation: 0,
//         backgroundColor: Colors.white,
//         foregroundColor: textColor,
//         centerTitle: true,
//         title: Column(
//           children: [
//             const Text(
//               'FIND YOUR TUTOR',
//               style: TextStyle(
//                 color: primaryColor,
//                 fontSize: 10,
//                 fontWeight: FontWeight.bold,
//                 letterSpacing: 1.5,
//               ),
//             ),
//             const SizedBox(height: 3),
//             Text(
//               widget.courseName,
//               maxLines: 1,
//               overflow: TextOverflow.ellipsis,
//               style: const TextStyle(
//                 fontSize: 17,
//                 fontWeight: FontWeight.bold,
//                 color: textColor,
//               ),
//             ),
//           ],
//         ),
//         actions: [
//           IconButton(
//             tooltip: 'Update Location',
//             onPressed: isLoading ? null : _pickAndSaveStudentLocation,
//             icon: const Icon(Icons.edit_location_alt_outlined),
//           ),
//           IconButton(
//             tooltip: 'Refresh',
//             onPressed:
//                 isLoading ? null : () => fetchTutors(syncProfileLocation: true),
//             icon: const Icon(Icons.refresh),
//           ),
//         ],
//       ),
//       body: Column(
//         children: [
//           // SEARCH AND SORTING
//           Container(
//             color: Colors.white,
//             padding: const EdgeInsets.fromLTRB(16, 10, 16, 15),
//             child: Column(
//               children: [
//                 TextField(
//                   controller: searchController,
//                   decoration: InputDecoration(
//                     hintText: 'Search tutor by name or institute...',
//                     prefixIcon: const Icon(
//                       Icons.search,
//                       color: primaryColor,
//                     ),
//                     filled: true,
//                     fillColor: backgroundColor,
//                     border: OutlineInputBorder(
//                       borderRadius: BorderRadius.circular(13),
//                       borderSide: BorderSide.none,
//                     ),
//                     contentPadding: const EdgeInsets.symmetric(
//                       vertical: 13,
//                     ),
//                   ),
//                 ),
//                 const SizedBox(height: 10),
//                 Row(children: [OutlinedButton.icon(onPressed: _showAdvancedFilters, icon: const Icon(Icons.tune), label: const Text('Advanced filters')), const SizedBox(width: 12), Expanded(child: Text('${filteredTutors.length} matching tutors', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600))) ]),
//                 const SizedBox(height: 11),
//                 Row(
//                   children: [
//                     const Icon(
//                       Icons.sort,
//                       color: primaryColor,
//                       size: 20,
//                     ),
//                     const SizedBox(width: 8),
//                     const Text(
//                       'Sort by',
//                       style: TextStyle(
//                         fontWeight: FontWeight.w600,
//                         fontSize: 13,
//                       ),
//                     ),
//                     const SizedBox(width: 12),
//                     Expanded(
//                       child: DropdownButtonFormField<String>(
//                         value: sortBy,
//                         isExpanded: true,
//                         decoration: InputDecoration(
//                           contentPadding:
//                               const EdgeInsets.symmetric(
//                             horizontal: 12,
//                             vertical: 5,
//                           ),
//                           filled: true,
//                           fillColor: backgroundColor,
//                           border: OutlineInputBorder(
//                             borderRadius: BorderRadius.circular(10),
//                             borderSide: BorderSide.none,
//                           ),
//                         ),
//                         items: const [
//                           DropdownMenuItem(
//                             value: 'feedback',
//                             child: Text('Feedback'),
//                           ),
//                           DropdownMenuItem(
//                             value: 'institute',
//                             child: Text('Institute'),
//                           ),
//                           DropdownMenuItem(
//                             value: 'grade',
//                             child: Text('Grade'),
//                           ),
//                           DropdownMenuItem(
//                             value: 'fee',
//                             child: Text('Lowest Fee'),
//                           ),
//                         ],
//                         onChanged: isLoading ? null : _changeSort,
//                       ),
//                     ),
//                   ],
//                 ),
//               ],
//             ),
//           ),

//           // SELECTED TUTORS SUMMARY
//           if (selectedSlots.isNotEmpty)
//             Container(
//               width: double.infinity,
//               margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
//               padding: const EdgeInsets.all(13),
//               decoration: BoxDecoration(
//                 color: Colors.teal.shade50,
//                 borderRadius: BorderRadius.circular(13),
//                 border: Border.all(color: Colors.teal.shade100),
//               ),
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   Row(
//                     children: [
//                       const Icon(
//                         Icons.event_available,
//                         color: primaryColor,
//                       ),
//                       const SizedBox(width: 10),
//                       Expanded(
//                         child: Text(
//                           '${selectedSlots.length} tutor(s) selected',
//                           style: const TextStyle(
//                             fontWeight: FontWeight.bold,
//                             color: darkPrimaryColor,
//                             fontSize: 12,
//                           ),
//                         ),
//                       ),
//                       TextButton(
//                         onPressed: _clearSelection,
//                         child: const Text(
//                           'Clear',
//                           style: TextStyle(color: primaryColor),
//                         ),
//                       ),
//                     ],
//                   ),
//                   ...selectedSlots.entries
//                       .toList()
//                       .asMap()
//                       .entries
//                       .map((item) {
//                     final position = item.key + 1;
//                     final tutorId = item.value.key;
//                     final slots = item.value.value;

//                     final String slotsText = slots
//                         .map(
//                           (slot) =>
//                               '${slot['day']} ${slot['time']}',
//                         )
//                         .join(', ');

//                     return Padding(
//                       padding: const EdgeInsets.only(top: 4),
//                       child: Row(
//                         children: [
//                           Expanded(
//                             child: Text(
//                               '#$position  ${_getTutorNameById(tutorId)} | '
//                               '$slotsText',
//                               style: const TextStyle(
//                                 fontSize: 11,
//                                 color: darkPrimaryColor,
//                               ),
//                             ),
//                           ),
//                           InkWell(
//                             onTap: () => _removeTutor(tutorId),
//                             child: const Icon(
//                               Icons.close,
//                               size: 16,
//                               color: Colors.black45,
//                             ),
//                           ),
//                         ],
//                       ),
//                     );
//                   }),
//                 ],
//               ),
//             ),

//           // INSTRUCTIONS
//           Padding(
//             padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
//             child: Row(
//               children: [
//                 const Icon(
//                   Icons.info_outline,
//                   size: 17,
//                   color: Colors.grey,
//                 ),
//                 const SizedBox(width: 7),
//                 const Expanded(
//                   child: Text(
//                     'Select a time slot on each tutor you want. '
//                     'You can choose multiple tutors, each with their own day and time. '
//                     'The first selected tutor gets your request first.',
//                     style: TextStyle(
//                       color: Colors.black54,
//                       fontSize: 11,
//                       height: 1.4,
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ),

//           // TUTOR LIST
//           Expanded(
//             child: isLoading
//                 ? const Center(
//                     child: CircularProgressIndicator(
//                       color: primaryColor,
//                     ),
//                   )
//                 : filteredTutors.isEmpty
//                     ? _buildEmptyView()
//                     : RefreshIndicator(
//                         color: primaryColor,
//                         onRefresh: () =>
//                             fetchTutors(syncProfileLocation: true),
//                         child: ListView.builder(
//                           padding: const EdgeInsets.fromLTRB(
//                             16,
//                             8,
//                             16,
//                             20,
//                           ),
//                           itemCount: filteredTutors.length,
//                           itemBuilder: (context, index) {
//                             return _buildTutorCard(
//                               filteredTutors[index],
//                             );
//                           },
//                         ),
//                       ),
//           ),
//         ],
//       ),

//       // BOTTOM BARS: compare bar + request button
//       bottomNavigationBar: _buildBottomBars(),
//     );
//   }

//   // ============================================================
//   // BOTTOM BARS (COMPARE TUTORS + BOOKING)
//   // ============================================================

//   Widget? _buildBottomBars() {
//     final CompareSelectionStore compareStore =
//         CompareSelectionStore.instance;

//     final bool showCompareBar = compareStore.count > 0;
//     final bool showBookingBar = selectedSlots.isNotEmpty;

//     if (!showCompareBar && !showBookingBar) return null;

//     return SafeArea(
//       child: Container(
//         decoration: BoxDecoration(
//           color: Colors.white,
//           boxShadow: [
//             BoxShadow(
//               color: Colors.black.withOpacity(0.06),
//               blurRadius: 12,
//               offset: const Offset(0, -3),
//             ),
//           ],
//         ),
//         child: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             if (showCompareBar)
//               CompareActionBar(
//                 tutors: compareStore.selectedTutors,
//                 onCompare: _openCompareScreen,
//                 onRemove: (int tutorId) {
//                   compareStore.remove(tutorId);
//                   setState(() {});
//                 },
//                 onClear: () {
//                   compareStore.clear();
//                   setState(() {});
//                 },
//               ),
//             if (showBookingBar)
//               Padding(
//                 padding: const EdgeInsets.all(14),
//                 child: SizedBox(
//                   width: double.infinity,
//                   child: ElevatedButton.icon(
//                     onPressed:
//                         isSubmitting ? null : _showBookingDialog,
//                     icon: const Icon(Icons.send_rounded),
//                     label: Text(
//                       'Continue with ${selectedSlots.length} Tutor(s)',
//                     ),
//                     style: _primaryButtonStyle(),
//                   ),
//                 ),
//               ),
//           ],
//         ),
//       ),
//     );
//   }

//   // ============================================================
//   // EMPTY / ERROR VIEW
//   // ============================================================

//   Widget _buildEmptyView() {
//     final hasError = errorMessage.isNotEmpty;

//     return Center(
//       child: SingleChildScrollView(
//         padding: const EdgeInsets.all(25),
//         child: Column(
//           mainAxisSize: MainAxisSize.min,
//           mainAxisAlignment: MainAxisAlignment.center,
//           children: [
//             Container(
//               height: 90,
//               width: 90,
//               decoration: BoxDecoration(
//                 color: Colors.grey.shade100,
//                 shape: BoxShape.circle,
//               ),
//               child: Icon(
//                 hasError
//                     ? Icons.location_off_outlined
//                     : Icons.person_search_outlined,
//                 size: 43,
//                 color: Colors.grey.shade400,
//               ),
//             ),
//             const SizedBox(height: 17),
//             Text(
//               hasError ? 'Unable to Load Tutors' : 'No Tutors Found',
//               style: const TextStyle(
//                 fontSize: 17,
//                 fontWeight: FontWeight.bold,
//                 color: textColor,
//               ),
//             ),
//             const SizedBox(height: 8),
//             Text(
//               hasError
//                   ? errorMessage
//                   : 'No tutors are currently available for this course.',
//               textAlign: TextAlign.center,
//               style: const TextStyle(
//                 color: Colors.black54,
//                 fontSize: 13,
//                 height: 1.5,
//               ),
//             ),
//             const SizedBox(height: 20),
//             Wrap(
//               spacing: 10,
//               runSpacing: 10,
//               alignment: WrapAlignment.center,
//               children: [
//                 ElevatedButton.icon(
//                   onPressed: () => fetchTutors(syncProfileLocation: true),
//                   icon: const Icon(Icons.refresh),
//                   label: const Text('Try Again'),
//                   style: ElevatedButton.styleFrom(
//                     backgroundColor: primaryColor,
//                     foregroundColor: Colors.white,
//                     padding: const EdgeInsets.symmetric(
//                       horizontal: 22,
//                       vertical: 12,
//                     ),
//                     shape: RoundedRectangleBorder(
//                       borderRadius: BorderRadius.circular(11),
//                     ),
//                   ),
//                 ),
//                 if (hasError &&
//                     errorMessage.toLowerCase().contains('location'))
//                   OutlinedButton.icon(
//                     onPressed: _pickAndSaveStudentLocation,
//                     icon: const Icon(Icons.edit_location_alt_outlined),
//                     label: const Text('Set Location'),
//                     style: OutlinedButton.styleFrom(
//                       foregroundColor: primaryColor,
//                       side: const BorderSide(color: primaryColor),
//                       padding: const EdgeInsets.symmetric(
//                         horizontal: 20,
//                         vertical: 12,
//                       ),
//                       shape: RoundedRectangleBorder(
//                         borderRadius: BorderRadius.circular(11),
//                       ),
//                     ),
//                   ),
//               ],
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   // ============================================================
//   // TUTOR CARD
//   // ============================================================

//   Widget _buildTutorCard(dynamic tutor) {
//     if (tutor is! Map) {
//       return const SizedBox.shrink();
//     }

//     final tutorId = _getTutorId(tutor);
//     final tutorName = _getTutorName(tutor);

//     final initials = tutorName
//         .trim()
//         .split(RegExp(r'\s+'))
//         .where((word) => word.isNotEmpty)
//         .map((word) => word[0])
//         .take(2)
//         .join()
//         .toUpperCase();

//     final rating = _getRating(tutor);
//     final reviews = _getReviewCount(tutor);
//     final locationAvailable = _isTutorLocationAvailable(tutor);
//     final distanceKm = _getDistanceKm(tutor);
//     final travelTimeMinutes = _getTravelTimeMinutes(tutor);
//     final travelStatus = _getTravelStatus(tutor);
//     final travelMessage = _getTravelMessage(tutor);

//     final grade = _getGrade(tutor);
//     final institute = _getInstitute(tutor);
//     final price = _getHourlyPrice(tutor);
//     final location = _getLocation(tutor);

//     final slots = _getSlots(tutor);

//     final isSelected =
//         tutorId != null && selectedSlots.containsKey(tutorId);

//     final bool isComparing =
//         tutorId != null && CompareSelectionStore.instance.contains(tutorId);

//     final selectedSlotsOfTutor =
//         isSelected ? selectedSlots[tutorId] : null;

//     final teachers = _getPreviousTeachers(tutor);
//     final languages = _getProgrammingLanguages(tutor);
//     final labCompleted = _getLabCompleted(tutor);

//     // NOTE: no "tutorId!" and no "tutorId == null" here —
//     // the analyzer promotes tutorId through the isSelected
//     // boolean, so both would be flagged. indexWhere()
//     // compares safely under every analyzer version and
//     // keeps the badge null unless the tutor is selected.
//     final selectionNumber = isSelected
//         ? selectedSlots.keys.toList().indexWhere((id) => id == tutorId) + 1
//         : null;

//     return Container(
//       margin: const EdgeInsets.only(bottom: 16),
//       padding: const EdgeInsets.all(16),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(18),
//         border: Border.all(
//           color: isSelected
//               ? primaryColor
//               : isComparing
//                   ? const Color(0xFF7FC8BC)
//                   : Colors.grey.shade200,
//           width: isSelected ? 1.6 : (isComparing ? 1.3 : 1),
//         ),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.035),
//             blurRadius: 12,
//             offset: const Offset(0, 4),
//           ),
//         ],
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           // TUTOR HEADER
//           Row(
//             children: [
//               Container(
//                 height: 52,
//                 width: 52,
//                 decoration: BoxDecoration(
//                   color: Colors.teal.shade50,
//                   borderRadius: BorderRadius.circular(14),
//                 ),
//                 child: Center(
//                   child: Text(
//                     initials.isEmpty ? 'T' : initials,
//                     style: const TextStyle(
//                       fontSize: 18,
//                       fontWeight: FontWeight.bold,
//                       color: primaryColor,
//                     ),
//                   ),
//                 ),
//               ),
//               const SizedBox(width: 11),
//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       tutorName,
//                       maxLines: 1,
//                       overflow: TextOverflow.ellipsis,
//                       style: const TextStyle(
//                         fontSize: 16,
//                         fontWeight: FontWeight.bold,
//                         color: textColor,
//                       ),
//                     ),
//                     const SizedBox(height: 5),
//                     Row(
//                       children: [
//                         const Icon(
//                           Icons.star_rounded,
//                           color: Colors.amber,
//                           size: 17,
//                         ),
//                         const SizedBox(width: 4),
//                         Flexible(
//                           child: Text(
//                             '${rating.toStringAsFixed(1)} ($reviews reviews)',
//                             maxLines: 1,
//                             overflow: TextOverflow.ellipsis,
//                             style: const TextStyle(
//                               fontSize: 11,
//                               color: Colors.black54,
//                               fontWeight: FontWeight.w600,
//                             ),
//                           ),
//                         ),
//                       ],
//                     ),
//                   ],
//                 ),
//               ),
//               if (selectionNumber != null)
//                 Container(
//                   padding: const EdgeInsets.symmetric(
//                     horizontal: 9,
//                     vertical: 6,
//                   ),
//                   decoration: BoxDecoration(
//                     color: primaryColor,
//                     borderRadius: BorderRadius.circular(9),
//                   ),
//                   child: Text(
//                     '#$selectionNumber',
//                     style: const TextStyle(
//                       color: Colors.white,
//                       fontSize: 12,
//                       fontWeight: FontWeight.bold,
//                     ),
//                   ),
//                 ),
//               if (selectionNumber != null) const SizedBox(width: 6),

//               // COMPARE TUTORS: add / remove this tutor from the
//               // side-by-side comparison (maximum 3 tutors).
//               CompareToggleChip(
//                 key: ValueKey('compare-toggle-$tutorId'),
//                 selected: isComparing,
//                 position: CompareSelectionStore.instance.positionOf(
//                   tutorId ?? -1,
//                 ),
//                 onTap: isSubmitting ? null : () => _toggleCompare(tutor),
//               ),
//             ],
//           ),

//           if (isSelected &&
//               selectedSlotsOfTutor != null &&
//               selectedSlotsOfTutor.isNotEmpty) ...[
//             const SizedBox(height: 10),
//             _statusLabel(
//               'Selected: '
//               '${selectedSlotsOfTutor.map((slot) => '${slot['day']} ${slot['time']}').join(', ')}'
//               ' — queue position $selectionNumber',
//               Icons.check_circle,
//               Colors.green,
//             ),
//           ],

//           const SizedBox(height: 15),

//           // LOCATION & TRAVEL TIME
//           Row(
//             children: [
//               const Icon(
//                 Icons.location_on_outlined,
//                 size: 17,
//                 color: primaryColor,
//               ),
//               const SizedBox(width: 6),
//               Expanded(
//                 child: Text(
//                   locationAvailable ? location : 'Tutor location unavailable',
//                   maxLines: 2,
//                   overflow: TextOverflow.ellipsis,
//                   style: const TextStyle(
//                     fontSize: 12,
//                     color: Colors.black54,
//                   ),
//                 ),
//               ),
//               if (travelStatus == 'ok' &&
//                   distanceKm != null &&
//                   travelTimeMinutes != null) ...[
//                 const Icon(
//                   Icons.directions_car_outlined,
//                   size: 15,
//                   color: primaryColor,
//                 ),
//                 const SizedBox(width: 4),
//                 const Text(
//                   'Driving',
//                   style: TextStyle(
//                     fontSize: 11,
//                     color: primaryColor,
//                     fontWeight: FontWeight.w600,
//                   ),
//                 ),
//               ],
//             ],
//           ),

//           const SizedBox(height: 8),

//           if (travelStatus == 'ok' &&
//               distanceKm != null &&
//               travelTimeMinutes != null)
//             _statusLabel(
//               _formatTravelSummary(distanceKm, travelTimeMinutes),
//               Icons.directions_car_outlined,
//               primaryColor,
//             )
//           else if (!locationAvailable ||
//               travelStatus == 'location_unavailable')
//             _statusLabel(
//               travelMessage.isNotEmpty
//                   ? travelMessage
//                   : 'Tutor location is unavailable.',
//               Icons.location_off_outlined,
//               Colors.orange.shade800,
//             )
//           else if (travelStatus == 'route_unavailable')
//             _statusLabel(
//               travelMessage.isNotEmpty
//                   ? travelMessage
//                   : 'No drivable road route available.',
//               Icons.alt_route_outlined,
//               Colors.orange.shade800,
//             )
//           else
//             _statusLabel(
//               travelMessage.isNotEmpty
//                   ? travelMessage
//                   : 'Unable to calculate road travel time right now.',
//               Icons.warning_amber_rounded,
//               Colors.red.shade700,
//             ),

//           const SizedBox(height: 14),

//           _buildDetailRow(
//             Icons.school_outlined,
//             'Grade',
//             grade,
//           ),

//           _buildDetailRow(
//             Icons.account_balance_outlined,
//             'Institute',
//             institute,
//           ),

//           _buildDetailRow(
//             Icons.payments_outlined,
//             'Hourly Fee',
//             price,
//             valueColor: primaryColor,
//           ),

//           const SizedBox(height: 15),

//           // PREVIOUS TEACHERS
//           _buildSectionHeading(
//             Icons.person_search_outlined,
//             'Previously Studied Under',
//           ),

//           const SizedBox(height: 9),

//           if (teachers.isEmpty)
//             _emptyDetail(
//               'No previous teacher information provided.',
//             )
//           else
//             ...teachers.map((teacher) {
//               if (teacher is! Map) {
//                 return const SizedBox.shrink();
//               }

//               final name = _displayValue(
//                 teacher['teacher_name'],
//                 'Unknown Teacher',
//               );

//               final teacherInstitute = _displayValue(
//                 teacher['institute'],
//               );

//               final year = _displayValue(
//                 teacher['study_year'],
//               );

//               final description = _displayValue(
//                 teacher['description'],
//                 '',
//               );

//               return Container(
//                 width: double.infinity,
//                 margin: const EdgeInsets.only(bottom: 7),
//                 padding: const EdgeInsets.all(11),
//                 decoration: BoxDecoration(
//                   color: Colors.grey.shade50,
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       name,
//                       style: const TextStyle(
//                         fontSize: 13,
//                         fontWeight: FontWeight.bold,
//                       ),
//                     ),
//                     const SizedBox(height: 4),
//                     Text(
//                       'Institute: $teacherInstitute',
//                       style: const TextStyle(
//                         fontSize: 11,
//                         color: Colors.black54,
//                       ),
//                     ),
//                     if (year != 'Not provided')
//                       Text(
//                         'Study year: $year',
//                         style: const TextStyle(
//                           fontSize: 11,
//                           color: Colors.black54,
//                         ),
//                       ),
//                     if (description.isNotEmpty)
//                       Text(
//                         'Details: $description',
//                         style: const TextStyle(
//                           fontSize: 11,
//                           color: Colors.black54,
//                         ),
//                       ),
//                   ],
//                 ),
//               );
//             }),

//           const SizedBox(height: 12),

//           // LAB STATUS
//           _buildSectionHeading(
//             Icons.science_outlined,
//             'Course Lab',
//           ),

//           const SizedBox(height: 8),

//           _statusLabel(
//             labCompleted
//                 ? 'Lab Completed'
//                 : 'Lab Not Completed / Not Confirmed',
//             labCompleted
//                 ? Icons.check_circle
//                 : Icons.info_outline,
//             labCompleted ? Colors.green : Colors.orange,
//           ),

//           const SizedBox(height: 15),

//           // PROGRAMMING LANGUAGES
//           _buildSectionHeading(
//             Icons.code,
//             'Programming Languages',
//           ),

//           const SizedBox(height: 8),

//           if (languages.isEmpty)
//             _emptyDetail(
//               'No programming languages provided for this course.',
//             )
//           else
//             Wrap(
//               spacing: 7,
//               runSpacing: 7,
//               children: languages.map((language) {
//                 final name = language is Map
//                     ? _displayValue(
//                         language['language_name'],
//                         'Unknown',
//                       )
//                     : language.toString();

//                 return Container(
//                   padding: const EdgeInsets.symmetric(
//                     horizontal: 11,
//                     vertical: 7,
//                   ),
//                   decoration: BoxDecoration(
//                     color: Colors.deepPurple.shade50,
//                     borderRadius: BorderRadius.circular(20),
//                   ),
//                   child: Text(
//                     name,
//                     style: TextStyle(
//                       color: Colors.deepPurple.shade700,
//                       fontSize: 12,
//                       fontWeight: FontWeight.w600,
//                     ),
//                   ),
//                 );
//               }).toList(),
//             ),

//           const SizedBox(height: 17),

//           // AVAILABLE SLOTS
//           _buildSectionHeading(
//             Icons.schedule,
//             'Available Time Slots',
//           ),

//           const SizedBox(height: 10),

//           if (slots.isEmpty)
//             _emptyDetail('No available time slots.')
//           else
//             ...slots.map((slot) {
//               return _buildAvailableSlot(
//                 tutorId: tutorId,
//                 day: slot['day'].toString(),
//                 time: slot['time'].toString(),
//               );
//             }),
//         ],
//       ),
//     );
//   }

//   // ============================================================
//   // SECTION HEADING
//   // ============================================================

//   Widget _buildSectionHeading(
//     IconData icon,
//     String title,
//   ) {
//     return Row(
//       children: [
//         Icon(
//           icon,
//           color: primaryColor,
//           size: 18,
//         ),
//         const SizedBox(width: 7),
//         Expanded(
//           child: Text(
//             title,
//             maxLines: 1,
//             overflow: TextOverflow.ellipsis,
//             style: const TextStyle(
//               fontWeight: FontWeight.bold,
//               fontSize: 13,
//               color: textColor,
//             ),
//           ),
//         ),
//       ],
//     );
//   }

//   // ============================================================
//   // DETAIL ROW
//   // ============================================================

//   Widget _buildDetailRow(
//     IconData icon,
//     String title,
//     String value, {
//     Color? valueColor,
//   }) {
//     return Container(
//       margin: const EdgeInsets.only(bottom: 7),
//       padding: const EdgeInsets.symmetric(
//         horizontal: 11,
//         vertical: 10,
//       ),
//       decoration: BoxDecoration(
//         color: Colors.grey.shade50,
//         borderRadius: BorderRadius.circular(10),
//       ),
//       child: Row(
//         children: [
//           Icon(
//             icon,
//             size: 18,
//             color: primaryColor,
//           ),
//           const SizedBox(width: 9),
//           SizedBox(
//             width: 75,
//             child: Text(
//               title,
//               style: const TextStyle(
//                 fontSize: 12,
//                 color: Colors.black54,
//               ),
//             ),
//           ),
//           const SizedBox(width: 6),
//           Expanded(
//             child: Text(
//               value,
//               textAlign: TextAlign.end,
//               style: TextStyle(
//                 fontSize: 12,
//                 fontWeight: FontWeight.bold,
//                 color: valueColor ?? textColor,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // ============================================================
//   // STATUS LABEL
//   // ============================================================

//   Widget _statusLabel(
//     String title,
//     IconData icon,
//     Color color,
//   ) {
//     return Container(
//       padding: const EdgeInsets.symmetric(
//         horizontal: 10,
//         vertical: 7,
//       ),
//       decoration: BoxDecoration(
//         color: color.withOpacity(0.09),
//         borderRadius: BorderRadius.circular(8),
//       ),
//       child: Row(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           Icon(icon, size: 15, color: color),
//           const SizedBox(width: 6),
//           Flexible(
//             child: Text(
//               title,
//               style: TextStyle(
//                 fontSize: 11,
//                 color: color,
//                 fontWeight: FontWeight.w600,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // ============================================================
//   // EMPTY DETAIL
//   // ============================================================

//   Widget _emptyDetail(String message) {
//     return Container(
//       width: double.infinity,
//       padding: const EdgeInsets.all(10),
//       decoration: BoxDecoration(
//         color: Colors.grey.shade50,
//         borderRadius: BorderRadius.circular(9),
//       ),
//       child: Text(
//         message,
//         style: const TextStyle(
//           fontSize: 11,
//           color: Colors.grey,
//         ),
//       ),
//     );
//   }

//   // ============================================================
//   // AVAILABLE SLOT (PER TUTOR)
//   // ============================================================

//   Widget _buildAvailableSlot({
//     required int? tutorId,
//     required String day,
//     required String time,
//   }) {
//     final isSelected = tutorId != null &&
//         _isSlotSelected(tutorId, day, time);

//     return Container(
//       margin: const EdgeInsets.only(bottom: 8),
//       padding: const EdgeInsets.symmetric(
//         horizontal: 10,
//         vertical: 9,
//       ),
//       decoration: BoxDecoration(
//         color: isSelected
//             ? Colors.teal.shade50
//             : Colors.grey.shade50,
//         borderRadius: BorderRadius.circular(11),
//         border: Border.all(
//           color: isSelected
//               ? primaryColor
//               : Colors.grey.shade200,
//         ),
//       ),
//       child: Row(
//         children: [
//           const Icon(
//             Icons.calendar_today_outlined,
//             size: 15,
//             color: primaryColor,
//           ),
//           const SizedBox(width: 7),
//           Expanded(
//             flex: 3,
//             child: Text(
//               day,
//               style: const TextStyle(
//                 fontSize: 12,
//                 fontWeight: FontWeight.w600,
//               ),
//             ),
//           ),
//           const Icon(
//             Icons.access_time,
//             size: 15,
//             color: primaryColor,
//           ),
//           const SizedBox(width: 6),
//           Expanded(
//             flex: 4,
//             child: Text(
//               time,
//               style: const TextStyle(
//                 fontSize: 11,
//                 fontWeight: FontWeight.w600,
//               ),
//             ),
//           ),
//           const SizedBox(width: 5),
//           SizedBox(
//             height: 34,
//             child: ElevatedButton(
//               onPressed: tutorId == null
//                   ? null
//                   : () => _toggleSlot(tutorId, day, time),
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: isSelected
//                     ? darkPrimaryColor
//                     : primaryColor,
//                 foregroundColor: Colors.white,
//                 elevation: 0,
//                 padding: const EdgeInsets.symmetric(
//                   horizontal: 11,
//                 ),
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(8),
//                 ),
//               ),
//               child: Text(
//                 isSelected ? 'Selected' : 'Select',
//                 style: const TextStyle(fontSize: 10),
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }





























































// // import 'dart:convert';
// // import 'package:flutter/material.dart';
// // import 'package:house_of_tutor/MapLocationScreen.dart';
// // import 'package:house_of_tutor/services/api_client.dart';
// // import 'package:house_of_tutor/services/auth_store.dart';
// // import 'package:latlong2/latlong.dart';

// // class StudentFindTutor extends StatefulWidget {
// //   final int courseId;
// //   final String courseName;
// //   final double? userLat;
// //   final double? userLng;
// //   final int? recommendedTutorId;

// //   const StudentFindTutor({
// //     super.key,
// //     required this.courseId,
// //     required this.courseName,
// //     this.userLat,
// //     this.userLng,
// //     this.recommendedTutorId,
// //   });

// //   @override
// //   State<StudentFindTutor> createState() => _StudentFindTutorState();
// // }

// // class _StudentFindTutorState extends State<StudentFindTutor> {
// //   // ============================================================
// //   // COLORS
// //   // ============================================================

// //   static const Color primaryColor = Color(0xFF1E8E7E);
// //   static const Color darkPrimaryColor = Color(0xFF176B60);
// //   static const Color backgroundColor = Color(0xFFF4F6F8);
// //   static const Color textColor = Color(0xFF263238);

// //   // ============================================================
// //   // STATE
// //   // ============================================================

// //   bool isLoading = true;
// //   bool isSubmitting = false;

// //   List<dynamic> tutorsList = [];
// //   List<dynamic> filteredTutors = [];

// //   String errorMessage = '';
// //   String sortBy = 'feedback';
// //   // Advanced tutor filters (values are applied together with name search).
// //   double? minRating, minFee, maxFee;
// //   int? minExperience;
// //   String qualificationFilter = '';
// //   bool labOnly = false;
// //   double? maxDistance;
// //   final maxDistanceController = TextEditingController();
// //   final minRatingController = TextEditingController();
// //   final minFeeController = TextEditingController();
// //   final maxFeeController = TextEditingController();
// //   final experienceController = TextEditingController();
// //   final qualificationController = TextEditingController();

// //   final TextEditingController searchController =
// //       TextEditingController();

// //   final TextEditingController learningDurationController =
// //       TextEditingController();

// //   // Each tutor has its OWN selected weekly slots.
// //   // Key = tutorId, Value = list of {'day': ..., 'time': ...}
// //   // The enrolled course plan decides how many slots per week
// //   // each tutor needs (Normal = 1, Fast Track 8w/2 = 2, Fast
// //   // Track 4w/4 = 4). The backend rejects the request when a
// //   // tutor does not have exactly that many slots.
// //   // Map literal is a LinkedHashMap, so selection order
// //   // (queue order) is preserved.
// //   final Map<int, List<Map<String, String>>> selectedSlots =
// //       <int, List<Map<String, String>>>{};

// //   // Filled from the search response wrapper (plan_type /
// //   // required_slots_per_week) so the dialog and the pre-submit
// //   // check can enforce the enrolled plan. The backend takes
// //   // the plan from the student's enrollment, NOT from the
// //   // request body, so there is no plan selector anymore.
// //   String enrolledPlanType = '';
// //   int requiredSlotsPerWeek = 0;

// //   String learningMode = 'FullTime';
// //   String learningDurationUnit = 'Days';

// //   DateTime startDate = DateTime.now();

// //   double? activeUserLat;
// //   double? activeUserLng;

// //   @override
// //   void initState() {
// //     super.initState();
// //     activeUserLat = widget.userLat;
// //     activeUserLng = widget.userLng;
// //     searchController.addListener(_filterTutors);
// //     fetchTutors();
// //   }

// //   @override
// //   void dispose() {
// //     searchController.dispose();
// //     learningDurationController.dispose();
// //     minRatingController.dispose();
// //     minFeeController.dispose();
// //     maxFeeController.dispose();
// //     experienceController.dispose();
// //     qualificationController.dispose();
// //     maxDistanceController.dispose();
// //     super.dispose();
// //   }

// //   // ============================================================
// //   // LOCATION
// //   // ============================================================

// //   bool _isValidLatitude(double value) =>
// //       !value.isNaN && !value.isInfinite && value >= -90 && value <= 90;

// //   bool _isValidLongitude(double value) =>
// //       !value.isNaN && !value.isInfinite && value >= -180 && value <= 180;

// //   bool _isValidCoordinates(double? lat, double? lng) {
// //     if (lat == null || lng == null) return false;
// //     if (!_isValidLatitude(lat) || !_isValidLongitude(lng)) return false;
// //     if (lat.abs() < 1e-6 && lng.abs() < 1e-6) return false;
// //     return true;
// //   }

// //   Future<Map<String, double>?> _syncStudentLocationFromProfile() async {
// //     try {
// //       final response = await ApiClient.get('/api/Student/my-profile');
// //       if (response.statusCode == 200) {
// //         final decoded = await ApiClient.decodeJson(response);
// //         final dynamic data = decoded is Map && decoded['data'] is Map
// //             ? decoded['data']
// //             : decoded;
// //         if (data is Map) {
// //           final dynamic rawLat = data['latitude'];
// //           final dynamic rawLng = data['longitude'];
// //           final double? lat = rawLat is num
// //               ? rawLat.toDouble()
// //               : double.tryParse(rawLat?.toString() ?? '');
// //           final double? lng = rawLng is num
// //               ? rawLng.toDouble()
// //               : double.tryParse(rawLng?.toString() ?? '');

// //           if (_isValidCoordinates(lat, lng)) {
// //             await AuthStore.instance.saveLocation(
// //               latitude: lat!,
// //               longitude: lng!,
// //             );
// //             activeUserLat = lat;
// //             activeUserLng = lng;
// //             return {'latitude': lat, 'longitude': lng};
// //           }
// //         }
// //       }
// //     } catch (e) {
// //       debugPrint('StudentFindTutor profile location sync skipped: $e');
// //     }
// //     return null;
// //   }

// //   Future<Map<String, double>?> _getUserLocation({
// //     bool syncFromProfile = false,
// //   }) async {
// //     if (syncFromProfile) {
// //       final synced = await _syncStudentLocationFromProfile();
// //       if (synced != null) return synced;
// //     }

// //     await AuthStore.instance.hydrate();
// //     final storedLat = AuthStore.instance.lastLat;
// //     final storedLng = AuthStore.instance.lastLng;

// //     // Prefer AuthStore if updated more recently than widget arguments,
// //     // or fall back to widget arguments when AuthStore is empty.
// //     if (_isValidCoordinates(storedLat, storedLng)) {
// //       activeUserLat = storedLat;
// //       activeUserLng = storedLng;
// //       return {
// //         'latitude': storedLat!,
// //         'longitude': storedLng!,
// //       };
// //     }

// //     if (_isValidCoordinates(activeUserLat, activeUserLng)) {
// //       return {
// //         'latitude': activeUserLat!,
// //         'longitude': activeUserLng!,
// //       };
// //     }

// //     return await _syncStudentLocationFromProfile();
// //   }

// //   Future<void> _pickAndSaveStudentLocation() async {
// //     final LatLng? picked = await Navigator.push<LatLng>(
// //       context,
// //       MaterialPageRoute(
// //         builder: (_) => const MapLocationScreen(),
// //       ),
// //     );

// //     if (picked == null || !mounted) return;

// //     await AuthStore.instance.hydrate();
// //     final int? userId = AuthStore.instance.userId;

// //     if (userId != null) {
// //       try {
// //         await ApiClient.post('/api/Auth/update-location', {
// //           'userId': userId,
// //           'latitude': picked.latitude,
// //           'longitude': picked.longitude,
// //         });
// //       } catch (e) {
// //         debugPrint('Update location API skipped: $e');
// //       }
// //     }

// //     await AuthStore.instance.saveLocation(
// //       latitude: picked.latitude,
// //       longitude: picked.longitude,
// //     );

// //     if (!mounted) return;

// //     setState(() {
// //       activeUserLat = picked.latitude;
// //       activeUserLng = picked.longitude;
// //     });

// //     await fetchTutors();
// //   }

// //   // ============================================================
// //   // GENERAL HELPERS
// //   // ============================================================

// //   String _displayValue(
// //     dynamic value, [
// //     String fallback = 'Not provided',
// //   ]) {
// //     if (value == null) return fallback;

// //     final result = value.toString().trim();

// //     if (result.isEmpty || result.toLowerCase() == 'null') {
// //       return fallback;
// //     }

// //     return result;
// //   }

// //   dynamic _firstValue(Map item, List<String> keys) {
// //     for (final key in keys) {
// //       final value = item[key];

// //       if (value != null &&
// //           value.toString().trim().isNotEmpty) {
// //         return value;
// //       }
// //     }

// //     return null;
// //   }

// //   double _toDouble(dynamic value) {
// //     if (value is num) return value.toDouble();
// //     return double.tryParse(value?.toString().trim() ?? '') ?? 0;
// //   }

// //   int _toInt(dynamic value) {
// //     if (value is num) return value.toInt();
// //     return int.tryParse(value?.toString().trim() ?? '') ?? 0;
// //   }

// //   int? _toIntNullable(dynamic value) {
// //     if (value is num) return value.toInt();
// //     return int.tryParse(value?.toString().trim() ?? '');
// //   }

// //   bool _toBool(dynamic value) {
// //     if (value == true) return true;
// //     if (value == false || value == null) return false;

// //     return value.toString().toLowerCase() == 'true' ||
// //         value.toString() == '1';
// //   }

// //   String _formatDate(DateTime date) {
// //     final year = date.year.toString().padLeft(4, '0');
// //     final month = date.month.toString().padLeft(2, '0');
// //     final day = date.day.toString().padLeft(2, '0');

// //     return '$year-$month-$day';
// //   }

// //   String _formatDisplayDate(DateTime date) {
// //     return '${date.day.toString().padLeft(2, '0')}/'
// //         '${date.month.toString().padLeft(2, '0')}/'
// //         '${date.year}';
// //   }

// //   String _extractErrorMessage(dynamic data, String fallback) {
// //     if (data is Map) {
// //       final message = data['message'] ?? data['error'];

// //       if (message != null &&
// //           message.toString().trim().isNotEmpty) {
// //         return message.toString();
// //       }
// //     }

// //     return fallback;
// //   }

// //   // ============================================================
// //   // TUTOR INFORMATION
// //   // ============================================================

// //   int? _getTutorId(dynamic tutor) {
// //     if (tutor is! Map) return null;

// //     return _toIntNullable(
// //       _firstValue(tutor, [
// //         'tutor_id',
// //         'tutorId',
// //         'id',
// //       ]),
// //     );
// //   }

// //   String _getTutorName(dynamic tutor) {
// //     if (tutor is! Map) return 'Tutor';

// //     return _displayValue(
// //       _firstValue(tutor, [
// //         'tutor_name',
// //         'tutorName',
// //         'name',
// //         'full_name',
// //         'fullName',
// //       ]),
// //       'Tutor',
// //     );
// //   }

// //   String _getTutorNameById(int tutorId) {
// //     for (final tutor in tutorsList) {
// //       if (_getTutorId(tutor) == tutorId) {
// //         return _getTutorName(tutor);
// //       }
// //     }
// //     return 'Tutor #$tutorId';
// //   }

// //   String _getInstitute(dynamic tutor) {
// //     if (tutor is! Map) return 'Not provided';

// //     return _displayValue(
// //       _firstValue(tutor, ['institute', 'Institute']),
// //     );
// //   }

// //   String _getGrade(dynamic tutor) {
// //     if (tutor is! Map) return 'Not provided';

// //     return _displayValue(
// //       _firstValue(tutor, ['grade', 'Grade']),
// //     );
// //   }

// //   String _getHourlyPrice(dynamic tutor) {
// //     if (tutor is! Map) return 'Not provided';

// //     final value = _firstValue(tutor, [
// //       'hourly_rate',
// //       'hourlyRate',
// //     ]);

// //     if (value == null) return 'Not provided';

// //     final amount = double.tryParse(value.toString());

// //     if (amount == null) return 'Not provided';

// //     final formatted = amount == amount.roundToDouble()
// //         ? amount.toStringAsFixed(0)
// //         : amount.toStringAsFixed(2);

// //     return 'Rs. $formatted / hour';
// //   }

// //   double _getRating(dynamic tutor) {
// //     if (tutor is! Map) return 0;

// //     return _toDouble(
// //       _firstValue(tutor, [
// //         'average_rating',
// //         'averageRating',
// //       ]),
// //     );
// //   }

// //   int _getReviewCount(dynamic tutor) {
// //     if (tutor is! Map) return 0;

// //     return _toInt(
// //       _firstValue(tutor, [
// //         'total_reviews',
// //         'totalReviews',
// //       ]),
// //     );
// //   }

// //   String _getLocation(dynamic tutor) {
// //     if (tutor is! Map) return 'Location unavailable';

// //     return _displayValue(
// //       _firstValue(tutor, ['location', 'address']),
// //       'Location unavailable',
// //     );
// //   }

// //   bool _isTutorLocationAvailable(dynamic tutor) {
// //     if (tutor is! Map) return false;

// //     final dynamic flag = tutor['is_location_available'] ?? tutor['isLocationAvailable'];
// //     if (flag is bool) return flag;
// //     if (flag != null) {
// //       final str = flag.toString().trim().toLowerCase();
// //       if (str == 'false' || str == '0') return false;
// //       if (str == 'true' || str == '1') return true;
// //     }

// //     final status = tutor['travel_status']?.toString().trim().toLowerCase() ?? '';
// //     if (status == 'location_unavailable') return false;

// //     return _getDistanceKm(tutor) != null || _getLocation(tutor) != 'Location unavailable';
// //   }

// //   double? _getDistanceKm(dynamic tutor) {
// //     if (tutor is! Map) return null;
// //     final raw = tutor['distance_km'] ?? tutor['distanceKm'] ?? tutor['distance'];
// //     if (raw == null) return null;
// //     if (raw is num) {
// //       final v = raw.toDouble();
// //       return (v.isNaN || v.isInfinite) ? null : v;
// //     }
// //     final parsed = double.tryParse(raw.toString().trim());
// //     return (parsed == null || parsed.isNaN || parsed.isInfinite) ? null : parsed;
// //   }

// //   int? _getTravelTimeMinutes(dynamic tutor) {
// //     if (tutor is! Map) return null;
// //     final raw = tutor['travel_time_minutes'] ?? tutor['travelTimeMinutes'];
// //     if (raw == null) return null;
// //     if (raw is num) return raw.round();
// //     final parsed = double.tryParse(raw.toString().trim());
// //     return parsed?.round();
// //   }

// //   String _getTravelStatus(dynamic tutor) {
// //     if (tutor is! Map) return 'location_unavailable';

// //     final explicit = (tutor['travel_status'] ?? tutor['travelStatus'])
// //             ?.toString()
// //             .trim()
// //             .toLowerCase() ??
// //         '';
// //     if (explicit.isNotEmpty) return explicit;

// //     if (!_isTutorLocationAvailable(tutor)) return 'location_unavailable';
// //     if (_getDistanceKm(tutor) != null && _getTravelTimeMinutes(tutor) != null) {
// //       return 'ok';
// //     }
// //     return 'routing_error';
// //   }

// //   String _getTravelMessage(dynamic tutor) {
// //     if (tutor is! Map) return '';
// //     return (tutor['travel_message'] ?? tutor['travelMessage'])?.toString().trim() ?? '';
// //   }

// //   String _formatTravelSummary(double distanceKm, int travelTimeMinutes) {
// //     final distanceText = distanceKm.toStringAsFixed(1);
// //     final minuteUnit = travelTimeMinutes == 1 ? 'minute' : 'minutes';
// //     return 'Distance: $distanceText KM | Travel Time: $travelTimeMinutes $minuteUnit';
// //   }

// //   List<dynamic> _getPreviousTeachers(dynamic tutor) {
// //     if (tutor is! Map) return [];

// //     final data = tutor['previous_teachers'];
// //     return data is List ? data : [];
// //   }

// //   List<dynamic> _getProgrammingLanguages(dynamic tutor) {
// //     if (tutor is! Map) return [];

// //     final data = tutor['programming_languages'];
// //     return data is List ? data : [];
// //   }

// //   bool _getLabCompleted(dynamic tutor) {
// //     if (tutor is! Map) return false;
// //     return _toBool(tutor['lab_completed']);
// //   }

// //   // ============================================================
// //   // AVAILABLE SLOTS
// //   // ============================================================

// //   List<dynamic> _getSlots(dynamic tutor) {
// //     if (tutor is! Map) return [];

// //     final rawSlots = tutor['common_slots'];

// //     if (rawSlots is! List) return [];

// //     return rawSlots.where((slot) {
// //       if (slot is! Map) return false;

// //       final day = slot['day']?.toString().trim() ?? '';
// //       final time = slot['time']?.toString().trim() ?? '';

// //       // If the backend supplies is_available, respect its value.
// //       // If the property is absent, the slot is treated as available.
// //       final availability = slot['is_available'];

// //       final available =
// //           availability == null || _toBool(availability);

// //       return available && day.isNotEmpty && time.isNotEmpty;
// //     }).toList();
// //   }

// //   // ============================================================
// //   // FETCH VISITING TUTORS
// //   // ============================================================

// //   Future<void> fetchTutors({bool syncProfileLocation = false}) async {
// //     if (!mounted) return;

// //     setState(() {
// //       isLoading = true;
// //       errorMessage = '';
// //     });

// //     try {
// //       final location = await _getUserLocation(
// //         syncFromProfile: syncProfileLocation,
// //       );

// //       if (location == null) {
// //         throw Exception(
// //           'Your location is not available. Please update your location and try again.',
// //         );
// //       }

// //       final userLat = location['latitude']!;
// //       final userLng = location['longitude']!;

// //       final endpoint =
// //           '/api/Student/search-by-time-location-visiting-tutor'
// //           '?userLat=$userLat'
// //           '&userLng=$userLng'
// //           '&courseId=${widget.courseId}'
// //           '&sortBy=$sortBy';

// //       debugPrint('VISITING TUTOR SEARCH: $endpoint');

// //       final response = await ApiClient.get(endpoint);

// //       debugPrint('Search Status: ${response.statusCode}');
// //       debugPrint('Search Response: ${response.body}');

// //       final data = await ApiClient.decodeJson(response);

// //       if (!mounted) return;

// //       if (response.statusCode >= 200 &&
// //           response.statusCode < 300) {
// //         List<dynamic> tutors = [];

// //         if (data is Map && data['tutors'] is List) {
// //           tutors = data['tutors'];
// //         } else if (data is List) {
// //           tutors = data;
// //         }

// //         if (data is Map) {
// //           enrolledPlanType =
// //               data['plan_type']?.toString() ?? '';

// //           final dynamic required =
// //               data['required_slots_per_week'];

// //           requiredSlotsPerWeek =
// //               required is num ? required.toInt() : 0;
// //         }

// //         final recommendedId = widget.recommendedTutorId;
// //         if (recommendedId != null) {
// //           final index = tutors.indexWhere(
// //             (tutor) => _getTutorId(tutor) == recommendedId,
// //           );
// //           if (index > 0) {
// //             final selectedTutor = tutors.removeAt(index);
// //             tutors.insert(0, selectedTutor);
// //           }
// //         }

// //         setState(() {
// //           tutorsList = tutors;
// //           filteredTutors = List.from(tutors);
// //           errorMessage = '';
// //           isLoading = false;
// //         });

// //         _filterTutors();
// //       } else {
// //         setState(() {
// //           tutorsList = [];
// //           filteredTutors = [];
// //           errorMessage = _extractErrorMessage(
// //             data,
// //             'No tutors available.',
// //           );
// //           isLoading = false;
// //         });
// //       }
// //     } catch (e) {
// //       debugPrint('StudentFindTutor Error: $e');

// //       if (!mounted) return;

// //       setState(() {
// //         isLoading = false;
// //         tutorsList = [];
// //         filteredTutors = [];
// //         errorMessage = e.toString().replaceFirst(
// //               'Exception: ',
// //               '',
// //             );
// //       });
// //     }
// //   }

// //   // ============================================================
// //   // SEARCH AND SORT
// //   // ============================================================

// //   Widget _filterInput(TextEditingController controller, String label, String hint, {bool decimal = false}) =>
// //       SizedBox(width: 125, child: TextField(controller: controller,
// //         keyboardType: TextInputType.numberWithOptions(decimal: decimal),
// //         decoration: InputDecoration(labelText: label, hintText: hint, isDense: true)));

// //   double? _parseFilterNumber(String value) {
// //     final cleaned = value.trim().replaceAll(',', '');
// //     return cleaned.isEmpty ? null : double.tryParse(cleaned);
// //   }

// //   void _applyAdvancedFilters(BuildContext sheetContext) {
// //     final minRatingValue = _parseFilterNumber(minRatingController.text);
// //     final minFeeValue = _parseFilterNumber(minFeeController.text);
// //     final maxFeeValue = _parseFilterNumber(maxFeeController.text);
// //     final maxDistanceValue = _parseFilterNumber(maxDistanceController.text);
// //     final experienceText = experienceController.text.trim();
// //     final experienceValue = experienceText.isEmpty ? null : int.tryParse(experienceText);
// //     final invalidNumber = (minRatingController.text.trim().isNotEmpty && minRatingValue == null) ||
// //         (minFeeController.text.trim().isNotEmpty && minFeeValue == null) ||
// //         (maxFeeController.text.trim().isNotEmpty && maxFeeValue == null) ||
// //         (maxDistanceController.text.trim().isNotEmpty && maxDistanceValue == null) ||
// //         (experienceText.isNotEmpty && experienceValue == null);
// //     String? error;
// //     if (invalidNumber) error = 'Enter valid numeric values in the filters.';
// //     if (minRatingValue != null && (minRatingValue < 0 || minRatingValue > 5)) error = 'Rating must be between 0 and 5.';
// //     if (minFeeValue != null && maxFeeValue != null && minFeeValue > maxFeeValue) error = 'Minimum fee cannot exceed maximum fee.';
// //     if (experienceValue != null && experienceValue < 0) error = 'Experience cannot be negative.';
// //     if (maxDistanceValue != null && maxDistanceValue < 0) error = 'Maximum distance cannot be negative.';
// //     if (error != null) {
// //       ScaffoldMessenger.of(this.context).showSnackBar(SnackBar(content: Text(error)));
// //       return;
// //     }
// //     setState(() {
// //       minRating = minRatingValue;
// //       minFee = minFeeValue;
// //       maxFee = maxFeeValue;
// //       minExperience = experienceValue;
// //       maxDistance = maxDistanceValue;
// //       qualificationFilter = qualificationController.text.trim();
// //     });
// //     _filterTutors();
// //     Navigator.of(sheetContext).pop();
// //   }

// //   Future<void> _showAdvancedFilters() async {
// //     await showModalBottomSheet<void>(
// //       context: context, isScrollControlled: true, useSafeArea: true,
// //       constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.82),
// //       builder: (context) => Padding(
// //         padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
// //         child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
// //           Row(children: [const Expanded(child: Text('Advanced filters', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),), IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))]),
// //           Wrap(spacing: 10, runSpacing: 8, children: [
// //             _filterInput(minRatingController, 'Min rating', '0–5', decimal: true),
// //             _filterInput(minFeeController, 'Min fee', 'PKR', decimal: true),
// //             _filterInput(maxFeeController, 'Max fee', 'PKR', decimal: true),
// //             _filterInput(experienceController, 'Experience (years)', 'e.g. 3'),
// //             _filterInput(maxDistanceController, 'Max distance', 'km', decimal: true),
// //             SizedBox(width: (MediaQuery.sizeOf(context).width - 48).clamp(190.0, 300.0).toDouble(), child: TextField(controller: qualificationController, decoration: const InputDecoration(labelText: 'Qualification contains', isDense: true))),
// //           ]),
// //           StatefulBuilder(builder: (context, setSheetState) => CheckboxListTile(contentPadding: EdgeInsets.zero, title: const Text('Lab completed only'), value: labOnly, onChanged: (v) { setState(() => labOnly = v ?? false); setSheetState(() {}); })),
// //           const SizedBox(height: 12),
// //           Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [TextButton(onPressed: () { setState(() { minRating = minFee = maxFee = maxDistance = null; minExperience = null; qualificationFilter = ''; labOnly = false; minRatingController.clear(); minFeeController.clear(); maxFeeController.clear(); experienceController.clear(); qualificationController.clear(); maxDistanceController.clear(); }); _filterTutors(); Navigator.pop(context); }, child: const Text('Clear filters')), FilledButton(onPressed: () => _applyAdvancedFilters(context), child: const Text('Apply filters'))]),
// //         ])),
// //       ),
// //     );
// //   }

// //   void _filterTutors() {
// //     if (!mounted) return;

// //     final query = searchController.text.trim().toLowerCase();

// //     final results = tutorsList.where((tutor) {
// //       final name = _getTutorName(tutor).toLowerCase();
// //       final institute = _getInstitute(tutor).toLowerCase();

// //       final searchMatch = name.contains(query) || institute.contains(query);
// //       double number(dynamic value) => value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0;
// //       final rating = number(tutor is Map ? (tutor['average_rating'] ?? tutor['averageRating']) : null);
// //       final fee = number(tutor is Map ? (tutor['hourly_rate'] ?? tutor['hourlyRate'] ?? tutor['hourly_fee']) : null);
// //       final bool feeMatches;
// //       if (minFee == null && maxFee == null) {
// //         feeMatches = true;
// //       } else if (minFee != null && maxFee != null) {
// //         feeMatches = fee >= minFee! && fee <= maxFee!;
// //       } else if (minFee != null) {
// //         feeMatches = (fee - minFee!).abs() < 0.01;
// //       } else {
// //         feeMatches = (fee - maxFee!).abs() < 0.01;
// //       }
// //       final experience = number(tutor is Map ? (tutor['experience'] ?? tutor['Experience']) : null);
// //       final qualification = (tutor is Map ? (tutor['qualification'] ?? tutor['Qualification']) : null)?.toString().toLowerCase() ?? '';
// //       final labValue = tutor is Map ? (tutor['lab_completed'] ?? tutor['LabCompleted'] ?? tutor['labCompleted']) : null;
// //       final labDone = labValue == true || labValue?.toString().toLowerCase() == 'true' || labValue?.toString() == '1';
// //       final distanceKm = _getDistanceKm(tutor);
// //       return searchMatch &&
// //           (minRating == null || rating >= minRating!) &&
// //           feeMatches &&
// //           (minExperience == null || experience == minExperience!.toDouble()) &&
// //           (maxDistance == null || (distanceKm != null && distanceKm <= maxDistance!)) &&
// //           (qualificationFilter.isEmpty || qualification.contains(qualificationFilter.toLowerCase())) &&
// //           (!labOnly || labDone);
// //     }).toList();

// //     setState(() {
// //       filteredTutors = results;
// //     });
// //   }

// //   void _changeSort(String? value) {
// //     if (value == null || value == sortBy) return;

// //     // Selections are kept because they are stored by tutor ID.
// //     setState(() {
// //       sortBy = value;
// //     });

// //     fetchTutors();
// //   }

// //   // ============================================================
// //   // SLOT / TUTOR SELECTION (PER TUTOR)
// //   // ============================================================

// //   bool _isSlotSelected(int tutorId, String day, String time) {
// //     final slots = selectedSlots[tutorId];

// //     if (slots == null) return false;

// //     return slots.any(
// //       (slot) =>
// //           slot['day']!.trim().toLowerCase() ==
// //               day.trim().toLowerCase() &&
// //           slot['time']!.trim().toLowerCase() ==
// //               time.trim().toLowerCase(),
// //     );
// //   }

// //   // Tap a slot -> the slot is added to this tutor's weekly
// //   // slots (a tutor may get 1, 2 or 4 slots depending on the
// //   // enrolled plan). Tap the same slot again -> only that
// //   // slot is removed; when the last slot goes, the tutor is
// //   // removed too.
// //   void _toggleSlot(int tutorId, String day, String time) {
// //     setState(() {
// //       final slots = selectedSlots.putIfAbsent(
// //         tutorId,
// //         () => <Map<String, String>>[],
// //       );

// //       final int existing = slots.indexWhere(
// //         (slot) =>
// //             slot['day']!.trim().toLowerCase() ==
// //                 day.trim().toLowerCase() &&
// //             slot['time']!.trim().toLowerCase() ==
// //                 time.trim().toLowerCase(),
// //       );

// //       if (existing >= 0) {
// //         slots.removeAt(existing);

// //         if (slots.isEmpty) {
// //           selectedSlots.remove(tutorId);
// //         }
// //       } else {
// //         slots.add({'day': day.trim(), 'time': time.trim()});
// //       }
// //     });
// //   }

// //   void _removeTutor(int tutorId) {
// //     setState(() {
// //       selectedSlots.remove(tutorId);
// //     });
// //   }

// //   void _clearSelection() {
// //     setState(() {
// //       selectedSlots.clear();
// //     });
// //   }

// //   // ============================================================
// //   // CREATE REQUEST
// //   // Backend: POST /api/Student/create-request
// //   // ============================================================

// //   Future<void> bookClassRequest() async {
// //     if (selectedSlots.isEmpty) {
// //       _showError(
// //         'Please select at least one tutor with a time slot.',
// //       );
// //       return;
// //     }

// //     final now = DateTime.now();

// //     final today = DateTime(now.year, now.month, now.day);

// //     final selectedDate = DateTime(
// //       startDate.year,
// //       startDate.month,
// //       startDate.day,
// //     );

// //     if (selectedDate.isBefore(today)) {
// //       _showError('Start date cannot be in the past.');
// //       return;
// //     }

// //     // ----------------------------------------------------------
// //     // LEARNING DURATION
// //     // ----------------------------------------------------------

// //     int? learningDuration;

// //     if (learningMode == 'SpecificTime') {
// //       learningDuration = int.tryParse(
// //         learningDurationController.text.trim(),
// //       );

// //       if (learningDuration == null || learningDuration <= 0) {
// //         _showError('Enter a valid learning duration.');
// //         return;
// //       }

// //       if (!['Days', 'Weeks', 'Months']
// //           .contains(learningDurationUnit)) {
// //         _showError('Please select a valid duration unit.');
// //         return;
// //       }
// //     }

// //     // ----------------------------------------------------------
// //     // ACCELERATED PLAN
// //     // ----------------------------------------------------------

// //     // The enrolled plan (not the request body) decides how
// //     // many slots each tutor must have. The backend rejects
// //     // the whole request when the count does not match, so
// //     // check it here first and show a clear message.
// //     if (requiredSlotsPerWeek > 0) {
// //       for (final entry in selectedSlots.entries) {
// //         if (entry.value.length != requiredSlotsPerWeek) {
// //           _showError(
// //             '${_getTutorNameById(entry.key)}: your course plan '
// //             'needs exactly $requiredSlotsPerWeek slot(s) per week '
// //             'for every tutor, but this tutor has '
// //             '${entry.value.length} selected.',
// //           );
// //           return;
// //         }
// //       }
// //     }

// //     if (!mounted) return;

// //     setState(() {
// //       isSubmitting = true;
// //     });

// //     try {
// //       // --------------------------------------------------------
// //       // TUTOR REQUESTS (each tutor has its own weekly slots)
// //       // Order = queue order (first selected = first in queue)
// //       // "slots" holds ALL weekly slots for that tutor; the
// //       // backend requires exactly required_slots_per_week of
// //       // them (Normal = 1, Fast Track = 2 or 4).
// //       // --------------------------------------------------------

// //       final tutorRequests = selectedSlots.entries
// //           .map((entry) => {
// //                 'tutor_id': entry.key,

// //                 // Primary slot = first selected slot.
// //                 // CreateTutorRequestDto.day/time are NON-NULLABLE
// //                 // strings and the project has nullable reference
// //                 // types enabled, so model binding treats them as
// //                 // implicitly required — they must always be sent
// //                 // (same shape as the group's React reference app).
// //                 'day': entry.value.first['day'],
// //                 'time': entry.value.first['time'],

// //                 // ALL weekly slots selected for this tutor
// //                 // (exactly required_slots_per_week of them).
// //                 'slots': entry.value
// //                     .map(
// //                       (slot) => {
// //                         'day': slot['day'],
// //                         'time': slot['time'],
// //                       },
// //                     )
// //                     .toList(),
// //               })
// //           .toList();

// //       // --------------------------------------------------------
// //       // BACKEND REQUEST BODY — identical to the group's React
// //       // reference implementation (StudentFindTutor.js):
// //       // course_id, tutor_requests[{tutor_id, day, time, slots}],
// //       // learning_mode, learning_duration, learning_duration_unit.
// //       // plan_type / requested_duration_weeks /
// //       // requested_classes_per_week are NOT sent: the backend
// //       // reads the plan from the student's enrollment.
// //       // --------------------------------------------------------

// //       final requestBody = <String, dynamic>{
// //         'course_id': widget.courseId,

// //         'tutor_requests': tutorRequests,

// //         'learning_mode': learningMode,

// //         // Always sent (null for FullTime), exactly like the
// //         // React reference — the backend only reads them for
// //         // SpecificTime.
// //         'learning_duration':
// //             learningMode == 'SpecificTime' ? learningDuration : null,
// //         'learning_duration_unit':
// //             learningMode == 'SpecificTime' ? learningDurationUnit : null,

// //         // Optional field. The React reference omits it (the
// //         // backend then defaults to today); this screen keeps its
// //         // Course Start Date picker, so the chosen date is sent.
// //         'start_date': _formatDate(startDate),
// //       };

// //       debugPrint('====================================');
// //       debugPrint('CREATE TUTOR REQUEST');
// //       debugPrint('Request Body: ${jsonEncode(requestBody)}');
// //       debugPrint('====================================');

// //       final response = await ApiClient.post(
// //         '/api/Student/create-request',
// //         requestBody,
// //       );

// //       debugPrint('Create Status: ${response.statusCode}');
// //       debugPrint('Create Response: ${response.body}');

// //       final data = await ApiClient.decodeJson(response);

// //       if (!mounted) return;

// //       if (response.statusCode >= 200 &&
// //           response.statusCode < 300) {
// //         setState(() {
// //           isSubmitting = false;
// //           selectedSlots.clear();

// //           learningDurationController.clear();
// //         });

// //         _showSuccessDialog(
// //           _extractErrorMessage(
// //             data,
// //             'Tutor request created successfully.',
// //           ),
// //           data,
// //         );
// //       } else {
// //         setState(() {
// //           isSubmitting = false;
// //         });

// //         _showError(
// //           _extractErrorMessage(
// //             data,
// //             'Failed to create tutor request.',
// //           ),
// //         );
// //       }
// //     } catch (e) {
// //       if (!mounted) return;

// //       setState(() {
// //         isSubmitting = false;
// //       });

// //       _showError(
// //         'Error creating request: ${e.toString().replaceFirst('Exception: ', '')}',
// //       );
// //     }
// //   }

// //   // ============================================================
// //   // SUCCESS DIALOG
// //   // ============================================================

// //   void _showSuccessDialog(String message, dynamic data) {
// //     final requestGroupId =
// //         data is Map ? data['request_group_id'] : null;

// //     final requestId =
// //         data is Map ? data['request_id'] : null;

// //     final totalTutors =
// //         data is Map ? data['total_tutors'] : null;

// //     final plan =
// //         data is Map ? data['plan_type'] : '';

// //     final deadline =
// //         data is Map ? data['response_deadline'] : null;

// //     final originalWeeks =
// //         data is Map ? data['original_duration_weeks'] : null;

// //     final originalClasses =
// //         data is Map ? data['original_classes_per_week'] : null;

// //     final requestedWeeks =
// //         data is Map ? data['requested_duration_weeks'] : null;

// //     final requestedClasses =
// //         data is Map ? data['requested_classes_per_week'] : null;

// //     final totalClasses =
// //         data is Map ? data['total_classes'] : null;

// //     final responseStartDate =
// //         data is Map ? data['start_date'] : null;

// //     showDialog(
// //       context: context,
// //       barrierDismissible: false,
// //       builder: (dialogContext) {
// //         return AlertDialog(
// //           backgroundColor: Colors.white,
// //           shape: RoundedRectangleBorder(
// //             borderRadius: BorderRadius.circular(22),
// //           ),
// //           content: SingleChildScrollView(
// //             child: Column(
// //               mainAxisSize: MainAxisSize.min,
// //               children: [
// //                 Container(
// //                   height: 76,
// //                   width: 76,
// //                   decoration: BoxDecoration(
// //                     color: Colors.teal.shade50,
// //                     shape: BoxShape.circle,
// //                   ),
// //                   child: const Icon(
// //                     Icons.check_circle_rounded,
// //                     color: primaryColor,
// //                     size: 53,
// //                   ),
// //                 ),
// //                 const SizedBox(height: 16),
// //                 const Text(
// //                   'Request Submitted!',
// //                   style: TextStyle(
// //                     fontSize: 21,
// //                     fontWeight: FontWeight.bold,
// //                     color: textColor,
// //                   ),
// //                 ),
// //                 const SizedBox(height: 9),
// //                 Text(
// //                   message,
// //                   textAlign: TextAlign.center,
// //                   style: const TextStyle(
// //                     color: Colors.black54,
// //                     height: 1.5,
// //                   ),
// //                 ),
// //                 const SizedBox(height: 18),

// //                 if (requestGroupId != null)
// //                   _successDetail(
// //                     'Request Group',
// //                     '#$requestGroupId',
// //                   ),

// //                 if (requestId != null)
// //                   _successDetail(
// //                     'Request ID',
// //                     '$requestId',
// //                   ),

// //                 if (totalTutors != null)
// //                   _successDetail(
// //                     'Selected Tutors',
// //                     '$totalTutors',
// //                   ),

// //                 _successDetail('Course Plan', '$plan'),

// //                 if (originalWeeks != null)
// //                   _successDetail(
// //                     'Original Duration',
// //                     '$originalWeeks weeks',
// //                   ),

// //                 if (originalClasses != null)
// //                   _successDetail(
// //                     'Original Classes/Week',
// //                     '$originalClasses',
// //                   ),

// //                 if (requestedWeeks != null)
// //                   _successDetail(
// //                     'Requested Duration',
// //                     '$requestedWeeks weeks',
// //                   ),

// //                 if (requestedClasses != null)
// //                   _successDetail(
// //                     'Requested Classes/Week',
// //                     '$requestedClasses',
// //                   ),

// //                 if (totalClasses != null)
// //                   _successDetail(
// //                     'Total Course Classes',
// //                     '$totalClasses',
// //                   ),

// //                 if (responseStartDate != null)
// //                   _successDetail(
// //                     'Start Date',
// //                     '$responseStartDate',
// //                   ),

// //                 if (deadline != null)
// //                   _successDetail(
// //                     'Response Deadline',
// //                     '$deadline',
// //                   ),

// //                 const SizedBox(height: 14),

// //                 Container(
// //                   padding: const EdgeInsets.all(13),
// //                   decoration: BoxDecoration(
// //                     color: Colors.teal.shade50,
// //                     borderRadius: BorderRadius.circular(13),
// //                   ),
// //                   child: const Text(
// //                     'The first tutor receives your request first. '
// //                     'They have 2 minutes to respond before the queue proceeds.',
// //                     textAlign: TextAlign.center,
// //                     style: TextStyle(
// //                       color: darkPrimaryColor,
// //                       fontSize: 12,
// //                       height: 1.5,
// //                     ),
// //                   ),
// //                 ),
// //               ],
// //             ),
// //           ),
// //           actions: [
// //             SizedBox(
// //               width: double.infinity,
// //               child: ElevatedButton(
// //                 onPressed: () {
// //                   Navigator.pop(dialogContext);
// //                 },
// //                 style: _primaryButtonStyle(),
// //                 child: const Text('Done'),
// //               ),
// //             ),
// //           ],
// //         );
// //       },
// //     );
// //   }

// //   Widget _successDetail(String title, String value) {
// //     return Padding(
// //       padding: const EdgeInsets.symmetric(vertical: 5),
// //       child: Row(
// //         children: [
// //           Expanded(
// //             child: Text(
// //               title,
// //               style: const TextStyle(
// //                 color: Colors.black54,
// //                 fontSize: 12,
// //               ),
// //             ),
// //           ),
// //           const SizedBox(width: 8),
// //           Flexible(
// //             child: Text(
// //               value,
// //               textAlign: TextAlign.end,
// //               style: const TextStyle(
// //                 fontWeight: FontWeight.bold,
// //                 fontSize: 12,
// //                 color: textColor,
// //               ),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // BOOKING CONFIRMATION DIALOG
// //   // ============================================================

  
// // void _showBookingDialog() {
// //   if (selectedSlots.isEmpty) {
// //     _showError('Select a tutor and time slot first.');
// //     return;
// //   }

// //   // Always select FullTime by default whenever dialog opens.
// //   String dialogLearningMode = 'FullTime';

// //   // Default duration unit.
// //   String dialogDurationUnit = 'Days';

// //   // Start with an empty duration.
// //   final learningDurationDialog = TextEditingController();

// //   DateTime dialogStartDate = startDate;

// //   showDialog(
// //     context: context,
// //     builder: (dialogContext) {
// //       return StatefulBuilder(
// //         builder: (context, setDialogState) {
// //           return AlertDialog(
// //             backgroundColor: Colors.white,
// //             shape: RoundedRectangleBorder(
// //               borderRadius: BorderRadius.circular(22),
// //             ),
// //             title: Row(
// //               children: [
// //                 Container(
// //                   height: 42,
// //                   width: 42,
// //                   decoration: BoxDecoration(
// //                     color: Colors.teal.shade50,
// //                     borderRadius: BorderRadius.circular(12),
// //                   ),
// //                   child: const Icon(
// //                     Icons.assignment_outlined,
// //                     color: primaryColor,
// //                   ),
// //                 ),
// //                 const SizedBox(width: 11),
// //                 const Expanded(
// //                   child: Text(
// //                     'Confirm Request',
// //                     style: TextStyle(
// //                       fontSize: 19,
// //                       fontWeight: FontWeight.bold,
// //                     ),
// //                   ),
// //                 ),
// //               ],
// //             ),
// //             content: SizedBox(
// //               width: double.maxFinite,
// //               child: SingleChildScrollView(
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   mainAxisSize: MainAxisSize.min,
// //                   children: [
// //                     _dialogSectionTitle(
// //                       'Request Summary (Queue Order)',
// //                     ),

// //                     ...selectedSlots.entries
// //                         .toList()
// //                         .asMap()
// //                         .entries
// //                         .map((item) {
// //                       final position = item.key + 1;
// //                       final tutorId = item.value.key;
// //                       final slots = item.value.value;

// //                       final slotsText = slots
// //                           .map(
// //                             (slot) =>
// //                                 '${slot['day']} - ${slot['time']}',
// //                           )
// //                           .join('\n');

// //                       return _dialogInfo(
// //                         Icons.person_outline,
// //                         '#$position ${_getTutorNameById(tutorId)}\n'
// //                         '$slotsText',
// //                       );
// //                     }),

// //                     const SizedBox(height: 20),

// //                     _dialogSectionTitle('Course Plan'),

// //                     const SizedBox(height: 9),

// //                     _informationBox(
// //                       enrolledPlanType.isNotEmpty
// //                           ? '$enrolledPlanType Plan'
// //                           : 'Your Course Plan',
// //                       requiredSlotsPerWeek > 0
// //                           ? 'This plan needs exactly '
// //                               '$requiredSlotsPerWeek slot(s) per '
// //                               'week for every tutor. The plan is '
// //                               'fixed by your enrollment and cannot '
// //                               'be changed here.'
// //                           : 'The plan is fixed by your enrollment '
// //                               'and cannot be changed here.',
// //                       Colors.teal,
// //                     ),

// //                     const SizedBox(height: 20),

// //                     // _dialogSectionTitle('Course Start Date'),

// //                     // const SizedBox(height: 9),

// //                     // InkWell(
// //                     //   borderRadius: BorderRadius.circular(12),
// //                     //   onTap: () async {
// //                     //     final now = DateTime.now();

// //                     //     final today = DateTime(
// //                     //       now.year,
// //                     //       now.month,
// //                     //       now.day,
// //                     //     );

// //                     //     final selected = await showDatePicker(
// //                     //       context: dialogContext,
// //                     //       initialDate:
// //                     //           dialogStartDate.isBefore(today)
// //                     //               ? today
// //                     //               : dialogStartDate,
// //                     //       firstDate: today,
// //                     //       lastDate: DateTime(2100),
// //                     //       builder: (context, child) {
// //                     //         return Theme(
// //                     //           data: Theme.of(context).copyWith(
// //                     //             colorScheme:
// //                     //                 const ColorScheme.light(
// //                     //               primary: primaryColor,
// //                     //             ),
// //                     //           ),
// //                     //           child: child!,
// //                     //         );
// //                     //       },
// //                     //     );

// //                     //     if (selected != null) {
// //                     //       setDialogState(() {
// //                     //         dialogStartDate = selected;
// //                     //       });
// //                     //     }
// //                     //   },
// //                     //   child: Container(
// //                     //     width: double.infinity,
// //                     //     padding: const EdgeInsets.all(14),
// //                     //     decoration: BoxDecoration(
// //                     //       border: Border.all(
// //                     //         color: Colors.grey.shade300,
// //                     //       ),
// //                     //       borderRadius: BorderRadius.circular(12),
// //                     //     ),
// //                     //     child: Row(
// //                     //       children: [
// //                     //         const Icon(
// //                     //           Icons.date_range_outlined,
// //                     //           color: primaryColor,
// //                     //         ),
// //                     //         const SizedBox(width: 10),
// //                     //         Expanded(
// //                     //           child: Text(
// //                     //             _formatDisplayDate(dialogStartDate),
// //                     //             style: const TextStyle(
// //                     //               fontWeight: FontWeight.w600,
// //                     //             ),
// //                     //           ),
// //                     //         ),
// //                     //         const Icon(
// //                     //           Icons.keyboard_arrow_down,
// //                     //           color: Colors.grey,
// //                     //         ),
// //                     //       ],
// //                     //     ),
// //                     //   ),
// //                     // ),

// //                     const SizedBox(height: 20),

// //                     // _dialogSectionTitle('Learning Mode'),

// //                     // const SizedBox(height: 9),

// //                     // DropdownButtonFormField<String>(
// //                     //   // FullTime is ALWAYS selected initially.
// //                     //   value: 'FullTime',
// //                     //   isExpanded: true,
// //                     //   decoration: _inputDecoration(
// //                     //     'Select learning mode',
// //                     //     Icons.access_time,
// //                     //   ),
// //                     //   items: const [
// //                     //     DropdownMenuItem(
// //                     //       value: 'FullTime',
// //                     //       child: Text('Full Time'),
// //                     //     ),
// //                     //     DropdownMenuItem(
// //                     //       value: 'SpecificTime',
// //                     //       child: Text('Specific Time'),
// //                     //     ),
// //                     //   ],
// //                     //   onChanged: (value) {
// //                     //     if (value == null) return;

// //                     //     setDialogState(() {
// //                     //       dialogLearningMode = value;
// //                     //     });
// //                     //   },
// //                     // ),

// //                     // if (dialogLearningMode == 'SpecificTime') ...[
// //                     //   const SizedBox(height: 12),

// //                     //   TextField(
// //                     //     controller: learningDurationDialog,
// //                     //     keyboardType: TextInputType.number,
// //                     //     decoration: _inputDecoration(
// //                     //       'Learning duration',
// //                     //       Icons.timelapse,
// //                     //     ),
// //                     //   ),

// //                     //   const SizedBox(height: 12),

// //                     //   DropdownButtonFormField<String>(
// //                     //     value: dialogDurationUnit,
// //                     //     isExpanded: true,
// //                     //     decoration: _inputDecoration(
// //                     //       'Duration unit',
// //                     //       Icons.schedule,
// //                     //     ),
// //                     //     items: const [
// //                     //       DropdownMenuItem(
// //                     //         value: 'Days',
// //                     //         child: Text('Days'),
// //                     //       ),
// //                     //       DropdownMenuItem(
// //                     //         value: 'Weeks',
// //                     //         child: Text('Weeks'),
// //                     //       ),
// //                     //       DropdownMenuItem(
// //                     //         value: 'Months',
// //                     //         child: Text('Months'),
// //                     //       ),
// //                     //     ],
// //                     //     onChanged: (value) {
// //                     //       if (value == null) return;

// //                     //       setDialogState(() {
// //                     //         dialogDurationUnit = value;
// //                     //       });
// //                     //     },
// //                     //   ),
// //                     // ],
// //                   ],
// //                 ),
// //               ),
// //             ),
// //             actionsPadding: const EdgeInsets.fromLTRB(
// //               18,
// //               0,
// //               18,
// //               16,
// //             ),
// //             actions: [
// //               Row(
// //                 children: [
// //                   Expanded(
// //                     child: OutlinedButton(
// //                       onPressed: isSubmitting
// //                           ? null
// //                           : () {
// //                               Navigator.pop(dialogContext);
// //                             },
// //                       style: OutlinedButton.styleFrom(
// //                         minimumSize: const Size(0, 48),
// //                         foregroundColor: Colors.black54,
// //                         side: BorderSide(
// //                           color: Colors.grey.shade300,
// //                         ),
// //                         shape: RoundedRectangleBorder(
// //                           borderRadius: BorderRadius.circular(12),
// //                         ),
// //                       ),
// //                       child: const Text('Cancel'),
// //                     ),
// //                   ),

// //                   const SizedBox(width: 10),

// //                   Expanded(
// //                     child: ElevatedButton(
// //                       onPressed: isSubmitting
// //                           ? null
// //                           : () async {
// //                               // Save selected learning mode.
// //                               learningMode = dialogLearningMode;

// //                               learningDurationUnit =
// //                                   dialogDurationUnit;

// //                               startDate = dialogStartDate;

// //                               if (learningMode == 'SpecificTime') {
// //                                 learningDurationController.text =
// //                                     learningDurationDialog.text.trim();
// //                               } else {
// //                                 learningDurationController.clear();
// //                               }

// //                               Navigator.pop(dialogContext);

// //                               await bookClassRequest();
// //                             },
// //                       style: _primaryButtonStyle(),
// //                       child: const Text('Send Request'),
// //                     ),
// //                   ),
// //                 ],
// //               ),
// //             ],
// //           );
// //         },
// //       );
// //     },
// //   ).then((_) {
// //     learningDurationDialog.dispose();
// //   });
// // }


// //   // ============================================================
// //   // DIALOG HELPERS
// //   // ============================================================

// //   Widget _dialogSectionTitle(String title) {
// //     return Text(
// //       title,
// //       style: const TextStyle(
// //         fontWeight: FontWeight.bold,
// //         fontSize: 14,
// //         color: textColor,
// //       ),
// //     );
// //   }

// //   Widget _dialogInfo(IconData icon, String text) {
// //     return Container(
// //       width: double.infinity,
// //       margin: const EdgeInsets.only(top: 8),
// //       padding: const EdgeInsets.all(12),
// //       decoration: BoxDecoration(
// //         color: Colors.teal.shade50,
// //         borderRadius: BorderRadius.circular(11),
// //       ),
// //       child: Row(
// //         children: [
// //           Icon(icon, color: primaryColor, size: 19),
// //           const SizedBox(width: 9),
// //           Expanded(
// //             child: Text(
// //               text,
// //               style: const TextStyle(
// //                 color: darkPrimaryColor,
// //                 fontWeight: FontWeight.w600,
// //                 fontSize: 12,
// //               ),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _informationBox(
// //     String title,
// //     String description,
// //     MaterialColor color,
// //   ) {
// //     return Container(
// //       width: double.infinity,
// //       padding: const EdgeInsets.all(12),
// //       decoration: BoxDecoration(
// //         color: color.shade50,
// //         borderRadius: BorderRadius.circular(12),
// //         border: Border.all(color: color.shade100),
// //       ),
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           Text(
// //             title,
// //             style: TextStyle(
// //               color: color.shade800,
// //               fontWeight: FontWeight.bold,
// //               fontSize: 12,
// //             ),
// //           ),
// //           const SizedBox(height: 4),
// //           Text(
// //             description,
// //             style: TextStyle(
// //               color: color.shade800,
// //               fontSize: 11,
// //               height: 1.45,
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   InputDecoration _inputDecoration(
// //     String hint,
// //     IconData icon,
// //   ) {
// //     return InputDecoration(
// //       hintText: hint,
// //       prefixIcon: Icon(icon, size: 19, color: primaryColor),
// //       filled: true,
// //       fillColor: Colors.grey.shade50,
// //       border: OutlineInputBorder(
// //         borderRadius: BorderRadius.circular(12),
// //         borderSide: BorderSide(color: Colors.grey.shade300),
// //       ),
// //       enabledBorder: OutlineInputBorder(
// //         borderRadius: BorderRadius.circular(12),
// //         borderSide: BorderSide(color: Colors.grey.shade300),
// //       ),
// //       focusedBorder: OutlineInputBorder(
// //         borderRadius: BorderRadius.circular(12),
// //         borderSide: const BorderSide(
// //           color: primaryColor,
// //           width: 1.5,
// //         ),
// //       ),
// //       contentPadding: const EdgeInsets.symmetric(
// //         horizontal: 12,
// //         vertical: 14,
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // BUTTON STYLE
// //   // ============================================================

// //   ButtonStyle _primaryButtonStyle() {
// //     return ElevatedButton.styleFrom(
// //       backgroundColor: primaryColor,
// //       foregroundColor: Colors.white,
// //       disabledBackgroundColor: Colors.grey.shade400,
// //       elevation: 0,
// //       minimumSize: const Size(double.infinity, 48),
// //       shape: RoundedRectangleBorder(
// //         borderRadius: BorderRadius.circular(12),
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // ERROR MESSAGE
// //   // ============================================================

// //   void _showError(String message) {
// //     if (!mounted) return;

// //     ScaffoldMessenger.of(context)
// //       ..hideCurrentSnackBar()
// //       ..showSnackBar(
// //         SnackBar(
// //           content: Text(message),
// //           backgroundColor: Colors.red.shade700,
// //           behavior: SnackBarBehavior.floating,
// //           duration: const Duration(seconds: 4),
// //         ),
// //       );
// //   }

// //   // ============================================================
// //   // MAIN SCREEN
// //   // ============================================================

// //   @override
// //   Widget build(BuildContext context) {
// //     return Scaffold(
// //       backgroundColor: backgroundColor,
// //       appBar: AppBar(
// //         elevation: 0,
// //         backgroundColor: Colors.white,
// //         foregroundColor: textColor,
// //         centerTitle: true,
// //         title: Column(
// //           children: [
// //             const Text(
// //               'FIND YOUR TUTOR',
// //               style: TextStyle(
// //                 color: primaryColor,
// //                 fontSize: 10,
// //                 fontWeight: FontWeight.bold,
// //                 letterSpacing: 1.5,
// //               ),
// //             ),
// //             const SizedBox(height: 3),
// //             Text(
// //               widget.courseName,
// //               maxLines: 1,
// //               overflow: TextOverflow.ellipsis,
// //               style: const TextStyle(
// //                 fontSize: 17,
// //                 fontWeight: FontWeight.bold,
// //                 color: textColor,
// //               ),
// //             ),
// //           ],
// //         ),
// //         actions: [
// //           IconButton(
// //             tooltip: 'Update Location',
// //             onPressed: isLoading ? null : _pickAndSaveStudentLocation,
// //             icon: const Icon(Icons.edit_location_alt_outlined),
// //           ),
// //           IconButton(
// //             tooltip: 'Refresh',
// //             onPressed:
// //                 isLoading ? null : () => fetchTutors(syncProfileLocation: true),
// //             icon: const Icon(Icons.refresh),
// //           ),
// //         ],
// //       ),
// //       body: Column(
// //         children: [
// //           // SEARCH AND SORTING
// //           Container(
// //             color: Colors.white,
// //             padding: const EdgeInsets.fromLTRB(16, 10, 16, 15),
// //             child: Column(
// //               children: [
// //                 TextField(
// //                   controller: searchController,
// //                   decoration: InputDecoration(
// //                     hintText: 'Search tutor by name or institute...',
// //                     prefixIcon: const Icon(
// //                       Icons.search,
// //                       color: primaryColor,
// //                     ),
// //                     filled: true,
// //                     fillColor: backgroundColor,
// //                     border: OutlineInputBorder(
// //                       borderRadius: BorderRadius.circular(13),
// //                       borderSide: BorderSide.none,
// //                     ),
// //                     contentPadding: const EdgeInsets.symmetric(
// //                       vertical: 13,
// //                     ),
// //                   ),
// //                 ),
// //                 const SizedBox(height: 10),
// //                 Row(children: [OutlinedButton.icon(onPressed: _showAdvancedFilters, icon: const Icon(Icons.tune), label: const Text('Advanced filters')), const SizedBox(width: 12), Expanded(child: Text('${filteredTutors.length} matching tutors', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600))) ]),
// //                 const SizedBox(height: 11),
// //                 Row(
// //                   children: [
// //                     const Icon(
// //                       Icons.sort,
// //                       color: primaryColor,
// //                       size: 20,
// //                     ),
// //                     const SizedBox(width: 8),
// //                     const Text(
// //                       'Sort by',
// //                       style: TextStyle(
// //                         fontWeight: FontWeight.w600,
// //                         fontSize: 13,
// //                       ),
// //                     ),
// //                     const SizedBox(width: 12),
// //                     Expanded(
// //                       child: DropdownButtonFormField<String>(
// //                         value: sortBy,
// //                         isExpanded: true,
// //                         decoration: InputDecoration(
// //                           contentPadding:
// //                               const EdgeInsets.symmetric(
// //                             horizontal: 12,
// //                             vertical: 5,
// //                           ),
// //                           filled: true,
// //                           fillColor: backgroundColor,
// //                           border: OutlineInputBorder(
// //                             borderRadius: BorderRadius.circular(10),
// //                             borderSide: BorderSide.none,
// //                           ),
// //                         ),
// //                         items: const [
// //                           DropdownMenuItem(
// //                             value: 'feedback',
// //                             child: Text('Feedback'),
// //                           ),
// //                           DropdownMenuItem(
// //                             value: 'institute',
// //                             child: Text('Institute'),
// //                           ),
// //                           DropdownMenuItem(
// //                             value: 'grade',
// //                             child: Text('Grade'),
// //                           ),
// //                           DropdownMenuItem(
// //                             value: 'fee',
// //                             child: Text('Lowest Fee'),
// //                           ),
// //                         ],
// //                         onChanged: isLoading ? null : _changeSort,
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ],
// //             ),
// //           ),

// //           // SELECTED TUTORS SUMMARY
// //           if (selectedSlots.isNotEmpty)
// //             Container(
// //               width: double.infinity,
// //               margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
// //               padding: const EdgeInsets.all(13),
// //               decoration: BoxDecoration(
// //                 color: Colors.teal.shade50,
// //                 borderRadius: BorderRadius.circular(13),
// //                 border: Border.all(color: Colors.teal.shade100),
// //               ),
// //               child: Column(
// //                 crossAxisAlignment: CrossAxisAlignment.start,
// //                 children: [
// //                   Row(
// //                     children: [
// //                       const Icon(
// //                         Icons.event_available,
// //                         color: primaryColor,
// //                       ),
// //                       const SizedBox(width: 10),
// //                       Expanded(
// //                         child: Text(
// //                           '${selectedSlots.length} tutor(s) selected',
// //                           style: const TextStyle(
// //                             fontWeight: FontWeight.bold,
// //                             color: darkPrimaryColor,
// //                             fontSize: 12,
// //                           ),
// //                         ),
// //                       ),
// //                       TextButton(
// //                         onPressed: _clearSelection,
// //                         child: const Text(
// //                           'Clear',
// //                           style: TextStyle(color: primaryColor),
// //                         ),
// //                       ),
// //                     ],
// //                   ),
// //                   ...selectedSlots.entries
// //                       .toList()
// //                       .asMap()
// //                       .entries
// //                       .map((item) {
// //                     final position = item.key + 1;
// //                     final tutorId = item.value.key;
// //                     final slots = item.value.value;

// //                     final String slotsText = slots
// //                         .map(
// //                           (slot) =>
// //                               '${slot['day']} ${slot['time']}',
// //                         )
// //                         .join(', ');

// //                     return Padding(
// //                       padding: const EdgeInsets.only(top: 4),
// //                       child: Row(
// //                         children: [
// //                           Expanded(
// //                             child: Text(
// //                               '#$position  ${_getTutorNameById(tutorId)} | '
// //                               '$slotsText',
// //                               style: const TextStyle(
// //                                 fontSize: 11,
// //                                 color: darkPrimaryColor,
// //                               ),
// //                             ),
// //                           ),
// //                           InkWell(
// //                             onTap: () => _removeTutor(tutorId),
// //                             child: const Icon(
// //                               Icons.close,
// //                               size: 16,
// //                               color: Colors.black45,
// //                             ),
// //                           ),
// //                         ],
// //                       ),
// //                     );
// //                   }),
// //                 ],
// //               ),
// //             ),

// //           // INSTRUCTIONS
// //           Padding(
// //             padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
// //             child: Row(
// //               children: [
// //                 const Icon(
// //                   Icons.info_outline,
// //                   size: 17,
// //                   color: Colors.grey,
// //                 ),
// //                 const SizedBox(width: 7),
// //                 const Expanded(
// //                   child: Text(
// //                     'Select a time slot on each tutor you want. '
// //                     'You can choose multiple tutors, each with their own day and time. '
// //                     'The first selected tutor gets your request first.',
// //                     style: TextStyle(
// //                       color: Colors.black54,
// //                       fontSize: 11,
// //                       height: 1.4,
// //                     ),
// //                   ),
// //                 ),
// //               ],
// //             ),
// //           ),

// //           // TUTOR LIST
// //           Expanded(
// //             child: isLoading
// //                 ? const Center(
// //                     child: CircularProgressIndicator(
// //                       color: primaryColor,
// //                     ),
// //                   )
// //                 : filteredTutors.isEmpty
// //                     ? _buildEmptyView()
// //                     : RefreshIndicator(
// //                         color: primaryColor,
// //                         onRefresh: () =>
// //                             fetchTutors(syncProfileLocation: true),
// //                         child: ListView.builder(
// //                           padding: const EdgeInsets.fromLTRB(
// //                             16,
// //                             8,
// //                             16,
// //                             20,
// //                           ),
// //                           itemCount: filteredTutors.length,
// //                           itemBuilder: (context, index) {
// //                             return _buildTutorCard(
// //                               filteredTutors[index],
// //                             );
// //                           },
// //                         ),
// //                       ),
// //           ),
// //         ],
// //       ),

// //       // BOTTOM REQUEST BUTTON
// //       bottomNavigationBar: selectedSlots.isNotEmpty
// //           ? SafeArea(
// //               child: Container(
// //                 padding: const EdgeInsets.all(14),
// //                 decoration: BoxDecoration(
// //                   color: Colors.white,
// //                   boxShadow: [
// //                     BoxShadow(
// //                       color: Colors.black.withOpacity(0.06),
// //                       blurRadius: 12,
// //                       offset: const Offset(0, -3),
// //                     ),
// //                   ],
// //                 ),
// //                 child: ElevatedButton.icon(
// //                   onPressed:
// //                       isSubmitting ? null : _showBookingDialog,
// //                   icon: const Icon(Icons.send_rounded),
// //                   label: Text(
// //                     'Continue with ${selectedSlots.length} Tutor(s)',
// //                   ),
// //                   style: _primaryButtonStyle(),
// //                 ),
// //               ),
// //             )
// //           : null,
// //     );
// //   }

// //   // ============================================================
// //   // EMPTY / ERROR VIEW
// //   // ============================================================

// //   Widget _buildEmptyView() {
// //     final hasError = errorMessage.isNotEmpty;

// //     return Center(
// //       child: SingleChildScrollView(
// //         padding: const EdgeInsets.all(25),
// //         child: Column(
// //           mainAxisSize: MainAxisSize.min,
// //           mainAxisAlignment: MainAxisAlignment.center,
// //           children: [
// //             Container(
// //               height: 90,
// //               width: 90,
// //               decoration: BoxDecoration(
// //                 color: Colors.grey.shade100,
// //                 shape: BoxShape.circle,
// //               ),
// //               child: Icon(
// //                 hasError
// //                     ? Icons.location_off_outlined
// //                     : Icons.person_search_outlined,
// //                 size: 43,
// //                 color: Colors.grey.shade400,
// //               ),
// //             ),
// //             const SizedBox(height: 17),
// //             Text(
// //               hasError ? 'Unable to Load Tutors' : 'No Tutors Found',
// //               style: const TextStyle(
// //                 fontSize: 17,
// //                 fontWeight: FontWeight.bold,
// //                 color: textColor,
// //               ),
// //             ),
// //             const SizedBox(height: 8),
// //             Text(
// //               hasError
// //                   ? errorMessage
// //                   : 'No tutors are currently available for this course.',
// //               textAlign: TextAlign.center,
// //               style: const TextStyle(
// //                 color: Colors.black54,
// //                 fontSize: 13,
// //                 height: 1.5,
// //               ),
// //             ),
// //             const SizedBox(height: 20),
// //             Wrap(
// //               spacing: 10,
// //               runSpacing: 10,
// //               alignment: WrapAlignment.center,
// //               children: [
// //                 ElevatedButton.icon(
// //                   onPressed: () => fetchTutors(syncProfileLocation: true),
// //                   icon: const Icon(Icons.refresh),
// //                   label: const Text('Try Again'),
// //                   style: ElevatedButton.styleFrom(
// //                     backgroundColor: primaryColor,
// //                     foregroundColor: Colors.white,
// //                     padding: const EdgeInsets.symmetric(
// //                       horizontal: 22,
// //                       vertical: 12,
// //                     ),
// //                     shape: RoundedRectangleBorder(
// //                       borderRadius: BorderRadius.circular(11),
// //                     ),
// //                   ),
// //                 ),
// //                 if (hasError &&
// //                     errorMessage.toLowerCase().contains('location'))
// //                   OutlinedButton.icon(
// //                     onPressed: _pickAndSaveStudentLocation,
// //                     icon: const Icon(Icons.edit_location_alt_outlined),
// //                     label: const Text('Set Location'),
// //                     style: OutlinedButton.styleFrom(
// //                       foregroundColor: primaryColor,
// //                       side: const BorderSide(color: primaryColor),
// //                       padding: const EdgeInsets.symmetric(
// //                         horizontal: 20,
// //                         vertical: 12,
// //                       ),
// //                       shape: RoundedRectangleBorder(
// //                         borderRadius: BorderRadius.circular(11),
// //                       ),
// //                     ),
// //                   ),
// //               ],
// //             ),
// //           ],
// //         ),
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // TUTOR CARD
// //   // ============================================================

// //   Widget _buildTutorCard(dynamic tutor) {
// //     if (tutor is! Map) {
// //       return const SizedBox.shrink();
// //     }

// //     final tutorId = _getTutorId(tutor);
// //     final tutorName = _getTutorName(tutor);

// //     final initials = tutorName
// //         .trim()
// //         .split(RegExp(r'\s+'))
// //         .where((word) => word.isNotEmpty)
// //         .map((word) => word[0])
// //         .take(2)
// //         .join()
// //         .toUpperCase();

// //     final rating = _getRating(tutor);
// //     final reviews = _getReviewCount(tutor);
// //     final locationAvailable = _isTutorLocationAvailable(tutor);
// //     final distanceKm = _getDistanceKm(tutor);
// //     final travelTimeMinutes = _getTravelTimeMinutes(tutor);
// //     final travelStatus = _getTravelStatus(tutor);
// //     final travelMessage = _getTravelMessage(tutor);

// //     final grade = _getGrade(tutor);
// //     final institute = _getInstitute(tutor);
// //     final price = _getHourlyPrice(tutor);
// //     final location = _getLocation(tutor);

// //     final slots = _getSlots(tutor);

// //     final isSelected =
// //         tutorId != null && selectedSlots.containsKey(tutorId);

// //     final selectedSlotsOfTutor =
// //         isSelected ? selectedSlots[tutorId] : null;

// //     final teachers = _getPreviousTeachers(tutor);
// //     final languages = _getProgrammingLanguages(tutor);
// //     final labCompleted = _getLabCompleted(tutor);

// //     // NOTE: no "tutorId!" and no "tutorId == null" here —
// //     // the analyzer promotes tutorId through the isSelected
// //     // boolean, so both would be flagged. indexWhere()
// //     // compares safely under every analyzer version and
// //     // keeps the badge null unless the tutor is selected.
// //     final selectionNumber = isSelected
// //         ? selectedSlots.keys.toList().indexWhere((id) => id == tutorId) + 1
// //         : null;

// //     return Container(
// //       margin: const EdgeInsets.only(bottom: 16),
// //       padding: const EdgeInsets.all(16),
// //       decoration: BoxDecoration(
// //         color: Colors.white,
// //         borderRadius: BorderRadius.circular(18),
// //         border: Border.all(
// //           color: isSelected
// //               ? primaryColor
// //               : Colors.grey.shade200,
// //           width: isSelected ? 1.6 : 1,
// //         ),
// //         boxShadow: [
// //           BoxShadow(
// //             color: Colors.black.withOpacity(0.035),
// //             blurRadius: 12,
// //             offset: const Offset(0, 4),
// //           ),
// //         ],
// //       ),
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           // TUTOR HEADER
// //           Row(
// //             children: [
// //               Container(
// //                 height: 52,
// //                 width: 52,
// //                 decoration: BoxDecoration(
// //                   color: Colors.teal.shade50,
// //                   borderRadius: BorderRadius.circular(14),
// //                 ),
// //                 child: Center(
// //                   child: Text(
// //                     initials.isEmpty ? 'T' : initials,
// //                     style: const TextStyle(
// //                       fontSize: 18,
// //                       fontWeight: FontWeight.bold,
// //                       color: primaryColor,
// //                     ),
// //                   ),
// //                 ),
// //               ),
// //               const SizedBox(width: 11),
// //               Expanded(
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Text(
// //                       tutorName,
// //                       maxLines: 1,
// //                       overflow: TextOverflow.ellipsis,
// //                       style: const TextStyle(
// //                         fontSize: 16,
// //                         fontWeight: FontWeight.bold,
// //                         color: textColor,
// //                       ),
// //                     ),
// //                     const SizedBox(height: 5),
// //                     Row(
// //                       children: [
// //                         const Icon(
// //                           Icons.star_rounded,
// //                           color: Colors.amber,
// //                           size: 17,
// //                         ),
// //                         const SizedBox(width: 4),
// //                         Text(
// //                           '${rating.toStringAsFixed(1)} ($reviews reviews)',
// //                           style: const TextStyle(
// //                             fontSize: 11,
// //                             color: Colors.black54,
// //                             fontWeight: FontWeight.w600,
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //               if (selectionNumber != null)
// //                 Container(
// //                   padding: const EdgeInsets.symmetric(
// //                     horizontal: 9,
// //                     vertical: 6,
// //                   ),
// //                   decoration: BoxDecoration(
// //                     color: primaryColor,
// //                     borderRadius: BorderRadius.circular(9),
// //                   ),
// //                   child: Text(
// //                     '#$selectionNumber',
// //                     style: const TextStyle(
// //                       color: Colors.white,
// //                       fontSize: 12,
// //                       fontWeight: FontWeight.bold,
// //                     ),
// //                   ),
// //                 ),
// //             ],
// //           ),

// //           if (isSelected &&
// //               selectedSlotsOfTutor != null &&
// //               selectedSlotsOfTutor.isNotEmpty) ...[
// //             const SizedBox(height: 10),
// //             _statusLabel(
// //               'Selected: '
// //               '${selectedSlotsOfTutor.map((slot) => '${slot['day']} ${slot['time']}').join(', ')}'
// //               ' — queue position $selectionNumber',
// //               Icons.check_circle,
// //               Colors.green,
// //             ),
// //           ],

// //           const SizedBox(height: 15),

// //           // LOCATION & TRAVEL TIME
// //           Row(
// //             children: [
// //               const Icon(
// //                 Icons.location_on_outlined,
// //                 size: 17,
// //                 color: primaryColor,
// //               ),
// //               const SizedBox(width: 6),
// //               Expanded(
// //                 child: Text(
// //                   locationAvailable ? location : 'Tutor location unavailable',
// //                   maxLines: 2,
// //                   overflow: TextOverflow.ellipsis,
// //                   style: const TextStyle(
// //                     fontSize: 12,
// //                     color: Colors.black54,
// //                   ),
// //                 ),
// //               ),
// //               if (travelStatus == 'ok' &&
// //                   distanceKm != null &&
// //                   travelTimeMinutes != null) ...[
// //                 const Icon(
// //                   Icons.directions_car_outlined,
// //                   size: 15,
// //                   color: primaryColor,
// //                 ),
// //                 const SizedBox(width: 4),
// //                 const Text(
// //                   'Driving',
// //                   style: TextStyle(
// //                     fontSize: 11,
// //                     color: primaryColor,
// //                     fontWeight: FontWeight.w600,
// //                   ),
// //                 ),
// //               ],
// //             ],
// //           ),

// //           const SizedBox(height: 8),

// //           if (travelStatus == 'ok' &&
// //               distanceKm != null &&
// //               travelTimeMinutes != null)
// //             _statusLabel(
// //               _formatTravelSummary(distanceKm, travelTimeMinutes),
// //               Icons.directions_car_outlined,
// //               primaryColor,
// //             )
// //           else if (!locationAvailable ||
// //               travelStatus == 'location_unavailable')
// //             _statusLabel(
// //               travelMessage.isNotEmpty
// //                   ? travelMessage
// //                   : 'Tutor location is unavailable.',
// //               Icons.location_off_outlined,
// //               Colors.orange.shade800,
// //             )
// //           else if (travelStatus == 'route_unavailable')
// //             _statusLabel(
// //               travelMessage.isNotEmpty
// //                   ? travelMessage
// //                   : 'No drivable road route available.',
// //               Icons.alt_route_outlined,
// //               Colors.orange.shade800,
// //             )
// //           else
// //             _statusLabel(
// //               travelMessage.isNotEmpty
// //                   ? travelMessage
// //                   : 'Unable to calculate road travel time right now.',
// //               Icons.warning_amber_rounded,
// //               Colors.red.shade700,
// //             ),

// //           const SizedBox(height: 14),

// //           _buildDetailRow(
// //             Icons.school_outlined,
// //             'Grade',
// //             grade,
// //           ),

// //           _buildDetailRow(
// //             Icons.account_balance_outlined,
// //             'Institute',
// //             institute,
// //           ),

// //           _buildDetailRow(
// //             Icons.payments_outlined,
// //             'Hourly Fee',
// //             price,
// //             valueColor: primaryColor,
// //           ),

// //           const SizedBox(height: 15),

// //           // PREVIOUS TEACHERS
// //           _buildSectionHeading(
// //             Icons.person_search_outlined,
// //             'Previously Studied Under',
// //           ),

// //           const SizedBox(height: 9),

// //           if (teachers.isEmpty)
// //             _emptyDetail(
// //               'No previous teacher information provided.',
// //             )
// //           else
// //             ...teachers.map((teacher) {
// //               if (teacher is! Map) {
// //                 return const SizedBox.shrink();
// //               }

// //               final name = _displayValue(
// //                 teacher['teacher_name'],
// //                 'Unknown Teacher',
// //               );

// //               final teacherInstitute = _displayValue(
// //                 teacher['institute'],
// //               );

// //               final year = _displayValue(
// //                 teacher['study_year'],
// //               );

// //               final description = _displayValue(
// //                 teacher['description'],
// //                 '',
// //               );

// //               return Container(
// //                 width: double.infinity,
// //                 margin: const EdgeInsets.only(bottom: 7),
// //                 padding: const EdgeInsets.all(11),
// //                 decoration: BoxDecoration(
// //                   color: Colors.grey.shade50,
// //                   borderRadius: BorderRadius.circular(10),
// //                 ),
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Text(
// //                       name,
// //                       style: const TextStyle(
// //                         fontSize: 13,
// //                         fontWeight: FontWeight.bold,
// //                       ),
// //                     ),
// //                     const SizedBox(height: 4),
// //                     Text(
// //                       'Institute: $teacherInstitute',
// //                       style: const TextStyle(
// //                         fontSize: 11,
// //                         color: Colors.black54,
// //                       ),
// //                     ),
// //                     if (year != 'Not provided')
// //                       Text(
// //                         'Study year: $year',
// //                         style: const TextStyle(
// //                           fontSize: 11,
// //                           color: Colors.black54,
// //                         ),
// //                       ),
// //                     if (description.isNotEmpty)
// //                       Text(
// //                         'Details: $description',
// //                         style: const TextStyle(
// //                           fontSize: 11,
// //                           color: Colors.black54,
// //                         ),
// //                       ),
// //                   ],
// //                 ),
// //               );
// //             }),

// //           const SizedBox(height: 12),

// //           // LAB STATUS
// //           _buildSectionHeading(
// //             Icons.science_outlined,
// //             'Course Lab',
// //           ),

// //           const SizedBox(height: 8),

// //           _statusLabel(
// //             labCompleted
// //                 ? 'Lab Completed'
// //                 : 'Lab Not Completed / Not Confirmed',
// //             labCompleted
// //                 ? Icons.check_circle
// //                 : Icons.info_outline,
// //             labCompleted ? Colors.green : Colors.orange,
// //           ),

// //           const SizedBox(height: 15),

// //           // PROGRAMMING LANGUAGES
// //           _buildSectionHeading(
// //             Icons.code,
// //             'Programming Languages',
// //           ),

// //           const SizedBox(height: 8),

// //           if (languages.isEmpty)
// //             _emptyDetail(
// //               'No programming languages provided for this course.',
// //             )
// //           else
// //             Wrap(
// //               spacing: 7,
// //               runSpacing: 7,
// //               children: languages.map((language) {
// //                 final name = language is Map
// //                     ? _displayValue(
// //                         language['language_name'],
// //                         'Unknown',
// //                       )
// //                     : language.toString();

// //                 return Container(
// //                   padding: const EdgeInsets.symmetric(
// //                     horizontal: 11,
// //                     vertical: 7,
// //                   ),
// //                   decoration: BoxDecoration(
// //                     color: Colors.deepPurple.shade50,
// //                     borderRadius: BorderRadius.circular(20),
// //                   ),
// //                   child: Text(
// //                     name,
// //                     style: TextStyle(
// //                       color: Colors.deepPurple.shade700,
// //                       fontSize: 12,
// //                       fontWeight: FontWeight.w600,
// //                     ),
// //                   ),
// //                 );
// //               }).toList(),
// //             ),

// //           const SizedBox(height: 17),

// //           // AVAILABLE SLOTS
// //           _buildSectionHeading(
// //             Icons.schedule,
// //             'Available Time Slots',
// //           ),

// //           const SizedBox(height: 10),

// //           if (slots.isEmpty)
// //             _emptyDetail('No available time slots.')
// //           else
// //             ...slots.map((slot) {
// //               return _buildAvailableSlot(
// //                 tutorId: tutorId,
// //                 day: slot['day'].toString(),
// //                 time: slot['time'].toString(),
// //               );
// //             }),
// //         ],
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // SECTION HEADING
// //   // ============================================================

// //   Widget _buildSectionHeading(
// //     IconData icon,
// //     String title,
// //   ) {
// //     return Row(
// //       children: [
// //         Icon(
// //           icon,
// //           color: primaryColor,
// //           size: 18,
// //         ),
// //         const SizedBox(width: 7),
// //         Text(
// //           title,
// //           style: const TextStyle(
// //             fontWeight: FontWeight.bold,
// //             fontSize: 13,
// //             color: textColor,
// //           ),
// //         ),
// //       ],
// //     );
// //   }

// //   // ============================================================
// //   // DETAIL ROW
// //   // ============================================================

// //   Widget _buildDetailRow(
// //     IconData icon,
// //     String title,
// //     String value, {
// //     Color? valueColor,
// //   }) {
// //     return Container(
// //       margin: const EdgeInsets.only(bottom: 7),
// //       padding: const EdgeInsets.symmetric(
// //         horizontal: 11,
// //         vertical: 10,
// //       ),
// //       decoration: BoxDecoration(
// //         color: Colors.grey.shade50,
// //         borderRadius: BorderRadius.circular(10),
// //       ),
// //       child: Row(
// //         children: [
// //           Icon(
// //             icon,
// //             size: 18,
// //             color: primaryColor,
// //           ),
// //           const SizedBox(width: 9),
// //           SizedBox(
// //             width: 75,
// //             child: Text(
// //               title,
// //               style: const TextStyle(
// //                 fontSize: 12,
// //                 color: Colors.black54,
// //               ),
// //             ),
// //           ),
// //           const SizedBox(width: 6),
// //           Expanded(
// //             child: Text(
// //               value,
// //               textAlign: TextAlign.end,
// //               style: TextStyle(
// //                 fontSize: 12,
// //                 fontWeight: FontWeight.bold,
// //                 color: valueColor ?? textColor,
// //               ),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // STATUS LABEL
// //   // ============================================================

// //   Widget _statusLabel(
// //     String title,
// //     IconData icon,
// //     Color color,
// //   ) {
// //     return Container(
// //       padding: const EdgeInsets.symmetric(
// //         horizontal: 10,
// //         vertical: 7,
// //       ),
// //       decoration: BoxDecoration(
// //         color: color.withOpacity(0.09),
// //         borderRadius: BorderRadius.circular(8),
// //       ),
// //       child: Row(
// //         mainAxisSize: MainAxisSize.min,
// //         children: [
// //           Icon(icon, size: 15, color: color),
// //           const SizedBox(width: 6),
// //           Flexible(
// //             child: Text(
// //               title,
// //               style: TextStyle(
// //                 fontSize: 11,
// //                 color: color,
// //                 fontWeight: FontWeight.w600,
// //               ),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // EMPTY DETAIL
// //   // ============================================================

// //   Widget _emptyDetail(String message) {
// //     return Container(
// //       width: double.infinity,
// //       padding: const EdgeInsets.all(10),
// //       decoration: BoxDecoration(
// //         color: Colors.grey.shade50,
// //         borderRadius: BorderRadius.circular(9),
// //       ),
// //       child: Text(
// //         message,
// //         style: const TextStyle(
// //           fontSize: 11,
// //           color: Colors.grey,
// //         ),
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // AVAILABLE SLOT (PER TUTOR)
// //   // ============================================================

// //   Widget _buildAvailableSlot({
// //     required int? tutorId,
// //     required String day,
// //     required String time,
// //   }) {
// //     final isSelected = tutorId != null &&
// //         _isSlotSelected(tutorId, day, time);

// //     return Container(
// //       margin: const EdgeInsets.only(bottom: 8),
// //       padding: const EdgeInsets.symmetric(
// //         horizontal: 10,
// //         vertical: 9,
// //       ),
// //       decoration: BoxDecoration(
// //         color: isSelected
// //             ? Colors.teal.shade50
// //             : Colors.grey.shade50,
// //         borderRadius: BorderRadius.circular(11),
// //         border: Border.all(
// //           color: isSelected
// //               ? primaryColor
// //               : Colors.grey.shade200,
// //         ),
// //       ),
// //       child: Row(
// //         children: [
// //           const Icon(
// //             Icons.calendar_today_outlined,
// //             size: 15,
// //             color: primaryColor,
// //           ),
// //           const SizedBox(width: 7),
// //           Expanded(
// //             flex: 3,
// //             child: Text(
// //               day,
// //               style: const TextStyle(
// //                 fontSize: 12,
// //                 fontWeight: FontWeight.w600,
// //               ),
// //             ),
// //           ),
// //           const Icon(
// //             Icons.access_time,
// //             size: 15,
// //             color: primaryColor,
// //           ),
// //           const SizedBox(width: 6),
// //           Expanded(
// //             flex: 4,
// //             child: Text(
// //               time,
// //               style: const TextStyle(
// //                 fontSize: 11,
// //                 fontWeight: FontWeight.w600,
// //               ),
// //             ),
// //           ),
// //           const SizedBox(width: 5),
// //           SizedBox(
// //             height: 34,
// //             child: ElevatedButton(
// //               onPressed: tutorId == null
// //                   ? null
// //                   : () => _toggleSlot(tutorId, day, time),
// //               style: ElevatedButton.styleFrom(
// //                 backgroundColor: isSelected
// //                     ? darkPrimaryColor
// //                     : primaryColor,
// //                 foregroundColor: Colors.white,
// //                 elevation: 0,
// //                 padding: const EdgeInsets.symmetric(
// //                   horizontal: 11,
// //                 ),
// //                 shape: RoundedRectangleBorder(
// //                   borderRadius: BorderRadius.circular(8),
// //                 ),
// //               ),
// //               child: Text(
// //                 isSelected ? 'Selected' : 'Select',
// //                 style: const TextStyle(fontSize: 10),
// //               ),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }
// // }



































// // // import 'dart:convert';
// // // import 'package:flutter/material.dart';
// // // import 'package:house_of_tutor/services/api_client.dart';
// // // import 'package:house_of_tutor/services/auth_store.dart';

// // // class StudentFindTutor extends StatefulWidget {
// // //   final int courseId;
// // //   final String courseName;
// // //   final double? userLat;
// // //   final double? userLng;
// // //   final int? recommendedTutorId;

// // //   const StudentFindTutor({
// // //     super.key,
// // //     required this.courseId,
// // //     required this.courseName,
// // //     this.userLat,
// // //     this.userLng,
// // //     this.recommendedTutorId,
// // //   });

// // //   @override
// // //   State<StudentFindTutor> createState() => _StudentFindTutorState();
// // // }

// // // class _StudentFindTutorState extends State<StudentFindTutor> {
// // //   // ============================================================
// // //   // COLORS
// // //   // ============================================================

// // //   static const Color primaryColor = Color(0xFF1E8E7E);
// // //   static const Color darkPrimaryColor = Color(0xFF176B60);
// // //   static const Color backgroundColor = Color(0xFFF4F6F8);
// // //   static const Color textColor = Color(0xFF263238);

// // //   // ============================================================
// // //   // STATE
// // //   // ============================================================

// // //   bool isLoading = true;
// // //   bool isSubmitting = false;

// // //   List<dynamic> tutorsList = [];
// // //   List<dynamic> filteredTutors = [];

// // //   String errorMessage = '';
// // //   String sortBy = 'feedback';
// // //   // Advanced tutor filters (values are applied together with name search).
// // //   double? minRating, minFee, maxFee;
// // //   int? minExperience;
// // //   String qualificationFilter = '';
// // //   bool labOnly = false;
// // //   double? maxDistance;
// // //   final maxDistanceController = TextEditingController();
// // //   final minRatingController = TextEditingController();
// // //   final minFeeController = TextEditingController();
// // //   final maxFeeController = TextEditingController();
// // //   final experienceController = TextEditingController();
// // //   final qualificationController = TextEditingController();

// // //   final TextEditingController searchController =
// // //       TextEditingController();

// // //   final TextEditingController learningDurationController =
// // //       TextEditingController();

// // //   // Each tutor has its OWN selected weekly slots.
// // //   // Key = tutorId, Value = list of {'day': ..., 'time': ...}
// // //   // The enrolled course plan decides how many slots per week
// // //   // each tutor needs (Normal = 1, Fast Track 8w/2 = 2, Fast
// // //   // Track 4w/4 = 4). The backend rejects the request when a
// // //   // tutor does not have exactly that many slots.
// // //   // Map literal is a LinkedHashMap, so selection order
// // //   // (queue order) is preserved.
// // //   final Map<int, List<Map<String, String>>> selectedSlots =
// // //       <int, List<Map<String, String>>>{};

// // //   // Filled from the search response wrapper (plan_type /
// // //   // required_slots_per_week) so the dialog and the pre-submit
// // //   // check can enforce the enrolled plan. The backend takes
// // //   // the plan from the student's enrollment, NOT from the
// // //   // request body, so there is no plan selector anymore.
// // //   String enrolledPlanType = '';
// // //   int requiredSlotsPerWeek = 0;

// // //   String learningMode = 'FullTime';
// // //   String learningDurationUnit = 'Days';

// // //   DateTime startDate = DateTime.now();

// // //   @override
// // //   void initState() {
// // //     super.initState();
// // //     searchController.addListener(_filterTutors);
// // //     fetchTutors();
// // //   }

// // //   @override
// // //   void dispose() {
// // //     searchController.dispose();
// // //     learningDurationController.dispose();
// // //     minRatingController.dispose();
// // //     minFeeController.dispose();
// // //     maxFeeController.dispose();
// // //     experienceController.dispose();
// // //     qualificationController.dispose();
// // //     maxDistanceController.dispose();
// // //     super.dispose();
// // //   }

// // //   // ============================================================
// // //   // LOCATION
// // //   // ============================================================

// // //   bool _isValidLatitude(double value) =>
// // //       value >= -90 && value <= 90;

// // //   bool _isValidLongitude(double value) =>
// // //       value >= -180 && value <= 180;

// // //   Future<Map<String, double>?> _getUserLocation() async {
// // //     if (widget.userLat != null &&
// // //         widget.userLng != null &&
// // //         _isValidLatitude(widget.userLat!) &&
// // //         _isValidLongitude(widget.userLng!)) {
// // //       return {
// // //         'latitude': widget.userLat!,
// // //         'longitude': widget.userLng!,
// // //       };
// // //     }

// // //     await AuthStore.instance.hydrate();

// // //     final lat = AuthStore.instance.lastLat;
// // //     final lng = AuthStore.instance.lastLng;

// // //     if (lat == null || lng == null) return null;

// // //     if (!_isValidLatitude(lat) || !_isValidLongitude(lng)) {
// // //       return null;
// // //     }

// // //     return {
// // //       'latitude': lat,
// // //       'longitude': lng,
// // //     };
// // //   }

// // //   // ============================================================
// // //   // GENERAL HELPERS
// // //   // ============================================================

// // //   String _displayValue(
// // //     dynamic value, [
// // //     String fallback = 'Not provided',
// // //   ]) {
// // //     if (value == null) return fallback;

// // //     final result = value.toString().trim();

// // //     if (result.isEmpty || result.toLowerCase() == 'null') {
// // //       return fallback;
// // //     }

// // //     return result;
// // //   }

// // //   dynamic _firstValue(Map item, List<String> keys) {
// // //     for (final key in keys) {
// // //       final value = item[key];

// // //       if (value != null &&
// // //           value.toString().trim().isNotEmpty) {
// // //         return value;
// // //       }
// // //     }

// // //     return null;
// // //   }

// // //   double _toDouble(dynamic value) {
// // //     if (value is num) return value.toDouble();
// // //     return double.tryParse(value?.toString().trim() ?? '') ?? 0;
// // //   }

// // //   int _toInt(dynamic value) {
// // //     if (value is num) return value.toInt();
// // //     return int.tryParse(value?.toString().trim() ?? '') ?? 0;
// // //   }

// // //   int? _toIntNullable(dynamic value) {
// // //     if (value is num) return value.toInt();
// // //     return int.tryParse(value?.toString().trim() ?? '');
// // //   }

// // //   bool _toBool(dynamic value) {
// // //     if (value == true) return true;
// // //     if (value == false || value == null) return false;

// // //     return value.toString().toLowerCase() == 'true' ||
// // //         value.toString() == '1';
// // //   }

// // //   String _formatDate(DateTime date) {
// // //     final year = date.year.toString().padLeft(4, '0');
// // //     final month = date.month.toString().padLeft(2, '0');
// // //     final day = date.day.toString().padLeft(2, '0');

// // //     return '$year-$month-$day';
// // //   }

// // //   String _formatDisplayDate(DateTime date) {
// // //     return '${date.day.toString().padLeft(2, '0')}/'
// // //         '${date.month.toString().padLeft(2, '0')}/'
// // //         '${date.year}';
// // //   }

// // //   String _extractErrorMessage(dynamic data, String fallback) {
// // //     if (data is Map) {
// // //       final message = data['message'] ?? data['error'];

// // //       if (message != null &&
// // //           message.toString().trim().isNotEmpty) {
// // //         return message.toString();
// // //       }
// // //     }

// // //     return fallback;
// // //   }

// // //   // ============================================================
// // //   // TUTOR INFORMATION
// // //   // ============================================================

// // //   int? _getTutorId(dynamic tutor) {
// // //     if (tutor is! Map) return null;

// // //     return _toIntNullable(
// // //       _firstValue(tutor, [
// // //         'tutor_id',
// // //         'tutorId',
// // //         'id',
// // //       ]),
// // //     );
// // //   }

// // //   String _getTutorName(dynamic tutor) {
// // //     if (tutor is! Map) return 'Tutor';

// // //     return _displayValue(
// // //       _firstValue(tutor, [
// // //         'tutor_name',
// // //         'tutorName',
// // //         'name',
// // //         'full_name',
// // //         'fullName',
// // //       ]),
// // //       'Tutor',
// // //     );
// // //   }

// // //   String _getTutorNameById(int tutorId) {
// // //     for (final tutor in tutorsList) {
// // //       if (_getTutorId(tutor) == tutorId) {
// // //         return _getTutorName(tutor);
// // //       }
// // //     }
// // //     return 'Tutor #$tutorId';
// // //   }

// // //   String _getInstitute(dynamic tutor) {
// // //     if (tutor is! Map) return 'Not provided';

// // //     return _displayValue(
// // //       _firstValue(tutor, ['institute', 'Institute']),
// // //     );
// // //   }

// // //   String _getGrade(dynamic tutor) {
// // //     if (tutor is! Map) return 'Not provided';

// // //     return _displayValue(
// // //       _firstValue(tutor, ['grade', 'Grade']),
// // //     );
// // //   }

// // //   String _getHourlyPrice(dynamic tutor) {
// // //     if (tutor is! Map) return 'Not provided';

// // //     final value = _firstValue(tutor, [
// // //       'hourly_rate',
// // //       'hourlyRate',
// // //     ]);

// // //     if (value == null) return 'Not provided';

// // //     final amount = double.tryParse(value.toString());

// // //     if (amount == null) return 'Not provided';

// // //     final formatted = amount == amount.roundToDouble()
// // //         ? amount.toStringAsFixed(0)
// // //         : amount.toStringAsFixed(2);

// // //     return 'Rs. $formatted / hour';
// // //   }

// // //   double _getRating(dynamic tutor) {
// // //     if (tutor is! Map) return 0;

// // //     return _toDouble(
// // //       _firstValue(tutor, [
// // //         'average_rating',
// // //         'averageRating',
// // //       ]),
// // //     );
// // //   }

// // //   int _getReviewCount(dynamic tutor) {
// // //     if (tutor is! Map) return 0;

// // //     return _toInt(
// // //       _firstValue(tutor, [
// // //         'total_reviews',
// // //         'totalReviews',
// // //       ]),
// // //     );
// // //   }

// // //   String _getLocation(dynamic tutor) {
// // //     if (tutor is! Map) return 'Location unavailable';

// // //     return _displayValue(
// // //       _firstValue(tutor, ['location', 'address']),
// // //       'Location unavailable',
// // //     );
// // //   }

// // //   double _getDistance(dynamic tutor) {
// // //     if (tutor is! Map) return 0;
// // //     return _toDouble(tutor['distance']);
// // //   }

// // //   List<dynamic> _getPreviousTeachers(dynamic tutor) {
// // //     if (tutor is! Map) return [];

// // //     final data = tutor['previous_teachers'];
// // //     return data is List ? data : [];
// // //   }

// // //   List<dynamic> _getProgrammingLanguages(dynamic tutor) {
// // //     if (tutor is! Map) return [];

// // //     final data = tutor['programming_languages'];
// // //     return data is List ? data : [];
// // //   }

// // //   bool _getLabCompleted(dynamic tutor) {
// // //     if (tutor is! Map) return false;
// // //     return _toBool(tutor['lab_completed']);
// // //   }

// // //   // ============================================================
// // //   // AVAILABLE SLOTS
// // //   // ============================================================

// // //   List<dynamic> _getSlots(dynamic tutor) {
// // //     if (tutor is! Map) return [];

// // //     final rawSlots = tutor['common_slots'];

// // //     if (rawSlots is! List) return [];

// // //     return rawSlots.where((slot) {
// // //       if (slot is! Map) return false;

// // //       final day = slot['day']?.toString().trim() ?? '';
// // //       final time = slot['time']?.toString().trim() ?? '';

// // //       // If the backend supplies is_available, respect its value.
// // //       // If the property is absent, the slot is treated as available.
// // //       final availability = slot['is_available'];

// // //       final available =
// // //           availability == null || _toBool(availability);

// // //       return available && day.isNotEmpty && time.isNotEmpty;
// // //     }).toList();
// // //   }

// // //   // ============================================================
// // //   // FETCH VISITING TUTORS
// // //   // ============================================================

// // //   Future<void> fetchTutors() async {
// // //     if (!mounted) return;

// // //     setState(() {
// // //       isLoading = true;
// // //       errorMessage = '';
// // //     });

// // //     try {
// // //       final location = await _getUserLocation();

// // //       if (location == null) {
// // //         throw Exception(
// // //           'Your location is not available. Please update your location and try again.',
// // //         );
// // //       }

// // //       final userLat = location['latitude']!;
// // //       final userLng = location['longitude']!;

// // //       final endpoint =
// // //           '/api/Student/search-by-time-location-visiting-tutor'
// // //           '?userLat=$userLat'
// // //           '&userLng=$userLng'
// // //           '&courseId=${widget.courseId}'
// // //           '&sortBy=$sortBy';

// // //       debugPrint('VISITING TUTOR SEARCH: $endpoint');

// // //       final response = await ApiClient.get(endpoint);

// // //       debugPrint('Search Status: ${response.statusCode}');
// // //       debugPrint('Search Response: ${response.body}');

// // //       final data = await ApiClient.decodeJson(response);

// // //       if (!mounted) return;

// // //       if (response.statusCode >= 200 &&
// // //           response.statusCode < 300) {
// // //         List<dynamic> tutors = [];

// // //         if (data is Map && data['tutors'] is List) {
// // //           tutors = data['tutors'];
// // //         } else if (data is List) {
// // //           tutors = data;
// // //         }

// // //         if (data is Map) {
// // //           enrolledPlanType =
// // //               data['plan_type']?.toString() ?? '';

// // //           final dynamic required =
// // //               data['required_slots_per_week'];

// // //           requiredSlotsPerWeek =
// // //               required is num ? required.toInt() : 0;
// // //         }

// // //         final recommendedId = widget.recommendedTutorId;
// // //         if (recommendedId != null) {
// // //           final index = tutors.indexWhere(
// // //             (tutor) => _getTutorId(tutor) == recommendedId,
// // //           );
// // //           if (index > 0) {
// // //             final selectedTutor = tutors.removeAt(index);
// // //             tutors.insert(0, selectedTutor);
// // //           }
// // //         }

// // //         setState(() {
// // //           tutorsList = tutors;
// // //           filteredTutors = List.from(tutors);
// // //           errorMessage = '';
// // //           isLoading = false;
// // //         });

// // //         _filterTutors();
// // //       } else {
// // //         setState(() {
// // //           tutorsList = [];
// // //           filteredTutors = [];
// // //           errorMessage = _extractErrorMessage(
// // //             data,
// // //             'No tutors available.',
// // //           );
// // //           isLoading = false;
// // //         });
// // //       }
// // //     } catch (e) {
// // //       debugPrint('StudentFindTutor Error: $e');

// // //       if (!mounted) return;

// // //       setState(() {
// // //         isLoading = false;
// // //         tutorsList = [];
// // //         filteredTutors = [];
// // //         errorMessage = e.toString().replaceFirst(
// // //               'Exception: ',
// // //               '',
// // //             );
// // //       });
// // //     }
// // //   }

// // //   // ============================================================
// // //   // SEARCH AND SORT
// // //   // ============================================================

// // //   Widget _filterInput(TextEditingController controller, String label, String hint, {bool decimal = false}) =>
// // //       SizedBox(width: 125, child: TextField(controller: controller,
// // //         keyboardType: TextInputType.numberWithOptions(decimal: decimal),
// // //         decoration: InputDecoration(labelText: label, hintText: hint, isDense: true)));

// // //   double? _parseFilterNumber(String value) {
// // //     final cleaned = value.trim().replaceAll(',', '');
// // //     return cleaned.isEmpty ? null : double.tryParse(cleaned);
// // //   }

// // //   void _applyAdvancedFilters(BuildContext sheetContext) {
// // //     final minRatingValue = _parseFilterNumber(minRatingController.text);
// // //     final minFeeValue = _parseFilterNumber(minFeeController.text);
// // //     final maxFeeValue = _parseFilterNumber(maxFeeController.text);
// // //     final maxDistanceValue = _parseFilterNumber(maxDistanceController.text);
// // //     final experienceText = experienceController.text.trim();
// // //     final experienceValue = experienceText.isEmpty ? null : int.tryParse(experienceText);
// // //     final invalidNumber = (minRatingController.text.trim().isNotEmpty && minRatingValue == null) ||
// // //         (minFeeController.text.trim().isNotEmpty && minFeeValue == null) ||
// // //         (maxFeeController.text.trim().isNotEmpty && maxFeeValue == null) ||
// // //         (maxDistanceController.text.trim().isNotEmpty && maxDistanceValue == null) ||
// // //         (experienceText.isNotEmpty && experienceValue == null);
// // //     String? error;
// // //     if (invalidNumber) error = 'Enter valid numeric values in the filters.';
// // //     if (minRatingValue != null && (minRatingValue < 0 || minRatingValue > 5)) error = 'Rating must be between 0 and 5.';
// // //     if (minFeeValue != null && maxFeeValue != null && minFeeValue > maxFeeValue) error = 'Minimum fee cannot exceed maximum fee.';
// // //     if (experienceValue != null && experienceValue < 0) error = 'Experience cannot be negative.';
// // //     if (maxDistanceValue != null && maxDistanceValue < 0) error = 'Maximum distance cannot be negative.';
// // //     if (error != null) {
// // //       ScaffoldMessenger.of(this.context).showSnackBar(SnackBar(content: Text(error)));
// // //       return;
// // //     }
// // //     setState(() {
// // //       minRating = minRatingValue;
// // //       minFee = minFeeValue;
// // //       maxFee = maxFeeValue;
// // //       minExperience = experienceValue;
// // //       maxDistance = maxDistanceValue;
// // //       qualificationFilter = qualificationController.text.trim();
// // //     });
// // //     _filterTutors();
// // //     Navigator.of(sheetContext).pop();
// // //   }

// // //   Future<void> _showAdvancedFilters() async {
// // //     await showModalBottomSheet<void>(
// // //       context: context, isScrollControlled: true, useSafeArea: true,
// // //       constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.82),
// // //       builder: (context) => Padding(
// // //         padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
// // //         child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
// // //           Row(children: [const Expanded(child: Text('Advanced filters', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),), IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))]),
// // //           Wrap(spacing: 10, runSpacing: 8, children: [
// // //             _filterInput(minRatingController, 'Min rating', '0–5', decimal: true),
// // //             _filterInput(minFeeController, 'Min fee', 'PKR', decimal: true),
// // //             _filterInput(maxFeeController, 'Max fee', 'PKR', decimal: true),
// // //             _filterInput(experienceController, 'Experience (years)', 'e.g. 3'),
// // //             _filterInput(maxDistanceController, 'Max distance', 'km', decimal: true),
// // //             SizedBox(width: (MediaQuery.sizeOf(context).width - 48).clamp(190.0, 300.0).toDouble(), child: TextField(controller: qualificationController, decoration: const InputDecoration(labelText: 'Qualification contains', isDense: true))),
// // //           ]),
// // //           StatefulBuilder(builder: (context, setSheetState) => CheckboxListTile(contentPadding: EdgeInsets.zero, title: const Text('Lab completed only'), value: labOnly, onChanged: (v) { setState(() => labOnly = v ?? false); setSheetState(() {}); })),
// // //           const SizedBox(height: 12),
// // //           Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [TextButton(onPressed: () { setState(() { minRating = minFee = maxFee = maxDistance = null; minExperience = null; qualificationFilter = ''; labOnly = false; minRatingController.clear(); minFeeController.clear(); maxFeeController.clear(); experienceController.clear(); qualificationController.clear(); maxDistanceController.clear(); }); _filterTutors(); Navigator.pop(context); }, child: const Text('Clear filters')), FilledButton(onPressed: () => _applyAdvancedFilters(context), child: const Text('Apply filters'))]),
// // //         ])),
// // //       ),
// // //     );
// // //   }

// // //   void _filterTutors() {
// // //     if (!mounted) return;

// // //     final query = searchController.text.trim().toLowerCase();

// // //     final results = tutorsList.where((tutor) {
// // //       final name = _getTutorName(tutor).toLowerCase();
// // //       final institute = _getInstitute(tutor).toLowerCase();

// // //       final searchMatch = name.contains(query) || institute.contains(query);
// // //       double number(dynamic value) => value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0;
// // //       final rating = number(tutor is Map ? (tutor['average_rating'] ?? tutor['averageRating']) : null);
// // //       final fee = number(tutor is Map ? (tutor['hourly_rate'] ?? tutor['hourlyRate'] ?? tutor['hourly_fee']) : null);
// // //       final bool feeMatches;
// // //       if (minFee == null && maxFee == null) {
// // //         feeMatches = true;
// // //       } else if (minFee != null && maxFee != null) {
// // //         feeMatches = fee >= minFee! && fee <= maxFee!;
// // //       } else if (minFee != null) {
// // //         feeMatches = (fee - minFee!).abs() < 0.01;
// // //       } else {
// // //         feeMatches = (fee - maxFee!).abs() < 0.01;
// // //       }
// // //       final experience = number(tutor is Map ? (tutor['experience'] ?? tutor['Experience']) : null);
// // //       final qualification = (tutor is Map ? (tutor['qualification'] ?? tutor['Qualification']) : null)?.toString().toLowerCase() ?? '';
// // //       final labValue = tutor is Map ? (tutor['lab_completed'] ?? tutor['LabCompleted'] ?? tutor['labCompleted']) : null;
// // //       final labDone = labValue == true || labValue?.toString().toLowerCase() == 'true' || labValue?.toString() == '1';
// // //       return searchMatch &&
// // //           (minRating == null || rating >= minRating!) &&
// // //           feeMatches &&
// // //           (minExperience == null || experience == minExperience!.toDouble()) &&
// // //           (maxDistance == null || (tutor is Map && tutor['distance'] is num && number(tutor['distance']) <= maxDistance!)) &&
// // //           (qualificationFilter.isEmpty || qualification.contains(qualificationFilter.toLowerCase())) &&
// // //           (!labOnly || labDone);
// // //     }).toList();

// // //     setState(() {
// // //       filteredTutors = results;
// // //     });
// // //   }

// // //   void _changeSort(String? value) {
// // //     if (value == null || value == sortBy) return;

// // //     // Selections are kept because they are stored by tutor ID.
// // //     setState(() {
// // //       sortBy = value;
// // //     });

// // //     fetchTutors();
// // //   }

// // //   // ============================================================
// // //   // SLOT / TUTOR SELECTION (PER TUTOR)
// // //   // ============================================================

// // //   bool _isSlotSelected(int tutorId, String day, String time) {
// // //     final slots = selectedSlots[tutorId];

// // //     if (slots == null) return false;

// // //     return slots.any(
// // //       (slot) =>
// // //           slot['day']!.trim().toLowerCase() ==
// // //               day.trim().toLowerCase() &&
// // //           slot['time']!.trim().toLowerCase() ==
// // //               time.trim().toLowerCase(),
// // //     );
// // //   }

// // //   // Tap a slot -> the slot is added to this tutor's weekly
// // //   // slots (a tutor may get 1, 2 or 4 slots depending on the
// // //   // enrolled plan). Tap the same slot again -> only that
// // //   // slot is removed; when the last slot goes, the tutor is
// // //   // removed too.
// // //   void _toggleSlot(int tutorId, String day, String time) {
// // //     setState(() {
// // //       final slots = selectedSlots.putIfAbsent(
// // //         tutorId,
// // //         () => <Map<String, String>>[],
// // //       );

// // //       final int existing = slots.indexWhere(
// // //         (slot) =>
// // //             slot['day']!.trim().toLowerCase() ==
// // //                 day.trim().toLowerCase() &&
// // //             slot['time']!.trim().toLowerCase() ==
// // //                 time.trim().toLowerCase(),
// // //       );

// // //       if (existing >= 0) {
// // //         slots.removeAt(existing);

// // //         if (slots.isEmpty) {
// // //           selectedSlots.remove(tutorId);
// // //         }
// // //       } else {
// // //         slots.add({'day': day.trim(), 'time': time.trim()});
// // //       }
// // //     });
// // //   }

// // //   void _removeTutor(int tutorId) {
// // //     setState(() {
// // //       selectedSlots.remove(tutorId);
// // //     });
// // //   }

// // //   void _clearSelection() {
// // //     setState(() {
// // //       selectedSlots.clear();
// // //     });
// // //   }

// // //   // ============================================================
// // //   // CREATE REQUEST
// // //   // Backend: POST /api/Student/create-request
// // //   // ============================================================

// // //   Future<void> bookClassRequest() async {
// // //     if (selectedSlots.isEmpty) {
// // //       _showError(
// // //         'Please select at least one tutor with a time slot.',
// // //       );
// // //       return;
// // //     }

// // //     final now = DateTime.now();

// // //     final today = DateTime(now.year, now.month, now.day);

// // //     final selectedDate = DateTime(
// // //       startDate.year,
// // //       startDate.month,
// // //       startDate.day,
// // //     );

// // //     if (selectedDate.isBefore(today)) {
// // //       _showError('Start date cannot be in the past.');
// // //       return;
// // //     }

// // //     // ----------------------------------------------------------
// // //     // LEARNING DURATION
// // //     // ----------------------------------------------------------

// // //     int? learningDuration;

// // //     if (learningMode == 'SpecificTime') {
// // //       learningDuration = int.tryParse(
// // //         learningDurationController.text.trim(),
// // //       );

// // //       if (learningDuration == null || learningDuration <= 0) {
// // //         _showError('Enter a valid learning duration.');
// // //         return;
// // //       }

// // //       if (!['Days', 'Weeks', 'Months']
// // //           .contains(learningDurationUnit)) {
// // //         _showError('Please select a valid duration unit.');
// // //         return;
// // //       }
// // //     }

// // //     // ----------------------------------------------------------
// // //     // ACCELERATED PLAN
// // //     // ----------------------------------------------------------

// // //     // The enrolled plan (not the request body) decides how
// // //     // many slots each tutor must have. The backend rejects
// // //     // the whole request when the count does not match, so
// // //     // check it here first and show a clear message.
// // //     if (requiredSlotsPerWeek > 0) {
// // //       for (final entry in selectedSlots.entries) {
// // //         if (entry.value.length != requiredSlotsPerWeek) {
// // //           _showError(
// // //             '${_getTutorNameById(entry.key)}: your course plan '
// // //             'needs exactly $requiredSlotsPerWeek slot(s) per week '
// // //             'for every tutor, but this tutor has '
// // //             '${entry.value.length} selected.',
// // //           );
// // //           return;
// // //         }
// // //       }
// // //     }

// // //     if (!mounted) return;

// // //     setState(() {
// // //       isSubmitting = true;
// // //     });

// // //     try {
// // //       // --------------------------------------------------------
// // //       // TUTOR REQUESTS (each tutor has its own weekly slots)
// // //       // Order = queue order (first selected = first in queue)
// // //       // "slots" holds ALL weekly slots for that tutor; the
// // //       // backend requires exactly required_slots_per_week of
// // //       // them (Normal = 1, Fast Track = 2 or 4).
// // //       // --------------------------------------------------------

// // //       final tutorRequests = selectedSlots.entries
// // //           .map((entry) => {
// // //                 'tutor_id': entry.key,

// // //                 // Primary slot = first selected slot.
// // //                 // CreateTutorRequestDto.day/time are NON-NULLABLE
// // //                 // strings and the project has nullable reference
// // //                 // types enabled, so model binding treats them as
// // //                 // implicitly required — they must always be sent
// // //                 // (same shape as the group's React reference app).
// // //                 'day': entry.value.first['day'],
// // //                 'time': entry.value.first['time'],

// // //                 // ALL weekly slots selected for this tutor
// // //                 // (exactly required_slots_per_week of them).
// // //                 'slots': entry.value
// // //                     .map(
// // //                       (slot) => {
// // //                         'day': slot['day'],
// // //                         'time': slot['time'],
// // //                       },
// // //                     )
// // //                     .toList(),
// // //               })
// // //           .toList();

// // //       // --------------------------------------------------------
// // //       // BACKEND REQUEST BODY — identical to the group's React
// // //       // reference implementation (StudentFindTutor.js):
// // //       // course_id, tutor_requests[{tutor_id, day, time, slots}],
// // //       // learning_mode, learning_duration, learning_duration_unit.
// // //       // plan_type / requested_duration_weeks /
// // //       // requested_classes_per_week are NOT sent: the backend
// // //       // reads the plan from the student's enrollment.
// // //       // --------------------------------------------------------

// // //       final requestBody = <String, dynamic>{
// // //         'course_id': widget.courseId,

// // //         'tutor_requests': tutorRequests,

// // //         'learning_mode': learningMode,

// // //         // Always sent (null for FullTime), exactly like the
// // //         // React reference — the backend only reads them for
// // //         // SpecificTime.
// // //         'learning_duration':
// // //             learningMode == 'SpecificTime' ? learningDuration : null,
// // //         'learning_duration_unit':
// // //             learningMode == 'SpecificTime' ? learningDurationUnit : null,

// // //         // Optional field. The React reference omits it (the
// // //         // backend then defaults to today); this screen keeps its
// // //         // Course Start Date picker, so the chosen date is sent.
// // //         'start_date': _formatDate(startDate),
// // //       };

// // //       debugPrint('====================================');
// // //       debugPrint('CREATE TUTOR REQUEST');
// // //       debugPrint('Request Body: ${jsonEncode(requestBody)}');
// // //       debugPrint('====================================');

// // //       final response = await ApiClient.post(
// // //         '/api/Student/create-request',
// // //         requestBody,
// // //       );

// // //       debugPrint('Create Status: ${response.statusCode}');
// // //       debugPrint('Create Response: ${response.body}');

// // //       final data = await ApiClient.decodeJson(response);

// // //       if (!mounted) return;

// // //       if (response.statusCode >= 200 &&
// // //           response.statusCode < 300) {
// // //         setState(() {
// // //           isSubmitting = false;
// // //           selectedSlots.clear();

// // //           learningDurationController.clear();
// // //         });

// // //         _showSuccessDialog(
// // //           _extractErrorMessage(
// // //             data,
// // //             'Tutor request created successfully.',
// // //           ),
// // //           data,
// // //         );
// // //       } else {
// // //         setState(() {
// // //           isSubmitting = false;
// // //         });

// // //         _showError(
// // //           _extractErrorMessage(
// // //             data,
// // //             'Failed to create tutor request.',
// // //           ),
// // //         );
// // //       }
// // //     } catch (e) {
// // //       if (!mounted) return;

// // //       setState(() {
// // //         isSubmitting = false;
// // //       });

// // //       _showError(
// // //         'Error creating request: ${e.toString().replaceFirst('Exception: ', '')}',
// // //       );
// // //     }
// // //   }

// // //   // ============================================================
// // //   // SUCCESS DIALOG
// // //   // ============================================================

// // //   void _showSuccessDialog(String message, dynamic data) {
// // //     final requestGroupId =
// // //         data is Map ? data['request_group_id'] : null;

// // //     final requestId =
// // //         data is Map ? data['request_id'] : null;

// // //     final totalTutors =
// // //         data is Map ? data['total_tutors'] : null;

// // //     final plan =
// // //         data is Map ? data['plan_type'] : '';

// // //     final deadline =
// // //         data is Map ? data['response_deadline'] : null;

// // //     final originalWeeks =
// // //         data is Map ? data['original_duration_weeks'] : null;

// // //     final originalClasses =
// // //         data is Map ? data['original_classes_per_week'] : null;

// // //     final requestedWeeks =
// // //         data is Map ? data['requested_duration_weeks'] : null;

// // //     final requestedClasses =
// // //         data is Map ? data['requested_classes_per_week'] : null;

// // //     final totalClasses =
// // //         data is Map ? data['total_classes'] : null;

// // //     final responseStartDate =
// // //         data is Map ? data['start_date'] : null;

// // //     showDialog(
// // //       context: context,
// // //       barrierDismissible: false,
// // //       builder: (dialogContext) {
// // //         return AlertDialog(
// // //           backgroundColor: Colors.white,
// // //           shape: RoundedRectangleBorder(
// // //             borderRadius: BorderRadius.circular(22),
// // //           ),
// // //           content: SingleChildScrollView(
// // //             child: Column(
// // //               mainAxisSize: MainAxisSize.min,
// // //               children: [
// // //                 Container(
// // //                   height: 76,
// // //                   width: 76,
// // //                   decoration: BoxDecoration(
// // //                     color: Colors.teal.shade50,
// // //                     shape: BoxShape.circle,
// // //                   ),
// // //                   child: const Icon(
// // //                     Icons.check_circle_rounded,
// // //                     color: primaryColor,
// // //                     size: 53,
// // //                   ),
// // //                 ),
// // //                 const SizedBox(height: 16),
// // //                 const Text(
// // //                   'Request Submitted!',
// // //                   style: TextStyle(
// // //                     fontSize: 21,
// // //                     fontWeight: FontWeight.bold,
// // //                     color: textColor,
// // //                   ),
// // //                 ),
// // //                 const SizedBox(height: 9),
// // //                 Text(
// // //                   message,
// // //                   textAlign: TextAlign.center,
// // //                   style: const TextStyle(
// // //                     color: Colors.black54,
// // //                     height: 1.5,
// // //                   ),
// // //                 ),
// // //                 const SizedBox(height: 18),

// // //                 if (requestGroupId != null)
// // //                   _successDetail(
// // //                     'Request Group',
// // //                     '#$requestGroupId',
// // //                   ),

// // //                 if (requestId != null)
// // //                   _successDetail(
// // //                     'Request ID',
// // //                     '$requestId',
// // //                   ),

// // //                 if (totalTutors != null)
// // //                   _successDetail(
// // //                     'Selected Tutors',
// // //                     '$totalTutors',
// // //                   ),

// // //                 _successDetail('Course Plan', '$plan'),

// // //                 if (originalWeeks != null)
// // //                   _successDetail(
// // //                     'Original Duration',
// // //                     '$originalWeeks weeks',
// // //                   ),

// // //                 if (originalClasses != null)
// // //                   _successDetail(
// // //                     'Original Classes/Week',
// // //                     '$originalClasses',
// // //                   ),

// // //                 if (requestedWeeks != null)
// // //                   _successDetail(
// // //                     'Requested Duration',
// // //                     '$requestedWeeks weeks',
// // //                   ),

// // //                 if (requestedClasses != null)
// // //                   _successDetail(
// // //                     'Requested Classes/Week',
// // //                     '$requestedClasses',
// // //                   ),

// // //                 if (totalClasses != null)
// // //                   _successDetail(
// // //                     'Total Course Classes',
// // //                     '$totalClasses',
// // //                   ),

// // //                 if (responseStartDate != null)
// // //                   _successDetail(
// // //                     'Start Date',
// // //                     '$responseStartDate',
// // //                   ),

// // //                 if (deadline != null)
// // //                   _successDetail(
// // //                     'Response Deadline',
// // //                     '$deadline',
// // //                   ),

// // //                 const SizedBox(height: 14),

// // //                 Container(
// // //                   padding: const EdgeInsets.all(13),
// // //                   decoration: BoxDecoration(
// // //                     color: Colors.teal.shade50,
// // //                     borderRadius: BorderRadius.circular(13),
// // //                   ),
// // //                   child: const Text(
// // //                     'The first tutor receives your request first. '
// // //                     'They have 2 minutes to respond before the queue proceeds.',
// // //                     textAlign: TextAlign.center,
// // //                     style: TextStyle(
// // //                       color: darkPrimaryColor,
// // //                       fontSize: 12,
// // //                       height: 1.5,
// // //                     ),
// // //                   ),
// // //                 ),
// // //               ],
// // //             ),
// // //           ),
// // //           actions: [
// // //             SizedBox(
// // //               width: double.infinity,
// // //               child: ElevatedButton(
// // //                 onPressed: () {
// // //                   Navigator.pop(dialogContext);
// // //                 },
// // //                 style: _primaryButtonStyle(),
// // //                 child: const Text('Done'),
// // //               ),
// // //             ),
// // //           ],
// // //         );
// // //       },
// // //     );
// // //   }

// // //   Widget _successDetail(String title, String value) {
// // //     return Padding(
// // //       padding: const EdgeInsets.symmetric(vertical: 5),
// // //       child: Row(
// // //         children: [
// // //           Expanded(
// // //             child: Text(
// // //               title,
// // //               style: const TextStyle(
// // //                 color: Colors.black54,
// // //                 fontSize: 12,
// // //               ),
// // //             ),
// // //           ),
// // //           const SizedBox(width: 8),
// // //           Flexible(
// // //             child: Text(
// // //               value,
// // //               textAlign: TextAlign.end,
// // //               style: const TextStyle(
// // //                 fontWeight: FontWeight.bold,
// // //                 fontSize: 12,
// // //                 color: textColor,
// // //               ),
// // //             ),
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // BOOKING CONFIRMATION DIALOG
// // //   // ============================================================

  
// // // void _showBookingDialog() {
// // //   if (selectedSlots.isEmpty) {
// // //     _showError('Select a tutor and time slot first.');
// // //     return;
// // //   }

// // //   // Always select FullTime by default whenever dialog opens.
// // //   String dialogLearningMode = 'FullTime';

// // //   // Default duration unit.
// // //   String dialogDurationUnit = 'Days';

// // //   // Start with an empty duration.
// // //   final learningDurationDialog = TextEditingController();

// // //   DateTime dialogStartDate = startDate;

// // //   showDialog(
// // //     context: context,
// // //     builder: (dialogContext) {
// // //       return StatefulBuilder(
// // //         builder: (context, setDialogState) {
// // //           return AlertDialog(
// // //             backgroundColor: Colors.white,
// // //             shape: RoundedRectangleBorder(
// // //               borderRadius: BorderRadius.circular(22),
// // //             ),
// // //             title: Row(
// // //               children: [
// // //                 Container(
// // //                   height: 42,
// // //                   width: 42,
// // //                   decoration: BoxDecoration(
// // //                     color: Colors.teal.shade50,
// // //                     borderRadius: BorderRadius.circular(12),
// // //                   ),
// // //                   child: const Icon(
// // //                     Icons.assignment_outlined,
// // //                     color: primaryColor,
// // //                   ),
// // //                 ),
// // //                 const SizedBox(width: 11),
// // //                 const Expanded(
// // //                   child: Text(
// // //                     'Confirm Request',
// // //                     style: TextStyle(
// // //                       fontSize: 19,
// // //                       fontWeight: FontWeight.bold,
// // //                     ),
// // //                   ),
// // //                 ),
// // //               ],
// // //             ),
// // //             content: SizedBox(
// // //               width: double.maxFinite,
// // //               child: SingleChildScrollView(
// // //                 child: Column(
// // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // //                   mainAxisSize: MainAxisSize.min,
// // //                   children: [
// // //                     _dialogSectionTitle(
// // //                       'Request Summary (Queue Order)',
// // //                     ),

// // //                     ...selectedSlots.entries
// // //                         .toList()
// // //                         .asMap()
// // //                         .entries
// // //                         .map((item) {
// // //                       final position = item.key + 1;
// // //                       final tutorId = item.value.key;
// // //                       final slots = item.value.value;

// // //                       final slotsText = slots
// // //                           .map(
// // //                             (slot) =>
// // //                                 '${slot['day']} - ${slot['time']}',
// // //                           )
// // //                           .join('\n');

// // //                       return _dialogInfo(
// // //                         Icons.person_outline,
// // //                         '#$position ${_getTutorNameById(tutorId)}\n'
// // //                         '$slotsText',
// // //                       );
// // //                     }),

// // //                     const SizedBox(height: 20),

// // //                     _dialogSectionTitle('Course Plan'),

// // //                     const SizedBox(height: 9),

// // //                     _informationBox(
// // //                       enrolledPlanType.isNotEmpty
// // //                           ? '$enrolledPlanType Plan'
// // //                           : 'Your Course Plan',
// // //                       requiredSlotsPerWeek > 0
// // //                           ? 'This plan needs exactly '
// // //                               '$requiredSlotsPerWeek slot(s) per '
// // //                               'week for every tutor. The plan is '
// // //                               'fixed by your enrollment and cannot '
// // //                               'be changed here.'
// // //                           : 'The plan is fixed by your enrollment '
// // //                               'and cannot be changed here.',
// // //                       Colors.teal,
// // //                     ),

// // //                     const SizedBox(height: 20),

// // //                     // _dialogSectionTitle('Course Start Date'),

// // //                     // const SizedBox(height: 9),

// // //                     // InkWell(
// // //                     //   borderRadius: BorderRadius.circular(12),
// // //                     //   onTap: () async {
// // //                     //     final now = DateTime.now();

// // //                     //     final today = DateTime(
// // //                     //       now.year,
// // //                     //       now.month,
// // //                     //       now.day,
// // //                     //     );

// // //                     //     final selected = await showDatePicker(
// // //                     //       context: dialogContext,
// // //                     //       initialDate:
// // //                     //           dialogStartDate.isBefore(today)
// // //                     //               ? today
// // //                     //               : dialogStartDate,
// // //                     //       firstDate: today,
// // //                     //       lastDate: DateTime(2100),
// // //                     //       builder: (context, child) {
// // //                     //         return Theme(
// // //                     //           data: Theme.of(context).copyWith(
// // //                     //             colorScheme:
// // //                     //                 const ColorScheme.light(
// // //                     //               primary: primaryColor,
// // //                     //             ),
// // //                     //           ),
// // //                     //           child: child!,
// // //                     //         );
// // //                     //       },
// // //                     //     );

// // //                     //     if (selected != null) {
// // //                     //       setDialogState(() {
// // //                     //         dialogStartDate = selected;
// // //                     //       });
// // //                     //     }
// // //                     //   },
// // //                     //   child: Container(
// // //                     //     width: double.infinity,
// // //                     //     padding: const EdgeInsets.all(14),
// // //                     //     decoration: BoxDecoration(
// // //                     //       border: Border.all(
// // //                     //         color: Colors.grey.shade300,
// // //                     //       ),
// // //                     //       borderRadius: BorderRadius.circular(12),
// // //                     //     ),
// // //                     //     child: Row(
// // //                     //       children: [
// // //                     //         const Icon(
// // //                     //           Icons.date_range_outlined,
// // //                     //           color: primaryColor,
// // //                     //         ),
// // //                     //         const SizedBox(width: 10),
// // //                     //         Expanded(
// // //                     //           child: Text(
// // //                     //             _formatDisplayDate(dialogStartDate),
// // //                     //             style: const TextStyle(
// // //                     //               fontWeight: FontWeight.w600,
// // //                     //             ),
// // //                     //           ),
// // //                     //         ),
// // //                     //         const Icon(
// // //                     //           Icons.keyboard_arrow_down,
// // //                     //           color: Colors.grey,
// // //                     //         ),
// // //                     //       ],
// // //                     //     ),
// // //                     //   ),
// // //                     // ),

// // //                     const SizedBox(height: 20),

// // //                     // _dialogSectionTitle('Learning Mode'),

// // //                     // const SizedBox(height: 9),

// // //                     // DropdownButtonFormField<String>(
// // //                     //   // FullTime is ALWAYS selected initially.
// // //                     //   value: 'FullTime',
// // //                     //   isExpanded: true,
// // //                     //   decoration: _inputDecoration(
// // //                     //     'Select learning mode',
// // //                     //     Icons.access_time,
// // //                     //   ),
// // //                     //   items: const [
// // //                     //     DropdownMenuItem(
// // //                     //       value: 'FullTime',
// // //                     //       child: Text('Full Time'),
// // //                     //     ),
// // //                     //     DropdownMenuItem(
// // //                     //       value: 'SpecificTime',
// // //                     //       child: Text('Specific Time'),
// // //                     //     ),
// // //                     //   ],
// // //                     //   onChanged: (value) {
// // //                     //     if (value == null) return;

// // //                     //     setDialogState(() {
// // //                     //       dialogLearningMode = value;
// // //                     //     });
// // //                     //   },
// // //                     // ),

// // //                     // if (dialogLearningMode == 'SpecificTime') ...[
// // //                     //   const SizedBox(height: 12),

// // //                     //   TextField(
// // //                     //     controller: learningDurationDialog,
// // //                     //     keyboardType: TextInputType.number,
// // //                     //     decoration: _inputDecoration(
// // //                     //       'Learning duration',
// // //                     //       Icons.timelapse,
// // //                     //     ),
// // //                     //   ),

// // //                     //   const SizedBox(height: 12),

// // //                     //   DropdownButtonFormField<String>(
// // //                     //     value: dialogDurationUnit,
// // //                     //     isExpanded: true,
// // //                     //     decoration: _inputDecoration(
// // //                     //       'Duration unit',
// // //                     //       Icons.schedule,
// // //                     //     ),
// // //                     //     items: const [
// // //                     //       DropdownMenuItem(
// // //                     //         value: 'Days',
// // //                     //         child: Text('Days'),
// // //                     //       ),
// // //                     //       DropdownMenuItem(
// // //                     //         value: 'Weeks',
// // //                     //         child: Text('Weeks'),
// // //                     //       ),
// // //                     //       DropdownMenuItem(
// // //                     //         value: 'Months',
// // //                     //         child: Text('Months'),
// // //                     //       ),
// // //                     //     ],
// // //                     //     onChanged: (value) {
// // //                     //       if (value == null) return;

// // //                     //       setDialogState(() {
// // //                     //         dialogDurationUnit = value;
// // //                     //       });
// // //                     //     },
// // //                     //   ),
// // //                     // ],
// // //                   ],
// // //                 ),
// // //               ),
// // //             ),
// // //             actionsPadding: const EdgeInsets.fromLTRB(
// // //               18,
// // //               0,
// // //               18,
// // //               16,
// // //             ),
// // //             actions: [
// // //               Row(
// // //                 children: [
// // //                   Expanded(
// // //                     child: OutlinedButton(
// // //                       onPressed: isSubmitting
// // //                           ? null
// // //                           : () {
// // //                               Navigator.pop(dialogContext);
// // //                             },
// // //                       style: OutlinedButton.styleFrom(
// // //                         minimumSize: const Size(0, 48),
// // //                         foregroundColor: Colors.black54,
// // //                         side: BorderSide(
// // //                           color: Colors.grey.shade300,
// // //                         ),
// // //                         shape: RoundedRectangleBorder(
// // //                           borderRadius: BorderRadius.circular(12),
// // //                         ),
// // //                       ),
// // //                       child: const Text('Cancel'),
// // //                     ),
// // //                   ),

// // //                   const SizedBox(width: 10),

// // //                   Expanded(
// // //                     child: ElevatedButton(
// // //                       onPressed: isSubmitting
// // //                           ? null
// // //                           : () async {
// // //                               // Save selected learning mode.
// // //                               learningMode = dialogLearningMode;

// // //                               learningDurationUnit =
// // //                                   dialogDurationUnit;

// // //                               startDate = dialogStartDate;

// // //                               if (learningMode == 'SpecificTime') {
// // //                                 learningDurationController.text =
// // //                                     learningDurationDialog.text.trim();
// // //                               } else {
// // //                                 learningDurationController.clear();
// // //                               }

// // //                               Navigator.pop(dialogContext);

// // //                               await bookClassRequest();
// // //                             },
// // //                       style: _primaryButtonStyle(),
// // //                       child: const Text('Send Request'),
// // //                     ),
// // //                   ),
// // //                 ],
// // //               ),
// // //             ],
// // //           );
// // //         },
// // //       );
// // //     },
// // //   ).then((_) {
// // //     learningDurationDialog.dispose();
// // //   });
// // // }


// // //   // ============================================================
// // //   // DIALOG HELPERS
// // //   // ============================================================

// // //   Widget _dialogSectionTitle(String title) {
// // //     return Text(
// // //       title,
// // //       style: const TextStyle(
// // //         fontWeight: FontWeight.bold,
// // //         fontSize: 14,
// // //         color: textColor,
// // //       ),
// // //     );
// // //   }

// // //   Widget _dialogInfo(IconData icon, String text) {
// // //     return Container(
// // //       width: double.infinity,
// // //       margin: const EdgeInsets.only(top: 8),
// // //       padding: const EdgeInsets.all(12),
// // //       decoration: BoxDecoration(
// // //         color: Colors.teal.shade50,
// // //         borderRadius: BorderRadius.circular(11),
// // //       ),
// // //       child: Row(
// // //         children: [
// // //           Icon(icon, color: primaryColor, size: 19),
// // //           const SizedBox(width: 9),
// // //           Expanded(
// // //             child: Text(
// // //               text,
// // //               style: const TextStyle(
// // //                 color: darkPrimaryColor,
// // //                 fontWeight: FontWeight.w600,
// // //                 fontSize: 12,
// // //               ),
// // //             ),
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   Widget _informationBox(
// // //     String title,
// // //     String description,
// // //     MaterialColor color,
// // //   ) {
// // //     return Container(
// // //       width: double.infinity,
// // //       padding: const EdgeInsets.all(12),
// // //       decoration: BoxDecoration(
// // //         color: color.shade50,
// // //         borderRadius: BorderRadius.circular(12),
// // //         border: Border.all(color: color.shade100),
// // //       ),
// // //       child: Column(
// // //         crossAxisAlignment: CrossAxisAlignment.start,
// // //         children: [
// // //           Text(
// // //             title,
// // //             style: TextStyle(
// // //               color: color.shade800,
// // //               fontWeight: FontWeight.bold,
// // //               fontSize: 12,
// // //             ),
// // //           ),
// // //           const SizedBox(height: 4),
// // //           Text(
// // //             description,
// // //             style: TextStyle(
// // //               color: color.shade800,
// // //               fontSize: 11,
// // //               height: 1.45,
// // //             ),
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   InputDecoration _inputDecoration(
// // //     String hint,
// // //     IconData icon,
// // //   ) {
// // //     return InputDecoration(
// // //       hintText: hint,
// // //       prefixIcon: Icon(icon, size: 19, color: primaryColor),
// // //       filled: true,
// // //       fillColor: Colors.grey.shade50,
// // //       border: OutlineInputBorder(
// // //         borderRadius: BorderRadius.circular(12),
// // //         borderSide: BorderSide(color: Colors.grey.shade300),
// // //       ),
// // //       enabledBorder: OutlineInputBorder(
// // //         borderRadius: BorderRadius.circular(12),
// // //         borderSide: BorderSide(color: Colors.grey.shade300),
// // //       ),
// // //       focusedBorder: OutlineInputBorder(
// // //         borderRadius: BorderRadius.circular(12),
// // //         borderSide: const BorderSide(
// // //           color: primaryColor,
// // //           width: 1.5,
// // //         ),
// // //       ),
// // //       contentPadding: const EdgeInsets.symmetric(
// // //         horizontal: 12,
// // //         vertical: 14,
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // BUTTON STYLE
// // //   // ============================================================

// // //   ButtonStyle _primaryButtonStyle() {
// // //     return ElevatedButton.styleFrom(
// // //       backgroundColor: primaryColor,
// // //       foregroundColor: Colors.white,
// // //       disabledBackgroundColor: Colors.grey.shade400,
// // //       elevation: 0,
// // //       minimumSize: const Size(double.infinity, 48),
// // //       shape: RoundedRectangleBorder(
// // //         borderRadius: BorderRadius.circular(12),
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // ERROR MESSAGE
// // //   // ============================================================

// // //   void _showError(String message) {
// // //     if (!mounted) return;

// // //     ScaffoldMessenger.of(context)
// // //       ..hideCurrentSnackBar()
// // //       ..showSnackBar(
// // //         SnackBar(
// // //           content: Text(message),
// // //           backgroundColor: Colors.red.shade700,
// // //           behavior: SnackBarBehavior.floating,
// // //           duration: const Duration(seconds: 4),
// // //         ),
// // //       );
// // //   }

// // //   // ============================================================
// // //   // MAIN SCREEN
// // //   // ============================================================

// // //   @override
// // //   Widget build(BuildContext context) {
// // //     return Scaffold(
// // //       backgroundColor: backgroundColor,
// // //       appBar: AppBar(
// // //         elevation: 0,
// // //         backgroundColor: Colors.white,
// // //         foregroundColor: textColor,
// // //         centerTitle: true,
// // //         title: Column(
// // //           children: [
// // //             const Text(
// // //               'FIND YOUR TUTOR',
// // //               style: TextStyle(
// // //                 color: primaryColor,
// // //                 fontSize: 10,
// // //                 fontWeight: FontWeight.bold,
// // //                 letterSpacing: 1.5,
// // //               ),
// // //             ),
// // //             const SizedBox(height: 3),
// // //             Text(
// // //               widget.courseName,
// // //               maxLines: 1,
// // //               overflow: TextOverflow.ellipsis,
// // //               style: const TextStyle(
// // //                 fontSize: 17,
// // //                 fontWeight: FontWeight.bold,
// // //                 color: textColor,
// // //               ),
// // //             ),
// // //           ],
// // //         ),
// // //       ),
// // //       body: Column(
// // //         children: [
// // //           // SEARCH AND SORTING
// // //           Container(
// // //             color: Colors.white,
// // //             padding: const EdgeInsets.fromLTRB(16, 10, 16, 15),
// // //             child: Column(
// // //               children: [
// // //                 TextField(
// // //                   controller: searchController,
// // //                   decoration: InputDecoration(
// // //                     hintText: 'Search tutor by name or institute...',
// // //                     prefixIcon: const Icon(
// // //                       Icons.search,
// // //                       color: primaryColor,
// // //                     ),
// // //                     filled: true,
// // //                     fillColor: backgroundColor,
// // //                     border: OutlineInputBorder(
// // //                       borderRadius: BorderRadius.circular(13),
// // //                       borderSide: BorderSide.none,
// // //                     ),
// // //                     contentPadding: const EdgeInsets.symmetric(
// // //                       vertical: 13,
// // //                     ),
// // //                   ),
// // //                 ),
// // //                 const SizedBox(height: 10),
// // //                 Row(children: [OutlinedButton.icon(onPressed: _showAdvancedFilters, icon: const Icon(Icons.tune), label: const Text('Advanced filters')), const SizedBox(width: 12), Expanded(child: Text('${filteredTutors.length} matching tutors', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600))) ]),
// // //                 const SizedBox(height: 11),
// // //                 Row(
// // //                   children: [
// // //                     const Icon(
// // //                       Icons.sort,
// // //                       color: primaryColor,
// // //                       size: 20,
// // //                     ),
// // //                     const SizedBox(width: 8),
// // //                     const Text(
// // //                       'Sort by',
// // //                       style: TextStyle(
// // //                         fontWeight: FontWeight.w600,
// // //                         fontSize: 13,
// // //                       ),
// // //                     ),
// // //                     const SizedBox(width: 12),
// // //                     Expanded(
// // //                       child: DropdownButtonFormField<String>(
// // //                         value: sortBy,
// // //                         isExpanded: true,
// // //                         decoration: InputDecoration(
// // //                           contentPadding:
// // //                               const EdgeInsets.symmetric(
// // //                             horizontal: 12,
// // //                             vertical: 5,
// // //                           ),
// // //                           filled: true,
// // //                           fillColor: backgroundColor,
// // //                           border: OutlineInputBorder(
// // //                             borderRadius: BorderRadius.circular(10),
// // //                             borderSide: BorderSide.none,
// // //                           ),
// // //                         ),
// // //                         items: const [
// // //                           DropdownMenuItem(
// // //                             value: 'feedback',
// // //                             child: Text('Feedback'),
// // //                           ),
// // //                           DropdownMenuItem(
// // //                             value: 'institute',
// // //                             child: Text('Institute'),
// // //                           ),
// // //                           DropdownMenuItem(
// // //                             value: 'grade',
// // //                             child: Text('Grade'),
// // //                           ),
// // //                           DropdownMenuItem(
// // //                             value: 'fee',
// // //                             child: Text('Lowest Fee'),
// // //                           ),
// // //                         ],
// // //                         onChanged: isLoading ? null : _changeSort,
// // //                       ),
// // //                     ),
// // //                   ],
// // //                 ),
// // //               ],
// // //             ),
// // //           ),

// // //           // SELECTED TUTORS SUMMARY
// // //           if (selectedSlots.isNotEmpty)
// // //             Container(
// // //               width: double.infinity,
// // //               margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
// // //               padding: const EdgeInsets.all(13),
// // //               decoration: BoxDecoration(
// // //                 color: Colors.teal.shade50,
// // //                 borderRadius: BorderRadius.circular(13),
// // //                 border: Border.all(color: Colors.teal.shade100),
// // //               ),
// // //               child: Column(
// // //                 crossAxisAlignment: CrossAxisAlignment.start,
// // //                 children: [
// // //                   Row(
// // //                     children: [
// // //                       const Icon(
// // //                         Icons.event_available,
// // //                         color: primaryColor,
// // //                       ),
// // //                       const SizedBox(width: 10),
// // //                       Expanded(
// // //                         child: Text(
// // //                           '${selectedSlots.length} tutor(s) selected',
// // //                           style: const TextStyle(
// // //                             fontWeight: FontWeight.bold,
// // //                             color: darkPrimaryColor,
// // //                             fontSize: 12,
// // //                           ),
// // //                         ),
// // //                       ),
// // //                       TextButton(
// // //                         onPressed: _clearSelection,
// // //                         child: const Text(
// // //                           'Clear',
// // //                           style: TextStyle(color: primaryColor),
// // //                         ),
// // //                       ),
// // //                     ],
// // //                   ),
// // //                   ...selectedSlots.entries
// // //                       .toList()
// // //                       .asMap()
// // //                       .entries
// // //                       .map((item) {
// // //                     final position = item.key + 1;
// // //                     final tutorId = item.value.key;
// // //                     final slots = item.value.value;

// // //                     final String slotsText = slots
// // //                         .map(
// // //                           (slot) =>
// // //                               '${slot['day']} ${slot['time']}',
// // //                         )
// // //                         .join(', ');

// // //                     return Padding(
// // //                       padding: const EdgeInsets.only(top: 4),
// // //                       child: Row(
// // //                         children: [
// // //                           Expanded(
// // //                             child: Text(
// // //                               '#$position  ${_getTutorNameById(tutorId)} | '
// // //                               '$slotsText',
// // //                               style: const TextStyle(
// // //                                 fontSize: 11,
// // //                                 color: darkPrimaryColor,
// // //                               ),
// // //                             ),
// // //                           ),
// // //                           InkWell(
// // //                             onTap: () => _removeTutor(tutorId),
// // //                             child: const Icon(
// // //                               Icons.close,
// // //                               size: 16,
// // //                               color: Colors.black45,
// // //                             ),
// // //                           ),
// // //                         ],
// // //                       ),
// // //                     );
// // //                   }),
// // //                 ],
// // //               ),
// // //             ),

// // //           // INSTRUCTIONS
// // //           Padding(
// // //             padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
// // //             child: Row(
// // //               children: [
// // //                 const Icon(
// // //                   Icons.info_outline,
// // //                   size: 17,
// // //                   color: Colors.grey,
// // //                 ),
// // //                 const SizedBox(width: 7),
// // //                 const Expanded(
// // //                   child: Text(
// // //                     'Select a time slot on each tutor you want. '
// // //                     'You can choose multiple tutors, each with their own day and time. '
// // //                     'The first selected tutor gets your request first.',
// // //                     style: TextStyle(
// // //                       color: Colors.black54,
// // //                       fontSize: 11,
// // //                       height: 1.4,
// // //                     ),
// // //                   ),
// // //                 ),
// // //               ],
// // //             ),
// // //           ),

// // //           // TUTOR LIST
// // //           Expanded(
// // //             child: isLoading
// // //                 ? const Center(
// // //                     child: CircularProgressIndicator(
// // //                       color: primaryColor,
// // //                     ),
// // //                   )
// // //                 : filteredTutors.isEmpty
// // //                     ? _buildEmptyView()
// // //                     : RefreshIndicator(
// // //                         color: primaryColor,
// // //                         onRefresh: fetchTutors,
// // //                         child: ListView.builder(
// // //                           padding: const EdgeInsets.fromLTRB(
// // //                             16,
// // //                             8,
// // //                             16,
// // //                             20,
// // //                           ),
// // //                           itemCount: filteredTutors.length,
// // //                           itemBuilder: (context, index) {
// // //                             return _buildTutorCard(
// // //                               filteredTutors[index],
// // //                             );
// // //                           },
// // //                         ),
// // //                       ),
// // //           ),
// // //         ],
// // //       ),

// // //       // BOTTOM REQUEST BUTTON
// // //       bottomNavigationBar: selectedSlots.isNotEmpty
// // //           ? SafeArea(
// // //               child: Container(
// // //                 padding: const EdgeInsets.all(14),
// // //                 decoration: BoxDecoration(
// // //                   color: Colors.white,
// // //                   boxShadow: [
// // //                     BoxShadow(
// // //                       color: Colors.black.withOpacity(0.06),
// // //                       blurRadius: 12,
// // //                       offset: const Offset(0, -3),
// // //                     ),
// // //                   ],
// // //                 ),
// // //                 child: ElevatedButton.icon(
// // //                   onPressed:
// // //                       isSubmitting ? null : _showBookingDialog,
// // //                   icon: const Icon(Icons.send_rounded),
// // //                   label: Text(
// // //                     'Continue with ${selectedSlots.length} Tutor(s)',
// // //                   ),
// // //                   style: _primaryButtonStyle(),
// // //                 ),
// // //               ),
// // //             )
// // //           : null,
// // //     );
// // //   }

// // //   // ============================================================
// // //   // EMPTY / ERROR VIEW
// // //   // ============================================================

// // //   Widget _buildEmptyView() {
// // //     final hasError = errorMessage.isNotEmpty;

// // //     return Center(
// // //       child: Padding(
// // //         padding: const EdgeInsets.all(25),
// // //         child: Column(
// // //           mainAxisAlignment: MainAxisAlignment.center,
// // //           children: [
// // //             Container(
// // //               height: 90,
// // //               width: 90,
// // //               decoration: BoxDecoration(
// // //                 color: Colors.grey.shade100,
// // //                 shape: BoxShape.circle,
// // //               ),
// // //               child: Icon(
// // //                 hasError
// // //                     ? Icons.location_off_outlined
// // //                     : Icons.person_search_outlined,
// // //                 size: 43,
// // //                 color: Colors.grey.shade400,
// // //               ),
// // //             ),
// // //             const SizedBox(height: 17),
// // //             Text(
// // //               hasError ? 'Unable to Load Tutors' : 'No Tutors Found',
// // //               style: const TextStyle(
// // //                 fontSize: 17,
// // //                 fontWeight: FontWeight.bold,
// // //                 color: textColor,
// // //               ),
// // //             ),
// // //             const SizedBox(height: 8),
// // //             Text(
// // //               hasError
// // //                   ? errorMessage
// // //                   : 'No tutors are currently available for this course.',
// // //               textAlign: TextAlign.center,
// // //               style: const TextStyle(
// // //                 color: Colors.black54,
// // //                 fontSize: 13,
// // //                 height: 1.5,
// // //               ),
// // //             ),
// // //             const SizedBox(height: 20),
// // //             ElevatedButton.icon(
// // //               onPressed: fetchTutors,
// // //               icon: const Icon(Icons.refresh),
// // //               label: const Text('Try Again'),
// // //               style: ElevatedButton.styleFrom(
// // //                 backgroundColor: primaryColor,
// // //                 foregroundColor: Colors.white,
// // //                 padding: const EdgeInsets.symmetric(
// // //                   horizontal: 22,
// // //                   vertical: 12,
// // //                 ),
// // //                 shape: RoundedRectangleBorder(
// // //                   borderRadius: BorderRadius.circular(11),
// // //                 ),
// // //               ),
// // //             ),
// // //           ],
// // //         ),
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // TUTOR CARD
// // //   // ============================================================

// // //   Widget _buildTutorCard(dynamic tutor) {
// // //     if (tutor is! Map) {
// // //       return const SizedBox.shrink();
// // //     }

// // //     final tutorId = _getTutorId(tutor);
// // //     final tutorName = _getTutorName(tutor);

// // //     final initials = tutorName
// // //         .trim()
// // //         .split(RegExp(r'\s+'))
// // //         .where((word) => word.isNotEmpty)
// // //         .map((word) => word[0])
// // //         .take(2)
// // //         .join()
// // //         .toUpperCase();

// // //     final rating = _getRating(tutor);
// // //     final reviews = _getReviewCount(tutor);
// // //     final distance = _getDistance(tutor);

// // //     final grade = _getGrade(tutor);
// // //     final institute = _getInstitute(tutor);
// // //     final price = _getHourlyPrice(tutor);
// // //     final location = _getLocation(tutor);

// // //     final slots = _getSlots(tutor);

// // //     final isSelected =
// // //         tutorId != null && selectedSlots.containsKey(tutorId);

// // //     final selectedSlotsOfTutor =
// // //         isSelected ? selectedSlots[tutorId] : null;

// // //     final teachers = _getPreviousTeachers(tutor);
// // //     final languages = _getProgrammingLanguages(tutor);
// // //     final labCompleted = _getLabCompleted(tutor);

// // //     // NOTE: no "tutorId!" and no "tutorId == null" here —
// // //     // the analyzer promotes tutorId through the isSelected
// // //     // boolean, so both would be flagged. indexWhere()
// // //     // compares safely under every analyzer version and
// // //     // keeps the badge null unless the tutor is selected.
// // //     final selectionNumber = isSelected
// // //         ? selectedSlots.keys.toList().indexWhere((id) => id == tutorId) + 1
// // //         : null;

// // //     return Container(
// // //       margin: const EdgeInsets.only(bottom: 16),
// // //       padding: const EdgeInsets.all(16),
// // //       decoration: BoxDecoration(
// // //         color: Colors.white,
// // //         borderRadius: BorderRadius.circular(18),
// // //         border: Border.all(
// // //           color: isSelected
// // //               ? primaryColor
// // //               : Colors.grey.shade200,
// // //           width: isSelected ? 1.6 : 1,
// // //         ),
// // //         boxShadow: [
// // //           BoxShadow(
// // //             color: Colors.black.withOpacity(0.035),
// // //             blurRadius: 12,
// // //             offset: const Offset(0, 4),
// // //           ),
// // //         ],
// // //       ),
// // //       child: Column(
// // //         crossAxisAlignment: CrossAxisAlignment.start,
// // //         children: [
// // //           // TUTOR HEADER
// // //           Row(
// // //             children: [
// // //               Container(
// // //                 height: 52,
// // //                 width: 52,
// // //                 decoration: BoxDecoration(
// // //                   color: Colors.teal.shade50,
// // //                   borderRadius: BorderRadius.circular(14),
// // //                 ),
// // //                 child: Center(
// // //                   child: Text(
// // //                     initials.isEmpty ? 'T' : initials,
// // //                     style: const TextStyle(
// // //                       fontSize: 18,
// // //                       fontWeight: FontWeight.bold,
// // //                       color: primaryColor,
// // //                     ),
// // //                   ),
// // //                 ),
// // //               ),
// // //               const SizedBox(width: 11),
// // //               Expanded(
// // //                 child: Column(
// // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // //                   children: [
// // //                     Text(
// // //                       tutorName,
// // //                       maxLines: 1,
// // //                       overflow: TextOverflow.ellipsis,
// // //                       style: const TextStyle(
// // //                         fontSize: 16,
// // //                         fontWeight: FontWeight.bold,
// // //                         color: textColor,
// // //                       ),
// // //                     ),
// // //                     const SizedBox(height: 5),
// // //                     Row(
// // //                       children: [
// // //                         const Icon(
// // //                           Icons.star_rounded,
// // //                           color: Colors.amber,
// // //                           size: 17,
// // //                         ),
// // //                         const SizedBox(width: 4),
// // //                         Text(
// // //                           '${rating.toStringAsFixed(1)} ($reviews reviews)',
// // //                           style: const TextStyle(
// // //                             fontSize: 11,
// // //                             color: Colors.black54,
// // //                             fontWeight: FontWeight.w600,
// // //                           ),
// // //                         ),
// // //                       ],
// // //                     ),
// // //                   ],
// // //                 ),
// // //               ),
// // //               if (selectionNumber != null)
// // //                 Container(
// // //                   padding: const EdgeInsets.symmetric(
// // //                     horizontal: 9,
// // //                     vertical: 6,
// // //                   ),
// // //                   decoration: BoxDecoration(
// // //                     color: primaryColor,
// // //                     borderRadius: BorderRadius.circular(9),
// // //                   ),
// // //                   child: Text(
// // //                     '#$selectionNumber',
// // //                     style: const TextStyle(
// // //                       color: Colors.white,
// // //                       fontSize: 12,
// // //                       fontWeight: FontWeight.bold,
// // //                     ),
// // //                   ),
// // //                 ),
// // //             ],
// // //           ),

// // //           if (isSelected &&
// // //               selectedSlotsOfTutor != null &&
// // //               selectedSlotsOfTutor.isNotEmpty) ...[
// // //             const SizedBox(height: 10),
// // //             _statusLabel(
// // //               'Selected: '
// // //               '${selectedSlotsOfTutor.map((slot) => '${slot['day']} ${slot['time']}').join(', ')}'
// // //               ' — queue position $selectionNumber',
// // //               Icons.check_circle,
// // //               Colors.green,
// // //             ),
// // //           ],

// // //           const SizedBox(height: 15),

// // //           // LOCATION
// // //           Row(
// // //             children: [
// // //               const Icon(
// // //                 Icons.location_on_outlined,
// // //                 size: 17,
// // //                 color: primaryColor,
// // //               ),
// // //               const SizedBox(width: 6),
// // //               Expanded(
// // //                 child: Text(
// // //                   location,
// // //                   maxLines: 2,
// // //                   overflow: TextOverflow.ellipsis,
// // //                   style: const TextStyle(
// // //                     fontSize: 12,
// // //                     color: Colors.black54,
// // //                   ),
// // //                 ),
// // //               ),
// // //               const Icon(
// // //                 Icons.near_me_outlined,
// // //                 size: 15,
// // //                 color: Colors.grey,
// // //               ),
// // //               const SizedBox(width: 4),
// // //               Text(
// // //                 '${distance.toStringAsFixed(2)} km',
// // //                 style: const TextStyle(
// // //                   fontSize: 11,
// // //                   color: Colors.black54,
// // //                 ),
// // //               ),
// // //             ],
// // //           ),

// // //           const SizedBox(height: 14),

// // //           _buildDetailRow(
// // //             Icons.school_outlined,
// // //             'Grade',
// // //             grade,
// // //           ),

// // //           _buildDetailRow(
// // //             Icons.account_balance_outlined,
// // //             'Institute',
// // //             institute,
// // //           ),

// // //           _buildDetailRow(
// // //             Icons.payments_outlined,
// // //             'Hourly Fee',
// // //             price,
// // //             valueColor: primaryColor,
// // //           ),

// // //           const SizedBox(height: 15),

// // //           // PREVIOUS TEACHERS
// // //           _buildSectionHeading(
// // //             Icons.person_search_outlined,
// // //             'Previously Studied Under',
// // //           ),

// // //           const SizedBox(height: 9),

// // //           if (teachers.isEmpty)
// // //             _emptyDetail(
// // //               'No previous teacher information provided.',
// // //             )
// // //           else
// // //             ...teachers.map((teacher) {
// // //               if (teacher is! Map) {
// // //                 return const SizedBox.shrink();
// // //               }

// // //               final name = _displayValue(
// // //                 teacher['teacher_name'],
// // //                 'Unknown Teacher',
// // //               );

// // //               final teacherInstitute = _displayValue(
// // //                 teacher['institute'],
// // //               );

// // //               final year = _displayValue(
// // //                 teacher['study_year'],
// // //               );

// // //               final description = _displayValue(
// // //                 teacher['description'],
// // //                 '',
// // //               );

// // //               return Container(
// // //                 width: double.infinity,
// // //                 margin: const EdgeInsets.only(bottom: 7),
// // //                 padding: const EdgeInsets.all(11),
// // //                 decoration: BoxDecoration(
// // //                   color: Colors.grey.shade50,
// // //                   borderRadius: BorderRadius.circular(10),
// // //                 ),
// // //                 child: Column(
// // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // //                   children: [
// // //                     Text(
// // //                       name,
// // //                       style: const TextStyle(
// // //                         fontSize: 13,
// // //                         fontWeight: FontWeight.bold,
// // //                       ),
// // //                     ),
// // //                     const SizedBox(height: 4),
// // //                     Text(
// // //                       'Institute: $teacherInstitute',
// // //                       style: const TextStyle(
// // //                         fontSize: 11,
// // //                         color: Colors.black54,
// // //                       ),
// // //                     ),
// // //                     if (year != 'Not provided')
// // //                       Text(
// // //                         'Study year: $year',
// // //                         style: const TextStyle(
// // //                           fontSize: 11,
// // //                           color: Colors.black54,
// // //                         ),
// // //                       ),
// // //                     if (description.isNotEmpty)
// // //                       Text(
// // //                         'Details: $description',
// // //                         style: const TextStyle(
// // //                           fontSize: 11,
// // //                           color: Colors.black54,
// // //                         ),
// // //                       ),
// // //                   ],
// // //                 ),
// // //               );
// // //             }),

// // //           const SizedBox(height: 12),

// // //           // LAB STATUS
// // //           _buildSectionHeading(
// // //             Icons.science_outlined,
// // //             'Course Lab',
// // //           ),

// // //           const SizedBox(height: 8),

// // //           _statusLabel(
// // //             labCompleted
// // //                 ? 'Lab Completed'
// // //                 : 'Lab Not Completed / Not Confirmed',
// // //             labCompleted
// // //                 ? Icons.check_circle
// // //                 : Icons.info_outline,
// // //             labCompleted ? Colors.green : Colors.orange,
// // //           ),

// // //           const SizedBox(height: 15),

// // //           // PROGRAMMING LANGUAGES
// // //           _buildSectionHeading(
// // //             Icons.code,
// // //             'Programming Languages',
// // //           ),

// // //           const SizedBox(height: 8),

// // //           if (languages.isEmpty)
// // //             _emptyDetail(
// // //               'No programming languages provided for this course.',
// // //             )
// // //           else
// // //             Wrap(
// // //               spacing: 7,
// // //               runSpacing: 7,
// // //               children: languages.map((language) {
// // //                 final name = language is Map
// // //                     ? _displayValue(
// // //                         language['language_name'],
// // //                         'Unknown',
// // //                       )
// // //                     : language.toString();

// // //                 return Container(
// // //                   padding: const EdgeInsets.symmetric(
// // //                     horizontal: 11,
// // //                     vertical: 7,
// // //                   ),
// // //                   decoration: BoxDecoration(
// // //                     color: Colors.deepPurple.shade50,
// // //                     borderRadius: BorderRadius.circular(20),
// // //                   ),
// // //                   child: Text(
// // //                     name,
// // //                     style: TextStyle(
// // //                       color: Colors.deepPurple.shade700,
// // //                       fontSize: 12,
// // //                       fontWeight: FontWeight.w600,
// // //                     ),
// // //                   ),
// // //                 );
// // //               }).toList(),
// // //             ),

// // //           const SizedBox(height: 17),

// // //           // AVAILABLE SLOTS
// // //           _buildSectionHeading(
// // //             Icons.schedule,
// // //             'Available Time Slots',
// // //           ),

// // //           const SizedBox(height: 10),

// // //           if (slots.isEmpty)
// // //             _emptyDetail('No available time slots.')
// // //           else
// // //             ...slots.map((slot) {
// // //               return _buildAvailableSlot(
// // //                 tutorId: tutorId,
// // //                 day: slot['day'].toString(),
// // //                 time: slot['time'].toString(),
// // //               );
// // //             }),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // SECTION HEADING
// // //   // ============================================================

// // //   Widget _buildSectionHeading(
// // //     IconData icon,
// // //     String title,
// // //   ) {
// // //     return Row(
// // //       children: [
// // //         Icon(
// // //           icon,
// // //           color: primaryColor,
// // //           size: 18,
// // //         ),
// // //         const SizedBox(width: 7),
// // //         Text(
// // //           title,
// // //           style: const TextStyle(
// // //             fontWeight: FontWeight.bold,
// // //             fontSize: 13,
// // //             color: textColor,
// // //           ),
// // //         ),
// // //       ],
// // //     );
// // //   }

// // //   // ============================================================
// // //   // DETAIL ROW
// // //   // ============================================================

// // //   Widget _buildDetailRow(
// // //     IconData icon,
// // //     String title,
// // //     String value, {
// // //     Color? valueColor,
// // //   }) {
// // //     return Container(
// // //       margin: const EdgeInsets.only(bottom: 7),
// // //       padding: const EdgeInsets.symmetric(
// // //         horizontal: 11,
// // //         vertical: 10,
// // //       ),
// // //       decoration: BoxDecoration(
// // //         color: Colors.grey.shade50,
// // //         borderRadius: BorderRadius.circular(10),
// // //       ),
// // //       child: Row(
// // //         children: [
// // //           Icon(
// // //             icon,
// // //             size: 18,
// // //             color: primaryColor,
// // //           ),
// // //           const SizedBox(width: 9),
// // //           SizedBox(
// // //             width: 75,
// // //             child: Text(
// // //               title,
// // //               style: const TextStyle(
// // //                 fontSize: 12,
// // //                 color: Colors.black54,
// // //               ),
// // //             ),
// // //           ),
// // //           const SizedBox(width: 6),
// // //           Expanded(
// // //             child: Text(
// // //               value,
// // //               textAlign: TextAlign.end,
// // //               style: TextStyle(
// // //                 fontSize: 12,
// // //                 fontWeight: FontWeight.bold,
// // //                 color: valueColor ?? textColor,
// // //               ),
// // //             ),
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // STATUS LABEL
// // //   // ============================================================

// // //   Widget _statusLabel(
// // //     String title,
// // //     IconData icon,
// // //     Color color,
// // //   ) {
// // //     return Container(
// // //       padding: const EdgeInsets.symmetric(
// // //         horizontal: 10,
// // //         vertical: 7,
// // //       ),
// // //       decoration: BoxDecoration(
// // //         color: color.withOpacity(0.09),
// // //         borderRadius: BorderRadius.circular(8),
// // //       ),
// // //       child: Row(
// // //         mainAxisSize: MainAxisSize.min,
// // //         children: [
// // //           Icon(icon, size: 15, color: color),
// // //           const SizedBox(width: 6),
// // //           Flexible(
// // //             child: Text(
// // //               title,
// // //               style: TextStyle(
// // //                 fontSize: 11,
// // //                 color: color,
// // //                 fontWeight: FontWeight.w600,
// // //               ),
// // //             ),
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // EMPTY DETAIL
// // //   // ============================================================

// // //   Widget _emptyDetail(String message) {
// // //     return Container(
// // //       width: double.infinity,
// // //       padding: const EdgeInsets.all(10),
// // //       decoration: BoxDecoration(
// // //         color: Colors.grey.shade50,
// // //         borderRadius: BorderRadius.circular(9),
// // //       ),
// // //       child: Text(
// // //         message,
// // //         style: const TextStyle(
// // //           fontSize: 11,
// // //           color: Colors.grey,
// // //         ),
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // AVAILABLE SLOT (PER TUTOR)
// // //   // ============================================================

// // //   Widget _buildAvailableSlot({
// // //     required int? tutorId,
// // //     required String day,
// // //     required String time,
// // //   }) {
// // //     final isSelected = tutorId != null &&
// // //         _isSlotSelected(tutorId, day, time);

// // //     return Container(
// // //       margin: const EdgeInsets.only(bottom: 8),
// // //       padding: const EdgeInsets.symmetric(
// // //         horizontal: 10,
// // //         vertical: 9,
// // //       ),
// // //       decoration: BoxDecoration(
// // //         color: isSelected
// // //             ? Colors.teal.shade50
// // //             : Colors.grey.shade50,
// // //         borderRadius: BorderRadius.circular(11),
// // //         border: Border.all(
// // //           color: isSelected
// // //               ? primaryColor
// // //               : Colors.grey.shade200,
// // //         ),
// // //       ),
// // //       child: Row(
// // //         children: [
// // //           const Icon(
// // //             Icons.calendar_today_outlined,
// // //             size: 15,
// // //             color: primaryColor,
// // //           ),
// // //           const SizedBox(width: 7),
// // //           Expanded(
// // //             flex: 3,
// // //             child: Text(
// // //               day,
// // //               style: const TextStyle(
// // //                 fontSize: 12,
// // //                 fontWeight: FontWeight.w600,
// // //               ),
// // //             ),
// // //           ),
// // //           const Icon(
// // //             Icons.access_time,
// // //             size: 15,
// // //             color: primaryColor,
// // //           ),
// // //           const SizedBox(width: 6),
// // //           Expanded(
// // //             flex: 4,
// // //             child: Text(
// // //               time,
// // //               style: const TextStyle(
// // //                 fontSize: 11,
// // //                 fontWeight: FontWeight.w600,
// // //               ),
// // //             ),
// // //           ),
// // //           const SizedBox(width: 5),
// // //           SizedBox(
// // //             height: 34,
// // //             child: ElevatedButton(
// // //               onPressed: tutorId == null
// // //                   ? null
// // //                   : () => _toggleSlot(tutorId, day, time),
// // //               style: ElevatedButton.styleFrom(
// // //                 backgroundColor: isSelected
// // //                     ? darkPrimaryColor
// // //                     : primaryColor,
// // //                 foregroundColor: Colors.white,
// // //                 elevation: 0,
// // //                 padding: const EdgeInsets.symmetric(
// // //                   horizontal: 11,
// // //                 ),
// // //                 shape: RoundedRectangleBorder(
// // //                   borderRadius: BorderRadius.circular(8),
// // //                 ),
// // //               ),
// // //               child: Text(
// // //                 isSelected ? 'Selected' : 'Select',
// // //                 style: const TextStyle(fontSize: 10),
// // //               ),
// // //             ),
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }
// // // }
































// // // // import 'dart:convert';
// // // // import 'package:flutter/material.dart';
// // // // import 'package:house_of_tutor/services/api_client.dart';
// // // // import 'package:house_of_tutor/services/auth_store.dart';

// // // // class StudentFindTutor extends StatefulWidget {
// // // //   final int courseId;
// // // //   final String courseName;
// // // //   final double? userLat;
// // // //   final double? userLng;

// // // //   const StudentFindTutor({
// // // //     super.key,
// // // //     required this.courseId,
// // // //     required this.courseName,
// // // //     this.userLat,
// // // //     this.userLng,
// // // //   });

// // // //   @override
// // // //   State<StudentFindTutor> createState() => _StudentFindTutorState();
// // // // }

// // // // class _StudentFindTutorState extends State<StudentFindTutor> {
// // // //   // ============================================================
// // // //   // COLORS
// // // //   // ============================================================

// // // //   static const Color primaryColor = Color(0xFF1E8E7E);
// // // //   static const Color darkPrimaryColor = Color(0xFF176B60);
// // // //   static const Color backgroundColor = Color(0xFFF4F6F8);
// // // //   static const Color textColor = Color(0xFF263238);

// // // //   // ============================================================
// // // //   // STATE
// // // //   // ============================================================

// // // //   bool isLoading = true;
// // // //   bool isSubmitting = false;

// // // //   List<dynamic> tutorsList = [];
// // // //   List<dynamic> filteredTutors = [];

// // // //   String errorMessage = '';
// // // //   String sortBy = 'feedback';
// // //   // Advanced tutor filters (values are applied together with name search).
// // //   double? minRating, minFee, maxFee;
// // //   int? minExperience;
// // //   String qualificationFilter = '';
// // //   bool labOnly = false;
// // //   final minRatingController = TextEditingController();
// // //   final minFeeController = TextEditingController();
// // //   final maxFeeController = TextEditingController();
// // //   final experienceController = TextEditingController();
// // //   final qualificationController = TextEditingController();

// // // //   final TextEditingController searchController =
// // // //       TextEditingController();

// // // //   final TextEditingController learningDurationController =
// // // //       TextEditingController();

// // // //   // Each tutor has its OWN selected weekly slots.
// // // //   // Key = tutorId, Value = list of {'day': ..., 'time': ...}
// // // //   // The enrolled course plan decides how many slots per week
// // // //   // each tutor needs (Normal = 1, Fast Track 8w/2 = 2, Fast
// // // //   // Track 4w/4 = 4). The backend rejects the request when a
// // // //   // tutor does not have exactly that many slots.
// // // //   // Map literal is a LinkedHashMap, so selection order
// // // //   // (queue order) is preserved.
// // // //   final Map<int, List<Map<String, String>>> selectedSlots =
// // // //       <int, List<Map<String, String>>>{};

// // // //   // Filled from the search response wrapper (plan_type /
// // // //   // required_slots_per_week) so the dialog and the pre-submit
// // // //   // check can enforce the enrolled plan. The backend takes
// // // //   // the plan from the student's enrollment, NOT from the
// // // //   // request body, so there is no plan selector anymore.
// // // //   String enrolledPlanType = '';
// // // //   int requiredSlotsPerWeek = 0;

// // // //   String learningMode = 'FullTime';
// // // //   String learningDurationUnit = 'Days';

// // // //   DateTime startDate = DateTime.now();

// // // //   @override
// // // //   void initState() {
// // // //     super.initState();
// // // //     searchController.addListener(_filterTutors);
// // // //     fetchTutors();
// // // //   }

// // // //   @override
// // // //   void dispose() {
// // // //     searchController.dispose();
// // // //     learningDurationController.dispose();
// // // //     minRatingController.dispose();
// // // //     minFeeController.dispose();
// // // //     maxFeeController.dispose();
// // // //     experienceController.dispose();
// // // //     qualificationController.dispose();
// // // // //     super.dispose();
// // // //   }

// // // //   // ============================================================
// // // //   // LOCATION
// // // //   // ============================================================

// // // //   bool _isValidLatitude(double value) =>
// // // //       value >= -90 && value <= 90;

// // // //   bool _isValidLongitude(double value) =>
// // // //       value >= -180 && value <= 180;

// // // //   Future<Map<String, double>?> _getUserLocation() async {
// // // //     if (widget.userLat != null &&
// // // //         widget.userLng != null &&
// // // //         _isValidLatitude(widget.userLat!) &&
// // // //         _isValidLongitude(widget.userLng!)) {
// // // //       return {
// // // //         'latitude': widget.userLat!,
// // // //         'longitude': widget.userLng!,
// // // //       };
// // // //     }

// // // //     await AuthStore.instance.hydrate();

// // // //     final lat = AuthStore.instance.lastLat;
// // // //     final lng = AuthStore.instance.lastLng;

// // // //     if (lat == null || lng == null) return null;

// // // //     if (!_isValidLatitude(lat) || !_isValidLongitude(lng)) {
// // // //       return null;
// // // //     }

// // // //     return {
// // // //       'latitude': lat,
// // // //       'longitude': lng,
// // // //     };
// // // //   }

// // // //   // ============================================================
// // // //   // GENERAL HELPERS
// // // //   // ============================================================

// // // //   String _displayValue(
// // // //     dynamic value, [
// // // //     String fallback = 'Not provided',
// // // //   ]) {
// // // //     if (value == null) return fallback;

// // // //     final result = value.toString().trim();

// // // //     if (result.isEmpty || result.toLowerCase() == 'null') {
// // // //       return fallback;
// // // //     }

// // // //     return result;
// // // //   }

// // // //   dynamic _firstValue(Map item, List<String> keys) {
// // // //     for (final key in keys) {
// // // //       final value = item[key];

// // // //       if (value != null &&
// // // //           value.toString().trim().isNotEmpty) {
// // // //         return value;
// // // //       }
// // // //     }

// // // //     return null;
// // // //   }

// // // //   double _toDouble(dynamic value) {
// // // //     if (value is num) return value.toDouble();
// // // //     return double.tryParse(value?.toString().trim() ?? '') ?? 0;
// // // //   }

// // // //   int _toInt(dynamic value) {
// // // //     if (value is num) return value.toInt();
// // // //     return int.tryParse(value?.toString().trim() ?? '') ?? 0;
// // // //   }

// // // //   int? _toIntNullable(dynamic value) {
// // // //     if (value is num) return value.toInt();
// // // //     return int.tryParse(value?.toString().trim() ?? '');
// // // //   }

// // // //   bool _toBool(dynamic value) {
// // // //     if (value == true) return true;
// // // //     if (value == false || value == null) return false;

// // // //     return value.toString().toLowerCase() == 'true' ||
// // // //         value.toString() == '1';
// // // //   }

// // // //   String _formatDate(DateTime date) {
// // // //     final year = date.year.toString().padLeft(4, '0');
// // // //     final month = date.month.toString().padLeft(2, '0');
// // // //     final day = date.day.toString().padLeft(2, '0');

// // // //     return '$year-$month-$day';
// // // //   }

// // // //   String _formatDisplayDate(DateTime date) {
// // // //     return '${date.day.toString().padLeft(2, '0')}/'
// // // //         '${date.month.toString().padLeft(2, '0')}/'
// // // //         '${date.year}';
// // // //   }

// // // //   String _extractErrorMessage(dynamic data, String fallback) {
// // // //     if (data is Map) {
// // // //       final message = data['message'] ?? data['error'];

// // // //       if (message != null &&
// // // //           message.toString().trim().isNotEmpty) {
// // // //         return message.toString();
// // // //       }
// // // //     }

// // // //     return fallback;
// // // //   }

// // // //   // ============================================================
// // // //   // TUTOR INFORMATION
// // // //   // ============================================================

// // // //   int? _getTutorId(dynamic tutor) {
// // // //     if (tutor is! Map) return null;

// // // //     return _toIntNullable(
// // // //       _firstValue(tutor, [
// // // //         'tutor_id',
// // // //         'tutorId',
// // // //         'id',
// // // //       ]),
// // // //     );
// // // //   }

// // // //   String _getTutorName(dynamic tutor) {
// // // //     if (tutor is! Map) return 'Tutor';

// // // //     return _displayValue(
// // // //       _firstValue(tutor, [
// // // //         'tutor_name',
// // // //         'tutorName',
// // // //         'name',
// // // //         'full_name',
// // // //         'fullName',
// // // //       ]),
// // // //       'Tutor',
// // // //     );
// // // //   }

// // // //   String _getTutorNameById(int tutorId) {
// // // //     for (final tutor in tutorsList) {
// // // //       if (_getTutorId(tutor) == tutorId) {
// // // //         return _getTutorName(tutor);
// // // //       }
// // // //     }
// // // //     return 'Tutor #$tutorId';
// // // //   }

// // // //   String _getInstitute(dynamic tutor) {
// // // //     if (tutor is! Map) return 'Not provided';

// // // //     return _displayValue(
// // // //       _firstValue(tutor, ['institute', 'Institute']),
// // // //     );
// // // //   }

// // // //   String _getGrade(dynamic tutor) {
// // // //     if (tutor is! Map) return 'Not provided';

// // // //     return _displayValue(
// // // //       _firstValue(tutor, ['grade', 'Grade']),
// // // //     );
// // // //   }

// // // //   String _getHourlyPrice(dynamic tutor) {
// // // //     if (tutor is! Map) return 'Not provided';

// // // //     final value = _firstValue(tutor, [
// // // //       'hourly_rate',
// // // //       'hourlyRate',
// // // //     ]);

// // // //     if (value == null) return 'Not provided';

// // // //     final amount = double.tryParse(value.toString());

// // // //     if (amount == null) return 'Not provided';

// // // //     final formatted = amount == amount.roundToDouble()
// // // //         ? amount.toStringAsFixed(0)
// // // //         : amount.toStringAsFixed(2);

// // // //     return 'Rs. $formatted / hour';
// // // //   }

// // // //   double _getRating(dynamic tutor) {
// // // //     if (tutor is! Map) return 0;

// // // //     return _toDouble(
// // // //       _firstValue(tutor, [
// // // //         'average_rating',
// // // //         'averageRating',
// // // //       ]),
// // // //     );
// // // //   }

// // // //   int _getReviewCount(dynamic tutor) {
// // // //     if (tutor is! Map) return 0;

// // // //     return _toInt(
// // // //       _firstValue(tutor, [
// // // //         'total_reviews',
// // // //         'totalReviews',
// // // //       ]),
// // // //     );
// // // //   }

// // // //   String _getLocation(dynamic tutor) {
// // // //     if (tutor is! Map) return 'Location unavailable';

// // // //     return _displayValue(
// // // //       _firstValue(tutor, ['location', 'address']),
// // // //       'Location unavailable',
// // // //     );
// // // //   }

// // // //   double _getDistance(dynamic tutor) {
// // // //     if (tutor is! Map) return 0;
// // // //     return _toDouble(tutor['distance']);
// // // //   }

// // // //   List<dynamic> _getPreviousTeachers(dynamic tutor) {
// // // //     if (tutor is! Map) return [];

// // // //     final data = tutor['previous_teachers'];
// // // //     return data is List ? data : [];
// // // //   }

// // // //   List<dynamic> _getProgrammingLanguages(dynamic tutor) {
// // // //     if (tutor is! Map) return [];

// // // //     final data = tutor['programming_languages'];
// // // //     return data is List ? data : [];
// // // //   }

// // // //   bool _getLabCompleted(dynamic tutor) {
// // // //     if (tutor is! Map) return false;
// // // //     return _toBool(tutor['lab_completed']);
// // // //   }

// // // //   // ============================================================
// // // //   // AVAILABLE SLOTS
// // // //   // ============================================================

// // // //   List<dynamic> _getSlots(dynamic tutor) {
// // // //     if (tutor is! Map) return [];

// // // //     final rawSlots = tutor['common_slots'];

// // // //     if (rawSlots is! List) return [];

// // // //     return rawSlots.where((slot) {
// // // //       if (slot is! Map) return false;

// // // //       final day = slot['day']?.toString().trim() ?? '';
// // // //       final time = slot['time']?.toString().trim() ?? '';

// // // //       // If the backend supplies is_available, respect its value.
// // // //       // If the property is absent, the slot is treated as available.
// // // //       final availability = slot['is_available'];

// // // //       final available =
// // // //           availability == null || _toBool(availability);

// // // //       return available && day.isNotEmpty && time.isNotEmpty;
// // // //     }).toList();
// // // //   }

// // // //   // ============================================================
// // // //   // FETCH VISITING TUTORS
// // // //   // ============================================================

// // // //   Future<void> fetchTutors() async {
// // // //     if (!mounted) return;

// // // //     setState(() {
// // // //       isLoading = true;
// // // //       errorMessage = '';
// // // //     });

// // // //     try {
// // // //       final location = await _getUserLocation();

// // // //       if (location == null) {
// // // //         throw Exception(
// // // //           'Your location is not available. Please update your location and try again.',
// // // //         );
// // // //       }

// // // //       final userLat = location['latitude']!;
// // // //       final userLng = location['longitude']!;

// // // //       final endpoint =
// // // //           '/api/Student/search-by-time-location-visiting-tutor'
// // // //           '?userLat=$userLat'
// // // //           '&userLng=$userLng'
// // // //           '&courseId=${widget.courseId}'
// // // //           '&sortBy=$sortBy';

// // // //       debugPrint('VISITING TUTOR SEARCH: $endpoint');

// // // //       final response = await ApiClient.get(endpoint);

// // // //       debugPrint('Search Status: ${response.statusCode}');
// // // //       debugPrint('Search Response: ${response.body}');

// // // //       final data = await ApiClient.decodeJson(response);

// // // //       if (!mounted) return;

// // // //       if (response.statusCode >= 200 &&
// // // //           response.statusCode < 300) {
// // // //         List<dynamic> tutors = [];

// // // //         if (data is Map && data['tutors'] is List) {
// // // //           tutors = data['tutors'];
// // // //         } else if (data is List) {
// // // //           tutors = data;
// // // //         }

// // // //         if (data is Map) {
// // // //           enrolledPlanType =
// // // //               data['plan_type']?.toString() ?? '';

// // // //           final dynamic required =
// // // //               data['required_slots_per_week'];

// // // //           requiredSlotsPerWeek =
// // // //               required is num ? required.toInt() : 0;
// // // //         }

// // // //         setState(() {
// // // //           tutorsList = tutors;
// // // //           filteredTutors = List.from(tutors);
// // // //           errorMessage = '';
// // // //           isLoading = false;
// // // //         });

// // // //         _filterTutors();
// // // //       } else {
// // // //         setState(() {
// // // //           tutorsList = [];
// // // //           filteredTutors = [];
// // // //           errorMessage = _extractErrorMessage(
// // // //             data,
// // // //             'No tutors available.',
// // // //           );
// // // //           isLoading = false;
// // // //         });
// // // //       }
// // // //     } catch (e) {
// // // //       debugPrint('StudentFindTutor Error: $e');

// // // //       if (!mounted) return;

// // // //       setState(() {
// // // //         isLoading = false;
// // // //         tutorsList = [];
// // // //         filteredTutors = [];
// // // //         errorMessage = e.toString().replaceFirst(
// // // //               'Exception: ',
// // // //               '',
// // // //             );
// // // //       });
// // // //     }
// // // //   }

// // // //   // ============================================================
// // // //   // SEARCH AND SORT
// // // //   // ============================================================

// // // //   void _filterTutors() {
// // // //     if (!mounted) return;

// // // //     final query = searchController.text.trim().toLowerCase();

// // // //     final results = tutorsList.where((tutor) {
// // // //       final name = _getTutorName(tutor).toLowerCase();
// // // //       final institute = _getInstitute(tutor).toLowerCase();

// // // //       return name.contains(query) ||
// // // //           institute.contains(query);
// // // //     }).toList();

// // // //     setState(() {
// // // //       filteredTutors = results;
// // // //     });
// // // //   }

// // // //   void _changeSort(String? value) {
// // // //     if (value == null || value == sortBy) return;

// // // //     // Selections are kept because they are stored by tutor ID.
// // // //     setState(() {
// // // //       sortBy = value;
// // // //     });

// // // //     fetchTutors();
// // // //   }

// // // //   // ============================================================
// // // //   // SLOT / TUTOR SELECTION (PER TUTOR)
// // // //   // ============================================================

// // // //   bool _isSlotSelected(int tutorId, String day, String time) {
// // // //     final slots = selectedSlots[tutorId];

// // // //     if (slots == null) return false;

// // // //     return slots.any(
// // // //       (slot) =>
// // // //           slot['day']!.trim().toLowerCase() ==
// // // //               day.trim().toLowerCase() &&
// // // //           slot['time']!.trim().toLowerCase() ==
// // // //               time.trim().toLowerCase(),
// // // //     );
// // // //   }

// // // //   // Tap a slot -> the slot is added to this tutor's weekly
// // // //   // slots (a tutor may get 1, 2 or 4 slots depending on the
// // // //   // enrolled plan). Tap the same slot again -> only that
// // // //   // slot is removed; when the last slot goes, the tutor is
// // // //   // removed too.
// // // //   void _toggleSlot(int tutorId, String day, String time) {
// // // //     setState(() {
// // // //       final slots = selectedSlots.putIfAbsent(
// // // //         tutorId,
// // // //         () => <Map<String, String>>[],
// // // //       );

// // // //       final int existing = slots.indexWhere(
// // // //         (slot) =>
// // // //             slot['day']!.trim().toLowerCase() ==
// // // //                 day.trim().toLowerCase() &&
// // // //             slot['time']!.trim().toLowerCase() ==
// // // //                 time.trim().toLowerCase(),
// // // //       );

// // // //       if (existing >= 0) {
// // // //         slots.removeAt(existing);

// // // //         if (slots.isEmpty) {
// // // //           selectedSlots.remove(tutorId);
// // // //         }
// // // //       } else {
// // // //         slots.add({'day': day.trim(), 'time': time.trim()});
// // // //       }
// // // //     });
// // // //   }

// // // //   void _removeTutor(int tutorId) {
// // // //     setState(() {
// // // //       selectedSlots.remove(tutorId);
// // // //     });
// // // //   }

// // // //   void _clearSelection() {
// // // //     setState(() {
// // // //       selectedSlots.clear();
// // // //     });
// // // //   }

// // // //   // ============================================================
// // // //   // CREATE REQUEST
// // // //   // Backend: POST /api/Student/create-request
// // // //   // ============================================================

// // // //   Future<void> bookClassRequest() async {
// // // //     if (selectedSlots.isEmpty) {
// // // //       _showError(
// // // //         'Please select at least one tutor with a time slot.',
// // // //       );
// // // //       return;
// // // //     }

// // // //     final now = DateTime.now();

// // // //     final today = DateTime(now.year, now.month, now.day);

// // // //     final selectedDate = DateTime(
// // // //       startDate.year,
// // // //       startDate.month,
// // // //       startDate.day,
// // // //     );

// // // //     if (selectedDate.isBefore(today)) {
// // // //       _showError('Start date cannot be in the past.');
// // // //       return;
// // // //     }

// // // //     // ----------------------------------------------------------
// // // //     // LEARNING DURATION
// // // //     // ----------------------------------------------------------

// // // //     int? learningDuration;

// // // //     if (learningMode == 'SpecificTime') {
// // // //       learningDuration = int.tryParse(
// // // //         learningDurationController.text.trim(),
// // // //       );

// // // //       if (learningDuration == null || learningDuration <= 0) {
// // // //         _showError('Enter a valid learning duration.');
// // // //         return;
// // // //       }

// // // //       if (!['Days', 'Weeks', 'Months']
// // // //           .contains(learningDurationUnit)) {
// // // //         _showError('Please select a valid duration unit.');
// // // //         return;
// // // //       }
// // // //     }

// // // //     // ----------------------------------------------------------
// // // //     // ACCELERATED PLAN
// // // //     // ----------------------------------------------------------

// // // //     // The enrolled plan (not the request body) decides how
// // // //     // many slots each tutor must have. The backend rejects
// // // //     // the whole request when the count does not match, so
// // // //     // check it here first and show a clear message.
// // // //     if (requiredSlotsPerWeek > 0) {
// // // //       for (final entry in selectedSlots.entries) {
// // // //         if (entry.value.length != requiredSlotsPerWeek) {
// // // //           _showError(
// // // //             '${_getTutorNameById(entry.key)}: your course plan '
// // // //             'needs exactly $requiredSlotsPerWeek slot(s) per week '
// // // //             'for every tutor, but this tutor has '
// // // //             '${entry.value.length} selected.',
// // // //           );
// // // //           return;
// // // //         }
// // // //       }
// // // //     }

// // // //     if (!mounted) return;

// // // //     setState(() {
// // // //       isSubmitting = true;
// // // //     });

// // // //     try {
// // // //       // --------------------------------------------------------
// // // //       // TUTOR REQUESTS (each tutor has its own weekly slots)
// // // //       // Order = queue order (first selected = first in queue)
// // // //       // "slots" holds ALL weekly slots for that tutor; the
// // // //       // backend requires exactly required_slots_per_week of
// // // //       // them (Normal = 1, Fast Track = 2 or 4).
// // // //       // --------------------------------------------------------

// // // //       final tutorRequests = selectedSlots.entries
// // // //           .map((entry) => {
// // // //                 'tutor_id': entry.key,

// // // //                 // Primary slot = first selected slot.
// // // //                 // CreateTutorRequestDto.day/time are NON-NULLABLE
// // // //                 // strings and the project has nullable reference
// // // //                 // types enabled, so model binding treats them as
// // // //                 // implicitly required — they must always be sent
// // // //                 // (same shape as the group's React reference app).
// // // //                 'day': entry.value.first['day'],
// // // //                 'time': entry.value.first['time'],

// // // //                 // ALL weekly slots selected for this tutor
// // // //                 // (exactly required_slots_per_week of them).
// // // //                 'slots': entry.value
// // // //                     .map(
// // // //                       (slot) => {
// // // //                         'day': slot['day'],
// // // //                         'time': slot['time'],
// // // //                       },
// // // //                     )
// // // //                     .toList(),
// // // //               })
// // // //           .toList();

// // // //       // --------------------------------------------------------
// // // //       // BACKEND REQUEST BODY — identical to the group's React
// // // //       // reference implementation (StudentFindTutor.js):
// // // //       // course_id, tutor_requests[{tutor_id, day, time, slots}],
// // // //       // learning_mode, learning_duration, learning_duration_unit.
// // // //       // plan_type / requested_duration_weeks /
// // // //       // requested_classes_per_week are NOT sent: the backend
// // // //       // reads the plan from the student's enrollment.
// // // //       // --------------------------------------------------------

// // // //       final requestBody = <String, dynamic>{
// // // //         'course_id': widget.courseId,

// // // //         'tutor_requests': tutorRequests,

// // // //         'learning_mode': learningMode,

// // // //         // Always sent (null for FullTime), exactly like the
// // // //         // React reference — the backend only reads them for
// // // //         // SpecificTime.
// // // //         'learning_duration':
// // // //             learningMode == 'SpecificTime' ? learningDuration : null,
// // // //         'learning_duration_unit':
// // // //             learningMode == 'SpecificTime' ? learningDurationUnit : null,

// // // //         // Optional field. The React reference omits it (the
// // // //         // backend then defaults to today); this screen keeps its
// // // //         // Course Start Date picker, so the chosen date is sent.
// // // //         'start_date': _formatDate(startDate),
// // // //       };

// // // //       debugPrint('====================================');
// // // //       debugPrint('CREATE TUTOR REQUEST');
// // // //       debugPrint('Request Body: ${jsonEncode(requestBody)}');
// // // //       debugPrint('====================================');

// // // //       final response = await ApiClient.post(
// // // //         '/api/Student/create-request',
// // // //         requestBody,
// // // //       );

// // // //       debugPrint('Create Status: ${response.statusCode}');
// // // //       debugPrint('Create Response: ${response.body}');

// // // //       final data = await ApiClient.decodeJson(response);

// // // //       if (!mounted) return;

// // // //       if (response.statusCode >= 200 &&
// // // //           response.statusCode < 300) {
// // // //         setState(() {
// // // //           isSubmitting = false;
// // // //           selectedSlots.clear();

// // // //           learningDurationController.clear();
// // // //         });

// // // //         _showSuccessDialog(
// // // //           _extractErrorMessage(
// // // //             data,
// // // //             'Tutor request created successfully.',
// // // //           ),
// // // //           data,
// // // //         );
// // // //       } else {
// // // //         setState(() {
// // // //           isSubmitting = false;
// // // //         });

// // // //         _showError(
// // // //           _extractErrorMessage(
// // // //             data,
// // // //             'Failed to create tutor request.',
// // // //           ),
// // // //         );
// // // //       }
// // // //     } catch (e) {
// // // //       if (!mounted) return;

// // // //       setState(() {
// // // //         isSubmitting = false;
// // // //       });

// // // //       _showError(
// // // //         'Error creating request: ${e.toString().replaceFirst('Exception: ', '')}',
// // // //       );
// // // //     }
// // // //   }

// // // //   // ============================================================
// // // //   // SUCCESS DIALOG
// // // //   // ============================================================

// // // //   void _showSuccessDialog(String message, dynamic data) {
// // // //     final requestGroupId =
// // // //         data is Map ? data['request_group_id'] : null;

// // // //     final requestId =
// // // //         data is Map ? data['request_id'] : null;

// // // //     final totalTutors =
// // // //         data is Map ? data['total_tutors'] : null;

// // // //     final plan =
// // // //         data is Map ? data['plan_type'] : '';

// // // //     final deadline =
// // // //         data is Map ? data['response_deadline'] : null;

// // // //     final originalWeeks =
// // // //         data is Map ? data['original_duration_weeks'] : null;

// // // //     final originalClasses =
// // // //         data is Map ? data['original_classes_per_week'] : null;

// // // //     final requestedWeeks =
// // // //         data is Map ? data['requested_duration_weeks'] : null;

// // // //     final requestedClasses =
// // // //         data is Map ? data['requested_classes_per_week'] : null;

// // // //     final totalClasses =
// // // //         data is Map ? data['total_classes'] : null;

// // // //     final responseStartDate =
// // // //         data is Map ? data['start_date'] : null;

// // // //     showDialog(
// // // //       context: context,
// // // //       barrierDismissible: false,
// // // //       builder: (dialogContext) {
// // // //         return AlertDialog(
// // // //           backgroundColor: Colors.white,
// // // //           shape: RoundedRectangleBorder(
// // // //             borderRadius: BorderRadius.circular(22),
// // // //           ),
// // // //           content: SingleChildScrollView(
// // // //             child: Column(
// // // //               mainAxisSize: MainAxisSize.min,
// // // //               children: [
// // // //                 Container(
// // // //                   height: 76,
// // // //                   width: 76,
// // // //                   decoration: BoxDecoration(
// // // //                     color: Colors.teal.shade50,
// // // //                     shape: BoxShape.circle,
// // // //                   ),
// // // //                   child: const Icon(
// // // //                     Icons.check_circle_rounded,
// // // //                     color: primaryColor,
// // // //                     size: 53,
// // // //                   ),
// // // //                 ),
// // // //                 const SizedBox(height: 16),
// // // //                 const Text(
// // // //                   'Request Submitted!',
// // // //                   style: TextStyle(
// // // //                     fontSize: 21,
// // // //                     fontWeight: FontWeight.bold,
// // // //                     color: textColor,
// // // //                   ),
// // // //                 ),
// // // //                 const SizedBox(height: 9),
// // // //                 Text(
// // // //                   message,
// // // //                   textAlign: TextAlign.center,
// // // //                   style: const TextStyle(
// // // //                     color: Colors.black54,
// // // //                     height: 1.5,
// // // //                   ),
// // // //                 ),
// // // //                 const SizedBox(height: 18),

// // // //                 if (requestGroupId != null)
// // // //                   _successDetail(
// // // //                     'Request Group',
// // // //                     '#$requestGroupId',
// // // //                   ),

// // // //                 if (requestId != null)
// // // //                   _successDetail(
// // // //                     'Request ID',
// // // //                     '$requestId',
// // // //                   ),

// // // //                 if (totalTutors != null)
// // // //                   _successDetail(
// // // //                     'Selected Tutors',
// // // //                     '$totalTutors',
// // // //                   ),

// // // //                 _successDetail('Course Plan', '$plan'),

// // // //                 if (originalWeeks != null)
// // // //                   _successDetail(
// // // //                     'Original Duration',
// // // //                     '$originalWeeks weeks',
// // // //                   ),

// // // //                 if (originalClasses != null)
// // // //                   _successDetail(
// // // //                     'Original Classes/Week',
// // // //                     '$originalClasses',
// // // //                   ),

// // // //                 if (requestedWeeks != null)
// // // //                   _successDetail(
// // // //                     'Requested Duration',
// // // //                     '$requestedWeeks weeks',
// // // //                   ),

// // // //                 if (requestedClasses != null)
// // // //                   _successDetail(
// // // //                     'Requested Classes/Week',
// // // //                     '$requestedClasses',
// // // //                   ),

// // // //                 if (totalClasses != null)
// // // //                   _successDetail(
// // // //                     'Total Course Classes',
// // // //                     '$totalClasses',
// // // //                   ),

// // // //                 if (responseStartDate != null)
// // // //                   _successDetail(
// // // //                     'Start Date',
// // // //                     '$responseStartDate',
// // // //                   ),

// // // //                 if (deadline != null)
// // // //                   _successDetail(
// // // //                     'Response Deadline',
// // // //                     '$deadline',
// // // //                   ),

// // // //                 const SizedBox(height: 14),

// // // //                 Container(
// // // //                   padding: const EdgeInsets.all(13),
// // // //                   decoration: BoxDecoration(
// // // //                     color: Colors.teal.shade50,
// // // //                     borderRadius: BorderRadius.circular(13),
// // // //                   ),
// // // //                   child: const Text(
// // // //                     'The first tutor receives your request first. '
// // // //                     'They have 2 minutes to respond before the queue proceeds.',
// // // //                     textAlign: TextAlign.center,
// // // //                     style: TextStyle(
// // // //                       color: darkPrimaryColor,
// // // //                       fontSize: 12,
// // // //                       height: 1.5,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //               ],
// // // //             ),
// // // //           ),
// // // //           actions: [
// // // //             SizedBox(
// // // //               width: double.infinity,
// // // //               child: ElevatedButton(
// // // //                 onPressed: () {
// // // //                   Navigator.pop(dialogContext);
// // // //                 },
// // // //                 style: _primaryButtonStyle(),
// // // //                 child: const Text('Done'),
// // // //               ),
// // // //             ),
// // // //           ],
// // // //         );
// // // //       },
// // // //     );
// // // //   }

// // // //   Widget _successDetail(String title, String value) {
// // // //     return Padding(
// // // //       padding: const EdgeInsets.symmetric(vertical: 5),
// // // //       child: Row(
// // // //         children: [
// // // //           Expanded(
// // // //             child: Text(
// // // //               title,
// // // //               style: const TextStyle(
// // // //                 color: Colors.black54,
// // // //                 fontSize: 12,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //           const SizedBox(width: 8),
// // // //           Flexible(
// // // //             child: Text(
// // // //               value,
// // // //               textAlign: TextAlign.end,
// // // //               style: const TextStyle(
// // // //                 fontWeight: FontWeight.bold,
// // // //                 fontSize: 12,
// // // //                 color: textColor,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // BOOKING CONFIRMATION DIALOG
// // // //   // ============================================================

  
// // // // void _showBookingDialog() {
// // // //   if (selectedSlots.isEmpty) {
// // // //     _showError('Select a tutor and time slot first.');
// // // //     return;
// // // //   }

// // // //   // Always select FullTime by default whenever dialog opens.
// // // //   String dialogLearningMode = 'FullTime';

// // // //   // Default duration unit.
// // // //   String dialogDurationUnit = 'Days';

// // // //   // Start with an empty duration.
// // // //   final learningDurationDialog = TextEditingController();

// // // //   DateTime dialogStartDate = startDate;

// // // //   showDialog(
// // // //     context: context,
// // // //     builder: (dialogContext) {
// // // //       return StatefulBuilder(
// // // //         builder: (context, setDialogState) {
// // // //           return AlertDialog(
// // // //             backgroundColor: Colors.white,
// // // //             shape: RoundedRectangleBorder(
// // // //               borderRadius: BorderRadius.circular(22),
// // // //             ),
// // // //             title: Row(
// // // //               children: [
// // // //                 Container(
// // // //                   height: 42,
// // // //                   width: 42,
// // // //                   decoration: BoxDecoration(
// // // //                     color: Colors.teal.shade50,
// // // //                     borderRadius: BorderRadius.circular(12),
// // // //                   ),
// // // //                   child: const Icon(
// // // //                     Icons.assignment_outlined,
// // // //                     color: primaryColor,
// // // //                   ),
// // // //                 ),
// // // //                 const SizedBox(width: 11),
// // // //                 const Expanded(
// // // //                   child: Text(
// // // //                     'Confirm Request',
// // // //                     style: TextStyle(
// // // //                       fontSize: 19,
// // // //                       fontWeight: FontWeight.bold,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //               ],
// // // //             ),
// // // //             content: SizedBox(
// // // //               width: double.maxFinite,
// // // //               child: SingleChildScrollView(
// // // //                 child: Column(
// // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // //                   mainAxisSize: MainAxisSize.min,
// // // //                   children: [
// // // //                     _dialogSectionTitle(
// // // //                       'Request Summary (Queue Order)',
// // // //                     ),

// // // //                     ...selectedSlots.entries
// // // //                         .toList()
// // // //                         .asMap()
// // // //                         .entries
// // // //                         .map((item) {
// // // //                       final position = item.key + 1;
// // // //                       final tutorId = item.value.key;
// // // //                       final slots = item.value.value;

// // // //                       final slotsText = slots
// // // //                           .map(
// // // //                             (slot) =>
// // // //                                 '${slot['day']} - ${slot['time']}',
// // // //                           )
// // // //                           .join('\n');

// // // //                       return _dialogInfo(
// // // //                         Icons.person_outline,
// // // //                         '#$position ${_getTutorNameById(tutorId)}\n'
// // // //                         '$slotsText',
// // // //                       );
// // // //                     }),

// // // //                     const SizedBox(height: 20),

// // // //                     _dialogSectionTitle('Course Plan'),

// // // //                     const SizedBox(height: 9),

// // // //                     _informationBox(
// // // //                       enrolledPlanType.isNotEmpty
// // // //                           ? '$enrolledPlanType Plan'
// // // //                           : 'Your Course Plan',
// // // //                       requiredSlotsPerWeek > 0
// // // //                           ? 'This plan needs exactly '
// // // //                               '$requiredSlotsPerWeek slot(s) per '
// // // //                               'week for every tutor. The plan is '
// // // //                               'fixed by your enrollment and cannot '
// // // //                               'be changed here.'
// // // //                           : 'The plan is fixed by your enrollment '
// // // //                               'and cannot be changed here.',
// // // //                       Colors.teal,
// // // //                     ),

// // // //                     const SizedBox(height: 20),

// // // //                     // _dialogSectionTitle('Course Start Date'),

// // // //                     // const SizedBox(height: 9),

// // // //                     // InkWell(
// // // //                     //   borderRadius: BorderRadius.circular(12),
// // // //                     //   onTap: () async {
// // // //                     //     final now = DateTime.now();

// // // //                     //     final today = DateTime(
// // // //                     //       now.year,
// // // //                     //       now.month,
// // // //                     //       now.day,
// // // //                     //     );

// // // //                     //     final selected = await showDatePicker(
// // // //                     //       context: dialogContext,
// // // //                     //       initialDate:
// // // //                     //           dialogStartDate.isBefore(today)
// // // //                     //               ? today
// // // //                     //               : dialogStartDate,
// // // //                     //       firstDate: today,
// // // //                     //       lastDate: DateTime(2100),
// // // //                     //       builder: (context, child) {
// // // //                     //         return Theme(
// // // //                     //           data: Theme.of(context).copyWith(
// // // //                     //             colorScheme:
// // // //                     //                 const ColorScheme.light(
// // // //                     //               primary: primaryColor,
// // // //                     //             ),
// // // //                     //           ),
// // // //                     //           child: child!,
// // // //                     //         );
// // // //                     //       },
// // // //                     //     );

// // // //                     //     if (selected != null) {
// // // //                     //       setDialogState(() {
// // // //                     //         dialogStartDate = selected;
// // // //                     //       });
// // // //                     //     }
// // // //                     //   },
// // // //                     //   child: Container(
// // // //                     //     width: double.infinity,
// // // //                     //     padding: const EdgeInsets.all(14),
// // // //                     //     decoration: BoxDecoration(
// // // //                     //       border: Border.all(
// // // //                     //         color: Colors.grey.shade300,
// // // //                     //       ),
// // // //                     //       borderRadius: BorderRadius.circular(12),
// // // //                     //     ),
// // // //                     //     child: Row(
// // // //                     //       children: [
// // // //                     //         const Icon(
// // // //                     //           Icons.date_range_outlined,
// // // //                     //           color: primaryColor,
// // // //                     //         ),
// // // //                     //         const SizedBox(width: 10),
// // // //                     //         Expanded(
// // // //                     //           child: Text(
// // // //                     //             _formatDisplayDate(dialogStartDate),
// // // //                     //             style: const TextStyle(
// // // //                     //               fontWeight: FontWeight.w600,
// // // //                     //             ),
// // // //                     //           ),
// // // //                     //         ),
// // // //                     //         const Icon(
// // // //                     //           Icons.keyboard_arrow_down,
// // // //                     //           color: Colors.grey,
// // // //                     //         ),
// // // //                     //       ],
// // // //                     //     ),
// // // //                     //   ),
// // // //                     // ),

// // // //                     const SizedBox(height: 20),

// // // //                     // _dialogSectionTitle('Learning Mode'),

// // // //                     // const SizedBox(height: 9),

// // // //                     // DropdownButtonFormField<String>(
// // // //                     //   // FullTime is ALWAYS selected initially.
// // // //                     //   value: 'FullTime',
// // // //                     //   isExpanded: true,
// // // //                     //   decoration: _inputDecoration(
// // // //                     //     'Select learning mode',
// // // //                     //     Icons.access_time,
// // // //                     //   ),
// // // //                     //   items: const [
// // // //                     //     DropdownMenuItem(
// // // //                     //       value: 'FullTime',
// // // //                     //       child: Text('Full Time'),
// // // //                     //     ),
// // // //                     //     DropdownMenuItem(
// // // //                     //       value: 'SpecificTime',
// // // //                     //       child: Text('Specific Time'),
// // // //                     //     ),
// // // //                     //   ],
// // // //                     //   onChanged: (value) {
// // // //                     //     if (value == null) return;

// // // //                     //     setDialogState(() {
// // // //                     //       dialogLearningMode = value;
// // // //                     //     });
// // // //                     //   },
// // // //                     // ),

// // // //                     // if (dialogLearningMode == 'SpecificTime') ...[
// // // //                     //   const SizedBox(height: 12),

// // // //                     //   TextField(
// // // //                     //     controller: learningDurationDialog,
// // // //                     //     keyboardType: TextInputType.number,
// // // //                     //     decoration: _inputDecoration(
// // // //                     //       'Learning duration',
// // // //                     //       Icons.timelapse,
// // // //                     //     ),
// // // //                     //   ),

// // // //                     //   const SizedBox(height: 12),

// // // //                     //   DropdownButtonFormField<String>(
// // // //                     //     value: dialogDurationUnit,
// // // //                     //     isExpanded: true,
// // // //                     //     decoration: _inputDecoration(
// // // //                     //       'Duration unit',
// // // //                     //       Icons.schedule,
// // // //                     //     ),
// // // //                     //     items: const [
// // // //                     //       DropdownMenuItem(
// // // //                     //         value: 'Days',
// // // //                     //         child: Text('Days'),
// // // //                     //       ),
// // // //                     //       DropdownMenuItem(
// // // //                     //         value: 'Weeks',
// // // //                     //         child: Text('Weeks'),
// // // //                     //       ),
// // // //                     //       DropdownMenuItem(
// // // //                     //         value: 'Months',
// // // //                     //         child: Text('Months'),
// // // //                     //       ),
// // // //                     //     ],
// // // //                     //     onChanged: (value) {
// // // //                     //       if (value == null) return;

// // // //                     //       setDialogState(() {
// // // //                     //         dialogDurationUnit = value;
// // // //                     //       });
// // // //                     //     },
// // // //                     //   ),
// // // //                     // ],
// // // //                   ],
// // // //                 ),
// // // //               ),
// // // //             ),
// // // //             actionsPadding: const EdgeInsets.fromLTRB(
// // // //               18,
// // // //               0,
// // // //               18,
// // // //               16,
// // // //             ),
// // // //             actions: [
// // // //               Row(
// // // //                 children: [
// // // //                   Expanded(
// // // //                     child: OutlinedButton(
// // // //                       onPressed: isSubmitting
// // // //                           ? null
// // // //                           : () {
// // // //                               Navigator.pop(dialogContext);
// // // //                             },
// // // //                       style: OutlinedButton.styleFrom(
// // // //                         minimumSize: const Size(0, 48),
// // // //                         foregroundColor: Colors.black54,
// // // //                         side: BorderSide(
// // // //                           color: Colors.grey.shade300,
// // // //                         ),
// // // //                         shape: RoundedRectangleBorder(
// // // //                           borderRadius: BorderRadius.circular(12),
// // // //                         ),
// // // //                       ),
// // // //                       child: const Text('Cancel'),
// // // //                     ),
// // // //                   ),

// // // //                   const SizedBox(width: 10),

// // // //                   Expanded(
// // // //                     child: ElevatedButton(
// // // //                       onPressed: isSubmitting
// // // //                           ? null
// // // //                           : () async {
// // // //                               // Save selected learning mode.
// // // //                               learningMode = dialogLearningMode;

// // // //                               learningDurationUnit =
// // // //                                   dialogDurationUnit;

// // // //                               startDate = dialogStartDate;

// // // //                               if (learningMode == 'SpecificTime') {
// // // //                                 learningDurationController.text =
// // // //                                     learningDurationDialog.text.trim();
// // // //                               } else {
// // // //                                 learningDurationController.clear();
// // // //                               }

// // // //                               Navigator.pop(dialogContext);

// // // //                               await bookClassRequest();
// // // //                             },
// // // //                       style: _primaryButtonStyle(),
// // // //                       child: const Text('Send Request'),
// // // //                     ),
// // // //                   ),
// // // //                 ],
// // // //               ),
// // // //             ],
// // // //           );
// // // //         },
// // // //       );
// // // //     },
// // // //   ).then((_) {
// // // //     learningDurationDialog.dispose();
// // // //   });
// // // // }


// // // //   // ============================================================
// // // //   // DIALOG HELPERS
// // // //   // ============================================================

// // // //   Widget _dialogSectionTitle(String title) {
// // // //     return Text(
// // // //       title,
// // // //       style: const TextStyle(
// // // //         fontWeight: FontWeight.bold,
// // // //         fontSize: 14,
// // // //         color: textColor,
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget _dialogInfo(IconData icon, String text) {
// // // //     return Container(
// // // //       width: double.infinity,
// // // //       margin: const EdgeInsets.only(top: 8),
// // // //       padding: const EdgeInsets.all(12),
// // // //       decoration: BoxDecoration(
// // // //         color: Colors.teal.shade50,
// // // //         borderRadius: BorderRadius.circular(11),
// // // //       ),
// // // //       child: Row(
// // // //         children: [
// // // //           Icon(icon, color: primaryColor, size: 19),
// // // //           const SizedBox(width: 9),
// // // //           Expanded(
// // // //             child: Text(
// // // //               text,
// // // //               style: const TextStyle(
// // // //                 color: darkPrimaryColor,
// // // //                 fontWeight: FontWeight.w600,
// // // //                 fontSize: 12,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget _informationBox(
// // // //     String title,
// // // //     String description,
// // // //     MaterialColor color,
// // // //   ) {
// // // //     return Container(
// // // //       width: double.infinity,
// // // //       padding: const EdgeInsets.all(12),
// // // //       decoration: BoxDecoration(
// // // //         color: color.shade50,
// // // //         borderRadius: BorderRadius.circular(12),
// // // //         border: Border.all(color: color.shade100),
// // // //       ),
// // // //       child: Column(
// // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // //         children: [
// // // //           Text(
// // // //             title,
// // // //             style: TextStyle(
// // // //               color: color.shade800,
// // // //               fontWeight: FontWeight.bold,
// // // //               fontSize: 12,
// // // //             ),
// // // //           ),
// // // //           const SizedBox(height: 4),
// // // //           Text(
// // // //             description,
// // // //             style: TextStyle(
// // // //               color: color.shade800,
// // // //               fontSize: 11,
// // // //               height: 1.45,
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   InputDecoration _inputDecoration(
// // // //     String hint,
// // // //     IconData icon,
// // // //   ) {
// // // //     return InputDecoration(
// // // //       hintText: hint,
// // // //       prefixIcon: Icon(icon, size: 19, color: primaryColor),
// // // //       filled: true,
// // // //       fillColor: Colors.grey.shade50,
// // // //       border: OutlineInputBorder(
// // // //         borderRadius: BorderRadius.circular(12),
// // // //         borderSide: BorderSide(color: Colors.grey.shade300),
// // // //       ),
// // // //       enabledBorder: OutlineInputBorder(
// // // //         borderRadius: BorderRadius.circular(12),
// // // //         borderSide: BorderSide(color: Colors.grey.shade300),
// // // //       ),
// // // //       focusedBorder: OutlineInputBorder(
// // // //         borderRadius: BorderRadius.circular(12),
// // // //         borderSide: const BorderSide(
// // // //           color: primaryColor,
// // // //           width: 1.5,
// // // //         ),
// // // //       ),
// // // //       contentPadding: const EdgeInsets.symmetric(
// // // //         horizontal: 12,
// // // //         vertical: 14,
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // BUTTON STYLE
// // // //   // ============================================================

// // // //   ButtonStyle _primaryButtonStyle() {
// // // //     return ElevatedButton.styleFrom(
// // // //       backgroundColor: primaryColor,
// // // //       foregroundColor: Colors.white,
// // // //       disabledBackgroundColor: Colors.grey.shade400,
// // // //       elevation: 0,
// // // //       minimumSize: const Size(double.infinity, 48),
// // // //       shape: RoundedRectangleBorder(
// // // //         borderRadius: BorderRadius.circular(12),
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // ERROR MESSAGE
// // // //   // ============================================================

// // // //   void _showError(String message) {
// // // //     if (!mounted) return;

// // // //     ScaffoldMessenger.of(context)
// // // //       ..hideCurrentSnackBar()
// // // //       ..showSnackBar(
// // // //         SnackBar(
// // // //           content: Text(message),
// // // //           backgroundColor: Colors.red.shade700,
// // // //           behavior: SnackBarBehavior.floating,
// // // //           duration: const Duration(seconds: 4),
// // // //         ),
// // // //       );
// // // //   }

// // // //   // ============================================================
// // // //   // MAIN SCREEN
// // // //   // ============================================================

// // // //   @override
// // // //   Widget build(BuildContext context) {
// // // //     return Scaffold(
// // // //       backgroundColor: backgroundColor,
// // // //       appBar: AppBar(
// // // //         elevation: 0,
// // // //         backgroundColor: Colors.white,
// // // //         foregroundColor: textColor,
// // // //         centerTitle: true,
// // // //         title: Column(
// // // //           children: [
// // // //             const Text(
// // // //               'FIND YOUR TUTOR',
// // // //               style: TextStyle(
// // // //                 color: primaryColor,
// // // //                 fontSize: 10,
// // // //                 fontWeight: FontWeight.bold,
// // // //                 letterSpacing: 1.5,
// // // //               ),
// // // //             ),
// // // //             const SizedBox(height: 3),
// // // //             Text(
// // // //               widget.courseName,
// // // //               maxLines: 1,
// // // //               overflow: TextOverflow.ellipsis,
// // // //               style: const TextStyle(
// // // //                 fontSize: 17,
// // // //                 fontWeight: FontWeight.bold,
// // // //                 color: textColor,
// // // //               ),
// // // //             ),
// // // //           ],
// // // //         ),
// // // //       ),
// // // //       body: Column(
// // // //         children: [
// // // //           // SEARCH AND SORTING
// // // //           Container(
// // // //             color: Colors.white,
// // // //             padding: const EdgeInsets.fromLTRB(16, 10, 16, 15),
// // // //             child: Column(
// // // //               children: [
// // // //                 TextField(
// // // //                   controller: searchController,
// // // //                   decoration: InputDecoration(
// // // //                     hintText: 'Search tutor by name or institute...',
// // // //                     prefixIcon: const Icon(
// // // //                       Icons.search,
// // // //                       color: primaryColor,
// // // //                     ),
// // // //                     filled: true,
// // // //                     fillColor: backgroundColor,
// // // //                     border: OutlineInputBorder(
// // // //                       borderRadius: BorderRadius.circular(13),
// // // //                       borderSide: BorderSide.none,
// // // //                     ),
// // // //                     contentPadding: const EdgeInsets.symmetric(
// // // //                       vertical: 13,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //                 const SizedBox(height: 11),
// // // //                 Row(
// // // //                   children: [
// // // //                     const Icon(
// // // //                       Icons.sort,
// // // //                       color: primaryColor,
// // // //                       size: 20,
// // // //                     ),
// // // //                     const SizedBox(width: 8),
// // // //                     const Text(
// // // //                       'Sort by',
// // // //                       style: TextStyle(
// // // //                         fontWeight: FontWeight.w600,
// // // //                         fontSize: 13,
// // // //                       ),
// // // //                     ),
// // // //                     const SizedBox(width: 12),
// // // //                     Expanded(
// // // //                       child: DropdownButtonFormField<String>(
// // // //                         value: sortBy,
// // // //                         isExpanded: true,
// // // //                         decoration: InputDecoration(
// // // //                           contentPadding:
// // // //                               const EdgeInsets.symmetric(
// // // //                             horizontal: 12,
// // // //                             vertical: 5,
// // // //                           ),
// // // //                           filled: true,
// // // //                           fillColor: backgroundColor,
// // // //                           border: OutlineInputBorder(
// // // //                             borderRadius: BorderRadius.circular(10),
// // // //                             borderSide: BorderSide.none,
// // // //                           ),
// // // //                         ),
// // // //                         items: const [
// // // //                           DropdownMenuItem(
// // // //                             value: 'feedback',
// // // //                             child: Text('Feedback'),
// // // //                           ),
// // // //                           DropdownMenuItem(
// // // //                             value: 'institute',
// // // //                             child: Text('Institute'),
// // // //                           ),
// // // //                           DropdownMenuItem(
// // // //                             value: 'grade',
// // // //                             child: Text('Grade'),
// // // //                           ),
// // // //                           DropdownMenuItem(
// // // //                             value: 'fee',
// // // //                             child: Text('Lowest Fee'),
// // // //                           ),
// // // //                         ],
// // // //                         onChanged: isLoading ? null : _changeSort,
// // // //                       ),
// // // //                     ),
// // // //                   ],
// // // //                 ),
// // // //               ],
// // // //             ),
// // // //           ),

// // // //           // SELECTED TUTORS SUMMARY
// // // //           if (selectedSlots.isNotEmpty)
// // // //             Container(
// // // //               width: double.infinity,
// // // //               margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
// // // //               padding: const EdgeInsets.all(13),
// // // //               decoration: BoxDecoration(
// // // //                 color: Colors.teal.shade50,
// // // //                 borderRadius: BorderRadius.circular(13),
// // // //                 border: Border.all(color: Colors.teal.shade100),
// // // //               ),
// // // //               child: Column(
// // // //                 crossAxisAlignment: CrossAxisAlignment.start,
// // // //                 children: [
// // // //                   Row(
// // // //                     children: [
// // // //                       const Icon(
// // // //                         Icons.event_available,
// // // //                         color: primaryColor,
// // // //                       ),
// // // //                       const SizedBox(width: 10),
// // // //                       Expanded(
// // // //                         child: Text(
// // // //                           '${selectedSlots.length} tutor(s) selected',
// // // //                           style: const TextStyle(
// // // //                             fontWeight: FontWeight.bold,
// // // //                             color: darkPrimaryColor,
// // // //                             fontSize: 12,
// // // //                           ),
// // // //                         ),
// // // //                       ),
// // // //                       TextButton(
// // // //                         onPressed: _clearSelection,
// // // //                         child: const Text(
// // // //                           'Clear',
// // // //                           style: TextStyle(color: primaryColor),
// // // //                         ),
// // // //                       ),
// // // //                     ],
// // // //                   ),
// // // //                   ...selectedSlots.entries
// // // //                       .toList()
// // // //                       .asMap()
// // // //                       .entries
// // // //                       .map((item) {
// // // //                     final position = item.key + 1;
// // // //                     final tutorId = item.value.key;
// // // //                     final slots = item.value.value;

// // // //                     final String slotsText = slots
// // // //                         .map(
// // // //                           (slot) =>
// // // //                               '${slot['day']} ${slot['time']}',
// // // //                         )
// // // //                         .join(', ');

// // // //                     return Padding(
// // // //                       padding: const EdgeInsets.only(top: 4),
// // // //                       child: Row(
// // // //                         children: [
// // // //                           Expanded(
// // // //                             child: Text(
// // // //                               '#$position  ${_getTutorNameById(tutorId)} | '
// // // //                               '$slotsText',
// // // //                               style: const TextStyle(
// // // //                                 fontSize: 11,
// // // //                                 color: darkPrimaryColor,
// // // //                               ),
// // // //                             ),
// // // //                           ),
// // // //                           InkWell(
// // // //                             onTap: () => _removeTutor(tutorId),
// // // //                             child: const Icon(
// // // //                               Icons.close,
// // // //                               size: 16,
// // // //                               color: Colors.black45,
// // // //                             ),
// // // //                           ),
// // // //                         ],
// // // //                       ),
// // // //                     );
// // // //                   }),
// // // //                 ],
// // // //               ),
// // // //             ),

// // // //           // INSTRUCTIONS
// // // //           Padding(
// // // //             padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
// // // //             child: Row(
// // // //               children: [
// // // //                 const Icon(
// // // //                   Icons.info_outline,
// // // //                   size: 17,
// // // //                   color: Colors.grey,
// // // //                 ),
// // // //                 const SizedBox(width: 7),
// // // //                 const Expanded(
// // // //                   child: Text(
// // // //                     'Select a time slot on each tutor you want. '
// // // //                     'You can choose multiple tutors, each with their own day and time. '
// // // //                     'The first selected tutor gets your request first.',
// // // //                     style: TextStyle(
// // // //                       color: Colors.black54,
// // // //                       fontSize: 11,
// // // //                       height: 1.4,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //               ],
// // // //             ),
// // // //           ),

// // // //           // TUTOR LIST
// // // //           Expanded(
// // // //             child: isLoading
// // // //                 ? const Center(
// // // //                     child: CircularProgressIndicator(
// // // //                       color: primaryColor,
// // // //                     ),
// // // //                   )
// // // //                 : filteredTutors.isEmpty
// // // //                     ? _buildEmptyView()
// // // //                     : RefreshIndicator(
// // // //                         color: primaryColor,
// // // //                         onRefresh: fetchTutors,
// // // //                         child: ListView.builder(
// // // //                           padding: const EdgeInsets.fromLTRB(
// // // //                             16,
// // // //                             8,
// // // //                             16,
// // // //                             20,
// // // //                           ),
// // // //                           itemCount: filteredTutors.length,
// // // //                           itemBuilder: (context, index) {
// // // //                             return _buildTutorCard(
// // // //                               filteredTutors[index],
// // // //                             );
// // // //                           },
// // // //                         ),
// // // //                       ),
// // // //           ),
// // // //         ],
// // // //       ),

// // // //       // BOTTOM REQUEST BUTTON
// // // //       bottomNavigationBar: selectedSlots.isNotEmpty
// // // //           ? SafeArea(
// // // //               child: Container(
// // // //                 padding: const EdgeInsets.all(14),
// // // //                 decoration: BoxDecoration(
// // // //                   color: Colors.white,
// // // //                   boxShadow: [
// // // //                     BoxShadow(
// // // //                       color: Colors.black.withOpacity(0.06),
// // // //                       blurRadius: 12,
// // // //                       offset: const Offset(0, -3),
// // // //                     ),
// // // //                   ],
// // // //                 ),
// // // //                 child: ElevatedButton.icon(
// // // //                   onPressed:
// // // //                       isSubmitting ? null : _showBookingDialog,
// // // //                   icon: const Icon(Icons.send_rounded),
// // // //                   label: Text(
// // // //                     'Continue with ${selectedSlots.length} Tutor(s)',
// // // //                   ),
// // // //                   style: _primaryButtonStyle(),
// // // //                 ),
// // // //               ),
// // // //             )
// // // //           : null,
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // EMPTY / ERROR VIEW
// // // //   // ============================================================

// // // //   Widget _buildEmptyView() {
// // // //     final hasError = errorMessage.isNotEmpty;

// // // //     return Center(
// // // //       child: Padding(
// // // //         padding: const EdgeInsets.all(25),
// // // //         child: Column(
// // // //           mainAxisAlignment: MainAxisAlignment.center,
// // // //           children: [
// // // //             Container(
// // // //               height: 90,
// // // //               width: 90,
// // // //               decoration: BoxDecoration(
// // // //                 color: Colors.grey.shade100,
// // // //                 shape: BoxShape.circle,
// // // //               ),
// // // //               child: Icon(
// // // //                 hasError
// // // //                     ? Icons.location_off_outlined
// // // //                     : Icons.person_search_outlined,
// // // //                 size: 43,
// // // //                 color: Colors.grey.shade400,
// // // //               ),
// // // //             ),
// // // //             const SizedBox(height: 17),
// // // //             Text(
// // // //               hasError ? 'Unable to Load Tutors' : 'No Tutors Found',
// // // //               style: const TextStyle(
// // // //                 fontSize: 17,
// // // //                 fontWeight: FontWeight.bold,
// // // //                 color: textColor,
// // // //               ),
// // // //             ),
// // // //             const SizedBox(height: 8),
// // // //             Text(
// // // //               hasError
// // // //                   ? errorMessage
// // // //                   : 'No tutors are currently available for this course.',
// // // //               textAlign: TextAlign.center,
// // // //               style: const TextStyle(
// // // //                 color: Colors.black54,
// // // //                 fontSize: 13,
// // // //                 height: 1.5,
// // // //               ),
// // // //             ),
// // // //             const SizedBox(height: 20),
// // // //             ElevatedButton.icon(
// // // //               onPressed: fetchTutors,
// // // //               icon: const Icon(Icons.refresh),
// // // //               label: const Text('Try Again'),
// // // //               style: ElevatedButton.styleFrom(
// // // //                 backgroundColor: primaryColor,
// // // //                 foregroundColor: Colors.white,
// // // //                 padding: const EdgeInsets.symmetric(
// // // //                   horizontal: 22,
// // // //                   vertical: 12,
// // // //                 ),
// // // //                 shape: RoundedRectangleBorder(
// // // //                   borderRadius: BorderRadius.circular(11),
// // // //                 ),
// // // //               ),
// // // //             ),
// // // //           ],
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // TUTOR CARD
// // // //   // ============================================================

// // // //   Widget _buildTutorCard(dynamic tutor) {
// // // //     if (tutor is! Map) {
// // // //       return const SizedBox.shrink();
// // // //     }

// // // //     final tutorId = _getTutorId(tutor);
// // // //     final tutorName = _getTutorName(tutor);

// // // //     final initials = tutorName
// // // //         .trim()
// // // //         .split(RegExp(r'\s+'))
// // // //         .where((word) => word.isNotEmpty)
// // // //         .map((word) => word[0])
// // // //         .take(2)
// // // //         .join()
// // // //         .toUpperCase();

// // // //     final rating = _getRating(tutor);
// // // //     final reviews = _getReviewCount(tutor);
// // // //     final distance = _getDistance(tutor);

// // // //     final grade = _getGrade(tutor);
// // // //     final institute = _getInstitute(tutor);
// // // //     final price = _getHourlyPrice(tutor);
// // // //     final location = _getLocation(tutor);

// // // //     final slots = _getSlots(tutor);

// // // //     final isSelected =
// // // //         tutorId != null && selectedSlots.containsKey(tutorId);

// // // //     final selectedSlotsOfTutor =
// // // //         isSelected ? selectedSlots[tutorId] : null;

// // // //     final teachers = _getPreviousTeachers(tutor);
// // // //     final languages = _getProgrammingLanguages(tutor);
// // // //     final labCompleted = _getLabCompleted(tutor);

// // // //     // NOTE: no "tutorId!" and no "tutorId == null" here —
// // // //     // the analyzer promotes tutorId through the isSelected
// // // //     // boolean, so both would be flagged. indexWhere()
// // // //     // compares safely under every analyzer version and
// // // //     // keeps the badge null unless the tutor is selected.
// // // //     final selectionNumber = isSelected
// // // //         ? selectedSlots.keys.toList().indexWhere((id) => id == tutorId) + 1
// // // //         : null;

// // // //     return Container(
// // // //       margin: const EdgeInsets.only(bottom: 16),
// // // //       padding: const EdgeInsets.all(16),
// // // //       decoration: BoxDecoration(
// // // //         color: Colors.white,
// // // //         borderRadius: BorderRadius.circular(18),
// // // //         border: Border.all(
// // // //           color: isSelected
// // // //               ? primaryColor
// // // //               : Colors.grey.shade200,
// // // //           width: isSelected ? 1.6 : 1,
// // // //         ),
// // // //         boxShadow: [
// // // //           BoxShadow(
// // // //             color: Colors.black.withOpacity(0.035),
// // // //             blurRadius: 12,
// // // //             offset: const Offset(0, 4),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //       child: Column(
// // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // //         children: [
// // // //           // TUTOR HEADER
// // // //           Row(
// // // //             children: [
// // // //               Container(
// // // //                 height: 52,
// // // //                 width: 52,
// // // //                 decoration: BoxDecoration(
// // // //                   color: Colors.teal.shade50,
// // // //                   borderRadius: BorderRadius.circular(14),
// // // //                 ),
// // // //                 child: Center(
// // // //                   child: Text(
// // // //                     initials.isEmpty ? 'T' : initials,
// // // //                     style: const TextStyle(
// // // //                       fontSize: 18,
// // // //                       fontWeight: FontWeight.bold,
// // // //                       color: primaryColor,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //               ),
// // // //               const SizedBox(width: 11),
// // // //               Expanded(
// // // //                 child: Column(
// // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // //                   children: [
// // // //                     Text(
// // // //                       tutorName,
// // // //                       maxLines: 1,
// // // //                       overflow: TextOverflow.ellipsis,
// // // //                       style: const TextStyle(
// // // //                         fontSize: 16,
// // // //                         fontWeight: FontWeight.bold,
// // // //                         color: textColor,
// // // //                       ),
// // // //                     ),
// // // //                     const SizedBox(height: 5),
// // // //                     Row(
// // // //                       children: [
// // // //                         const Icon(
// // // //                           Icons.star_rounded,
// // // //                           color: Colors.amber,
// // // //                           size: 17,
// // // //                         ),
// // // //                         const SizedBox(width: 4),
// // // //                         Text(
// // // //                           '${rating.toStringAsFixed(1)} ($reviews reviews)',
// // // //                           style: const TextStyle(
// // // //                             fontSize: 11,
// // // //                             color: Colors.black54,
// // // //                             fontWeight: FontWeight.w600,
// // // //                           ),
// // // //                         ),
// // // //                       ],
// // // //                     ),
// // // //                   ],
// // // //                 ),
// // // //               ),
// // // //               if (selectionNumber != null)
// // // //                 Container(
// // // //                   padding: const EdgeInsets.symmetric(
// // // //                     horizontal: 9,
// // // //                     vertical: 6,
// // // //                   ),
// // // //                   decoration: BoxDecoration(
// // // //                     color: primaryColor,
// // // //                     borderRadius: BorderRadius.circular(9),
// // // //                   ),
// // // //                   child: Text(
// // // //                     '#$selectionNumber',
// // // //                     style: const TextStyle(
// // // //                       color: Colors.white,
// // // //                       fontSize: 12,
// // // //                       fontWeight: FontWeight.bold,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //             ],
// // // //           ),

// // // //           if (isSelected &&
// // // //               selectedSlotsOfTutor != null &&
// // // //               selectedSlotsOfTutor.isNotEmpty) ...[
// // // //             const SizedBox(height: 10),
// // // //             _statusLabel(
// // // //               'Selected: '
// // // //               '${selectedSlotsOfTutor.map((slot) => '${slot['day']} ${slot['time']}').join(', ')}'
// // // //               ' — queue position $selectionNumber',
// // // //               Icons.check_circle,
// // // //               Colors.green,
// // // //             ),
// // // //           ],

// // // //           const SizedBox(height: 15),

// // // //           // LOCATION
// // // //           Row(
// // // //             children: [
// // // //               const Icon(
// // // //                 Icons.location_on_outlined,
// // // //                 size: 17,
// // // //                 color: primaryColor,
// // // //               ),
// // // //               const SizedBox(width: 6),
// // // //               Expanded(
// // // //                 child: Text(
// // // //                   location,
// // // //                   maxLines: 2,
// // // //                   overflow: TextOverflow.ellipsis,
// // // //                   style: const TextStyle(
// // // //                     fontSize: 12,
// // // //                     color: Colors.black54,
// // // //                   ),
// // // //                 ),
// // // //               ),
// // // //               const Icon(
// // // //                 Icons.near_me_outlined,
// // // //                 size: 15,
// // // //                 color: Colors.grey,
// // // //               ),
// // // //               const SizedBox(width: 4),
// // // //               Text(
// // // //                 '${distance.toStringAsFixed(2)} km',
// // // //                 style: const TextStyle(
// // // //                   fontSize: 11,
// // // //                   color: Colors.black54,
// // // //                 ),
// // // //               ),
// // // //             ],
// // // //           ),

// // // //           const SizedBox(height: 14),

// // // //           _buildDetailRow(
// // // //             Icons.school_outlined,
// // // //             'Grade',
// // // //             grade,
// // // //           ),

// // // //           _buildDetailRow(
// // // //             Icons.account_balance_outlined,
// // // //             'Institute',
// // // //             institute,
// // // //           ),

// // // //           _buildDetailRow(
// // // //             Icons.payments_outlined,
// // // //             'Hourly Fee',
// // // //             price,
// // // //             valueColor: primaryColor,
// // // //           ),

// // // //           const SizedBox(height: 15),

// // // //           // PREVIOUS TEACHERS
// // // //           _buildSectionHeading(
// // // //             Icons.person_search_outlined,
// // // //             'Previously Studied Under',
// // // //           ),

// // // //           const SizedBox(height: 9),

// // // //           if (teachers.isEmpty)
// // // //             _emptyDetail(
// // // //               'No previous teacher information provided.',
// // // //             )
// // // //           else
// // // //             ...teachers.map((teacher) {
// // // //               if (teacher is! Map) {
// // // //                 return const SizedBox.shrink();
// // // //               }

// // // //               final name = _displayValue(
// // // //                 teacher['teacher_name'],
// // // //                 'Unknown Teacher',
// // // //               );

// // // //               final teacherInstitute = _displayValue(
// // // //                 teacher['institute'],
// // // //               );

// // // //               final year = _displayValue(
// // // //                 teacher['study_year'],
// // // //               );

// // // //               final description = _displayValue(
// // // //                 teacher['description'],
// // // //                 '',
// // // //               );

// // // //               return Container(
// // // //                 width: double.infinity,
// // // //                 margin: const EdgeInsets.only(bottom: 7),
// // // //                 padding: const EdgeInsets.all(11),
// // // //                 decoration: BoxDecoration(
// // // //                   color: Colors.grey.shade50,
// // // //                   borderRadius: BorderRadius.circular(10),
// // // //                 ),
// // // //                 child: Column(
// // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // //                   children: [
// // // //                     Text(
// // // //                       name,
// // // //                       style: const TextStyle(
// // // //                         fontSize: 13,
// // // //                         fontWeight: FontWeight.bold,
// // // //                       ),
// // // //                     ),
// // // //                     const SizedBox(height: 4),
// // // //                     Text(
// // // //                       'Institute: $teacherInstitute',
// // // //                       style: const TextStyle(
// // // //                         fontSize: 11,
// // // //                         color: Colors.black54,
// // // //                       ),
// // // //                     ),
// // // //                     if (year != 'Not provided')
// // // //                       Text(
// // // //                         'Study year: $year',
// // // //                         style: const TextStyle(
// // // //                           fontSize: 11,
// // // //                           color: Colors.black54,
// // // //                         ),
// // // //                       ),
// // // //                     if (description.isNotEmpty)
// // // //                       Text(
// // // //                         'Details: $description',
// // // //                         style: const TextStyle(
// // // //                           fontSize: 11,
// // // //                           color: Colors.black54,
// // // //                         ),
// // // //                       ),
// // // //                   ],
// // // //                 ),
// // // //               );
// // // //             }),

// // // //           const SizedBox(height: 12),

// // // //           // LAB STATUS
// // // //           _buildSectionHeading(
// // // //             Icons.science_outlined,
// // // //             'Course Lab',
// // // //           ),

// // // //           const SizedBox(height: 8),

// // // //           _statusLabel(
// // // //             labCompleted
// // // //                 ? 'Lab Completed'
// // // //                 : 'Lab Not Completed / Not Confirmed',
// // // //             labCompleted
// // // //                 ? Icons.check_circle
// // // //                 : Icons.info_outline,
// // // //             labCompleted ? Colors.green : Colors.orange,
// // // //           ),

// // // //           const SizedBox(height: 15),

// // // //           // PROGRAMMING LANGUAGES
// // // //           _buildSectionHeading(
// // // //             Icons.code,
// // // //             'Programming Languages',
// // // //           ),

// // // //           const SizedBox(height: 8),

// // // //           if (languages.isEmpty)
// // // //             _emptyDetail(
// // // //               'No programming languages provided for this course.',
// // // //             )
// // // //           else
// // // //             Wrap(
// // // //               spacing: 7,
// // // //               runSpacing: 7,
// // // //               children: languages.map((language) {
// // // //                 final name = language is Map
// // // //                     ? _displayValue(
// // // //                         language['language_name'],
// // // //                         'Unknown',
// // // //                       )
// // // //                     : language.toString();

// // // //                 return Container(
// // // //                   padding: const EdgeInsets.symmetric(
// // // //                     horizontal: 11,
// // // //                     vertical: 7,
// // // //                   ),
// // // //                   decoration: BoxDecoration(
// // // //                     color: Colors.deepPurple.shade50,
// // // //                     borderRadius: BorderRadius.circular(20),
// // // //                   ),
// // // //                   child: Text(
// // // //                     name,
// // // //                     style: TextStyle(
// // // //                       color: Colors.deepPurple.shade700,
// // // //                       fontSize: 12,
// // // //                       fontWeight: FontWeight.w600,
// // // //                     ),
// // // //                   ),
// // // //                 );
// // // //               }).toList(),
// // // //             ),

// // // //           const SizedBox(height: 17),

// // // //           // AVAILABLE SLOTS
// // // //           _buildSectionHeading(
// // // //             Icons.schedule,
// // // //             'Available Time Slots',
// // // //           ),

// // // //           const SizedBox(height: 10),

// // // //           if (slots.isEmpty)
// // // //             _emptyDetail('No available time slots.')
// // // //           else
// // // //             ...slots.map((slot) {
// // // //               return _buildAvailableSlot(
// // // //                 tutorId: tutorId,
// // // //                 day: slot['day'].toString(),
// // // //                 time: slot['time'].toString(),
// // // //               );
// // // //             }),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // SECTION HEADING
// // // //   // ============================================================

// // // //   Widget _buildSectionHeading(
// // // //     IconData icon,
// // // //     String title,
// // // //   ) {
// // // //     return Row(
// // // //       children: [
// // // //         Icon(
// // // //           icon,
// // // //           color: primaryColor,
// // // //           size: 18,
// // // //         ),
// // // //         const SizedBox(width: 7),
// // // //         Text(
// // // //           title,
// // // //           style: const TextStyle(
// // // //             fontWeight: FontWeight.bold,
// // // //             fontSize: 13,
// // // //             color: textColor,
// // // //           ),
// // // //         ),
// // // //       ],
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // DETAIL ROW
// // // //   // ============================================================

// // // //   Widget _buildDetailRow(
// // // //     IconData icon,
// // // //     String title,
// // // //     String value, {
// // // //     Color? valueColor,
// // // //   }) {
// // // //     return Container(
// // // //       margin: const EdgeInsets.only(bottom: 7),
// // // //       padding: const EdgeInsets.symmetric(
// // // //         horizontal: 11,
// // // //         vertical: 10,
// // // //       ),
// // // //       decoration: BoxDecoration(
// // // //         color: Colors.grey.shade50,
// // // //         borderRadius: BorderRadius.circular(10),
// // // //       ),
// // // //       child: Row(
// // // //         children: [
// // // //           Icon(
// // // //             icon,
// // // //             size: 18,
// // // //             color: primaryColor,
// // // //           ),
// // // //           const SizedBox(width: 9),
// // // //           SizedBox(
// // // //             width: 75,
// // // //             child: Text(
// // // //               title,
// // // //               style: const TextStyle(
// // // //                 fontSize: 12,
// // // //                 color: Colors.black54,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //           const SizedBox(width: 6),
// // // //           Expanded(
// // // //             child: Text(
// // // //               value,
// // // //               textAlign: TextAlign.end,
// // // //               style: TextStyle(
// // // //                 fontSize: 12,
// // // //                 fontWeight: FontWeight.bold,
// // // //                 color: valueColor ?? textColor,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // STATUS LABEL
// // // //   // ============================================================

// // // //   Widget _statusLabel(
// // // //     String title,
// // // //     IconData icon,
// // // //     Color color,
// // // //   ) {
// // // //     return Container(
// // // //       padding: const EdgeInsets.symmetric(
// // // //         horizontal: 10,
// // // //         vertical: 7,
// // // //       ),
// // // //       decoration: BoxDecoration(
// // // //         color: color.withOpacity(0.09),
// // // //         borderRadius: BorderRadius.circular(8),
// // // //       ),
// // // //       child: Row(
// // // //         mainAxisSize: MainAxisSize.min,
// // // //         children: [
// // // //           Icon(icon, size: 15, color: color),
// // // //           const SizedBox(width: 6),
// // // //           Flexible(
// // // //             child: Text(
// // // //               title,
// // // //               style: TextStyle(
// // // //                 fontSize: 11,
// // // //                 color: color,
// // // //                 fontWeight: FontWeight.w600,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // EMPTY DETAIL
// // // //   // ============================================================

// // // //   Widget _emptyDetail(String message) {
// // // //     return Container(
// // // //       width: double.infinity,
// // // //       padding: const EdgeInsets.all(10),
// // // //       decoration: BoxDecoration(
// // // //         color: Colors.grey.shade50,
// // // //         borderRadius: BorderRadius.circular(9),
// // // //       ),
// // // //       child: Text(
// // // //         message,
// // // //         style: const TextStyle(
// // // //           fontSize: 11,
// // // //           color: Colors.grey,
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // AVAILABLE SLOT (PER TUTOR)
// // // //   // ============================================================

// // // //   Widget _buildAvailableSlot({
// // // //     required int? tutorId,
// // // //     required String day,
// // // //     required String time,
// // // //   }) {
// // // //     final isSelected = tutorId != null &&
// // // //         _isSlotSelected(tutorId, day, time);

// // // //     return Container(
// // // //       margin: const EdgeInsets.only(bottom: 8),
// // // //       padding: const EdgeInsets.symmetric(
// // // //         horizontal: 10,
// // // //         vertical: 9,
// // // //       ),
// // // //       decoration: BoxDecoration(
// // // //         color: isSelected
// // // //             ? Colors.teal.shade50
// // // //             : Colors.grey.shade50,
// // // //         borderRadius: BorderRadius.circular(11),
// // // //         border: Border.all(
// // // //           color: isSelected
// // // //               ? primaryColor
// // // //               : Colors.grey.shade200,
// // // //         ),
// // // //       ),
// // // //       child: Row(
// // // //         children: [
// // // //           const Icon(
// // // //             Icons.calendar_today_outlined,
// // // //             size: 15,
// // // //             color: primaryColor,
// // // //           ),
// // // //           const SizedBox(width: 7),
// // // //           Expanded(
// // // //             flex: 3,
// // // //             child: Text(
// // // //               day,
// // // //               style: const TextStyle(
// // // //                 fontSize: 12,
// // // //                 fontWeight: FontWeight.w600,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //           const Icon(
// // // //             Icons.access_time,
// // // //             size: 15,
// // // //             color: primaryColor,
// // // //           ),
// // // //           const SizedBox(width: 6),
// // // //           Expanded(
// // // //             flex: 4,
// // // //             child: Text(
// // // //               time,
// // // //               style: const TextStyle(
// // // //                 fontSize: 11,
// // // //                 fontWeight: FontWeight.w600,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //           const SizedBox(width: 5),
// // // //           SizedBox(
// // // //             height: 34,
// // // //             child: ElevatedButton(
// // // //               onPressed: tutorId == null
// // // //                   ? null
// // // //                   : () => _toggleSlot(tutorId, day, time),
// // // //               style: ElevatedButton.styleFrom(
// // // //                 backgroundColor: isSelected
// // // //                     ? darkPrimaryColor
// // // //                     : primaryColor,
// // // //                 foregroundColor: Colors.white,
// // // //                 elevation: 0,
// // // //                 padding: const EdgeInsets.symmetric(
// // // //                   horizontal: 11,
// // // //                 ),
// // // //                 shape: RoundedRectangleBorder(
// // // //                   borderRadius: BorderRadius.circular(8),
// // // //                 ),
// // // //               ),
// // // //               child: Text(
// // // //                 isSelected ? 'Selected' : 'Select',
// // // //                 style: const TextStyle(fontSize: 10),
// // // //               ),
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }
// // // // }

























// // // // import 'dart:convert';
// // // // import 'package:flutter/material.dart';
// // // // import 'package:house_of_tutor/services/api_client.dart';
// // // // import 'package:house_of_tutor/services/auth_store.dart';

// // // // class StudentFindTutor extends StatefulWidget {
// // // //   final int courseId;
// // // //   final String courseName;
// // // //   final double? userLat;
// // // //   final double? userLng;
// // // //   final int? recommendedTutorId;

// // // //   const StudentFindTutor({
// // // //     super.key,
// // // //     required this.courseId,
// // // //     required this.courseName,
// // // //     this.userLat,
// // // //     this.userLng,
// // // //     this.recommendedTutorId,
// // // //   });

// // // //   @override
// // // //   State<StudentFindTutor> createState() => _StudentFindTutorState();
// // // // }

// // // // class _StudentFindTutorState extends State<StudentFindTutor> {
// // // //   // ============================================================
// // // //   // COLORS
// // // //   // ============================================================

// // // //   static const Color primaryColor = Color(0xFF1E8E7E);
// // // //   static const Color darkPrimaryColor = Color(0xFF176B60);
// // // //   static const Color backgroundColor = Color(0xFFF4F6F8);
// // // //   static const Color textColor = Color(0xFF263238);

// // // //   // ============================================================
// // // //   // STATE
// // // //   // ============================================================

// // // //   bool isLoading = true;
// // // //   bool isSubmitting = false;

// // // //   List<dynamic> tutorsList = [];
// // // //   List<dynamic> filteredTutors = [];

// // // //   String errorMessage = '';
// // // //   String sortBy = 'feedback';
// // // //   // Advanced tutor filters (values are applied together with name search).
// // // //   double? minRating, minFee, maxFee;
// // // //   int? minExperience;
// // // //   String qualificationFilter = '';
// // // //   bool labOnly = false;
// // // //   double? maxDistance;
// // // //   final maxDistanceController = TextEditingController();
// // // //   final minRatingController = TextEditingController();
// // // //   final minFeeController = TextEditingController();
// // // //   final maxFeeController = TextEditingController();
// // // //   final experienceController = TextEditingController();
// // // //   final qualificationController = TextEditingController();

// // // //   final TextEditingController searchController =
// // // //       TextEditingController();

// // // //   final TextEditingController learningDurationController =
// // // //       TextEditingController();

// // // //   // Each tutor has its OWN selected weekly slots.
// // // //   // Key = tutorId, Value = list of {'day': ..., 'time': ...}
// // // //   // The enrolled course plan decides how many slots per week
// // // //   // each tutor needs (Normal = 1, Fast Track 8w/2 = 2, Fast
// // // //   // Track 4w/4 = 4). The backend rejects the request when a
// // // //   // tutor does not have exactly that many slots.
// // // //   // Map literal is a LinkedHashMap, so selection order
// // // //   // (queue order) is preserved.
// // // //   final Map<int, List<Map<String, String>>> selectedSlots =
// // // //       <int, List<Map<String, String>>>{};

// // // //   // Filled from the search response wrapper (plan_type /
// // // //   // required_slots_per_week) so the dialog and the pre-submit
// // // //   // check can enforce the enrolled plan. The backend takes
// // // //   // the plan from the student's enrollment, NOT from the
// // // //   // request body, so there is no plan selector anymore.
// // // //   String enrolledPlanType = '';
// // // //   int requiredSlotsPerWeek = 0;

// // // //   String learningMode = 'FullTime';
// // // //   String learningDurationUnit = 'Days';

// // // //   DateTime startDate = DateTime.now();

// // // //   @override
// // // //   void initState() {
// // // //     super.initState();
// // // //     searchController.addListener(_filterTutors);
// // // //     fetchTutors();
// // // //   }

// // // //   @override
// // // //   void dispose() {
// // // //     searchController.dispose();
// // // //     learningDurationController.dispose();
// // // //     minRatingController.dispose();
// // // //     minFeeController.dispose();
// // // //     maxFeeController.dispose();
// // // //     experienceController.dispose();
// // // //     qualificationController.dispose();
// // // //     maxDistanceController.dispose();
// // // //     super.dispose();
// // // //   }

// // // //   // ============================================================
// // // //   // LOCATION
// // // //   // ============================================================

// // // //   bool _isValidLatitude(double value) =>
// // // //       value >= -90 && value <= 90;

// // // //   bool _isValidLongitude(double value) =>
// // // //       value >= -180 && value <= 180;

// // // //   Future<Map<String, double>?> _getUserLocation() async {
// // // //     if (widget.userLat != null &&
// // // //         widget.userLng != null &&
// // // //         _isValidLatitude(widget.userLat!) &&
// // // //         _isValidLongitude(widget.userLng!)) {
// // // //       return {
// // // //         'latitude': widget.userLat!,
// // // //         'longitude': widget.userLng!,
// // // //       };
// // // //     }

// // // //     await AuthStore.instance.hydrate();

// // // //     final lat = AuthStore.instance.lastLat;
// // // //     final lng = AuthStore.instance.lastLng;

// // // //     if (lat == null || lng == null) return null;

// // // //     if (!_isValidLatitude(lat) || !_isValidLongitude(lng)) {
// // // //       return null;
// // // //     }

// // // //     return {
// // // //       'latitude': lat,
// // // //       'longitude': lng,
// // // //     };
// // // //   }

// // // //   // ============================================================
// // // //   // GENERAL HELPERS
// // // //   // ============================================================

// // // //   String _displayValue(
// // // //     dynamic value, [
// // // //     String fallback = 'Not provided',
// // // //   ]) {
// // // //     if (value == null) return fallback;

// // // //     final result = value.toString().trim();

// // // //     if (result.isEmpty || result.toLowerCase() == 'null') {
// // // //       return fallback;
// // // //     }

// // // //     return result;
// // // //   }

// // // //   dynamic _firstValue(Map item, List<String> keys) {
// // // //     for (final key in keys) {
// // // //       final value = item[key];

// // // //       if (value != null &&
// // // //           value.toString().trim().isNotEmpty) {
// // // //         return value;
// // // //       }
// // // //     }

// // // //     return null;
// // // //   }

// // // //   double _toDouble(dynamic value) {
// // // //     if (value is num) return value.toDouble();
// // // //     return double.tryParse(value?.toString().trim() ?? '') ?? 0;
// // // //   }

// // // //   int _toInt(dynamic value) {
// // // //     if (value is num) return value.toInt();
// // // //     return int.tryParse(value?.toString().trim() ?? '') ?? 0;
// // // //   }

// // // //   int? _toIntNullable(dynamic value) {
// // // //     if (value is num) return value.toInt();
// // // //     return int.tryParse(value?.toString().trim() ?? '');
// // // //   }

// // // //   bool _toBool(dynamic value) {
// // // //     if (value == true) return true;
// // // //     if (value == false || value == null) return false;

// // // //     return value.toString().toLowerCase() == 'true' ||
// // // //         value.toString() == '1';
// // // //   }

// // // //   String _formatDate(DateTime date) {
// // // //     final year = date.year.toString().padLeft(4, '0');
// // // //     final month = date.month.toString().padLeft(2, '0');
// // // //     final day = date.day.toString().padLeft(2, '0');

// // // //     return '$year-$month-$day';
// // // //   }

// // // //   String _formatDisplayDate(DateTime date) {
// // // //     return '${date.day.toString().padLeft(2, '0')}/'
// // // //         '${date.month.toString().padLeft(2, '0')}/'
// // // //         '${date.year}';
// // // //   }

// // // //   String _extractErrorMessage(dynamic data, String fallback) {
// // // //     if (data is Map) {
// // // //       final message = data['message'] ?? data['error'];

// // // //       if (message != null &&
// // // //           message.toString().trim().isNotEmpty) {
// // // //         return message.toString();
// // // //       }
// // // //     }

// // // //     return fallback;
// // // //   }

// // // //   // ============================================================
// // // //   // TUTOR INFORMATION
// // // //   // ============================================================

// // // //   int? _getTutorId(dynamic tutor) {
// // // //     if (tutor is! Map) return null;

// // // //     return _toIntNullable(
// // // //       _firstValue(tutor, [
// // // //         'tutor_id',
// // // //         'tutorId',
// // // //         'id',
// // // //       ]),
// // // //     );
// // // //   }

// // // //   String _getTutorName(dynamic tutor) {
// // // //     if (tutor is! Map) return 'Tutor';

// // // //     return _displayValue(
// // // //       _firstValue(tutor, [
// // // //         'tutor_name',
// // // //         'tutorName',
// // // //         'name',
// // // //         'full_name',
// // // //         'fullName',
// // // //       ]),
// // // //       'Tutor',
// // // //     );
// // // //   }

// // // //   String _getTutorNameById(int tutorId) {
// // // //     for (final tutor in tutorsList) {
// // // //       if (_getTutorId(tutor) == tutorId) {
// // // //         return _getTutorName(tutor);
// // // //       }
// // // //     }
// // // //     return 'Tutor #$tutorId';
// // // //   }

// // // //   String _getInstitute(dynamic tutor) {
// // // //     if (tutor is! Map) return 'Not provided';

// // // //     return _displayValue(
// // // //       _firstValue(tutor, ['institute', 'Institute']),
// // // //     );
// // // //   }

// // // //   String _getGrade(dynamic tutor) {
// // // //     if (tutor is! Map) return 'Not provided';

// // // //     return _displayValue(
// // // //       _firstValue(tutor, ['grade', 'Grade']),
// // // //     );
// // // //   }

// // // //   String _getHourlyPrice(dynamic tutor) {
// // // //     if (tutor is! Map) return 'Not provided';

// // // //     final value = _firstValue(tutor, [
// // // //       'hourly_rate',
// // // //       'hourlyRate',
// // // //     ]);

// // // //     if (value == null) return 'Not provided';

// // // //     final amount = double.tryParse(value.toString());

// // // //     if (amount == null) return 'Not provided';

// // // //     final formatted = amount == amount.roundToDouble()
// // // //         ? amount.toStringAsFixed(0)
// // // //         : amount.toStringAsFixed(2);

// // // //     return 'Rs. $formatted / hour';
// // // //   }

// // // //   double _getRating(dynamic tutor) {
// // // //     if (tutor is! Map) return 0;

// // // //     return _toDouble(
// // // //       _firstValue(tutor, [
// // // //         'average_rating',
// // // //         'averageRating',
// // // //       ]),
// // // //     );
// // // //   }

// // // //   int _getReviewCount(dynamic tutor) {
// // // //     if (tutor is! Map) return 0;

// // // //     return _toInt(
// // // //       _firstValue(tutor, [
// // // //         'total_reviews',
// // // //         'totalReviews',
// // // //       ]),
// // // //     );
// // // //   }

// // // //   String _getLocation(dynamic tutor) {
// // // //     if (tutor is! Map) return 'Location unavailable';

// // // //     return _displayValue(
// // // //       _firstValue(tutor, ['location', 'address']),
// // // //       'Location unavailable',
// // // //     );
// // // //   }

// // // //   double _getDistance(dynamic tutor) {
// // // //     if (tutor is! Map) return 0;
// // // //     return _toDouble(tutor['distance']);
// // // //   }

// // // //   List<dynamic> _getPreviousTeachers(dynamic tutor) {
// // // //     if (tutor is! Map) return [];

// // // //     final data = tutor['previous_teachers'];
// // // //     return data is List ? data : [];
// // // //   }

// // // //   List<dynamic> _getProgrammingLanguages(dynamic tutor) {
// // // //     if (tutor is! Map) return [];

// // // //     final data = tutor['programming_languages'];
// // // //     return data is List ? data : [];
// // // //   }

// // // //   bool _getLabCompleted(dynamic tutor) {
// // // //     if (tutor is! Map) return false;
// // // //     return _toBool(tutor['lab_completed']);
// // // //   }

// // // //   // ============================================================
// // // //   // AVAILABLE SLOTS
// // // //   // ============================================================

// // // //   List<dynamic> _getSlots(dynamic tutor) {
// // // //     if (tutor is! Map) return [];

// // // //     final rawSlots = tutor['common_slots'];

// // // //     if (rawSlots is! List) return [];

// // // //     return rawSlots.where((slot) {
// // // //       if (slot is! Map) return false;

// // // //       final day = slot['day']?.toString().trim() ?? '';
// // // //       final time = slot['time']?.toString().trim() ?? '';

// // // //       // If the backend supplies is_available, respect its value.
// // // //       // If the property is absent, the slot is treated as available.
// // // //       final availability = slot['is_available'];

// // // //       final available =
// // // //           availability == null || _toBool(availability);

// // // //       return available && day.isNotEmpty && time.isNotEmpty;
// // // //     }).toList();
// // // //   }

// // // //   // ============================================================
// // // //   // FETCH VISITING TUTORS
// // // //   // ============================================================

// // // //   Future<void> fetchTutors() async {
// // // //     if (!mounted) return;

// // // //     setState(() {
// // // //       isLoading = true;
// // // //       errorMessage = '';
// // // //     });

// // // //     try {
// // // //       final location = await _getUserLocation();

// // // //       if (location == null) {
// // // //         throw Exception(
// // // //           'Your location is not available. Please update your location and try again.',
// // // //         );
// // // //       }

// // // //       final userLat = location['latitude']!;
// // // //       final userLng = location['longitude']!;

// // // //       final endpoint =
// // // //           '/api/Student/search-by-time-location-visiting-tutor'
// // // //           '?userLat=$userLat'
// // // //           '&userLng=$userLng'
// // // //           '&courseId=${widget.courseId}'
// // // //           '&sortBy=$sortBy';

// // // //       debugPrint('VISITING TUTOR SEARCH: $endpoint');

// // // //       final response = await ApiClient.get(endpoint);

// // // //       debugPrint('Search Status: ${response.statusCode}');
// // // //       debugPrint('Search Response: ${response.body}');

// // // //       final data = await ApiClient.decodeJson(response);

// // // //       if (!mounted) return;

// // // //       if (response.statusCode >= 200 &&
// // // //           response.statusCode < 300) {
// // // //         List<dynamic> tutors = [];

// // // //         if (data is Map && data['tutors'] is List) {
// // // //           tutors = data['tutors'];
// // // //         } else if (data is List) {
// // // //           tutors = data;
// // // //         }

// // // //         if (data is Map) {
// // // //           enrolledPlanType =
// // // //               data['plan_type']?.toString() ?? '';

// // // //           final dynamic required =
// // // //               data['required_slots_per_week'];

// // // //           requiredSlotsPerWeek =
// // // //               required is num ? required.toInt() : 0;
// // // //         }

// // // //         final recommendedId = widget.recommendedTutorId;
// // // //         if (recommendedId != null) {
// // // //           final index = tutors.indexWhere(
// // // //             (tutor) => _getTutorId(tutor) == recommendedId,
// // // //           );
// // // //           if (index > 0) {
// // // //             final selectedTutor = tutors.removeAt(index);
// // // //             tutors.insert(0, selectedTutor);
// // // //           }
// // // //         }

// // // //         setState(() {
// // // //           tutorsList = tutors;
// // // //           filteredTutors = List.from(tutors);
// // // //           errorMessage = '';
// // // //           isLoading = false;
// // // //         });

// // // //         _filterTutors();
// // // //       } else {
// // // //         setState(() {
// // // //           tutorsList = [];
// // // //           filteredTutors = [];
// // // //           errorMessage = _extractErrorMessage(
// // // //             data,
// // // //             'No tutors available.',
// // // //           );
// // // //           isLoading = false;
// // // //         });
// // // //       }
// // // //     } catch (e) {
// // // //       debugPrint('StudentFindTutor Error: $e');

// // // //       if (!mounted) return;

// // // //       setState(() {
// // // //         isLoading = false;
// // // //         tutorsList = [];
// // // //         filteredTutors = [];
// // // //         errorMessage = e.toString().replaceFirst(
// // // //               'Exception: ',
// // // //               '',
// // // //             );
// // // //       });
// // // //     }
// // // //   }

// // // //   // ============================================================
// // // //   // SEARCH AND SORT
// // // //   // ============================================================

// // // //   Widget _filterInput(TextEditingController controller, String label, String hint, {bool decimal = false}) =>
// // // //       SizedBox(width: 125, child: TextField(controller: controller,
// // // //         keyboardType: TextInputType.numberWithOptions(decimal: decimal),
// // // //         decoration: InputDecoration(labelText: label, hintText: hint, isDense: true)));

// // // //   Future<void> _showAdvancedFilters() async {
// // // //     await showModalBottomSheet<void>(
// // // //       context: context, isScrollControlled: true, useSafeArea: true,
// // // //       builder: (context) => Padding(
// // // //         padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
// // // //         child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
// // // //           Row(children: [const Expanded(child: Text('Advanced filters', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),), IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))]),
// // // //           Wrap(spacing: 10, runSpacing: 8, children: [
// // // //             _filterInput(minRatingController, 'Min rating', '0–5', decimal: true),
// // // //             _filterInput(minFeeController, 'Min fee', 'PKR', decimal: true),
// // // //             _filterInput(maxFeeController, 'Max fee', 'PKR', decimal: true),
// // // //             _filterInput(experienceController, 'Min experience', 'Years'),
// // // //             _filterInput(maxDistanceController, 'Max distance', 'km', decimal: true),
// // // //             SizedBox(width: 220, child: TextField(controller: qualificationController, decoration: const InputDecoration(labelText: 'Qualification contains', isDense: true))),
// // // //           ]),
// // // //           StatefulBuilder(builder: (context, setSheetState) => CheckboxListTile(contentPadding: EdgeInsets.zero, title: const Text('Lab completed only'), value: labOnly, onChanged: (v) { setState(() => labOnly = v ?? false); setSheetState(() {}); })),
// // // //           const SizedBox(height: 12),
// // // //           Row(children: [TextButton(onPressed: () { setState(() { minRating = minFee = maxFee = maxDistance = null; minExperience = null; qualificationFilter = ''; labOnly = false; minRatingController.clear(); minFeeController.clear(); maxFeeController.clear(); experienceController.clear(); qualificationController.clear(); maxDistanceController.clear(); }); _filterTutors(); Navigator.pop(context); }, child: const Text('Clear filters')), const Spacer(), FilledButton(onPressed: () { setState(() { minRating = double.tryParse(minRatingController.text); minFee = double.tryParse(minFeeController.text); maxFee = double.tryParse(maxFeeController.text); minExperience = int.tryParse(experienceController.text); maxDistance = double.tryParse(maxDistanceController.text); qualificationFilter = qualificationController.text.trim(); }); _filterTutors(); Navigator.pop(context); }, child: const Text('Apply filters'))]),
// // // //         ])),
// // // //       ),
// // // //     );
// // // //   }

// // // //   void _filterTutors() {
// // // //     if (!mounted) return;

// // // //     final query = searchController.text.trim().toLowerCase();

// // // //     final results = tutorsList.where((tutor) {
// // // //       final name = _getTutorName(tutor).toLowerCase();
// // // //       final institute = _getInstitute(tutor).toLowerCase();

// // // //       final searchMatch = name.contains(query) || institute.contains(query);
// // // //       double number(dynamic value) => value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '') ?? 0;
// // // //       final rating = number(tutor is Map ? tutor['average_rating'] : null);
// // // //       final fee = number(tutor is Map ? tutor['hourly_rate'] : null);
// // // //       final experience = number(tutor is Map ? (tutor['experience'] ?? tutor['Experience']) : null);
// // // //       final qualification = (tutor is Map ? (tutor['qualification'] ?? tutor['Qualification']) : null)?.toString().toLowerCase() ?? '';
// // // //       final labValue = tutor is Map ? (tutor['lab_completed'] ?? tutor['LabCompleted']) : null;
// // // //       final labDone = labValue == true || labValue?.toString().toLowerCase() == 'true' || labValue?.toString() == '1';
// // // //       return searchMatch &&
// // // //           (minRating == null || rating >= minRating!) &&
// // // //           (minFee == null || fee >= minFee!) &&
// // // //           (maxFee == null || fee <= maxFee!) &&
// // // //           (minExperience == null || experience >= minExperience!) &&
// // // //           (maxDistance == null || (tutor is Map && tutor['distance'] is num && number(tutor['distance']) <= maxDistance!)) &&
// // // //           (qualificationFilter.isEmpty || qualification.contains(qualificationFilter.toLowerCase())) &&
// // // //           (!labOnly || labDone);
// // // //     }).toList();

// // // //     setState(() {
// // // //       filteredTutors = results;
// // // //     });
// // // //   }

// // // //   void _changeSort(String? value) {
// // // //     if (value == null || value == sortBy) return;

// // // //     // Selections are kept because they are stored by tutor ID.
// // // //     setState(() {
// // // //       sortBy = value;
// // // //     });

// // // //     fetchTutors();
// // // //   }

// // // //   // ============================================================
// // // //   // SLOT / TUTOR SELECTION (PER TUTOR)
// // // //   // ============================================================

// // // //   bool _isSlotSelected(int tutorId, String day, String time) {
// // // //     final slots = selectedSlots[tutorId];

// // // //     if (slots == null) return false;

// // // //     return slots.any(
// // // //       (slot) =>
// // // //           slot['day']!.trim().toLowerCase() ==
// // // //               day.trim().toLowerCase() &&
// // // //           slot['time']!.trim().toLowerCase() ==
// // // //               time.trim().toLowerCase(),
// // // //     );
// // // //   }

// // // //   // Tap a slot -> the slot is added to this tutor's weekly
// // // //   // slots (a tutor may get 1, 2 or 4 slots depending on the
// // // //   // enrolled plan). Tap the same slot again -> only that
// // // //   // slot is removed; when the last slot goes, the tutor is
// // // //   // removed too.
// // // //   void _toggleSlot(int tutorId, String day, String time) {
// // // //     setState(() {
// // // //       final slots = selectedSlots.putIfAbsent(
// // // //         tutorId,
// // // //         () => <Map<String, String>>[],
// // // //       );

// // // //       final int existing = slots.indexWhere(
// // // //         (slot) =>
// // // //             slot['day']!.trim().toLowerCase() ==
// // // //                 day.trim().toLowerCase() &&
// // // //             slot['time']!.trim().toLowerCase() ==
// // // //                 time.trim().toLowerCase(),
// // // //       );

// // // //       if (existing >= 0) {
// // // //         slots.removeAt(existing);

// // // //         if (slots.isEmpty) {
// // // //           selectedSlots.remove(tutorId);
// // // //         }
// // // //       } else {
// // // //         slots.add({'day': day.trim(), 'time': time.trim()});
// // // //       }
// // // //     });
// // // //   }

// // // //   void _removeTutor(int tutorId) {
// // // //     setState(() {
// // // //       selectedSlots.remove(tutorId);
// // // //     });
// // // //   }

// // // //   void _clearSelection() {
// // // //     setState(() {
// // // //       selectedSlots.clear();
// // // //     });
// // // //   }

// // // //   // ============================================================
// // // //   // CREATE REQUEST
// // // //   // Backend: POST /api/Student/create-request
// // // //   // ============================================================

// // // //   Future<void> bookClassRequest() async {
// // // //     if (selectedSlots.isEmpty) {
// // // //       _showError(
// // // //         'Please select at least one tutor with a time slot.',
// // // //       );
// // // //       return;
// // // //     }

// // // //     final now = DateTime.now();

// // // //     final today = DateTime(now.year, now.month, now.day);

// // // //     final selectedDate = DateTime(
// // // //       startDate.year,
// // // //       startDate.month,
// // // //       startDate.day,
// // // //     );

// // // //     if (selectedDate.isBefore(today)) {
// // // //       _showError('Start date cannot be in the past.');
// // // //       return;
// // // //     }

// // // //     // ----------------------------------------------------------
// // // //     // LEARNING DURATION
// // // //     // ----------------------------------------------------------

// // // //     int? learningDuration;

// // // //     if (learningMode == 'SpecificTime') {
// // // //       learningDuration = int.tryParse(
// // // //         learningDurationController.text.trim(),
// // // //       );

// // // //       if (learningDuration == null || learningDuration <= 0) {
// // // //         _showError('Enter a valid learning duration.');
// // // //         return;
// // // //       }

// // // //       if (!['Days', 'Weeks', 'Months']
// // // //           .contains(learningDurationUnit)) {
// // // //         _showError('Please select a valid duration unit.');
// // // //         return;
// // // //       }
// // // //     }

// // // //     // ----------------------------------------------------------
// // // //     // ACCELERATED PLAN
// // // //     // ----------------------------------------------------------

// // // //     // The enrolled plan (not the request body) decides how
// // // //     // many slots each tutor must have. The backend rejects
// // // //     // the whole request when the count does not match, so
// // // //     // check it here first and show a clear message.
// // // //     if (requiredSlotsPerWeek > 0) {
// // // //       for (final entry in selectedSlots.entries) {
// // // //         if (entry.value.length != requiredSlotsPerWeek) {
// // // //           _showError(
// // // //             '${_getTutorNameById(entry.key)}: your course plan '
// // // //             'needs exactly $requiredSlotsPerWeek slot(s) per week '
// // // //             'for every tutor, but this tutor has '
// // // //             '${entry.value.length} selected.',
// // // //           );
// // // //           return;
// // // //         }
// // // //       }
// // // //     }

// // // //     if (!mounted) return;

// // // //     setState(() {
// // // //       isSubmitting = true;
// // // //     });

// // // //     try {
// // // //       // --------------------------------------------------------
// // // //       // TUTOR REQUESTS (each tutor has its own weekly slots)
// // // //       // Order = queue order (first selected = first in queue)
// // // //       // "slots" holds ALL weekly slots for that tutor; the
// // // //       // backend requires exactly required_slots_per_week of
// // // //       // them (Normal = 1, Fast Track = 2 or 4).
// // // //       // --------------------------------------------------------

// // // //       final tutorRequests = selectedSlots.entries
// // // //           .map((entry) => {
// // // //                 'tutor_id': entry.key,

// // // //                 // Primary slot = first selected slot.
// // // //                 // CreateTutorRequestDto.day/time are NON-NULLABLE
// // // //                 // strings and the project has nullable reference
// // // //                 // types enabled, so model binding treats them as
// // // //                 // implicitly required — they must always be sent
// // // //                 // (same shape as the group's React reference app).
// // // //                 'day': entry.value.first['day'],
// // // //                 'time': entry.value.first['time'],

// // // //                 // ALL weekly slots selected for this tutor
// // // //                 // (exactly required_slots_per_week of them).
// // // //                 'slots': entry.value
// // // //                     .map(
// // // //                       (slot) => {
// // // //                         'day': slot['day'],
// // // //                         'time': slot['time'],
// // // //                       },
// // // //                     )
// // // //                     .toList(),
// // // //               })
// // // //           .toList();

// // // //       // --------------------------------------------------------
// // // //       // BACKEND REQUEST BODY — identical to the group's React
// // // //       // reference implementation (StudentFindTutor.js):
// // // //       // course_id, tutor_requests[{tutor_id, day, time, slots}],
// // // //       // learning_mode, learning_duration, learning_duration_unit.
// // // //       // plan_type / requested_duration_weeks /
// // // //       // requested_classes_per_week are NOT sent: the backend
// // // //       // reads the plan from the student's enrollment.
// // // //       // --------------------------------------------------------

// // // //       final requestBody = <String, dynamic>{
// // // //         'course_id': widget.courseId,

// // // //         'tutor_requests': tutorRequests,

// // // //         'learning_mode': learningMode,

// // // //         // Always sent (null for FullTime), exactly like the
// // // //         // React reference — the backend only reads them for
// // // //         // SpecificTime.
// // // //         'learning_duration':
// // // //             learningMode == 'SpecificTime' ? learningDuration : null,
// // // //         'learning_duration_unit':
// // // //             learningMode == 'SpecificTime' ? learningDurationUnit : null,

// // // //         // Optional field. The React reference omits it (the
// // // //         // backend then defaults to today); this screen keeps its
// // // //         // Course Start Date picker, so the chosen date is sent.
// // // //         'start_date': _formatDate(startDate),
// // // //       };

// // // //       debugPrint('====================================');
// // // //       debugPrint('CREATE TUTOR REQUEST');
// // // //       debugPrint('Request Body: ${jsonEncode(requestBody)}');
// // // //       debugPrint('====================================');

// // // //       final response = await ApiClient.post(
// // // //         '/api/Student/create-request',
// // // //         requestBody,
// // // //       );

// // // //       debugPrint('Create Status: ${response.statusCode}');
// // // //       debugPrint('Create Response: ${response.body}');

// // // //       final data = await ApiClient.decodeJson(response);

// // // //       if (!mounted) return;

// // // //       if (response.statusCode >= 200 &&
// // // //           response.statusCode < 300) {
// // // //         setState(() {
// // // //           isSubmitting = false;
// // // //           selectedSlots.clear();

// // // //           learningDurationController.clear();
// // // //         });

// // // //         _showSuccessDialog(
// // // //           _extractErrorMessage(
// // // //             data,
// // // //             'Tutor request created successfully.',
// // // //           ),
// // // //           data,
// // // //         );
// // // //       } else {
// // // //         setState(() {
// // // //           isSubmitting = false;
// // // //         });

// // // //         _showError(
// // // //           _extractErrorMessage(
// // // //             data,
// // // //             'Failed to create tutor request.',
// // // //           ),
// // // //         );
// // // //       }
// // // //     } catch (e) {
// // // //       if (!mounted) return;

// // // //       setState(() {
// // // //         isSubmitting = false;
// // // //       });

// // // //       _showError(
// // // //         'Error creating request: ${e.toString().replaceFirst('Exception: ', '')}',
// // // //       );
// // // //     }
// // // //   }

// // // //   // ============================================================
// // // //   // SUCCESS DIALOG
// // // //   // ============================================================

// // // //   void _showSuccessDialog(String message, dynamic data) {
// // // //     final requestGroupId =
// // // //         data is Map ? data['request_group_id'] : null;

// // // //     final requestId =
// // // //         data is Map ? data['request_id'] : null;

// // // //     final totalTutors =
// // // //         data is Map ? data['total_tutors'] : null;

// // // //     final plan =
// // // //         data is Map ? data['plan_type'] : '';

// // // //     final deadline =
// // // //         data is Map ? data['response_deadline'] : null;

// // // //     final originalWeeks =
// // // //         data is Map ? data['original_duration_weeks'] : null;

// // // //     final originalClasses =
// // // //         data is Map ? data['original_classes_per_week'] : null;

// // // //     final requestedWeeks =
// // // //         data is Map ? data['requested_duration_weeks'] : null;

// // // //     final requestedClasses =
// // // //         data is Map ? data['requested_classes_per_week'] : null;

// // // //     final totalClasses =
// // // //         data is Map ? data['total_classes'] : null;

// // // //     final responseStartDate =
// // // //         data is Map ? data['start_date'] : null;

// // // //     showDialog(
// // // //       context: context,
// // // //       barrierDismissible: false,
// // // //       builder: (dialogContext) {
// // // //         return AlertDialog(
// // // //           backgroundColor: Colors.white,
// // // //           shape: RoundedRectangleBorder(
// // // //             borderRadius: BorderRadius.circular(22),
// // // //           ),
// // // //           content: SingleChildScrollView(
// // // //             child: Column(
// // // //               mainAxisSize: MainAxisSize.min,
// // // //               children: [
// // // //                 Container(
// // // //                   height: 76,
// // // //                   width: 76,
// // // //                   decoration: BoxDecoration(
// // // //                     color: Colors.teal.shade50,
// // // //                     shape: BoxShape.circle,
// // // //                   ),
// // // //                   child: const Icon(
// // // //                     Icons.check_circle_rounded,
// // // //                     color: primaryColor,
// // // //                     size: 53,
// // // //                   ),
// // // //                 ),
// // // //                 const SizedBox(height: 16),
// // // //                 const Text(
// // // //                   'Request Submitted!',
// // // //                   style: TextStyle(
// // // //                     fontSize: 21,
// // // //                     fontWeight: FontWeight.bold,
// // // //                     color: textColor,
// // // //                   ),
// // // //                 ),
// // // //                 const SizedBox(height: 9),
// // // //                 Text(
// // // //                   message,
// // // //                   textAlign: TextAlign.center,
// // // //                   style: const TextStyle(
// // // //                     color: Colors.black54,
// // // //                     height: 1.5,
// // // //                   ),
// // // //                 ),
// // // //                 const SizedBox(height: 18),

// // // //                 if (requestGroupId != null)
// // // //                   _successDetail(
// // // //                     'Request Group',
// // // //                     '#$requestGroupId',
// // // //                   ),

// // // //                 if (requestId != null)
// // // //                   _successDetail(
// // // //                     'Request ID',
// // // //                     '$requestId',
// // // //                   ),

// // // //                 if (totalTutors != null)
// // // //                   _successDetail(
// // // //                     'Selected Tutors',
// // // //                     '$totalTutors',
// // // //                   ),

// // // //                 _successDetail('Course Plan', '$plan'),

// // // //                 if (originalWeeks != null)
// // // //                   _successDetail(
// // // //                     'Original Duration',
// // // //                     '$originalWeeks weeks',
// // // //                   ),

// // // //                 if (originalClasses != null)
// // // //                   _successDetail(
// // // //                     'Original Classes/Week',
// // // //                     '$originalClasses',
// // // //                   ),

// // // //                 if (requestedWeeks != null)
// // // //                   _successDetail(
// // // //                     'Requested Duration',
// // // //                     '$requestedWeeks weeks',
// // // //                   ),

// // // //                 if (requestedClasses != null)
// // // //                   _successDetail(
// // // //                     'Requested Classes/Week',
// // // //                     '$requestedClasses',
// // // //                   ),

// // // //                 if (totalClasses != null)
// // // //                   _successDetail(
// // // //                     'Total Course Classes',
// // // //                     '$totalClasses',
// // // //                   ),

// // // //                 if (responseStartDate != null)
// // // //                   _successDetail(
// // // //                     'Start Date',
// // // //                     '$responseStartDate',
// // // //                   ),

// // // //                 if (deadline != null)
// // // //                   _successDetail(
// // // //                     'Response Deadline',
// // // //                     '$deadline',
// // // //                   ),

// // // //                 const SizedBox(height: 14),

// // // //                 Container(
// // // //                   padding: const EdgeInsets.all(13),
// // // //                   decoration: BoxDecoration(
// // // //                     color: Colors.teal.shade50,
// // // //                     borderRadius: BorderRadius.circular(13),
// // // //                   ),
// // // //                   child: const Text(
// // // //                     'The first tutor receives your request first. '
// // // //                     'They have 2 minutes to respond before the queue proceeds.',
// // // //                     textAlign: TextAlign.center,
// // // //                     style: TextStyle(
// // // //                       color: darkPrimaryColor,
// // // //                       fontSize: 12,
// // // //                       height: 1.5,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //               ],
// // // //             ),
// // // //           ),
// // // //           actions: [
// // // //             SizedBox(
// // // //               width: double.infinity,
// // // //               child: ElevatedButton(
// // // //                 onPressed: () {
// // // //                   Navigator.pop(dialogContext);
// // // //                 },
// // // //                 style: _primaryButtonStyle(),
// // // //                 child: const Text('Done'),
// // // //               ),
// // // //             ),
// // // //           ],
// // // //         );
// // // //       },
// // // //     );
// // // //   }

// // // //   Widget _successDetail(String title, String value) {
// // // //     return Padding(
// // // //       padding: const EdgeInsets.symmetric(vertical: 5),
// // // //       child: Row(
// // // //         children: [
// // // //           Expanded(
// // // //             child: Text(
// // // //               title,
// // // //               style: const TextStyle(
// // // //                 color: Colors.black54,
// // // //                 fontSize: 12,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //           const SizedBox(width: 8),
// // // //           Flexible(
// // // //             child: Text(
// // // //               value,
// // // //               textAlign: TextAlign.end,
// // // //               style: const TextStyle(
// // // //                 fontWeight: FontWeight.bold,
// // // //                 fontSize: 12,
// // // //                 color: textColor,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // BOOKING CONFIRMATION DIALOG
// // // //   // ============================================================

  
// // // // void _showBookingDialog() {
// // // //   if (selectedSlots.isEmpty) {
// // // //     _showError('Select a tutor and time slot first.');
// // // //     return;
// // // //   }

// // // //   // Always select FullTime by default whenever dialog opens.
// // // //   String dialogLearningMode = 'FullTime';

// // // //   // Default duration unit.
// // // //   String dialogDurationUnit = 'Days';

// // // //   // Start with an empty duration.
// // // //   final learningDurationDialog = TextEditingController();

// // // //   DateTime dialogStartDate = startDate;

// // // //   showDialog(
// // // //     context: context,
// // // //     builder: (dialogContext) {
// // // //       return StatefulBuilder(
// // // //         builder: (context, setDialogState) {
// // // //           return AlertDialog(
// // // //             backgroundColor: Colors.white,
// // // //             shape: RoundedRectangleBorder(
// // // //               borderRadius: BorderRadius.circular(22),
// // // //             ),
// // // //             title: Row(
// // // //               children: [
// // // //                 Container(
// // // //                   height: 42,
// // // //                   width: 42,
// // // //                   decoration: BoxDecoration(
// // // //                     color: Colors.teal.shade50,
// // // //                     borderRadius: BorderRadius.circular(12),
// // // //                   ),
// // // //                   child: const Icon(
// // // //                     Icons.assignment_outlined,
// // // //                     color: primaryColor,
// // // //                   ),
// // // //                 ),
// // // //                 const SizedBox(width: 11),
// // // //                 const Expanded(
// // // //                   child: Text(
// // // //                     'Confirm Request',
// // // //                     style: TextStyle(
// // // //                       fontSize: 19,
// // // //                       fontWeight: FontWeight.bold,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //               ],
// // // //             ),
// // // //             content: SizedBox(
// // // //               width: double.maxFinite,
// // // //               child: SingleChildScrollView(
// // // //                 child: Column(
// // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // //                   mainAxisSize: MainAxisSize.min,
// // // //                   children: [
// // // //                     _dialogSectionTitle(
// // // //                       'Request Summary (Queue Order)',
// // // //                     ),

// // // //                     ...selectedSlots.entries
// // // //                         .toList()
// // // //                         .asMap()
// // // //                         .entries
// // // //                         .map((item) {
// // // //                       final position = item.key + 1;
// // // //                       final tutorId = item.value.key;
// // // //                       final slots = item.value.value;

// // // //                       final slotsText = slots
// // // //                           .map(
// // // //                             (slot) =>
// // // //                                 '${slot['day']} - ${slot['time']}',
// // // //                           )
// // // //                           .join('\n');

// // // //                       return _dialogInfo(
// // // //                         Icons.person_outline,
// // // //                         '#$position ${_getTutorNameById(tutorId)}\n'
// // // //                         '$slotsText',
// // // //                       );
// // // //                     }),

// // // //                     const SizedBox(height: 20),

// // // //                     _dialogSectionTitle('Course Plan'),

// // // //                     const SizedBox(height: 9),

// // // //                     _informationBox(
// // // //                       enrolledPlanType.isNotEmpty
// // // //                           ? '$enrolledPlanType Plan'
// // // //                           : 'Your Course Plan',
// // // //                       requiredSlotsPerWeek > 0
// // // //                           ? 'This plan needs exactly '
// // // //                               '$requiredSlotsPerWeek slot(s) per '
// // // //                               'week for every tutor. The plan is '
// // // //                               'fixed by your enrollment and cannot '
// // // //                               'be changed here.'
// // // //                           : 'The plan is fixed by your enrollment '
// // // //                               'and cannot be changed here.',
// // // //                       Colors.teal,
// // // //                     ),

// // // //                     const SizedBox(height: 20),

// // // //                     // _dialogSectionTitle('Course Start Date'),

// // // //                     // const SizedBox(height: 9),

// // // //                     // InkWell(
// // // //                     //   borderRadius: BorderRadius.circular(12),
// // // //                     //   onTap: () async {
// // // //                     //     final now = DateTime.now();

// // // //                     //     final today = DateTime(
// // // //                     //       now.year,
// // // //                     //       now.month,
// // // //                     //       now.day,
// // // //                     //     );

// // // //                     //     final selected = await showDatePicker(
// // // //                     //       context: dialogContext,
// // // //                     //       initialDate:
// // // //                     //           dialogStartDate.isBefore(today)
// // // //                     //               ? today
// // // //                     //               : dialogStartDate,
// // // //                     //       firstDate: today,
// // // //                     //       lastDate: DateTime(2100),
// // // //                     //       builder: (context, child) {
// // // //                     //         return Theme(
// // // //                     //           data: Theme.of(context).copyWith(
// // // //                     //             colorScheme:
// // // //                     //                 const ColorScheme.light(
// // // //                     //               primary: primaryColor,
// // // //                     //             ),
// // // //                     //           ),
// // // //                     //           child: child!,
// // // //                     //         );
// // // //                     //       },
// // // //                     //     );

// // // //                     //     if (selected != null) {
// // // //                     //       setDialogState(() {
// // // //                     //         dialogStartDate = selected;
// // // //                     //       });
// // // //                     //     }
// // // //                     //   },
// // // //                     //   child: Container(
// // // //                     //     width: double.infinity,
// // // //                     //     padding: const EdgeInsets.all(14),
// // // //                     //     decoration: BoxDecoration(
// // // //                     //       border: Border.all(
// // // //                     //         color: Colors.grey.shade300,
// // // //                     //       ),
// // // //                     //       borderRadius: BorderRadius.circular(12),
// // // //                     //     ),
// // // //                     //     child: Row(
// // // //                     //       children: [
// // // //                     //         const Icon(
// // // //                     //           Icons.date_range_outlined,
// // // //                     //           color: primaryColor,
// // // //                     //         ),
// // // //                     //         const SizedBox(width: 10),
// // // //                     //         Expanded(
// // // //                     //           child: Text(
// // // //                     //             _formatDisplayDate(dialogStartDate),
// // // //                     //             style: const TextStyle(
// // // //                     //               fontWeight: FontWeight.w600,
// // // //                     //             ),
// // // //                     //           ),
// // // //                     //         ),
// // // //                     //         const Icon(
// // // //                     //           Icons.keyboard_arrow_down,
// // // //                     //           color: Colors.grey,
// // // //                     //         ),
// // // //                     //       ],
// // // //                     //     ),
// // // //                     //   ),
// // // //                     // ),

// // // //                     const SizedBox(height: 20),

// // // //                     // _dialogSectionTitle('Learning Mode'),

// // // //                     // const SizedBox(height: 9),

// // // //                     // DropdownButtonFormField<String>(
// // // //                     //   // FullTime is ALWAYS selected initially.
// // // //                     //   value: 'FullTime',
// // // //                     //   isExpanded: true,
// // // //                     //   decoration: _inputDecoration(
// // // //                     //     'Select learning mode',
// // // //                     //     Icons.access_time,
// // // //                     //   ),
// // // //                     //   items: const [
// // // //                     //     DropdownMenuItem(
// // // //                     //       value: 'FullTime',
// // // //                     //       child: Text('Full Time'),
// // // //                     //     ),
// // // //                     //     DropdownMenuItem(
// // // //                     //       value: 'SpecificTime',
// // // //                     //       child: Text('Specific Time'),
// // // //                     //     ),
// // // //                     //   ],
// // // //                     //   onChanged: (value) {
// // // //                     //     if (value == null) return;

// // // //                     //     setDialogState(() {
// // // //                     //       dialogLearningMode = value;
// // // //                     //     });
// // // //                     //   },
// // // //                     // ),

// // // //                     // if (dialogLearningMode == 'SpecificTime') ...[
// // // //                     //   const SizedBox(height: 12),

// // // //                     //   TextField(
// // // //                     //     controller: learningDurationDialog,
// // // //                     //     keyboardType: TextInputType.number,
// // // //                     //     decoration: _inputDecoration(
// // // //                     //       'Learning duration',
// // // //                     //       Icons.timelapse,
// // // //                     //     ),
// // // //                     //   ),

// // // //                     //   const SizedBox(height: 12),

// // // //                     //   DropdownButtonFormField<String>(
// // // //                     //     value: dialogDurationUnit,
// // // //                     //     isExpanded: true,
// // // //                     //     decoration: _inputDecoration(
// // // //                     //       'Duration unit',
// // // //                     //       Icons.schedule,
// // // //                     //     ),
// // // //                     //     items: const [
// // // //                     //       DropdownMenuItem(
// // // //                     //         value: 'Days',
// // // //                     //         child: Text('Days'),
// // // //                     //       ),
// // // //                     //       DropdownMenuItem(
// // // //                     //         value: 'Weeks',
// // // //                     //         child: Text('Weeks'),
// // // //                     //       ),
// // // //                     //       DropdownMenuItem(
// // // //                     //         value: 'Months',
// // // //                     //         child: Text('Months'),
// // // //                     //       ),
// // // //                     //     ],
// // // //                     //     onChanged: (value) {
// // // //                     //       if (value == null) return;

// // // //                     //       setDialogState(() {
// // // //                     //         dialogDurationUnit = value;
// // // //                     //       });
// // // //                     //     },
// // // //                     //   ),
// // // //                     // ],
// // // //                   ],
// // // //                 ),
// // // //               ),
// // // //             ),
// // // //             actionsPadding: const EdgeInsets.fromLTRB(
// // // //               18,
// // // //               0,
// // // //               18,
// // // //               16,
// // // //             ),
// // // //             actions: [
// // // //               Row(
// // // //                 children: [
// // // //                   Expanded(
// // // //                     child: OutlinedButton(
// // // //                       onPressed: isSubmitting
// // // //                           ? null
// // // //                           : () {
// // // //                               Navigator.pop(dialogContext);
// // // //                             },
// // // //                       style: OutlinedButton.styleFrom(
// // // //                         minimumSize: const Size(0, 48),
// // // //                         foregroundColor: Colors.black54,
// // // //                         side: BorderSide(
// // // //                           color: Colors.grey.shade300,
// // // //                         ),
// // // //                         shape: RoundedRectangleBorder(
// // // //                           borderRadius: BorderRadius.circular(12),
// // // //                         ),
// // // //                       ),
// // // //                       child: const Text('Cancel'),
// // // //                     ),
// // // //                   ),

// // // //                   const SizedBox(width: 10),

// // // //                   Expanded(
// // // //                     child: ElevatedButton(
// // // //                       onPressed: isSubmitting
// // // //                           ? null
// // // //                           : () async {
// // // //                               // Save selected learning mode.
// // // //                               learningMode = dialogLearningMode;

// // // //                               learningDurationUnit =
// // // //                                   dialogDurationUnit;

// // // //                               startDate = dialogStartDate;

// // // //                               if (learningMode == 'SpecificTime') {
// // // //                                 learningDurationController.text =
// // // //                                     learningDurationDialog.text.trim();
// // // //                               } else {
// // // //                                 learningDurationController.clear();
// // // //                               }

// // // //                               Navigator.pop(dialogContext);

// // // //                               await bookClassRequest();
// // // //                             },
// // // //                       style: _primaryButtonStyle(),
// // // //                       child: const Text('Send Request'),
// // // //                     ),
// // // //                   ),
// // // //                 ],
// // // //               ),
// // // //             ],
// // // //           );
// // // //         },
// // // //       );
// // // //     },
// // // //   ).then((_) {
// // // //     learningDurationDialog.dispose();
// // // //   });
// // // // }


// // // //   // ============================================================
// // // //   // DIALOG HELPERS
// // // //   // ============================================================

// // // //   Widget _dialogSectionTitle(String title) {
// // // //     return Text(
// // // //       title,
// // // //       style: const TextStyle(
// // // //         fontWeight: FontWeight.bold,
// // // //         fontSize: 14,
// // // //         color: textColor,
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget _dialogInfo(IconData icon, String text) {
// // // //     return Container(
// // // //       width: double.infinity,
// // // //       margin: const EdgeInsets.only(top: 8),
// // // //       padding: const EdgeInsets.all(12),
// // // //       decoration: BoxDecoration(
// // // //         color: Colors.teal.shade50,
// // // //         borderRadius: BorderRadius.circular(11),
// // // //       ),
// // // //       child: Row(
// // // //         children: [
// // // //           Icon(icon, color: primaryColor, size: 19),
// // // //           const SizedBox(width: 9),
// // // //           Expanded(
// // // //             child: Text(
// // // //               text,
// // // //               style: const TextStyle(
// // // //                 color: darkPrimaryColor,
// // // //                 fontWeight: FontWeight.w600,
// // // //                 fontSize: 12,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget _informationBox(
// // // //     String title,
// // // //     String description,
// // // //     MaterialColor color,
// // // //   ) {
// // // //     return Container(
// // // //       width: double.infinity,
// // // //       padding: const EdgeInsets.all(12),
// // // //       decoration: BoxDecoration(
// // // //         color: color.shade50,
// // // //         borderRadius: BorderRadius.circular(12),
// // // //         border: Border.all(color: color.shade100),
// // // //       ),
// // // //       child: Column(
// // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // //         children: [
// // // //           Text(
// // // //             title,
// // // //             style: TextStyle(
// // // //               color: color.shade800,
// // // //               fontWeight: FontWeight.bold,
// // // //               fontSize: 12,
// // // //             ),
// // // //           ),
// // // //           const SizedBox(height: 4),
// // // //           Text(
// // // //             description,
// // // //             style: TextStyle(
// // // //               color: color.shade800,
// // // //               fontSize: 11,
// // // //               height: 1.45,
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   InputDecoration _inputDecoration(
// // // //     String hint,
// // // //     IconData icon,
// // // //   ) {
// // // //     return InputDecoration(
// // // //       hintText: hint,
// // // //       prefixIcon: Icon(icon, size: 19, color: primaryColor),
// // // //       filled: true,
// // // //       fillColor: Colors.grey.shade50,
// // // //       border: OutlineInputBorder(
// // // //         borderRadius: BorderRadius.circular(12),
// // // //         borderSide: BorderSide(color: Colors.grey.shade300),
// // // //       ),
// // // //       enabledBorder: OutlineInputBorder(
// // // //         borderRadius: BorderRadius.circular(12),
// // // //         borderSide: BorderSide(color: Colors.grey.shade300),
// // // //       ),
// // // //       focusedBorder: OutlineInputBorder(
// // // //         borderRadius: BorderRadius.circular(12),
// // // //         borderSide: const BorderSide(
// // // //           color: primaryColor,
// // // //           width: 1.5,
// // // //         ),
// // // //       ),
// // // //       contentPadding: const EdgeInsets.symmetric(
// // // //         horizontal: 12,
// // // //         vertical: 14,
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // BUTTON STYLE
// // // //   // ============================================================

// // // //   ButtonStyle _primaryButtonStyle() {
// // // //     return ElevatedButton.styleFrom(
// // // //       backgroundColor: primaryColor,
// // // //       foregroundColor: Colors.white,
// // // //       disabledBackgroundColor: Colors.grey.shade400,
// // // //       elevation: 0,
// // // //       minimumSize: const Size(double.infinity, 48),
// // // //       shape: RoundedRectangleBorder(
// // // //         borderRadius: BorderRadius.circular(12),
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // ERROR MESSAGE
// // // //   // ============================================================

// // // //   void _showError(String message) {
// // // //     if (!mounted) return;

// // // //     ScaffoldMessenger.of(context)
// // // //       ..hideCurrentSnackBar()
// // // //       ..showSnackBar(
// // // //         SnackBar(
// // // //           content: Text(message),
// // // //           backgroundColor: Colors.red.shade700,
// // // //           behavior: SnackBarBehavior.floating,
// // // //           duration: const Duration(seconds: 4),
// // // //         ),
// // // //       );
// // // //   }

// // // //   // ============================================================
// // // //   // MAIN SCREEN
// // // //   // ============================================================

// // // //   @override
// // // //   Widget build(BuildContext context) {
// // // //     return Scaffold(
// // // //       backgroundColor: backgroundColor,
// // // //       appBar: AppBar(
// // // //         elevation: 0,
// // // //         backgroundColor: Colors.white,
// // // //         foregroundColor: textColor,
// // // //         centerTitle: true,
// // // //         title: Column(
// // // //           children: [
// // // //             const Text(
// // // //               'FIND YOUR TUTOR',
// // // //               style: TextStyle(
// // // //                 color: primaryColor,
// // // //                 fontSize: 10,
// // // //                 fontWeight: FontWeight.bold,
// // // //                 letterSpacing: 1.5,
// // // //               ),
// // // //             ),
// // // //             const SizedBox(height: 3),
// // // //             Text(
// // // //               widget.courseName,
// // // //               maxLines: 1,
// // // //               overflow: TextOverflow.ellipsis,
// // // //               style: const TextStyle(
// // // //                 fontSize: 17,
// // // //                 fontWeight: FontWeight.bold,
// // // //                 color: textColor,
// // // //               ),
// // // //             ),
// // // //           ],
// // // //         ),
// // // //       ),
// // // //       body: Column(
// // // //         children: [
// // // //           // SEARCH AND SORTING
// // // //           Container(
// // // //             color: Colors.white,
// // // //             padding: const EdgeInsets.fromLTRB(16, 10, 16, 15),
// // // //             child: Column(
// // // //               children: [
// // // //                 TextField(
// // // //                   controller: searchController,
// // // //                   decoration: InputDecoration(
// // // //                     hintText: 'Search tutor by name or institute...',
// // // //                     prefixIcon: const Icon(
// // // //                       Icons.search,
// // // //                       color: primaryColor,
// // // //                     ),
// // // //                     filled: true,
// // // //                     fillColor: backgroundColor,
// // // //                     border: OutlineInputBorder(
// // // //                       borderRadius: BorderRadius.circular(13),
// // // //                       borderSide: BorderSide.none,
// // // //                     ),
// // // //                     contentPadding: const EdgeInsets.symmetric(
// // // //                       vertical: 13,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //                 const SizedBox(height: 10),
// // // //                 OutlinedButton.icon(onPressed: _showAdvancedFilters, icon: const Icon(Icons.tune), label: const Text('Advanced filters')),
// // // //                 const SizedBox(height: 11),
// // // //                 Row(
// // // //                   children: [
// // // //                     const Icon(
// // // //                       Icons.sort,
// // // //                       color: primaryColor,
// // // //                       size: 20,
// // // //                     ),
// // // //                     const SizedBox(width: 8),
// // // //                     const Text(
// // // //                       'Sort by',
// // // //                       style: TextStyle(
// // // //                         fontWeight: FontWeight.w600,
// // // //                         fontSize: 13,
// // // //                       ),
// // // //                     ),
// // // //                     const SizedBox(width: 12),
// // // //                     Expanded(
// // // //                       child: DropdownButtonFormField<String>(
// // // //                         value: sortBy,
// // // //                         isExpanded: true,
// // // //                         decoration: InputDecoration(
// // // //                           contentPadding:
// // // //                               const EdgeInsets.symmetric(
// // // //                             horizontal: 12,
// // // //                             vertical: 5,
// // // //                           ),
// // // //                           filled: true,
// // // //                           fillColor: backgroundColor,
// // // //                           border: OutlineInputBorder(
// // // //                             borderRadius: BorderRadius.circular(10),
// // // //                             borderSide: BorderSide.none,
// // // //                           ),
// // // //                         ),
// // // //                         items: const [
// // // //                           DropdownMenuItem(
// // // //                             value: 'feedback',
// // // //                             child: Text('Feedback'),
// // // //                           ),
// // // //                           DropdownMenuItem(
// // // //                             value: 'institute',
// // // //                             child: Text('Institute'),
// // // //                           ),
// // // //                           DropdownMenuItem(
// // // //                             value: 'grade',
// // // //                             child: Text('Grade'),
// // // //                           ),
// // // //                           DropdownMenuItem(
// // // //                             value: 'fee',
// // // //                             child: Text('Lowest Fee'),
// // // //                           ),
// // // //                         ],
// // // //                         onChanged: isLoading ? null : _changeSort,
// // // //                       ),
// // // //                     ),
// // // //                   ],
// // // //                 ),
// // // //               ],
// // // //             ),
// // // //           ),

// // // //           // SELECTED TUTORS SUMMARY
// // // //           if (selectedSlots.isNotEmpty)
// // // //             Container(
// // // //               width: double.infinity,
// // // //               margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
// // // //               padding: const EdgeInsets.all(13),
// // // //               decoration: BoxDecoration(
// // // //                 color: Colors.teal.shade50,
// // // //                 borderRadius: BorderRadius.circular(13),
// // // //                 border: Border.all(color: Colors.teal.shade100),
// // // //               ),
// // // //               child: Column(
// // // //                 crossAxisAlignment: CrossAxisAlignment.start,
// // // //                 children: [
// // // //                   Row(
// // // //                     children: [
// // // //                       const Icon(
// // // //                         Icons.event_available,
// // // //                         color: primaryColor,
// // // //                       ),
// // // //                       const SizedBox(width: 10),
// // // //                       Expanded(
// // // //                         child: Text(
// // // //                           '${selectedSlots.length} tutor(s) selected',
// // // //                           style: const TextStyle(
// // // //                             fontWeight: FontWeight.bold,
// // // //                             color: darkPrimaryColor,
// // // //                             fontSize: 12,
// // // //                           ),
// // // //                         ),
// // // //                       ),
// // // //                       TextButton(
// // // //                         onPressed: _clearSelection,
// // // //                         child: const Text(
// // // //                           'Clear',
// // // //                           style: TextStyle(color: primaryColor),
// // // //                         ),
// // // //                       ),
// // // //                     ],
// // // //                   ),
// // // //                   ...selectedSlots.entries
// // // //                       .toList()
// // // //                       .asMap()
// // // //                       .entries
// // // //                       .map((item) {
// // // //                     final position = item.key + 1;
// // // //                     final tutorId = item.value.key;
// // // //                     final slots = item.value.value;

// // // //                     final String slotsText = slots
// // // //                         .map(
// // // //                           (slot) =>
// // // //                               '${slot['day']} ${slot['time']}',
// // // //                         )
// // // //                         .join(', ');

// // // //                     return Padding(
// // // //                       padding: const EdgeInsets.only(top: 4),
// // // //                       child: Row(
// // // //                         children: [
// // // //                           Expanded(
// // // //                             child: Text(
// // // //                               '#$position  ${_getTutorNameById(tutorId)} | '
// // // //                               '$slotsText',
// // // //                               style: const TextStyle(
// // // //                                 fontSize: 11,
// // // //                                 color: darkPrimaryColor,
// // // //                               ),
// // // //                             ),
// // // //                           ),
// // // //                           InkWell(
// // // //                             onTap: () => _removeTutor(tutorId),
// // // //                             child: const Icon(
// // // //                               Icons.close,
// // // //                               size: 16,
// // // //                               color: Colors.black45,
// // // //                             ),
// // // //                           ),
// // // //                         ],
// // // //                       ),
// // // //                     );
// // // //                   }),
// // // //                 ],
// // // //               ),
// // // //             ),

// // // //           // INSTRUCTIONS
// // // //           Padding(
// // // //             padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
// // // //             child: Row(
// // // //               children: [
// // // //                 const Icon(
// // // //                   Icons.info_outline,
// // // //                   size: 17,
// // // //                   color: Colors.grey,
// // // //                 ),
// // // //                 const SizedBox(width: 7),
// // // //                 const Expanded(
// // // //                   child: Text(
// // // //                     'Select a time slot on each tutor you want. '
// // // //                     'You can choose multiple tutors, each with their own day and time. '
// // // //                     'The first selected tutor gets your request first.',
// // // //                     style: TextStyle(
// // // //                       color: Colors.black54,
// // // //                       fontSize: 11,
// // // //                       height: 1.4,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //               ],
// // // //             ),
// // // //           ),

// // // //           // TUTOR LIST
// // // //           Expanded(
// // // //             child: isLoading
// // // //                 ? const Center(
// // // //                     child: CircularProgressIndicator(
// // // //                       color: primaryColor,
// // // //                     ),
// // // //                   )
// // // //                 : filteredTutors.isEmpty
// // // //                     ? _buildEmptyView()
// // // //                     : RefreshIndicator(
// // // //                         color: primaryColor,
// // // //                         onRefresh: fetchTutors,
// // // //                         child: ListView.builder(
// // // //                           padding: const EdgeInsets.fromLTRB(
// // // //                             16,
// // // //                             8,
// // // //                             16,
// // // //                             20,
// // // //                           ),
// // // //                           itemCount: filteredTutors.length,
// // // //                           itemBuilder: (context, index) {
// // // //                             return _buildTutorCard(
// // // //                               filteredTutors[index],
// // // //                             );
// // // //                           },
// // // //                         ),
// // // //                       ),
// // // //           ),
// // // //         ],
// // // //       ),

// // // //       // BOTTOM REQUEST BUTTON
// // // //       bottomNavigationBar: selectedSlots.isNotEmpty
// // // //           ? SafeArea(
// // // //               child: Container(
// // // //                 padding: const EdgeInsets.all(14),
// // // //                 decoration: BoxDecoration(
// // // //                   color: Colors.white,
// // // //                   boxShadow: [
// // // //                     BoxShadow(
// // // //                       color: Colors.black.withOpacity(0.06),
// // // //                       blurRadius: 12,
// // // //                       offset: const Offset(0, -3),
// // // //                     ),
// // // //                   ],
// // // //                 ),
// // // //                 child: ElevatedButton.icon(
// // // //                   onPressed:
// // // //                       isSubmitting ? null : _showBookingDialog,
// // // //                   icon: const Icon(Icons.send_rounded),
// // // //                   label: Text(
// // // //                     'Continue with ${selectedSlots.length} Tutor(s)',
// // // //                   ),
// // // //                   style: _primaryButtonStyle(),
// // // //                 ),
// // // //               ),
// // // //             )
// // // //           : null,
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // EMPTY / ERROR VIEW
// // // //   // ============================================================

// // // //   Widget _buildEmptyView() {
// // // //     final hasError = errorMessage.isNotEmpty;

// // // //     return Center(
// // // //       child: Padding(
// // // //         padding: const EdgeInsets.all(25),
// // // //         child: Column(
// // // //           mainAxisAlignment: MainAxisAlignment.center,
// // // //           children: [
// // // //             Container(
// // // //               height: 90,
// // // //               width: 90,
// // // //               decoration: BoxDecoration(
// // // //                 color: Colors.grey.shade100,
// // // //                 shape: BoxShape.circle,
// // // //               ),
// // // //               child: Icon(
// // // //                 hasError
// // // //                     ? Icons.location_off_outlined
// // // //                     : Icons.person_search_outlined,
// // // //                 size: 43,
// // // //                 color: Colors.grey.shade400,
// // // //               ),
// // // //             ),
// // // //             const SizedBox(height: 17),
// // // //             Text(
// // // //               hasError ? 'Unable to Load Tutors' : 'No Tutors Found',
// // // //               style: const TextStyle(
// // // //                 fontSize: 17,
// // // //                 fontWeight: FontWeight.bold,
// // // //                 color: textColor,
// // // //               ),
// // // //             ),
// // // //             const SizedBox(height: 8),
// // // //             Text(
// // // //               hasError
// // // //                   ? errorMessage
// // // //                   : 'No tutors are currently available for this course.',
// // // //               textAlign: TextAlign.center,
// // // //               style: const TextStyle(
// // // //                 color: Colors.black54,
// // // //                 fontSize: 13,
// // // //                 height: 1.5,
// // // //               ),
// // // //             ),
// // // //             const SizedBox(height: 20),
// // // //             ElevatedButton.icon(
// // // //               onPressed: fetchTutors,
// // // //               icon: const Icon(Icons.refresh),
// // // //               label: const Text('Try Again'),
// // // //               style: ElevatedButton.styleFrom(
// // // //                 backgroundColor: primaryColor,
// // // //                 foregroundColor: Colors.white,
// // // //                 padding: const EdgeInsets.symmetric(
// // // //                   horizontal: 22,
// // // //                   vertical: 12,
// // // //                 ),
// // // //                 shape: RoundedRectangleBorder(
// // // //                   borderRadius: BorderRadius.circular(11),
// // // //                 ),
// // // //               ),
// // // //             ),
// // // //           ],
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // TUTOR CARD
// // // //   // ============================================================

// // // //   Widget _buildTutorCard(dynamic tutor) {
// // // //     if (tutor is! Map) {
// // // //       return const SizedBox.shrink();
// // // //     }

// // // //     final tutorId = _getTutorId(tutor);
// // // //     final tutorName = _getTutorName(tutor);

// // // //     final initials = tutorName
// // // //         .trim()
// // // //         .split(RegExp(r'\s+'))
// // // //         .where((word) => word.isNotEmpty)
// // // //         .map((word) => word[0])
// // // //         .take(2)
// // // //         .join()
// // // //         .toUpperCase();

// // // //     final rating = _getRating(tutor);
// // // //     final reviews = _getReviewCount(tutor);
// // // //     final distance = _getDistance(tutor);

// // // //     final grade = _getGrade(tutor);
// // // //     final institute = _getInstitute(tutor);
// // // //     final price = _getHourlyPrice(tutor);
// // // //     final location = _getLocation(tutor);

// // // //     final slots = _getSlots(tutor);

// // // //     final isSelected =
// // // //         tutorId != null && selectedSlots.containsKey(tutorId);

// // // //     final selectedSlotsOfTutor =
// // // //         isSelected ? selectedSlots[tutorId] : null;

// // // //     final teachers = _getPreviousTeachers(tutor);
// // // //     final languages = _getProgrammingLanguages(tutor);
// // // //     final labCompleted = _getLabCompleted(tutor);

// // // //     // NOTE: no "tutorId!" and no "tutorId == null" here —
// // // //     // the analyzer promotes tutorId through the isSelected
// // // //     // boolean, so both would be flagged. indexWhere()
// // // //     // compares safely under every analyzer version and
// // // //     // keeps the badge null unless the tutor is selected.
// // // //     final selectionNumber = isSelected
// // // //         ? selectedSlots.keys.toList().indexWhere((id) => id == tutorId) + 1
// // // //         : null;

// // // //     return Container(
// // // //       margin: const EdgeInsets.only(bottom: 16),
// // // //       padding: const EdgeInsets.all(16),
// // // //       decoration: BoxDecoration(
// // // //         color: Colors.white,
// // // //         borderRadius: BorderRadius.circular(18),
// // // //         border: Border.all(
// // // //           color: isSelected
// // // //               ? primaryColor
// // // //               : Colors.grey.shade200,
// // // //           width: isSelected ? 1.6 : 1,
// // // //         ),
// // // //         boxShadow: [
// // // //           BoxShadow(
// // // //             color: Colors.black.withOpacity(0.035),
// // // //             blurRadius: 12,
// // // //             offset: const Offset(0, 4),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //       child: Column(
// // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // //         children: [
// // // //           // TUTOR HEADER
// // // //           Row(
// // // //             children: [
// // // //               Container(
// // // //                 height: 52,
// // // //                 width: 52,
// // // //                 decoration: BoxDecoration(
// // // //                   color: Colors.teal.shade50,
// // // //                   borderRadius: BorderRadius.circular(14),
// // // //                 ),
// // // //                 child: Center(
// // // //                   child: Text(
// // // //                     initials.isEmpty ? 'T' : initials,
// // // //                     style: const TextStyle(
// // // //                       fontSize: 18,
// // // //                       fontWeight: FontWeight.bold,
// // // //                       color: primaryColor,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //               ),
// // // //               const SizedBox(width: 11),
// // // //               Expanded(
// // // //                 child: Column(
// // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // //                   children: [
// // // //                     Text(
// // // //                       tutorName,
// // // //                       maxLines: 1,
// // // //                       overflow: TextOverflow.ellipsis,
// // // //                       style: const TextStyle(
// // // //                         fontSize: 16,
// // // //                         fontWeight: FontWeight.bold,
// // // //                         color: textColor,
// // // //                       ),
// // // //                     ),
// // // //                     const SizedBox(height: 5),
// // // //                     Row(
// // // //                       children: [
// // // //                         const Icon(
// // // //                           Icons.star_rounded,
// // // //                           color: Colors.amber,
// // // //                           size: 17,
// // // //                         ),
// // // //                         const SizedBox(width: 4),
// // // //                         Text(
// // // //                           '${rating.toStringAsFixed(1)} ($reviews reviews)',
// // // //                           style: const TextStyle(
// // // //                             fontSize: 11,
// // // //                             color: Colors.black54,
// // // //                             fontWeight: FontWeight.w600,
// // // //                           ),
// // // //                         ),
// // // //                       ],
// // // //                     ),
// // // //                   ],
// // // //                 ),
// // // //               ),
// // // //               if (selectionNumber != null)
// // // //                 Container(
// // // //                   padding: const EdgeInsets.symmetric(
// // // //                     horizontal: 9,
// // // //                     vertical: 6,
// // // //                   ),
// // // //                   decoration: BoxDecoration(
// // // //                     color: primaryColor,
// // // //                     borderRadius: BorderRadius.circular(9),
// // // //                   ),
// // // //                   child: Text(
// // // //                     '#$selectionNumber',
// // // //                     style: const TextStyle(
// // // //                       color: Colors.white,
// // // //                       fontSize: 12,
// // // //                       fontWeight: FontWeight.bold,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //             ],
// // // //           ),

// // // //           if (isSelected &&
// // // //               selectedSlotsOfTutor != null &&
// // // //               selectedSlotsOfTutor.isNotEmpty) ...[
// // // //             const SizedBox(height: 10),
// // // //             _statusLabel(
// // // //               'Selected: '
// // // //               '${selectedSlotsOfTutor.map((slot) => '${slot['day']} ${slot['time']}').join(', ')}'
// // // //               ' — queue position $selectionNumber',
// // // //               Icons.check_circle,
// // // //               Colors.green,
// // // //             ),
// // // //           ],

// // // //           const SizedBox(height: 15),

// // // //           // LOCATION
// // // //           Row(
// // // //             children: [
// // // //               const Icon(
// // // //                 Icons.location_on_outlined,
// // // //                 size: 17,
// // // //                 color: primaryColor,
// // // //               ),
// // // //               const SizedBox(width: 6),
// // // //               Expanded(
// // // //                 child: Text(
// // // //                   location,
// // // //                   maxLines: 2,
// // // //                   overflow: TextOverflow.ellipsis,
// // // //                   style: const TextStyle(
// // // //                     fontSize: 12,
// // // //                     color: Colors.black54,
// // // //                   ),
// // // //                 ),
// // // //               ),
// // // //               const Icon(
// // // //                 Icons.near_me_outlined,
// // // //                 size: 15,
// // // //                 color: Colors.grey,
// // // //               ),
// // // //               const SizedBox(width: 4),
// // // //               Text(
// // // //                 '${distance.toStringAsFixed(2)} km',
// // // //                 style: const TextStyle(
// // // //                   fontSize: 11,
// // // //                   color: Colors.black54,
// // // //                 ),
// // // //               ),
// // // //             ],
// // // //           ),

// // // //           const SizedBox(height: 14),

// // // //           _buildDetailRow(
// // // //             Icons.school_outlined,
// // // //             'Grade',
// // // //             grade,
// // // //           ),

// // // //           _buildDetailRow(
// // // //             Icons.account_balance_outlined,
// // // //             'Institute',
// // // //             institute,
// // // //           ),

// // // //           _buildDetailRow(
// // // //             Icons.payments_outlined,
// // // //             'Hourly Fee',
// // // //             price,
// // // //             valueColor: primaryColor,
// // // //           ),

// // // //           const SizedBox(height: 15),

// // // //           // PREVIOUS TEACHERS
// // // //           _buildSectionHeading(
// // // //             Icons.person_search_outlined,
// // // //             'Previously Studied Under',
// // // //           ),

// // // //           const SizedBox(height: 9),

// // // //           if (teachers.isEmpty)
// // // //             _emptyDetail(
// // // //               'No previous teacher information provided.',
// // // //             )
// // // //           else
// // // //             ...teachers.map((teacher) {
// // // //               if (teacher is! Map) {
// // // //                 return const SizedBox.shrink();
// // // //               }

// // // //               final name = _displayValue(
// // // //                 teacher['teacher_name'],
// // // //                 'Unknown Teacher',
// // // //               );

// // // //               final teacherInstitute = _displayValue(
// // // //                 teacher['institute'],
// // // //               );

// // // //               final year = _displayValue(
// // // //                 teacher['study_year'],
// // // //               );

// // // //               final description = _displayValue(
// // // //                 teacher['description'],
// // // //                 '',
// // // //               );

// // // //               return Container(
// // // //                 width: double.infinity,
// // // //                 margin: const EdgeInsets.only(bottom: 7),
// // // //                 padding: const EdgeInsets.all(11),
// // // //                 decoration: BoxDecoration(
// // // //                   color: Colors.grey.shade50,
// // // //                   borderRadius: BorderRadius.circular(10),
// // // //                 ),
// // // //                 child: Column(
// // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // //                   children: [
// // // //                     Text(
// // // //                       name,
// // // //                       style: const TextStyle(
// // // //                         fontSize: 13,
// // // //                         fontWeight: FontWeight.bold,
// // // //                       ),
// // // //                     ),
// // // //                     const SizedBox(height: 4),
// // // //                     Text(
// // // //                       'Institute: $teacherInstitute',
// // // //                       style: const TextStyle(
// // // //                         fontSize: 11,
// // // //                         color: Colors.black54,
// // // //                       ),
// // // //                     ),
// // // //                     if (year != 'Not provided')
// // // //                       Text(
// // // //                         'Study year: $year',
// // // //                         style: const TextStyle(
// // // //                           fontSize: 11,
// // // //                           color: Colors.black54,
// // // //                         ),
// // // //                       ),
// // // //                     if (description.isNotEmpty)
// // // //                       Text(
// // // //                         'Details: $description',
// // // //                         style: const TextStyle(
// // // //                           fontSize: 11,
// // // //                           color: Colors.black54,
// // // //                         ),
// // // //                       ),
// // // //                   ],
// // // //                 ),
// // // //               );
// // // //             }),

// // // //           const SizedBox(height: 12),

// // // //           // LAB STATUS
// // // //           _buildSectionHeading(
// // // //             Icons.science_outlined,
// // // //             'Course Lab',
// // // //           ),

// // // //           const SizedBox(height: 8),

// // // //           _statusLabel(
// // // //             labCompleted
// // // //                 ? 'Lab Completed'
// // // //                 : 'Lab Not Completed / Not Confirmed',
// // // //             labCompleted
// // // //                 ? Icons.check_circle
// // // //                 : Icons.info_outline,
// // // //             labCompleted ? Colors.green : Colors.orange,
// // // //           ),

// // // //           const SizedBox(height: 15),

// // // //           // PROGRAMMING LANGUAGES
// // // //           _buildSectionHeading(
// // // //             Icons.code,
// // // //             'Programming Languages',
// // // //           ),

// // // //           const SizedBox(height: 8),

// // // //           if (languages.isEmpty)
// // // //             _emptyDetail(
// // // //               'No programming languages provided for this course.',
// // // //             )
// // // //           else
// // // //             Wrap(
// // // //               spacing: 7,
// // // //               runSpacing: 7,
// // // //               children: languages.map((language) {
// // // //                 final name = language is Map
// // // //                     ? _displayValue(
// // // //                         language['language_name'],
// // // //                         'Unknown',
// // // //                       )
// // // //                     : language.toString();

// // // //                 return Container(
// // // //                   padding: const EdgeInsets.symmetric(
// // // //                     horizontal: 11,
// // // //                     vertical: 7,
// // // //                   ),
// // // //                   decoration: BoxDecoration(
// // // //                     color: Colors.deepPurple.shade50,
// // // //                     borderRadius: BorderRadius.circular(20),
// // // //                   ),
// // // //                   child: Text(
// // // //                     name,
// // // //                     style: TextStyle(
// // // //                       color: Colors.deepPurple.shade700,
// // // //                       fontSize: 12,
// // // //                       fontWeight: FontWeight.w600,
// // // //                     ),
// // // //                   ),
// // // //                 );
// // // //               }).toList(),
// // // //             ),

// // // //           const SizedBox(height: 17),

// // // //           // AVAILABLE SLOTS
// // // //           _buildSectionHeading(
// // // //             Icons.schedule,
// // // //             'Available Time Slots',
// // // //           ),

// // // //           const SizedBox(height: 10),

// // // //           if (slots.isEmpty)
// // // //             _emptyDetail('No available time slots.')
// // // //           else
// // // //             ...slots.map((slot) {
// // // //               return _buildAvailableSlot(
// // // //                 tutorId: tutorId,
// // // //                 day: slot['day'].toString(),
// // // //                 time: slot['time'].toString(),
// // // //               );
// // // //             }),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // SECTION HEADING
// // // //   // ============================================================

// // // //   Widget _buildSectionHeading(
// // // //     IconData icon,
// // // //     String title,
// // // //   ) {
// // // //     return Row(
// // // //       children: [
// // // //         Icon(
// // // //           icon,
// // // //           color: primaryColor,
// // // //           size: 18,
// // // //         ),
// // // //         const SizedBox(width: 7),
// // // //         Text(
// // // //           title,
// // // //           style: const TextStyle(
// // // //             fontWeight: FontWeight.bold,
// // // //             fontSize: 13,
// // // //             color: textColor,
// // // //           ),
// // // //         ),
// // // //       ],
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // DETAIL ROW
// // // //   // ============================================================

// // // //   Widget _buildDetailRow(
// // // //     IconData icon,
// // // //     String title,
// // // //     String value, {
// // // //     Color? valueColor,
// // // //   }) {
// // // //     return Container(
// // // //       margin: const EdgeInsets.only(bottom: 7),
// // // //       padding: const EdgeInsets.symmetric(
// // // //         horizontal: 11,
// // // //         vertical: 10,
// // // //       ),
// // // //       decoration: BoxDecoration(
// // // //         color: Colors.grey.shade50,
// // // //         borderRadius: BorderRadius.circular(10),
// // // //       ),
// // // //       child: Row(
// // // //         children: [
// // // //           Icon(
// // // //             icon,
// // // //             size: 18,
// // // //             color: primaryColor,
// // // //           ),
// // // //           const SizedBox(width: 9),
// // // //           SizedBox(
// // // //             width: 75,
// // // //             child: Text(
// // // //               title,
// // // //               style: const TextStyle(
// // // //                 fontSize: 12,
// // // //                 color: Colors.black54,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //           const SizedBox(width: 6),
// // // //           Expanded(
// // // //             child: Text(
// // // //               value,
// // // //               textAlign: TextAlign.end,
// // // //               style: TextStyle(
// // // //                 fontSize: 12,
// // // //                 fontWeight: FontWeight.bold,
// // // //                 color: valueColor ?? textColor,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // STATUS LABEL
// // // //   // ============================================================

// // // //   Widget _statusLabel(
// // // //     String title,
// // // //     IconData icon,
// // // //     Color color,
// // // //   ) {
// // // //     return Container(
// // // //       padding: const EdgeInsets.symmetric(
// // // //         horizontal: 10,
// // // //         vertical: 7,
// // // //       ),
// // // //       decoration: BoxDecoration(
// // // //         color: color.withOpacity(0.09),
// // // //         borderRadius: BorderRadius.circular(8),
// // // //       ),
// // // //       child: Row(
// // // //         mainAxisSize: MainAxisSize.min,
// // // //         children: [
// // // //           Icon(icon, size: 15, color: color),
// // // //           const SizedBox(width: 6),
// // // //           Flexible(
// // // //             child: Text(
// // // //               title,
// // // //               style: TextStyle(
// // // //                 fontSize: 11,
// // // //                 color: color,
// // // //                 fontWeight: FontWeight.w600,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // EMPTY DETAIL
// // // //   // ============================================================

// // // //   Widget _emptyDetail(String message) {
// // // //     return Container(
// // // //       width: double.infinity,
// // // //       padding: const EdgeInsets.all(10),
// // // //       decoration: BoxDecoration(
// // // //         color: Colors.grey.shade50,
// // // //         borderRadius: BorderRadius.circular(9),
// // // //       ),
// // // //       child: Text(
// // // //         message,
// // // //         style: const TextStyle(
// // // //           fontSize: 11,
// // // //           color: Colors.grey,
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // AVAILABLE SLOT (PER TUTOR)
// // // //   // ============================================================

// // // //   Widget _buildAvailableSlot({
// // // //     required int? tutorId,
// // // //     required String day,
// // // //     required String time,
// // // //   }) {
// // // //     final isSelected = tutorId != null &&
// // // //         _isSlotSelected(tutorId, day, time);

// // // //     return Container(
// // // //       margin: const EdgeInsets.only(bottom: 8),
// // // //       padding: const EdgeInsets.symmetric(
// // // //         horizontal: 10,
// // // //         vertical: 9,
// // // //       ),
// // // //       decoration: BoxDecoration(
// // // //         color: isSelected
// // // //             ? Colors.teal.shade50
// // // //             : Colors.grey.shade50,
// // // //         borderRadius: BorderRadius.circular(11),
// // // //         border: Border.all(
// // // //           color: isSelected
// // // //               ? primaryColor
// // // //               : Colors.grey.shade200,
// // // //         ),
// // // //       ),
// // // //       child: Row(
// // // //         children: [
// // // //           const Icon(
// // // //             Icons.calendar_today_outlined,
// // // //             size: 15,
// // // //             color: primaryColor,
// // // //           ),
// // // //           const SizedBox(width: 7),
// // // //           Expanded(
// // // //             flex: 3,
// // // //             child: Text(
// // // //               day,
// // // //               style: const TextStyle(
// // // //                 fontSize: 12,
// // // //                 fontWeight: FontWeight.w600,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //           const Icon(
// // // //             Icons.access_time,
// // // //             size: 15,
// // // //             color: primaryColor,
// // // //           ),
// // // //           const SizedBox(width: 6),
// // // //           Expanded(
// // // //             flex: 4,
// // // //             child: Text(
// // // //               time,
// // // //               style: const TextStyle(
// // // //                 fontSize: 11,
// // // //                 fontWeight: FontWeight.w600,
// // // //               ),
// // // //             ),
// // // //           ),
// // // //           const SizedBox(width: 5),
// // // //           SizedBox(
// // // //             height: 34,
// // // //             child: ElevatedButton(
// // // //               onPressed: tutorId == null
// // // //                   ? null
// // // //                   : () => _toggleSlot(tutorId, day, time),
// // // //               style: ElevatedButton.styleFrom(
// // // //                 backgroundColor: isSelected
// // // //                     ? darkPrimaryColor
// // // //                     : primaryColor,
// // // //                 foregroundColor: Colors.white,
// // // //                 elevation: 0,
// // // //                 padding: const EdgeInsets.symmetric(
// // // //                   horizontal: 11,
// // // //                 ),
// // // //                 shape: RoundedRectangleBorder(
// // // //                   borderRadius: BorderRadius.circular(8),
// // // //                 ),
// // // //               ),
// // // //               child: Text(
// // // //                 isSelected ? 'Selected' : 'Select',
// // // //                 style: const TextStyle(fontSize: 10),
// // // //               ),
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }
// // // // }
































// // // // // import 'dart:convert';
// // // // // import 'package:flutter/material.dart';
// // // // // import 'package:house_of_tutor/services/api_client.dart';
// // // // // import 'package:house_of_tutor/services/auth_store.dart';

// // // // // class StudentFindTutor extends StatefulWidget {
// // // // //   final int courseId;
// // // // //   final String courseName;
// // // // //   final double? userLat;
// // // // //   final double? userLng;

// // // // //   const StudentFindTutor({
// // // // //     super.key,
// // // // //     required this.courseId,
// // // // //     required this.courseName,
// // // // //     this.userLat,
// // // // //     this.userLng,
// // // // //   });

// // // // //   @override
// // // // //   State<StudentFindTutor> createState() => _StudentFindTutorState();
// // // // // }

// // // // // class _StudentFindTutorState extends State<StudentFindTutor> {
// // // // //   // ============================================================
// // // // //   // COLORS
// // // // //   // ============================================================

// // // // //   static const Color primaryColor = Color(0xFF1E8E7E);
// // // // //   static const Color darkPrimaryColor = Color(0xFF176B60);
// // // // //   static const Color backgroundColor = Color(0xFFF4F6F8);
// // // // //   static const Color textColor = Color(0xFF263238);

// // // // //   // ============================================================
// // // // //   // STATE
// // // // //   // ============================================================

// // // // //   bool isLoading = true;
// // // // //   bool isSubmitting = false;

// // // // //   List<dynamic> tutorsList = [];
// // // // //   List<dynamic> filteredTutors = [];

// // // // //   String errorMessage = '';
// // // // //   String sortBy = 'feedback';
// // // //   // Advanced tutor filters (values are applied together with name search).
// // // //   double? minRating, minFee, maxFee;
// // // //   int? minExperience;
// // // //   String qualificationFilter = '';
// // // //   bool labOnly = false;
// // // //   final minRatingController = TextEditingController();
// // // //   final minFeeController = TextEditingController();
// // // //   final maxFeeController = TextEditingController();
// // // //   final experienceController = TextEditingController();
// // // //   final qualificationController = TextEditingController();

// // // // //   final TextEditingController searchController =
// // // // //       TextEditingController();

// // // // //   final TextEditingController learningDurationController =
// // // // //       TextEditingController();

// // // // //   // Each tutor has its OWN selected weekly slots.
// // // // //   // Key = tutorId, Value = list of {'day': ..., 'time': ...}
// // // // //   // The enrolled course plan decides how many slots per week
// // // // //   // each tutor needs (Normal = 1, Fast Track 8w/2 = 2, Fast
// // // // //   // Track 4w/4 = 4). The backend rejects the request when a
// // // // //   // tutor does not have exactly that many slots.
// // // // //   // Map literal is a LinkedHashMap, so selection order
// // // // //   // (queue order) is preserved.
// // // // //   final Map<int, List<Map<String, String>>> selectedSlots =
// // // // //       <int, List<Map<String, String>>>{};

// // // // //   // Filled from the search response wrapper (plan_type /
// // // // //   // required_slots_per_week) so the dialog and the pre-submit
// // // // //   // check can enforce the enrolled plan. The backend takes
// // // // //   // the plan from the student's enrollment, NOT from the
// // // // //   // request body, so there is no plan selector anymore.
// // // // //   String enrolledPlanType = '';
// // // // //   int requiredSlotsPerWeek = 0;

// // // // //   String learningMode = 'FullTime';
// // // // //   String learningDurationUnit = 'Days';

// // // // //   DateTime startDate = DateTime.now();

// // // // //   @override
// // // // //   void initState() {
// // // // //     super.initState();
// // // // //     searchController.addListener(_filterTutors);
// // // // //     fetchTutors();
// // // // //   }

// // // // //   @override
// // // // //   void dispose() {
// // // // //     searchController.dispose();
// // // // //     learningDurationController.dispose();
// // // // //     minRatingController.dispose();
// // // // //     minFeeController.dispose();
// // // // //     maxFeeController.dispose();
// // // // //     experienceController.dispose();
// // // // //     qualificationController.dispose();
// // // // // //     super.dispose();
// // // // //   }

// // // // //   // ============================================================
// // // // //   // LOCATION
// // // // //   // ============================================================

// // // // //   bool _isValidLatitude(double value) =>
// // // // //       value >= -90 && value <= 90;

// // // // //   bool _isValidLongitude(double value) =>
// // // // //       value >= -180 && value <= 180;

// // // // //   Future<Map<String, double>?> _getUserLocation() async {
// // // // //     if (widget.userLat != null &&
// // // // //         widget.userLng != null &&
// // // // //         _isValidLatitude(widget.userLat!) &&
// // // // //         _isValidLongitude(widget.userLng!)) {
// // // // //       return {
// // // // //         'latitude': widget.userLat!,
// // // // //         'longitude': widget.userLng!,
// // // // //       };
// // // // //     }

// // // // //     await AuthStore.instance.hydrate();

// // // // //     final lat = AuthStore.instance.lastLat;
// // // // //     final lng = AuthStore.instance.lastLng;

// // // // //     if (lat == null || lng == null) return null;

// // // // //     if (!_isValidLatitude(lat) || !_isValidLongitude(lng)) {
// // // // //       return null;
// // // // //     }

// // // // //     return {
// // // // //       'latitude': lat,
// // // // //       'longitude': lng,
// // // // //     };
// // // // //   }

// // // // //   // ============================================================
// // // // //   // GENERAL HELPERS
// // // // //   // ============================================================

// // // // //   String _displayValue(
// // // // //     dynamic value, [
// // // // //     String fallback = 'Not provided',
// // // // //   ]) {
// // // // //     if (value == null) return fallback;

// // // // //     final result = value.toString().trim();

// // // // //     if (result.isEmpty || result.toLowerCase() == 'null') {
// // // // //       return fallback;
// // // // //     }

// // // // //     return result;
// // // // //   }

// // // // //   dynamic _firstValue(Map item, List<String> keys) {
// // // // //     for (final key in keys) {
// // // // //       final value = item[key];

// // // // //       if (value != null &&
// // // // //           value.toString().trim().isNotEmpty) {
// // // // //         return value;
// // // // //       }
// // // // //     }

// // // // //     return null;
// // // // //   }

// // // // //   double _toDouble(dynamic value) {
// // // // //     if (value is num) return value.toDouble();
// // // // //     return double.tryParse(value?.toString().trim() ?? '') ?? 0;
// // // // //   }

// // // // //   int _toInt(dynamic value) {
// // // // //     if (value is num) return value.toInt();
// // // // //     return int.tryParse(value?.toString().trim() ?? '') ?? 0;
// // // // //   }

// // // // //   int? _toIntNullable(dynamic value) {
// // // // //     if (value is num) return value.toInt();
// // // // //     return int.tryParse(value?.toString().trim() ?? '');
// // // // //   }

// // // // //   bool _toBool(dynamic value) {
// // // // //     if (value == true) return true;
// // // // //     if (value == false || value == null) return false;

// // // // //     return value.toString().toLowerCase() == 'true' ||
// // // // //         value.toString() == '1';
// // // // //   }

// // // // //   String _formatDate(DateTime date) {
// // // // //     final year = date.year.toString().padLeft(4, '0');
// // // // //     final month = date.month.toString().padLeft(2, '0');
// // // // //     final day = date.day.toString().padLeft(2, '0');

// // // // //     return '$year-$month-$day';
// // // // //   }

// // // // //   String _formatDisplayDate(DateTime date) {
// // // // //     return '${date.day.toString().padLeft(2, '0')}/'
// // // // //         '${date.month.toString().padLeft(2, '0')}/'
// // // // //         '${date.year}';
// // // // //   }

// // // // //   String _extractErrorMessage(dynamic data, String fallback) {
// // // // //     if (data is Map) {
// // // // //       final message = data['message'] ?? data['error'];

// // // // //       if (message != null &&
// // // // //           message.toString().trim().isNotEmpty) {
// // // // //         return message.toString();
// // // // //       }
// // // // //     }

// // // // //     return fallback;
// // // // //   }

// // // // //   // ============================================================
// // // // //   // TUTOR INFORMATION
// // // // //   // ============================================================

// // // // //   int? _getTutorId(dynamic tutor) {
// // // // //     if (tutor is! Map) return null;

// // // // //     return _toIntNullable(
// // // // //       _firstValue(tutor, [
// // // // //         'tutor_id',
// // // // //         'tutorId',
// // // // //         'id',
// // // // //       ]),
// // // // //     );
// // // // //   }

// // // // //   String _getTutorName(dynamic tutor) {
// // // // //     if (tutor is! Map) return 'Tutor';

// // // // //     return _displayValue(
// // // // //       _firstValue(tutor, [
// // // // //         'tutor_name',
// // // // //         'tutorName',
// // // // //         'name',
// // // // //         'full_name',
// // // // //         'fullName',
// // // // //       ]),
// // // // //       'Tutor',
// // // // //     );
// // // // //   }

// // // // //   String _getTutorNameById(int tutorId) {
// // // // //     for (final tutor in tutorsList) {
// // // // //       if (_getTutorId(tutor) == tutorId) {
// // // // //         return _getTutorName(tutor);
// // // // //       }
// // // // //     }
// // // // //     return 'Tutor #$tutorId';
// // // // //   }

// // // // //   String _getInstitute(dynamic tutor) {
// // // // //     if (tutor is! Map) return 'Not provided';

// // // // //     return _displayValue(
// // // // //       _firstValue(tutor, ['institute', 'Institute']),
// // // // //     );
// // // // //   }

// // // // //   String _getGrade(dynamic tutor) {
// // // // //     if (tutor is! Map) return 'Not provided';

// // // // //     return _displayValue(
// // // // //       _firstValue(tutor, ['grade', 'Grade']),
// // // // //     );
// // // // //   }

// // // // //   String _getHourlyPrice(dynamic tutor) {
// // // // //     if (tutor is! Map) return 'Not provided';

// // // // //     final value = _firstValue(tutor, [
// // // // //       'hourly_rate',
// // // // //       'hourlyRate',
// // // // //     ]);

// // // // //     if (value == null) return 'Not provided';

// // // // //     final amount = double.tryParse(value.toString());

// // // // //     if (amount == null) return 'Not provided';

// // // // //     final formatted = amount == amount.roundToDouble()
// // // // //         ? amount.toStringAsFixed(0)
// // // // //         : amount.toStringAsFixed(2);

// // // // //     return 'Rs. $formatted / hour';
// // // // //   }

// // // // //   double _getRating(dynamic tutor) {
// // // // //     if (tutor is! Map) return 0;

// // // // //     return _toDouble(
// // // // //       _firstValue(tutor, [
// // // // //         'average_rating',
// // // // //         'averageRating',
// // // // //       ]),
// // // // //     );
// // // // //   }

// // // // //   int _getReviewCount(dynamic tutor) {
// // // // //     if (tutor is! Map) return 0;

// // // // //     return _toInt(
// // // // //       _firstValue(tutor, [
// // // // //         'total_reviews',
// // // // //         'totalReviews',
// // // // //       ]),
// // // // //     );
// // // // //   }

// // // // //   String _getLocation(dynamic tutor) {
// // // // //     if (tutor is! Map) return 'Location unavailable';

// // // // //     return _displayValue(
// // // // //       _firstValue(tutor, ['location', 'address']),
// // // // //       'Location unavailable',
// // // // //     );
// // // // //   }

// // // // //   double _getDistance(dynamic tutor) {
// // // // //     if (tutor is! Map) return 0;
// // // // //     return _toDouble(tutor['distance']);
// // // // //   }

// // // // //   List<dynamic> _getPreviousTeachers(dynamic tutor) {
// // // // //     if (tutor is! Map) return [];

// // // // //     final data = tutor['previous_teachers'];
// // // // //     return data is List ? data : [];
// // // // //   }

// // // // //   List<dynamic> _getProgrammingLanguages(dynamic tutor) {
// // // // //     if (tutor is! Map) return [];

// // // // //     final data = tutor['programming_languages'];
// // // // //     return data is List ? data : [];
// // // // //   }

// // // // //   bool _getLabCompleted(dynamic tutor) {
// // // // //     if (tutor is! Map) return false;
// // // // //     return _toBool(tutor['lab_completed']);
// // // // //   }

// // // // //   // ============================================================
// // // // //   // AVAILABLE SLOTS
// // // // //   // ============================================================

// // // // //   List<dynamic> _getSlots(dynamic tutor) {
// // // // //     if (tutor is! Map) return [];

// // // // //     final rawSlots = tutor['common_slots'];

// // // // //     if (rawSlots is! List) return [];

// // // // //     return rawSlots.where((slot) {
// // // // //       if (slot is! Map) return false;

// // // // //       final day = slot['day']?.toString().trim() ?? '';
// // // // //       final time = slot['time']?.toString().trim() ?? '';

// // // // //       // If the backend supplies is_available, respect its value.
// // // // //       // If the property is absent, the slot is treated as available.
// // // // //       final availability = slot['is_available'];

// // // // //       final available =
// // // // //           availability == null || _toBool(availability);

// // // // //       return available && day.isNotEmpty && time.isNotEmpty;
// // // // //     }).toList();
// // // // //   }

// // // // //   // ============================================================
// // // // //   // FETCH VISITING TUTORS
// // // // //   // ============================================================

// // // // //   Future<void> fetchTutors() async {
// // // // //     if (!mounted) return;

// // // // //     setState(() {
// // // // //       isLoading = true;
// // // // //       errorMessage = '';
// // // // //     });

// // // // //     try {
// // // // //       final location = await _getUserLocation();

// // // // //       if (location == null) {
// // // // //         throw Exception(
// // // // //           'Your location is not available. Please update your location and try again.',
// // // // //         );
// // // // //       }

// // // // //       final userLat = location['latitude']!;
// // // // //       final userLng = location['longitude']!;

// // // // //       final endpoint =
// // // // //           '/api/Student/search-by-time-location-visiting-tutor'
// // // // //           '?userLat=$userLat'
// // // // //           '&userLng=$userLng'
// // // // //           '&courseId=${widget.courseId}'
// // // // //           '&sortBy=$sortBy';

// // // // //       debugPrint('VISITING TUTOR SEARCH: $endpoint');

// // // // //       final response = await ApiClient.get(endpoint);

// // // // //       debugPrint('Search Status: ${response.statusCode}');
// // // // //       debugPrint('Search Response: ${response.body}');

// // // // //       final data = await ApiClient.decodeJson(response);

// // // // //       if (!mounted) return;

// // // // //       if (response.statusCode >= 200 &&
// // // // //           response.statusCode < 300) {
// // // // //         List<dynamic> tutors = [];

// // // // //         if (data is Map && data['tutors'] is List) {
// // // // //           tutors = data['tutors'];
// // // // //         } else if (data is List) {
// // // // //           tutors = data;
// // // // //         }

// // // // //         if (data is Map) {
// // // // //           enrolledPlanType =
// // // // //               data['plan_type']?.toString() ?? '';

// // // // //           final dynamic required =
// // // // //               data['required_slots_per_week'];

// // // // //           requiredSlotsPerWeek =
// // // // //               required is num ? required.toInt() : 0;
// // // // //         }

// // // // //         setState(() {
// // // // //           tutorsList = tutors;
// // // // //           filteredTutors = List.from(tutors);
// // // // //           errorMessage = '';
// // // // //           isLoading = false;
// // // // //         });

// // // // //         _filterTutors();
// // // // //       } else {
// // // // //         setState(() {
// // // // //           tutorsList = [];
// // // // //           filteredTutors = [];
// // // // //           errorMessage = _extractErrorMessage(
// // // // //             data,
// // // // //             'No tutors available.',
// // // // //           );
// // // // //           isLoading = false;
// // // // //         });
// // // // //       }
// // // // //     } catch (e) {
// // // // //       debugPrint('StudentFindTutor Error: $e');

// // // // //       if (!mounted) return;

// // // // //       setState(() {
// // // // //         isLoading = false;
// // // // //         tutorsList = [];
// // // // //         filteredTutors = [];
// // // // //         errorMessage = e.toString().replaceFirst(
// // // // //               'Exception: ',
// // // // //               '',
// // // // //             );
// // // // //       });
// // // // //     }
// // // // //   }

// // // // //   // ============================================================
// // // // //   // SEARCH AND SORT
// // // // //   // ============================================================

// // // // //   void _filterTutors() {
// // // // //     if (!mounted) return;

// // // // //     final query = searchController.text.trim().toLowerCase();

// // // // //     final results = tutorsList.where((tutor) {
// // // // //       final name = _getTutorName(tutor).toLowerCase();
// // // // //       final institute = _getInstitute(tutor).toLowerCase();

// // // // //       return name.contains(query) ||
// // // // //           institute.contains(query);
// // // // //     }).toList();

// // // // //     setState(() {
// // // // //       filteredTutors = results;
// // // // //     });
// // // // //   }

// // // // //   void _changeSort(String? value) {
// // // // //     if (value == null || value == sortBy) return;

// // // // //     // Selections are kept because they are stored by tutor ID.
// // // // //     setState(() {
// // // // //       sortBy = value;
// // // // //     });

// // // // //     fetchTutors();
// // // // //   }

// // // // //   // ============================================================
// // // // //   // SLOT / TUTOR SELECTION (PER TUTOR)
// // // // //   // ============================================================

// // // // //   bool _isSlotSelected(int tutorId, String day, String time) {
// // // // //     final slots = selectedSlots[tutorId];

// // // // //     if (slots == null) return false;

// // // // //     return slots.any(
// // // // //       (slot) =>
// // // // //           slot['day']!.trim().toLowerCase() ==
// // // // //               day.trim().toLowerCase() &&
// // // // //           slot['time']!.trim().toLowerCase() ==
// // // // //               time.trim().toLowerCase(),
// // // // //     );
// // // // //   }

// // // // //   // Tap a slot -> the slot is added to this tutor's weekly
// // // // //   // slots (a tutor may get 1, 2 or 4 slots depending on the
// // // // //   // enrolled plan). Tap the same slot again -> only that
// // // // //   // slot is removed; when the last slot goes, the tutor is
// // // // //   // removed too.
// // // // //   void _toggleSlot(int tutorId, String day, String time) {
// // // // //     setState(() {
// // // // //       final slots = selectedSlots.putIfAbsent(
// // // // //         tutorId,
// // // // //         () => <Map<String, String>>[],
// // // // //       );

// // // // //       final int existing = slots.indexWhere(
// // // // //         (slot) =>
// // // // //             slot['day']!.trim().toLowerCase() ==
// // // // //                 day.trim().toLowerCase() &&
// // // // //             slot['time']!.trim().toLowerCase() ==
// // // // //                 time.trim().toLowerCase(),
// // // // //       );

// // // // //       if (existing >= 0) {
// // // // //         slots.removeAt(existing);

// // // // //         if (slots.isEmpty) {
// // // // //           selectedSlots.remove(tutorId);
// // // // //         }
// // // // //       } else {
// // // // //         slots.add({'day': day.trim(), 'time': time.trim()});
// // // // //       }
// // // // //     });
// // // // //   }

// // // // //   void _removeTutor(int tutorId) {
// // // // //     setState(() {
// // // // //       selectedSlots.remove(tutorId);
// // // // //     });
// // // // //   }

// // // // //   void _clearSelection() {
// // // // //     setState(() {
// // // // //       selectedSlots.clear();
// // // // //     });
// // // // //   }

// // // // //   // ============================================================
// // // // //   // CREATE REQUEST
// // // // //   // Backend: POST /api/Student/create-request
// // // // //   // ============================================================

// // // // //   Future<void> bookClassRequest() async {
// // // // //     if (selectedSlots.isEmpty) {
// // // // //       _showError(
// // // // //         'Please select at least one tutor with a time slot.',
// // // // //       );
// // // // //       return;
// // // // //     }

// // // // //     final now = DateTime.now();

// // // // //     final today = DateTime(now.year, now.month, now.day);

// // // // //     final selectedDate = DateTime(
// // // // //       startDate.year,
// // // // //       startDate.month,
// // // // //       startDate.day,
// // // // //     );

// // // // //     if (selectedDate.isBefore(today)) {
// // // // //       _showError('Start date cannot be in the past.');
// // // // //       return;
// // // // //     }

// // // // //     // ----------------------------------------------------------
// // // // //     // LEARNING DURATION
// // // // //     // ----------------------------------------------------------

// // // // //     int? learningDuration;

// // // // //     if (learningMode == 'SpecificTime') {
// // // // //       learningDuration = int.tryParse(
// // // // //         learningDurationController.text.trim(),
// // // // //       );

// // // // //       if (learningDuration == null || learningDuration <= 0) {
// // // // //         _showError('Enter a valid learning duration.');
// // // // //         return;
// // // // //       }

// // // // //       if (!['Days', 'Weeks', 'Months']
// // // // //           .contains(learningDurationUnit)) {
// // // // //         _showError('Please select a valid duration unit.');
// // // // //         return;
// // // // //       }
// // // // //     }

// // // // //     // ----------------------------------------------------------
// // // // //     // ACCELERATED PLAN
// // // // //     // ----------------------------------------------------------

// // // // //     // The enrolled plan (not the request body) decides how
// // // // //     // many slots each tutor must have. The backend rejects
// // // // //     // the whole request when the count does not match, so
// // // // //     // check it here first and show a clear message.
// // // // //     if (requiredSlotsPerWeek > 0) {
// // // // //       for (final entry in selectedSlots.entries) {
// // // // //         if (entry.value.length != requiredSlotsPerWeek) {
// // // // //           _showError(
// // // // //             '${_getTutorNameById(entry.key)}: your course plan '
// // // // //             'needs exactly $requiredSlotsPerWeek slot(s) per week '
// // // // //             'for every tutor, but this tutor has '
// // // // //             '${entry.value.length} selected.',
// // // // //           );
// // // // //           return;
// // // // //         }
// // // // //       }
// // // // //     }

// // // // //     if (!mounted) return;

// // // // //     setState(() {
// // // // //       isSubmitting = true;
// // // // //     });

// // // // //     try {
// // // // //       // --------------------------------------------------------
// // // // //       // TUTOR REQUESTS (each tutor has its own weekly slots)
// // // // //       // Order = queue order (first selected = first in queue)
// // // // //       // "slots" holds ALL weekly slots for that tutor; the
// // // // //       // backend requires exactly required_slots_per_week of
// // // // //       // them (Normal = 1, Fast Track = 2 or 4).
// // // // //       // --------------------------------------------------------

// // // // //       final tutorRequests = selectedSlots.entries
// // // // //           .map((entry) => {
// // // // //                 'tutor_id': entry.key,

// // // // //                 // Primary slot = first selected slot.
// // // // //                 // CreateTutorRequestDto.day/time are NON-NULLABLE
// // // // //                 // strings and the project has nullable reference
// // // // //                 // types enabled, so model binding treats them as
// // // // //                 // implicitly required — they must always be sent
// // // // //                 // (same shape as the group's React reference app).
// // // // //                 'day': entry.value.first['day'],
// // // // //                 'time': entry.value.first['time'],

// // // // //                 // ALL weekly slots selected for this tutor
// // // // //                 // (exactly required_slots_per_week of them).
// // // // //                 'slots': entry.value
// // // // //                     .map(
// // // // //                       (slot) => {
// // // // //                         'day': slot['day'],
// // // // //                         'time': slot['time'],
// // // // //                       },
// // // // //                     )
// // // // //                     .toList(),
// // // // //               })
// // // // //           .toList();

// // // // //       // --------------------------------------------------------
// // // // //       // BACKEND REQUEST BODY — identical to the group's React
// // // // //       // reference implementation (StudentFindTutor.js):
// // // // //       // course_id, tutor_requests[{tutor_id, day, time, slots}],
// // // // //       // learning_mode, learning_duration, learning_duration_unit.
// // // // //       // plan_type / requested_duration_weeks /
// // // // //       // requested_classes_per_week are NOT sent: the backend
// // // // //       // reads the plan from the student's enrollment.
// // // // //       // --------------------------------------------------------

// // // // //       final requestBody = <String, dynamic>{
// // // // //         'course_id': widget.courseId,

// // // // //         'tutor_requests': tutorRequests,

// // // // //         'learning_mode': learningMode,

// // // // //         // Always sent (null for FullTime), exactly like the
// // // // //         // React reference — the backend only reads them for
// // // // //         // SpecificTime.
// // // // //         'learning_duration':
// // // // //             learningMode == 'SpecificTime' ? learningDuration : null,
// // // // //         'learning_duration_unit':
// // // // //             learningMode == 'SpecificTime' ? learningDurationUnit : null,

// // // // //         // Optional field. The React reference omits it (the
// // // // //         // backend then defaults to today); this screen keeps its
// // // // //         // Course Start Date picker, so the chosen date is sent.
// // // // //         'start_date': _formatDate(startDate),
// // // // //       };

// // // // //       debugPrint('====================================');
// // // // //       debugPrint('CREATE TUTOR REQUEST');
// // // // //       debugPrint('Request Body: ${jsonEncode(requestBody)}');
// // // // //       debugPrint('====================================');

// // // // //       final response = await ApiClient.post(
// // // // //         '/api/Student/create-request',
// // // // //         requestBody,
// // // // //       );

// // // // //       debugPrint('Create Status: ${response.statusCode}');
// // // // //       debugPrint('Create Response: ${response.body}');

// // // // //       final data = await ApiClient.decodeJson(response);

// // // // //       if (!mounted) return;

// // // // //       if (response.statusCode >= 200 &&
// // // // //           response.statusCode < 300) {
// // // // //         setState(() {
// // // // //           isSubmitting = false;
// // // // //           selectedSlots.clear();

// // // // //           learningDurationController.clear();
// // // // //         });

// // // // //         _showSuccessDialog(
// // // // //           _extractErrorMessage(
// // // // //             data,
// // // // //             'Tutor request created successfully.',
// // // // //           ),
// // // // //           data,
// // // // //         );
// // // // //       } else {
// // // // //         setState(() {
// // // // //           isSubmitting = false;
// // // // //         });

// // // // //         _showError(
// // // // //           _extractErrorMessage(
// // // // //             data,
// // // // //             'Failed to create tutor request.',
// // // // //           ),
// // // // //         );
// // // // //       }
// // // // //     } catch (e) {
// // // // //       if (!mounted) return;

// // // // //       setState(() {
// // // // //         isSubmitting = false;
// // // // //       });

// // // // //       _showError(
// // // // //         'Error creating request: ${e.toString().replaceFirst('Exception: ', '')}',
// // // // //       );
// // // // //     }
// // // // //   }

// // // // //   // ============================================================
// // // // //   // SUCCESS DIALOG
// // // // //   // ============================================================

// // // // //   void _showSuccessDialog(String message, dynamic data) {
// // // // //     final requestGroupId =
// // // // //         data is Map ? data['request_group_id'] : null;

// // // // //     final requestId =
// // // // //         data is Map ? data['request_id'] : null;

// // // // //     final totalTutors =
// // // // //         data is Map ? data['total_tutors'] : null;

// // // // //     final plan =
// // // // //         data is Map ? data['plan_type'] : '';

// // // // //     final deadline =
// // // // //         data is Map ? data['response_deadline'] : null;

// // // // //     final originalWeeks =
// // // // //         data is Map ? data['original_duration_weeks'] : null;

// // // // //     final originalClasses =
// // // // //         data is Map ? data['original_classes_per_week'] : null;

// // // // //     final requestedWeeks =
// // // // //         data is Map ? data['requested_duration_weeks'] : null;

// // // // //     final requestedClasses =
// // // // //         data is Map ? data['requested_classes_per_week'] : null;

// // // // //     final totalClasses =
// // // // //         data is Map ? data['total_classes'] : null;

// // // // //     final responseStartDate =
// // // // //         data is Map ? data['start_date'] : null;

// // // // //     showDialog(
// // // // //       context: context,
// // // // //       barrierDismissible: false,
// // // // //       builder: (dialogContext) {
// // // // //         return AlertDialog(
// // // // //           backgroundColor: Colors.white,
// // // // //           shape: RoundedRectangleBorder(
// // // // //             borderRadius: BorderRadius.circular(22),
// // // // //           ),
// // // // //           content: SingleChildScrollView(
// // // // //             child: Column(
// // // // //               mainAxisSize: MainAxisSize.min,
// // // // //               children: [
// // // // //                 Container(
// // // // //                   height: 76,
// // // // //                   width: 76,
// // // // //                   decoration: BoxDecoration(
// // // // //                     color: Colors.teal.shade50,
// // // // //                     shape: BoxShape.circle,
// // // // //                   ),
// // // // //                   child: const Icon(
// // // // //                     Icons.check_circle_rounded,
// // // // //                     color: primaryColor,
// // // // //                     size: 53,
// // // // //                   ),
// // // // //                 ),
// // // // //                 const SizedBox(height: 16),
// // // // //                 const Text(
// // // // //                   'Request Submitted!',
// // // // //                   style: TextStyle(
// // // // //                     fontSize: 21,
// // // // //                     fontWeight: FontWeight.bold,
// // // // //                     color: textColor,
// // // // //                   ),
// // // // //                 ),
// // // // //                 const SizedBox(height: 9),
// // // // //                 Text(
// // // // //                   message,
// // // // //                   textAlign: TextAlign.center,
// // // // //                   style: const TextStyle(
// // // // //                     color: Colors.black54,
// // // // //                     height: 1.5,
// // // // //                   ),
// // // // //                 ),
// // // // //                 const SizedBox(height: 18),

// // // // //                 if (requestGroupId != null)
// // // // //                   _successDetail(
// // // // //                     'Request Group',
// // // // //                     '#$requestGroupId',
// // // // //                   ),

// // // // //                 if (requestId != null)
// // // // //                   _successDetail(
// // // // //                     'Request ID',
// // // // //                     '$requestId',
// // // // //                   ),

// // // // //                 if (totalTutors != null)
// // // // //                   _successDetail(
// // // // //                     'Selected Tutors',
// // // // //                     '$totalTutors',
// // // // //                   ),

// // // // //                 _successDetail('Course Plan', '$plan'),

// // // // //                 if (originalWeeks != null)
// // // // //                   _successDetail(
// // // // //                     'Original Duration',
// // // // //                     '$originalWeeks weeks',
// // // // //                   ),

// // // // //                 if (originalClasses != null)
// // // // //                   _successDetail(
// // // // //                     'Original Classes/Week',
// // // // //                     '$originalClasses',
// // // // //                   ),

// // // // //                 if (requestedWeeks != null)
// // // // //                   _successDetail(
// // // // //                     'Requested Duration',
// // // // //                     '$requestedWeeks weeks',
// // // // //                   ),

// // // // //                 if (requestedClasses != null)
// // // // //                   _successDetail(
// // // // //                     'Requested Classes/Week',
// // // // //                     '$requestedClasses',
// // // // //                   ),

// // // // //                 if (totalClasses != null)
// // // // //                   _successDetail(
// // // // //                     'Total Course Classes',
// // // // //                     '$totalClasses',
// // // // //                   ),

// // // // //                 if (responseStartDate != null)
// // // // //                   _successDetail(
// // // // //                     'Start Date',
// // // // //                     '$responseStartDate',
// // // // //                   ),

// // // // //                 if (deadline != null)
// // // // //                   _successDetail(
// // // // //                     'Response Deadline',
// // // // //                     '$deadline',
// // // // //                   ),

// // // // //                 const SizedBox(height: 14),

// // // // //                 Container(
// // // // //                   padding: const EdgeInsets.all(13),
// // // // //                   decoration: BoxDecoration(
// // // // //                     color: Colors.teal.shade50,
// // // // //                     borderRadius: BorderRadius.circular(13),
// // // // //                   ),
// // // // //                   child: const Text(
// // // // //                     'The first tutor receives your request first. '
// // // // //                     'They have 2 minutes to respond before the queue proceeds.',
// // // // //                     textAlign: TextAlign.center,
// // // // //                     style: TextStyle(
// // // // //                       color: darkPrimaryColor,
// // // // //                       fontSize: 12,
// // // // //                       height: 1.5,
// // // // //                     ),
// // // // //                   ),
// // // // //                 ),
// // // // //               ],
// // // // //             ),
// // // // //           ),
// // // // //           actions: [
// // // // //             SizedBox(
// // // // //               width: double.infinity,
// // // // //               child: ElevatedButton(
// // // // //                 onPressed: () {
// // // // //                   Navigator.pop(dialogContext);
// // // // //                 },
// // // // //                 style: _primaryButtonStyle(),
// // // // //                 child: const Text('Done'),
// // // // //               ),
// // // // //             ),
// // // // //           ],
// // // // //         );
// // // // //       },
// // // // //     );
// // // // //   }

// // // // //   Widget _successDetail(String title, String value) {
// // // // //     return Padding(
// // // // //       padding: const EdgeInsets.symmetric(vertical: 5),
// // // // //       child: Row(
// // // // //         children: [
// // // // //           Expanded(
// // // // //             child: Text(
// // // // //               title,
// // // // //               style: const TextStyle(
// // // // //                 color: Colors.black54,
// // // // //                 fontSize: 12,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //           const SizedBox(width: 8),
// // // // //           Flexible(
// // // // //             child: Text(
// // // // //               value,
// // // // //               textAlign: TextAlign.end,
// // // // //               style: const TextStyle(
// // // // //                 fontWeight: FontWeight.bold,
// // // // //                 fontSize: 12,
// // // // //                 color: textColor,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // BOOKING CONFIRMATION DIALOG
// // // // //   // ============================================================

  
// // // // // void _showBookingDialog() {
// // // // //   if (selectedSlots.isEmpty) {
// // // // //     _showError('Select a tutor and time slot first.');
// // // // //     return;
// // // // //   }

// // // // //   // Always select FullTime by default whenever dialog opens.
// // // // //   String dialogLearningMode = 'FullTime';

// // // // //   // Default duration unit.
// // // // //   String dialogDurationUnit = 'Days';

// // // // //   // Start with an empty duration.
// // // // //   final learningDurationDialog = TextEditingController();

// // // // //   DateTime dialogStartDate = startDate;

// // // // //   showDialog(
// // // // //     context: context,
// // // // //     builder: (dialogContext) {
// // // // //       return StatefulBuilder(
// // // // //         builder: (context, setDialogState) {
// // // // //           return AlertDialog(
// // // // //             backgroundColor: Colors.white,
// // // // //             shape: RoundedRectangleBorder(
// // // // //               borderRadius: BorderRadius.circular(22),
// // // // //             ),
// // // // //             title: Row(
// // // // //               children: [
// // // // //                 Container(
// // // // //                   height: 42,
// // // // //                   width: 42,
// // // // //                   decoration: BoxDecoration(
// // // // //                     color: Colors.teal.shade50,
// // // // //                     borderRadius: BorderRadius.circular(12),
// // // // //                   ),
// // // // //                   child: const Icon(
// // // // //                     Icons.assignment_outlined,
// // // // //                     color: primaryColor,
// // // // //                   ),
// // // // //                 ),
// // // // //                 const SizedBox(width: 11),
// // // // //                 const Expanded(
// // // // //                   child: Text(
// // // // //                     'Confirm Request',
// // // // //                     style: TextStyle(
// // // // //                       fontSize: 19,
// // // // //                       fontWeight: FontWeight.bold,
// // // // //                     ),
// // // // //                   ),
// // // // //                 ),
// // // // //               ],
// // // // //             ),
// // // // //             content: SizedBox(
// // // // //               width: double.maxFinite,
// // // // //               child: SingleChildScrollView(
// // // // //                 child: Column(
// // // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // // //                   mainAxisSize: MainAxisSize.min,
// // // // //                   children: [
// // // // //                     _dialogSectionTitle(
// // // // //                       'Request Summary (Queue Order)',
// // // // //                     ),

// // // // //                     ...selectedSlots.entries
// // // // //                         .toList()
// // // // //                         .asMap()
// // // // //                         .entries
// // // // //                         .map((item) {
// // // // //                       final position = item.key + 1;
// // // // //                       final tutorId = item.value.key;
// // // // //                       final slots = item.value.value;

// // // // //                       final slotsText = slots
// // // // //                           .map(
// // // // //                             (slot) =>
// // // // //                                 '${slot['day']} - ${slot['time']}',
// // // // //                           )
// // // // //                           .join('\n');

// // // // //                       return _dialogInfo(
// // // // //                         Icons.person_outline,
// // // // //                         '#$position ${_getTutorNameById(tutorId)}\n'
// // // // //                         '$slotsText',
// // // // //                       );
// // // // //                     }),

// // // // //                     const SizedBox(height: 20),

// // // // //                     _dialogSectionTitle('Course Plan'),

// // // // //                     const SizedBox(height: 9),

// // // // //                     _informationBox(
// // // // //                       enrolledPlanType.isNotEmpty
// // // // //                           ? '$enrolledPlanType Plan'
// // // // //                           : 'Your Course Plan',
// // // // //                       requiredSlotsPerWeek > 0
// // // // //                           ? 'This plan needs exactly '
// // // // //                               '$requiredSlotsPerWeek slot(s) per '
// // // // //                               'week for every tutor. The plan is '
// // // // //                               'fixed by your enrollment and cannot '
// // // // //                               'be changed here.'
// // // // //                           : 'The plan is fixed by your enrollment '
// // // // //                               'and cannot be changed here.',
// // // // //                       Colors.teal,
// // // // //                     ),

// // // // //                     const SizedBox(height: 20),

// // // // //                     // _dialogSectionTitle('Course Start Date'),

// // // // //                     // const SizedBox(height: 9),

// // // // //                     // InkWell(
// // // // //                     //   borderRadius: BorderRadius.circular(12),
// // // // //                     //   onTap: () async {
// // // // //                     //     final now = DateTime.now();

// // // // //                     //     final today = DateTime(
// // // // //                     //       now.year,
// // // // //                     //       now.month,
// // // // //                     //       now.day,
// // // // //                     //     );

// // // // //                     //     final selected = await showDatePicker(
// // // // //                     //       context: dialogContext,
// // // // //                     //       initialDate:
// // // // //                     //           dialogStartDate.isBefore(today)
// // // // //                     //               ? today
// // // // //                     //               : dialogStartDate,
// // // // //                     //       firstDate: today,
// // // // //                     //       lastDate: DateTime(2100),
// // // // //                     //       builder: (context, child) {
// // // // //                     //         return Theme(
// // // // //                     //           data: Theme.of(context).copyWith(
// // // // //                     //             colorScheme:
// // // // //                     //                 const ColorScheme.light(
// // // // //                     //               primary: primaryColor,
// // // // //                     //             ),
// // // // //                     //           ),
// // // // //                     //           child: child!,
// // // // //                     //         );
// // // // //                     //       },
// // // // //                     //     );

// // // // //                     //     if (selected != null) {
// // // // //                     //       setDialogState(() {
// // // // //                     //         dialogStartDate = selected;
// // // // //                     //       });
// // // // //                     //     }
// // // // //                     //   },
// // // // //                     //   child: Container(
// // // // //                     //     width: double.infinity,
// // // // //                     //     padding: const EdgeInsets.all(14),
// // // // //                     //     decoration: BoxDecoration(
// // // // //                     //       border: Border.all(
// // // // //                     //         color: Colors.grey.shade300,
// // // // //                     //       ),
// // // // //                     //       borderRadius: BorderRadius.circular(12),
// // // // //                     //     ),
// // // // //                     //     child: Row(
// // // // //                     //       children: [
// // // // //                     //         const Icon(
// // // // //                     //           Icons.date_range_outlined,
// // // // //                     //           color: primaryColor,
// // // // //                     //         ),
// // // // //                     //         const SizedBox(width: 10),
// // // // //                     //         Expanded(
// // // // //                     //           child: Text(
// // // // //                     //             _formatDisplayDate(dialogStartDate),
// // // // //                     //             style: const TextStyle(
// // // // //                     //               fontWeight: FontWeight.w600,
// // // // //                     //             ),
// // // // //                     //           ),
// // // // //                     //         ),
// // // // //                     //         const Icon(
// // // // //                     //           Icons.keyboard_arrow_down,
// // // // //                     //           color: Colors.grey,
// // // // //                     //         ),
// // // // //                     //       ],
// // // // //                     //     ),
// // // // //                     //   ),
// // // // //                     // ),

// // // // //                     const SizedBox(height: 20),

// // // // //                     // _dialogSectionTitle('Learning Mode'),

// // // // //                     // const SizedBox(height: 9),

// // // // //                     // DropdownButtonFormField<String>(
// // // // //                     //   // FullTime is ALWAYS selected initially.
// // // // //                     //   value: 'FullTime',
// // // // //                     //   isExpanded: true,
// // // // //                     //   decoration: _inputDecoration(
// // // // //                     //     'Select learning mode',
// // // // //                     //     Icons.access_time,
// // // // //                     //   ),
// // // // //                     //   items: const [
// // // // //                     //     DropdownMenuItem(
// // // // //                     //       value: 'FullTime',
// // // // //                     //       child: Text('Full Time'),
// // // // //                     //     ),
// // // // //                     //     DropdownMenuItem(
// // // // //                     //       value: 'SpecificTime',
// // // // //                     //       child: Text('Specific Time'),
// // // // //                     //     ),
// // // // //                     //   ],
// // // // //                     //   onChanged: (value) {
// // // // //                     //     if (value == null) return;

// // // // //                     //     setDialogState(() {
// // // // //                     //       dialogLearningMode = value;
// // // // //                     //     });
// // // // //                     //   },
// // // // //                     // ),

// // // // //                     // if (dialogLearningMode == 'SpecificTime') ...[
// // // // //                     //   const SizedBox(height: 12),

// // // // //                     //   TextField(
// // // // //                     //     controller: learningDurationDialog,
// // // // //                     //     keyboardType: TextInputType.number,
// // // // //                     //     decoration: _inputDecoration(
// // // // //                     //       'Learning duration',
// // // // //                     //       Icons.timelapse,
// // // // //                     //     ),
// // // // //                     //   ),

// // // // //                     //   const SizedBox(height: 12),

// // // // //                     //   DropdownButtonFormField<String>(
// // // // //                     //     value: dialogDurationUnit,
// // // // //                     //     isExpanded: true,
// // // // //                     //     decoration: _inputDecoration(
// // // // //                     //       'Duration unit',
// // // // //                     //       Icons.schedule,
// // // // //                     //     ),
// // // // //                     //     items: const [
// // // // //                     //       DropdownMenuItem(
// // // // //                     //         value: 'Days',
// // // // //                     //         child: Text('Days'),
// // // // //                     //       ),
// // // // //                     //       DropdownMenuItem(
// // // // //                     //         value: 'Weeks',
// // // // //                     //         child: Text('Weeks'),
// // // // //                     //       ),
// // // // //                     //       DropdownMenuItem(
// // // // //                     //         value: 'Months',
// // // // //                     //         child: Text('Months'),
// // // // //                     //       ),
// // // // //                     //     ],
// // // // //                     //     onChanged: (value) {
// // // // //                     //       if (value == null) return;

// // // // //                     //       setDialogState(() {
// // // // //                     //         dialogDurationUnit = value;
// // // // //                     //       });
// // // // //                     //     },
// // // // //                     //   ),
// // // // //                     // ],
// // // // //                   ],
// // // // //                 ),
// // // // //               ),
// // // // //             ),
// // // // //             actionsPadding: const EdgeInsets.fromLTRB(
// // // // //               18,
// // // // //               0,
// // // // //               18,
// // // // //               16,
// // // // //             ),
// // // // //             actions: [
// // // // //               Row(
// // // // //                 children: [
// // // // //                   Expanded(
// // // // //                     child: OutlinedButton(
// // // // //                       onPressed: isSubmitting
// // // // //                           ? null
// // // // //                           : () {
// // // // //                               Navigator.pop(dialogContext);
// // // // //                             },
// // // // //                       style: OutlinedButton.styleFrom(
// // // // //                         minimumSize: const Size(0, 48),
// // // // //                         foregroundColor: Colors.black54,
// // // // //                         side: BorderSide(
// // // // //                           color: Colors.grey.shade300,
// // // // //                         ),
// // // // //                         shape: RoundedRectangleBorder(
// // // // //                           borderRadius: BorderRadius.circular(12),
// // // // //                         ),
// // // // //                       ),
// // // // //                       child: const Text('Cancel'),
// // // // //                     ),
// // // // //                   ),

// // // // //                   const SizedBox(width: 10),

// // // // //                   Expanded(
// // // // //                     child: ElevatedButton(
// // // // //                       onPressed: isSubmitting
// // // // //                           ? null
// // // // //                           : () async {
// // // // //                               // Save selected learning mode.
// // // // //                               learningMode = dialogLearningMode;

// // // // //                               learningDurationUnit =
// // // // //                                   dialogDurationUnit;

// // // // //                               startDate = dialogStartDate;

// // // // //                               if (learningMode == 'SpecificTime') {
// // // // //                                 learningDurationController.text =
// // // // //                                     learningDurationDialog.text.trim();
// // // // //                               } else {
// // // // //                                 learningDurationController.clear();
// // // // //                               }

// // // // //                               Navigator.pop(dialogContext);

// // // // //                               await bookClassRequest();
// // // // //                             },
// // // // //                       style: _primaryButtonStyle(),
// // // // //                       child: const Text('Send Request'),
// // // // //                     ),
// // // // //                   ),
// // // // //                 ],
// // // // //               ),
// // // // //             ],
// // // // //           );
// // // // //         },
// // // // //       );
// // // // //     },
// // // // //   ).then((_) {
// // // // //     learningDurationDialog.dispose();
// // // // //   });
// // // // // }


// // // // //   // ============================================================
// // // // //   // DIALOG HELPERS
// // // // //   // ============================================================

// // // // //   Widget _dialogSectionTitle(String title) {
// // // // //     return Text(
// // // // //       title,
// // // // //       style: const TextStyle(
// // // // //         fontWeight: FontWeight.bold,
// // // // //         fontSize: 14,
// // // // //         color: textColor,
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   Widget _dialogInfo(IconData icon, String text) {
// // // // //     return Container(
// // // // //       width: double.infinity,
// // // // //       margin: const EdgeInsets.only(top: 8),
// // // // //       padding: const EdgeInsets.all(12),
// // // // //       decoration: BoxDecoration(
// // // // //         color: Colors.teal.shade50,
// // // // //         borderRadius: BorderRadius.circular(11),
// // // // //       ),
// // // // //       child: Row(
// // // // //         children: [
// // // // //           Icon(icon, color: primaryColor, size: 19),
// // // // //           const SizedBox(width: 9),
// // // // //           Expanded(
// // // // //             child: Text(
// // // // //               text,
// // // // //               style: const TextStyle(
// // // // //                 color: darkPrimaryColor,
// // // // //                 fontWeight: FontWeight.w600,
// // // // //                 fontSize: 12,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   Widget _informationBox(
// // // // //     String title,
// // // // //     String description,
// // // // //     MaterialColor color,
// // // // //   ) {
// // // // //     return Container(
// // // // //       width: double.infinity,
// // // // //       padding: const EdgeInsets.all(12),
// // // // //       decoration: BoxDecoration(
// // // // //         color: color.shade50,
// // // // //         borderRadius: BorderRadius.circular(12),
// // // // //         border: Border.all(color: color.shade100),
// // // // //       ),
// // // // //       child: Column(
// // // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // // //         children: [
// // // // //           Text(
// // // // //             title,
// // // // //             style: TextStyle(
// // // // //               color: color.shade800,
// // // // //               fontWeight: FontWeight.bold,
// // // // //               fontSize: 12,
// // // // //             ),
// // // // //           ),
// // // // //           const SizedBox(height: 4),
// // // // //           Text(
// // // // //             description,
// // // // //             style: TextStyle(
// // // // //               color: color.shade800,
// // // // //               fontSize: 11,
// // // // //               height: 1.45,
// // // // //             ),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   InputDecoration _inputDecoration(
// // // // //     String hint,
// // // // //     IconData icon,
// // // // //   ) {
// // // // //     return InputDecoration(
// // // // //       hintText: hint,
// // // // //       prefixIcon: Icon(icon, size: 19, color: primaryColor),
// // // // //       filled: true,
// // // // //       fillColor: Colors.grey.shade50,
// // // // //       border: OutlineInputBorder(
// // // // //         borderRadius: BorderRadius.circular(12),
// // // // //         borderSide: BorderSide(color: Colors.grey.shade300),
// // // // //       ),
// // // // //       enabledBorder: OutlineInputBorder(
// // // // //         borderRadius: BorderRadius.circular(12),
// // // // //         borderSide: BorderSide(color: Colors.grey.shade300),
// // // // //       ),
// // // // //       focusedBorder: OutlineInputBorder(
// // // // //         borderRadius: BorderRadius.circular(12),
// // // // //         borderSide: const BorderSide(
// // // // //           color: primaryColor,
// // // // //           width: 1.5,
// // // // //         ),
// // // // //       ),
// // // // //       contentPadding: const EdgeInsets.symmetric(
// // // // //         horizontal: 12,
// // // // //         vertical: 14,
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // BUTTON STYLE
// // // // //   // ============================================================

// // // // //   ButtonStyle _primaryButtonStyle() {
// // // // //     return ElevatedButton.styleFrom(
// // // // //       backgroundColor: primaryColor,
// // // // //       foregroundColor: Colors.white,
// // // // //       disabledBackgroundColor: Colors.grey.shade400,
// // // // //       elevation: 0,
// // // // //       minimumSize: const Size(double.infinity, 48),
// // // // //       shape: RoundedRectangleBorder(
// // // // //         borderRadius: BorderRadius.circular(12),
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // ERROR MESSAGE
// // // // //   // ============================================================

// // // // //   void _showError(String message) {
// // // // //     if (!mounted) return;

// // // // //     ScaffoldMessenger.of(context)
// // // // //       ..hideCurrentSnackBar()
// // // // //       ..showSnackBar(
// // // // //         SnackBar(
// // // // //           content: Text(message),
// // // // //           backgroundColor: Colors.red.shade700,
// // // // //           behavior: SnackBarBehavior.floating,
// // // // //           duration: const Duration(seconds: 4),
// // // // //         ),
// // // // //       );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // MAIN SCREEN
// // // // //   // ============================================================

// // // // //   @override
// // // // //   Widget build(BuildContext context) {
// // // // //     return Scaffold(
// // // // //       backgroundColor: backgroundColor,
// // // // //       appBar: AppBar(
// // // // //         elevation: 0,
// // // // //         backgroundColor: Colors.white,
// // // // //         foregroundColor: textColor,
// // // // //         centerTitle: true,
// // // // //         title: Column(
// // // // //           children: [
// // // // //             const Text(
// // // // //               'FIND YOUR TUTOR',
// // // // //               style: TextStyle(
// // // // //                 color: primaryColor,
// // // // //                 fontSize: 10,
// // // // //                 fontWeight: FontWeight.bold,
// // // // //                 letterSpacing: 1.5,
// // // // //               ),
// // // // //             ),
// // // // //             const SizedBox(height: 3),
// // // // //             Text(
// // // // //               widget.courseName,
// // // // //               maxLines: 1,
// // // // //               overflow: TextOverflow.ellipsis,
// // // // //               style: const TextStyle(
// // // // //                 fontSize: 17,
// // // // //                 fontWeight: FontWeight.bold,
// // // // //                 color: textColor,
// // // // //               ),
// // // // //             ),
// // // // //           ],
// // // // //         ),
// // // // //       ),
// // // // //       body: Column(
// // // // //         children: [
// // // // //           // SEARCH AND SORTING
// // // // //           Container(
// // // // //             color: Colors.white,
// // // // //             padding: const EdgeInsets.fromLTRB(16, 10, 16, 15),
// // // // //             child: Column(
// // // // //               children: [
// // // // //                 TextField(
// // // // //                   controller: searchController,
// // // // //                   decoration: InputDecoration(
// // // // //                     hintText: 'Search tutor by name or institute...',
// // // // //                     prefixIcon: const Icon(
// // // // //                       Icons.search,
// // // // //                       color: primaryColor,
// // // // //                     ),
// // // // //                     filled: true,
// // // // //                     fillColor: backgroundColor,
// // // // //                     border: OutlineInputBorder(
// // // // //                       borderRadius: BorderRadius.circular(13),
// // // // //                       borderSide: BorderSide.none,
// // // // //                     ),
// // // // //                     contentPadding: const EdgeInsets.symmetric(
// // // // //                       vertical: 13,
// // // // //                     ),
// // // // //                   ),
// // // // //                 ),
// // // // //                 const SizedBox(height: 11),
// // // // //                 Row(
// // // // //                   children: [
// // // // //                     const Icon(
// // // // //                       Icons.sort,
// // // // //                       color: primaryColor,
// // // // //                       size: 20,
// // // // //                     ),
// // // // //                     const SizedBox(width: 8),
// // // // //                     const Text(
// // // // //                       'Sort by',
// // // // //                       style: TextStyle(
// // // // //                         fontWeight: FontWeight.w600,
// // // // //                         fontSize: 13,
// // // // //                       ),
// // // // //                     ),
// // // // //                     const SizedBox(width: 12),
// // // // //                     Expanded(
// // // // //                       child: DropdownButtonFormField<String>(
// // // // //                         value: sortBy,
// // // // //                         isExpanded: true,
// // // // //                         decoration: InputDecoration(
// // // // //                           contentPadding:
// // // // //                               const EdgeInsets.symmetric(
// // // // //                             horizontal: 12,
// // // // //                             vertical: 5,
// // // // //                           ),
// // // // //                           filled: true,
// // // // //                           fillColor: backgroundColor,
// // // // //                           border: OutlineInputBorder(
// // // // //                             borderRadius: BorderRadius.circular(10),
// // // // //                             borderSide: BorderSide.none,
// // // // //                           ),
// // // // //                         ),
// // // // //                         items: const [
// // // // //                           DropdownMenuItem(
// // // // //                             value: 'feedback',
// // // // //                             child: Text('Feedback'),
// // // // //                           ),
// // // // //                           DropdownMenuItem(
// // // // //                             value: 'institute',
// // // // //                             child: Text('Institute'),
// // // // //                           ),
// // // // //                           DropdownMenuItem(
// // // // //                             value: 'grade',
// // // // //                             child: Text('Grade'),
// // // // //                           ),
// // // // //                           DropdownMenuItem(
// // // // //                             value: 'fee',
// // // // //                             child: Text('Lowest Fee'),
// // // // //                           ),
// // // // //                         ],
// // // // //                         onChanged: isLoading ? null : _changeSort,
// // // // //                       ),
// // // // //                     ),
// // // // //                   ],
// // // // //                 ),
// // // // //               ],
// // // // //             ),
// // // // //           ),

// // // // //           // SELECTED TUTORS SUMMARY
// // // // //           if (selectedSlots.isNotEmpty)
// // // // //             Container(
// // // // //               width: double.infinity,
// // // // //               margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
// // // // //               padding: const EdgeInsets.all(13),
// // // // //               decoration: BoxDecoration(
// // // // //                 color: Colors.teal.shade50,
// // // // //                 borderRadius: BorderRadius.circular(13),
// // // // //                 border: Border.all(color: Colors.teal.shade100),
// // // // //               ),
// // // // //               child: Column(
// // // // //                 crossAxisAlignment: CrossAxisAlignment.start,
// // // // //                 children: [
// // // // //                   Row(
// // // // //                     children: [
// // // // //                       const Icon(
// // // // //                         Icons.event_available,
// // // // //                         color: primaryColor,
// // // // //                       ),
// // // // //                       const SizedBox(width: 10),
// // // // //                       Expanded(
// // // // //                         child: Text(
// // // // //                           '${selectedSlots.length} tutor(s) selected',
// // // // //                           style: const TextStyle(
// // // // //                             fontWeight: FontWeight.bold,
// // // // //                             color: darkPrimaryColor,
// // // // //                             fontSize: 12,
// // // // //                           ),
// // // // //                         ),
// // // // //                       ),
// // // // //                       TextButton(
// // // // //                         onPressed: _clearSelection,
// // // // //                         child: const Text(
// // // // //                           'Clear',
// // // // //                           style: TextStyle(color: primaryColor),
// // // // //                         ),
// // // // //                       ),
// // // // //                     ],
// // // // //                   ),
// // // // //                   ...selectedSlots.entries
// // // // //                       .toList()
// // // // //                       .asMap()
// // // // //                       .entries
// // // // //                       .map((item) {
// // // // //                     final position = item.key + 1;
// // // // //                     final tutorId = item.value.key;
// // // // //                     final slots = item.value.value;

// // // // //                     final String slotsText = slots
// // // // //                         .map(
// // // // //                           (slot) =>
// // // // //                               '${slot['day']} ${slot['time']}',
// // // // //                         )
// // // // //                         .join(', ');

// // // // //                     return Padding(
// // // // //                       padding: const EdgeInsets.only(top: 4),
// // // // //                       child: Row(
// // // // //                         children: [
// // // // //                           Expanded(
// // // // //                             child: Text(
// // // // //                               '#$position  ${_getTutorNameById(tutorId)} | '
// // // // //                               '$slotsText',
// // // // //                               style: const TextStyle(
// // // // //                                 fontSize: 11,
// // // // //                                 color: darkPrimaryColor,
// // // // //                               ),
// // // // //                             ),
// // // // //                           ),
// // // // //                           InkWell(
// // // // //                             onTap: () => _removeTutor(tutorId),
// // // // //                             child: const Icon(
// // // // //                               Icons.close,
// // // // //                               size: 16,
// // // // //                               color: Colors.black45,
// // // // //                             ),
// // // // //                           ),
// // // // //                         ],
// // // // //                       ),
// // // // //                     );
// // // // //                   }),
// // // // //                 ],
// // // // //               ),
// // // // //             ),

// // // // //           // INSTRUCTIONS
// // // // //           Padding(
// // // // //             padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
// // // // //             child: Row(
// // // // //               children: [
// // // // //                 const Icon(
// // // // //                   Icons.info_outline,
// // // // //                   size: 17,
// // // // //                   color: Colors.grey,
// // // // //                 ),
// // // // //                 const SizedBox(width: 7),
// // // // //                 const Expanded(
// // // // //                   child: Text(
// // // // //                     'Select a time slot on each tutor you want. '
// // // // //                     'You can choose multiple tutors, each with their own day and time. '
// // // // //                     'The first selected tutor gets your request first.',
// // // // //                     style: TextStyle(
// // // // //                       color: Colors.black54,
// // // // //                       fontSize: 11,
// // // // //                       height: 1.4,
// // // // //                     ),
// // // // //                   ),
// // // // //                 ),
// // // // //               ],
// // // // //             ),
// // // // //           ),

// // // // //           // TUTOR LIST
// // // // //           Expanded(
// // // // //             child: isLoading
// // // // //                 ? const Center(
// // // // //                     child: CircularProgressIndicator(
// // // // //                       color: primaryColor,
// // // // //                     ),
// // // // //                   )
// // // // //                 : filteredTutors.isEmpty
// // // // //                     ? _buildEmptyView()
// // // // //                     : RefreshIndicator(
// // // // //                         color: primaryColor,
// // // // //                         onRefresh: fetchTutors,
// // // // //                         child: ListView.builder(
// // // // //                           padding: const EdgeInsets.fromLTRB(
// // // // //                             16,
// // // // //                             8,
// // // // //                             16,
// // // // //                             20,
// // // // //                           ),
// // // // //                           itemCount: filteredTutors.length,
// // // // //                           itemBuilder: (context, index) {
// // // // //                             return _buildTutorCard(
// // // // //                               filteredTutors[index],
// // // // //                             );
// // // // //                           },
// // // // //                         ),
// // // // //                       ),
// // // // //           ),
// // // // //         ],
// // // // //       ),

// // // // //       // BOTTOM REQUEST BUTTON
// // // // //       bottomNavigationBar: selectedSlots.isNotEmpty
// // // // //           ? SafeArea(
// // // // //               child: Container(
// // // // //                 padding: const EdgeInsets.all(14),
// // // // //                 decoration: BoxDecoration(
// // // // //                   color: Colors.white,
// // // // //                   boxShadow: [
// // // // //                     BoxShadow(
// // // // //                       color: Colors.black.withOpacity(0.06),
// // // // //                       blurRadius: 12,
// // // // //                       offset: const Offset(0, -3),
// // // // //                     ),
// // // // //                   ],
// // // // //                 ),
// // // // //                 child: ElevatedButton.icon(
// // // // //                   onPressed:
// // // // //                       isSubmitting ? null : _showBookingDialog,
// // // // //                   icon: const Icon(Icons.send_rounded),
// // // // //                   label: Text(
// // // // //                     'Continue with ${selectedSlots.length} Tutor(s)',
// // // // //                   ),
// // // // //                   style: _primaryButtonStyle(),
// // // // //                 ),
// // // // //               ),
// // // // //             )
// // // // //           : null,
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // EMPTY / ERROR VIEW
// // // // //   // ============================================================

// // // // //   Widget _buildEmptyView() {
// // // // //     final hasError = errorMessage.isNotEmpty;

// // // // //     return Center(
// // // // //       child: Padding(
// // // // //         padding: const EdgeInsets.all(25),
// // // // //         child: Column(
// // // // //           mainAxisAlignment: MainAxisAlignment.center,
// // // // //           children: [
// // // // //             Container(
// // // // //               height: 90,
// // // // //               width: 90,
// // // // //               decoration: BoxDecoration(
// // // // //                 color: Colors.grey.shade100,
// // // // //                 shape: BoxShape.circle,
// // // // //               ),
// // // // //               child: Icon(
// // // // //                 hasError
// // // // //                     ? Icons.location_off_outlined
// // // // //                     : Icons.person_search_outlined,
// // // // //                 size: 43,
// // // // //                 color: Colors.grey.shade400,
// // // // //               ),
// // // // //             ),
// // // // //             const SizedBox(height: 17),
// // // // //             Text(
// // // // //               hasError ? 'Unable to Load Tutors' : 'No Tutors Found',
// // // // //               style: const TextStyle(
// // // // //                 fontSize: 17,
// // // // //                 fontWeight: FontWeight.bold,
// // // // //                 color: textColor,
// // // // //               ),
// // // // //             ),
// // // // //             const SizedBox(height: 8),
// // // // //             Text(
// // // // //               hasError
// // // // //                   ? errorMessage
// // // // //                   : 'No tutors are currently available for this course.',
// // // // //               textAlign: TextAlign.center,
// // // // //               style: const TextStyle(
// // // // //                 color: Colors.black54,
// // // // //                 fontSize: 13,
// // // // //                 height: 1.5,
// // // // //               ),
// // // // //             ),
// // // // //             const SizedBox(height: 20),
// // // // //             ElevatedButton.icon(
// // // // //               onPressed: fetchTutors,
// // // // //               icon: const Icon(Icons.refresh),
// // // // //               label: const Text('Try Again'),
// // // // //               style: ElevatedButton.styleFrom(
// // // // //                 backgroundColor: primaryColor,
// // // // //                 foregroundColor: Colors.white,
// // // // //                 padding: const EdgeInsets.symmetric(
// // // // //                   horizontal: 22,
// // // // //                   vertical: 12,
// // // // //                 ),
// // // // //                 shape: RoundedRectangleBorder(
// // // // //                   borderRadius: BorderRadius.circular(11),
// // // // //                 ),
// // // // //               ),
// // // // //             ),
// // // // //           ],
// // // // //         ),
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // TUTOR CARD
// // // // //   // ============================================================

// // // // //   Widget _buildTutorCard(dynamic tutor) {
// // // // //     if (tutor is! Map) {
// // // // //       return const SizedBox.shrink();
// // // // //     }

// // // // //     final tutorId = _getTutorId(tutor);
// // // // //     final tutorName = _getTutorName(tutor);

// // // // //     final initials = tutorName
// // // // //         .trim()
// // // // //         .split(RegExp(r'\s+'))
// // // // //         .where((word) => word.isNotEmpty)
// // // // //         .map((word) => word[0])
// // // // //         .take(2)
// // // // //         .join()
// // // // //         .toUpperCase();

// // // // //     final rating = _getRating(tutor);
// // // // //     final reviews = _getReviewCount(tutor);
// // // // //     final distance = _getDistance(tutor);

// // // // //     final grade = _getGrade(tutor);
// // // // //     final institute = _getInstitute(tutor);
// // // // //     final price = _getHourlyPrice(tutor);
// // // // //     final location = _getLocation(tutor);

// // // // //     final slots = _getSlots(tutor);

// // // // //     final isSelected =
// // // // //         tutorId != null && selectedSlots.containsKey(tutorId);

// // // // //     final selectedSlotsOfTutor =
// // // // //         isSelected ? selectedSlots[tutorId] : null;

// // // // //     final teachers = _getPreviousTeachers(tutor);
// // // // //     final languages = _getProgrammingLanguages(tutor);
// // // // //     final labCompleted = _getLabCompleted(tutor);

// // // // //     // NOTE: no "tutorId!" and no "tutorId == null" here —
// // // // //     // the analyzer promotes tutorId through the isSelected
// // // // //     // boolean, so both would be flagged. indexWhere()
// // // // //     // compares safely under every analyzer version and
// // // // //     // keeps the badge null unless the tutor is selected.
// // // // //     final selectionNumber = isSelected
// // // // //         ? selectedSlots.keys.toList().indexWhere((id) => id == tutorId) + 1
// // // // //         : null;

// // // // //     return Container(
// // // // //       margin: const EdgeInsets.only(bottom: 16),
// // // // //       padding: const EdgeInsets.all(16),
// // // // //       decoration: BoxDecoration(
// // // // //         color: Colors.white,
// // // // //         borderRadius: BorderRadius.circular(18),
// // // // //         border: Border.all(
// // // // //           color: isSelected
// // // // //               ? primaryColor
// // // // //               : Colors.grey.shade200,
// // // // //           width: isSelected ? 1.6 : 1,
// // // // //         ),
// // // // //         boxShadow: [
// // // // //           BoxShadow(
// // // // //             color: Colors.black.withOpacity(0.035),
// // // // //             blurRadius: 12,
// // // // //             offset: const Offset(0, 4),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //       child: Column(
// // // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // // //         children: [
// // // // //           // TUTOR HEADER
// // // // //           Row(
// // // // //             children: [
// // // // //               Container(
// // // // //                 height: 52,
// // // // //                 width: 52,
// // // // //                 decoration: BoxDecoration(
// // // // //                   color: Colors.teal.shade50,
// // // // //                   borderRadius: BorderRadius.circular(14),
// // // // //                 ),
// // // // //                 child: Center(
// // // // //                   child: Text(
// // // // //                     initials.isEmpty ? 'T' : initials,
// // // // //                     style: const TextStyle(
// // // // //                       fontSize: 18,
// // // // //                       fontWeight: FontWeight.bold,
// // // // //                       color: primaryColor,
// // // // //                     ),
// // // // //                   ),
// // // // //                 ),
// // // // //               ),
// // // // //               const SizedBox(width: 11),
// // // // //               Expanded(
// // // // //                 child: Column(
// // // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // // //                   children: [
// // // // //                     Text(
// // // // //                       tutorName,
// // // // //                       maxLines: 1,
// // // // //                       overflow: TextOverflow.ellipsis,
// // // // //                       style: const TextStyle(
// // // // //                         fontSize: 16,
// // // // //                         fontWeight: FontWeight.bold,
// // // // //                         color: textColor,
// // // // //                       ),
// // // // //                     ),
// // // // //                     const SizedBox(height: 5),
// // // // //                     Row(
// // // // //                       children: [
// // // // //                         const Icon(
// // // // //                           Icons.star_rounded,
// // // // //                           color: Colors.amber,
// // // // //                           size: 17,
// // // // //                         ),
// // // // //                         const SizedBox(width: 4),
// // // // //                         Text(
// // // // //                           '${rating.toStringAsFixed(1)} ($reviews reviews)',
// // // // //                           style: const TextStyle(
// // // // //                             fontSize: 11,
// // // // //                             color: Colors.black54,
// // // // //                             fontWeight: FontWeight.w600,
// // // // //                           ),
// // // // //                         ),
// // // // //                       ],
// // // // //                     ),
// // // // //                   ],
// // // // //                 ),
// // // // //               ),
// // // // //               if (selectionNumber != null)
// // // // //                 Container(
// // // // //                   padding: const EdgeInsets.symmetric(
// // // // //                     horizontal: 9,
// // // // //                     vertical: 6,
// // // // //                   ),
// // // // //                   decoration: BoxDecoration(
// // // // //                     color: primaryColor,
// // // // //                     borderRadius: BorderRadius.circular(9),
// // // // //                   ),
// // // // //                   child: Text(
// // // // //                     '#$selectionNumber',
// // // // //                     style: const TextStyle(
// // // // //                       color: Colors.white,
// // // // //                       fontSize: 12,
// // // // //                       fontWeight: FontWeight.bold,
// // // // //                     ),
// // // // //                   ),
// // // // //                 ),
// // // // //             ],
// // // // //           ),

// // // // //           if (isSelected &&
// // // // //               selectedSlotsOfTutor != null &&
// // // // //               selectedSlotsOfTutor.isNotEmpty) ...[
// // // // //             const SizedBox(height: 10),
// // // // //             _statusLabel(
// // // // //               'Selected: '
// // // // //               '${selectedSlotsOfTutor.map((slot) => '${slot['day']} ${slot['time']}').join(', ')}'
// // // // //               ' — queue position $selectionNumber',
// // // // //               Icons.check_circle,
// // // // //               Colors.green,
// // // // //             ),
// // // // //           ],

// // // // //           const SizedBox(height: 15),

// // // // //           // LOCATION
// // // // //           Row(
// // // // //             children: [
// // // // //               const Icon(
// // // // //                 Icons.location_on_outlined,
// // // // //                 size: 17,
// // // // //                 color: primaryColor,
// // // // //               ),
// // // // //               const SizedBox(width: 6),
// // // // //               Expanded(
// // // // //                 child: Text(
// // // // //                   location,
// // // // //                   maxLines: 2,
// // // // //                   overflow: TextOverflow.ellipsis,
// // // // //                   style: const TextStyle(
// // // // //                     fontSize: 12,
// // // // //                     color: Colors.black54,
// // // // //                   ),
// // // // //                 ),
// // // // //               ),
// // // // //               const Icon(
// // // // //                 Icons.near_me_outlined,
// // // // //                 size: 15,
// // // // //                 color: Colors.grey,
// // // // //               ),
// // // // //               const SizedBox(width: 4),
// // // // //               Text(
// // // // //                 '${distance.toStringAsFixed(2)} km',
// // // // //                 style: const TextStyle(
// // // // //                   fontSize: 11,
// // // // //                   color: Colors.black54,
// // // // //                 ),
// // // // //               ),
// // // // //             ],
// // // // //           ),

// // // // //           const SizedBox(height: 14),

// // // // //           _buildDetailRow(
// // // // //             Icons.school_outlined,
// // // // //             'Grade',
// // // // //             grade,
// // // // //           ),

// // // // //           _buildDetailRow(
// // // // //             Icons.account_balance_outlined,
// // // // //             'Institute',
// // // // //             institute,
// // // // //           ),

// // // // //           _buildDetailRow(
// // // // //             Icons.payments_outlined,
// // // // //             'Hourly Fee',
// // // // //             price,
// // // // //             valueColor: primaryColor,
// // // // //           ),

// // // // //           const SizedBox(height: 15),

// // // // //           // PREVIOUS TEACHERS
// // // // //           _buildSectionHeading(
// // // // //             Icons.person_search_outlined,
// // // // //             'Previously Studied Under',
// // // // //           ),

// // // // //           const SizedBox(height: 9),

// // // // //           if (teachers.isEmpty)
// // // // //             _emptyDetail(
// // // // //               'No previous teacher information provided.',
// // // // //             )
// // // // //           else
// // // // //             ...teachers.map((teacher) {
// // // // //               if (teacher is! Map) {
// // // // //                 return const SizedBox.shrink();
// // // // //               }

// // // // //               final name = _displayValue(
// // // // //                 teacher['teacher_name'],
// // // // //                 'Unknown Teacher',
// // // // //               );

// // // // //               final teacherInstitute = _displayValue(
// // // // //                 teacher['institute'],
// // // // //               );

// // // // //               final year = _displayValue(
// // // // //                 teacher['study_year'],
// // // // //               );

// // // // //               final description = _displayValue(
// // // // //                 teacher['description'],
// // // // //                 '',
// // // // //               );

// // // // //               return Container(
// // // // //                 width: double.infinity,
// // // // //                 margin: const EdgeInsets.only(bottom: 7),
// // // // //                 padding: const EdgeInsets.all(11),
// // // // //                 decoration: BoxDecoration(
// // // // //                   color: Colors.grey.shade50,
// // // // //                   borderRadius: BorderRadius.circular(10),
// // // // //                 ),
// // // // //                 child: Column(
// // // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // // //                   children: [
// // // // //                     Text(
// // // // //                       name,
// // // // //                       style: const TextStyle(
// // // // //                         fontSize: 13,
// // // // //                         fontWeight: FontWeight.bold,
// // // // //                       ),
// // // // //                     ),
// // // // //                     const SizedBox(height: 4),
// // // // //                     Text(
// // // // //                       'Institute: $teacherInstitute',
// // // // //                       style: const TextStyle(
// // // // //                         fontSize: 11,
// // // // //                         color: Colors.black54,
// // // // //                       ),
// // // // //                     ),
// // // // //                     if (year != 'Not provided')
// // // // //                       Text(
// // // // //                         'Study year: $year',
// // // // //                         style: const TextStyle(
// // // // //                           fontSize: 11,
// // // // //                           color: Colors.black54,
// // // // //                         ),
// // // // //                       ),
// // // // //                     if (description.isNotEmpty)
// // // // //                       Text(
// // // // //                         'Details: $description',
// // // // //                         style: const TextStyle(
// // // // //                           fontSize: 11,
// // // // //                           color: Colors.black54,
// // // // //                         ),
// // // // //                       ),
// // // // //                   ],
// // // // //                 ),
// // // // //               );
// // // // //             }),

// // // // //           const SizedBox(height: 12),

// // // // //           // LAB STATUS
// // // // //           _buildSectionHeading(
// // // // //             Icons.science_outlined,
// // // // //             'Course Lab',
// // // // //           ),

// // // // //           const SizedBox(height: 8),

// // // // //           _statusLabel(
// // // // //             labCompleted
// // // // //                 ? 'Lab Completed'
// // // // //                 : 'Lab Not Completed / Not Confirmed',
// // // // //             labCompleted
// // // // //                 ? Icons.check_circle
// // // // //                 : Icons.info_outline,
// // // // //             labCompleted ? Colors.green : Colors.orange,
// // // // //           ),

// // // // //           const SizedBox(height: 15),

// // // // //           // PROGRAMMING LANGUAGES
// // // // //           _buildSectionHeading(
// // // // //             Icons.code,
// // // // //             'Programming Languages',
// // // // //           ),

// // // // //           const SizedBox(height: 8),

// // // // //           if (languages.isEmpty)
// // // // //             _emptyDetail(
// // // // //               'No programming languages provided for this course.',
// // // // //             )
// // // // //           else
// // // // //             Wrap(
// // // // //               spacing: 7,
// // // // //               runSpacing: 7,
// // // // //               children: languages.map((language) {
// // // // //                 final name = language is Map
// // // // //                     ? _displayValue(
// // // // //                         language['language_name'],
// // // // //                         'Unknown',
// // // // //                       )
// // // // //                     : language.toString();

// // // // //                 return Container(
// // // // //                   padding: const EdgeInsets.symmetric(
// // // // //                     horizontal: 11,
// // // // //                     vertical: 7,
// // // // //                   ),
// // // // //                   decoration: BoxDecoration(
// // // // //                     color: Colors.deepPurple.shade50,
// // // // //                     borderRadius: BorderRadius.circular(20),
// // // // //                   ),
// // // // //                   child: Text(
// // // // //                     name,
// // // // //                     style: TextStyle(
// // // // //                       color: Colors.deepPurple.shade700,
// // // // //                       fontSize: 12,
// // // // //                       fontWeight: FontWeight.w600,
// // // // //                     ),
// // // // //                   ),
// // // // //                 );
// // // // //               }).toList(),
// // // // //             ),

// // // // //           const SizedBox(height: 17),

// // // // //           // AVAILABLE SLOTS
// // // // //           _buildSectionHeading(
// // // // //             Icons.schedule,
// // // // //             'Available Time Slots',
// // // // //           ),

// // // // //           const SizedBox(height: 10),

// // // // //           if (slots.isEmpty)
// // // // //             _emptyDetail('No available time slots.')
// // // // //           else
// // // // //             ...slots.map((slot) {
// // // // //               return _buildAvailableSlot(
// // // // //                 tutorId: tutorId,
// // // // //                 day: slot['day'].toString(),
// // // // //                 time: slot['time'].toString(),
// // // // //               );
// // // // //             }),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // SECTION HEADING
// // // // //   // ============================================================

// // // // //   Widget _buildSectionHeading(
// // // // //     IconData icon,
// // // // //     String title,
// // // // //   ) {
// // // // //     return Row(
// // // // //       children: [
// // // // //         Icon(
// // // // //           icon,
// // // // //           color: primaryColor,
// // // // //           size: 18,
// // // // //         ),
// // // // //         const SizedBox(width: 7),
// // // // //         Text(
// // // // //           title,
// // // // //           style: const TextStyle(
// // // // //             fontWeight: FontWeight.bold,
// // // // //             fontSize: 13,
// // // // //             color: textColor,
// // // // //           ),
// // // // //         ),
// // // // //       ],
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // DETAIL ROW
// // // // //   // ============================================================

// // // // //   Widget _buildDetailRow(
// // // // //     IconData icon,
// // // // //     String title,
// // // // //     String value, {
// // // // //     Color? valueColor,
// // // // //   }) {
// // // // //     return Container(
// // // // //       margin: const EdgeInsets.only(bottom: 7),
// // // // //       padding: const EdgeInsets.symmetric(
// // // // //         horizontal: 11,
// // // // //         vertical: 10,
// // // // //       ),
// // // // //       decoration: BoxDecoration(
// // // // //         color: Colors.grey.shade50,
// // // // //         borderRadius: BorderRadius.circular(10),
// // // // //       ),
// // // // //       child: Row(
// // // // //         children: [
// // // // //           Icon(
// // // // //             icon,
// // // // //             size: 18,
// // // // //             color: primaryColor,
// // // // //           ),
// // // // //           const SizedBox(width: 9),
// // // // //           SizedBox(
// // // // //             width: 75,
// // // // //             child: Text(
// // // // //               title,
// // // // //               style: const TextStyle(
// // // // //                 fontSize: 12,
// // // // //                 color: Colors.black54,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //           const SizedBox(width: 6),
// // // // //           Expanded(
// // // // //             child: Text(
// // // // //               value,
// // // // //               textAlign: TextAlign.end,
// // // // //               style: TextStyle(
// // // // //                 fontSize: 12,
// // // // //                 fontWeight: FontWeight.bold,
// // // // //                 color: valueColor ?? textColor,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // STATUS LABEL
// // // // //   // ============================================================

// // // // //   Widget _statusLabel(
// // // // //     String title,
// // // // //     IconData icon,
// // // // //     Color color,
// // // // //   ) {
// // // // //     return Container(
// // // // //       padding: const EdgeInsets.symmetric(
// // // // //         horizontal: 10,
// // // // //         vertical: 7,
// // // // //       ),
// // // // //       decoration: BoxDecoration(
// // // // //         color: color.withOpacity(0.09),
// // // // //         borderRadius: BorderRadius.circular(8),
// // // // //       ),
// // // // //       child: Row(
// // // // //         mainAxisSize: MainAxisSize.min,
// // // // //         children: [
// // // // //           Icon(icon, size: 15, color: color),
// // // // //           const SizedBox(width: 6),
// // // // //           Flexible(
// // // // //             child: Text(
// // // // //               title,
// // // // //               style: TextStyle(
// // // // //                 fontSize: 11,
// // // // //                 color: color,
// // // // //                 fontWeight: FontWeight.w600,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // EMPTY DETAIL
// // // // //   // ============================================================

// // // // //   Widget _emptyDetail(String message) {
// // // // //     return Container(
// // // // //       width: double.infinity,
// // // // //       padding: const EdgeInsets.all(10),
// // // // //       decoration: BoxDecoration(
// // // // //         color: Colors.grey.shade50,
// // // // //         borderRadius: BorderRadius.circular(9),
// // // // //       ),
// // // // //       child: Text(
// // // // //         message,
// // // // //         style: const TextStyle(
// // // // //           fontSize: 11,
// // // // //           color: Colors.grey,
// // // // //         ),
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // AVAILABLE SLOT (PER TUTOR)
// // // // //   // ============================================================

// // // // //   Widget _buildAvailableSlot({
// // // // //     required int? tutorId,
// // // // //     required String day,
// // // // //     required String time,
// // // // //   }) {
// // // // //     final isSelected = tutorId != null &&
// // // // //         _isSlotSelected(tutorId, day, time);

// // // // //     return Container(
// // // // //       margin: const EdgeInsets.only(bottom: 8),
// // // // //       padding: const EdgeInsets.symmetric(
// // // // //         horizontal: 10,
// // // // //         vertical: 9,
// // // // //       ),
// // // // //       decoration: BoxDecoration(
// // // // //         color: isSelected
// // // // //             ? Colors.teal.shade50
// // // // //             : Colors.grey.shade50,
// // // // //         borderRadius: BorderRadius.circular(11),
// // // // //         border: Border.all(
// // // // //           color: isSelected
// // // // //               ? primaryColor
// // // // //               : Colors.grey.shade200,
// // // // //         ),
// // // // //       ),
// // // // //       child: Row(
// // // // //         children: [
// // // // //           const Icon(
// // // // //             Icons.calendar_today_outlined,
// // // // //             size: 15,
// // // // //             color: primaryColor,
// // // // //           ),
// // // // //           const SizedBox(width: 7),
// // // // //           Expanded(
// // // // //             flex: 3,
// // // // //             child: Text(
// // // // //               day,
// // // // //               style: const TextStyle(
// // // // //                 fontSize: 12,
// // // // //                 fontWeight: FontWeight.w600,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //           const Icon(
// // // // //             Icons.access_time,
// // // // //             size: 15,
// // // // //             color: primaryColor,
// // // // //           ),
// // // // //           const SizedBox(width: 6),
// // // // //           Expanded(
// // // // //             flex: 4,
// // // // //             child: Text(
// // // // //               time,
// // // // //               style: const TextStyle(
// // // // //                 fontSize: 11,
// // // // //                 fontWeight: FontWeight.w600,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //           const SizedBox(width: 5),
// // // // //           SizedBox(
// // // // //             height: 34,
// // // // //             child: ElevatedButton(
// // // // //               onPressed: tutorId == null
// // // // //                   ? null
// // // // //                   : () => _toggleSlot(tutorId, day, time),
// // // // //               style: ElevatedButton.styleFrom(
// // // // //                 backgroundColor: isSelected
// // // // //                     ? darkPrimaryColor
// // // // //                     : primaryColor,
// // // // //                 foregroundColor: Colors.white,
// // // // //                 elevation: 0,
// // // // //                 padding: const EdgeInsets.symmetric(
// // // // //                   horizontal: 11,
// // // // //                 ),
// // // // //                 shape: RoundedRectangleBorder(
// // // // //                   borderRadius: BorderRadius.circular(8),
// // // // //                 ),
// // // // //               ),
// // // // //               child: Text(
// // // // //                 isSelected ? 'Selected' : 'Select',
// // // // //                 style: const TextStyle(fontSize: 10),
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }
// // // // // }






































// // // // // import 'dart:convert';
// // // // // import 'package:flutter/material.dart';
// // // // // import 'package:house_of_tutor/services/api_client.dart';
// // // // // import 'package:house_of_tutor/services/auth_store.dart';

// // // // // class StudentFindTutor extends StatefulWidget {
// // // // //   final int courseId;
// // // // //   final String courseName;
// // // // //   final double? userLat;
// // // // //   final double? userLng;
// // // // //   final int? recommendedTutorId;

// // // // //   const StudentFindTutor({
// // // // //     super.key,
// // // // //     required this.courseId,
// // // // //     required this.courseName,
// // // // //     this.userLat,
// // // // //     this.userLng,
// // // // //     this.recommendedTutorId,
// // // // //   });

// // // // //   @override
// // // // //   State<StudentFindTutor> createState() => _StudentFindTutorState();
// // // // // }

// // // // // class _StudentFindTutorState extends State<StudentFindTutor> {
// // // // //   // ============================================================
// // // // //   // COLORS
// // // // //   // ============================================================

// // // // //   static const Color primaryColor = Color(0xFF1E8E7E);
// // // // //   static const Color darkPrimaryColor = Color(0xFF176B60);
// // // // //   static const Color backgroundColor = Color(0xFFF4F6F8);
// // // // //   static const Color textColor = Color(0xFF263238);

// // // // //   // ============================================================
// // // // //   // STATE
// // // // //   // ============================================================

// // // // //   bool isLoading = true;
// // // // //   bool isSubmitting = false;

// // // // //   List<dynamic> tutorsList = [];
// // // // //   List<dynamic> filteredTutors = [];

// // // // //   String errorMessage = '';
// // // // //   String sortBy = 'feedback';

// // // // //   final TextEditingController searchController =
// // // // //       TextEditingController();

// // // // //   final TextEditingController learningDurationController =
// // // // //       TextEditingController();

// // // // //   // Each tutor has its OWN selected weekly slots.
// // // // //   // Key = tutorId, Value = list of {'day': ..., 'time': ...}
// // // // //   // The enrolled course plan decides how many slots per week
// // // // //   // each tutor needs (Normal = 1, Fast Track 8w/2 = 2, Fast
// // // // //   // Track 4w/4 = 4). The backend rejects the request when a
// // // // //   // tutor does not have exactly that many slots.
// // // // //   // Map literal is a LinkedHashMap, so selection order
// // // // //   // (queue order) is preserved.
// // // // //   final Map<int, List<Map<String, String>>> selectedSlots =
// // // // //       <int, List<Map<String, String>>>{};

// // // // //   // Filled from the search response wrapper (plan_type /
// // // // //   // required_slots_per_week) so the dialog and the pre-submit
// // // // //   // check can enforce the enrolled plan. The backend takes
// // // // //   // the plan from the student's enrollment, NOT from the
// // // // //   // request body, so there is no plan selector anymore.
// // // // //   String enrolledPlanType = '';
// // // // //   int requiredSlotsPerWeek = 0;

// // // // //   String learningMode = 'FullTime';
// // // // //   String learningDurationUnit = 'Days';

// // // // //   DateTime startDate = DateTime.now();

// // // // //   @override
// // // // //   void initState() {
// // // // //     super.initState();
// // // // //     searchController.addListener(_filterTutors);
// // // // //     fetchTutors();
// // // // //   }

// // // // //   @override
// // // // //   void dispose() {
// // // // //     searchController.dispose();
// // // // //     learningDurationController.dispose();
// // // // //     super.dispose();
// // // // //   }

// // // // //   // ============================================================
// // // // //   // LOCATION
// // // // //   // ============================================================

// // // // //   bool _isValidLatitude(double value) =>
// // // // //       value >= -90 && value <= 90;

// // // // //   bool _isValidLongitude(double value) =>
// // // // //       value >= -180 && value <= 180;

// // // // //   Future<Map<String, double>?> _getUserLocation() async {
// // // // //     if (widget.userLat != null &&
// // // // //         widget.userLng != null &&
// // // // //         _isValidLatitude(widget.userLat!) &&
// // // // //         _isValidLongitude(widget.userLng!)) {
// // // // //       return {
// // // // //         'latitude': widget.userLat!,
// // // // //         'longitude': widget.userLng!,
// // // // //       };
// // // // //     }

// // // // //     await AuthStore.instance.hydrate();

// // // // //     final lat = AuthStore.instance.lastLat;
// // // // //     final lng = AuthStore.instance.lastLng;

// // // // //     if (lat == null || lng == null) return null;

// // // // //     if (!_isValidLatitude(lat) || !_isValidLongitude(lng)) {
// // // // //       return null;
// // // // //     }

// // // // //     return {
// // // // //       'latitude': lat,
// // // // //       'longitude': lng,
// // // // //     };
// // // // //   }

// // // // //   // ============================================================
// // // // //   // GENERAL HELPERS
// // // // //   // ============================================================

// // // // //   String _displayValue(
// // // // //     dynamic value, [
// // // // //     String fallback = 'Not provided',
// // // // //   ]) {
// // // // //     if (value == null) return fallback;

// // // // //     final result = value.toString().trim();

// // // // //     if (result.isEmpty || result.toLowerCase() == 'null') {
// // // // //       return fallback;
// // // // //     }

// // // // //     return result;
// // // // //   }

// // // // //   dynamic _firstValue(Map item, List<String> keys) {
// // // // //     for (final key in keys) {
// // // // //       final value = item[key];

// // // // //       if (value != null &&
// // // // //           value.toString().trim().isNotEmpty) {
// // // // //         return value;
// // // // //       }
// // // // //     }

// // // // //     return null;
// // // // //   }

// // // // //   double _toDouble(dynamic value) {
// // // // //     if (value is num) return value.toDouble();
// // // // //     return double.tryParse(value?.toString().trim() ?? '') ?? 0;
// // // // //   }

// // // // //   int _toInt(dynamic value) {
// // // // //     if (value is num) return value.toInt();
// // // // //     return int.tryParse(value?.toString().trim() ?? '') ?? 0;
// // // // //   }

// // // // //   int? _toIntNullable(dynamic value) {
// // // // //     if (value is num) return value.toInt();
// // // // //     return int.tryParse(value?.toString().trim() ?? '');
// // // // //   }

// // // // //   bool _toBool(dynamic value) {
// // // // //     if (value == true) return true;
// // // // //     if (value == false || value == null) return false;

// // // // //     return value.toString().toLowerCase() == 'true' ||
// // // // //         value.toString() == '1';
// // // // //   }

// // // // //   String _formatDate(DateTime date) {
// // // // //     final year = date.year.toString().padLeft(4, '0');
// // // // //     final month = date.month.toString().padLeft(2, '0');
// // // // //     final day = date.day.toString().padLeft(2, '0');

// // // // //     return '$year-$month-$day';
// // // // //   }

// // // // //   String _formatDisplayDate(DateTime date) {
// // // // //     return '${date.day.toString().padLeft(2, '0')}/'
// // // // //         '${date.month.toString().padLeft(2, '0')}/'
// // // // //         '${date.year}';
// // // // //   }

// // // // //   String _extractErrorMessage(dynamic data, String fallback) {
// // // // //     if (data is Map) {
// // // // //       final message = data['message'] ?? data['error'];

// // // // //       if (message != null &&
// // // // //           message.toString().trim().isNotEmpty) {
// // // // //         return message.toString();
// // // // //       }
// // // // //     }

// // // // //     return fallback;
// // // // //   }

// // // // //   // ============================================================
// // // // //   // TUTOR INFORMATION
// // // // //   // ============================================================

// // // // //   int? _getTutorId(dynamic tutor) {
// // // // //     if (tutor is! Map) return null;

// // // // //     return _toIntNullable(
// // // // //       _firstValue(tutor, [
// // // // //         'tutor_id',
// // // // //         'tutorId',
// // // // //         'id',
// // // // //       ]),
// // // // //     );
// // // // //   }

// // // // //   String _getTutorName(dynamic tutor) {
// // // // //     if (tutor is! Map) return 'Tutor';

// // // // //     return _displayValue(
// // // // //       _firstValue(tutor, [
// // // // //         'tutor_name',
// // // // //         'tutorName',
// // // // //         'name',
// // // // //         'full_name',
// // // // //         'fullName',
// // // // //       ]),
// // // // //       'Tutor',
// // // // //     );
// // // // //   }

// // // // //   String _getTutorNameById(int tutorId) {
// // // // //     for (final tutor in tutorsList) {
// // // // //       if (_getTutorId(tutor) == tutorId) {
// // // // //         return _getTutorName(tutor);
// // // // //       }
// // // // //     }
// // // // //     return 'Tutor #$tutorId';
// // // // //   }

// // // // //   String _getInstitute(dynamic tutor) {
// // // // //     if (tutor is! Map) return 'Not provided';

// // // // //     return _displayValue(
// // // // //       _firstValue(tutor, ['institute', 'Institute']),
// // // // //     );
// // // // //   }

// // // // //   String _getGrade(dynamic tutor) {
// // // // //     if (tutor is! Map) return 'Not provided';

// // // // //     return _displayValue(
// // // // //       _firstValue(tutor, ['grade', 'Grade']),
// // // // //     );
// // // // //   }

// // // // //   String _getHourlyPrice(dynamic tutor) {
// // // // //     if (tutor is! Map) return 'Not provided';

// // // // //     final value = _firstValue(tutor, [
// // // // //       'hourly_rate',
// // // // //       'hourlyRate',
// // // // //     ]);

// // // // //     if (value == null) return 'Not provided';

// // // // //     final amount = double.tryParse(value.toString());

// // // // //     if (amount == null) return 'Not provided';

// // // // //     final formatted = amount == amount.roundToDouble()
// // // // //         ? amount.toStringAsFixed(0)
// // // // //         : amount.toStringAsFixed(2);

// // // // //     return 'Rs. $formatted / hour';
// // // // //   }

// // // // //   double _getRating(dynamic tutor) {
// // // // //     if (tutor is! Map) return 0;

// // // // //     return _toDouble(
// // // // //       _firstValue(tutor, [
// // // // //         'average_rating',
// // // // //         'averageRating',
// // // // //       ]),
// // // // //     );
// // // // //   }

// // // // //   int _getReviewCount(dynamic tutor) {
// // // // //     if (tutor is! Map) return 0;

// // // // //     return _toInt(
// // // // //       _firstValue(tutor, [
// // // // //         'total_reviews',
// // // // //         'totalReviews',
// // // // //       ]),
// // // // //     );
// // // // //   }

// // // // //   String _getLocation(dynamic tutor) {
// // // // //     if (tutor is! Map) return 'Location unavailable';

// // // // //     return _displayValue(
// // // // //       _firstValue(tutor, ['location', 'address']),
// // // // //       'Location unavailable',
// // // // //     );
// // // // //   }

// // // // //   double _getDistance(dynamic tutor) {
// // // // //     if (tutor is! Map) return 0;
// // // // //     return _toDouble(tutor['distance']);
// // // // //   }

// // // // //   List<dynamic> _getPreviousTeachers(dynamic tutor) {
// // // // //     if (tutor is! Map) return [];

// // // // //     final data = tutor['previous_teachers'];
// // // // //     return data is List ? data : [];
// // // // //   }

// // // // //   List<dynamic> _getProgrammingLanguages(dynamic tutor) {
// // // // //     if (tutor is! Map) return [];

// // // // //     final data = tutor['programming_languages'];
// // // // //     return data is List ? data : [];
// // // // //   }

// // // // //   bool _getLabCompleted(dynamic tutor) {
// // // // //     if (tutor is! Map) return false;
// // // // //     return _toBool(tutor['lab_completed']);
// // // // //   }

// // // // //   // ============================================================
// // // // //   // AVAILABLE SLOTS
// // // // //   // ============================================================

// // // // //   List<dynamic> _getSlots(dynamic tutor) {
// // // // //     if (tutor is! Map) return [];

// // // // //     final rawSlots = tutor['common_slots'];

// // // // //     if (rawSlots is! List) return [];

// // // // //     return rawSlots.where((slot) {
// // // // //       if (slot is! Map) return false;

// // // // //       final day = slot['day']?.toString().trim() ?? '';
// // // // //       final time = slot['time']?.toString().trim() ?? '';

// // // // //       // If the backend supplies is_available, respect its value.
// // // // //       // If the property is absent, the slot is treated as available.
// // // // //       final availability = slot['is_available'];

// // // // //       final available =
// // // // //           availability == null || _toBool(availability);

// // // // //       return available && day.isNotEmpty && time.isNotEmpty;
// // // // //     }).toList();
// // // // //   }

// // // // //   // ============================================================
// // // // //   // FETCH VISITING TUTORS
// // // // //   // ============================================================

// // // // //   Future<void> fetchTutors() async {
// // // // //     if (!mounted) return;

// // // // //     setState(() {
// // // // //       isLoading = true;
// // // // //       errorMessage = '';
// // // // //     });

// // // // //     try {
// // // // //       final location = await _getUserLocation();

// // // // //       if (location == null) {
// // // // //         throw Exception(
// // // // //           'Your location is not available. Please update your location and try again.',
// // // // //         );
// // // // //       }

// // // // //       final userLat = location['latitude']!;
// // // // //       final userLng = location['longitude']!;

// // // // //       final endpoint =
// // // // //           '/api/Student/search-by-time-location-visiting-tutor'
// // // // //           '?userLat=$userLat'
// // // // //           '&userLng=$userLng'
// // // // //           '&courseId=${widget.courseId}'
// // // // //           '&sortBy=$sortBy';

// // // // //       debugPrint('VISITING TUTOR SEARCH: $endpoint');

// // // // //       final response = await ApiClient.get(endpoint);

// // // // //       debugPrint('Search Status: ${response.statusCode}');
// // // // //       debugPrint('Search Response: ${response.body}');

// // // // //       final data = await ApiClient.decodeJson(response);

// // // // //       if (!mounted) return;

// // // // //       if (response.statusCode >= 200 &&
// // // // //           response.statusCode < 300) {
// // // // //         List<dynamic> tutors = [];

// // // // //         if (data is Map && data['tutors'] is List) {
// // // // //           tutors = data['tutors'];
// // // // //         } else if (data is List) {
// // // // //           tutors = data;
// // // // //         }

// // // // //         if (data is Map) {
// // // // //           enrolledPlanType =
// // // // //               data['plan_type']?.toString() ?? '';

// // // // //           final dynamic required =
// // // // //               data['required_slots_per_week'];

// // // // //           requiredSlotsPerWeek =
// // // // //               required is num ? required.toInt() : 0;
// // // // //         }

// // // // //         final recommendedId = widget.recommendedTutorId;
// // // // //         if (recommendedId != null) {
// // // // //           final index = tutors.indexWhere(
// // // // //             (tutor) => _getTutorId(tutor) == recommendedId,
// // // // //           );
// // // // //           if (index > 0) {
// // // // //             final selectedTutor = tutors.removeAt(index);
// // // // //             tutors.insert(0, selectedTutor);
// // // // //           }
// // // // //         }

// // // // //         setState(() {
// // // // //           tutorsList = tutors;
// // // // //           filteredTutors = List.from(tutors);
// // // // //           errorMessage = '';
// // // // //           isLoading = false;
// // // // //         });

// // // // //         _filterTutors();
// // // // //       } else {
// // // // //         setState(() {
// // // // //           tutorsList = [];
// // // // //           filteredTutors = [];
// // // // //           errorMessage = _extractErrorMessage(
// // // // //             data,
// // // // //             'No tutors available.',
// // // // //           );
// // // // //           isLoading = false;
// // // // //         });
// // // // //       }
// // // // //     } catch (e) {
// // // // //       debugPrint('StudentFindTutor Error: $e');

// // // // //       if (!mounted) return;

// // // // //       setState(() {
// // // // //         isLoading = false;
// // // // //         tutorsList = [];
// // // // //         filteredTutors = [];
// // // // //         errorMessage = e.toString().replaceFirst(
// // // // //               'Exception: ',
// // // // //               '',
// // // // //             );
// // // // //       });
// // // // //     }
// // // // //   }

// // // // //   // ============================================================
// // // // //   // SEARCH AND SORT
// // // // //   // ============================================================

// // // // //   void _filterTutors() {
// // // // //     if (!mounted) return;

// // // // //     final query = searchController.text.trim().toLowerCase();

// // // // //     final results = tutorsList.where((tutor) {
// // // // //       final name = _getTutorName(tutor).toLowerCase();
// // // // //       final institute = _getInstitute(tutor).toLowerCase();

// // // // //       return name.contains(query) ||
// // // // //           institute.contains(query);
// // // // //     }).toList();

// // // // //     setState(() {
// // // // //       filteredTutors = results;
// // // // //     });
// // // // //   }

// // // // //   void _changeSort(String? value) {
// // // // //     if (value == null || value == sortBy) return;

// // // // //     // Selections are kept because they are stored by tutor ID.
// // // // //     setState(() {
// // // // //       sortBy = value;
// // // // //     });

// // // // //     fetchTutors();
// // // // //   }

// // // // //   // ============================================================
// // // // //   // SLOT / TUTOR SELECTION (PER TUTOR)
// // // // //   // ============================================================

// // // // //   bool _isSlotSelected(int tutorId, String day, String time) {
// // // // //     final slots = selectedSlots[tutorId];

// // // // //     if (slots == null) return false;

// // // // //     return slots.any(
// // // // //       (slot) =>
// // // // //           slot['day']!.trim().toLowerCase() ==
// // // // //               day.trim().toLowerCase() &&
// // // // //           slot['time']!.trim().toLowerCase() ==
// // // // //               time.trim().toLowerCase(),
// // // // //     );
// // // // //   }

// // // // //   // Tap a slot -> the slot is added to this tutor's weekly
// // // // //   // slots (a tutor may get 1, 2 or 4 slots depending on the
// // // // //   // enrolled plan). Tap the same slot again -> only that
// // // // //   // slot is removed; when the last slot goes, the tutor is
// // // // //   // removed too.
// // // // //   void _toggleSlot(int tutorId, String day, String time) {
// // // // //     setState(() {
// // // // //       final slots = selectedSlots.putIfAbsent(
// // // // //         tutorId,
// // // // //         () => <Map<String, String>>[],
// // // // //       );

// // // // //       final int existing = slots.indexWhere(
// // // // //         (slot) =>
// // // // //             slot['day']!.trim().toLowerCase() ==
// // // // //                 day.trim().toLowerCase() &&
// // // // //             slot['time']!.trim().toLowerCase() ==
// // // // //                 time.trim().toLowerCase(),
// // // // //       );

// // // // //       if (existing >= 0) {
// // // // //         slots.removeAt(existing);

// // // // //         if (slots.isEmpty) {
// // // // //           selectedSlots.remove(tutorId);
// // // // //         }
// // // // //       } else {
// // // // //         slots.add({'day': day.trim(), 'time': time.trim()});
// // // // //       }
// // // // //     });
// // // // //   }

// // // // //   void _removeTutor(int tutorId) {
// // // // //     setState(() {
// // // // //       selectedSlots.remove(tutorId);
// // // // //     });
// // // // //   }

// // // // //   void _clearSelection() {
// // // // //     setState(() {
// // // // //       selectedSlots.clear();
// // // // //     });
// // // // //   }

// // // // //   // ============================================================
// // // // //   // CREATE REQUEST
// // // // //   // Backend: POST /api/Student/create-request
// // // // //   // ============================================================

// // // // //   Future<void> bookClassRequest() async {
// // // // //     if (selectedSlots.isEmpty) {
// // // // //       _showError(
// // // // //         'Please select at least one tutor with a time slot.',
// // // // //       );
// // // // //       return;
// // // // //     }

// // // // //     final now = DateTime.now();

// // // // //     final today = DateTime(now.year, now.month, now.day);

// // // // //     final selectedDate = DateTime(
// // // // //       startDate.year,
// // // // //       startDate.month,
// // // // //       startDate.day,
// // // // //     );

// // // // //     if (selectedDate.isBefore(today)) {
// // // // //       _showError('Start date cannot be in the past.');
// // // // //       return;
// // // // //     }

// // // // //     // ----------------------------------------------------------
// // // // //     // LEARNING DURATION
// // // // //     // ----------------------------------------------------------

// // // // //     int? learningDuration;

// // // // //     if (learningMode == 'SpecificTime') {
// // // // //       learningDuration = int.tryParse(
// // // // //         learningDurationController.text.trim(),
// // // // //       );

// // // // //       if (learningDuration == null || learningDuration <= 0) {
// // // // //         _showError('Enter a valid learning duration.');
// // // // //         return;
// // // // //       }

// // // // //       if (!['Days', 'Weeks', 'Months']
// // // // //           .contains(learningDurationUnit)) {
// // // // //         _showError('Please select a valid duration unit.');
// // // // //         return;
// // // // //       }
// // // // //     }

// // // // //     // ----------------------------------------------------------
// // // // //     // ACCELERATED PLAN
// // // // //     // ----------------------------------------------------------

// // // // //     // The enrolled plan (not the request body) decides how
// // // // //     // many slots each tutor must have. The backend rejects
// // // // //     // the whole request when the count does not match, so
// // // // //     // check it here first and show a clear message.
// // // // //     if (requiredSlotsPerWeek > 0) {
// // // // //       for (final entry in selectedSlots.entries) {
// // // // //         if (entry.value.length != requiredSlotsPerWeek) {
// // // // //           _showError(
// // // // //             '${_getTutorNameById(entry.key)}: your course plan '
// // // // //             'needs exactly $requiredSlotsPerWeek slot(s) per week '
// // // // //             'for every tutor, but this tutor has '
// // // // //             '${entry.value.length} selected.',
// // // // //           );
// // // // //           return;
// // // // //         }
// // // // //       }
// // // // //     }

// // // // //     if (!mounted) return;

// // // // //     setState(() {
// // // // //       isSubmitting = true;
// // // // //     });

// // // // //     try {
// // // // //       // --------------------------------------------------------
// // // // //       // TUTOR REQUESTS (each tutor has its own weekly slots)
// // // // //       // Order = queue order (first selected = first in queue)
// // // // //       // "slots" holds ALL weekly slots for that tutor; the
// // // // //       // backend requires exactly required_slots_per_week of
// // // // //       // them (Normal = 1, Fast Track = 2 or 4).
// // // // //       // --------------------------------------------------------

// // // // //       final tutorRequests = selectedSlots.entries
// // // // //           .map((entry) => {
// // // // //                 'tutor_id': entry.key,

// // // // //                 // Primary slot = first selected slot.
// // // // //                 // CreateTutorRequestDto.day/time are NON-NULLABLE
// // // // //                 // strings and the project has nullable reference
// // // // //                 // types enabled, so model binding treats them as
// // // // //                 // implicitly required — they must always be sent
// // // // //                 // (same shape as the group's React reference app).
// // // // //                 'day': entry.value.first['day'],
// // // // //                 'time': entry.value.first['time'],

// // // // //                 // ALL weekly slots selected for this tutor
// // // // //                 // (exactly required_slots_per_week of them).
// // // // //                 'slots': entry.value
// // // // //                     .map(
// // // // //                       (slot) => {
// // // // //                         'day': slot['day'],
// // // // //                         'time': slot['time'],
// // // // //                       },
// // // // //                     )
// // // // //                     .toList(),
// // // // //               })
// // // // //           .toList();

// // // // //       // --------------------------------------------------------
// // // // //       // BACKEND REQUEST BODY — identical to the group's React
// // // // //       // reference implementation (StudentFindTutor.js):
// // // // //       // course_id, tutor_requests[{tutor_id, day, time, slots}],
// // // // //       // learning_mode, learning_duration, learning_duration_unit.
// // // // //       // plan_type / requested_duration_weeks /
// // // // //       // requested_classes_per_week are NOT sent: the backend
// // // // //       // reads the plan from the student's enrollment.
// // // // //       // --------------------------------------------------------

// // // // //       final requestBody = <String, dynamic>{
// // // // //         'course_id': widget.courseId,

// // // // //         'tutor_requests': tutorRequests,

// // // // //         'learning_mode': learningMode,

// // // // //         // Always sent (null for FullTime), exactly like the
// // // // //         // React reference — the backend only reads them for
// // // // //         // SpecificTime.
// // // // //         'learning_duration':
// // // // //             learningMode == 'SpecificTime' ? learningDuration : null,
// // // // //         'learning_duration_unit':
// // // // //             learningMode == 'SpecificTime' ? learningDurationUnit : null,

// // // // //         // Optional field. The React reference omits it (the
// // // // //         // backend then defaults to today); this screen keeps its
// // // // //         // Course Start Date picker, so the chosen date is sent.
// // // // //         'start_date': _formatDate(startDate),
// // // // //       };

// // // // //       debugPrint('====================================');
// // // // //       debugPrint('CREATE TUTOR REQUEST');
// // // // //       debugPrint('Request Body: ${jsonEncode(requestBody)}');
// // // // //       debugPrint('====================================');

// // // // //       final response = await ApiClient.post(
// // // // //         '/api/Student/create-request',
// // // // //         requestBody,
// // // // //       );

// // // // //       debugPrint('Create Status: ${response.statusCode}');
// // // // //       debugPrint('Create Response: ${response.body}');

// // // // //       final data = await ApiClient.decodeJson(response);

// // // // //       if (!mounted) return;

// // // // //       if (response.statusCode >= 200 &&
// // // // //           response.statusCode < 300) {
// // // // //         setState(() {
// // // // //           isSubmitting = false;
// // // // //           selectedSlots.clear();

// // // // //           learningDurationController.clear();
// // // // //         });

// // // // //         _showSuccessDialog(
// // // // //           _extractErrorMessage(
// // // // //             data,
// // // // //             'Tutor request created successfully.',
// // // // //           ),
// // // // //           data,
// // // // //         );
// // // // //       } else {
// // // // //         setState(() {
// // // // //           isSubmitting = false;
// // // // //         });

// // // // //         _showError(
// // // // //           _extractErrorMessage(
// // // // //             data,
// // // // //             'Failed to create tutor request.',
// // // // //           ),
// // // // //         );
// // // // //       }
// // // // //     } catch (e) {
// // // // //       if (!mounted) return;

// // // // //       setState(() {
// // // // //         isSubmitting = false;
// // // // //       });

// // // // //       _showError(
// // // // //         'Error creating request: ${e.toString().replaceFirst('Exception: ', '')}',
// // // // //       );
// // // // //     }
// // // // //   }

// // // // //   // ============================================================
// // // // //   // SUCCESS DIALOG
// // // // //   // ============================================================

// // // // //   void _showSuccessDialog(String message, dynamic data) {
// // // // //     final requestGroupId =
// // // // //         data is Map ? data['request_group_id'] : null;

// // // // //     final requestId =
// // // // //         data is Map ? data['request_id'] : null;

// // // // //     final totalTutors =
// // // // //         data is Map ? data['total_tutors'] : null;

// // // // //     final plan =
// // // // //         data is Map ? data['plan_type'] : '';

// // // // //     final deadline =
// // // // //         data is Map ? data['response_deadline'] : null;

// // // // //     final originalWeeks =
// // // // //         data is Map ? data['original_duration_weeks'] : null;

// // // // //     final originalClasses =
// // // // //         data is Map ? data['original_classes_per_week'] : null;

// // // // //     final requestedWeeks =
// // // // //         data is Map ? data['requested_duration_weeks'] : null;

// // // // //     final requestedClasses =
// // // // //         data is Map ? data['requested_classes_per_week'] : null;

// // // // //     final totalClasses =
// // // // //         data is Map ? data['total_classes'] : null;

// // // // //     final responseStartDate =
// // // // //         data is Map ? data['start_date'] : null;

// // // // //     showDialog(
// // // // //       context: context,
// // // // //       barrierDismissible: false,
// // // // //       builder: (dialogContext) {
// // // // //         return AlertDialog(
// // // // //           backgroundColor: Colors.white,
// // // // //           shape: RoundedRectangleBorder(
// // // // //             borderRadius: BorderRadius.circular(22),
// // // // //           ),
// // // // //           content: SingleChildScrollView(
// // // // //             child: Column(
// // // // //               mainAxisSize: MainAxisSize.min,
// // // // //               children: [
// // // // //                 Container(
// // // // //                   height: 76,
// // // // //                   width: 76,
// // // // //                   decoration: BoxDecoration(
// // // // //                     color: Colors.teal.shade50,
// // // // //                     shape: BoxShape.circle,
// // // // //                   ),
// // // // //                   child: const Icon(
// // // // //                     Icons.check_circle_rounded,
// // // // //                     color: primaryColor,
// // // // //                     size: 53,
// // // // //                   ),
// // // // //                 ),
// // // // //                 const SizedBox(height: 16),
// // // // //                 const Text(
// // // // //                   'Request Submitted!',
// // // // //                   style: TextStyle(
// // // // //                     fontSize: 21,
// // // // //                     fontWeight: FontWeight.bold,
// // // // //                     color: textColor,
// // // // //                   ),
// // // // //                 ),
// // // // //                 const SizedBox(height: 9),
// // // // //                 Text(
// // // // //                   message,
// // // // //                   textAlign: TextAlign.center,
// // // // //                   style: const TextStyle(
// // // // //                     color: Colors.black54,
// // // // //                     height: 1.5,
// // // // //                   ),
// // // // //                 ),
// // // // //                 const SizedBox(height: 18),

// // // // //                 if (requestGroupId != null)
// // // // //                   _successDetail(
// // // // //                     'Request Group',
// // // // //                     '#$requestGroupId',
// // // // //                   ),

// // // // //                 if (requestId != null)
// // // // //                   _successDetail(
// // // // //                     'Request ID',
// // // // //                     '$requestId',
// // // // //                   ),

// // // // //                 if (totalTutors != null)
// // // // //                   _successDetail(
// // // // //                     'Selected Tutors',
// // // // //                     '$totalTutors',
// // // // //                   ),

// // // // //                 _successDetail('Course Plan', '$plan'),

// // // // //                 if (originalWeeks != null)
// // // // //                   _successDetail(
// // // // //                     'Original Duration',
// // // // //                     '$originalWeeks weeks',
// // // // //                   ),

// // // // //                 if (originalClasses != null)
// // // // //                   _successDetail(
// // // // //                     'Original Classes/Week',
// // // // //                     '$originalClasses',
// // // // //                   ),

// // // // //                 if (requestedWeeks != null)
// // // // //                   _successDetail(
// // // // //                     'Requested Duration',
// // // // //                     '$requestedWeeks weeks',
// // // // //                   ),

// // // // //                 if (requestedClasses != null)
// // // // //                   _successDetail(
// // // // //                     'Requested Classes/Week',
// // // // //                     '$requestedClasses',
// // // // //                   ),

// // // // //                 if (totalClasses != null)
// // // // //                   _successDetail(
// // // // //                     'Total Course Classes',
// // // // //                     '$totalClasses',
// // // // //                   ),

// // // // //                 if (responseStartDate != null)
// // // // //                   _successDetail(
// // // // //                     'Start Date',
// // // // //                     '$responseStartDate',
// // // // //                   ),

// // // // //                 if (deadline != null)
// // // // //                   _successDetail(
// // // // //                     'Response Deadline',
// // // // //                     '$deadline',
// // // // //                   ),

// // // // //                 const SizedBox(height: 14),

// // // // //                 Container(
// // // // //                   padding: const EdgeInsets.all(13),
// // // // //                   decoration: BoxDecoration(
// // // // //                     color: Colors.teal.shade50,
// // // // //                     borderRadius: BorderRadius.circular(13),
// // // // //                   ),
// // // // //                   child: const Text(
// // // // //                     'The first tutor receives your request first. '
// // // // //                     'They have 2 minutes to respond before the queue proceeds.',
// // // // //                     textAlign: TextAlign.center,
// // // // //                     style: TextStyle(
// // // // //                       color: darkPrimaryColor,
// // // // //                       fontSize: 12,
// // // // //                       height: 1.5,
// // // // //                     ),
// // // // //                   ),
// // // // //                 ),
// // // // //               ],
// // // // //             ),
// // // // //           ),
// // // // //           actions: [
// // // // //             SizedBox(
// // // // //               width: double.infinity,
// // // // //               child: ElevatedButton(
// // // // //                 onPressed: () {
// // // // //                   Navigator.pop(dialogContext);
// // // // //                 },
// // // // //                 style: _primaryButtonStyle(),
// // // // //                 child: const Text('Done'),
// // // // //               ),
// // // // //             ),
// // // // //           ],
// // // // //         );
// // // // //       },
// // // // //     );
// // // // //   }

// // // // //   Widget _successDetail(String title, String value) {
// // // // //     return Padding(
// // // // //       padding: const EdgeInsets.symmetric(vertical: 5),
// // // // //       child: Row(
// // // // //         children: [
// // // // //           Expanded(
// // // // //             child: Text(
// // // // //               title,
// // // // //               style: const TextStyle(
// // // // //                 color: Colors.black54,
// // // // //                 fontSize: 12,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //           const SizedBox(width: 8),
// // // // //           Flexible(
// // // // //             child: Text(
// // // // //               value,
// // // // //               textAlign: TextAlign.end,
// // // // //               style: const TextStyle(
// // // // //                 fontWeight: FontWeight.bold,
// // // // //                 fontSize: 12,
// // // // //                 color: textColor,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // BOOKING CONFIRMATION DIALOG
// // // // //   // ============================================================

  
// // // // // void _showBookingDialog() {
// // // // //   if (selectedSlots.isEmpty) {
// // // // //     _showError('Select a tutor and time slot first.');
// // // // //     return;
// // // // //   }

// // // // //   // Always select FullTime by default whenever dialog opens.
// // // // //   String dialogLearningMode = 'FullTime';

// // // // //   // Default duration unit.
// // // // //   String dialogDurationUnit = 'Days';

// // // // //   // Start with an empty duration.
// // // // //   final learningDurationDialog = TextEditingController();

// // // // //   DateTime dialogStartDate = startDate;

// // // // //   showDialog(
// // // // //     context: context,
// // // // //     builder: (dialogContext) {
// // // // //       return StatefulBuilder(
// // // // //         builder: (context, setDialogState) {
// // // // //           return AlertDialog(
// // // // //             backgroundColor: Colors.white,
// // // // //             shape: RoundedRectangleBorder(
// // // // //               borderRadius: BorderRadius.circular(22),
// // // // //             ),
// // // // //             title: Row(
// // // // //               children: [
// // // // //                 Container(
// // // // //                   height: 42,
// // // // //                   width: 42,
// // // // //                   decoration: BoxDecoration(
// // // // //                     color: Colors.teal.shade50,
// // // // //                     borderRadius: BorderRadius.circular(12),
// // // // //                   ),
// // // // //                   child: const Icon(
// // // // //                     Icons.assignment_outlined,
// // // // //                     color: primaryColor,
// // // // //                   ),
// // // // //                 ),
// // // // //                 const SizedBox(width: 11),
// // // // //                 const Expanded(
// // // // //                   child: Text(
// // // // //                     'Confirm Request',
// // // // //                     style: TextStyle(
// // // // //                       fontSize: 19,
// // // // //                       fontWeight: FontWeight.bold,
// // // // //                     ),
// // // // //                   ),
// // // // //                 ),
// // // // //               ],
// // // // //             ),
// // // // //             content: SizedBox(
// // // // //               width: double.maxFinite,
// // // // //               child: SingleChildScrollView(
// // // // //                 child: Column(
// // // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // // //                   mainAxisSize: MainAxisSize.min,
// // // // //                   children: [
// // // // //                     _dialogSectionTitle(
// // // // //                       'Request Summary (Queue Order)',
// // // // //                     ),

// // // // //                     ...selectedSlots.entries
// // // // //                         .toList()
// // // // //                         .asMap()
// // // // //                         .entries
// // // // //                         .map((item) {
// // // // //                       final position = item.key + 1;
// // // // //                       final tutorId = item.value.key;
// // // // //                       final slots = item.value.value;

// // // // //                       final slotsText = slots
// // // // //                           .map(
// // // // //                             (slot) =>
// // // // //                                 '${slot['day']} - ${slot['time']}',
// // // // //                           )
// // // // //                           .join('\n');

// // // // //                       return _dialogInfo(
// // // // //                         Icons.person_outline,
// // // // //                         '#$position ${_getTutorNameById(tutorId)}\n'
// // // // //                         '$slotsText',
// // // // //                       );
// // // // //                     }),

// // // // //                     const SizedBox(height: 20),

// // // // //                     _dialogSectionTitle('Course Plan'),

// // // // //                     const SizedBox(height: 9),

// // // // //                     _informationBox(
// // // // //                       enrolledPlanType.isNotEmpty
// // // // //                           ? '$enrolledPlanType Plan'
// // // // //                           : 'Your Course Plan',
// // // // //                       requiredSlotsPerWeek > 0
// // // // //                           ? 'This plan needs exactly '
// // // // //                               '$requiredSlotsPerWeek slot(s) per '
// // // // //                               'week for every tutor. The plan is '
// // // // //                               'fixed by your enrollment and cannot '
// // // // //                               'be changed here.'
// // // // //                           : 'The plan is fixed by your enrollment '
// // // // //                               'and cannot be changed here.',
// // // // //                       Colors.teal,
// // // // //                     ),

// // // // //                     const SizedBox(height: 20),

// // // // //                     // _dialogSectionTitle('Course Start Date'),

// // // // //                     // const SizedBox(height: 9),

// // // // //                     // InkWell(
// // // // //                     //   borderRadius: BorderRadius.circular(12),
// // // // //                     //   onTap: () async {
// // // // //                     //     final now = DateTime.now();

// // // // //                     //     final today = DateTime(
// // // // //                     //       now.year,
// // // // //                     //       now.month,
// // // // //                     //       now.day,
// // // // //                     //     );

// // // // //                     //     final selected = await showDatePicker(
// // // // //                     //       context: dialogContext,
// // // // //                     //       initialDate:
// // // // //                     //           dialogStartDate.isBefore(today)
// // // // //                     //               ? today
// // // // //                     //               : dialogStartDate,
// // // // //                     //       firstDate: today,
// // // // //                     //       lastDate: DateTime(2100),
// // // // //                     //       builder: (context, child) {
// // // // //                     //         return Theme(
// // // // //                     //           data: Theme.of(context).copyWith(
// // // // //                     //             colorScheme:
// // // // //                     //                 const ColorScheme.light(
// // // // //                     //               primary: primaryColor,
// // // // //                     //             ),
// // // // //                     //           ),
// // // // //                     //           child: child!,
// // // // //                     //         );
// // // // //                     //       },
// // // // //                     //     );

// // // // //                     //     if (selected != null) {
// // // // //                     //       setDialogState(() {
// // // // //                     //         dialogStartDate = selected;
// // // // //                     //       });
// // // // //                     //     }
// // // // //                     //   },
// // // // //                     //   child: Container(
// // // // //                     //     width: double.infinity,
// // // // //                     //     padding: const EdgeInsets.all(14),
// // // // //                     //     decoration: BoxDecoration(
// // // // //                     //       border: Border.all(
// // // // //                     //         color: Colors.grey.shade300,
// // // // //                     //       ),
// // // // //                     //       borderRadius: BorderRadius.circular(12),
// // // // //                     //     ),
// // // // //                     //     child: Row(
// // // // //                     //       children: [
// // // // //                     //         const Icon(
// // // // //                     //           Icons.date_range_outlined,
// // // // //                     //           color: primaryColor,
// // // // //                     //         ),
// // // // //                     //         const SizedBox(width: 10),
// // // // //                     //         Expanded(
// // // // //                     //           child: Text(
// // // // //                     //             _formatDisplayDate(dialogStartDate),
// // // // //                     //             style: const TextStyle(
// // // // //                     //               fontWeight: FontWeight.w600,
// // // // //                     //             ),
// // // // //                     //           ),
// // // // //                     //         ),
// // // // //                     //         const Icon(
// // // // //                     //           Icons.keyboard_arrow_down,
// // // // //                     //           color: Colors.grey,
// // // // //                     //         ),
// // // // //                     //       ],
// // // // //                     //     ),
// // // // //                     //   ),
// // // // //                     // ),

// // // // //                     const SizedBox(height: 20),

// // // // //                     // _dialogSectionTitle('Learning Mode'),

// // // // //                     // const SizedBox(height: 9),

// // // // //                     // DropdownButtonFormField<String>(
// // // // //                     //   // FullTime is ALWAYS selected initially.
// // // // //                     //   value: 'FullTime',
// // // // //                     //   isExpanded: true,
// // // // //                     //   decoration: _inputDecoration(
// // // // //                     //     'Select learning mode',
// // // // //                     //     Icons.access_time,
// // // // //                     //   ),
// // // // //                     //   items: const [
// // // // //                     //     DropdownMenuItem(
// // // // //                     //       value: 'FullTime',
// // // // //                     //       child: Text('Full Time'),
// // // // //                     //     ),
// // // // //                     //     DropdownMenuItem(
// // // // //                     //       value: 'SpecificTime',
// // // // //                     //       child: Text('Specific Time'),
// // // // //                     //     ),
// // // // //                     //   ],
// // // // //                     //   onChanged: (value) {
// // // // //                     //     if (value == null) return;

// // // // //                     //     setDialogState(() {
// // // // //                     //       dialogLearningMode = value;
// // // // //                     //     });
// // // // //                     //   },
// // // // //                     // ),

// // // // //                     // if (dialogLearningMode == 'SpecificTime') ...[
// // // // //                     //   const SizedBox(height: 12),

// // // // //                     //   TextField(
// // // // //                     //     controller: learningDurationDialog,
// // // // //                     //     keyboardType: TextInputType.number,
// // // // //                     //     decoration: _inputDecoration(
// // // // //                     //       'Learning duration',
// // // // //                     //       Icons.timelapse,
// // // // //                     //     ),
// // // // //                     //   ),

// // // // //                     //   const SizedBox(height: 12),

// // // // //                     //   DropdownButtonFormField<String>(
// // // // //                     //     value: dialogDurationUnit,
// // // // //                     //     isExpanded: true,
// // // // //                     //     decoration: _inputDecoration(
// // // // //                     //       'Duration unit',
// // // // //                     //       Icons.schedule,
// // // // //                     //     ),
// // // // //                     //     items: const [
// // // // //                     //       DropdownMenuItem(
// // // // //                     //         value: 'Days',
// // // // //                     //         child: Text('Days'),
// // // // //                     //       ),
// // // // //                     //       DropdownMenuItem(
// // // // //                     //         value: 'Weeks',
// // // // //                     //         child: Text('Weeks'),
// // // // //                     //       ),
// // // // //                     //       DropdownMenuItem(
// // // // //                     //         value: 'Months',
// // // // //                     //         child: Text('Months'),
// // // // //                     //       ),
// // // // //                     //     ],
// // // // //                     //     onChanged: (value) {
// // // // //                     //       if (value == null) return;

// // // // //                     //       setDialogState(() {
// // // // //                     //         dialogDurationUnit = value;
// // // // //                     //       });
// // // // //                     //     },
// // // // //                     //   ),
// // // // //                     // ],
// // // // //                   ],
// // // // //                 ),
// // // // //               ),
// // // // //             ),
// // // // //             actionsPadding: const EdgeInsets.fromLTRB(
// // // // //               18,
// // // // //               0,
// // // // //               18,
// // // // //               16,
// // // // //             ),
// // // // //             actions: [
// // // // //               Row(
// // // // //                 children: [
// // // // //                   Expanded(
// // // // //                     child: OutlinedButton(
// // // // //                       onPressed: isSubmitting
// // // // //                           ? null
// // // // //                           : () {
// // // // //                               Navigator.pop(dialogContext);
// // // // //                             },
// // // // //                       style: OutlinedButton.styleFrom(
// // // // //                         minimumSize: const Size(0, 48),
// // // // //                         foregroundColor: Colors.black54,
// // // // //                         side: BorderSide(
// // // // //                           color: Colors.grey.shade300,
// // // // //                         ),
// // // // //                         shape: RoundedRectangleBorder(
// // // // //                           borderRadius: BorderRadius.circular(12),
// // // // //                         ),
// // // // //                       ),
// // // // //                       child: const Text('Cancel'),
// // // // //                     ),
// // // // //                   ),

// // // // //                   const SizedBox(width: 10),

// // // // //                   Expanded(
// // // // //                     child: ElevatedButton(
// // // // //                       onPressed: isSubmitting
// // // // //                           ? null
// // // // //                           : () async {
// // // // //                               // Save selected learning mode.
// // // // //                               learningMode = dialogLearningMode;

// // // // //                               learningDurationUnit =
// // // // //                                   dialogDurationUnit;

// // // // //                               startDate = dialogStartDate;

// // // // //                               if (learningMode == 'SpecificTime') {
// // // // //                                 learningDurationController.text =
// // // // //                                     learningDurationDialog.text.trim();
// // // // //                               } else {
// // // // //                                 learningDurationController.clear();
// // // // //                               }

// // // // //                               Navigator.pop(dialogContext);

// // // // //                               await bookClassRequest();
// // // // //                             },
// // // // //                       style: _primaryButtonStyle(),
// // // // //                       child: const Text('Send Request'),
// // // // //                     ),
// // // // //                   ),
// // // // //                 ],
// // // // //               ),
// // // // //             ],
// // // // //           );
// // // // //         },
// // // // //       );
// // // // //     },
// // // // //   ).then((_) {
// // // // //     learningDurationDialog.dispose();
// // // // //   });
// // // // // }


// // // // //   // ============================================================
// // // // //   // DIALOG HELPERS
// // // // //   // ============================================================

// // // // //   Widget _dialogSectionTitle(String title) {
// // // // //     return Text(
// // // // //       title,
// // // // //       style: const TextStyle(
// // // // //         fontWeight: FontWeight.bold,
// // // // //         fontSize: 14,
// // // // //         color: textColor,
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   Widget _dialogInfo(IconData icon, String text) {
// // // // //     return Container(
// // // // //       width: double.infinity,
// // // // //       margin: const EdgeInsets.only(top: 8),
// // // // //       padding: const EdgeInsets.all(12),
// // // // //       decoration: BoxDecoration(
// // // // //         color: Colors.teal.shade50,
// // // // //         borderRadius: BorderRadius.circular(11),
// // // // //       ),
// // // // //       child: Row(
// // // // //         children: [
// // // // //           Icon(icon, color: primaryColor, size: 19),
// // // // //           const SizedBox(width: 9),
// // // // //           Expanded(
// // // // //             child: Text(
// // // // //               text,
// // // // //               style: const TextStyle(
// // // // //                 color: darkPrimaryColor,
// // // // //                 fontWeight: FontWeight.w600,
// // // // //                 fontSize: 12,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   Widget _informationBox(
// // // // //     String title,
// // // // //     String description,
// // // // //     MaterialColor color,
// // // // //   ) {
// // // // //     return Container(
// // // // //       width: double.infinity,
// // // // //       padding: const EdgeInsets.all(12),
// // // // //       decoration: BoxDecoration(
// // // // //         color: color.shade50,
// // // // //         borderRadius: BorderRadius.circular(12),
// // // // //         border: Border.all(color: color.shade100),
// // // // //       ),
// // // // //       child: Column(
// // // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // // //         children: [
// // // // //           Text(
// // // // //             title,
// // // // //             style: TextStyle(
// // // // //               color: color.shade800,
// // // // //               fontWeight: FontWeight.bold,
// // // // //               fontSize: 12,
// // // // //             ),
// // // // //           ),
// // // // //           const SizedBox(height: 4),
// // // // //           Text(
// // // // //             description,
// // // // //             style: TextStyle(
// // // // //               color: color.shade800,
// // // // //               fontSize: 11,
// // // // //               height: 1.45,
// // // // //             ),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   InputDecoration _inputDecoration(
// // // // //     String hint,
// // // // //     IconData icon,
// // // // //   ) {
// // // // //     return InputDecoration(
// // // // //       hintText: hint,
// // // // //       prefixIcon: Icon(icon, size: 19, color: primaryColor),
// // // // //       filled: true,
// // // // //       fillColor: Colors.grey.shade50,
// // // // //       border: OutlineInputBorder(
// // // // //         borderRadius: BorderRadius.circular(12),
// // // // //         borderSide: BorderSide(color: Colors.grey.shade300),
// // // // //       ),
// // // // //       enabledBorder: OutlineInputBorder(
// // // // //         borderRadius: BorderRadius.circular(12),
// // // // //         borderSide: BorderSide(color: Colors.grey.shade300),
// // // // //       ),
// // // // //       focusedBorder: OutlineInputBorder(
// // // // //         borderRadius: BorderRadius.circular(12),
// // // // //         borderSide: const BorderSide(
// // // // //           color: primaryColor,
// // // // //           width: 1.5,
// // // // //         ),
// // // // //       ),
// // // // //       contentPadding: const EdgeInsets.symmetric(
// // // // //         horizontal: 12,
// // // // //         vertical: 14,
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // BUTTON STYLE
// // // // //   // ============================================================

// // // // //   ButtonStyle _primaryButtonStyle() {
// // // // //     return ElevatedButton.styleFrom(
// // // // //       backgroundColor: primaryColor,
// // // // //       foregroundColor: Colors.white,
// // // // //       disabledBackgroundColor: Colors.grey.shade400,
// // // // //       elevation: 0,
// // // // //       minimumSize: const Size(double.infinity, 48),
// // // // //       shape: RoundedRectangleBorder(
// // // // //         borderRadius: BorderRadius.circular(12),
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // ERROR MESSAGE
// // // // //   // ============================================================

// // // // //   void _showError(String message) {
// // // // //     if (!mounted) return;

// // // // //     ScaffoldMessenger.of(context)
// // // // //       ..hideCurrentSnackBar()
// // // // //       ..showSnackBar(
// // // // //         SnackBar(
// // // // //           content: Text(message),
// // // // //           backgroundColor: Colors.red.shade700,
// // // // //           behavior: SnackBarBehavior.floating,
// // // // //           duration: const Duration(seconds: 4),
// // // // //         ),
// // // // //       );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // MAIN SCREEN
// // // // //   // ============================================================

// // // // //   @override
// // // // //   Widget build(BuildContext context) {
// // // // //     return Scaffold(
// // // // //       backgroundColor: backgroundColor,
// // // // //       appBar: AppBar(
// // // // //         elevation: 0,
// // // // //         backgroundColor: Colors.white,
// // // // //         foregroundColor: textColor,
// // // // //         centerTitle: true,
// // // // //         title: Column(
// // // // //           children: [
// // // // //             const Text(
// // // // //               'FIND YOUR TUTOR',
// // // // //               style: TextStyle(
// // // // //                 color: primaryColor,
// // // // //                 fontSize: 10,
// // // // //                 fontWeight: FontWeight.bold,
// // // // //                 letterSpacing: 1.5,
// // // // //               ),
// // // // //             ),
// // // // //             const SizedBox(height: 3),
// // // // //             Text(
// // // // //               widget.courseName,
// // // // //               maxLines: 1,
// // // // //               overflow: TextOverflow.ellipsis,
// // // // //               style: const TextStyle(
// // // // //                 fontSize: 17,
// // // // //                 fontWeight: FontWeight.bold,
// // // // //                 color: textColor,
// // // // //               ),
// // // // //             ),
// // // // //           ],
// // // // //         ),
// // // // //       ),
// // // // //       body: Column(
// // // // //         children: [
// // // // //           // SEARCH AND SORTING
// // // // //           Container(
// // // // //             color: Colors.white,
// // // // //             padding: const EdgeInsets.fromLTRB(16, 10, 16, 15),
// // // // //             child: Column(
// // // // //               children: [
// // // // //                 TextField(
// // // // //                   controller: searchController,
// // // // //                   decoration: InputDecoration(
// // // // //                     hintText: 'Search tutor by name or institute...',
// // // // //                     prefixIcon: const Icon(
// // // // //                       Icons.search,
// // // // //                       color: primaryColor,
// // // // //                     ),
// // // // //                     filled: true,
// // // // //                     fillColor: backgroundColor,
// // // // //                     border: OutlineInputBorder(
// // // // //                       borderRadius: BorderRadius.circular(13),
// // // // //                       borderSide: BorderSide.none,
// // // // //                     ),
// // // // //                     contentPadding: const EdgeInsets.symmetric(
// // // // //                       vertical: 13,
// // // // //                     ),
// // // // //                   ),
// // // // //                 ),
// // // // //                 const SizedBox(height: 11),
// // // // //                 Row(
// // // // //                   children: [
// // // // //                     const Icon(
// // // // //                       Icons.sort,
// // // // //                       color: primaryColor,
// // // // //                       size: 20,
// // // // //                     ),
// // // // //                     const SizedBox(width: 8),
// // // // //                     const Text(
// // // // //                       'Sort by',
// // // // //                       style: TextStyle(
// // // // //                         fontWeight: FontWeight.w600,
// // // // //                         fontSize: 13,
// // // // //                       ),
// // // // //                     ),
// // // // //                     const SizedBox(width: 12),
// // // // //                     Expanded(
// // // // //                       child: DropdownButtonFormField<String>(
// // // // //                         value: sortBy,
// // // // //                         isExpanded: true,
// // // // //                         decoration: InputDecoration(
// // // // //                           contentPadding:
// // // // //                               const EdgeInsets.symmetric(
// // // // //                             horizontal: 12,
// // // // //                             vertical: 5,
// // // // //                           ),
// // // // //                           filled: true,
// // // // //                           fillColor: backgroundColor,
// // // // //                           border: OutlineInputBorder(
// // // // //                             borderRadius: BorderRadius.circular(10),
// // // // //                             borderSide: BorderSide.none,
// // // // //                           ),
// // // // //                         ),
// // // // //                         items: const [
// // // // //                           DropdownMenuItem(
// // // // //                             value: 'feedback',
// // // // //                             child: Text('Feedback'),
// // // // //                           ),
// // // // //                           DropdownMenuItem(
// // // // //                             value: 'institute',
// // // // //                             child: Text('Institute'),
// // // // //                           ),
// // // // //                           DropdownMenuItem(
// // // // //                             value: 'grade',
// // // // //                             child: Text('Grade'),
// // // // //                           ),
// // // // //                           DropdownMenuItem(
// // // // //                             value: 'fee',
// // // // //                             child: Text('Lowest Fee'),
// // // // //                           ),
// // // // //                         ],
// // // // //                         onChanged: isLoading ? null : _changeSort,
// // // // //                       ),
// // // // //                     ),
// // // // //                   ],
// // // // //                 ),
// // // // //               ],
// // // // //             ),
// // // // //           ),

// // // // //           // SELECTED TUTORS SUMMARY
// // // // //           if (selectedSlots.isNotEmpty)
// // // // //             Container(
// // // // //               width: double.infinity,
// // // // //               margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
// // // // //               padding: const EdgeInsets.all(13),
// // // // //               decoration: BoxDecoration(
// // // // //                 color: Colors.teal.shade50,
// // // // //                 borderRadius: BorderRadius.circular(13),
// // // // //                 border: Border.all(color: Colors.teal.shade100),
// // // // //               ),
// // // // //               child: Column(
// // // // //                 crossAxisAlignment: CrossAxisAlignment.start,
// // // // //                 children: [
// // // // //                   Row(
// // // // //                     children: [
// // // // //                       const Icon(
// // // // //                         Icons.event_available,
// // // // //                         color: primaryColor,
// // // // //                       ),
// // // // //                       const SizedBox(width: 10),
// // // // //                       Expanded(
// // // // //                         child: Text(
// // // // //                           '${selectedSlots.length} tutor(s) selected',
// // // // //                           style: const TextStyle(
// // // // //                             fontWeight: FontWeight.bold,
// // // // //                             color: darkPrimaryColor,
// // // // //                             fontSize: 12,
// // // // //                           ),
// // // // //                         ),
// // // // //                       ),
// // // // //                       TextButton(
// // // // //                         onPressed: _clearSelection,
// // // // //                         child: const Text(
// // // // //                           'Clear',
// // // // //                           style: TextStyle(color: primaryColor),
// // // // //                         ),
// // // // //                       ),
// // // // //                     ],
// // // // //                   ),
// // // // //                   ...selectedSlots.entries
// // // // //                       .toList()
// // // // //                       .asMap()
// // // // //                       .entries
// // // // //                       .map((item) {
// // // // //                     final position = item.key + 1;
// // // // //                     final tutorId = item.value.key;
// // // // //                     final slots = item.value.value;

// // // // //                     final String slotsText = slots
// // // // //                         .map(
// // // // //                           (slot) =>
// // // // //                               '${slot['day']} ${slot['time']}',
// // // // //                         )
// // // // //                         .join(', ');

// // // // //                     return Padding(
// // // // //                       padding: const EdgeInsets.only(top: 4),
// // // // //                       child: Row(
// // // // //                         children: [
// // // // //                           Expanded(
// // // // //                             child: Text(
// // // // //                               '#$position  ${_getTutorNameById(tutorId)} | '
// // // // //                               '$slotsText',
// // // // //                               style: const TextStyle(
// // // // //                                 fontSize: 11,
// // // // //                                 color: darkPrimaryColor,
// // // // //                               ),
// // // // //                             ),
// // // // //                           ),
// // // // //                           InkWell(
// // // // //                             onTap: () => _removeTutor(tutorId),
// // // // //                             child: const Icon(
// // // // //                               Icons.close,
// // // // //                               size: 16,
// // // // //                               color: Colors.black45,
// // // // //                             ),
// // // // //                           ),
// // // // //                         ],
// // // // //                       ),
// // // // //                     );
// // // // //                   }),
// // // // //                 ],
// // // // //               ),
// // // // //             ),

// // // // //           // INSTRUCTIONS
// // // // //           Padding(
// // // // //             padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
// // // // //             child: Row(
// // // // //               children: [
// // // // //                 const Icon(
// // // // //                   Icons.info_outline,
// // // // //                   size: 17,
// // // // //                   color: Colors.grey,
// // // // //                 ),
// // // // //                 const SizedBox(width: 7),
// // // // //                 const Expanded(
// // // // //                   child: Text(
// // // // //                     'Select a time slot on each tutor you want. '
// // // // //                     'You can choose multiple tutors, each with their own day and time. '
// // // // //                     'The first selected tutor gets your request first.',
// // // // //                     style: TextStyle(
// // // // //                       color: Colors.black54,
// // // // //                       fontSize: 11,
// // // // //                       height: 1.4,
// // // // //                     ),
// // // // //                   ),
// // // // //                 ),
// // // // //               ],
// // // // //             ),
// // // // //           ),

// // // // //           // TUTOR LIST
// // // // //           Expanded(
// // // // //             child: isLoading
// // // // //                 ? const Center(
// // // // //                     child: CircularProgressIndicator(
// // // // //                       color: primaryColor,
// // // // //                     ),
// // // // //                   )
// // // // //                 : filteredTutors.isEmpty
// // // // //                     ? _buildEmptyView()
// // // // //                     : RefreshIndicator(
// // // // //                         color: primaryColor,
// // // // //                         onRefresh: fetchTutors,
// // // // //                         child: ListView.builder(
// // // // //                           padding: const EdgeInsets.fromLTRB(
// // // // //                             16,
// // // // //                             8,
// // // // //                             16,
// // // // //                             20,
// // // // //                           ),
// // // // //                           itemCount: filteredTutors.length,
// // // // //                           itemBuilder: (context, index) {
// // // // //                             return _buildTutorCard(
// // // // //                               filteredTutors[index],
// // // // //                             );
// // // // //                           },
// // // // //                         ),
// // // // //                       ),
// // // // //           ),
// // // // //         ],
// // // // //       ),

// // // // //       // BOTTOM REQUEST BUTTON
// // // // //       bottomNavigationBar: selectedSlots.isNotEmpty
// // // // //           ? SafeArea(
// // // // //               child: Container(
// // // // //                 padding: const EdgeInsets.all(14),
// // // // //                 decoration: BoxDecoration(
// // // // //                   color: Colors.white,
// // // // //                   boxShadow: [
// // // // //                     BoxShadow(
// // // // //                       color: Colors.black.withOpacity(0.06),
// // // // //                       blurRadius: 12,
// // // // //                       offset: const Offset(0, -3),
// // // // //                     ),
// // // // //                   ],
// // // // //                 ),
// // // // //                 child: ElevatedButton.icon(
// // // // //                   onPressed:
// // // // //                       isSubmitting ? null : _showBookingDialog,
// // // // //                   icon: const Icon(Icons.send_rounded),
// // // // //                   label: Text(
// // // // //                     'Continue with ${selectedSlots.length} Tutor(s)',
// // // // //                   ),
// // // // //                   style: _primaryButtonStyle(),
// // // // //                 ),
// // // // //               ),
// // // // //             )
// // // // //           : null,
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // EMPTY / ERROR VIEW
// // // // //   // ============================================================

// // // // //   Widget _buildEmptyView() {
// // // // //     final hasError = errorMessage.isNotEmpty;

// // // // //     return Center(
// // // // //       child: Padding(
// // // // //         padding: const EdgeInsets.all(25),
// // // // //         child: Column(
// // // // //           mainAxisAlignment: MainAxisAlignment.center,
// // // // //           children: [
// // // // //             Container(
// // // // //               height: 90,
// // // // //               width: 90,
// // // // //               decoration: BoxDecoration(
// // // // //                 color: Colors.grey.shade100,
// // // // //                 shape: BoxShape.circle,
// // // // //               ),
// // // // //               child: Icon(
// // // // //                 hasError
// // // // //                     ? Icons.location_off_outlined
// // // // //                     : Icons.person_search_outlined,
// // // // //                 size: 43,
// // // // //                 color: Colors.grey.shade400,
// // // // //               ),
// // // // //             ),
// // // // //             const SizedBox(height: 17),
// // // // //             Text(
// // // // //               hasError ? 'Unable to Load Tutors' : 'No Tutors Found',
// // // // //               style: const TextStyle(
// // // // //                 fontSize: 17,
// // // // //                 fontWeight: FontWeight.bold,
// // // // //                 color: textColor,
// // // // //               ),
// // // // //             ),
// // // // //             const SizedBox(height: 8),
// // // // //             Text(
// // // // //               hasError
// // // // //                   ? errorMessage
// // // // //                   : 'No tutors are currently available for this course.',
// // // // //               textAlign: TextAlign.center,
// // // // //               style: const TextStyle(
// // // // //                 color: Colors.black54,
// // // // //                 fontSize: 13,
// // // // //                 height: 1.5,
// // // // //               ),
// // // // //             ),
// // // // //             const SizedBox(height: 20),
// // // // //             ElevatedButton.icon(
// // // // //               onPressed: fetchTutors,
// // // // //               icon: const Icon(Icons.refresh),
// // // // //               label: const Text('Try Again'),
// // // // //               style: ElevatedButton.styleFrom(
// // // // //                 backgroundColor: primaryColor,
// // // // //                 foregroundColor: Colors.white,
// // // // //                 padding: const EdgeInsets.symmetric(
// // // // //                   horizontal: 22,
// // // // //                   vertical: 12,
// // // // //                 ),
// // // // //                 shape: RoundedRectangleBorder(
// // // // //                   borderRadius: BorderRadius.circular(11),
// // // // //                 ),
// // // // //               ),
// // // // //             ),
// // // // //           ],
// // // // //         ),
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // TUTOR CARD
// // // // //   // ============================================================

// // // // //   Widget _buildTutorCard(dynamic tutor) {
// // // // //     if (tutor is! Map) {
// // // // //       return const SizedBox.shrink();
// // // // //     }

// // // // //     final tutorId = _getTutorId(tutor);
// // // // //     final tutorName = _getTutorName(tutor);

// // // // //     final initials = tutorName
// // // // //         .trim()
// // // // //         .split(RegExp(r'\s+'))
// // // // //         .where((word) => word.isNotEmpty)
// // // // //         .map((word) => word[0])
// // // // //         .take(2)
// // // // //         .join()
// // // // //         .toUpperCase();

// // // // //     final rating = _getRating(tutor);
// // // // //     final reviews = _getReviewCount(tutor);
// // // // //     final distance = _getDistance(tutor);

// // // // //     final grade = _getGrade(tutor);
// // // // //     final institute = _getInstitute(tutor);
// // // // //     final price = _getHourlyPrice(tutor);
// // // // //     final location = _getLocation(tutor);

// // // // //     final slots = _getSlots(tutor);

// // // // //     final isSelected =
// // // // //         tutorId != null && selectedSlots.containsKey(tutorId);

// // // // //     final selectedSlotsOfTutor =
// // // // //         isSelected ? selectedSlots[tutorId] : null;

// // // // //     final teachers = _getPreviousTeachers(tutor);
// // // // //     final languages = _getProgrammingLanguages(tutor);
// // // // //     final labCompleted = _getLabCompleted(tutor);

// // // // //     // NOTE: no "tutorId!" and no "tutorId == null" here —
// // // // //     // the analyzer promotes tutorId through the isSelected
// // // // //     // boolean, so both would be flagged. indexWhere()
// // // // //     // compares safely under every analyzer version and
// // // // //     // keeps the badge null unless the tutor is selected.
// // // // //     final selectionNumber = isSelected
// // // // //         ? selectedSlots.keys.toList().indexWhere((id) => id == tutorId) + 1
// // // // //         : null;

// // // // //     return Container(
// // // // //       margin: const EdgeInsets.only(bottom: 16),
// // // // //       padding: const EdgeInsets.all(16),
// // // // //       decoration: BoxDecoration(
// // // // //         color: Colors.white,
// // // // //         borderRadius: BorderRadius.circular(18),
// // // // //         border: Border.all(
// // // // //           color: isSelected
// // // // //               ? primaryColor
// // // // //               : Colors.grey.shade200,
// // // // //           width: isSelected ? 1.6 : 1,
// // // // //         ),
// // // // //         boxShadow: [
// // // // //           BoxShadow(
// // // // //             color: Colors.black.withOpacity(0.035),
// // // // //             blurRadius: 12,
// // // // //             offset: const Offset(0, 4),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //       child: Column(
// // // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // // //         children: [
// // // // //           // TUTOR HEADER
// // // // //           Row(
// // // // //             children: [
// // // // //               Container(
// // // // //                 height: 52,
// // // // //                 width: 52,
// // // // //                 decoration: BoxDecoration(
// // // // //                   color: Colors.teal.shade50,
// // // // //                   borderRadius: BorderRadius.circular(14),
// // // // //                 ),
// // // // //                 child: Center(
// // // // //                   child: Text(
// // // // //                     initials.isEmpty ? 'T' : initials,
// // // // //                     style: const TextStyle(
// // // // //                       fontSize: 18,
// // // // //                       fontWeight: FontWeight.bold,
// // // // //                       color: primaryColor,
// // // // //                     ),
// // // // //                   ),
// // // // //                 ),
// // // // //               ),
// // // // //               const SizedBox(width: 11),
// // // // //               Expanded(
// // // // //                 child: Column(
// // // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // // //                   children: [
// // // // //                     Text(
// // // // //                       tutorName,
// // // // //                       maxLines: 1,
// // // // //                       overflow: TextOverflow.ellipsis,
// // // // //                       style: const TextStyle(
// // // // //                         fontSize: 16,
// // // // //                         fontWeight: FontWeight.bold,
// // // // //                         color: textColor,
// // // // //                       ),
// // // // //                     ),
// // // // //                     const SizedBox(height: 5),
// // // // //                     Row(
// // // // //                       children: [
// // // // //                         const Icon(
// // // // //                           Icons.star_rounded,
// // // // //                           color: Colors.amber,
// // // // //                           size: 17,
// // // // //                         ),
// // // // //                         const SizedBox(width: 4),
// // // // //                         Text(
// // // // //                           '${rating.toStringAsFixed(1)} ($reviews reviews)',
// // // // //                           style: const TextStyle(
// // // // //                             fontSize: 11,
// // // // //                             color: Colors.black54,
// // // // //                             fontWeight: FontWeight.w600,
// // // // //                           ),
// // // // //                         ),
// // // // //                       ],
// // // // //                     ),
// // // // //                   ],
// // // // //                 ),
// // // // //               ),
// // // // //               if (selectionNumber != null)
// // // // //                 Container(
// // // // //                   padding: const EdgeInsets.symmetric(
// // // // //                     horizontal: 9,
// // // // //                     vertical: 6,
// // // // //                   ),
// // // // //                   decoration: BoxDecoration(
// // // // //                     color: primaryColor,
// // // // //                     borderRadius: BorderRadius.circular(9),
// // // // //                   ),
// // // // //                   child: Text(
// // // // //                     '#$selectionNumber',
// // // // //                     style: const TextStyle(
// // // // //                       color: Colors.white,
// // // // //                       fontSize: 12,
// // // // //                       fontWeight: FontWeight.bold,
// // // // //                     ),
// // // // //                   ),
// // // // //                 ),
// // // // //             ],
// // // // //           ),

// // // // //           if (isSelected &&
// // // // //               selectedSlotsOfTutor != null &&
// // // // //               selectedSlotsOfTutor.isNotEmpty) ...[
// // // // //             const SizedBox(height: 10),
// // // // //             _statusLabel(
// // // // //               'Selected: '
// // // // //               '${selectedSlotsOfTutor.map((slot) => '${slot['day']} ${slot['time']}').join(', ')}'
// // // // //               ' — queue position $selectionNumber',
// // // // //               Icons.check_circle,
// // // // //               Colors.green,
// // // // //             ),
// // // // //           ],

// // // // //           const SizedBox(height: 15),

// // // // //           // LOCATION
// // // // //           Row(
// // // // //             children: [
// // // // //               const Icon(
// // // // //                 Icons.location_on_outlined,
// // // // //                 size: 17,
// // // // //                 color: primaryColor,
// // // // //               ),
// // // // //               const SizedBox(width: 6),
// // // // //               Expanded(
// // // // //                 child: Text(
// // // // //                   location,
// // // // //                   maxLines: 2,
// // // // //                   overflow: TextOverflow.ellipsis,
// // // // //                   style: const TextStyle(
// // // // //                     fontSize: 12,
// // // // //                     color: Colors.black54,
// // // // //                   ),
// // // // //                 ),
// // // // //               ),
// // // // //               const Icon(
// // // // //                 Icons.near_me_outlined,
// // // // //                 size: 15,
// // // // //                 color: Colors.grey,
// // // // //               ),
// // // // //               const SizedBox(width: 4),
// // // // //               Text(
// // // // //                 '${distance.toStringAsFixed(2)} km',
// // // // //                 style: const TextStyle(
// // // // //                   fontSize: 11,
// // // // //                   color: Colors.black54,
// // // // //                 ),
// // // // //               ),
// // // // //             ],
// // // // //           ),

// // // // //           const SizedBox(height: 14),

// // // // //           _buildDetailRow(
// // // // //             Icons.school_outlined,
// // // // //             'Grade',
// // // // //             grade,
// // // // //           ),

// // // // //           _buildDetailRow(
// // // // //             Icons.account_balance_outlined,
// // // // //             'Institute',
// // // // //             institute,
// // // // //           ),

// // // // //           _buildDetailRow(
// // // // //             Icons.payments_outlined,
// // // // //             'Hourly Fee',
// // // // //             price,
// // // // //             valueColor: primaryColor,
// // // // //           ),

// // // // //           const SizedBox(height: 15),

// // // // //           // PREVIOUS TEACHERS
// // // // //           _buildSectionHeading(
// // // // //             Icons.person_search_outlined,
// // // // //             'Previously Studied Under',
// // // // //           ),

// // // // //           const SizedBox(height: 9),

// // // // //           if (teachers.isEmpty)
// // // // //             _emptyDetail(
// // // // //               'No previous teacher information provided.',
// // // // //             )
// // // // //           else
// // // // //             ...teachers.map((teacher) {
// // // // //               if (teacher is! Map) {
// // // // //                 return const SizedBox.shrink();
// // // // //               }

// // // // //               final name = _displayValue(
// // // // //                 teacher['teacher_name'],
// // // // //                 'Unknown Teacher',
// // // // //               );

// // // // //               final teacherInstitute = _displayValue(
// // // // //                 teacher['institute'],
// // // // //               );

// // // // //               final year = _displayValue(
// // // // //                 teacher['study_year'],
// // // // //               );

// // // // //               final description = _displayValue(
// // // // //                 teacher['description'],
// // // // //                 '',
// // // // //               );

// // // // //               return Container(
// // // // //                 width: double.infinity,
// // // // //                 margin: const EdgeInsets.only(bottom: 7),
// // // // //                 padding: const EdgeInsets.all(11),
// // // // //                 decoration: BoxDecoration(
// // // // //                   color: Colors.grey.shade50,
// // // // //                   borderRadius: BorderRadius.circular(10),
// // // // //                 ),
// // // // //                 child: Column(
// // // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // // //                   children: [
// // // // //                     Text(
// // // // //                       name,
// // // // //                       style: const TextStyle(
// // // // //                         fontSize: 13,
// // // // //                         fontWeight: FontWeight.bold,
// // // // //                       ),
// // // // //                     ),
// // // // //                     const SizedBox(height: 4),
// // // // //                     Text(
// // // // //                       'Institute: $teacherInstitute',
// // // // //                       style: const TextStyle(
// // // // //                         fontSize: 11,
// // // // //                         color: Colors.black54,
// // // // //                       ),
// // // // //                     ),
// // // // //                     if (year != 'Not provided')
// // // // //                       Text(
// // // // //                         'Study year: $year',
// // // // //                         style: const TextStyle(
// // // // //                           fontSize: 11,
// // // // //                           color: Colors.black54,
// // // // //                         ),
// // // // //                       ),
// // // // //                     if (description.isNotEmpty)
// // // // //                       Text(
// // // // //                         'Details: $description',
// // // // //                         style: const TextStyle(
// // // // //                           fontSize: 11,
// // // // //                           color: Colors.black54,
// // // // //                         ),
// // // // //                       ),
// // // // //                   ],
// // // // //                 ),
// // // // //               );
// // // // //             }),

// // // // //           const SizedBox(height: 12),

// // // // //           // LAB STATUS
// // // // //           _buildSectionHeading(
// // // // //             Icons.science_outlined,
// // // // //             'Course Lab',
// // // // //           ),

// // // // //           const SizedBox(height: 8),

// // // // //           _statusLabel(
// // // // //             labCompleted
// // // // //                 ? 'Lab Completed'
// // // // //                 : 'Lab Not Completed / Not Confirmed',
// // // // //             labCompleted
// // // // //                 ? Icons.check_circle
// // // // //                 : Icons.info_outline,
// // // // //             labCompleted ? Colors.green : Colors.orange,
// // // // //           ),

// // // // //           const SizedBox(height: 15),

// // // // //           // PROGRAMMING LANGUAGES
// // // // //           _buildSectionHeading(
// // // // //             Icons.code,
// // // // //             'Programming Languages',
// // // // //           ),

// // // // //           const SizedBox(height: 8),

// // // // //           if (languages.isEmpty)
// // // // //             _emptyDetail(
// // // // //               'No programming languages provided for this course.',
// // // // //             )
// // // // //           else
// // // // //             Wrap(
// // // // //               spacing: 7,
// // // // //               runSpacing: 7,
// // // // //               children: languages.map((language) {
// // // // //                 final name = language is Map
// // // // //                     ? _displayValue(
// // // // //                         language['language_name'],
// // // // //                         'Unknown',
// // // // //                       )
// // // // //                     : language.toString();

// // // // //                 return Container(
// // // // //                   padding: const EdgeInsets.symmetric(
// // // // //                     horizontal: 11,
// // // // //                     vertical: 7,
// // // // //                   ),
// // // // //                   decoration: BoxDecoration(
// // // // //                     color: Colors.deepPurple.shade50,
// // // // //                     borderRadius: BorderRadius.circular(20),
// // // // //                   ),
// // // // //                   child: Text(
// // // // //                     name,
// // // // //                     style: TextStyle(
// // // // //                       color: Colors.deepPurple.shade700,
// // // // //                       fontSize: 12,
// // // // //                       fontWeight: FontWeight.w600,
// // // // //                     ),
// // // // //                   ),
// // // // //                 );
// // // // //               }).toList(),
// // // // //             ),

// // // // //           const SizedBox(height: 17),

// // // // //           // AVAILABLE SLOTS
// // // // //           _buildSectionHeading(
// // // // //             Icons.schedule,
// // // // //             'Available Time Slots',
// // // // //           ),

// // // // //           const SizedBox(height: 10),

// // // // //           if (slots.isEmpty)
// // // // //             _emptyDetail('No available time slots.')
// // // // //           else
// // // // //             ...slots.map((slot) {
// // // // //               return _buildAvailableSlot(
// // // // //                 tutorId: tutorId,
// // // // //                 day: slot['day'].toString(),
// // // // //                 time: slot['time'].toString(),
// // // // //               );
// // // // //             }),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // SECTION HEADING
// // // // //   // ============================================================

// // // // //   Widget _buildSectionHeading(
// // // // //     IconData icon,
// // // // //     String title,
// // // // //   ) {
// // // // //     return Row(
// // // // //       children: [
// // // // //         Icon(
// // // // //           icon,
// // // // //           color: primaryColor,
// // // // //           size: 18,
// // // // //         ),
// // // // //         const SizedBox(width: 7),
// // // // //         Text(
// // // // //           title,
// // // // //           style: const TextStyle(
// // // // //             fontWeight: FontWeight.bold,
// // // // //             fontSize: 13,
// // // // //             color: textColor,
// // // // //           ),
// // // // //         ),
// // // // //       ],
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // DETAIL ROW
// // // // //   // ============================================================

// // // // //   Widget _buildDetailRow(
// // // // //     IconData icon,
// // // // //     String title,
// // // // //     String value, {
// // // // //     Color? valueColor,
// // // // //   }) {
// // // // //     return Container(
// // // // //       margin: const EdgeInsets.only(bottom: 7),
// // // // //       padding: const EdgeInsets.symmetric(
// // // // //         horizontal: 11,
// // // // //         vertical: 10,
// // // // //       ),
// // // // //       decoration: BoxDecoration(
// // // // //         color: Colors.grey.shade50,
// // // // //         borderRadius: BorderRadius.circular(10),
// // // // //       ),
// // // // //       child: Row(
// // // // //         children: [
// // // // //           Icon(
// // // // //             icon,
// // // // //             size: 18,
// // // // //             color: primaryColor,
// // // // //           ),
// // // // //           const SizedBox(width: 9),
// // // // //           SizedBox(
// // // // //             width: 75,
// // // // //             child: Text(
// // // // //               title,
// // // // //               style: const TextStyle(
// // // // //                 fontSize: 12,
// // // // //                 color: Colors.black54,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //           const SizedBox(width: 6),
// // // // //           Expanded(
// // // // //             child: Text(
// // // // //               value,
// // // // //               textAlign: TextAlign.end,
// // // // //               style: TextStyle(
// // // // //                 fontSize: 12,
// // // // //                 fontWeight: FontWeight.bold,
// // // // //                 color: valueColor ?? textColor,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // STATUS LABEL
// // // // //   // ============================================================

// // // // //   Widget _statusLabel(
// // // // //     String title,
// // // // //     IconData icon,
// // // // //     Color color,
// // // // //   ) {
// // // // //     return Container(
// // // // //       padding: const EdgeInsets.symmetric(
// // // // //         horizontal: 10,
// // // // //         vertical: 7,
// // // // //       ),
// // // // //       decoration: BoxDecoration(
// // // // //         color: color.withOpacity(0.09),
// // // // //         borderRadius: BorderRadius.circular(8),
// // // // //       ),
// // // // //       child: Row(
// // // // //         mainAxisSize: MainAxisSize.min,
// // // // //         children: [
// // // // //           Icon(icon, size: 15, color: color),
// // // // //           const SizedBox(width: 6),
// // // // //           Flexible(
// // // // //             child: Text(
// // // // //               title,
// // // // //               style: TextStyle(
// // // // //                 fontSize: 11,
// // // // //                 color: color,
// // // // //                 fontWeight: FontWeight.w600,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // EMPTY DETAIL
// // // // //   // ============================================================

// // // // //   Widget _emptyDetail(String message) {
// // // // //     return Container(
// // // // //       width: double.infinity,
// // // // //       padding: const EdgeInsets.all(10),
// // // // //       decoration: BoxDecoration(
// // // // //         color: Colors.grey.shade50,
// // // // //         borderRadius: BorderRadius.circular(9),
// // // // //       ),
// // // // //       child: Text(
// // // // //         message,
// // // // //         style: const TextStyle(
// // // // //           fontSize: 11,
// // // // //           color: Colors.grey,
// // // // //         ),
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // AVAILABLE SLOT (PER TUTOR)
// // // // //   // ============================================================

// // // // //   Widget _buildAvailableSlot({
// // // // //     required int? tutorId,
// // // // //     required String day,
// // // // //     required String time,
// // // // //   }) {
// // // // //     final isSelected = tutorId != null &&
// // // // //         _isSlotSelected(tutorId, day, time);

// // // // //     return Container(
// // // // //       margin: const EdgeInsets.only(bottom: 8),
// // // // //       padding: const EdgeInsets.symmetric(
// // // // //         horizontal: 10,
// // // // //         vertical: 9,
// // // // //       ),
// // // // //       decoration: BoxDecoration(
// // // // //         color: isSelected
// // // // //             ? Colors.teal.shade50
// // // // //             : Colors.grey.shade50,
// // // // //         borderRadius: BorderRadius.circular(11),
// // // // //         border: Border.all(
// // // // //           color: isSelected
// // // // //               ? primaryColor
// // // // //               : Colors.grey.shade200,
// // // // //         ),
// // // // //       ),
// // // // //       child: Row(
// // // // //         children: [
// // // // //           const Icon(
// // // // //             Icons.calendar_today_outlined,
// // // // //             size: 15,
// // // // //             color: primaryColor,
// // // // //           ),
// // // // //           const SizedBox(width: 7),
// // // // //           Expanded(
// // // // //             flex: 3,
// // // // //             child: Text(
// // // // //               day,
// // // // //               style: const TextStyle(
// // // // //                 fontSize: 12,
// // // // //                 fontWeight: FontWeight.w600,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //           const Icon(
// // // // //             Icons.access_time,
// // // // //             size: 15,
// // // // //             color: primaryColor,
// // // // //           ),
// // // // //           const SizedBox(width: 6),
// // // // //           Expanded(
// // // // //             flex: 4,
// // // // //             child: Text(
// // // // //               time,
// // // // //               style: const TextStyle(
// // // // //                 fontSize: 11,
// // // // //                 fontWeight: FontWeight.w600,
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //           const SizedBox(width: 5),
// // // // //           SizedBox(
// // // // //             height: 34,
// // // // //             child: ElevatedButton(
// // // // //               onPressed: tutorId == null
// // // // //                   ? null
// // // // //                   : () => _toggleSlot(tutorId, day, time),
// // // // //               style: ElevatedButton.styleFrom(
// // // // //                 backgroundColor: isSelected
// // // // //                     ? darkPrimaryColor
// // // // //                     : primaryColor,
// // // // //                 foregroundColor: Colors.white,
// // // // //                 elevation: 0,
// // // // //                 padding: const EdgeInsets.symmetric(
// // // // //                   horizontal: 11,
// // // // //                 ),
// // // // //                 shape: RoundedRectangleBorder(
// // // // //                   borderRadius: BorderRadius.circular(8),
// // // // //                 ),
// // // // //               ),
// // // // //               child: Text(
// // // // //                 isSelected ? 'Selected' : 'Select',
// // // // //                 style: const TextStyle(fontSize: 10),
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }
// // // // // }
































// // // // // // import 'dart:convert';
// // // // // // import 'package:flutter/material.dart';
// // // // // // import 'package:house_of_tutor/services/api_client.dart';
// // // // // // import 'package:house_of_tutor/services/auth_store.dart';

// // // // // // class StudentFindTutor extends StatefulWidget {
// // // // // //   final int courseId;
// // // // // //   final String courseName;
// // // // // //   final double? userLat;
// // // // // //   final double? userLng;

// // // // // //   const StudentFindTutor({
// // // // // //     super.key,
// // // // // //     required this.courseId,
// // // // // //     required this.courseName,
// // // // // //     this.userLat,
// // // // // //     this.userLng,
// // // // // //   });

// // // // // //   @override
// // // // // //   State<StudentFindTutor> createState() => _StudentFindTutorState();
// // // // // // }

// // // // // // class _StudentFindTutorState extends State<StudentFindTutor> {
// // // // // //   // ============================================================
// // // // // //   // COLORS
// // // // // //   // ============================================================

// // // // // //   static const Color primaryColor = Color(0xFF1E8E7E);
// // // // // //   static const Color darkPrimaryColor = Color(0xFF176B60);
// // // // // //   static const Color backgroundColor = Color(0xFFF4F6F8);
// // // // // //   static const Color textColor = Color(0xFF263238);

// // // // // //   // ============================================================
// // // // // //   // STATE
// // // // // //   // ============================================================

// // // // // //   bool isLoading = true;
// // // // // //   bool isSubmitting = false;

// // // // // //   List<dynamic> tutorsList = [];
// // // // // //   List<dynamic> filteredTutors = [];

// // // // // //   String errorMessage = '';
// // // // // //   String sortBy = 'feedback';

// // // // // //   final TextEditingController searchController =
// // // // // //       TextEditingController();

// // // // // //   final TextEditingController learningDurationController =
// // // // // //       TextEditingController();

// // // // // //   // Each tutor has its OWN selected weekly slots.
// // // // // //   // Key = tutorId, Value = list of {'day': ..., 'time': ...}
// // // // // //   // The enrolled course plan decides how many slots per week
// // // // // //   // each tutor needs (Normal = 1, Fast Track 8w/2 = 2, Fast
// // // // // //   // Track 4w/4 = 4). The backend rejects the request when a
// // // // // //   // tutor does not have exactly that many slots.
// // // // // //   // Map literal is a LinkedHashMap, so selection order
// // // // // //   // (queue order) is preserved.
// // // // // //   final Map<int, List<Map<String, String>>> selectedSlots =
// // // // // //       <int, List<Map<String, String>>>{};

// // // // // //   // Filled from the search response wrapper (plan_type /
// // // // // //   // required_slots_per_week) so the dialog and the pre-submit
// // // // // //   // check can enforce the enrolled plan. The backend takes
// // // // // //   // the plan from the student's enrollment, NOT from the
// // // // // //   // request body, so there is no plan selector anymore.
// // // // // //   String enrolledPlanType = '';
// // // // // //   int requiredSlotsPerWeek = 0;

// // // // // //   String learningMode = 'FullTime';
// // // // // //   String learningDurationUnit = 'Days';

// // // // // //   DateTime startDate = DateTime.now();

// // // // // //   @override
// // // // // //   void initState() {
// // // // // //     super.initState();
// // // // // //     searchController.addListener(_filterTutors);
// // // // // //     fetchTutors();
// // // // // //   }

// // // // // //   @override
// // // // // //   void dispose() {
// // // // // //     searchController.dispose();
// // // // // //     learningDurationController.dispose();
// // // // // //     super.dispose();
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // LOCATION
// // // // // //   // ============================================================

// // // // // //   bool _isValidLatitude(double value) =>
// // // // // //       value >= -90 && value <= 90;

// // // // // //   bool _isValidLongitude(double value) =>
// // // // // //       value >= -180 && value <= 180;

// // // // // //   Future<Map<String, double>?> _getUserLocation() async {
// // // // // //     if (widget.userLat != null &&
// // // // // //         widget.userLng != null &&
// // // // // //         _isValidLatitude(widget.userLat!) &&
// // // // // //         _isValidLongitude(widget.userLng!)) {
// // // // // //       return {
// // // // // //         'latitude': widget.userLat!,
// // // // // //         'longitude': widget.userLng!,
// // // // // //       };
// // // // // //     }

// // // // // //     await AuthStore.instance.hydrate();

// // // // // //     final lat = AuthStore.instance.lastLat;
// // // // // //     final lng = AuthStore.instance.lastLng;

// // // // // //     if (lat == null || lng == null) return null;

// // // // // //     if (!_isValidLatitude(lat) || !_isValidLongitude(lng)) {
// // // // // //       return null;
// // // // // //     }

// // // // // //     return {
// // // // // //       'latitude': lat,
// // // // // //       'longitude': lng,
// // // // // //     };
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // GENERAL HELPERS
// // // // // //   // ============================================================

// // // // // //   String _displayValue(
// // // // // //     dynamic value, [
// // // // // //     String fallback = 'Not provided',
// // // // // //   ]) {
// // // // // //     if (value == null) return fallback;

// // // // // //     final result = value.toString().trim();

// // // // // //     if (result.isEmpty || result.toLowerCase() == 'null') {
// // // // // //       return fallback;
// // // // // //     }

// // // // // //     return result;
// // // // // //   }

// // // // // //   dynamic _firstValue(Map item, List<String> keys) {
// // // // // //     for (final key in keys) {
// // // // // //       final value = item[key];

// // // // // //       if (value != null &&
// // // // // //           value.toString().trim().isNotEmpty) {
// // // // // //         return value;
// // // // // //       }
// // // // // //     }

// // // // // //     return null;
// // // // // //   }

// // // // // //   double _toDouble(dynamic value) {
// // // // // //     if (value is num) return value.toDouble();
// // // // // //     return double.tryParse(value?.toString().trim() ?? '') ?? 0;
// // // // // //   }

// // // // // //   int _toInt(dynamic value) {
// // // // // //     if (value is num) return value.toInt();
// // // // // //     return int.tryParse(value?.toString().trim() ?? '') ?? 0;
// // // // // //   }

// // // // // //   int? _toIntNullable(dynamic value) {
// // // // // //     if (value is num) return value.toInt();
// // // // // //     return int.tryParse(value?.toString().trim() ?? '');
// // // // // //   }

// // // // // //   bool _toBool(dynamic value) {
// // // // // //     if (value == true) return true;
// // // // // //     if (value == false || value == null) return false;

// // // // // //     return value.toString().toLowerCase() == 'true' ||
// // // // // //         value.toString() == '1';
// // // // // //   }

// // // // // //   String _formatDate(DateTime date) {
// // // // // //     final year = date.year.toString().padLeft(4, '0');
// // // // // //     final month = date.month.toString().padLeft(2, '0');
// // // // // //     final day = date.day.toString().padLeft(2, '0');

// // // // // //     return '$year-$month-$day';
// // // // // //   }

// // // // // //   String _formatDisplayDate(DateTime date) {
// // // // // //     return '${date.day.toString().padLeft(2, '0')}/'
// // // // // //         '${date.month.toString().padLeft(2, '0')}/'
// // // // // //         '${date.year}';
// // // // // //   }

// // // // // //   String _extractErrorMessage(dynamic data, String fallback) {
// // // // // //     if (data is Map) {
// // // // // //       final message = data['message'] ?? data['error'];

// // // // // //       if (message != null &&
// // // // // //           message.toString().trim().isNotEmpty) {
// // // // // //         return message.toString();
// // // // // //       }
// // // // // //     }

// // // // // //     return fallback;
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // TUTOR INFORMATION
// // // // // //   // ============================================================

// // // // // //   int? _getTutorId(dynamic tutor) {
// // // // // //     if (tutor is! Map) return null;

// // // // // //     return _toIntNullable(
// // // // // //       _firstValue(tutor, [
// // // // // //         'tutor_id',
// // // // // //         'tutorId',
// // // // // //         'id',
// // // // // //       ]),
// // // // // //     );
// // // // // //   }

// // // // // //   String _getTutorName(dynamic tutor) {
// // // // // //     if (tutor is! Map) return 'Tutor';

// // // // // //     return _displayValue(
// // // // // //       _firstValue(tutor, [
// // // // // //         'tutor_name',
// // // // // //         'tutorName',
// // // // // //         'name',
// // // // // //         'full_name',
// // // // // //         'fullName',
// // // // // //       ]),
// // // // // //       'Tutor',
// // // // // //     );
// // // // // //   }

// // // // // //   String _getTutorNameById(int tutorId) {
// // // // // //     for (final tutor in tutorsList) {
// // // // // //       if (_getTutorId(tutor) == tutorId) {
// // // // // //         return _getTutorName(tutor);
// // // // // //       }
// // // // // //     }
// // // // // //     return 'Tutor #$tutorId';
// // // // // //   }

// // // // // //   String _getInstitute(dynamic tutor) {
// // // // // //     if (tutor is! Map) return 'Not provided';

// // // // // //     return _displayValue(
// // // // // //       _firstValue(tutor, ['institute', 'Institute']),
// // // // // //     );
// // // // // //   }

// // // // // //   String _getGrade(dynamic tutor) {
// // // // // //     if (tutor is! Map) return 'Not provided';

// // // // // //     return _displayValue(
// // // // // //       _firstValue(tutor, ['grade', 'Grade']),
// // // // // //     );
// // // // // //   }

// // // // // //   String _getHourlyPrice(dynamic tutor) {
// // // // // //     if (tutor is! Map) return 'Not provided';

// // // // // //     final value = _firstValue(tutor, [
// // // // // //       'hourly_rate',
// // // // // //       'hourlyRate',
// // // // // //     ]);

// // // // // //     if (value == null) return 'Not provided';

// // // // // //     final amount = double.tryParse(value.toString());

// // // // // //     if (amount == null) return 'Not provided';

// // // // // //     final formatted = amount == amount.roundToDouble()
// // // // // //         ? amount.toStringAsFixed(0)
// // // // // //         : amount.toStringAsFixed(2);

// // // // // //     return 'Rs. $formatted / hour';
// // // // // //   }

// // // // // //   double _getRating(dynamic tutor) {
// // // // // //     if (tutor is! Map) return 0;

// // // // // //     return _toDouble(
// // // // // //       _firstValue(tutor, [
// // // // // //         'average_rating',
// // // // // //         'averageRating',
// // // // // //       ]),
// // // // // //     );
// // // // // //   }

// // // // // //   int _getReviewCount(dynamic tutor) {
// // // // // //     if (tutor is! Map) return 0;

// // // // // //     return _toInt(
// // // // // //       _firstValue(tutor, [
// // // // // //         'total_reviews',
// // // // // //         'totalReviews',
// // // // // //       ]),
// // // // // //     );
// // // // // //   }

// // // // // //   String _getLocation(dynamic tutor) {
// // // // // //     if (tutor is! Map) return 'Location unavailable';

// // // // // //     return _displayValue(
// // // // // //       _firstValue(tutor, ['location', 'address']),
// // // // // //       'Location unavailable',
// // // // // //     );
// // // // // //   }

// // // // // //   double _getDistance(dynamic tutor) {
// // // // // //     if (tutor is! Map) return 0;
// // // // // //     return _toDouble(tutor['distance']);
// // // // // //   }

// // // // // //   List<dynamic> _getPreviousTeachers(dynamic tutor) {
// // // // // //     if (tutor is! Map) return [];

// // // // // //     final data = tutor['previous_teachers'];
// // // // // //     return data is List ? data : [];
// // // // // //   }

// // // // // //   List<dynamic> _getProgrammingLanguages(dynamic tutor) {
// // // // // //     if (tutor is! Map) return [];

// // // // // //     final data = tutor['programming_languages'];
// // // // // //     return data is List ? data : [];
// // // // // //   }

// // // // // //   bool _getLabCompleted(dynamic tutor) {
// // // // // //     if (tutor is! Map) return false;
// // // // // //     return _toBool(tutor['lab_completed']);
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // AVAILABLE SLOTS
// // // // // //   // ============================================================

// // // // // //   List<dynamic> _getSlots(dynamic tutor) {
// // // // // //     if (tutor is! Map) return [];

// // // // // //     final rawSlots = tutor['common_slots'];

// // // // // //     if (rawSlots is! List) return [];

// // // // // //     return rawSlots.where((slot) {
// // // // // //       if (slot is! Map) return false;

// // // // // //       final day = slot['day']?.toString().trim() ?? '';
// // // // // //       final time = slot['time']?.toString().trim() ?? '';

// // // // // //       // If the backend supplies is_available, respect its value.
// // // // // //       // If the property is absent, the slot is treated as available.
// // // // // //       final availability = slot['is_available'];

// // // // // //       final available =
// // // // // //           availability == null || _toBool(availability);

// // // // // //       return available && day.isNotEmpty && time.isNotEmpty;
// // // // // //     }).toList();
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // FETCH VISITING TUTORS
// // // // // //   // ============================================================

// // // // // //   Future<void> fetchTutors() async {
// // // // // //     if (!mounted) return;

// // // // // //     setState(() {
// // // // // //       isLoading = true;
// // // // // //       errorMessage = '';
// // // // // //     });

// // // // // //     try {
// // // // // //       final location = await _getUserLocation();

// // // // // //       if (location == null) {
// // // // // //         throw Exception(
// // // // // //           'Your location is not available. Please update your location and try again.',
// // // // // //         );
// // // // // //       }

// // // // // //       final userLat = location['latitude']!;
// // // // // //       final userLng = location['longitude']!;

// // // // // //       final endpoint =
// // // // // //           '/api/Student/search-by-time-location-visiting-tutor'
// // // // // //           '?userLat=$userLat'
// // // // // //           '&userLng=$userLng'
// // // // // //           '&courseId=${widget.courseId}'
// // // // // //           '&sortBy=$sortBy';

// // // // // //       debugPrint('VISITING TUTOR SEARCH: $endpoint');

// // // // // //       final response = await ApiClient.get(endpoint);

// // // // // //       debugPrint('Search Status: ${response.statusCode}');
// // // // // //       debugPrint('Search Response: ${response.body}');

// // // // // //       final data = await ApiClient.decodeJson(response);

// // // // // //       if (!mounted) return;

// // // // // //       if (response.statusCode >= 200 &&
// // // // // //           response.statusCode < 300) {
// // // // // //         List<dynamic> tutors = [];

// // // // // //         if (data is Map && data['tutors'] is List) {
// // // // // //           tutors = data['tutors'];
// // // // // //         } else if (data is List) {
// // // // // //           tutors = data;
// // // // // //         }

// // // // // //         if (data is Map) {
// // // // // //           enrolledPlanType =
// // // // // //               data['plan_type']?.toString() ?? '';

// // // // // //           final dynamic required =
// // // // // //               data['required_slots_per_week'];

// // // // // //           requiredSlotsPerWeek =
// // // // // //               required is num ? required.toInt() : 0;
// // // // // //         }

// // // // // //         setState(() {
// // // // // //           tutorsList = tutors;
// // // // // //           filteredTutors = List.from(tutors);
// // // // // //           errorMessage = '';
// // // // // //           isLoading = false;
// // // // // //         });

// // // // // //         _filterTutors();
// // // // // //       } else {
// // // // // //         setState(() {
// // // // // //           tutorsList = [];
// // // // // //           filteredTutors = [];
// // // // // //           errorMessage = _extractErrorMessage(
// // // // // //             data,
// // // // // //             'No tutors available.',
// // // // // //           );
// // // // // //           isLoading = false;
// // // // // //         });
// // // // // //       }
// // // // // //     } catch (e) {
// // // // // //       debugPrint('StudentFindTutor Error: $e');

// // // // // //       if (!mounted) return;

// // // // // //       setState(() {
// // // // // //         isLoading = false;
// // // // // //         tutorsList = [];
// // // // // //         filteredTutors = [];
// // // // // //         errorMessage = e.toString().replaceFirst(
// // // // // //               'Exception: ',
// // // // // //               '',
// // // // // //             );
// // // // // //       });
// // // // // //     }
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // SEARCH AND SORT
// // // // // //   // ============================================================

// // // // // //   void _filterTutors() {
// // // // // //     if (!mounted) return;

// // // // // //     final query = searchController.text.trim().toLowerCase();

// // // // // //     final results = tutorsList.where((tutor) {
// // // // // //       final name = _getTutorName(tutor).toLowerCase();
// // // // // //       final institute = _getInstitute(tutor).toLowerCase();

// // // // // //       return name.contains(query) ||
// // // // // //           institute.contains(query);
// // // // // //     }).toList();

// // // // // //     setState(() {
// // // // // //       filteredTutors = results;
// // // // // //     });
// // // // // //   }

// // // // // //   void _changeSort(String? value) {
// // // // // //     if (value == null || value == sortBy) return;

// // // // // //     // Selections are kept because they are stored by tutor ID.
// // // // // //     setState(() {
// // // // // //       sortBy = value;
// // // // // //     });

// // // // // //     fetchTutors();
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // SLOT / TUTOR SELECTION (PER TUTOR)
// // // // // //   // ============================================================

// // // // // //   bool _isSlotSelected(int tutorId, String day, String time) {
// // // // // //     final slots = selectedSlots[tutorId];

// // // // // //     if (slots == null) return false;

// // // // // //     return slots.any(
// // // // // //       (slot) =>
// // // // // //           slot['day']!.trim().toLowerCase() ==
// // // // // //               day.trim().toLowerCase() &&
// // // // // //           slot['time']!.trim().toLowerCase() ==
// // // // // //               time.trim().toLowerCase(),
// // // // // //     );
// // // // // //   }

// // // // // //   // Tap a slot -> the slot is added to this tutor's weekly
// // // // // //   // slots (a tutor may get 1, 2 or 4 slots depending on the
// // // // // //   // enrolled plan). Tap the same slot again -> only that
// // // // // //   // slot is removed; when the last slot goes, the tutor is
// // // // // //   // removed too.
// // // // // //   void _toggleSlot(int tutorId, String day, String time) {
// // // // // //     setState(() {
// // // // // //       final slots = selectedSlots.putIfAbsent(
// // // // // //         tutorId,
// // // // // //         () => <Map<String, String>>[],
// // // // // //       );

// // // // // //       final int existing = slots.indexWhere(
// // // // // //         (slot) =>
// // // // // //             slot['day']!.trim().toLowerCase() ==
// // // // // //                 day.trim().toLowerCase() &&
// // // // // //             slot['time']!.trim().toLowerCase() ==
// // // // // //                 time.trim().toLowerCase(),
// // // // // //       );

// // // // // //       if (existing >= 0) {
// // // // // //         slots.removeAt(existing);

// // // // // //         if (slots.isEmpty) {
// // // // // //           selectedSlots.remove(tutorId);
// // // // // //         }
// // // // // //       } else {
// // // // // //         slots.add({'day': day.trim(), 'time': time.trim()});
// // // // // //       }
// // // // // //     });
// // // // // //   }

// // // // // //   void _removeTutor(int tutorId) {
// // // // // //     setState(() {
// // // // // //       selectedSlots.remove(tutorId);
// // // // // //     });
// // // // // //   }

// // // // // //   void _clearSelection() {
// // // // // //     setState(() {
// // // // // //       selectedSlots.clear();
// // // // // //     });
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // CREATE REQUEST
// // // // // //   // Backend: POST /api/Student/create-request
// // // // // //   // ============================================================

// // // // // //   Future<void> bookClassRequest() async {
// // // // // //     if (selectedSlots.isEmpty) {
// // // // // //       _showError(
// // // // // //         'Please select at least one tutor with a time slot.',
// // // // // //       );
// // // // // //       return;
// // // // // //     }

// // // // // //     final now = DateTime.now();

// // // // // //     final today = DateTime(now.year, now.month, now.day);

// // // // // //     final selectedDate = DateTime(
// // // // // //       startDate.year,
// // // // // //       startDate.month,
// // // // // //       startDate.day,
// // // // // //     );

// // // // // //     if (selectedDate.isBefore(today)) {
// // // // // //       _showError('Start date cannot be in the past.');
// // // // // //       return;
// // // // // //     }

// // // // // //     // ----------------------------------------------------------
// // // // // //     // LEARNING DURATION
// // // // // //     // ----------------------------------------------------------

// // // // // //     int? learningDuration;

// // // // // //     if (learningMode == 'SpecificTime') {
// // // // // //       learningDuration = int.tryParse(
// // // // // //         learningDurationController.text.trim(),
// // // // // //       );

// // // // // //       if (learningDuration == null || learningDuration <= 0) {
// // // // // //         _showError('Enter a valid learning duration.');
// // // // // //         return;
// // // // // //       }

// // // // // //       if (!['Days', 'Weeks', 'Months']
// // // // // //           .contains(learningDurationUnit)) {
// // // // // //         _showError('Please select a valid duration unit.');
// // // // // //         return;
// // // // // //       }
// // // // // //     }

// // // // // //     // ----------------------------------------------------------
// // // // // //     // ACCELERATED PLAN
// // // // // //     // ----------------------------------------------------------

// // // // // //     // The enrolled plan (not the request body) decides how
// // // // // //     // many slots each tutor must have. The backend rejects
// // // // // //     // the whole request when the count does not match, so
// // // // // //     // check it here first and show a clear message.
// // // // // //     if (requiredSlotsPerWeek > 0) {
// // // // // //       for (final entry in selectedSlots.entries) {
// // // // // //         if (entry.value.length != requiredSlotsPerWeek) {
// // // // // //           _showError(
// // // // // //             '${_getTutorNameById(entry.key)}: your course plan '
// // // // // //             'needs exactly $requiredSlotsPerWeek slot(s) per week '
// // // // // //             'for every tutor, but this tutor has '
// // // // // //             '${entry.value.length} selected.',
// // // // // //           );
// // // // // //           return;
// // // // // //         }
// // // // // //       }
// // // // // //     }

// // // // // //     if (!mounted) return;

// // // // // //     setState(() {
// // // // // //       isSubmitting = true;
// // // // // //     });

// // // // // //     try {
// // // // // //       // --------------------------------------------------------
// // // // // //       // TUTOR REQUESTS (each tutor has its own weekly slots)
// // // // // //       // Order = queue order (first selected = first in queue)
// // // // // //       // "slots" holds ALL weekly slots for that tutor; the
// // // // // //       // backend requires exactly required_slots_per_week of
// // // // // //       // them (Normal = 1, Fast Track = 2 or 4).
// // // // // //       // --------------------------------------------------------

// // // // // //       final tutorRequests = selectedSlots.entries
// // // // // //           .map((entry) => {
// // // // // //                 'tutor_id': entry.key,

// // // // // //                 // Primary slot = first selected slot.
// // // // // //                 // CreateTutorRequestDto.day/time are NON-NULLABLE
// // // // // //                 // strings and the project has nullable reference
// // // // // //                 // types enabled, so model binding treats them as
// // // // // //                 // implicitly required — they must always be sent
// // // // // //                 // (same shape as the group's React reference app).
// // // // // //                 'day': entry.value.first['day'],
// // // // // //                 'time': entry.value.first['time'],

// // // // // //                 // ALL weekly slots selected for this tutor
// // // // // //                 // (exactly required_slots_per_week of them).
// // // // // //                 'slots': entry.value
// // // // // //                     .map(
// // // // // //                       (slot) => {
// // // // // //                         'day': slot['day'],
// // // // // //                         'time': slot['time'],
// // // // // //                       },
// // // // // //                     )
// // // // // //                     .toList(),
// // // // // //               })
// // // // // //           .toList();

// // // // // //       // --------------------------------------------------------
// // // // // //       // BACKEND REQUEST BODY — identical to the group's React
// // // // // //       // reference implementation (StudentFindTutor.js):
// // // // // //       // course_id, tutor_requests[{tutor_id, day, time, slots}],
// // // // // //       // learning_mode, learning_duration, learning_duration_unit.
// // // // // //       // plan_type / requested_duration_weeks /
// // // // // //       // requested_classes_per_week are NOT sent: the backend
// // // // // //       // reads the plan from the student's enrollment.
// // // // // //       // --------------------------------------------------------

// // // // // //       final requestBody = <String, dynamic>{
// // // // // //         'course_id': widget.courseId,

// // // // // //         'tutor_requests': tutorRequests,

// // // // // //         'learning_mode': learningMode,

// // // // // //         // Always sent (null for FullTime), exactly like the
// // // // // //         // React reference — the backend only reads them for
// // // // // //         // SpecificTime.
// // // // // //         'learning_duration':
// // // // // //             learningMode == 'SpecificTime' ? learningDuration : null,
// // // // // //         'learning_duration_unit':
// // // // // //             learningMode == 'SpecificTime' ? learningDurationUnit : null,

// // // // // //         // Optional field. The React reference omits it (the
// // // // // //         // backend then defaults to today); this screen keeps its
// // // // // //         // Course Start Date picker, so the chosen date is sent.
// // // // // //         'start_date': _formatDate(startDate),
// // // // // //       };

// // // // // //       debugPrint('====================================');
// // // // // //       debugPrint('CREATE TUTOR REQUEST');
// // // // // //       debugPrint('Request Body: ${jsonEncode(requestBody)}');
// // // // // //       debugPrint('====================================');

// // // // // //       final response = await ApiClient.post(
// // // // // //         '/api/Student/create-request',
// // // // // //         requestBody,
// // // // // //       );

// // // // // //       debugPrint('Create Status: ${response.statusCode}');
// // // // // //       debugPrint('Create Response: ${response.body}');

// // // // // //       final data = await ApiClient.decodeJson(response);

// // // // // //       if (!mounted) return;

// // // // // //       if (response.statusCode >= 200 &&
// // // // // //           response.statusCode < 300) {
// // // // // //         setState(() {
// // // // // //           isSubmitting = false;
// // // // // //           selectedSlots.clear();

// // // // // //           learningDurationController.clear();
// // // // // //         });

// // // // // //         _showSuccessDialog(
// // // // // //           _extractErrorMessage(
// // // // // //             data,
// // // // // //             'Tutor request created successfully.',
// // // // // //           ),
// // // // // //           data,
// // // // // //         );
// // // // // //       } else {
// // // // // //         setState(() {
// // // // // //           isSubmitting = false;
// // // // // //         });

// // // // // //         _showError(
// // // // // //           _extractErrorMessage(
// // // // // //             data,
// // // // // //             'Failed to create tutor request.',
// // // // // //           ),
// // // // // //         );
// // // // // //       }
// // // // // //     } catch (e) {
// // // // // //       if (!mounted) return;

// // // // // //       setState(() {
// // // // // //         isSubmitting = false;
// // // // // //       });

// // // // // //       _showError(
// // // // // //         'Error creating request: ${e.toString().replaceFirst('Exception: ', '')}',
// // // // // //       );
// // // // // //     }
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // SUCCESS DIALOG
// // // // // //   // ============================================================

// // // // // //   void _showSuccessDialog(String message, dynamic data) {
// // // // // //     final requestGroupId =
// // // // // //         data is Map ? data['request_group_id'] : null;

// // // // // //     final requestId =
// // // // // //         data is Map ? data['request_id'] : null;

// // // // // //     final totalTutors =
// // // // // //         data is Map ? data['total_tutors'] : null;

// // // // // //     final plan =
// // // // // //         data is Map ? data['plan_type'] : '';

// // // // // //     final deadline =
// // // // // //         data is Map ? data['response_deadline'] : null;

// // // // // //     final originalWeeks =
// // // // // //         data is Map ? data['original_duration_weeks'] : null;

// // // // // //     final originalClasses =
// // // // // //         data is Map ? data['original_classes_per_week'] : null;

// // // // // //     final requestedWeeks =
// // // // // //         data is Map ? data['requested_duration_weeks'] : null;

// // // // // //     final requestedClasses =
// // // // // //         data is Map ? data['requested_classes_per_week'] : null;

// // // // // //     final totalClasses =
// // // // // //         data is Map ? data['total_classes'] : null;

// // // // // //     final responseStartDate =
// // // // // //         data is Map ? data['start_date'] : null;

// // // // // //     showDialog(
// // // // // //       context: context,
// // // // // //       barrierDismissible: false,
// // // // // //       builder: (dialogContext) {
// // // // // //         return AlertDialog(
// // // // // //           backgroundColor: Colors.white,
// // // // // //           shape: RoundedRectangleBorder(
// // // // // //             borderRadius: BorderRadius.circular(22),
// // // // // //           ),
// // // // // //           content: SingleChildScrollView(
// // // // // //             child: Column(
// // // // // //               mainAxisSize: MainAxisSize.min,
// // // // // //               children: [
// // // // // //                 Container(
// // // // // //                   height: 76,
// // // // // //                   width: 76,
// // // // // //                   decoration: BoxDecoration(
// // // // // //                     color: Colors.teal.shade50,
// // // // // //                     shape: BoxShape.circle,
// // // // // //                   ),
// // // // // //                   child: const Icon(
// // // // // //                     Icons.check_circle_rounded,
// // // // // //                     color: primaryColor,
// // // // // //                     size: 53,
// // // // // //                   ),
// // // // // //                 ),
// // // // // //                 const SizedBox(height: 16),
// // // // // //                 const Text(
// // // // // //                   'Request Submitted!',
// // // // // //                   style: TextStyle(
// // // // // //                     fontSize: 21,
// // // // // //                     fontWeight: FontWeight.bold,
// // // // // //                     color: textColor,
// // // // // //                   ),
// // // // // //                 ),
// // // // // //                 const SizedBox(height: 9),
// // // // // //                 Text(
// // // // // //                   message,
// // // // // //                   textAlign: TextAlign.center,
// // // // // //                   style: const TextStyle(
// // // // // //                     color: Colors.black54,
// // // // // //                     height: 1.5,
// // // // // //                   ),
// // // // // //                 ),
// // // // // //                 const SizedBox(height: 18),

// // // // // //                 if (requestGroupId != null)
// // // // // //                   _successDetail(
// // // // // //                     'Request Group',
// // // // // //                     '#$requestGroupId',
// // // // // //                   ),

// // // // // //                 if (requestId != null)
// // // // // //                   _successDetail(
// // // // // //                     'Request ID',
// // // // // //                     '$requestId',
// // // // // //                   ),

// // // // // //                 if (totalTutors != null)
// // // // // //                   _successDetail(
// // // // // //                     'Selected Tutors',
// // // // // //                     '$totalTutors',
// // // // // //                   ),

// // // // // //                 _successDetail('Course Plan', '$plan'),

// // // // // //                 if (originalWeeks != null)
// // // // // //                   _successDetail(
// // // // // //                     'Original Duration',
// // // // // //                     '$originalWeeks weeks',
// // // // // //                   ),

// // // // // //                 if (originalClasses != null)
// // // // // //                   _successDetail(
// // // // // //                     'Original Classes/Week',
// // // // // //                     '$originalClasses',
// // // // // //                   ),

// // // // // //                 if (requestedWeeks != null)
// // // // // //                   _successDetail(
// // // // // //                     'Requested Duration',
// // // // // //                     '$requestedWeeks weeks',
// // // // // //                   ),

// // // // // //                 if (requestedClasses != null)
// // // // // //                   _successDetail(
// // // // // //                     'Requested Classes/Week',
// // // // // //                     '$requestedClasses',
// // // // // //                   ),

// // // // // //                 if (totalClasses != null)
// // // // // //                   _successDetail(
// // // // // //                     'Total Course Classes',
// // // // // //                     '$totalClasses',
// // // // // //                   ),

// // // // // //                 if (responseStartDate != null)
// // // // // //                   _successDetail(
// // // // // //                     'Start Date',
// // // // // //                     '$responseStartDate',
// // // // // //                   ),

// // // // // //                 if (deadline != null)
// // // // // //                   _successDetail(
// // // // // //                     'Response Deadline',
// // // // // //                     '$deadline',
// // // // // //                   ),

// // // // // //                 const SizedBox(height: 14),

// // // // // //                 Container(
// // // // // //                   padding: const EdgeInsets.all(13),
// // // // // //                   decoration: BoxDecoration(
// // // // // //                     color: Colors.teal.shade50,
// // // // // //                     borderRadius: BorderRadius.circular(13),
// // // // // //                   ),
// // // // // //                   child: const Text(
// // // // // //                     'The first tutor receives your request first. '
// // // // // //                     'They have 2 minutes to respond before the queue proceeds.',
// // // // // //                     textAlign: TextAlign.center,
// // // // // //                     style: TextStyle(
// // // // // //                       color: darkPrimaryColor,
// // // // // //                       fontSize: 12,
// // // // // //                       height: 1.5,
// // // // // //                     ),
// // // // // //                   ),
// // // // // //                 ),
// // // // // //               ],
// // // // // //             ),
// // // // // //           ),
// // // // // //           actions: [
// // // // // //             SizedBox(
// // // // // //               width: double.infinity,
// // // // // //               child: ElevatedButton(
// // // // // //                 onPressed: () {
// // // // // //                   Navigator.pop(dialogContext);
// // // // // //                 },
// // // // // //                 style: _primaryButtonStyle(),
// // // // // //                 child: const Text('Done'),
// // // // // //               ),
// // // // // //             ),
// // // // // //           ],
// // // // // //         );
// // // // // //       },
// // // // // //     );
// // // // // //   }

// // // // // //   Widget _successDetail(String title, String value) {
// // // // // //     return Padding(
// // // // // //       padding: const EdgeInsets.symmetric(vertical: 5),
// // // // // //       child: Row(
// // // // // //         children: [
// // // // // //           Expanded(
// // // // // //             child: Text(
// // // // // //               title,
// // // // // //               style: const TextStyle(
// // // // // //                 color: Colors.black54,
// // // // // //                 fontSize: 12,
// // // // // //               ),
// // // // // //             ),
// // // // // //           ),
// // // // // //           const SizedBox(width: 8),
// // // // // //           Flexible(
// // // // // //             child: Text(
// // // // // //               value,
// // // // // //               textAlign: TextAlign.end,
// // // // // //               style: const TextStyle(
// // // // // //                 fontWeight: FontWeight.bold,
// // // // // //                 fontSize: 12,
// // // // // //                 color: textColor,
// // // // // //               ),
// // // // // //             ),
// // // // // //           ),
// // // // // //         ],
// // // // // //       ),
// // // // // //     );
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // BOOKING CONFIRMATION DIALOG
// // // // // //   // ============================================================

  
// // // // // // void _showBookingDialog() {
// // // // // //   if (selectedSlots.isEmpty) {
// // // // // //     _showError('Select a tutor and time slot first.');
// // // // // //     return;
// // // // // //   }

// // // // // //   // Always select FullTime by default whenever dialog opens.
// // // // // //   String dialogLearningMode = 'FullTime';

// // // // // //   // Default duration unit.
// // // // // //   String dialogDurationUnit = 'Days';

// // // // // //   // Start with an empty duration.
// // // // // //   final learningDurationDialog = TextEditingController();

// // // // // //   DateTime dialogStartDate = startDate;

// // // // // //   showDialog(
// // // // // //     context: context,
// // // // // //     builder: (dialogContext) {
// // // // // //       return StatefulBuilder(
// // // // // //         builder: (context, setDialogState) {
// // // // // //           return AlertDialog(
// // // // // //             backgroundColor: Colors.white,
// // // // // //             shape: RoundedRectangleBorder(
// // // // // //               borderRadius: BorderRadius.circular(22),
// // // // // //             ),
// // // // // //             title: Row(
// // // // // //               children: [
// // // // // //                 Container(
// // // // // //                   height: 42,
// // // // // //                   width: 42,
// // // // // //                   decoration: BoxDecoration(
// // // // // //                     color: Colors.teal.shade50,
// // // // // //                     borderRadius: BorderRadius.circular(12),
// // // // // //                   ),
// // // // // //                   child: const Icon(
// // // // // //                     Icons.assignment_outlined,
// // // // // //                     color: primaryColor,
// // // // // //                   ),
// // // // // //                 ),
// // // // // //                 const SizedBox(width: 11),
// // // // // //                 const Expanded(
// // // // // //                   child: Text(
// // // // // //                     'Confirm Request',
// // // // // //                     style: TextStyle(
// // // // // //                       fontSize: 19,
// // // // // //                       fontWeight: FontWeight.bold,
// // // // // //                     ),
// // // // // //                   ),
// // // // // //                 ),
// // // // // //               ],
// // // // // //             ),
// // // // // //             content: SizedBox(
// // // // // //               width: double.maxFinite,
// // // // // //               child: SingleChildScrollView(
// // // // // //                 child: Column(
// // // // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // // // //                   mainAxisSize: MainAxisSize.min,
// // // // // //                   children: [
// // // // // //                     _dialogSectionTitle(
// // // // // //                       'Request Summary (Queue Order)',
// // // // // //                     ),

// // // // // //                     ...selectedSlots.entries
// // // // // //                         .toList()
// // // // // //                         .asMap()
// // // // // //                         .entries
// // // // // //                         .map((item) {
// // // // // //                       final position = item.key + 1;
// // // // // //                       final tutorId = item.value.key;
// // // // // //                       final slots = item.value.value;

// // // // // //                       final slotsText = slots
// // // // // //                           .map(
// // // // // //                             (slot) =>
// // // // // //                                 '${slot['day']} - ${slot['time']}',
// // // // // //                           )
// // // // // //                           .join('\n');

// // // // // //                       return _dialogInfo(
// // // // // //                         Icons.person_outline,
// // // // // //                         '#$position ${_getTutorNameById(tutorId)}\n'
// // // // // //                         '$slotsText',
// // // // // //                       );
// // // // // //                     }),

// // // // // //                     const SizedBox(height: 20),

// // // // // //                     _dialogSectionTitle('Course Plan'),

// // // // // //                     const SizedBox(height: 9),

// // // // // //                     _informationBox(
// // // // // //                       enrolledPlanType.isNotEmpty
// // // // // //                           ? '$enrolledPlanType Plan'
// // // // // //                           : 'Your Course Plan',
// // // // // //                       requiredSlotsPerWeek > 0
// // // // // //                           ? 'This plan needs exactly '
// // // // // //                               '$requiredSlotsPerWeek slot(s) per '
// // // // // //                               'week for every tutor. The plan is '
// // // // // //                               'fixed by your enrollment and cannot '
// // // // // //                               'be changed here.'
// // // // // //                           : 'The plan is fixed by your enrollment '
// // // // // //                               'and cannot be changed here.',
// // // // // //                       Colors.teal,
// // // // // //                     ),

// // // // // //                     const SizedBox(height: 20),

// // // // // //                     // _dialogSectionTitle('Course Start Date'),

// // // // // //                     // const SizedBox(height: 9),

// // // // // //                     // InkWell(
// // // // // //                     //   borderRadius: BorderRadius.circular(12),
// // // // // //                     //   onTap: () async {
// // // // // //                     //     final now = DateTime.now();

// // // // // //                     //     final today = DateTime(
// // // // // //                     //       now.year,
// // // // // //                     //       now.month,
// // // // // //                     //       now.day,
// // // // // //                     //     );

// // // // // //                     //     final selected = await showDatePicker(
// // // // // //                     //       context: dialogContext,
// // // // // //                     //       initialDate:
// // // // // //                     //           dialogStartDate.isBefore(today)
// // // // // //                     //               ? today
// // // // // //                     //               : dialogStartDate,
// // // // // //                     //       firstDate: today,
// // // // // //                     //       lastDate: DateTime(2100),
// // // // // //                     //       builder: (context, child) {
// // // // // //                     //         return Theme(
// // // // // //                     //           data: Theme.of(context).copyWith(
// // // // // //                     //             colorScheme:
// // // // // //                     //                 const ColorScheme.light(
// // // // // //                     //               primary: primaryColor,
// // // // // //                     //             ),
// // // // // //                     //           ),
// // // // // //                     //           child: child!,
// // // // // //                     //         );
// // // // // //                     //       },
// // // // // //                     //     );

// // // // // //                     //     if (selected != null) {
// // // // // //                     //       setDialogState(() {
// // // // // //                     //         dialogStartDate = selected;
// // // // // //                     //       });
// // // // // //                     //     }
// // // // // //                     //   },
// // // // // //                     //   child: Container(
// // // // // //                     //     width: double.infinity,
// // // // // //                     //     padding: const EdgeInsets.all(14),
// // // // // //                     //     decoration: BoxDecoration(
// // // // // //                     //       border: Border.all(
// // // // // //                     //         color: Colors.grey.shade300,
// // // // // //                     //       ),
// // // // // //                     //       borderRadius: BorderRadius.circular(12),
// // // // // //                     //     ),
// // // // // //                     //     child: Row(
// // // // // //                     //       children: [
// // // // // //                     //         const Icon(
// // // // // //                     //           Icons.date_range_outlined,
// // // // // //                     //           color: primaryColor,
// // // // // //                     //         ),
// // // // // //                     //         const SizedBox(width: 10),
// // // // // //                     //         Expanded(
// // // // // //                     //           child: Text(
// // // // // //                     //             _formatDisplayDate(dialogStartDate),
// // // // // //                     //             style: const TextStyle(
// // // // // //                     //               fontWeight: FontWeight.w600,
// // // // // //                     //             ),
// // // // // //                     //           ),
// // // // // //                     //         ),
// // // // // //                     //         const Icon(
// // // // // //                     //           Icons.keyboard_arrow_down,
// // // // // //                     //           color: Colors.grey,
// // // // // //                     //         ),
// // // // // //                     //       ],
// // // // // //                     //     ),
// // // // // //                     //   ),
// // // // // //                     // ),

// // // // // //                     const SizedBox(height: 20),

// // // // // //                     // _dialogSectionTitle('Learning Mode'),

// // // // // //                     // const SizedBox(height: 9),

// // // // // //                     // DropdownButtonFormField<String>(
// // // // // //                     //   // FullTime is ALWAYS selected initially.
// // // // // //                     //   value: 'FullTime',
// // // // // //                     //   isExpanded: true,
// // // // // //                     //   decoration: _inputDecoration(
// // // // // //                     //     'Select learning mode',
// // // // // //                     //     Icons.access_time,
// // // // // //                     //   ),
// // // // // //                     //   items: const [
// // // // // //                     //     DropdownMenuItem(
// // // // // //                     //       value: 'FullTime',
// // // // // //                     //       child: Text('Full Time'),
// // // // // //                     //     ),
// // // // // //                     //     DropdownMenuItem(
// // // // // //                     //       value: 'SpecificTime',
// // // // // //                     //       child: Text('Specific Time'),
// // // // // //                     //     ),
// // // // // //                     //   ],
// // // // // //                     //   onChanged: (value) {
// // // // // //                     //     if (value == null) return;

// // // // // //                     //     setDialogState(() {
// // // // // //                     //       dialogLearningMode = value;
// // // // // //                     //     });
// // // // // //                     //   },
// // // // // //                     // ),

// // // // // //                     // if (dialogLearningMode == 'SpecificTime') ...[
// // // // // //                     //   const SizedBox(height: 12),

// // // // // //                     //   TextField(
// // // // // //                     //     controller: learningDurationDialog,
// // // // // //                     //     keyboardType: TextInputType.number,
// // // // // //                     //     decoration: _inputDecoration(
// // // // // //                     //       'Learning duration',
// // // // // //                     //       Icons.timelapse,
// // // // // //                     //     ),
// // // // // //                     //   ),

// // // // // //                     //   const SizedBox(height: 12),

// // // // // //                     //   DropdownButtonFormField<String>(
// // // // // //                     //     value: dialogDurationUnit,
// // // // // //                     //     isExpanded: true,
// // // // // //                     //     decoration: _inputDecoration(
// // // // // //                     //       'Duration unit',
// // // // // //                     //       Icons.schedule,
// // // // // //                     //     ),
// // // // // //                     //     items: const [
// // // // // //                     //       DropdownMenuItem(
// // // // // //                     //         value: 'Days',
// // // // // //                     //         child: Text('Days'),
// // // // // //                     //       ),
// // // // // //                     //       DropdownMenuItem(
// // // // // //                     //         value: 'Weeks',
// // // // // //                     //         child: Text('Weeks'),
// // // // // //                     //       ),
// // // // // //                     //       DropdownMenuItem(
// // // // // //                     //         value: 'Months',
// // // // // //                     //         child: Text('Months'),
// // // // // //                     //       ),
// // // // // //                     //     ],
// // // // // //                     //     onChanged: (value) {
// // // // // //                     //       if (value == null) return;

// // // // // //                     //       setDialogState(() {
// // // // // //                     //         dialogDurationUnit = value;
// // // // // //                     //       });
// // // // // //                     //     },
// // // // // //                     //   ),
// // // // // //                     // ],
// // // // // //                   ],
// // // // // //                 ),
// // // // // //               ),
// // // // // //             ),
// // // // // //             actionsPadding: const EdgeInsets.fromLTRB(
// // // // // //               18,
// // // // // //               0,
// // // // // //               18,
// // // // // //               16,
// // // // // //             ),
// // // // // //             actions: [
// // // // // //               Row(
// // // // // //                 children: [
// // // // // //                   Expanded(
// // // // // //                     child: OutlinedButton(
// // // // // //                       onPressed: isSubmitting
// // // // // //                           ? null
// // // // // //                           : () {
// // // // // //                               Navigator.pop(dialogContext);
// // // // // //                             },
// // // // // //                       style: OutlinedButton.styleFrom(
// // // // // //                         minimumSize: const Size(0, 48),
// // // // // //                         foregroundColor: Colors.black54,
// // // // // //                         side: BorderSide(
// // // // // //                           color: Colors.grey.shade300,
// // // // // //                         ),
// // // // // //                         shape: RoundedRectangleBorder(
// // // // // //                           borderRadius: BorderRadius.circular(12),
// // // // // //                         ),
// // // // // //                       ),
// // // // // //                       child: const Text('Cancel'),
// // // // // //                     ),
// // // // // //                   ),

// // // // // //                   const SizedBox(width: 10),

// // // // // //                   Expanded(
// // // // // //                     child: ElevatedButton(
// // // // // //                       onPressed: isSubmitting
// // // // // //                           ? null
// // // // // //                           : () async {
// // // // // //                               // Save selected learning mode.
// // // // // //                               learningMode = dialogLearningMode;

// // // // // //                               learningDurationUnit =
// // // // // //                                   dialogDurationUnit;

// // // // // //                               startDate = dialogStartDate;

// // // // // //                               if (learningMode == 'SpecificTime') {
// // // // // //                                 learningDurationController.text =
// // // // // //                                     learningDurationDialog.text.trim();
// // // // // //                               } else {
// // // // // //                                 learningDurationController.clear();
// // // // // //                               }

// // // // // //                               Navigator.pop(dialogContext);

// // // // // //                               await bookClassRequest();
// // // // // //                             },
// // // // // //                       style: _primaryButtonStyle(),
// // // // // //                       child: const Text('Send Request'),
// // // // // //                     ),
// // // // // //                   ),
// // // // // //                 ],
// // // // // //               ),
// // // // // //             ],
// // // // // //           );
// // // // // //         },
// // // // // //       );
// // // // // //     },
// // // // // //   ).then((_) {
// // // // // //     learningDurationDialog.dispose();
// // // // // //   });
// // // // // // }


// // // // // //   // ============================================================
// // // // // //   // DIALOG HELPERS
// // // // // //   // ============================================================

// // // // // //   Widget _dialogSectionTitle(String title) {
// // // // // //     return Text(
// // // // // //       title,
// // // // // //       style: const TextStyle(
// // // // // //         fontWeight: FontWeight.bold,
// // // // // //         fontSize: 14,
// // // // // //         color: textColor,
// // // // // //       ),
// // // // // //     );
// // // // // //   }

// // // // // //   Widget _dialogInfo(IconData icon, String text) {
// // // // // //     return Container(
// // // // // //       width: double.infinity,
// // // // // //       margin: const EdgeInsets.only(top: 8),
// // // // // //       padding: const EdgeInsets.all(12),
// // // // // //       decoration: BoxDecoration(
// // // // // //         color: Colors.teal.shade50,
// // // // // //         borderRadius: BorderRadius.circular(11),
// // // // // //       ),
// // // // // //       child: Row(
// // // // // //         children: [
// // // // // //           Icon(icon, color: primaryColor, size: 19),
// // // // // //           const SizedBox(width: 9),
// // // // // //           Expanded(
// // // // // //             child: Text(
// // // // // //               text,
// // // // // //               style: const TextStyle(
// // // // // //                 color: darkPrimaryColor,
// // // // // //                 fontWeight: FontWeight.w600,
// // // // // //                 fontSize: 12,
// // // // // //               ),
// // // // // //             ),
// // // // // //           ),
// // // // // //         ],
// // // // // //       ),
// // // // // //     );
// // // // // //   }

// // // // // //   Widget _informationBox(
// // // // // //     String title,
// // // // // //     String description,
// // // // // //     MaterialColor color,
// // // // // //   ) {
// // // // // //     return Container(
// // // // // //       width: double.infinity,
// // // // // //       padding: const EdgeInsets.all(12),
// // // // // //       decoration: BoxDecoration(
// // // // // //         color: color.shade50,
// // // // // //         borderRadius: BorderRadius.circular(12),
// // // // // //         border: Border.all(color: color.shade100),
// // // // // //       ),
// // // // // //       child: Column(
// // // // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // // // //         children: [
// // // // // //           Text(
// // // // // //             title,
// // // // // //             style: TextStyle(
// // // // // //               color: color.shade800,
// // // // // //               fontWeight: FontWeight.bold,
// // // // // //               fontSize: 12,
// // // // // //             ),
// // // // // //           ),
// // // // // //           const SizedBox(height: 4),
// // // // // //           Text(
// // // // // //             description,
// // // // // //             style: TextStyle(
// // // // // //               color: color.shade800,
// // // // // //               fontSize: 11,
// // // // // //               height: 1.45,
// // // // // //             ),
// // // // // //           ),
// // // // // //         ],
// // // // // //       ),
// // // // // //     );
// // // // // //   }

// // // // // //   InputDecoration _inputDecoration(
// // // // // //     String hint,
// // // // // //     IconData icon,
// // // // // //   ) {
// // // // // //     return InputDecoration(
// // // // // //       hintText: hint,
// // // // // //       prefixIcon: Icon(icon, size: 19, color: primaryColor),
// // // // // //       filled: true,
// // // // // //       fillColor: Colors.grey.shade50,
// // // // // //       border: OutlineInputBorder(
// // // // // //         borderRadius: BorderRadius.circular(12),
// // // // // //         borderSide: BorderSide(color: Colors.grey.shade300),
// // // // // //       ),
// // // // // //       enabledBorder: OutlineInputBorder(
// // // // // //         borderRadius: BorderRadius.circular(12),
// // // // // //         borderSide: BorderSide(color: Colors.grey.shade300),
// // // // // //       ),
// // // // // //       focusedBorder: OutlineInputBorder(
// // // // // //         borderRadius: BorderRadius.circular(12),
// // // // // //         borderSide: const BorderSide(
// // // // // //           color: primaryColor,
// // // // // //           width: 1.5,
// // // // // //         ),
// // // // // //       ),
// // // // // //       contentPadding: const EdgeInsets.symmetric(
// // // // // //         horizontal: 12,
// // // // // //         vertical: 14,
// // // // // //       ),
// // // // // //     );
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // BUTTON STYLE
// // // // // //   // ============================================================

// // // // // //   ButtonStyle _primaryButtonStyle() {
// // // // // //     return ElevatedButton.styleFrom(
// // // // // //       backgroundColor: primaryColor,
// // // // // //       foregroundColor: Colors.white,
// // // // // //       disabledBackgroundColor: Colors.grey.shade400,
// // // // // //       elevation: 0,
// // // // // //       minimumSize: const Size(double.infinity, 48),
// // // // // //       shape: RoundedRectangleBorder(
// // // // // //         borderRadius: BorderRadius.circular(12),
// // // // // //       ),
// // // // // //     );
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // ERROR MESSAGE
// // // // // //   // ============================================================

// // // // // //   void _showError(String message) {
// // // // // //     if (!mounted) return;

// // // // // //     ScaffoldMessenger.of(context)
// // // // // //       ..hideCurrentSnackBar()
// // // // // //       ..showSnackBar(
// // // // // //         SnackBar(
// // // // // //           content: Text(message),
// // // // // //           backgroundColor: Colors.red.shade700,
// // // // // //           behavior: SnackBarBehavior.floating,
// // // // // //           duration: const Duration(seconds: 4),
// // // // // //         ),
// // // // // //       );
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // MAIN SCREEN
// // // // // //   // ============================================================

// // // // // //   @override
// // // // // //   Widget build(BuildContext context) {
// // // // // //     return Scaffold(
// // // // // //       backgroundColor: backgroundColor,
// // // // // //       appBar: AppBar(
// // // // // //         elevation: 0,
// // // // // //         backgroundColor: Colors.white,
// // // // // //         foregroundColor: textColor,
// // // // // //         centerTitle: true,
// // // // // //         title: Column(
// // // // // //           children: [
// // // // // //             const Text(
// // // // // //               'FIND YOUR TUTOR',
// // // // // //               style: TextStyle(
// // // // // //                 color: primaryColor,
// // // // // //                 fontSize: 10,
// // // // // //                 fontWeight: FontWeight.bold,
// // // // // //                 letterSpacing: 1.5,
// // // // // //               ),
// // // // // //             ),
// // // // // //             const SizedBox(height: 3),
// // // // // //             Text(
// // // // // //               widget.courseName,
// // // // // //               maxLines: 1,
// // // // // //               overflow: TextOverflow.ellipsis,
// // // // // //               style: const TextStyle(
// // // // // //                 fontSize: 17,
// // // // // //                 fontWeight: FontWeight.bold,
// // // // // //                 color: textColor,
// // // // // //               ),
// // // // // //             ),
// // // // // //           ],
// // // // // //         ),
// // // // // //       ),
// // // // // //       body: Column(
// // // // // //         children: [
// // // // // //           // SEARCH AND SORTING
// // // // // //           Container(
// // // // // //             color: Colors.white,
// // // // // //             padding: const EdgeInsets.fromLTRB(16, 10, 16, 15),
// // // // // //             child: Column(
// // // // // //               children: [
// // // // // //                 TextField(
// // // // // //                   controller: searchController,
// // // // // //                   decoration: InputDecoration(
// // // // // //                     hintText: 'Search tutor by name or institute...',
// // // // // //                     prefixIcon: const Icon(
// // // // // //                       Icons.search,
// // // // // //                       color: primaryColor,
// // // // // //                     ),
// // // // // //                     filled: true,
// // // // // //                     fillColor: backgroundColor,
// // // // // //                     border: OutlineInputBorder(
// // // // // //                       borderRadius: BorderRadius.circular(13),
// // // // // //                       borderSide: BorderSide.none,
// // // // // //                     ),
// // // // // //                     contentPadding: const EdgeInsets.symmetric(
// // // // // //                       vertical: 13,
// // // // // //                     ),
// // // // // //                   ),
// // // // // //                 ),
// // // // // //                 const SizedBox(height: 11),
// // // // // //                 Row(
// // // // // //                   children: [
// // // // // //                     const Icon(
// // // // // //                       Icons.sort,
// // // // // //                       color: primaryColor,
// // // // // //                       size: 20,
// // // // // //                     ),
// // // // // //                     const SizedBox(width: 8),
// // // // // //                     const Text(
// // // // // //                       'Sort by',
// // // // // //                       style: TextStyle(
// // // // // //                         fontWeight: FontWeight.w600,
// // // // // //                         fontSize: 13,
// // // // // //                       ),
// // // // // //                     ),
// // // // // //                     const SizedBox(width: 12),
// // // // // //                     Expanded(
// // // // // //                       child: DropdownButtonFormField<String>(
// // // // // //                         value: sortBy,
// // // // // //                         isExpanded: true,
// // // // // //                         decoration: InputDecoration(
// // // // // //                           contentPadding:
// // // // // //                               const EdgeInsets.symmetric(
// // // // // //                             horizontal: 12,
// // // // // //                             vertical: 5,
// // // // // //                           ),
// // // // // //                           filled: true,
// // // // // //                           fillColor: backgroundColor,
// // // // // //                           border: OutlineInputBorder(
// // // // // //                             borderRadius: BorderRadius.circular(10),
// // // // // //                             borderSide: BorderSide.none,
// // // // // //                           ),
// // // // // //                         ),
// // // // // //                         items: const [
// // // // // //                           DropdownMenuItem(
// // // // // //                             value: 'feedback',
// // // // // //                             child: Text('Feedback'),
// // // // // //                           ),
// // // // // //                           DropdownMenuItem(
// // // // // //                             value: 'institute',
// // // // // //                             child: Text('Institute'),
// // // // // //                           ),
// // // // // //                           DropdownMenuItem(
// // // // // //                             value: 'grade',
// // // // // //                             child: Text('Grade'),
// // // // // //                           ),
// // // // // //                           DropdownMenuItem(
// // // // // //                             value: 'fee',
// // // // // //                             child: Text('Lowest Fee'),
// // // // // //                           ),
// // // // // //                         ],
// // // // // //                         onChanged: isLoading ? null : _changeSort,
// // // // // //                       ),
// // // // // //                     ),
// // // // // //                   ],
// // // // // //                 ),
// // // // // //               ],
// // // // // //             ),
// // // // // //           ),

// // // // // //           // SELECTED TUTORS SUMMARY
// // // // // //           if (selectedSlots.isNotEmpty)
// // // // // //             Container(
// // // // // //               width: double.infinity,
// // // // // //               margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
// // // // // //               padding: const EdgeInsets.all(13),
// // // // // //               decoration: BoxDecoration(
// // // // // //                 color: Colors.teal.shade50,
// // // // // //                 borderRadius: BorderRadius.circular(13),
// // // // // //                 border: Border.all(color: Colors.teal.shade100),
// // // // // //               ),
// // // // // //               child: Column(
// // // // // //                 crossAxisAlignment: CrossAxisAlignment.start,
// // // // // //                 children: [
// // // // // //                   Row(
// // // // // //                     children: [
// // // // // //                       const Icon(
// // // // // //                         Icons.event_available,
// // // // // //                         color: primaryColor,
// // // // // //                       ),
// // // // // //                       const SizedBox(width: 10),
// // // // // //                       Expanded(
// // // // // //                         child: Text(
// // // // // //                           '${selectedSlots.length} tutor(s) selected',
// // // // // //                           style: const TextStyle(
// // // // // //                             fontWeight: FontWeight.bold,
// // // // // //                             color: darkPrimaryColor,
// // // // // //                             fontSize: 12,
// // // // // //                           ),
// // // // // //                         ),
// // // // // //                       ),
// // // // // //                       TextButton(
// // // // // //                         onPressed: _clearSelection,
// // // // // //                         child: const Text(
// // // // // //                           'Clear',
// // // // // //                           style: TextStyle(color: primaryColor),
// // // // // //                         ),
// // // // // //                       ),
// // // // // //                     ],
// // // // // //                   ),
// // // // // //                   ...selectedSlots.entries
// // // // // //                       .toList()
// // // // // //                       .asMap()
// // // // // //                       .entries
// // // // // //                       .map((item) {
// // // // // //                     final position = item.key + 1;
// // // // // //                     final tutorId = item.value.key;
// // // // // //                     final slots = item.value.value;

// // // // // //                     final String slotsText = slots
// // // // // //                         .map(
// // // // // //                           (slot) =>
// // // // // //                               '${slot['day']} ${slot['time']}',
// // // // // //                         )
// // // // // //                         .join(', ');

// // // // // //                     return Padding(
// // // // // //                       padding: const EdgeInsets.only(top: 4),
// // // // // //                       child: Row(
// // // // // //                         children: [
// // // // // //                           Expanded(
// // // // // //                             child: Text(
// // // // // //                               '#$position  ${_getTutorNameById(tutorId)} | '
// // // // // //                               '$slotsText',
// // // // // //                               style: const TextStyle(
// // // // // //                                 fontSize: 11,
// // // // // //                                 color: darkPrimaryColor,
// // // // // //                               ),
// // // // // //                             ),
// // // // // //                           ),
// // // // // //                           InkWell(
// // // // // //                             onTap: () => _removeTutor(tutorId),
// // // // // //                             child: const Icon(
// // // // // //                               Icons.close,
// // // // // //                               size: 16,
// // // // // //                               color: Colors.black45,
// // // // // //                             ),
// // // // // //                           ),
// // // // // //                         ],
// // // // // //                       ),
// // // // // //                     );
// // // // // //                   }),
// // // // // //                 ],
// // // // // //               ),
// // // // // //             ),

// // // // // //           // INSTRUCTIONS
// // // // // //           Padding(
// // // // // //             padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
// // // // // //             child: Row(
// // // // // //               children: [
// // // // // //                 const Icon(
// // // // // //                   Icons.info_outline,
// // // // // //                   size: 17,
// // // // // //                   color: Colors.grey,
// // // // // //                 ),
// // // // // //                 const SizedBox(width: 7),
// // // // // //                 const Expanded(
// // // // // //                   child: Text(
// // // // // //                     'Select a time slot on each tutor you want. '
// // // // // //                     'You can choose multiple tutors, each with their own day and time. '
// // // // // //                     'The first selected tutor gets your request first.',
// // // // // //                     style: TextStyle(
// // // // // //                       color: Colors.black54,
// // // // // //                       fontSize: 11,
// // // // // //                       height: 1.4,
// // // // // //                     ),
// // // // // //                   ),
// // // // // //                 ),
// // // // // //               ],
// // // // // //             ),
// // // // // //           ),

// // // // // //           // TUTOR LIST
// // // // // //           Expanded(
// // // // // //             child: isLoading
// // // // // //                 ? const Center(
// // // // // //                     child: CircularProgressIndicator(
// // // // // //                       color: primaryColor,
// // // // // //                     ),
// // // // // //                   )
// // // // // //                 : filteredTutors.isEmpty
// // // // // //                     ? _buildEmptyView()
// // // // // //                     : RefreshIndicator(
// // // // // //                         color: primaryColor,
// // // // // //                         onRefresh: fetchTutors,
// // // // // //                         child: ListView.builder(
// // // // // //                           padding: const EdgeInsets.fromLTRB(
// // // // // //                             16,
// // // // // //                             8,
// // // // // //                             16,
// // // // // //                             20,
// // // // // //                           ),
// // // // // //                           itemCount: filteredTutors.length,
// // // // // //                           itemBuilder: (context, index) {
// // // // // //                             return _buildTutorCard(
// // // // // //                               filteredTutors[index],
// // // // // //                             );
// // // // // //                           },
// // // // // //                         ),
// // // // // //                       ),
// // // // // //           ),
// // // // // //         ],
// // // // // //       ),

// // // // // //       // BOTTOM REQUEST BUTTON
// // // // // //       bottomNavigationBar: selectedSlots.isNotEmpty
// // // // // //           ? SafeArea(
// // // // // //               child: Container(
// // // // // //                 padding: const EdgeInsets.all(14),
// // // // // //                 decoration: BoxDecoration(
// // // // // //                   color: Colors.white,
// // // // // //                   boxShadow: [
// // // // // //                     BoxShadow(
// // // // // //                       color: Colors.black.withOpacity(0.06),
// // // // // //                       blurRadius: 12,
// // // // // //                       offset: const Offset(0, -3),
// // // // // //                     ),
// // // // // //                   ],
// // // // // //                 ),
// // // // // //                 child: ElevatedButton.icon(
// // // // // //                   onPressed:
// // // // // //                       isSubmitting ? null : _showBookingDialog,
// // // // // //                   icon: const Icon(Icons.send_rounded),
// // // // // //                   label: Text(
// // // // // //                     'Continue with ${selectedSlots.length} Tutor(s)',
// // // // // //                   ),
// // // // // //                   style: _primaryButtonStyle(),
// // // // // //                 ),
// // // // // //               ),
// // // // // //             )
// // // // // //           : null,
// // // // // //     );
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // EMPTY / ERROR VIEW
// // // // // //   // ============================================================

// // // // // //   Widget _buildEmptyView() {
// // // // // //     final hasError = errorMessage.isNotEmpty;

// // // // // //     return Center(
// // // // // //       child: Padding(
// // // // // //         padding: const EdgeInsets.all(25),
// // // // // //         child: Column(
// // // // // //           mainAxisAlignment: MainAxisAlignment.center,
// // // // // //           children: [
// // // // // //             Container(
// // // // // //               height: 90,
// // // // // //               width: 90,
// // // // // //               decoration: BoxDecoration(
// // // // // //                 color: Colors.grey.shade100,
// // // // // //                 shape: BoxShape.circle,
// // // // // //               ),
// // // // // //               child: Icon(
// // // // // //                 hasError
// // // // // //                     ? Icons.location_off_outlined
// // // // // //                     : Icons.person_search_outlined,
// // // // // //                 size: 43,
// // // // // //                 color: Colors.grey.shade400,
// // // // // //               ),
// // // // // //             ),
// // // // // //             const SizedBox(height: 17),
// // // // // //             Text(
// // // // // //               hasError ? 'Unable to Load Tutors' : 'No Tutors Found',
// // // // // //               style: const TextStyle(
// // // // // //                 fontSize: 17,
// // // // // //                 fontWeight: FontWeight.bold,
// // // // // //                 color: textColor,
// // // // // //               ),
// // // // // //             ),
// // // // // //             const SizedBox(height: 8),
// // // // // //             Text(
// // // // // //               hasError
// // // // // //                   ? errorMessage
// // // // // //                   : 'No tutors are currently available for this course.',
// // // // // //               textAlign: TextAlign.center,
// // // // // //               style: const TextStyle(
// // // // // //                 color: Colors.black54,
// // // // // //                 fontSize: 13,
// // // // // //                 height: 1.5,
// // // // // //               ),
// // // // // //             ),
// // // // // //             const SizedBox(height: 20),
// // // // // //             ElevatedButton.icon(
// // // // // //               onPressed: fetchTutors,
// // // // // //               icon: const Icon(Icons.refresh),
// // // // // //               label: const Text('Try Again'),
// // // // // //               style: ElevatedButton.styleFrom(
// // // // // //                 backgroundColor: primaryColor,
// // // // // //                 foregroundColor: Colors.white,
// // // // // //                 padding: const EdgeInsets.symmetric(
// // // // // //                   horizontal: 22,
// // // // // //                   vertical: 12,
// // // // // //                 ),
// // // // // //                 shape: RoundedRectangleBorder(
// // // // // //                   borderRadius: BorderRadius.circular(11),
// // // // // //                 ),
// // // // // //               ),
// // // // // //             ),
// // // // // //           ],
// // // // // //         ),
// // // // // //       ),
// // // // // //     );
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // TUTOR CARD
// // // // // //   // ============================================================

// // // // // //   Widget _buildTutorCard(dynamic tutor) {
// // // // // //     if (tutor is! Map) {
// // // // // //       return const SizedBox.shrink();
// // // // // //     }

// // // // // //     final tutorId = _getTutorId(tutor);
// // // // // //     final tutorName = _getTutorName(tutor);

// // // // // //     final initials = tutorName
// // // // // //         .trim()
// // // // // //         .split(RegExp(r'\s+'))
// // // // // //         .where((word) => word.isNotEmpty)
// // // // // //         .map((word) => word[0])
// // // // // //         .take(2)
// // // // // //         .join()
// // // // // //         .toUpperCase();

// // // // // //     final rating = _getRating(tutor);
// // // // // //     final reviews = _getReviewCount(tutor);
// // // // // //     final distance = _getDistance(tutor);

// // // // // //     final grade = _getGrade(tutor);
// // // // // //     final institute = _getInstitute(tutor);
// // // // // //     final price = _getHourlyPrice(tutor);
// // // // // //     final location = _getLocation(tutor);

// // // // // //     final slots = _getSlots(tutor);

// // // // // //     final isSelected =
// // // // // //         tutorId != null && selectedSlots.containsKey(tutorId);

// // // // // //     final selectedSlotsOfTutor =
// // // // // //         isSelected ? selectedSlots[tutorId] : null;

// // // // // //     final teachers = _getPreviousTeachers(tutor);
// // // // // //     final languages = _getProgrammingLanguages(tutor);
// // // // // //     final labCompleted = _getLabCompleted(tutor);

// // // // // //     // NOTE: no "tutorId!" and no "tutorId == null" here —
// // // // // //     // the analyzer promotes tutorId through the isSelected
// // // // // //     // boolean, so both would be flagged. indexWhere()
// // // // // //     // compares safely under every analyzer version and
// // // // // //     // keeps the badge null unless the tutor is selected.
// // // // // //     final selectionNumber = isSelected
// // // // // //         ? selectedSlots.keys.toList().indexWhere((id) => id == tutorId) + 1
// // // // // //         : null;

// // // // // //     return Container(
// // // // // //       margin: const EdgeInsets.only(bottom: 16),
// // // // // //       padding: const EdgeInsets.all(16),
// // // // // //       decoration: BoxDecoration(
// // // // // //         color: Colors.white,
// // // // // //         borderRadius: BorderRadius.circular(18),
// // // // // //         border: Border.all(
// // // // // //           color: isSelected
// // // // // //               ? primaryColor
// // // // // //               : Colors.grey.shade200,
// // // // // //           width: isSelected ? 1.6 : 1,
// // // // // //         ),
// // // // // //         boxShadow: [
// // // // // //           BoxShadow(
// // // // // //             color: Colors.black.withOpacity(0.035),
// // // // // //             blurRadius: 12,
// // // // // //             offset: const Offset(0, 4),
// // // // // //           ),
// // // // // //         ],
// // // // // //       ),
// // // // // //       child: Column(
// // // // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // // // //         children: [
// // // // // //           // TUTOR HEADER
// // // // // //           Row(
// // // // // //             children: [
// // // // // //               Container(
// // // // // //                 height: 52,
// // // // // //                 width: 52,
// // // // // //                 decoration: BoxDecoration(
// // // // // //                   color: Colors.teal.shade50,
// // // // // //                   borderRadius: BorderRadius.circular(14),
// // // // // //                 ),
// // // // // //                 child: Center(
// // // // // //                   child: Text(
// // // // // //                     initials.isEmpty ? 'T' : initials,
// // // // // //                     style: const TextStyle(
// // // // // //                       fontSize: 18,
// // // // // //                       fontWeight: FontWeight.bold,
// // // // // //                       color: primaryColor,
// // // // // //                     ),
// // // // // //                   ),
// // // // // //                 ),
// // // // // //               ),
// // // // // //               const SizedBox(width: 11),
// // // // // //               Expanded(
// // // // // //                 child: Column(
// // // // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // // // //                   children: [
// // // // // //                     Text(
// // // // // //                       tutorName,
// // // // // //                       maxLines: 1,
// // // // // //                       overflow: TextOverflow.ellipsis,
// // // // // //                       style: const TextStyle(
// // // // // //                         fontSize: 16,
// // // // // //                         fontWeight: FontWeight.bold,
// // // // // //                         color: textColor,
// // // // // //                       ),
// // // // // //                     ),
// // // // // //                     const SizedBox(height: 5),
// // // // // //                     Row(
// // // // // //                       children: [
// // // // // //                         const Icon(
// // // // // //                           Icons.star_rounded,
// // // // // //                           color: Colors.amber,
// // // // // //                           size: 17,
// // // // // //                         ),
// // // // // //                         const SizedBox(width: 4),
// // // // // //                         Text(
// // // // // //                           '${rating.toStringAsFixed(1)} ($reviews reviews)',
// // // // // //                           style: const TextStyle(
// // // // // //                             fontSize: 11,
// // // // // //                             color: Colors.black54,
// // // // // //                             fontWeight: FontWeight.w600,
// // // // // //                           ),
// // // // // //                         ),
// // // // // //                       ],
// // // // // //                     ),
// // // // // //                   ],
// // // // // //                 ),
// // // // // //               ),
// // // // // //               if (selectionNumber != null)
// // // // // //                 Container(
// // // // // //                   padding: const EdgeInsets.symmetric(
// // // // // //                     horizontal: 9,
// // // // // //                     vertical: 6,
// // // // // //                   ),
// // // // // //                   decoration: BoxDecoration(
// // // // // //                     color: primaryColor,
// // // // // //                     borderRadius: BorderRadius.circular(9),
// // // // // //                   ),
// // // // // //                   child: Text(
// // // // // //                     '#$selectionNumber',
// // // // // //                     style: const TextStyle(
// // // // // //                       color: Colors.white,
// // // // // //                       fontSize: 12,
// // // // // //                       fontWeight: FontWeight.bold,
// // // // // //                     ),
// // // // // //                   ),
// // // // // //                 ),
// // // // // //             ],
// // // // // //           ),

// // // // // //           if (isSelected &&
// // // // // //               selectedSlotsOfTutor != null &&
// // // // // //               selectedSlotsOfTutor.isNotEmpty) ...[
// // // // // //             const SizedBox(height: 10),
// // // // // //             _statusLabel(
// // // // // //               'Selected: '
// // // // // //               '${selectedSlotsOfTutor.map((slot) => '${slot['day']} ${slot['time']}').join(', ')}'
// // // // // //               ' — queue position $selectionNumber',
// // // // // //               Icons.check_circle,
// // // // // //               Colors.green,
// // // // // //             ),
// // // // // //           ],

// // // // // //           const SizedBox(height: 15),

// // // // // //           // LOCATION
// // // // // //           Row(
// // // // // //             children: [
// // // // // //               const Icon(
// // // // // //                 Icons.location_on_outlined,
// // // // // //                 size: 17,
// // // // // //                 color: primaryColor,
// // // // // //               ),
// // // // // //               const SizedBox(width: 6),
// // // // // //               Expanded(
// // // // // //                 child: Text(
// // // // // //                   location,
// // // // // //                   maxLines: 2,
// // // // // //                   overflow: TextOverflow.ellipsis,
// // // // // //                   style: const TextStyle(
// // // // // //                     fontSize: 12,
// // // // // //                     color: Colors.black54,
// // // // // //                   ),
// // // // // //                 ),
// // // // // //               ),
// // // // // //               const Icon(
// // // // // //                 Icons.near_me_outlined,
// // // // // //                 size: 15,
// // // // // //                 color: Colors.grey,
// // // // // //               ),
// // // // // //               const SizedBox(width: 4),
// // // // // //               Text(
// // // // // //                 '${distance.toStringAsFixed(2)} km',
// // // // // //                 style: const TextStyle(
// // // // // //                   fontSize: 11,
// // // // // //                   color: Colors.black54,
// // // // // //                 ),
// // // // // //               ),
// // // // // //             ],
// // // // // //           ),

// // // // // //           const SizedBox(height: 14),

// // // // // //           _buildDetailRow(
// // // // // //             Icons.school_outlined,
// // // // // //             'Grade',
// // // // // //             grade,
// // // // // //           ),

// // // // // //           _buildDetailRow(
// // // // // //             Icons.account_balance_outlined,
// // // // // //             'Institute',
// // // // // //             institute,
// // // // // //           ),

// // // // // //           _buildDetailRow(
// // // // // //             Icons.payments_outlined,
// // // // // //             'Hourly Fee',
// // // // // //             price,
// // // // // //             valueColor: primaryColor,
// // // // // //           ),

// // // // // //           const SizedBox(height: 15),

// // // // // //           // PREVIOUS TEACHERS
// // // // // //           _buildSectionHeading(
// // // // // //             Icons.person_search_outlined,
// // // // // //             'Previously Studied Under',
// // // // // //           ),

// // // // // //           const SizedBox(height: 9),

// // // // // //           if (teachers.isEmpty)
// // // // // //             _emptyDetail(
// // // // // //               'No previous teacher information provided.',
// // // // // //             )
// // // // // //           else
// // // // // //             ...teachers.map((teacher) {
// // // // // //               if (teacher is! Map) {
// // // // // //                 return const SizedBox.shrink();
// // // // // //               }

// // // // // //               final name = _displayValue(
// // // // // //                 teacher['teacher_name'],
// // // // // //                 'Unknown Teacher',
// // // // // //               );

// // // // // //               final teacherInstitute = _displayValue(
// // // // // //                 teacher['institute'],
// // // // // //               );

// // // // // //               final year = _displayValue(
// // // // // //                 teacher['study_year'],
// // // // // //               );

// // // // // //               final description = _displayValue(
// // // // // //                 teacher['description'],
// // // // // //                 '',
// // // // // //               );

// // // // // //               return Container(
// // // // // //                 width: double.infinity,
// // // // // //                 margin: const EdgeInsets.only(bottom: 7),
// // // // // //                 padding: const EdgeInsets.all(11),
// // // // // //                 decoration: BoxDecoration(
// // // // // //                   color: Colors.grey.shade50,
// // // // // //                   borderRadius: BorderRadius.circular(10),
// // // // // //                 ),
// // // // // //                 child: Column(
// // // // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // // // //                   children: [
// // // // // //                     Text(
// // // // // //                       name,
// // // // // //                       style: const TextStyle(
// // // // // //                         fontSize: 13,
// // // // // //                         fontWeight: FontWeight.bold,
// // // // // //                       ),
// // // // // //                     ),
// // // // // //                     const SizedBox(height: 4),
// // // // // //                     Text(
// // // // // //                       'Institute: $teacherInstitute',
// // // // // //                       style: const TextStyle(
// // // // // //                         fontSize: 11,
// // // // // //                         color: Colors.black54,
// // // // // //                       ),
// // // // // //                     ),
// // // // // //                     if (year != 'Not provided')
// // // // // //                       Text(
// // // // // //                         'Study year: $year',
// // // // // //                         style: const TextStyle(
// // // // // //                           fontSize: 11,
// // // // // //                           color: Colors.black54,
// // // // // //                         ),
// // // // // //                       ),
// // // // // //                     if (description.isNotEmpty)
// // // // // //                       Text(
// // // // // //                         'Details: $description',
// // // // // //                         style: const TextStyle(
// // // // // //                           fontSize: 11,
// // // // // //                           color: Colors.black54,
// // // // // //                         ),
// // // // // //                       ),
// // // // // //                   ],
// // // // // //                 ),
// // // // // //               );
// // // // // //             }),

// // // // // //           const SizedBox(height: 12),

// // // // // //           // LAB STATUS
// // // // // //           _buildSectionHeading(
// // // // // //             Icons.science_outlined,
// // // // // //             'Course Lab',
// // // // // //           ),

// // // // // //           const SizedBox(height: 8),

// // // // // //           _statusLabel(
// // // // // //             labCompleted
// // // // // //                 ? 'Lab Completed'
// // // // // //                 : 'Lab Not Completed / Not Confirmed',
// // // // // //             labCompleted
// // // // // //                 ? Icons.check_circle
// // // // // //                 : Icons.info_outline,
// // // // // //             labCompleted ? Colors.green : Colors.orange,
// // // // // //           ),

// // // // // //           const SizedBox(height: 15),

// // // // // //           // PROGRAMMING LANGUAGES
// // // // // //           _buildSectionHeading(
// // // // // //             Icons.code,
// // // // // //             'Programming Languages',
// // // // // //           ),

// // // // // //           const SizedBox(height: 8),

// // // // // //           if (languages.isEmpty)
// // // // // //             _emptyDetail(
// // // // // //               'No programming languages provided for this course.',
// // // // // //             )
// // // // // //           else
// // // // // //             Wrap(
// // // // // //               spacing: 7,
// // // // // //               runSpacing: 7,
// // // // // //               children: languages.map((language) {
// // // // // //                 final name = language is Map
// // // // // //                     ? _displayValue(
// // // // // //                         language['language_name'],
// // // // // //                         'Unknown',
// // // // // //                       )
// // // // // //                     : language.toString();

// // // // // //                 return Container(
// // // // // //                   padding: const EdgeInsets.symmetric(
// // // // // //                     horizontal: 11,
// // // // // //                     vertical: 7,
// // // // // //                   ),
// // // // // //                   decoration: BoxDecoration(
// // // // // //                     color: Colors.deepPurple.shade50,
// // // // // //                     borderRadius: BorderRadius.circular(20),
// // // // // //                   ),
// // // // // //                   child: Text(
// // // // // //                     name,
// // // // // //                     style: TextStyle(
// // // // // //                       color: Colors.deepPurple.shade700,
// // // // // //                       fontSize: 12,
// // // // // //                       fontWeight: FontWeight.w600,
// // // // // //                     ),
// // // // // //                   ),
// // // // // //                 );
// // // // // //               }).toList(),
// // // // // //             ),

// // // // // //           const SizedBox(height: 17),

// // // // // //           // AVAILABLE SLOTS
// // // // // //           _buildSectionHeading(
// // // // // //             Icons.schedule,
// // // // // //             'Available Time Slots',
// // // // // //           ),

// // // // // //           const SizedBox(height: 10),

// // // // // //           if (slots.isEmpty)
// // // // // //             _emptyDetail('No available time slots.')
// // // // // //           else
// // // // // //             ...slots.map((slot) {
// // // // // //               return _buildAvailableSlot(
// // // // // //                 tutorId: tutorId,
// // // // // //                 day: slot['day'].toString(),
// // // // // //                 time: slot['time'].toString(),
// // // // // //               );
// // // // // //             }),
// // // // // //         ],
// // // // // //       ),
// // // // // //     );
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // SECTION HEADING
// // // // // //   // ============================================================

// // // // // //   Widget _buildSectionHeading(
// // // // // //     IconData icon,
// // // // // //     String title,
// // // // // //   ) {
// // // // // //     return Row(
// // // // // //       children: [
// // // // // //         Icon(
// // // // // //           icon,
// // // // // //           color: primaryColor,
// // // // // //           size: 18,
// // // // // //         ),
// // // // // //         const SizedBox(width: 7),
// // // // // //         Text(
// // // // // //           title,
// // // // // //           style: const TextStyle(
// // // // // //             fontWeight: FontWeight.bold,
// // // // // //             fontSize: 13,
// // // // // //             color: textColor,
// // // // // //           ),
// // // // // //         ),
// // // // // //       ],
// // // // // //     );
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // DETAIL ROW
// // // // // //   // ============================================================

// // // // // //   Widget _buildDetailRow(
// // // // // //     IconData icon,
// // // // // //     String title,
// // // // // //     String value, {
// // // // // //     Color? valueColor,
// // // // // //   }) {
// // // // // //     return Container(
// // // // // //       margin: const EdgeInsets.only(bottom: 7),
// // // // // //       padding: const EdgeInsets.symmetric(
// // // // // //         horizontal: 11,
// // // // // //         vertical: 10,
// // // // // //       ),
// // // // // //       decoration: BoxDecoration(
// // // // // //         color: Colors.grey.shade50,
// // // // // //         borderRadius: BorderRadius.circular(10),
// // // // // //       ),
// // // // // //       child: Row(
// // // // // //         children: [
// // // // // //           Icon(
// // // // // //             icon,
// // // // // //             size: 18,
// // // // // //             color: primaryColor,
// // // // // //           ),
// // // // // //           const SizedBox(width: 9),
// // // // // //           SizedBox(
// // // // // //             width: 75,
// // // // // //             child: Text(
// // // // // //               title,
// // // // // //               style: const TextStyle(
// // // // // //                 fontSize: 12,
// // // // // //                 color: Colors.black54,
// // // // // //               ),
// // // // // //             ),
// // // // // //           ),
// // // // // //           const SizedBox(width: 6),
// // // // // //           Expanded(
// // // // // //             child: Text(
// // // // // //               value,
// // // // // //               textAlign: TextAlign.end,
// // // // // //               style: TextStyle(
// // // // // //                 fontSize: 12,
// // // // // //                 fontWeight: FontWeight.bold,
// // // // // //                 color: valueColor ?? textColor,
// // // // // //               ),
// // // // // //             ),
// // // // // //           ),
// // // // // //         ],
// // // // // //       ),
// // // // // //     );
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // STATUS LABEL
// // // // // //   // ============================================================

// // // // // //   Widget _statusLabel(
// // // // // //     String title,
// // // // // //     IconData icon,
// // // // // //     Color color,
// // // // // //   ) {
// // // // // //     return Container(
// // // // // //       padding: const EdgeInsets.symmetric(
// // // // // //         horizontal: 10,
// // // // // //         vertical: 7,
// // // // // //       ),
// // // // // //       decoration: BoxDecoration(
// // // // // //         color: color.withOpacity(0.09),
// // // // // //         borderRadius: BorderRadius.circular(8),
// // // // // //       ),
// // // // // //       child: Row(
// // // // // //         mainAxisSize: MainAxisSize.min,
// // // // // //         children: [
// // // // // //           Icon(icon, size: 15, color: color),
// // // // // //           const SizedBox(width: 6),
// // // // // //           Flexible(
// // // // // //             child: Text(
// // // // // //               title,
// // // // // //               style: TextStyle(
// // // // // //                 fontSize: 11,
// // // // // //                 color: color,
// // // // // //                 fontWeight: FontWeight.w600,
// // // // // //               ),
// // // // // //             ),
// // // // // //           ),
// // // // // //         ],
// // // // // //       ),
// // // // // //     );
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // EMPTY DETAIL
// // // // // //   // ============================================================

// // // // // //   Widget _emptyDetail(String message) {
// // // // // //     return Container(
// // // // // //       width: double.infinity,
// // // // // //       padding: const EdgeInsets.all(10),
// // // // // //       decoration: BoxDecoration(
// // // // // //         color: Colors.grey.shade50,
// // // // // //         borderRadius: BorderRadius.circular(9),
// // // // // //       ),
// // // // // //       child: Text(
// // // // // //         message,
// // // // // //         style: const TextStyle(
// // // // // //           fontSize: 11,
// // // // // //           color: Colors.grey,
// // // // // //         ),
// // // // // //       ),
// // // // // //     );
// // // // // //   }

// // // // // //   // ============================================================
// // // // // //   // AVAILABLE SLOT (PER TUTOR)
// // // // // //   // ============================================================

// // // // // //   Widget _buildAvailableSlot({
// // // // // //     required int? tutorId,
// // // // // //     required String day,
// // // // // //     required String time,
// // // // // //   }) {
// // // // // //     final isSelected = tutorId != null &&
// // // // // //         _isSlotSelected(tutorId, day, time);

// // // // // //     return Container(
// // // // // //       margin: const EdgeInsets.only(bottom: 8),
// // // // // //       padding: const EdgeInsets.symmetric(
// // // // // //         horizontal: 10,
// // // // // //         vertical: 9,
// // // // // //       ),
// // // // // //       decoration: BoxDecoration(
// // // // // //         color: isSelected
// // // // // //             ? Colors.teal.shade50
// // // // // //             : Colors.grey.shade50,
// // // // // //         borderRadius: BorderRadius.circular(11),
// // // // // //         border: Border.all(
// // // // // //           color: isSelected
// // // // // //               ? primaryColor
// // // // // //               : Colors.grey.shade200,
// // // // // //         ),
// // // // // //       ),
// // // // // //       child: Row(
// // // // // //         children: [
// // // // // //           const Icon(
// // // // // //             Icons.calendar_today_outlined,
// // // // // //             size: 15,
// // // // // //             color: primaryColor,
// // // // // //           ),
// // // // // //           const SizedBox(width: 7),
// // // // // //           Expanded(
// // // // // //             flex: 3,
// // // // // //             child: Text(
// // // // // //               day,
// // // // // //               style: const TextStyle(
// // // // // //                 fontSize: 12,
// // // // // //                 fontWeight: FontWeight.w600,
// // // // // //               ),
// // // // // //             ),
// // // // // //           ),
// // // // // //           const Icon(
// // // // // //             Icons.access_time,
// // // // // //             size: 15,
// // // // // //             color: primaryColor,
// // // // // //           ),
// // // // // //           const SizedBox(width: 6),
// // // // // //           Expanded(
// // // // // //             flex: 4,
// // // // // //             child: Text(
// // // // // //               time,
// // // // // //               style: const TextStyle(
// // // // // //                 fontSize: 11,
// // // // // //                 fontWeight: FontWeight.w600,
// // // // // //               ),
// // // // // //             ),
// // // // // //           ),
// // // // // //           const SizedBox(width: 5),
// // // // // //           SizedBox(
// // // // // //             height: 34,
// // // // // //             child: ElevatedButton(
// // // // // //               onPressed: tutorId == null
// // // // // //                   ? null
// // // // // //                   : () => _toggleSlot(tutorId, day, time),
// // // // // //               style: ElevatedButton.styleFrom(
// // // // // //                 backgroundColor: isSelected
// // // // // //                     ? darkPrimaryColor
// // // // // //                     : primaryColor,
// // // // // //                 foregroundColor: Colors.white,
// // // // // //                 elevation: 0,
// // // // // //                 padding: const EdgeInsets.symmetric(
// // // // // //                   horizontal: 11,
// // // // // //                 ),
// // // // // //                 shape: RoundedRectangleBorder(
// // // // // //                   borderRadius: BorderRadius.circular(8),
// // // // // //                 ),
// // // // // //               ),
// // // // // //               child: Text(
// // // // // //                 isSelected ? 'Selected' : 'Select',
// // // // // //                 style: const TextStyle(fontSize: 10),
// // // // // //               ),
// // // // // //             ),
// // // // // //           ),
// // // // // //         ],
// // // // // //       ),
// // // // // //     );
// // // // // //   }
// // // // // // }