import 'package:flutter/material.dart';
import 'package:house_of_tutor/CompareWidgets.dart';
import 'package:house_of_tutor/FavouriteTutorWidgets.dart';
import 'package:house_of_tutor/MapLocationScreen.dart';
import 'package:house_of_tutor/TutorDashboard.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:latlong2/latlong.dart';

// =============================================================
// THIS FILE CONTAINS TWO SCREENS
//
// 1) TutorMyProfile  -> the LOGGED-IN TUTOR's own profile
//                       (view + edit). Used from the Tutor drawer.
//                       GET /api/Tutor/my-profile
//                       PUT /api/Tutor/edit-profile
//
// 2) TutorProfile    -> a tutor's profile as seen by a STUDENT
//                       (opened from Compare Tutors / favourites).
//                       GET /api/Student/tutor-profile/{tutorId}
//
// TutorMyProfile.dart is no longer needed: delete that file and
// import this file (TutorProfile.dart) instead.
// =============================================================

// =============================================================
// 1) TUTOR MY PROFILE (own profile)
// =============================================================

class TutorMyProfile extends StatefulWidget {
  const TutorMyProfile({super.key});

  @override
  State<TutorMyProfile> createState() => _TutorMyProfileState();
}

class _TutorMyProfileState extends State<TutorMyProfile> {
  // ============================================================
  // THEME
  // ============================================================

  final Color mainColor = const Color(0xff1E8E7E);
  final Color backgroundColor = const Color(0xffF4F6F8);

  // ============================================================
  // STATE
  // ============================================================

  bool isLoading = true;
  bool isSaving = false;

  Map<String, dynamic> profileData = <String, dynamic>{};

  String errorMessage = '';

  // ============================================================
  // INIT
  // ============================================================

  @override
  void initState() {
    super.initState();
    fetchTutorProfile();
  }

  // ============================================================
  // BACK
  //
  // Goes to the previous screen. If there is no previous screen
  // (screen was opened with pushReplacement) go to the dashboard
  // so the user is never stuck on a black screen.
  // ============================================================

  void _goBack() {
    final navigator = Navigator.of(context);

    if (navigator.canPop()) {
      navigator.pop();
      return;
    }

    navigator.pushReplacement(
      MaterialPageRoute(builder: (_) => const TutorDashboard()),
    );
  }

  // ============================================================
  // GET TUTOR PROFILE API
  // GET /api/Tutor/my-profile
  // ============================================================

  Future<void> fetchTutorProfile({bool showLoader = true}) async {
    if (showLoader && mounted) {
      setState(() {
        isLoading = true;
        errorMessage = '';
      });
    }

    try {
      final response = await ApiClient.get(
        '/api/Tutor/my-profile',
      );

      final data = await ApiClient.decodeJson(response);

      if (!mounted) return;

      if (response.statusCode == 200) {
        if (data is Map) {
          final dynamic profile = data['data'] is Map ? data['data'] : data;

          setState(() {
            profileData = Map<String, dynamic>.from(profile as Map);
            isLoading = false;
            errorMessage = '';
          });
        } else {
          setState(() {
            isLoading = false;
            errorMessage = 'Invalid profile response from server.';
          });
        }
      } else {
        setState(() {
          isLoading = false;
          errorMessage = data is Map
              ? (data['message'] ?? 'Failed to load profile').toString()
              : 'Failed to load profile';
        });
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
        errorMessage = 'Unable to connect to server. Please try again.';
      });
    }
  }

  // ============================================================
  // EXTENDED TEACHING RADIUS
  //
  // "I Also Teach Outside My Radius" (Visiting tutors only).
  //  - OFF: normal radius only, normal fee.
  //  - ON : a "Maximum Extended Radius (KM)" greater than the
  //         normal radius is required. Students outside the
  //         normal radius but within the extended radius are
  //         charged DOUBLE the normal teaching fee.
  // All radius values are validated again on the backend.
  // ============================================================

  bool get _isVisitingTutor =>
      (profileData['teaching_mode'] ?? '').toString().trim().toLowerCase() ==
      'visiting';

  bool get _teachOutsideRadius =>
      profileData['teach_outside_radius'] == true ||
      profileData['accept_outside_radius'] == true;

  /// Parses a whole number from any backend value.
  /// The API returns maximum_extended_radius as a JSON double
  /// (e.g. 15.0), so int.tryParse(value.toString()) alone would
  /// always fail on "15.0". This accepts 15, 15.0, "15" and "15.0".
  static int? _wholeInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) {
      if (value.isNaN || value.isInfinite) return null;
      return value.round();
    }
    final String text = value.toString().trim();
    if (text.isEmpty) return null;
    final int? direct = int.tryParse(text);
    if (direct != null) return direct;
    final double? asDouble = double.tryParse(text);
    if (asDouble == null || asDouble.isNaN || asDouble.isInfinite) {
      return null;
    }
    return asDouble.round();
  }

  /// Whole-number text for display / text fields ("15.0" -> "15").
  String _wholeIntText(dynamic value) {
    final int? parsed = _wholeInt(value);
    return parsed == null ? '' : parsed.toString();
  }

  String get _maximumExtendedRadiusText {
    return _wholeIntText(profileData['maximum_extended_radius']);
  }

  Future<void> _setOutsideRadiusTeaching(bool enabled) async {
    if (isSaving) return;

    if (!enabled) {
      // Turning the option off needs no extra input.
      await _callOutsideRadiusSetting(false, null);
      return;
    }

    // Turning the option on requires the Maximum Extended Radius.
    final int? normalRadius = _wholeInt(profileData['radius']);

    if (normalRadius == null || normalRadius <= 0) {
      showMessage(
        'Set your normal teaching radius first (Edit Profile), '
        'then enable this option.',
        isError: true,
      );
      return;
    }

    final double? extendedRadius =
        await _askMaximumExtendedRadius(normalRadius);

    if (extendedRadius == null) return; // cancelled

    await _callOutsideRadiusSetting(true, extendedRadius);
  }

  /// Dialog asking for the Maximum Extended Radius (KM).
  /// Returns null when cancelled. Validated: whole number and
  /// GREATER than the normal radius.
  ///
  /// The dialog is a StatefulWidget that OWNS its TextEditingController
  /// and disposes it in its own dispose() method. Disposing the
  /// controller right after `await showDialog(...)` (the previous code)
  /// caused "A TextEditingController was used after being disposed"
  /// (red screen) while the dialog was still animating closed.
  Future<double?> _askMaximumExtendedRadius(int normalRadius) async {
    final double? result = await showDialog<double>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return _ExtendedRadiusDialog(
          normalRadius: normalRadius,
          initialText: _maximumExtendedRadiusText,
          mainColor: mainColor,
        );
      },
    );

    return result;
  }

  Future<void> _callOutsideRadiusSetting(
    bool enabled,
    double? maximumExtendedRadius,
  ) async {
    if (!mounted || isSaving) return;
    setState(() => isSaving = true);
    try {
      final response = await ApiClient.put(
        '/api/Tutor/outside-radius-setting',
        {
          'acceptOutsideRadius': enabled,
          'maximumExtendedRadius': maximumExtendedRadius,
        },
      );
      final data = await ApiClient.decodeJson(response);
      if (!mounted) return;
      if (response.statusCode == 200) {
        setState(() {
          profileData['accept_outside_radius'] = enabled;
          profileData['accepts_outside_radius'] = enabled;
          profileData['teach_outside_radius'] = enabled;
          profileData['maximum_extended_radius'] = enabled
              ? (data is Map && data['maximum_extended_radius'] != null
                  ? _wholeInt(data['maximum_extended_radius'])
                  : maximumExtendedRadius?.round())
              : null;
          isSaving = false;
        });
        showMessage(enabled
            ? 'Extended-radius teaching enabled. Double fee applies '
                'outside your normal radius.'
            : 'Extended-radius teaching disabled. Normal fee applies.');
      } else {
        setState(() => isSaving = false);
        showMessage(data is Map ? (data['message'] ?? 'Could not update setting.').toString() : 'Could not update setting.', isError: true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => isSaving = false);
      showMessage('Unable to update the setting. Please try again.', isError: true);
    }
  }

  // ============================================================
  // PUT EDIT PROFILE API
  // PUT /api/Tutor/edit-profile
  // ============================================================

  Future<bool> updateTutorProfile({
    required String fullName,
    required String phone,
    required String cnic,
    required String qualification,
    required String experience,
    required String radius,
    required String location,
    required String latitude,
    required String longitude,
    required bool teachOutsideRadius,
    required String maximumExtendedRadius,
  }) async {
    if (!mounted || isSaving) return false;

    setState(() {
      isSaving = true;
    });

    try {
      final String latText = latitude.trim();
      final String lngText = longitude.trim();

      final double? lat = latText.isEmpty ? null : double.tryParse(latText);
      final double? lng = lngText.isEmpty ? null : double.tryParse(lngText);

      if (latText.isNotEmpty && lat == null) {
        showMessage('Please enter a valid latitude.', isError: true);
        return false;
      }

      if (lngText.isNotEmpty && lng == null) {
        showMessage('Please enter a valid longitude.', isError: true);
        return false;
      }

      // Latitude and longitude must be entered together, or both empty.
      if ((lat == null) != (lng == null)) {
        showMessage(
          'Enter both latitude and longitude, or leave both empty.',
          isError: true,
        );
        return false;
      }

      final String experienceText = experience.trim();
      final int? experienceYears =
          experienceText.isEmpty ? null : int.tryParse(experienceText);

      if (experienceText.isNotEmpty && experienceYears == null) {
        showMessage(
          'Experience must be a whole number of years.',
          isError: true,
        );
        return false;
      }

      final String radiusText = radius.trim();
      // Accepts "5" and "5.0" (backend values can arrive as JSON doubles).
      final int? radiusKm =
          radiusText.isEmpty ? null : _wholeInt(radiusText);

      if (radiusText.isNotEmpty && radiusKm == null) {
        showMessage('Travel radius must be a whole number.', isError: true);
        return false;
      }

      // ----------------------------------------------------------
      // EXTENDED TEACHING RADIUS VALIDATION
      // (the backend validates everything again, server-side)
      // ----------------------------------------------------------

      int? maximumExtendedRadiusKm;
      final bool visiting = _isVisitingTutor;

      if (visiting && teachOutsideRadius) {
        final String extendedText = maximumExtendedRadius.trim();

        if (extendedText.isEmpty) {
          showMessage(
            'Enter the Maximum Extended Radius (KM), or uncheck '
            '"I Also Teach Outside My Radius".',
            isError: true,
          );
          return false;
        }

        // Accepts "15" and "15.0" (the API returns JSON doubles).
        maximumExtendedRadiusKm = _wholeInt(extendedText);

        if (maximumExtendedRadiusKm == null) {
          showMessage(
            'Maximum Extended Radius must be a whole number.',
            isError: true,
          );
          return false;
        }

        if (radiusKm == null || radiusKm <= 0) {
          showMessage(
            'Enter your normal teaching radius before enabling '
            'extended-radius teaching.',
            isError: true,
          );
          return false;
        }

        if (maximumExtendedRadiusKm <= radiusKm) {
          showMessage(
            'Maximum Extended Radius must be greater than your '
            'normal radius ($radiusKm KM).',
            isError: true,
          );
          return false;
        }
      }

      final Map<String, dynamic> requestBody = {
        'fullName': fullName.trim(),
        'phone': phone.trim(),
        'cnic': cnic.trim().isEmpty ? null : cnic.trim(),
        'qualification':
            qualification.trim().isEmpty ? null : qualification.trim(),
        'experience': experienceYears,
        'radius': radiusKm,
        'location': location.trim().isEmpty ? null : location.trim(),
        'latitude': lat,
        'longitude': lng,

        // EXTENDED TEACHING RADIUS (Visiting tutors only)
        'teachOutsideRadius': visiting && teachOutsideRadius,
        'maximumExtendedRadius':
            visiting && teachOutsideRadius ? maximumExtendedRadiusKm : null,
      };

      debugPrint('Updating tutor profile...');
      final response = await ApiClient.put(
        '/api/Tutor/edit-profile',
        requestBody,
      );

      debugPrint('TUTOR PROFILE UPDATE STATUS: ${response.statusCode}');
      debugPrint('TUTOR PROFILE UPDATE BODY: ${response.body}');

      final decoded = await ApiClient.decodeJson(response);

      if (!mounted) return false;

      if (response.statusCode == 200) {
        Map<String, dynamic> serverValues = <String, dynamic>{};

        if (decoded is Map) {
          final dynamic responseData =
              decoded['data'] is Map ? decoded['data'] : decoded;

          if (responseData is Map) {
            serverValues = Map<String, dynamic>.from(responseData);
            serverValues.remove('message');
          }
        }

        setState(() {
          // Merge instead of replacing the complete profile.
          profileData = {
            ...profileData,
            ...serverValues,
          };
        });

        return true;
      }

      final String message = decoded is Map
          ? (decoded['message'] ??
                  decoded['title'] ??
                  'Failed to update profile')
              .toString()
          : 'Failed to update profile (HTTP ${response.statusCode}).';

      showMessage(message, isError: true);
      return false;
    } catch (e, stackTrace) {
      debugPrint('TUTOR PROFILE UPDATE ERROR: $e');
      debugPrintStack(stackTrace: stackTrace);

      showMessage(
        'Unable to update profile. Please try again.',
        isError: true,
      );
      return false;
    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  // ============================================================
  // SNACKBAR
  // ============================================================

  void showMessage(String message, {bool isError = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : mainColor,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  // ============================================================
  // HELPERS
  // ============================================================

  String get initials {
    final name = (profileData['full_name'] ?? '').toString().trim();

    if (name.isEmpty) return 'T';

    final parts = name.split(' ').where((e) => e.isNotEmpty).toList();

    return parts.take(2).map((e) => e[0]).join().toUpperCase();
  }

  String getValue(String key) {
    final value = profileData[key];

    if (value == null || value.toString().trim().isEmpty) {
      return 'Not provided';
    }

    return value.toString();
  }

  // ============================================================
  // OPEN EDIT PROFILE DIALOG
  // ============================================================

  Future<void> openEditProfile() async {
    final bool? updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return _EditTutorProfileDialog(
          profileData: profileData,
          mainColor: mainColor,
          onSave: updateTutorProfile,
          onError: (message) => showMessage(message, isError: true),
        );
      },
    );

    if (updated == true && mounted) {
      showMessage('Profile updated successfully!');
    }
  }

  // ============================================================
  // UI BUILDING BLOCKS
  // ============================================================

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.grey.shade100,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.035),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(left: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
              color: Color(0xff333333),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String value,
  }) {
    return Row(
      children: [
        Container(
          height: 43,
          width: 43,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            color: iconColor,
            size: 21,
          ),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.grey.shade500,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xff333333),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // ERROR VIEW
  // ============================================================

  Widget _buildErrorView() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: Colors.red.shade300,
            ),
            const SizedBox(height: 14),
            Text(
              errorMessage.isEmpty
                  ? 'Unable to load your profile.'
                  : errorMessage,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: Colors.grey.shade600,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: mainColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => fetchTutorProfile(),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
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
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xff333333)),
          onPressed: _goBack,
        ),
        title: const Text(
          'My Profile',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Color(0xff333333),
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Edit profile',
            icon: Icon(Icons.edit_rounded, color: mainColor),
            onPressed: isLoading ? null : openEditProfile,
          ),
          const SizedBox(width: 4),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: Color(0xFFE7EDF2)),
        ),
      ),
      body: isLoading
          ? Center(
              child: CircularProgressIndicator(color: mainColor),
            )
          : (errorMessage.isNotEmpty || profileData.isEmpty)
              ? _buildErrorView()
              : RefreshIndicator(
                  color: mainColor,
                  onRefresh: () => fetchTutorProfile(showLoader: false),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ---- HEADER CARD ----
                        _card(
                          child: Row(
                            children: [
                              Container(
                                height: 64,
                                width: 64,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE8F5F2),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Center(
                                  child: Text(
                                    initials,
                                    style: TextStyle(
                                      fontSize: 23,
                                      fontWeight: FontWeight.bold,
                                      color: mainColor,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 15),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      getValue('full_name'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xff333333),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      getValue('email'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE8F5F2),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        getValue('teaching_mode'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: mainColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 22),

                        _sectionTitle(
                          'PROFESSIONAL DETAILS',
                          'Qualification, experience and travel radius.',
                        ),
                        const SizedBox(height: 12),

                        _card(
                          child: Column(
                            children: [
                              _infoRow(
                                icon: Icons.school_outlined,
                                iconColor: mainColor,
                                iconBg: const Color(0xFFE8F5F2),
                                title: 'Qualification',
                                value: getValue('qualification'),
                              ),
                              const SizedBox(height: 15),
                              Divider(color: Colors.grey.shade100, height: 1),
                              const SizedBox(height: 15),
                              _infoRow(
                                icon: Icons.workspace_premium_outlined,
                                iconColor: const Color(0xFFB45309),
                                iconBg: const Color(0xFFFFF4E5),
                                title: 'Experience',
                                value: getValue('experience') == 'Not provided'
                                    ? 'Not provided'
                                    : '${getValue('experience')} years',
                              ),
                              const SizedBox(height: 15),
                              Divider(color: Colors.grey.shade100, height: 1),
                              const SizedBox(height: 15),
                              _infoRow(
                                icon: Icons.social_distance_outlined,
                                iconColor: const Color(0xFF2563EB),
                                iconBg: const Color(0xFFE7F0FF),
                                title: 'Travel radius',
                                value: getValue('radius') == 'Not provided'
                                    ? 'Not provided'
                                    : '${getValue('radius')} km',
                              ),
                              if (_isVisitingTutor) ...[
                                const SizedBox(height: 15),
                                Divider(color: Colors.grey.shade100, height: 1),
                                const SizedBox(height: 15),
                                _infoRow(
                                  icon: Icons.bolt_outlined,
                                  iconColor: const Color(0xFFB45309),
                                  iconBg: const Color(0xFFFFF4E5),
                                  title: 'Extended teaching radius',
                                  value: !_teachOutsideRadius
                                      ? 'Off — normal radius only, normal fee'
                                      : (_maximumExtendedRadiusText.isEmpty
                                          ? 'Enabled'
                                          : 'Up to $_maximumExtendedRadiusText km '
                                              '(double fee beyond '
                                              '${getValue('radius')} km)'),
                                ),
                              ],
                            ],
                          ),
                        ),

                        const SizedBox(height: 22),

                        if (_isVisitingTutor) ...[
                          _card(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SwitchListTile.adaptive(
                                  contentPadding: EdgeInsets.zero,
                                  activeColor: mainColor,
                                  value: _teachOutsideRadius,
                                  onChanged:
                                      isSaving ? null : _setOutsideRadiusTeaching,
                                  title: const Text(
                                    'I Also Teach Outside My Radius',
                                    style: TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  subtitle: const Text(
                                    'Students beyond your normal radius can find you '
                                    'through Urgent Tutor Search, up to your maximum '
                                    'extended radius. You agree to charge DOUBLE your '
                                    'normal teaching fee for those students. Within '
                                    'your normal radius the normal fee always applies.',
                                  ),
                                ),
                                if (_teachOutsideRadius) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE8F5F2),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.social_distance_outlined,
                                          size: 18,
                                          color: mainColor,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            _maximumExtendedRadiusText.isEmpty
                                                ? 'Maximum extended radius: not set'
                                                : 'Maximum extended radius: '
                                                    '$_maximumExtendedRadiusText km — '
                                                    'double fee beyond '
                                                    '${getValue('radius')} km',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: mainColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 22),
                        ],

                        _sectionTitle(
                          'CONTACT DETAILS',
                          'Phone and national identity number.',
                        ),
                        const SizedBox(height: 12),

                        _card(
                          child: Column(
                            children: [
                              _infoRow(
                                icon: Icons.phone_outlined,
                                iconColor: mainColor,
                                iconBg: const Color(0xFFE8F5F2),
                                title: 'Phone',
                                value: getValue('phone'),
                              ),
                              const SizedBox(height: 15),
                              Divider(color: Colors.grey.shade100, height: 1),
                              const SizedBox(height: 15),
                              _infoRow(
                                icon: Icons.badge_outlined,
                                iconColor: const Color(0xFF7C3AED),
                                iconBg: const Color(0xFFF1E9FF),
                                title: 'CNIC / National ID',
                                value: getValue('cnic'),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 22),

                        _sectionTitle(
                          'LOCATION',
                          'Area served for visiting classes.',
                        ),
                        const SizedBox(height: 12),

                        _card(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _infoRow(
                                icon: Icons.location_on_outlined,
                                iconColor: const Color(0xFFDC2626),
                                iconBg: const Color(0xFFFDE8E8),
                                title: 'Location',
                                value: getValue('location'),
                              ),
                              const SizedBox(height: 15),
                              Divider(color: Colors.grey.shade100, height: 1),
                              const SizedBox(height: 15),
                              Row(
                                children: [
                                  Expanded(
                                    child: _coordinateBox(
                                      title: 'Latitude',
                                      value: getValue('latitude'),
                                      icon: Icons.my_location_outlined,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _coordinateBox(
                                      title: 'Longitude',
                                      value: getValue('longitude'),
                                      icon: Icons.explore_outlined,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 22),

                        // ---- EDIT BUTTON ----
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: mainColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                vertical: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                            ),
                            onPressed: isSaving ? null : openEditProfile,
                            icon: const Icon(Icons.edit_rounded, size: 19),
                            label: const Text(
                              'Edit Profile',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _coordinateBox({
    required String title,
    required String value,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: Colors.grey.shade200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                color: mainColor,
                size: 16,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Color(0xff333333),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// MAXIMUM EXTENDED RADIUS DIALOG
//
// StatefulWidget that OWNS its TextEditingController and disposes
// it inside its own dispose() - never while the dialog route is
// still animating closed. This prevents the red error screen
// ("A TextEditingController was used after being disposed").
//
// Pops with the entered radius (double) on Enable, or null on
// Cancel. Validation: whole number, GREATER than the normal radius.
// ============================================================

class _ExtendedRadiusDialog extends StatefulWidget {
  final int normalRadius;
  final String initialText;
  final Color mainColor;

  const _ExtendedRadiusDialog({
    required this.normalRadius,
    required this.initialText,
    required this.mainColor,
  });

  @override
  State<_ExtendedRadiusDialog> createState() => _ExtendedRadiusDialogState();
}

class _ExtendedRadiusDialogState extends State<_ExtendedRadiusDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    // Safe: called only after the dialog route is fully removed.
    _controller.dispose();
    super.dispose();
  }

  int? _parseWhole(String text) {
    final String trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    final int? direct = int.tryParse(trimmed);
    if (direct != null) return direct;
    final double? asDouble = double.tryParse(trimmed);
    if (asDouble == null || asDouble.isNaN || asDouble.isInfinite) {
      return null;
    }
    return asDouble.round();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      title: const Text(
        'Maximum Extended Radius',
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your normal teaching radius is ${widget.normalRadius} KM. '
              'Enter the maximum extended radius (KM) — it must be '
              'greater than ${widget.normalRadius} KM.',
              style: const TextStyle(
                fontSize: 12.5,
                color: Colors.black54,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Maximum Extended Radius (KM)',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              validator: (value) {
                final int? parsed = _parseWhole(value ?? '');
                if (parsed == null) {
                  return 'Enter a whole number';
                }
                if (parsed <= widget.normalRadius) {
                  return 'Must be greater than your normal radius '
                      '(${widget.normalRadius} KM)';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4E5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'By enabling this option you agree to charge DOUBLE '
                'your normal teaching fee for students located '
                'outside your normal radius but within your '
                'extended radius. Within your normal radius the '
                'normal fee always applies.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF92400E),
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: widget.mainColor,
            foregroundColor: Colors.white,
          ),
          onPressed: () {
            if (_formKey.currentState?.validate() != true) return;
            final int? parsed = _parseWhole(_controller.text);
            if (parsed == null) return;
            Navigator.of(context).pop(parsed.toDouble());
          },
          child: const Text('Enable'),
        ),
      ],
    );
  }
}

// ============================================================
// EDIT PROFILE DIALOG
//
// OVERFLOW FIX:
// The old dialog added MediaQuery.viewInsets.bottom (keyboard height)
// to its own padding. Flutter's Dialog ALREADY shrinks itself for the
// keyboard, so the keyboard height was counted twice and the content
// overflowed ("BOTTOM OVERFLOWED BY ... PIXELS") when a text field was
// focused. The extra padding is removed and the form area is a
// scrollable Expanded, so it fits any screen / keyboard height.
// ============================================================

typedef _TutorSaveCallback = Future<bool> Function({
  required String fullName,
  required String phone,
  required String cnic,
  required String qualification,
  required String experience,
  required String radius,
  required String location,
  required String latitude,
  required String longitude,
  required bool teachOutsideRadius,
  required String maximumExtendedRadius,
});

class _EditTutorProfileDialog extends StatefulWidget {
  final Map<String, dynamic> profileData;
  final Color mainColor;
  final _TutorSaveCallback onSave;
  final void Function(String message) onError;

  const _EditTutorProfileDialog({
    required this.profileData,
    required this.mainColor,
    required this.onSave,
    required this.onError,
  });

  @override
  State<_EditTutorProfileDialog> createState() =>
      _EditTutorProfileDialogState();
}

class _EditTutorProfileDialogState extends State<_EditTutorProfileDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _cnicController;
  late final TextEditingController _qualificationController;
  late final TextEditingController _experienceController;
  late final TextEditingController _radiusController;
  late final TextEditingController _locationController;
  late final TextEditingController _latitudeController;
  late final TextEditingController _longitudeController;

  // EXTENDED TEACHING RADIUS (Visiting tutors only)
  late final TextEditingController _extendedRadiusController;
  late bool _teachOutsideRadius;
  late final bool _isVisitingTutor;

  bool _saving = false;

  Color get _mainColor => widget.mainColor;

  @override
  void initState() {
    super.initState();

    final data = widget.profileData;

    _nameController =
        TextEditingController(text: data['full_name']?.toString() ?? '');
    _phoneController =
        TextEditingController(text: data['phone']?.toString() ?? '');
    _cnicController =
        TextEditingController(text: data['cnic']?.toString() ?? '');
    _qualificationController =
        TextEditingController(text: data['qualification']?.toString() ?? '');
    _experienceController =
        TextEditingController(text: data['experience']?.toString() ?? '');
    _radiusController =
        TextEditingController(text: data['radius']?.toString() ?? '');
    _locationController =
        TextEditingController(text: data['location']?.toString() ?? '');
    _latitudeController =
        TextEditingController(text: data['latitude']?.toString() ?? '');
    _longitudeController =
        TextEditingController(text: data['longitude']?.toString() ?? '');

    // EXTENDED TEACHING RADIUS (Visiting tutors only)
    _isVisitingTutor = (data['teaching_mode'] ?? '')
            .toString()
            .trim()
            .toLowerCase() ==
        'visiting';
    _teachOutsideRadius = data['teach_outside_radius'] == true ||
        data['accept_outside_radius'] == true;
    _extendedRadiusController = TextEditingController(
      // Whole-number text: the API returns JSON doubles ("15.0"),
      // the field must show and validate "15".
      text: _wholeIntText(data['maximum_extended_radius']),
    );
  }

  /// Parses a whole number from 15, 15.0, "15" or "15.0".
  static int? _wholeInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) {
      if (value.isNaN || value.isInfinite) return null;
      return value.round();
    }
    final String text = value.toString().trim();
    if (text.isEmpty) return null;
    final int? direct = int.tryParse(text);
    if (direct != null) return direct;
    final double? asDouble = double.tryParse(text);
    if (asDouble == null || asDouble.isNaN || asDouble.isInfinite) {
      return null;
    }
    return asDouble.round();
  }

  static String _wholeIntText(dynamic value) {
    final int? parsed = _wholeInt(value);
    return parsed == null ? '' : parsed.toString();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _cnicController.dispose();
    _qualificationController.dispose();
    _experienceController.dispose();
    _radiusController.dispose();
    _locationController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    _extendedRadiusController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final lat = _latitudeController.text.trim();
    final lng = _longitudeController.text.trim();

    // Latitude and longitude must be entered together, or both empty.
    if (lat.isEmpty != lng.isEmpty) {
      widget.onError(
        'Enter both latitude and longitude, or leave both empty.',
      );
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() => _saving = true);

    final success = await widget.onSave(
      fullName: _nameController.text,
      phone: _phoneController.text,
      cnic: _cnicController.text,
      qualification: _qualificationController.text,
      experience: _experienceController.text,
      radius: _radiusController.text,
      location: _locationController.text,
      latitude: lat,
      longitude: lng,
      teachOutsideRadius: _isVisitingTutor && _teachOutsideRadius,
      maximumExtendedRadius: _extendedRadiusController.text,
    );

    if (!mounted) return;

    setState(() => _saving = false);

    if (success) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _pickOnMap() async {
    final double? lat = double.tryParse(_latitudeController.text.trim());
    final double? lng = double.tryParse(_longitudeController.text.trim());

    final LatLng? picked = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute(
        builder: (_) => MapLocationScreen(
          initialLocation:
              lat != null && lng != null ? LatLng(lat, lng) : null,
        ),
      ),
    );

    if (picked == null || !mounted) return;

    setState(() {
      _latitudeController.text = picked.latitude.toStringAsFixed(6);
      _longitudeController.text = picked.longitude.toStringAsFixed(6);
    });

    // Save stays disabled until the place name arrives.
    setState(() => _saving = true);
    final String? address = await addressFor(picked);
    if (!mounted) return;
    setState(() => _saving = false);

    if (address == null) {
      widget.onError(
        'Could not find the place name. Please type the City / Location.',
      );
    } else {
      _locationController.text = address;
    }
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: TextStyle(
        color: _mainColor,
        fontSize: 11,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.2,
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    bool requiredField = false,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textCapitalization: TextCapitalization.words,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(
          icon,
          size: 19,
          color: _mainColor,
        ),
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
          borderSide: BorderSide(color: _mainColor, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        labelStyle: TextStyle(
          color: Colors.grey.shade600,
          fontSize: 13,
        ),
        suffixIcon: requiredField
            ? Icon(
                Icons.star_rate_rounded,
                size: 13,
                color: Colors.red.shade400,
              )
            : null,
      ),
      validator: validator ??
          (requiredField
              ? (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'This field is required';
                  }
                  return null;
                }
              : null),
    );
  }

  String? _intValidator(String? value) {
    final text = value?.trim() ?? '';

    if (text.isEmpty) return null;

    // Accepts "5" and "5.0".
    final int? parsed = _wholeInt(text);

    if (parsed == null) return 'Enter a whole number';

    if (parsed < 0) return 'Cannot be negative';

    return null;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: Dialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 480,
            maxHeight: MediaQuery.sizeOf(context).height * 0.88,
          ),
          // NOTE: no keyboard padding here. Dialog already handles it.
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  // ---- TITLE ----
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Edit Profile',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: _mainColor,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed:
                            _saving ? null : () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),

                  const SizedBox(height: 4),

                  // ---- SCROLLABLE FORM ----
                  Expanded(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.only(top: 6, bottom: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _sectionTitle('PERSONAL INFORMATION'),
                          const SizedBox(height: 12),

                          _field(
                            controller: _nameController,
                            label: 'Full Name',
                            icon: Icons.person_outline,
                            requiredField: true,
                          ),
                          const SizedBox(height: 14),

                          _field(
                            controller: _phoneController,
                            label: 'Phone',
                            icon: Icons.phone_outlined,
                            requiredField: true,
                            keyboardType: TextInputType.phone,
                          ),
                          const SizedBox(height: 14),

                          _field(
                            controller: _cnicController,
                            label: 'CNIC / National ID',
                            icon: Icons.badge_outlined,
                            keyboardType: TextInputType.number,
                          ),

                          const SizedBox(height: 22),

                          _sectionTitle('PROFESSIONAL INFORMATION'),
                          const SizedBox(height: 12),

                          _field(
                            controller: _qualificationController,
                            label: 'Qualification',
                            icon: Icons.school_outlined,
                          ),
                          const SizedBox(height: 14),

                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _field(
                                  controller: _experienceController,
                                  label: 'Experience (yrs)',
                                  icon: Icons.workspace_premium_outlined,
                                  keyboardType: TextInputType.number,
                                  validator: _intValidator,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _field(
                                  controller: _radiusController,
                                  label: 'Radius (km)',
                                  icon: Icons.social_distance_outlined,
                                  keyboardType: TextInputType.number,
                                  validator: _intValidator,
                                ),
                              ),
                            ],
                          ),

                          // EXTENDED TEACHING RADIUS (Visiting tutors only)
                          if (_isVisitingTutor) ...[
                            const SizedBox(height: 10),
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              activeColor: _mainColor,
                              value: _teachOutsideRadius,
                              onChanged: _saving
                                  ? null
                                  : (value) {
                                      setState(() {
                                        _teachOutsideRadius = value ?? false;
                                        if (!_teachOutsideRadius) {
                                          _extendedRadiusController.clear();
                                        }
                                      });
                                    },
                              title: const Text(
                                'I Also Teach Outside My Radius',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: const Text(
                                'Students outside your normal radius but within '
                                'your extended radius can book you through Urgent '
                                'Tutor Search and are charged DOUBLE your normal '
                                'teaching fee.',
                                style: TextStyle(fontSize: 11.5),
                              ),
                            ),
                            if (_teachOutsideRadius) ...[
                              const SizedBox(height: 8),
                              _field(
                                controller: _extendedRadiusController,
                                label: 'Maximum Extended Radius (KM)',
                                icon: Icons.bolt_outlined,
                                keyboardType: TextInputType.number,
                                validator: (value) {
                                  final text = value?.trim() ?? '';
                                  final int? parsed = _wholeInt(text);
                                  if (text.isEmpty || parsed == null) {
                                    return 'Enter a whole number';
                                  }
                                  final int? normalRadius =
                                      _wholeInt(_radiusController.text);
                                  if (normalRadius == null ||
                                      normalRadius <= 0) {
                                    return 'Enter your normal radius first';
                                  }
                                  if (parsed <= normalRadius) {
                                    return 'Must be greater than your normal '
                                        'radius ($normalRadius KM)';
                                  }
                                  return null;
                                },
                              ),
                            ],
                          ],

                          const SizedBox(height: 22),

                          _sectionTitle('LOCATION INFORMATION'),
                          const SizedBox(height: 12),

                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _saving ? null : _pickOnMap,
                              icon:
                                  Icon(Icons.map_outlined, color: _mainColor),
                              label: Text(
                                'Pick Location on Map',
                                style: TextStyle(
                                  color: _mainColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                side: BorderSide(
                                  color: _mainColor.withValues(alpha: 0.4),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          _field(
                            controller: _locationController,
                            label: 'Location (area / city)',
                            icon: Icons.location_on_outlined,
                          ),
                          const SizedBox(height: 14),

                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _field(
                                  controller: _latitudeController,
                                  label: 'Latitude',
                                  icon: Icons.my_location_outlined,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _field(
                                  controller: _longitudeController,
                                  label: 'Longitude',
                                  icon: Icons.explore_outlined,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // ---- ACTIONS ----
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _saving
                              ? null
                              : () => Navigator.of(context).pop(),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            side: BorderSide(color: Colors.grey.shade300),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Color(0xff333333),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _saving ? null : _submit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _mainColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'Save Changes',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================
// 2) TUTOR PROFILE (student-facing viewer)
//
// Complete tutor record opened by the "View Profile" button on the
// Compare Tutors screen.
//
// GET api/Student/tutor-profile/{tutorId}
// =============================================================

class TutorProfile extends StatefulWidget {
  final int tutorId;
  final int? courseId;
  final String? courseName;
  final String? initialTutorName;

  const TutorProfile({
    super.key,
    required this.tutorId,
    this.courseId,
    this.courseName,
    this.initialTutorName,
  });

  @override
  State<TutorProfile> createState() => _TutorProfileState();
}

class _TutorProfileState extends State<TutorProfile> {
  static const Color primaryColor = CompareColors.primary;
  static const Color darkPrimaryColor = CompareColors.darkPrimary;
  static const Color backgroundColor = CompareColors.background;

  Map<String, dynamic>? _profile;
  bool _isLoading = true;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  // ============================================================
  // BACK
  // ============================================================

  void _goBack() {
    Navigator.of(context).maybePop();
  }

  // ============================================================
  // DATA
  // ============================================================

  Future<void> _loadProfile() async {
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    try {
      final String endpoint =
          '/api/Student/tutor-profile/${widget.tutorId}'
          '${widget.courseId != null ? '?courseId=${widget.courseId}' : ''}';

      final response = await ApiClient.get(endpoint);
      final dynamic data = await ApiClient.decodeJson(response);

      if (!mounted) return;

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data is Map) {
        setState(() {
          _profile = Map<String, dynamic>.from(data);
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _isLoading = false;
        _profile = null;
        _errorMessage = _extractErrorMessage(
          data,
          'Unable to load this tutor profile.',
        );
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _profile = null;
        _errorMessage = error
            .toString()
            .replaceFirst('Exception: ', '')
            .replaceFirst('Exception', 'Unable to load this tutor profile.');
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
  // SMALL HELPERS
  // ============================================================

  String _text(dynamic value, [String fallback = 'Not provided']) {
    if (value == null) return fallback;

    final String text = value.toString().trim();

    if (text.isEmpty || text.toLowerCase() == 'null') return fallback;

    return text;
  }

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();

    return double.tryParse(value?.toString().trim() ?? '') ?? 0;
  }

  int _toInt(dynamic value) {
    if (value is num) return value.toInt();

    return int.tryParse(value?.toString().trim() ?? '') ?? 0;
  }

  String _formatFee(dynamic value) {
    if (value == null) return 'Not provided';

    final double? amount = double.tryParse(value.toString());

    if (amount == null) return 'Not provided';

    final String formatted = amount == amount.roundToDouble()
        ? amount.toStringAsFixed(0)
        : amount.toStringAsFixed(2);

    return 'Rs. $formatted / hour';
  }

  String _formatDate(dynamic value) {
    if (value == null) return '';

    final DateTime? date = DateTime.tryParse(value.toString());

    if (date == null) return value.toString();

    final String day = date.day.toString().padLeft(2, '0');
    final String month = date.month.toString().padLeft(2, '0');

    return '$day/$month/${date.year}';
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final String name = _text(
      _profile?['tutor_name'],
      widget.initialTutorName ?? 'Tutor',
    );

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: CompareColors.text,
        centerTitle: true,
        // BACK ARROW: returns to the previous screen.
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _goBack,
        ),
        // OVERFLOW FIX: Column is now mainAxisSize.min and both texts
        // are single-line with ellipsis, so a large font size or a long
        // tutor name can never push the title past the AppBar height.
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'TUTOR PROFILE',
              maxLines: 1,
              style: TextStyle(
                color: primaryColor,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: CompareColors.text,
              ),
            ),
          ],
        ),
        actions: [
          // FAVOURITE TUTORS: save / remove this tutor from the
          // student's favourite list (heart icon).
          FavouriteHeartButton(
            tutorId: widget.tutorId,
            tutorName: name,
            iconSize: 22,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _buildBody(name),
    );
  }

  Widget _buildBody(String name) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: primaryColor),
      );
    }

    if (_errorMessage.isNotEmpty || _profile == null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.person_off_outlined,
                size: 46,
                color: Colors.grey.shade400,
              ),
              const SizedBox(height: 14),
              Text(
                _errorMessage.isEmpty
                    ? 'Unable to load this tutor profile.'
                    : _errorMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: Colors.black54,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _loadProfile,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Try again'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final Map<String, dynamic> profile = _profile!;
    final List<dynamic> courses =
        profile['courses'] is List ? profile['courses'] as List : <dynamic>[];
    final List<dynamic> previousTeachers = profile['previous_teachers'] is List
        ? profile['previous_teachers'] as List
        : <dynamic>[];
    final List<dynamic> languages = profile['programming_languages'] is List
        ? profile['programming_languages'] as List
        : <dynamic>[];
    final List<dynamic> reviews =
        profile['reviews'] is List ? profile['reviews'] as List : <dynamic>[];

    return RefreshIndicator(
      color: primaryColor,
      onRefresh: _loadProfile,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          _buildHeaderCard(profile, name),
          const SizedBox(height: 14),
          _buildFactsCard(profile),
          if (courses.isNotEmpty) ...[
            const SizedBox(height: 14),
            _buildCoursesCard(courses),
          ],
          if (previousTeachers.isNotEmpty) ...[
            const SizedBox(height: 14),
            _buildPreviousTeachersCard(previousTeachers),
          ],
          if (languages.isNotEmpty) ...[
            const SizedBox(height: 14),
            _buildLanguagesCard(languages),
          ],
          if (reviews.isNotEmpty) ...[
            const SizedBox(height: 14),
            _buildReviewsCard(reviews),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // CARDS
  // ============================================================

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE3E8EA)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _sectionTitle(IconData icon, String title) {
    return Row(
      children: [
        Icon(icon, size: 17, color: primaryColor),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: CompareColors.text,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeaderCard(Map<String, dynamic> profile, String name) {
    final String initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((String word) => word.isNotEmpty)
        .map((String word) => word[0])
        .take(2)
        .join()
        .toUpperCase();

    final double rating = _toDouble(profile['average_rating']);
    final int reviews = _toInt(profile['total_reviews']);
    final String? picture = profile['profile_picture_url']?.toString();

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (picture != null && picture.isNotEmpty)
                ClipOval(
                  child: Image.network(
                    picture,
                    width: 62,
                    height: 62,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        _avatarBox(initials.isEmpty ? 'T' : initials),
                  ),
                )
              else
                _avatarBox(initials.isEmpty ? 'T' : initials),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: CompareColors.text,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 16,
                          color: Colors.amber,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            reviews == 0
                                ? 'No reviews yet'
                                : '${rating.toStringAsFixed(1)} ($reviews reviews)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.black54,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _pill(
                          _text(profile['teaching_mode'], 'Mode not set'),
                          primaryColor,
                        ),
                        if (_text(profile['tutor_status'], '').isNotEmpty)
                          _pill(
                            _text(profile['tutor_status']),
                            Colors.blueGrey,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (widget.courseName != null) ...[
            const SizedBox(height: 13),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: CompareColors.highlight,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFC9E7E0)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.menu_book_outlined,
                    size: 15,
                    color: darkPrimaryColor,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Comparing for ${widget.courseName}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: darkPrimaryColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _avatarBox(String initials) {
    return Container(
      height: 62,
      width: 62,
      decoration: BoxDecoration(
        color: const Color(0xFFE8F5F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFC9E7E0)),
      ),
      child: Center(
        child: Text(
          initials,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: primaryColor,
          ),
        ),
      ),
    );
  }

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _buildFactsCard(Map<String, dynamic> profile) {
    final int? selectedCourseId = widget.courseId;
    final List<dynamic> courses =
        profile['courses'] is List ? profile['courses'] as List : <dynamic>[];

    dynamic selectedCourse;
    if (selectedCourseId != null) {
      for (final dynamic course in courses) {
        if (course is Map && _toInt(course['course_id']) == selectedCourseId) {
          selectedCourse = course;
          break;
        }
      }
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(Icons.badge_outlined, 'Tutor details'),
          const SizedBox(height: 12),
          _factRow(
            Icons.school_outlined,
            'Qualification',
            _text(profile['qualification']),
          ),
          _factRow(
            Icons.workspace_premium_outlined,
            'Experience',
            profile['experience'] == null
                ? 'Not provided'
                : '${_toInt(profile['experience'])} year(s)',
          ),
          _factRow(
            Icons.payments_outlined,
            selectedCourse != null
                ? 'Hourly fee (${_text(selectedCourse['course_title'], 'this course')})'
                : 'Hourly fee',
            _formatFee(selectedCourse?['hourly_rate']),
            valueColor: primaryColor,
          ),
          _factRow(
            Icons.star_border_rounded,
            selectedCourseId != null
                ? 'Rating for this course'
                : 'Average rating',
            selectedCourseId != null
                ? (_toInt(profile['selected_course_total_reviews']) == 0
                    ? 'No reviews yet'
                    : '${_toDouble(profile['selected_course_rating']).toStringAsFixed(1)} '
                        '(${_toInt(profile['selected_course_total_reviews'])} reviews)')
                : (_toInt(profile['total_reviews']) == 0
                    ? 'No reviews yet'
                    : '${_toDouble(profile['average_rating']).toStringAsFixed(1)} '
                        '(${_toInt(profile['total_reviews'])} reviews)'),
          ),
          _factRow(
            Icons.location_on_outlined,
            'Location',
            _text(profile['location'], 'Location unavailable'),
          ),
          _factRow(
            Icons.groups_outlined,
            'Teaching mode',
            _text(profile['teaching_mode']),
          ),
          if ((profile['teaching_mode'] ?? '').toString().toLowerCase() == 'visiting')
            _factRow(
              Icons.directions_walk_outlined,
              'Outside-radius requests',
              () {
                final bool acceptsOutside =
                    profile['accepts_outside_radius'] == true ||
                        profile['teach_outside_radius'] == true;
                final dynamic extended = profile['maximum_extended_radius'];
                if (!acceptsOutside) return 'Not accepted';
                if (extended != null &&
                    extended.toString().trim().isNotEmpty) {
                  return 'Accepted up to $extended km '
                      '(Urgent Tutor / Double Fee beyond normal radius)';
                }
                return 'Accepted by request';
              }(),
              valueColor: (profile['accepts_outside_radius'] == true ||
                      profile['teach_outside_radius'] == true)
                  ? primaryColor
                  : Colors.black54,
            ),
          if (selectedCourse != null) ...[
            _factRow(
              Icons.account_balance_outlined,
              'Institute (this course)',
              _text(selectedCourse['institute']),
            ),
            _factRow(
              Icons.grade_outlined,
              'Grade (this course)',
              _text(selectedCourse['grade']),
            ),
          ],
        ],
      ),
    );
  }

  Widget _factRow(
    IconData icon,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: const Color(0xFF90A4AE)),
          const SizedBox(width: 9),
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                color: Color(0xFF78909C),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            flex: 6,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: valueColor ?? CompareColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoursesCard(List<dynamic> courses) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(Icons.menu_book_outlined, 'Courses & hourly fees'),
          const SizedBox(height: 10),
          for (final dynamic item in courses)
            if (item is Map)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7FAFA),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE8EEEE)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _text(item['course_title'], 'Course'),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: CompareColors.text,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatFee(item['hourly_rate']),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: primaryColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Grade: ${_text(item['grade'])}  •  '
                      'Institute: ${_text(item['institute'])}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Colors.black54,
                        height: 1.35,
                      ),
                    ),
                    if (item['lab_completed'] == true)
                      const Padding(
                        padding: EdgeInsets.only(top: 3),
                        child: Text(
                          'Lab completed',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.green,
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

  Widget _buildPreviousTeachersCard(List<dynamic> teachers) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
              Icons.person_search_outlined, 'Previously studied under'),
          const SizedBox(height: 10),
          for (final dynamic item in teachers)
            if (item is Map)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 7),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7FAFA),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _text(item['teacher_name'], 'Teacher'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Institute: ${_text(item['institute'])}'
                      '${item['study_year'] == null ? '' : '  •  Year: ${_toInt(item['study_year'])}'}',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Colors.black54,
                      ),
                    ),
                    if (_text(item['description'], '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          _text(item['description']),
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: Colors.black54,
                            height: 1.35,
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

  Widget _buildLanguagesCard(List<dynamic> languages) {
    final Set<String> names = <String>{};

    for (final dynamic item in languages) {
      if (item is Map) {
        final String name = _text(item['language_name'], '');

        if (name.isNotEmpty) names.add(name);
      }
    }

    if (names.isEmpty) return const SizedBox.shrink();

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(Icons.code, 'Programming languages'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final String name in names)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.deepPurple.shade50,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    name,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.deepPurple.shade700,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReviewsCard(List<dynamic> reviews) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(Icons.rate_review_outlined, 'Student reviews'),
          const SizedBox(height: 10),
          for (final dynamic item in reviews)
            if (item is Map)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7FAFA),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Row(
                          children: [
                            for (int i = 1; i <= 5; i++)
                              Icon(
                                i <= _toInt(item['rating'])
                                    ? Icons.star_rounded
                                    : Icons.star_border_rounded,
                                size: 13,
                                color: Colors.amber,
                              ),
                          ],
                        ),
                        const Spacer(),
                        Text(
                          _formatDate(item['feedback_date']),
                          style: const TextStyle(
                            fontSize: 9.5,
                            color: Color(0xFF90A4AE),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _text(item['comment'], ''),
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.4,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}































// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/CompareWidgets.dart';
// import 'package:house_of_tutor/FavouriteTutorWidgets.dart';
// import 'package:house_of_tutor/MapLocationScreen.dart';
// import 'package:house_of_tutor/TutorDashboard.dart';
// import 'package:house_of_tutor/services/api_client.dart';
// import 'package:latlong2/latlong.dart';

// // =============================================================
// // THIS FILE CONTAINS TWO SCREENS
// //
// // 1) TutorMyProfile  -> the LOGGED-IN TUTOR's own profile
// //                       (view + edit). Used from the Tutor drawer.
// //                       GET /api/Tutor/my-profile
// //                       PUT /api/Tutor/edit-profile
// //
// // 2) TutorProfile    -> a tutor's profile as seen by a STUDENT
// //                       (opened from Compare Tutors / favourites).
// //                       GET /api/Student/tutor-profile/{tutorId}
// //
// // TutorMyProfile.dart is no longer needed: delete that file and
// // import this file (TutorProfile.dart) instead.
// // =============================================================

// // =============================================================
// // 1) TUTOR MY PROFILE (own profile)
// // =============================================================

// class TutorMyProfile extends StatefulWidget {
//   const TutorMyProfile({super.key});

//   @override
//   State<TutorMyProfile> createState() => _TutorMyProfileState();
// }

// class _TutorMyProfileState extends State<TutorMyProfile> {
//   // ============================================================
//   // THEME
//   // ============================================================

//   final Color mainColor = const Color(0xff1E8E7E);
//   final Color backgroundColor = const Color(0xffF4F6F8);

//   // ============================================================
//   // STATE
//   // ============================================================

//   bool isLoading = true;
//   bool isSaving = false;

//   Map<String, dynamic> profileData = <String, dynamic>{};

//   String errorMessage = '';

//   // ============================================================
//   // INIT
//   // ============================================================

//   @override
//   void initState() {
//     super.initState();
//     fetchTutorProfile();
//   }

//   // ============================================================
//   // BACK
//   //
//   // Goes to the previous screen. If there is no previous screen
//   // (screen was opened with pushReplacement) go to the dashboard
//   // so the user is never stuck on a black screen.
//   // ============================================================

//   void _goBack() {
//     final navigator = Navigator.of(context);

//     if (navigator.canPop()) {
//       navigator.pop();
//       return;
//     }

//     navigator.pushReplacement(
//       MaterialPageRoute(builder: (_) => const TutorDashboard()),
//     );
//   }

//   // ============================================================
//   // GET TUTOR PROFILE API
//   // GET /api/Tutor/my-profile
//   // ============================================================

//   Future<void> fetchTutorProfile({bool showLoader = true}) async {
//     if (showLoader && mounted) {
//       setState(() {
//         isLoading = true;
//         errorMessage = '';
//       });
//     }

//     try {
//       final response = await ApiClient.get(
//         '/api/Tutor/my-profile',
//       );

//       final data = await ApiClient.decodeJson(response);

//       if (!mounted) return;

//       if (response.statusCode == 200) {
//         if (data is Map) {
//           final dynamic profile = data['data'] is Map ? data['data'] : data;

//           setState(() {
//             profileData = Map<String, dynamic>.from(profile as Map);
//             isLoading = false;
//             errorMessage = '';
//           });
//         } else {
//           setState(() {
//             isLoading = false;
//             errorMessage = 'Invalid profile response from server.';
//           });
//         }
//       } else {
//         setState(() {
//           isLoading = false;
//           errorMessage = data is Map
//               ? (data['message'] ?? 'Failed to load profile').toString()
//               : 'Failed to load profile';
//         });
//       }
//     } catch (e) {
//       if (!mounted) return;

//       setState(() {
//         isLoading = false;
//         errorMessage = 'Unable to connect to server. Please try again.';
//       });
//     }
//   }

//   // ============================================================
//   // PUT EDIT PROFILE API
//   // PUT /api/Tutor/edit-profile
//   // ============================================================

//   Future<bool> updateTutorProfile({
//     required String fullName,
//     required String phone,
//     required String cnic,
//     required String qualification,
//     required String experience,
//     required String radius,
//     required String location,
//     required String latitude,
//     required String longitude,
//   }) async {
//     if (!mounted || isSaving) return false;

//     setState(() {
//       isSaving = true;
//     });

//     try {
//       final String latText = latitude.trim();
//       final String lngText = longitude.trim();

//       final double? lat = latText.isEmpty ? null : double.tryParse(latText);
//       final double? lng = lngText.isEmpty ? null : double.tryParse(lngText);

//       if (latText.isNotEmpty && lat == null) {
//         showMessage('Please enter a valid latitude.', isError: true);
//         return false;
//       }

//       if (lngText.isNotEmpty && lng == null) {
//         showMessage('Please enter a valid longitude.', isError: true);
//         return false;
//       }

//       // Latitude and longitude must be entered together, or both empty.
//       if ((lat == null) != (lng == null)) {
//         showMessage(
//           'Enter both latitude and longitude, or leave both empty.',
//           isError: true,
//         );
//         return false;
//       }

//       final String experienceText = experience.trim();
//       final int? experienceYears =
//           experienceText.isEmpty ? null : int.tryParse(experienceText);

//       if (experienceText.isNotEmpty && experienceYears == null) {
//         showMessage(
//           'Experience must be a whole number of years.',
//           isError: true,
//         );
//         return false;
//       }

//       final String radiusText = radius.trim();
//       final int? radiusKm =
//           radiusText.isEmpty ? null : int.tryParse(radiusText);

//       if (radiusText.isNotEmpty && radiusKm == null) {
//         showMessage('Travel radius must be a whole number.', isError: true);
//         return false;
//       }

//       final Map<String, dynamic> requestBody = {
//         'fullName': fullName.trim(),
//         'phone': phone.trim(),
//         'cnic': cnic.trim().isEmpty ? null : cnic.trim(),
//         'qualification':
//             qualification.trim().isEmpty ? null : qualification.trim(),
//         'experience': experienceYears,
//         'radius': radiusKm,
//         'location': location.trim().isEmpty ? null : location.trim(),
//         'latitude': lat,
//         'longitude': lng,
//       };

//       debugPrint('Updating tutor profile...');
//       final response = await ApiClient.put(
//         '/api/Tutor/edit-profile',
//         requestBody,
//       );

//       debugPrint('TUTOR PROFILE UPDATE STATUS: ${response.statusCode}');
//       debugPrint('TUTOR PROFILE UPDATE BODY: ${response.body}');

//       final decoded = await ApiClient.decodeJson(response);

//       if (!mounted) return false;

//       if (response.statusCode == 200) {
//         Map<String, dynamic> serverValues = <String, dynamic>{};

//         if (decoded is Map) {
//           final dynamic responseData =
//               decoded['data'] is Map ? decoded['data'] : decoded;

//           if (responseData is Map) {
//             serverValues = Map<String, dynamic>.from(responseData);
//             serverValues.remove('message');
//           }
//         }

//         setState(() {
//           // Merge instead of replacing the complete profile.
//           profileData = {
//             ...profileData,
//             ...serverValues,
//           };
//         });

//         return true;
//       }

//       final String message = decoded is Map
//           ? (decoded['message'] ??
//                   decoded['title'] ??
//                   'Failed to update profile')
//               .toString()
//           : 'Failed to update profile (HTTP ${response.statusCode}).';

//       showMessage(message, isError: true);
//       return false;
//     } catch (e, stackTrace) {
//       debugPrint('TUTOR PROFILE UPDATE ERROR: $e');
//       debugPrintStack(stackTrace: stackTrace);

//       showMessage(
//         'Unable to update profile. Please try again.',
//         isError: true,
//       );
//       return false;
//     } finally {
//       if (mounted) {
//         setState(() {
//           isSaving = false;
//         });
//       }
//     }
//   }

//   // ============================================================
//   // SNACKBAR
//   // ============================================================

//   void showMessage(String message, {bool isError = false}) {
//     if (!mounted) return;

//     ScaffoldMessenger.of(context).hideCurrentSnackBar();

//     ScaffoldMessenger.of(context).showSnackBar(
//       SnackBar(
//         content: Text(message),
//         backgroundColor: isError ? Colors.red.shade700 : mainColor,
//         behavior: SnackBarBehavior.floating,
//         margin: const EdgeInsets.all(16),
//         shape: RoundedRectangleBorder(
//           borderRadius: BorderRadius.circular(12),
//         ),
//       ),
//     );
//   }

//   // ============================================================
//   // HELPERS
//   // ============================================================

//   String get initials {
//     final name = (profileData['full_name'] ?? '').toString().trim();

//     if (name.isEmpty) return 'T';

//     final parts = name.split(' ').where((e) => e.isNotEmpty).toList();

//     return parts.take(2).map((e) => e[0]).join().toUpperCase();
//   }

//   String getValue(String key) {
//     final value = profileData[key];

//     if (value == null || value.toString().trim().isEmpty) {
//       return 'Not provided';
//     }

//     return value.toString();
//   }

//   // ============================================================
//   // OPEN EDIT PROFILE DIALOG
//   // ============================================================

//   Future<void> openEditProfile() async {
//     final bool? updated = await showDialog<bool>(
//       context: context,
//       barrierDismissible: false,
//       builder: (dialogContext) {
//         return _EditTutorProfileDialog(
//           profileData: profileData,
//           mainColor: mainColor,
//           onSave: updateTutorProfile,
//           onError: (message) => showMessage(message, isError: true),
//         );
//       },
//     );

//     if (updated == true && mounted) {
//       showMessage('Profile updated successfully!');
//     }
//   }

//   // ============================================================
//   // UI BUILDING BLOCKS
//   // ============================================================

//   Widget _card({required Widget child}) {
//     return Container(
//       width: double.infinity,
//       padding: const EdgeInsets.all(19),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(18),
//         border: Border.all(
//           color: Colors.grey.shade100,
//         ),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.035),
//             blurRadius: 15,
//             offset: const Offset(0, 5),
//           ),
//         ],
//       ),
//       child: child,
//     );
//   }

//   Widget _sectionTitle(String title, String subtitle) {
//     return Padding(
//       padding: const EdgeInsets.only(left: 3),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             title,
//             style: const TextStyle(
//               fontSize: 13,
//               fontWeight: FontWeight.bold,
//               letterSpacing: 1,
//               color: Color(0xff333333),
//             ),
//           ),
//           const SizedBox(height: 4),
//           Text(
//             subtitle,
//             style: TextStyle(
//               fontSize: 12,
//               color: Colors.grey.shade500,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _infoRow({
//     required IconData icon,
//     required Color iconColor,
//     required Color iconBg,
//     required String title,
//     required String value,
//   }) {
//     return Row(
//       children: [
//         Container(
//           height: 43,
//           width: 43,
//           decoration: BoxDecoration(
//             color: iconBg,
//             borderRadius: BorderRadius.circular(12),
//           ),
//           child: Icon(
//             icon,
//             color: iconColor,
//             size: 21,
//           ),
//         ),
//         const SizedBox(width: 13),
//         Expanded(
//           child: Column(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               Text(
//                 title,
//                 style: TextStyle(
//                   fontSize: 11,
//                   color: Colors.grey.shade500,
//                   fontWeight: FontWeight.w500,
//                 ),
//               ),
//               const SizedBox(height: 5),
//               Text(
//                 value,
//                 style: const TextStyle(
//                   fontSize: 14,
//                   fontWeight: FontWeight.w600,
//                   color: Color(0xff333333),
//                 ),
//               ),
//             ],
//           ),
//         ),
//       ],
//     );
//   }

//   // ============================================================
//   // ERROR VIEW
//   // ============================================================

//   Widget _buildErrorView() {
//     return Center(
//       child: SingleChildScrollView(
//         padding: const EdgeInsets.all(30),
//         child: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             Icon(
//               Icons.error_outline_rounded,
//               size: 48,
//               color: Colors.red.shade300,
//             ),
//             const SizedBox(height: 14),
//             Text(
//               errorMessage.isEmpty
//                   ? 'Unable to load your profile.'
//                   : errorMessage,
//               textAlign: TextAlign.center,
//               style: TextStyle(
//                 fontSize: 13.5,
//                 color: Colors.grey.shade600,
//                 height: 1.5,
//               ),
//             ),
//             const SizedBox(height: 18),
//             ElevatedButton.icon(
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: mainColor,
//                 foregroundColor: Colors.white,
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(12),
//                 ),
//               ),
//               onPressed: () => fetchTutorProfile(),
//               icon: const Icon(Icons.refresh_rounded),
//               label: const Text('Try again'),
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   // ============================================================
//   // BUILD
//   // ============================================================

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: backgroundColor,
//       appBar: AppBar(
//         backgroundColor: Colors.white,
//         surfaceTintColor: Colors.transparent,
//         elevation: 0,
//         scrolledUnderElevation: 0,
//         centerTitle: true,
//         leading: IconButton(
//           tooltip: 'Back',
//           icon: const Icon(Icons.arrow_back_rounded, color: Color(0xff333333)),
//           onPressed: _goBack,
//         ),
//         title: const Text(
//           'My Profile',
//           maxLines: 1,
//           overflow: TextOverflow.ellipsis,
//           style: TextStyle(
//             color: Color(0xff333333),
//             fontSize: 17,
//             fontWeight: FontWeight.w800,
//           ),
//         ),
//         actions: [
//           IconButton(
//             tooltip: 'Edit profile',
//             icon: Icon(Icons.edit_rounded, color: mainColor),
//             onPressed: isLoading ? null : openEditProfile,
//           ),
//           const SizedBox(width: 4),
//         ],
//         bottom: const PreferredSize(
//           preferredSize: Size.fromHeight(1),
//           child: Divider(height: 1, thickness: 1, color: Color(0xFFE7EDF2)),
//         ),
//       ),
//       body: isLoading
//           ? Center(
//               child: CircularProgressIndicator(color: mainColor),
//             )
//           : (errorMessage.isNotEmpty || profileData.isEmpty)
//               ? _buildErrorView()
//               : RefreshIndicator(
//                   color: mainColor,
//                   onRefresh: () => fetchTutorProfile(showLoader: false),
//                   child: SingleChildScrollView(
//                     physics: const AlwaysScrollableScrollPhysics(),
//                     padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
//                     child: Column(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         // ---- HEADER CARD ----
//                         _card(
//                           child: Row(
//                             children: [
//                               Container(
//                                 height: 64,
//                                 width: 64,
//                                 decoration: BoxDecoration(
//                                   color: const Color(0xFFE8F5F2),
//                                   borderRadius: BorderRadius.circular(18),
//                                 ),
//                                 child: Center(
//                                   child: Text(
//                                     initials,
//                                     style: TextStyle(
//                                       fontSize: 23,
//                                       fontWeight: FontWeight.bold,
//                                       color: mainColor,
//                                     ),
//                                   ),
//                                 ),
//                               ),
//                               const SizedBox(width: 15),
//                               Expanded(
//                                 child: Column(
//                                   crossAxisAlignment: CrossAxisAlignment.start,
//                                   children: [
//                                     Text(
//                                       getValue('full_name'),
//                                       maxLines: 1,
//                                       overflow: TextOverflow.ellipsis,
//                                       style: const TextStyle(
//                                         fontSize: 17,
//                                         fontWeight: FontWeight.bold,
//                                         color: Color(0xff333333),
//                                       ),
//                                     ),
//                                     const SizedBox(height: 5),
//                                     Text(
//                                       getValue('email'),
//                                       maxLines: 1,
//                                       overflow: TextOverflow.ellipsis,
//                                       style: TextStyle(
//                                         fontSize: 12.5,
//                                         color: Colors.grey.shade600,
//                                       ),
//                                     ),
//                                     const SizedBox(height: 8),
//                                     Container(
//                                       padding: const EdgeInsets.symmetric(
//                                         horizontal: 10,
//                                         vertical: 4,
//                                       ),
//                                       decoration: BoxDecoration(
//                                         color: const Color(0xFFE8F5F2),
//                                         borderRadius: BorderRadius.circular(20),
//                                       ),
//                                       child: Text(
//                                         getValue('teaching_mode'),
//                                         maxLines: 1,
//                                         overflow: TextOverflow.ellipsis,
//                                         style: TextStyle(
//                                           fontSize: 11,
//                                           fontWeight: FontWeight.w700,
//                                           color: mainColor,
//                                         ),
//                                       ),
//                                     ),
//                                   ],
//                                 ),
//                               ),
//                             ],
//                           ),
//                         ),

//                         const SizedBox(height: 22),

//                         _sectionTitle(
//                           'PROFESSIONAL DETAILS',
//                           'Qualification, experience and travel radius.',
//                         ),
//                         const SizedBox(height: 12),

//                         _card(
//                           child: Column(
//                             children: [
//                               _infoRow(
//                                 icon: Icons.school_outlined,
//                                 iconColor: mainColor,
//                                 iconBg: const Color(0xFFE8F5F2),
//                                 title: 'Qualification',
//                                 value: getValue('qualification'),
//                               ),
//                               const SizedBox(height: 15),
//                               Divider(color: Colors.grey.shade100, height: 1),
//                               const SizedBox(height: 15),
//                               _infoRow(
//                                 icon: Icons.workspace_premium_outlined,
//                                 iconColor: const Color(0xFFB45309),
//                                 iconBg: const Color(0xFFFFF4E5),
//                                 title: 'Experience',
//                                 value: getValue('experience') == 'Not provided'
//                                     ? 'Not provided'
//                                     : '${getValue('experience')} years',
//                               ),
//                               const SizedBox(height: 15),
//                               Divider(color: Colors.grey.shade100, height: 1),
//                               const SizedBox(height: 15),
//                               _infoRow(
//                                 icon: Icons.social_distance_outlined,
//                                 iconColor: const Color(0xFF2563EB),
//                                 iconBg: const Color(0xFFE7F0FF),
//                                 title: 'Travel radius',
//                                 value: getValue('radius') == 'Not provided'
//                                     ? 'Not provided'
//                                     : '${getValue('radius')} km',
//                               ),
//                             ],
//                           ),
//                         ),

//                         const SizedBox(height: 22),

//                         _sectionTitle(
//                           'CONTACT DETAILS',
//                           'Phone and national identity number.',
//                         ),
//                         const SizedBox(height: 12),

//                         _card(
//                           child: Column(
//                             children: [
//                               _infoRow(
//                                 icon: Icons.phone_outlined,
//                                 iconColor: mainColor,
//                                 iconBg: const Color(0xFFE8F5F2),
//                                 title: 'Phone',
//                                 value: getValue('phone'),
//                               ),
//                               const SizedBox(height: 15),
//                               Divider(color: Colors.grey.shade100, height: 1),
//                               const SizedBox(height: 15),
//                               _infoRow(
//                                 icon: Icons.badge_outlined,
//                                 iconColor: const Color(0xFF7C3AED),
//                                 iconBg: const Color(0xFFF1E9FF),
//                                 title: 'CNIC / National ID',
//                                 value: getValue('cnic'),
//                               ),
//                             ],
//                           ),
//                         ),

//                         const SizedBox(height: 22),

//                         _sectionTitle(
//                           'LOCATION',
//                           'Area served for visiting classes.',
//                         ),
//                         const SizedBox(height: 12),

//                         _card(
//                           child: Column(
//                             crossAxisAlignment: CrossAxisAlignment.start,
//                             children: [
//                               _infoRow(
//                                 icon: Icons.location_on_outlined,
//                                 iconColor: const Color(0xFFDC2626),
//                                 iconBg: const Color(0xFFFDE8E8),
//                                 title: 'Location',
//                                 value: getValue('location'),
//                               ),
//                               const SizedBox(height: 15),
//                               Divider(color: Colors.grey.shade100, height: 1),
//                               const SizedBox(height: 15),
//                               Row(
//                                 children: [
//                                   Expanded(
//                                     child: _coordinateBox(
//                                       title: 'Latitude',
//                                       value: getValue('latitude'),
//                                       icon: Icons.my_location_outlined,
//                                     ),
//                                   ),
//                                   const SizedBox(width: 10),
//                                   Expanded(
//                                     child: _coordinateBox(
//                                       title: 'Longitude',
//                                       value: getValue('longitude'),
//                                       icon: Icons.explore_outlined,
//                                     ),
//                                   ),
//                                 ],
//                               ),
//                             ],
//                           ),
//                         ),

//                         const SizedBox(height: 22),

//                         // ---- EDIT BUTTON ----
//                         SizedBox(
//                           width: double.infinity,
//                           child: ElevatedButton.icon(
//                             style: ElevatedButton.styleFrom(
//                               backgroundColor: mainColor,
//                               foregroundColor: Colors.white,
//                               padding: const EdgeInsets.symmetric(
//                                 vertical: 14,
//                               ),
//                               shape: RoundedRectangleBorder(
//                                 borderRadius: BorderRadius.circular(13),
//                               ),
//                             ),
//                             onPressed: isSaving ? null : openEditProfile,
//                             icon: const Icon(Icons.edit_rounded, size: 19),
//                             label: const Text(
//                               'Edit Profile',
//                               style: TextStyle(
//                                 fontSize: 14.5,
//                                 fontWeight: FontWeight.w700,
//                               ),
//                             ),
//                           ),
//                         ),
//                       ],
//                     ),
//                   ),
//                 ),
//     );
//   }

//   Widget _coordinateBox({
//     required String title,
//     required String value,
//     required IconData icon,
//   }) {
//     return Container(
//       padding: const EdgeInsets.all(13),
//       decoration: BoxDecoration(
//         color: backgroundColor,
//         borderRadius: BorderRadius.circular(13),
//         border: Border.all(
//           color: Colors.grey.shade200,
//         ),
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             children: [
//               Icon(
//                 icon,
//                 color: mainColor,
//                 size: 16,
//               ),
//               const SizedBox(width: 6),
//               Expanded(
//                 child: Text(
//                   title,
//                   maxLines: 1,
//                   overflow: TextOverflow.ellipsis,
//                   style: TextStyle(
//                     fontSize: 11,
//                     color: Colors.grey.shade600,
//                     fontWeight: FontWeight.w600,
//                   ),
//                 ),
//               ),
//             ],
//           ),
//           const SizedBox(height: 7),
//           Text(
//             value,
//             maxLines: 1,
//             overflow: TextOverflow.ellipsis,
//             style: const TextStyle(
//               fontSize: 12.5,
//               fontWeight: FontWeight.w700,
//               color: Color(0xff333333),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }

// // ============================================================
// // EDIT PROFILE DIALOG
// //
// // OVERFLOW FIX:
// // The old dialog added MediaQuery.viewInsets.bottom (keyboard height)
// // to its own padding. Flutter's Dialog ALREADY shrinks itself for the
// // keyboard, so the keyboard height was counted twice and the content
// // overflowed ("BOTTOM OVERFLOWED BY ... PIXELS") when a text field was
// // focused. The extra padding is removed and the form area is a
// // scrollable Expanded, so it fits any screen / keyboard height.
// // ============================================================

// typedef _TutorSaveCallback = Future<bool> Function({
//   required String fullName,
//   required String phone,
//   required String cnic,
//   required String qualification,
//   required String experience,
//   required String radius,
//   required String location,
//   required String latitude,
//   required String longitude,
// });

// class _EditTutorProfileDialog extends StatefulWidget {
//   final Map<String, dynamic> profileData;
//   final Color mainColor;
//   final _TutorSaveCallback onSave;
//   final void Function(String message) onError;

//   const _EditTutorProfileDialog({
//     required this.profileData,
//     required this.mainColor,
//     required this.onSave,
//     required this.onError,
//   });

//   @override
//   State<_EditTutorProfileDialog> createState() =>
//       _EditTutorProfileDialogState();
// }

// class _EditTutorProfileDialogState extends State<_EditTutorProfileDialog> {
//   final _formKey = GlobalKey<FormState>();

//   late final TextEditingController _nameController;
//   late final TextEditingController _phoneController;
//   late final TextEditingController _cnicController;
//   late final TextEditingController _qualificationController;
//   late final TextEditingController _experienceController;
//   late final TextEditingController _radiusController;
//   late final TextEditingController _locationController;
//   late final TextEditingController _latitudeController;
//   late final TextEditingController _longitudeController;

//   bool _saving = false;

//   Color get _mainColor => widget.mainColor;

//   @override
//   void initState() {
//     super.initState();

//     final data = widget.profileData;

//     _nameController =
//         TextEditingController(text: data['full_name']?.toString() ?? '');
//     _phoneController =
//         TextEditingController(text: data['phone']?.toString() ?? '');
//     _cnicController =
//         TextEditingController(text: data['cnic']?.toString() ?? '');
//     _qualificationController =
//         TextEditingController(text: data['qualification']?.toString() ?? '');
//     _experienceController =
//         TextEditingController(text: data['experience']?.toString() ?? '');
//     _radiusController =
//         TextEditingController(text: data['radius']?.toString() ?? '');
//     _locationController =
//         TextEditingController(text: data['location']?.toString() ?? '');
//     _latitudeController =
//         TextEditingController(text: data['latitude']?.toString() ?? '');
//     _longitudeController =
//         TextEditingController(text: data['longitude']?.toString() ?? '');
//   }

//   @override
//   void dispose() {
//     _nameController.dispose();
//     _phoneController.dispose();
//     _cnicController.dispose();
//     _qualificationController.dispose();
//     _experienceController.dispose();
//     _radiusController.dispose();
//     _locationController.dispose();
//     _latitudeController.dispose();
//     _longitudeController.dispose();
//     super.dispose();
//   }

//   Future<void> _submit() async {
//     if (!_formKey.currentState!.validate()) return;

//     final lat = _latitudeController.text.trim();
//     final lng = _longitudeController.text.trim();

//     // Latitude and longitude must be entered together, or both empty.
//     if (lat.isEmpty != lng.isEmpty) {
//       widget.onError(
//         'Enter both latitude and longitude, or leave both empty.',
//       );
//       return;
//     }

//     FocusScope.of(context).unfocus();

//     setState(() => _saving = true);

//     final success = await widget.onSave(
//       fullName: _nameController.text,
//       phone: _phoneController.text,
//       cnic: _cnicController.text,
//       qualification: _qualificationController.text,
//       experience: _experienceController.text,
//       radius: _radiusController.text,
//       location: _locationController.text,
//       latitude: lat,
//       longitude: lng,
//     );

//     if (!mounted) return;

//     setState(() => _saving = false);

//     if (success) {
//       Navigator.of(context).pop(true);
//     }
//   }

//   Future<void> _pickOnMap() async {
//     final LatLng? picked = await Navigator.push<LatLng>(
//       context,
//       MaterialPageRoute(
//         builder: (_) => const MapLocationScreen(),
//       ),
//     );

//     if (picked != null && mounted) {
//       setState(() {
//         _latitudeController.text = picked.latitude.toStringAsFixed(6);
//         _longitudeController.text = picked.longitude.toStringAsFixed(6);
//       });
//     }
//   }

//   Widget _sectionTitle(String title) {
//     return Text(
//       title,
//       style: TextStyle(
//         color: _mainColor,
//         fontSize: 11,
//         fontWeight: FontWeight.bold,
//         letterSpacing: 1.2,
//       ),
//     );
//   }

//   Widget _field({
//     required TextEditingController controller,
//     required String label,
//     required IconData icon,
//     TextInputType keyboardType = TextInputType.text,
//     bool requiredField = false,
//     String? Function(String?)? validator,
//   }) {
//     return TextFormField(
//       controller: controller,
//       keyboardType: keyboardType,
//       textCapitalization: TextCapitalization.words,
//       style: const TextStyle(
//         fontSize: 14,
//         fontWeight: FontWeight.w500,
//       ),
//       decoration: InputDecoration(
//         labelText: label,
//         prefixIcon: Icon(
//           icon,
//           size: 19,
//           color: _mainColor,
//         ),
//         border: OutlineInputBorder(
//           borderRadius: BorderRadius.circular(12),
//           borderSide: BorderSide(color: Colors.grey.shade300),
//         ),
//         enabledBorder: OutlineInputBorder(
//           borderRadius: BorderRadius.circular(12),
//           borderSide: BorderSide(color: Colors.grey.shade300),
//         ),
//         focusedBorder: OutlineInputBorder(
//           borderRadius: BorderRadius.circular(12),
//           borderSide: BorderSide(color: _mainColor, width: 1.6),
//         ),
//         contentPadding: const EdgeInsets.symmetric(
//           horizontal: 14,
//           vertical: 13,
//         ),
//         labelStyle: TextStyle(
//           color: Colors.grey.shade600,
//           fontSize: 13,
//         ),
//         suffixIcon: requiredField
//             ? Icon(
//                 Icons.star_rate_rounded,
//                 size: 13,
//                 color: Colors.red.shade400,
//               )
//             : null,
//       ),
//       validator: validator ??
//           (requiredField
//               ? (value) {
//                   if (value == null || value.trim().isEmpty) {
//                     return 'This field is required';
//                   }
//                   return null;
//                 }
//               : null),
//     );
//   }

//   String? _intValidator(String? value) {
//     final text = value?.trim() ?? '';

//     if (text.isEmpty) return null;

//     final int? parsed = int.tryParse(text);

//     if (parsed == null) return 'Enter a whole number';

//     if (parsed < 0) return 'Cannot be negative';

//     return null;
//   }

//   @override
//   Widget build(BuildContext context) {
//     return PopScope(
//       canPop: !_saving,
//       child: Dialog(
//         backgroundColor: Colors.white,
//         insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
//         shape: RoundedRectangleBorder(
//           borderRadius: BorderRadius.circular(20),
//         ),
//         child: ConstrainedBox(
//           constraints: BoxConstraints(
//             maxWidth: 480,
//             maxHeight: MediaQuery.sizeOf(context).height * 0.88,
//           ),
//           // NOTE: no keyboard padding here. Dialog already handles it.
//           child: Padding(
//             padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
//             child: Form(
//               key: _formKey,
//               child: Column(
//                 children: [
//                   // ---- TITLE ----
//                   Row(
//                     children: [
//                       Expanded(
//                         child: Text(
//                           'Edit Profile',
//                           maxLines: 1,
//                           overflow: TextOverflow.ellipsis,
//                           style: TextStyle(
//                             fontSize: 18,
//                             fontWeight: FontWeight.bold,
//                             color: _mainColor,
//                           ),
//                         ),
//                       ),
//                       IconButton(
//                         onPressed:
//                             _saving ? null : () => Navigator.of(context).pop(),
//                         icon: const Icon(Icons.close_rounded),
//                       ),
//                     ],
//                   ),

//                   const SizedBox(height: 4),

//                   // ---- SCROLLABLE FORM ----
//                   Expanded(
//                     child: SingleChildScrollView(
//                       keyboardDismissBehavior:
//                           ScrollViewKeyboardDismissBehavior.onDrag,
//                       padding: const EdgeInsets.only(top: 6, bottom: 6),
//                       child: Column(
//                         crossAxisAlignment: CrossAxisAlignment.start,
//                         children: [
//                           _sectionTitle('PERSONAL INFORMATION'),
//                           const SizedBox(height: 12),

//                           _field(
//                             controller: _nameController,
//                             label: 'Full Name',
//                             icon: Icons.person_outline,
//                             requiredField: true,
//                           ),
//                           const SizedBox(height: 14),

//                           _field(
//                             controller: _phoneController,
//                             label: 'Phone',
//                             icon: Icons.phone_outlined,
//                             requiredField: true,
//                             keyboardType: TextInputType.phone,
//                           ),
//                           const SizedBox(height: 14),

//                           _field(
//                             controller: _cnicController,
//                             label: 'CNIC / National ID',
//                             icon: Icons.badge_outlined,
//                             keyboardType: TextInputType.number,
//                           ),

//                           const SizedBox(height: 22),

//                           _sectionTitle('PROFESSIONAL INFORMATION'),
//                           const SizedBox(height: 12),

//                           _field(
//                             controller: _qualificationController,
//                             label: 'Qualification',
//                             icon: Icons.school_outlined,
//                           ),
//                           const SizedBox(height: 14),

//                           Row(
//                             crossAxisAlignment: CrossAxisAlignment.start,
//                             children: [
//                               Expanded(
//                                 child: _field(
//                                   controller: _experienceController,
//                                   label: 'Experience (yrs)',
//                                   icon: Icons.workspace_premium_outlined,
//                                   keyboardType: TextInputType.number,
//                                   validator: _intValidator,
//                                 ),
//                               ),
//                               const SizedBox(width: 12),
//                               Expanded(
//                                 child: _field(
//                                   controller: _radiusController,
//                                   label: 'Radius (km)',
//                                   icon: Icons.social_distance_outlined,
//                                   keyboardType: TextInputType.number,
//                                   validator: _intValidator,
//                                 ),
//                               ),
//                             ],
//                           ),

//                           const SizedBox(height: 22),

//                           _sectionTitle('LOCATION INFORMATION'),
//                           const SizedBox(height: 12),

//                           SizedBox(
//                             width: double.infinity,
//                             child: OutlinedButton.icon(
//                               onPressed: _saving ? null : _pickOnMap,
//                               icon:
//                                   Icon(Icons.map_outlined, color: _mainColor),
//                               label: Text(
//                                 'Pick Location on Map',
//                                 style: TextStyle(
//                                   color: _mainColor,
//                                   fontWeight: FontWeight.w600,
//                                 ),
//                               ),
//                               style: OutlinedButton.styleFrom(
//                                 padding: const EdgeInsets.symmetric(
//                                   vertical: 12,
//                                 ),
//                                 side: BorderSide(
//                                   color: _mainColor.withValues(alpha: 0.4),
//                                 ),
//                                 shape: RoundedRectangleBorder(
//                                   borderRadius: BorderRadius.circular(12),
//                                 ),
//                               ),
//                             ),
//                           ),
//                           const SizedBox(height: 12),

//                           _field(
//                             controller: _locationController,
//                             label: 'Location (area / city)',
//                             icon: Icons.location_on_outlined,
//                           ),
//                           const SizedBox(height: 14),

//                           Row(
//                             crossAxisAlignment: CrossAxisAlignment.start,
//                             children: [
//                               Expanded(
//                                 child: _field(
//                                   controller: _latitudeController,
//                                   label: 'Latitude',
//                                   icon: Icons.my_location_outlined,
//                                   keyboardType:
//                                       const TextInputType.numberWithOptions(
//                                     decimal: true,
//                                     signed: true,
//                                   ),
//                                 ),
//                               ),
//                               const SizedBox(width: 12),
//                               Expanded(
//                                 child: _field(
//                                   controller: _longitudeController,
//                                   label: 'Longitude',
//                                   icon: Icons.explore_outlined,
//                                   keyboardType:
//                                       const TextInputType.numberWithOptions(
//                                     decimal: true,
//                                     signed: true,
//                                   ),
//                                 ),
//                               ),
//                             ],
//                           ),

//                           const SizedBox(height: 8),
//                         ],
//                       ),
//                     ),
//                   ),

//                   const SizedBox(height: 12),

//                   // ---- ACTIONS ----
//                   Row(
//                     children: [
//                       Expanded(
//                         child: OutlinedButton(
//                           onPressed: _saving
//                               ? null
//                               : () => Navigator.of(context).pop(),
//                           style: OutlinedButton.styleFrom(
//                             padding: const EdgeInsets.symmetric(vertical: 13),
//                             side: BorderSide(color: Colors.grey.shade300),
//                             shape: RoundedRectangleBorder(
//                               borderRadius: BorderRadius.circular(12),
//                             ),
//                           ),
//                           child: const Text(
//                             'Cancel',
//                             style: TextStyle(
//                               fontWeight: FontWeight.w600,
//                               color: Color(0xff333333),
//                             ),
//                           ),
//                         ),
//                       ),
//                       const SizedBox(width: 12),
//                       Expanded(
//                         child: ElevatedButton(
//                           onPressed: _saving ? null : _submit,
//                           style: ElevatedButton.styleFrom(
//                             backgroundColor: _mainColor,
//                             foregroundColor: Colors.white,
//                             padding: const EdgeInsets.symmetric(vertical: 13),
//                             shape: RoundedRectangleBorder(
//                               borderRadius: BorderRadius.circular(12),
//                             ),
//                           ),
//                           child: _saving
//                               ? const SizedBox(
//                                   width: 18,
//                                   height: 18,
//                                   child: CircularProgressIndicator(
//                                     strokeWidth: 2,
//                                     color: Colors.white,
//                                   ),
//                                 )
//                               : const Text(
//                                   'Save Changes',
//                                   maxLines: 1,
//                                   overflow: TextOverflow.ellipsis,
//                                   style: TextStyle(
//                                     fontWeight: FontWeight.w700,
//                                   ),
//                                 ),
//                         ),
//                       ),
//                     ],
//                   ),
//                 ],
//               ),
//             ),
//           ),
//         ),
//       ),
//     );
//   }
// }

// // =============================================================
// // 2) TUTOR PROFILE (student-facing viewer)
// //
// // Complete tutor record opened by the "View Profile" button on the
// // Compare Tutors screen.
// //
// // GET api/Student/tutor-profile/{tutorId}
// // =============================================================

// class TutorProfile extends StatefulWidget {
//   final int tutorId;
//   final int? courseId;
//   final String? courseName;
//   final String? initialTutorName;

//   const TutorProfile({
//     super.key,
//     required this.tutorId,
//     this.courseId,
//     this.courseName,
//     this.initialTutorName,
//   });

//   @override
//   State<TutorProfile> createState() => _TutorProfileState();
// }

// class _TutorProfileState extends State<TutorProfile> {
//   static const Color primaryColor = CompareColors.primary;
//   static const Color darkPrimaryColor = CompareColors.darkPrimary;
//   static const Color backgroundColor = CompareColors.background;

//   Map<String, dynamic>? _profile;
//   bool _isLoading = true;
//   String _errorMessage = '';

//   @override
//   void initState() {
//     super.initState();
//     _loadProfile();
//   }

//   // ============================================================
//   // BACK
//   // ============================================================

//   void _goBack() {
//     Navigator.of(context).maybePop();
//   }

//   // ============================================================
//   // DATA
//   // ============================================================

//   Future<void> _loadProfile() async {
//     setState(() {
//       _isLoading = true;
//       _errorMessage = '';
//     });

//     try {
//       final String endpoint =
//           '/api/Student/tutor-profile/${widget.tutorId}'
//           '${widget.courseId != null ? '?courseId=${widget.courseId}' : ''}';

//       final response = await ApiClient.get(endpoint);
//       final dynamic data = await ApiClient.decodeJson(response);

//       if (!mounted) return;

//       if (response.statusCode >= 200 &&
//           response.statusCode < 300 &&
//           data is Map) {
//         setState(() {
//           _profile = Map<String, dynamic>.from(data);
//           _isLoading = false;
//         });
//         return;
//       }

//       setState(() {
//         _isLoading = false;
//         _profile = null;
//         _errorMessage = _extractErrorMessage(
//           data,
//           'Unable to load this tutor profile.',
//         );
//       });
//     } catch (error) {
//       if (!mounted) return;

//       setState(() {
//         _isLoading = false;
//         _profile = null;
//         _errorMessage = error
//             .toString()
//             .replaceFirst('Exception: ', '')
//             .replaceFirst('Exception', 'Unable to load this tutor profile.');
//       });
//     }
//   }

//   String _extractErrorMessage(dynamic data, String fallback) {
//     if (data is Map) {
//       final dynamic message = data['message'] ?? data['error'];

//       if (message != null && message.toString().trim().isNotEmpty) {
//         return message.toString();
//       }
//     }

//     return fallback;
//   }

//   // ============================================================
//   // SMALL HELPERS
//   // ============================================================

//   String _text(dynamic value, [String fallback = 'Not provided']) {
//     if (value == null) return fallback;

//     final String text = value.toString().trim();

//     if (text.isEmpty || text.toLowerCase() == 'null') return fallback;

//     return text;
//   }

//   double _toDouble(dynamic value) {
//     if (value is num) return value.toDouble();

//     return double.tryParse(value?.toString().trim() ?? '') ?? 0;
//   }

//   int _toInt(dynamic value) {
//     if (value is num) return value.toInt();

//     return int.tryParse(value?.toString().trim() ?? '') ?? 0;
//   }

//   String _formatFee(dynamic value) {
//     if (value == null) return 'Not provided';

//     final double? amount = double.tryParse(value.toString());

//     if (amount == null) return 'Not provided';

//     final String formatted = amount == amount.roundToDouble()
//         ? amount.toStringAsFixed(0)
//         : amount.toStringAsFixed(2);

//     return 'Rs. $formatted / hour';
//   }

//   String _formatDate(dynamic value) {
//     if (value == null) return '';

//     final DateTime? date = DateTime.tryParse(value.toString());

//     if (date == null) return value.toString();

//     final String day = date.day.toString().padLeft(2, '0');
//     final String month = date.month.toString().padLeft(2, '0');

//     return '$day/$month/${date.year}';
//   }

//   // ============================================================
//   // BUILD
//   // ============================================================

//   @override
//   Widget build(BuildContext context) {
//     final String name = _text(
//       _profile?['tutor_name'],
//       widget.initialTutorName ?? 'Tutor',
//     );

//     return Scaffold(
//       backgroundColor: backgroundColor,
//       appBar: AppBar(
//         elevation: 0,
//         backgroundColor: Colors.white,
//         surfaceTintColor: Colors.white,
//         foregroundColor: CompareColors.text,
//         centerTitle: true,
//         // BACK ARROW: returns to the previous screen.
//         leading: IconButton(
//           tooltip: 'Back',
//           icon: const Icon(Icons.arrow_back_rounded),
//           onPressed: _goBack,
//         ),
//         // OVERFLOW FIX: Column is now mainAxisSize.min and both texts
//         // are single-line with ellipsis, so a large font size or a long
//         // tutor name can never push the title past the AppBar height.
//         title: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             const Text(
//               'TUTOR PROFILE',
//               maxLines: 1,
//               style: TextStyle(
//                 color: primaryColor,
//                 fontSize: 10,
//                 fontWeight: FontWeight.bold,
//                 letterSpacing: 1.5,
//               ),
//             ),
//             const SizedBox(height: 2),
//             Text(
//               name,
//               maxLines: 1,
//               overflow: TextOverflow.ellipsis,
//               style: const TextStyle(
//                 fontSize: 15,
//                 fontWeight: FontWeight.bold,
//                 color: CompareColors.text,
//               ),
//             ),
//           ],
//         ),
//         actions: [
//           // FAVOURITE TUTORS: save / remove this tutor from the
//           // student's favourite list (heart icon).
//           FavouriteHeartButton(
//             tutorId: widget.tutorId,
//             tutorName: name,
//             iconSize: 22,
//           ),
//           const SizedBox(width: 4),
//         ],
//       ),
//       body: _buildBody(name),
//     );
//   }

//   Widget _buildBody(String name) {
//     if (_isLoading) {
//       return const Center(
//         child: CircularProgressIndicator(color: primaryColor),
//       );
//     }

//     if (_errorMessage.isNotEmpty || _profile == null) {
//       return Center(
//         child: SingleChildScrollView(
//           padding: const EdgeInsets.all(24),
//           child: Column(
//             mainAxisSize: MainAxisSize.min,
//             children: [
//               Icon(
//                 Icons.person_off_outlined,
//                 size: 46,
//                 color: Colors.grey.shade400,
//               ),
//               const SizedBox(height: 14),
//               Text(
//                 _errorMessage.isEmpty
//                     ? 'Unable to load this tutor profile.'
//                     : _errorMessage,
//                 textAlign: TextAlign.center,
//                 style: const TextStyle(
//                   fontSize: 13,
//                   height: 1.5,
//                   color: Colors.black54,
//                 ),
//               ),
//               const SizedBox(height: 16),
//               ElevatedButton.icon(
//                 onPressed: _loadProfile,
//                 icon: const Icon(Icons.refresh, size: 18),
//                 label: const Text('Try again'),
//                 style: ElevatedButton.styleFrom(
//                   backgroundColor: primaryColor,
//                   foregroundColor: Colors.white,
//                   elevation: 0,
//                   shape: RoundedRectangleBorder(
//                     borderRadius: BorderRadius.circular(11),
//                   ),
//                 ),
//               ),
//             ],
//           ),
//         ),
//       );
//     }

//     final Map<String, dynamic> profile = _profile!;
//     final List<dynamic> courses =
//         profile['courses'] is List ? profile['courses'] as List : <dynamic>[];
//     final List<dynamic> previousTeachers = profile['previous_teachers'] is List
//         ? profile['previous_teachers'] as List
//         : <dynamic>[];
//     final List<dynamic> languages = profile['programming_languages'] is List
//         ? profile['programming_languages'] as List
//         : <dynamic>[];
//     final List<dynamic> reviews =
//         profile['reviews'] is List ? profile['reviews'] as List : <dynamic>[];

//     return RefreshIndicator(
//       color: primaryColor,
//       onRefresh: _loadProfile,
//       child: ListView(
//         physics: const AlwaysScrollableScrollPhysics(),
//         padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
//         children: [
//           _buildHeaderCard(profile, name),
//           const SizedBox(height: 14),
//           _buildFactsCard(profile),
//           if (courses.isNotEmpty) ...[
//             const SizedBox(height: 14),
//             _buildCoursesCard(courses),
//           ],
//           if (previousTeachers.isNotEmpty) ...[
//             const SizedBox(height: 14),
//             _buildPreviousTeachersCard(previousTeachers),
//           ],
//           if (languages.isNotEmpty) ...[
//             const SizedBox(height: 14),
//             _buildLanguagesCard(languages),
//           ],
//           if (reviews.isNotEmpty) ...[
//             const SizedBox(height: 14),
//             _buildReviewsCard(reviews),
//           ],
//         ],
//       ),
//     );
//   }

//   // ============================================================
//   // CARDS
//   // ============================================================

//   Widget _card({required Widget child}) {
//     return Container(
//       width: double.infinity,
//       padding: const EdgeInsets.all(15),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(16),
//         border: Border.all(color: const Color(0xFFE3E8EA)),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.03),
//             blurRadius: 10,
//             offset: const Offset(0, 3),
//           ),
//         ],
//       ),
//       child: child,
//     );
//   }

//   Widget _sectionTitle(IconData icon, String title) {
//     return Row(
//       children: [
//         Icon(icon, size: 17, color: primaryColor),
//         const SizedBox(width: 8),
//         Expanded(
//           child: Text(
//             title,
//             maxLines: 1,
//             overflow: TextOverflow.ellipsis,
//             style: const TextStyle(
//               fontSize: 13,
//               fontWeight: FontWeight.bold,
//               color: CompareColors.text,
//             ),
//           ),
//         ),
//       ],
//     );
//   }

//   Widget _buildHeaderCard(Map<String, dynamic> profile, String name) {
//     final String initials = name
//         .trim()
//         .split(RegExp(r'\s+'))
//         .where((String word) => word.isNotEmpty)
//         .map((String word) => word[0])
//         .take(2)
//         .join()
//         .toUpperCase();

//     final double rating = _toDouble(profile['average_rating']);
//     final int reviews = _toInt(profile['total_reviews']);
//     final String? picture = profile['profile_picture_url']?.toString();

//     return _card(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             children: [
//               if (picture != null && picture.isNotEmpty)
//                 ClipOval(
//                   child: Image.network(
//                     picture,
//                     width: 62,
//                     height: 62,
//                     fit: BoxFit.cover,
//                     errorBuilder: (_, __, ___) =>
//                         _avatarBox(initials.isEmpty ? 'T' : initials),
//                   ),
//                 )
//               else
//                 _avatarBox(initials.isEmpty ? 'T' : initials),
//               const SizedBox(width: 13),
//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       name,
//                       style: const TextStyle(
//                         fontSize: 16,
//                         fontWeight: FontWeight.bold,
//                         color: CompareColors.text,
//                       ),
//                     ),
//                     const SizedBox(height: 5),
//                     Row(
//                       children: [
//                         const Icon(
//                           Icons.star_rounded,
//                           size: 16,
//                           color: Colors.amber,
//                         ),
//                         const SizedBox(width: 4),
//                         Expanded(
//                           child: Text(
//                             reviews == 0
//                                 ? 'No reviews yet'
//                                 : '${rating.toStringAsFixed(1)} ($reviews reviews)',
//                             maxLines: 1,
//                             overflow: TextOverflow.ellipsis,
//                             style: const TextStyle(
//                               fontSize: 11.5,
//                               fontWeight: FontWeight.w600,
//                               color: Colors.black54,
//                             ),
//                           ),
//                         ),
//                       ],
//                     ),
//                     const SizedBox(height: 7),
//                     Wrap(
//                       spacing: 6,
//                       runSpacing: 6,
//                       children: [
//                         _pill(
//                           _text(profile['teaching_mode'], 'Mode not set'),
//                           primaryColor,
//                         ),
//                         if (_text(profile['tutor_status'], '').isNotEmpty)
//                           _pill(
//                             _text(profile['tutor_status']),
//                             Colors.blueGrey,
//                           ),
//                       ],
//                     ),
//                   ],
//                 ),
//               ),
//             ],
//           ),
//           if (widget.courseName != null) ...[
//             const SizedBox(height: 13),
//             Container(
//               width: double.infinity,
//               padding: const EdgeInsets.all(10),
//               decoration: BoxDecoration(
//                 color: CompareColors.highlight,
//                 borderRadius: BorderRadius.circular(10),
//                 border: Border.all(color: const Color(0xFFC9E7E0)),
//               ),
//               child: Row(
//                 children: [
//                   const Icon(
//                     Icons.menu_book_outlined,
//                     size: 15,
//                     color: darkPrimaryColor,
//                   ),
//                   const SizedBox(width: 7),
//                   Expanded(
//                     child: Text(
//                       'Comparing for ${widget.courseName}',
//                       style: const TextStyle(
//                         fontSize: 11.5,
//                         fontWeight: FontWeight.w600,
//                         color: darkPrimaryColor,
//                       ),
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//           ],
//         ],
//       ),
//     );
//   }

//   Widget _avatarBox(String initials) {
//     return Container(
//       height: 62,
//       width: 62,
//       decoration: BoxDecoration(
//         color: const Color(0xFFE8F5F2),
//         borderRadius: BorderRadius.circular(16),
//         border: Border.all(color: const Color(0xFFC9E7E0)),
//       ),
//       child: Center(
//         child: Text(
//           initials,
//           style: const TextStyle(
//             fontSize: 20,
//             fontWeight: FontWeight.bold,
//             color: primaryColor,
//           ),
//         ),
//       ),
//     );
//   }

//   Widget _pill(String text, Color color) {
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
//       decoration: BoxDecoration(
//         color: color.withOpacity(0.10),
//         borderRadius: BorderRadius.circular(20),
//         border: Border.all(color: color.withOpacity(0.35)),
//       ),
//       child: Text(
//         text,
//         style: TextStyle(
//           fontSize: 10,
//           fontWeight: FontWeight.bold,
//           color: color,
//         ),
//       ),
//     );
//   }

//   Widget _buildFactsCard(Map<String, dynamic> profile) {
//     final int? selectedCourseId = widget.courseId;
//     final List<dynamic> courses =
//         profile['courses'] is List ? profile['courses'] as List : <dynamic>[];

//     dynamic selectedCourse;
//     if (selectedCourseId != null) {
//       for (final dynamic course in courses) {
//         if (course is Map && _toInt(course['course_id']) == selectedCourseId) {
//           selectedCourse = course;
//           break;
//         }
//       }
//     }

//     return _card(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           _sectionTitle(Icons.badge_outlined, 'Tutor details'),
//           const SizedBox(height: 12),
//           _factRow(
//             Icons.school_outlined,
//             'Qualification',
//             _text(profile['qualification']),
//           ),
//           _factRow(
//             Icons.workspace_premium_outlined,
//             'Experience',
//             profile['experience'] == null
//                 ? 'Not provided'
//                 : '${_toInt(profile['experience'])} year(s)',
//           ),
//           _factRow(
//             Icons.payments_outlined,
//             selectedCourse != null
//                 ? 'Hourly fee (${_text(selectedCourse['course_title'], 'this course')})'
//                 : 'Hourly fee',
//             _formatFee(selectedCourse?['hourly_rate']),
//             valueColor: primaryColor,
//           ),
//           _factRow(
//             Icons.star_border_rounded,
//             selectedCourseId != null
//                 ? 'Rating for this course'
//                 : 'Average rating',
//             selectedCourseId != null
//                 ? (_toInt(profile['selected_course_total_reviews']) == 0
//                     ? 'No reviews yet'
//                     : '${_toDouble(profile['selected_course_rating']).toStringAsFixed(1)} '
//                         '(${_toInt(profile['selected_course_total_reviews'])} reviews)')
//                 : (_toInt(profile['total_reviews']) == 0
//                     ? 'No reviews yet'
//                     : '${_toDouble(profile['average_rating']).toStringAsFixed(1)} '
//                         '(${_toInt(profile['total_reviews'])} reviews)'),
//           ),
//           _factRow(
//             Icons.location_on_outlined,
//             'Location',
//             _text(profile['location'], 'Location unavailable'),
//           ),
//           _factRow(
//             Icons.groups_outlined,
//             'Teaching mode',
//             _text(profile['teaching_mode']),
//           ),
//           if (selectedCourse != null) ...[
//             _factRow(
//               Icons.account_balance_outlined,
//               'Institute (this course)',
//               _text(selectedCourse['institute']),
//             ),
//             _factRow(
//               Icons.grade_outlined,
//               'Grade (this course)',
//               _text(selectedCourse['grade']),
//             ),
//           ],
//         ],
//       ),
//     );
//   }

//   Widget _factRow(
//     IconData icon,
//     String label,
//     String value, {
//     Color? valueColor,
//   }) {
//     return Padding(
//       padding: const EdgeInsets.only(bottom: 9),
//       child: Row(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Icon(icon, size: 15, color: const Color(0xFF90A4AE)),
//           const SizedBox(width: 9),
//           Expanded(
//             flex: 4,
//             child: Text(
//               label,
//               style: const TextStyle(
//                 fontSize: 11.5,
//                 color: Color(0xFF78909C),
//                 fontWeight: FontWeight.w600,
//               ),
//             ),
//           ),
//           Expanded(
//             flex: 6,
//             child: Text(
//               value,
//               style: TextStyle(
//                 fontSize: 11.5,
//                 fontWeight: FontWeight.w700,
//                 color: valueColor ?? CompareColors.text,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildCoursesCard(List<dynamic> courses) {
//     return _card(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           _sectionTitle(Icons.menu_book_outlined, 'Courses & hourly fees'),
//           const SizedBox(height: 10),
//           for (final dynamic item in courses)
//             if (item is Map)
//               Container(
//                 margin: const EdgeInsets.only(bottom: 8),
//                 padding: const EdgeInsets.all(10),
//                 decoration: BoxDecoration(
//                   color: const Color(0xFFF7FAFA),
//                   borderRadius: BorderRadius.circular(10),
//                   border: Border.all(color: const Color(0xFFE8EEEE)),
//                 ),
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Row(
//                       children: [
//                         Expanded(
//                           child: Text(
//                             _text(item['course_title'], 'Course'),
//                             style: const TextStyle(
//                               fontSize: 12.5,
//                               fontWeight: FontWeight.bold,
//                               color: CompareColors.text,
//                             ),
//                           ),
//                         ),
//                         const SizedBox(width: 8),
//                         Text(
//                           _formatFee(item['hourly_rate']),
//                           style: const TextStyle(
//                             fontSize: 12,
//                             fontWeight: FontWeight.bold,
//                             color: primaryColor,
//                           ),
//                         ),
//                       ],
//                     ),
//                     const SizedBox(height: 5),
//                     Text(
//                       'Grade: ${_text(item['grade'])}  •  '
//                       'Institute: ${_text(item['institute'])}',
//                       style: const TextStyle(
//                         fontSize: 10.5,
//                         color: Colors.black54,
//                         height: 1.35,
//                       ),
//                     ),
//                     if (item['lab_completed'] == true)
//                       const Padding(
//                         padding: EdgeInsets.only(top: 3),
//                         child: Text(
//                           'Lab completed',
//                           style: TextStyle(
//                             fontSize: 10.5,
//                             fontWeight: FontWeight.w600,
//                             color: Colors.green,
//                           ),
//                         ),
//                       ),
//                   ],
//                 ),
//               ),
//         ],
//       ),
//     );
//   }

//   Widget _buildPreviousTeachersCard(List<dynamic> teachers) {
//     return _card(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           _sectionTitle(
//               Icons.person_search_outlined, 'Previously studied under'),
//           const SizedBox(height: 10),
//           for (final dynamic item in teachers)
//             if (item is Map)
//               Container(
//                 width: double.infinity,
//                 margin: const EdgeInsets.only(bottom: 7),
//                 padding: const EdgeInsets.all(10),
//                 decoration: BoxDecoration(
//                   color: const Color(0xFFF7FAFA),
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       _text(item['teacher_name'], 'Teacher'),
//                       style: const TextStyle(
//                         fontSize: 12,
//                         fontWeight: FontWeight.bold,
//                       ),
//                     ),
//                     const SizedBox(height: 3),
//                     Text(
//                       'Institute: ${_text(item['institute'])}'
//                       '${item['study_year'] == null ? '' : '  •  Year: ${_toInt(item['study_year'])}'}',
//                       style: const TextStyle(
//                         fontSize: 10.5,
//                         color: Colors.black54,
//                       ),
//                     ),
//                     if (_text(item['description'], '').isNotEmpty)
//                       Padding(
//                         padding: const EdgeInsets.only(top: 3),
//                         child: Text(
//                           _text(item['description']),
//                           style: const TextStyle(
//                             fontSize: 10.5,
//                             color: Colors.black54,
//                             height: 1.35,
//                           ),
//                         ),
//                       ),
//                   ],
//                 ),
//               ),
//         ],
//       ),
//     );
//   }

//   Widget _buildLanguagesCard(List<dynamic> languages) {
//     final Set<String> names = <String>{};

//     for (final dynamic item in languages) {
//       if (item is Map) {
//         final String name = _text(item['language_name'], '');

//         if (name.isNotEmpty) names.add(name);
//       }
//     }

//     if (names.isEmpty) return const SizedBox.shrink();

//     return _card(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           _sectionTitle(Icons.code, 'Programming languages'),
//           const SizedBox(height: 10),
//           Wrap(
//             spacing: 7,
//             runSpacing: 7,
//             children: [
//               for (final String name in names)
//                 Container(
//                   padding: const EdgeInsets.symmetric(
//                     horizontal: 11,
//                     vertical: 6,
//                   ),
//                   decoration: BoxDecoration(
//                     color: Colors.deepPurple.shade50,
//                     borderRadius: BorderRadius.circular(20),
//                   ),
//                   child: Text(
//                     name,
//                     style: TextStyle(
//                       fontSize: 11,
//                       fontWeight: FontWeight.w600,
//                       color: Colors.deepPurple.shade700,
//                     ),
//                   ),
//                 ),
//             ],
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildReviewsCard(List<dynamic> reviews) {
//     return _card(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           _sectionTitle(Icons.rate_review_outlined, 'Student reviews'),
//           const SizedBox(height: 10),
//           for (final dynamic item in reviews)
//             if (item is Map)
//               Container(
//                 width: double.infinity,
//                 margin: const EdgeInsets.only(bottom: 8),
//                 padding: const EdgeInsets.all(10),
//                 decoration: BoxDecoration(
//                   color: const Color(0xFFF7FAFA),
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Row(
//                       children: [
//                         Row(
//                           children: [
//                             for (int i = 1; i <= 5; i++)
//                               Icon(
//                                 i <= _toInt(item['rating'])
//                                     ? Icons.star_rounded
//                                     : Icons.star_border_rounded,
//                                 size: 13,
//                                 color: Colors.amber,
//                               ),
//                           ],
//                         ),
//                         const Spacer(),
//                         Text(
//                           _formatDate(item['feedback_date']),
//                           style: const TextStyle(
//                             fontSize: 9.5,
//                             color: Color(0xFF90A4AE),
//                           ),
//                         ),
//                       ],
//                     ),
//                     const SizedBox(height: 4),
//                     Text(
//                       _text(item['comment'], ''),
//                       style: const TextStyle(
//                         fontSize: 11.5,
//                         height: 1.4,
//                         color: Colors.black87,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//         ],
//       ),
//     );
//   }
// }











































// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/CompareWidgets.dart';
// import 'package:house_of_tutor/FavouriteTutorWidgets.dart';
// import 'package:house_of_tutor/MapLocationScreen.dart';
// import 'package:house_of_tutor/TutorDashboard.dart';
// import 'package:house_of_tutor/services/api_client.dart';
// import 'package:latlong2/latlong.dart';

// // =============================================================
// // THIS FILE CONTAINS TWO SCREENS
// //
// // 1) TutorMyProfile  -> the LOGGED-IN TUTOR's own profile
// //                       (view + edit). Used from the Tutor drawer.
// //                       GET /api/Tutor/my-profile
// //                       PUT /api/Tutor/edit-profile
// //
// // 2) TutorProfile    -> a tutor's profile as seen by a STUDENT
// //                       (opened from Compare Tutors / favourites).
// //                       GET /api/Student/tutor-profile/{tutorId}
// //
// // TutorMyProfile.dart is no longer needed: delete that file and
// // import this file (TutorProfile.dart) instead.
// // =============================================================

// // =============================================================
// // 1) TUTOR MY PROFILE (own profile)
// // =============================================================

// class TutorMyProfile extends StatefulWidget {
//   const TutorMyProfile({super.key});

//   @override
//   State<TutorMyProfile> createState() => _TutorMyProfileState();
// }

// class _TutorMyProfileState extends State<TutorMyProfile> {
//   // ============================================================
//   // THEME
//   // ============================================================

//   final Color mainColor = const Color(0xff1E8E7E);
//   final Color backgroundColor = const Color(0xffF4F6F8);

//   // ============================================================
//   // STATE
//   // ============================================================

//   bool isLoading = true;
//   bool isSaving = false;

//   Map<String, dynamic> profileData = <String, dynamic>{};

//   String errorMessage = '';

//   // ============================================================
//   // INIT
//   // ============================================================

//   @override
//   void initState() {
//     super.initState();
//     fetchTutorProfile();
//   }

//   // ============================================================
//   // BACK
//   //
//   // Goes to the previous screen. If there is no previous screen
//   // (screen was opened with pushReplacement) go to the dashboard
//   // so the user is never stuck on a black screen.
//   // ============================================================

//   void _goBack() {
//     final navigator = Navigator.of(context);

//     if (navigator.canPop()) {
//       navigator.pop();
//       return;
//     }

//     navigator.pushReplacement(
//       MaterialPageRoute(builder: (_) => const TutorDashboard()),
//     );
//   }

//   // ============================================================
//   // GET TUTOR PROFILE API
//   // GET /api/Tutor/my-profile
//   // ============================================================

//   Future<void> fetchTutorProfile({bool showLoader = true}) async {
//     if (showLoader && mounted) {
//       setState(() {
//         isLoading = true;
//         errorMessage = '';
//       });
//     }

//     try {
//       final response = await ApiClient.get(
//         '/api/Tutor/my-profile',
//       );

//       final data = await ApiClient.decodeJson(response);

//       if (!mounted) return;

//       if (response.statusCode == 200) {
//         if (data is Map) {
//           final dynamic profile = data['data'] is Map ? data['data'] : data;

//           setState(() {
//             profileData = Map<String, dynamic>.from(profile as Map);
//             isLoading = false;
//             errorMessage = '';
//           });
//         } else {
//           setState(() {
//             isLoading = false;
//             errorMessage = 'Invalid profile response from server.';
//           });
//         }
//       } else {
//         setState(() {
//           isLoading = false;
//           errorMessage = data is Map
//               ? (data['message'] ?? 'Failed to load profile').toString()
//               : 'Failed to load profile';
//         });
//       }
//     } catch (e) {
//       if (!mounted) return;

//       setState(() {
//         isLoading = false;
//         errorMessage = 'Unable to connect to server. Please try again.';
//       });
//     }
//   }

//   // ============================================================
//   // EXTENDED TEACHING RADIUS
//   //
//   // "I Also Teach Outside My Radius" (Visiting tutors only).
//   //  - OFF: normal radius only, normal fee.
//   //  - ON : a "Maximum Extended Radius (KM)" greater than the
//   //         normal radius is required. Students outside the
//   //         normal radius but within the extended radius are
//   //         charged DOUBLE the normal teaching fee.
//   // All radius values are validated again on the backend.
//   // ============================================================

//   bool get _isVisitingTutor =>
//       (profileData['teaching_mode'] ?? '').toString().trim().toLowerCase() ==
//       'visiting';

//   bool get _teachOutsideRadius =>
//       profileData['teach_outside_radius'] == true ||
//       profileData['accept_outside_radius'] == true;

//   String get _maximumExtendedRadiusText {
//     final value = profileData['maximum_extended_radius'];
//     if (value == null || value.toString().trim().isEmpty) return '';
//     return value.toString();
//   }

//   Future<void> _setOutsideRadiusTeaching(bool enabled) async {
//     if (isSaving) return;

//     if (!enabled) {
//       // Turning the option off needs no extra input.
//       await _callOutsideRadiusSetting(false, null);
//       return;
//     }

//     // Turning the option on requires the Maximum Extended Radius.
//     final int? normalRadius =
//         int.tryParse((profileData['radius'] ?? '').toString().trim());

//     if (normalRadius == null || normalRadius <= 0) {
//       showMessage(
//         'Set your normal teaching radius first (Edit Profile), '
//         'then enable this option.',
//         isError: true,
//       );
//       return;
//     }

//     final double? extendedRadius =
//         await _askMaximumExtendedRadius(normalRadius);

//     if (extendedRadius == null) return; // cancelled

//     await _callOutsideRadiusSetting(true, extendedRadius);
//   }

//   /// Dialog asking for the Maximum Extended Radius (KM).
//   /// Returns null when cancelled. Validated: whole number and
//   /// GREATER than the normal radius.
//   Future<double?> _askMaximumExtendedRadius(int normalRadius) async {
//     final TextEditingController controller = TextEditingController(
//       text: _maximumExtendedRadiusText,
//     );

//     final GlobalKey<FormState> formKey = GlobalKey<FormState>();

//     final double? result = await showDialog<double>(
//       context: context,
//       builder: (dialogContext) {
//         return AlertDialog(
//           backgroundColor: Colors.white,
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(18),
//           ),
//           title: const Text(
//             'Maximum Extended Radius',
//             style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
//           ),
//           content: Form(
//             key: formKey,
//             child: Column(
//               mainAxisSize: MainAxisSize.min,
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Text(
//                   'Your normal teaching radius is $normalRadius KM. '
//                   'Enter the maximum extended radius (KM) — it must be '
//                   'greater than $normalRadius KM.',
//                   style: const TextStyle(
//                     fontSize: 12.5,
//                     color: Colors.black54,
//                     height: 1.4,
//                   ),
//                 ),
//                 const SizedBox(height: 14),
//                 TextFormField(
//                   controller: controller,
//                   autofocus: true,
//                   keyboardType: TextInputType.number,
//                   decoration: InputDecoration(
//                     labelText: 'Maximum Extended Radius (KM)',
//                     border: OutlineInputBorder(
//                       borderRadius: BorderRadius.circular(12),
//                     ),
//                   ),
//                   validator: (value) {
//                     final text = value?.trim() ?? '';
//                     final int? parsed = int.tryParse(text);
//                     if (text.isEmpty || parsed == null) {
//                       return 'Enter a whole number';
//                     }
//                     if (parsed <= normalRadius) {
//                       return 'Must be greater than your normal radius '
//                           '($normalRadius KM)';
//                     }
//                     return null;
//                   },
//                 ),
//                 const SizedBox(height: 12),
//                 Container(
//                   padding: const EdgeInsets.all(10),
//                   decoration: BoxDecoration(
//                     color: const Color(0xFFFFF4E5),
//                     borderRadius: BorderRadius.circular(10),
//                   ),
//                   child: const Text(
//                     'By enabling this option you agree to charge DOUBLE '
//                     'your normal teaching fee for students located '
//                     'outside your normal radius but within your '
//                     'extended radius. Within your normal radius the '
//                     'normal fee always applies.',
//                     style: TextStyle(
//                       fontSize: 11.5,
//                       color: Color(0xFF92400E),
//                       height: 1.4,
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ),
//           actions: [
//             TextButton(
//               onPressed: () => Navigator.pop(dialogContext),
//               child: const Text('Cancel'),
//             ),
//             ElevatedButton(
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: mainColor,
//                 foregroundColor: Colors.white,
//               ),
//               onPressed: () {
//                 if (formKey.currentState?.validate() != true) return;
//                 Navigator.pop(
//                   dialogContext,
//                   double.parse(controller.text.trim()),
//                 );
//               },
//               child: const Text('Enable'),
//             ),
//           ],
//         );
//       },
//     );

//     controller.dispose();

//     return result;
//   }

//   Future<void> _callOutsideRadiusSetting(
//     bool enabled,
//     double? maximumExtendedRadius,
//   ) async {
//     if (isSaving) return;
//     setState(() => isSaving = true);
//     try {
//       final response = await ApiClient.put(
//         '/api/Tutor/outside-radius-setting',
//         {
//           'acceptOutsideRadius': enabled,
//           'maximumExtendedRadius': maximumExtendedRadius,
//         },
//       );
//       final data = await ApiClient.decodeJson(response);
//       if (!mounted) return;
//       if (response.statusCode == 200) {
//         setState(() {
//           profileData['accept_outside_radius'] = enabled;
//           profileData['accepts_outside_radius'] = enabled;
//           profileData['teach_outside_radius'] = enabled;
//           profileData['maximum_extended_radius'] = enabled
//               ? (data is Map && data['maximum_extended_radius'] != null
//                   ? data['maximum_extended_radius']
//                   : maximumExtendedRadius)
//               : null;
//           isSaving = false;
//         });
//         showMessage(enabled
//             ? 'Extended-radius teaching enabled. Double fee applies '
//                 'outside your normal radius.'
//             : 'Extended-radius teaching disabled. Normal fee applies.');
//       } else {
//         setState(() => isSaving = false);
//         showMessage(data is Map ? (data['message'] ?? 'Could not update setting.').toString() : 'Could not update setting.', isError: true);
//       }
//     } catch (_) {
//       if (!mounted) return;
//       setState(() => isSaving = false);
//       showMessage('Unable to update the setting. Please try again.', isError: true);
//     }
//   }

//   // ============================================================
//   // PUT EDIT PROFILE API
//   // PUT /api/Tutor/edit-profile
//   // ============================================================

//   Future<bool> updateTutorProfile({
//     required String fullName,
//     required String phone,
//     required String cnic,
//     required String qualification,
//     required String experience,
//     required String radius,
//     required String location,
//     required String latitude,
//     required String longitude,
//     required bool teachOutsideRadius,
//     required String maximumExtendedRadius,
//   }) async {
//     if (!mounted || isSaving) return false;

//     setState(() {
//       isSaving = true;
//     });

//     try {
//       final String latText = latitude.trim();
//       final String lngText = longitude.trim();

//       final double? lat = latText.isEmpty ? null : double.tryParse(latText);
//       final double? lng = lngText.isEmpty ? null : double.tryParse(lngText);

//       if (latText.isNotEmpty && lat == null) {
//         showMessage('Please enter a valid latitude.', isError: true);
//         return false;
//       }

//       if (lngText.isNotEmpty && lng == null) {
//         showMessage('Please enter a valid longitude.', isError: true);
//         return false;
//       }

//       // Latitude and longitude must be entered together, or both empty.
//       if ((lat == null) != (lng == null)) {
//         showMessage(
//           'Enter both latitude and longitude, or leave both empty.',
//           isError: true,
//         );
//         return false;
//       }

//       final String experienceText = experience.trim();
//       final int? experienceYears =
//           experienceText.isEmpty ? null : int.tryParse(experienceText);

//       if (experienceText.isNotEmpty && experienceYears == null) {
//         showMessage(
//           'Experience must be a whole number of years.',
//           isError: true,
//         );
//         return false;
//       }

//       final String radiusText = radius.trim();
//       final int? radiusKm =
//           radiusText.isEmpty ? null : int.tryParse(radiusText);

//       if (radiusText.isNotEmpty && radiusKm == null) {
//         showMessage('Travel radius must be a whole number.', isError: true);
//         return false;
//       }

//       // ----------------------------------------------------------
//       // EXTENDED TEACHING RADIUS VALIDATION
//       // (the backend validates everything again, server-side)
//       // ----------------------------------------------------------

//       int? maximumExtendedRadiusKm;
//       final bool visiting = _isVisitingTutor;

//       if (visiting && teachOutsideRadius) {
//         final String extendedText = maximumExtendedRadius.trim();

//         if (extendedText.isEmpty) {
//           showMessage(
//             'Enter the Maximum Extended Radius (KM), or uncheck '
//             '"I Also Teach Outside My Radius".',
//             isError: true,
//           );
//           return false;
//         }

//         maximumExtendedRadiusKm = int.tryParse(extendedText);

//         if (maximumExtendedRadiusKm == null) {
//           showMessage(
//             'Maximum Extended Radius must be a whole number.',
//             isError: true,
//           );
//           return false;
//         }

//         if (radiusKm == null || radiusKm <= 0) {
//           showMessage(
//             'Enter your normal teaching radius before enabling '
//             'extended-radius teaching.',
//             isError: true,
//           );
//           return false;
//         }

//         if (maximumExtendedRadiusKm <= radiusKm) {
//           showMessage(
//             'Maximum Extended Radius must be greater than your '
//             'normal radius ($radiusKm KM).',
//             isError: true,
//           );
//           return false;
//         }
//       }

//       final Map<String, dynamic> requestBody = {
//         'fullName': fullName.trim(),
//         'phone': phone.trim(),
//         'cnic': cnic.trim().isEmpty ? null : cnic.trim(),
//         'qualification':
//             qualification.trim().isEmpty ? null : qualification.trim(),
//         'experience': experienceYears,
//         'radius': radiusKm,
//         'location': location.trim().isEmpty ? null : location.trim(),
//         'latitude': lat,
//         'longitude': lng,

//         // EXTENDED TEACHING RADIUS (Visiting tutors only)
//         'teachOutsideRadius': visiting && teachOutsideRadius,
//         'maximumExtendedRadius':
//             visiting && teachOutsideRadius ? maximumExtendedRadiusKm : null,
//       };

//       debugPrint('Updating tutor profile...');
//       final response = await ApiClient.put(
//         '/api/Tutor/edit-profile',
//         requestBody,
//       );

//       debugPrint('TUTOR PROFILE UPDATE STATUS: ${response.statusCode}');
//       debugPrint('TUTOR PROFILE UPDATE BODY: ${response.body}');

//       final decoded = await ApiClient.decodeJson(response);

//       if (!mounted) return false;

//       if (response.statusCode == 200) {
//         Map<String, dynamic> serverValues = <String, dynamic>{};

//         if (decoded is Map) {
//           final dynamic responseData =
//               decoded['data'] is Map ? decoded['data'] : decoded;

//           if (responseData is Map) {
//             serverValues = Map<String, dynamic>.from(responseData);
//             serverValues.remove('message');
//           }
//         }

//         setState(() {
//           // Merge instead of replacing the complete profile.
//           profileData = {
//             ...profileData,
//             ...serverValues,
//           };
//         });

//         return true;
//       }

//       final String message = decoded is Map
//           ? (decoded['message'] ??
//                   decoded['title'] ??
//                   'Failed to update profile')
//               .toString()
//           : 'Failed to update profile (HTTP ${response.statusCode}).';

//       showMessage(message, isError: true);
//       return false;
//     } catch (e, stackTrace) {
//       debugPrint('TUTOR PROFILE UPDATE ERROR: $e');
//       debugPrintStack(stackTrace: stackTrace);

//       showMessage(
//         'Unable to update profile. Please try again.',
//         isError: true,
//       );
//       return false;
//     } finally {
//       if (mounted) {
//         setState(() {
//           isSaving = false;
//         });
//       }
//     }
//   }

//   // ============================================================
//   // SNACKBAR
//   // ============================================================

//   void showMessage(String message, {bool isError = false}) {
//     if (!mounted) return;

//     ScaffoldMessenger.of(context).hideCurrentSnackBar();

//     ScaffoldMessenger.of(context).showSnackBar(
//       SnackBar(
//         content: Text(message),
//         backgroundColor: isError ? Colors.red.shade700 : mainColor,
//         behavior: SnackBarBehavior.floating,
//         margin: const EdgeInsets.all(16),
//         shape: RoundedRectangleBorder(
//           borderRadius: BorderRadius.circular(12),
//         ),
//       ),
//     );
//   }

//   // ============================================================
//   // HELPERS
//   // ============================================================

//   String get initials {
//     final name = (profileData['full_name'] ?? '').toString().trim();

//     if (name.isEmpty) return 'T';

//     final parts = name.split(' ').where((e) => e.isNotEmpty).toList();

//     return parts.take(2).map((e) => e[0]).join().toUpperCase();
//   }

//   String getValue(String key) {
//     final value = profileData[key];

//     if (value == null || value.toString().trim().isEmpty) {
//       return 'Not provided';
//     }

//     return value.toString();
//   }

//   // ============================================================
//   // OPEN EDIT PROFILE DIALOG
//   // ============================================================

//   Future<void> openEditProfile() async {
//     final bool? updated = await showDialog<bool>(
//       context: context,
//       barrierDismissible: false,
//       builder: (dialogContext) {
//         return _EditTutorProfileDialog(
//           profileData: profileData,
//           mainColor: mainColor,
//           onSave: updateTutorProfile,
//           onError: (message) => showMessage(message, isError: true),
//         );
//       },
//     );

//     if (updated == true && mounted) {
//       showMessage('Profile updated successfully!');
//     }
//   }

//   // ============================================================
//   // UI BUILDING BLOCKS
//   // ============================================================

//   Widget _card({required Widget child}) {
//     return Container(
//       width: double.infinity,
//       padding: const EdgeInsets.all(19),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(18),
//         border: Border.all(
//           color: Colors.grey.shade100,
//         ),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.035),
//             blurRadius: 15,
//             offset: const Offset(0, 5),
//           ),
//         ],
//       ),
//       child: child,
//     );
//   }

//   Widget _sectionTitle(String title, String subtitle) {
//     return Padding(
//       padding: const EdgeInsets.only(left: 3),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             title,
//             style: const TextStyle(
//               fontSize: 13,
//               fontWeight: FontWeight.bold,
//               letterSpacing: 1,
//               color: Color(0xff333333),
//             ),
//           ),
//           const SizedBox(height: 4),
//           Text(
//             subtitle,
//             style: TextStyle(
//               fontSize: 12,
//               color: Colors.grey.shade500,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _infoRow({
//     required IconData icon,
//     required Color iconColor,
//     required Color iconBg,
//     required String title,
//     required String value,
//   }) {
//     return Row(
//       children: [
//         Container(
//           height: 43,
//           width: 43,
//           decoration: BoxDecoration(
//             color: iconBg,
//             borderRadius: BorderRadius.circular(12),
//           ),
//           child: Icon(
//             icon,
//             color: iconColor,
//             size: 21,
//           ),
//         ),
//         const SizedBox(width: 13),
//         Expanded(
//           child: Column(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               Text(
//                 title,
//                 style: TextStyle(
//                   fontSize: 11,
//                   color: Colors.grey.shade500,
//                   fontWeight: FontWeight.w500,
//                 ),
//               ),
//               const SizedBox(height: 5),
//               Text(
//                 value,
//                 style: const TextStyle(
//                   fontSize: 14,
//                   fontWeight: FontWeight.w600,
//                   color: Color(0xff333333),
//                 ),
//               ),
//             ],
//           ),
//         ),
//       ],
//     );
//   }

//   // ============================================================
//   // ERROR VIEW
//   // ============================================================

//   Widget _buildErrorView() {
//     return Center(
//       child: SingleChildScrollView(
//         padding: const EdgeInsets.all(30),
//         child: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             Icon(
//               Icons.error_outline_rounded,
//               size: 48,
//               color: Colors.red.shade300,
//             ),
//             const SizedBox(height: 14),
//             Text(
//               errorMessage.isEmpty
//                   ? 'Unable to load your profile.'
//                   : errorMessage,
//               textAlign: TextAlign.center,
//               style: TextStyle(
//                 fontSize: 13.5,
//                 color: Colors.grey.shade600,
//                 height: 1.5,
//               ),
//             ),
//             const SizedBox(height: 18),
//             ElevatedButton.icon(
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: mainColor,
//                 foregroundColor: Colors.white,
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(12),
//                 ),
//               ),
//               onPressed: () => fetchTutorProfile(),
//               icon: const Icon(Icons.refresh_rounded),
//               label: const Text('Try again'),
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   // ============================================================
//   // BUILD
//   // ============================================================

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: backgroundColor,
//       appBar: AppBar(
//         backgroundColor: Colors.white,
//         surfaceTintColor: Colors.transparent,
//         elevation: 0,
//         scrolledUnderElevation: 0,
//         centerTitle: true,
//         leading: IconButton(
//           tooltip: 'Back',
//           icon: const Icon(Icons.arrow_back_rounded, color: Color(0xff333333)),
//           onPressed: _goBack,
//         ),
//         title: const Text(
//           'My Profile',
//           maxLines: 1,
//           overflow: TextOverflow.ellipsis,
//           style: TextStyle(
//             color: Color(0xff333333),
//             fontSize: 17,
//             fontWeight: FontWeight.w800,
//           ),
//         ),
//         actions: [
//           IconButton(
//             tooltip: 'Edit profile',
//             icon: Icon(Icons.edit_rounded, color: mainColor),
//             onPressed: isLoading ? null : openEditProfile,
//           ),
//           const SizedBox(width: 4),
//         ],
//         bottom: const PreferredSize(
//           preferredSize: Size.fromHeight(1),
//           child: Divider(height: 1, thickness: 1, color: Color(0xFFE7EDF2)),
//         ),
//       ),
//       body: isLoading
//           ? Center(
//               child: CircularProgressIndicator(color: mainColor),
//             )
//           : (errorMessage.isNotEmpty || profileData.isEmpty)
//               ? _buildErrorView()
//               : RefreshIndicator(
//                   color: mainColor,
//                   onRefresh: () => fetchTutorProfile(showLoader: false),
//                   child: SingleChildScrollView(
//                     physics: const AlwaysScrollableScrollPhysics(),
//                     padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
//                     child: Column(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         // ---- HEADER CARD ----
//                         _card(
//                           child: Row(
//                             children: [
//                               Container(
//                                 height: 64,
//                                 width: 64,
//                                 decoration: BoxDecoration(
//                                   color: const Color(0xFFE8F5F2),
//                                   borderRadius: BorderRadius.circular(18),
//                                 ),
//                                 child: Center(
//                                   child: Text(
//                                     initials,
//                                     style: TextStyle(
//                                       fontSize: 23,
//                                       fontWeight: FontWeight.bold,
//                                       color: mainColor,
//                                     ),
//                                   ),
//                                 ),
//                               ),
//                               const SizedBox(width: 15),
//                               Expanded(
//                                 child: Column(
//                                   crossAxisAlignment: CrossAxisAlignment.start,
//                                   children: [
//                                     Text(
//                                       getValue('full_name'),
//                                       maxLines: 1,
//                                       overflow: TextOverflow.ellipsis,
//                                       style: const TextStyle(
//                                         fontSize: 17,
//                                         fontWeight: FontWeight.bold,
//                                         color: Color(0xff333333),
//                                       ),
//                                     ),
//                                     const SizedBox(height: 5),
//                                     Text(
//                                       getValue('email'),
//                                       maxLines: 1,
//                                       overflow: TextOverflow.ellipsis,
//                                       style: TextStyle(
//                                         fontSize: 12.5,
//                                         color: Colors.grey.shade600,
//                                       ),
//                                     ),
//                                     const SizedBox(height: 8),
//                                     Container(
//                                       padding: const EdgeInsets.symmetric(
//                                         horizontal: 10,
//                                         vertical: 4,
//                                       ),
//                                       decoration: BoxDecoration(
//                                         color: const Color(0xFFE8F5F2),
//                                         borderRadius: BorderRadius.circular(20),
//                                       ),
//                                       child: Text(
//                                         getValue('teaching_mode'),
//                                         maxLines: 1,
//                                         overflow: TextOverflow.ellipsis,
//                                         style: TextStyle(
//                                           fontSize: 11,
//                                           fontWeight: FontWeight.w700,
//                                           color: mainColor,
//                                         ),
//                                       ),
//                                     ),
//                                   ],
//                                 ),
//                               ),
//                             ],
//                           ),
//                         ),

//                         const SizedBox(height: 22),

//                         _sectionTitle(
//                           'PROFESSIONAL DETAILS',
//                           'Qualification, experience and travel radius.',
//                         ),
//                         const SizedBox(height: 12),

//                         _card(
//                           child: Column(
//                             children: [
//                               _infoRow(
//                                 icon: Icons.school_outlined,
//                                 iconColor: mainColor,
//                                 iconBg: const Color(0xFFE8F5F2),
//                                 title: 'Qualification',
//                                 value: getValue('qualification'),
//                               ),
//                               const SizedBox(height: 15),
//                               Divider(color: Colors.grey.shade100, height: 1),
//                               const SizedBox(height: 15),
//                               _infoRow(
//                                 icon: Icons.workspace_premium_outlined,
//                                 iconColor: const Color(0xFFB45309),
//                                 iconBg: const Color(0xFFFFF4E5),
//                                 title: 'Experience',
//                                 value: getValue('experience') == 'Not provided'
//                                     ? 'Not provided'
//                                     : '${getValue('experience')} years',
//                               ),
//                               const SizedBox(height: 15),
//                               Divider(color: Colors.grey.shade100, height: 1),
//                               const SizedBox(height: 15),
//                               _infoRow(
//                                 icon: Icons.social_distance_outlined,
//                                 iconColor: const Color(0xFF2563EB),
//                                 iconBg: const Color(0xFFE7F0FF),
//                                 title: 'Travel radius',
//                                 value: getValue('radius') == 'Not provided'
//                                     ? 'Not provided'
//                                     : '${getValue('radius')} km',
//                               ),
//                               if (_isVisitingTutor) ...[
//                                 const SizedBox(height: 15),
//                                 Divider(color: Colors.grey.shade100, height: 1),
//                                 const SizedBox(height: 15),
//                                 _infoRow(
//                                   icon: Icons.bolt_outlined,
//                                   iconColor: const Color(0xFFB45309),
//                                   iconBg: const Color(0xFFFFF4E5),
//                                   title: 'Extended teaching radius',
//                                   value: !_teachOutsideRadius
//                                       ? 'Off — normal radius only, normal fee'
//                                       : (_maximumExtendedRadiusText.isEmpty
//                                           ? 'Enabled'
//                                           : 'Up to $_maximumExtendedRadiusText km '
//                                               '(double fee beyond '
//                                               '${getValue('radius')} km)'),
//                                 ),
//                               ],
//                             ],
//                           ),
//                         ),

//                         const SizedBox(height: 22),

//                         if (_isVisitingTutor) ...[
//                           _card(
//                             child: Column(
//                               crossAxisAlignment: CrossAxisAlignment.start,
//                               children: [
//                                 SwitchListTile.adaptive(
//                                   contentPadding: EdgeInsets.zero,
//                                   activeColor: mainColor,
//                                   value: _teachOutsideRadius,
//                                   onChanged:
//                                       isSaving ? null : _setOutsideRadiusTeaching,
//                                   title: const Text(
//                                     'I Also Teach Outside My Radius',
//                                     style: TextStyle(fontWeight: FontWeight.w700),
//                                   ),
//                                   subtitle: const Text(
//                                     'Students beyond your normal radius can find you '
//                                     'through Urgent Tutor Search, up to your maximum '
//                                     'extended radius. You agree to charge DOUBLE your '
//                                     'normal teaching fee for those students. Within '
//                                     'your normal radius the normal fee always applies.',
//                                   ),
//                                 ),
//                                 if (_teachOutsideRadius) ...[
//                                   const SizedBox(height: 8),
//                                   Container(
//                                     width: double.infinity,
//                                     padding: const EdgeInsets.all(12),
//                                     decoration: BoxDecoration(
//                                       color: const Color(0xFFE8F5F2),
//                                       borderRadius: BorderRadius.circular(12),
//                                     ),
//                                     child: Row(
//                                       children: [
//                                         Icon(
//                                           Icons.social_distance_outlined,
//                                           size: 18,
//                                           color: mainColor,
//                                         ),
//                                         const SizedBox(width: 8),
//                                         Expanded(
//                                           child: Text(
//                                             _maximumExtendedRadiusText.isEmpty
//                                                 ? 'Maximum extended radius: not set'
//                                                 : 'Maximum extended radius: '
//                                                     '$_maximumExtendedRadiusText km — '
//                                                     'double fee beyond '
//                                                     '${getValue('radius')} km',
//                                             style: TextStyle(
//                                               fontSize: 12.5,
//                                               fontWeight: FontWeight.w600,
//                                               color: mainColor,
//                                             ),
//                                           ),
//                                         ),
//                                       ],
//                                     ),
//                                   ),
//                                 ],
//                               ],
//                             ),
//                           ),
//                           const SizedBox(height: 22),
//                         ],

//                         _sectionTitle(
//                           'CONTACT DETAILS',
//                           'Phone and national identity number.',
//                         ),
//                         const SizedBox(height: 12),

//                         _card(
//                           child: Column(
//                             children: [
//                               _infoRow(
//                                 icon: Icons.phone_outlined,
//                                 iconColor: mainColor,
//                                 iconBg: const Color(0xFFE8F5F2),
//                                 title: 'Phone',
//                                 value: getValue('phone'),
//                               ),
//                               const SizedBox(height: 15),
//                               Divider(color: Colors.grey.shade100, height: 1),
//                               const SizedBox(height: 15),
//                               _infoRow(
//                                 icon: Icons.badge_outlined,
//                                 iconColor: const Color(0xFF7C3AED),
//                                 iconBg: const Color(0xFFF1E9FF),
//                                 title: 'CNIC / National ID',
//                                 value: getValue('cnic'),
//                               ),
//                             ],
//                           ),
//                         ),

//                         const SizedBox(height: 22),

//                         _sectionTitle(
//                           'LOCATION',
//                           'Area served for visiting classes.',
//                         ),
//                         const SizedBox(height: 12),

//                         _card(
//                           child: Column(
//                             crossAxisAlignment: CrossAxisAlignment.start,
//                             children: [
//                               _infoRow(
//                                 icon: Icons.location_on_outlined,
//                                 iconColor: const Color(0xFFDC2626),
//                                 iconBg: const Color(0xFFFDE8E8),
//                                 title: 'Location',
//                                 value: getValue('location'),
//                               ),
//                               const SizedBox(height: 15),
//                               Divider(color: Colors.grey.shade100, height: 1),
//                               const SizedBox(height: 15),
//                               Row(
//                                 children: [
//                                   Expanded(
//                                     child: _coordinateBox(
//                                       title: 'Latitude',
//                                       value: getValue('latitude'),
//                                       icon: Icons.my_location_outlined,
//                                     ),
//                                   ),
//                                   const SizedBox(width: 10),
//                                   Expanded(
//                                     child: _coordinateBox(
//                                       title: 'Longitude',
//                                       value: getValue('longitude'),
//                                       icon: Icons.explore_outlined,
//                                     ),
//                                   ),
//                                 ],
//                               ),
//                             ],
//                           ),
//                         ),

//                         const SizedBox(height: 22),

//                         // ---- EDIT BUTTON ----
//                         SizedBox(
//                           width: double.infinity,
//                           child: ElevatedButton.icon(
//                             style: ElevatedButton.styleFrom(
//                               backgroundColor: mainColor,
//                               foregroundColor: Colors.white,
//                               padding: const EdgeInsets.symmetric(
//                                 vertical: 14,
//                               ),
//                               shape: RoundedRectangleBorder(
//                                 borderRadius: BorderRadius.circular(13),
//                               ),
//                             ),
//                             onPressed: isSaving ? null : openEditProfile,
//                             icon: const Icon(Icons.edit_rounded, size: 19),
//                             label: const Text(
//                               'Edit Profile',
//                               style: TextStyle(
//                                 fontSize: 14.5,
//                                 fontWeight: FontWeight.w700,
//                               ),
//                             ),
//                           ),
//                         ),
//                       ],
//                     ),
//                   ),
//                 ),
//     );
//   }

//   Widget _coordinateBox({
//     required String title,
//     required String value,
//     required IconData icon,
//   }) {
//     return Container(
//       padding: const EdgeInsets.all(13),
//       decoration: BoxDecoration(
//         color: backgroundColor,
//         borderRadius: BorderRadius.circular(13),
//         border: Border.all(
//           color: Colors.grey.shade200,
//         ),
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             children: [
//               Icon(
//                 icon,
//                 color: mainColor,
//                 size: 16,
//               ),
//               const SizedBox(width: 6),
//               Expanded(
//                 child: Text(
//                   title,
//                   maxLines: 1,
//                   overflow: TextOverflow.ellipsis,
//                   style: TextStyle(
//                     fontSize: 11,
//                     color: Colors.grey.shade600,
//                     fontWeight: FontWeight.w600,
//                   ),
//                 ),
//               ),
//             ],
//           ),
//           const SizedBox(height: 7),
//           Text(
//             value,
//             maxLines: 1,
//             overflow: TextOverflow.ellipsis,
//             style: const TextStyle(
//               fontSize: 12.5,
//               fontWeight: FontWeight.w700,
//               color: Color(0xff333333),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }

// // ============================================================
// // EDIT PROFILE DIALOG
// //
// // OVERFLOW FIX:
// // The old dialog added MediaQuery.viewInsets.bottom (keyboard height)
// // to its own padding. Flutter's Dialog ALREADY shrinks itself for the
// // keyboard, so the keyboard height was counted twice and the content
// // overflowed ("BOTTOM OVERFLOWED BY ... PIXELS") when a text field was
// // focused. The extra padding is removed and the form area is a
// // scrollable Expanded, so it fits any screen / keyboard height.
// // ============================================================

// typedef _TutorSaveCallback = Future<bool> Function({
//   required String fullName,
//   required String phone,
//   required String cnic,
//   required String qualification,
//   required String experience,
//   required String radius,
//   required String location,
//   required String latitude,
//   required String longitude,
//   required bool teachOutsideRadius,
//   required String maximumExtendedRadius,
// });

// class _EditTutorProfileDialog extends StatefulWidget {
//   final Map<String, dynamic> profileData;
//   final Color mainColor;
//   final _TutorSaveCallback onSave;
//   final void Function(String message) onError;

//   const _EditTutorProfileDialog({
//     required this.profileData,
//     required this.mainColor,
//     required this.onSave,
//     required this.onError,
//   });

//   @override
//   State<_EditTutorProfileDialog> createState() =>
//       _EditTutorProfileDialogState();
// }

// class _EditTutorProfileDialogState extends State<_EditTutorProfileDialog> {
//   final _formKey = GlobalKey<FormState>();

//   late final TextEditingController _nameController;
//   late final TextEditingController _phoneController;
//   late final TextEditingController _cnicController;
//   late final TextEditingController _qualificationController;
//   late final TextEditingController _experienceController;
//   late final TextEditingController _radiusController;
//   late final TextEditingController _locationController;
//   late final TextEditingController _latitudeController;
//   late final TextEditingController _longitudeController;

//   // EXTENDED TEACHING RADIUS (Visiting tutors only)
//   late final TextEditingController _extendedRadiusController;
//   late bool _teachOutsideRadius;
//   late final bool _isVisitingTutor;

//   bool _saving = false;

//   Color get _mainColor => widget.mainColor;

//   @override
//   void initState() {
//     super.initState();

//     final data = widget.profileData;

//     _nameController =
//         TextEditingController(text: data['full_name']?.toString() ?? '');
//     _phoneController =
//         TextEditingController(text: data['phone']?.toString() ?? '');
//     _cnicController =
//         TextEditingController(text: data['cnic']?.toString() ?? '');
//     _qualificationController =
//         TextEditingController(text: data['qualification']?.toString() ?? '');
//     _experienceController =
//         TextEditingController(text: data['experience']?.toString() ?? '');
//     _radiusController =
//         TextEditingController(text: data['radius']?.toString() ?? '');
//     _locationController =
//         TextEditingController(text: data['location']?.toString() ?? '');
//     _latitudeController =
//         TextEditingController(text: data['latitude']?.toString() ?? '');
//     _longitudeController =
//         TextEditingController(text: data['longitude']?.toString() ?? '');

//     // EXTENDED TEACHING RADIUS (Visiting tutors only)
//     _isVisitingTutor = (data['teaching_mode'] ?? '')
//             .toString()
//             .trim()
//             .toLowerCase() ==
//         'visiting';
//     _teachOutsideRadius = data['teach_outside_radius'] == true ||
//         data['accept_outside_radius'] == true;
//     _extendedRadiusController = TextEditingController(
//       text: data['maximum_extended_radius']?.toString() ?? '',
//     );
//   }

//   @override
//   void dispose() {
//     _nameController.dispose();
//     _phoneController.dispose();
//     _cnicController.dispose();
//     _qualificationController.dispose();
//     _experienceController.dispose();
//     _radiusController.dispose();
//     _locationController.dispose();
//     _latitudeController.dispose();
//     _longitudeController.dispose();
//     _extendedRadiusController.dispose();
//     super.dispose();
//   }

//   Future<void> _submit() async {
//     if (!_formKey.currentState!.validate()) return;

//     final lat = _latitudeController.text.trim();
//     final lng = _longitudeController.text.trim();

//     // Latitude and longitude must be entered together, or both empty.
//     if (lat.isEmpty != lng.isEmpty) {
//       widget.onError(
//         'Enter both latitude and longitude, or leave both empty.',
//       );
//       return;
//     }

//     FocusScope.of(context).unfocus();

//     setState(() => _saving = true);

//     final success = await widget.onSave(
//       fullName: _nameController.text,
//       phone: _phoneController.text,
//       cnic: _cnicController.text,
//       qualification: _qualificationController.text,
//       experience: _experienceController.text,
//       radius: _radiusController.text,
//       location: _locationController.text,
//       latitude: lat,
//       longitude: lng,
//       teachOutsideRadius: _isVisitingTutor && _teachOutsideRadius,
//       maximumExtendedRadius: _extendedRadiusController.text,
//     );

//     if (!mounted) return;

//     setState(() => _saving = false);

//     if (success) {
//       Navigator.of(context).pop(true);
//     }
//   }

//   Future<void> _pickOnMap() async {
//     final LatLng? picked = await Navigator.push<LatLng>(
//       context,
//       MaterialPageRoute(
//         builder: (_) => const MapLocationScreen(),
//       ),
//     );

//     if (picked != null && mounted) {
//       setState(() {
//         _latitudeController.text = picked.latitude.toStringAsFixed(6);
//         _longitudeController.text = picked.longitude.toStringAsFixed(6);
//       });
//     }
//   }

//   Widget _sectionTitle(String title) {
//     return Text(
//       title,
//       style: TextStyle(
//         color: _mainColor,
//         fontSize: 11,
//         fontWeight: FontWeight.bold,
//         letterSpacing: 1.2,
//       ),
//     );
//   }

//   Widget _field({
//     required TextEditingController controller,
//     required String label,
//     required IconData icon,
//     TextInputType keyboardType = TextInputType.text,
//     bool requiredField = false,
//     String? Function(String?)? validator,
//   }) {
//     return TextFormField(
//       controller: controller,
//       keyboardType: keyboardType,
//       textCapitalization: TextCapitalization.words,
//       style: const TextStyle(
//         fontSize: 14,
//         fontWeight: FontWeight.w500,
//       ),
//       decoration: InputDecoration(
//         labelText: label,
//         prefixIcon: Icon(
//           icon,
//           size: 19,
//           color: _mainColor,
//         ),
//         border: OutlineInputBorder(
//           borderRadius: BorderRadius.circular(12),
//           borderSide: BorderSide(color: Colors.grey.shade300),
//         ),
//         enabledBorder: OutlineInputBorder(
//           borderRadius: BorderRadius.circular(12),
//           borderSide: BorderSide(color: Colors.grey.shade300),
//         ),
//         focusedBorder: OutlineInputBorder(
//           borderRadius: BorderRadius.circular(12),
//           borderSide: BorderSide(color: _mainColor, width: 1.6),
//         ),
//         contentPadding: const EdgeInsets.symmetric(
//           horizontal: 14,
//           vertical: 13,
//         ),
//         labelStyle: TextStyle(
//           color: Colors.grey.shade600,
//           fontSize: 13,
//         ),
//         suffixIcon: requiredField
//             ? Icon(
//                 Icons.star_rate_rounded,
//                 size: 13,
//                 color: Colors.red.shade400,
//               )
//             : null,
//       ),
//       validator: validator ??
//           (requiredField
//               ? (value) {
//                   if (value == null || value.trim().isEmpty) {
//                     return 'This field is required';
//                   }
//                   return null;
//                 }
//               : null),
//     );
//   }

//   String? _intValidator(String? value) {
//     final text = value?.trim() ?? '';

//     if (text.isEmpty) return null;

//     final int? parsed = int.tryParse(text);

//     if (parsed == null) return 'Enter a whole number';

//     if (parsed < 0) return 'Cannot be negative';

//     return null;
//   }

//   @override
//   Widget build(BuildContext context) {
//     return PopScope(
//       canPop: !_saving,
//       child: Dialog(
//         backgroundColor: Colors.white,
//         insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
//         shape: RoundedRectangleBorder(
//           borderRadius: BorderRadius.circular(20),
//         ),
//         child: ConstrainedBox(
//           constraints: BoxConstraints(
//             maxWidth: 480,
//             maxHeight: MediaQuery.sizeOf(context).height * 0.88,
//           ),
//           // NOTE: no keyboard padding here. Dialog already handles it.
//           child: Padding(
//             padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
//             child: Form(
//               key: _formKey,
//               child: Column(
//                 children: [
//                   // ---- TITLE ----
//                   Row(
//                     children: [
//                       Expanded(
//                         child: Text(
//                           'Edit Profile',
//                           maxLines: 1,
//                           overflow: TextOverflow.ellipsis,
//                           style: TextStyle(
//                             fontSize: 18,
//                             fontWeight: FontWeight.bold,
//                             color: _mainColor,
//                           ),
//                         ),
//                       ),
//                       IconButton(
//                         onPressed:
//                             _saving ? null : () => Navigator.of(context).pop(),
//                         icon: const Icon(Icons.close_rounded),
//                       ),
//                     ],
//                   ),

//                   const SizedBox(height: 4),

//                   // ---- SCROLLABLE FORM ----
//                   Expanded(
//                     child: SingleChildScrollView(
//                       keyboardDismissBehavior:
//                           ScrollViewKeyboardDismissBehavior.onDrag,
//                       padding: const EdgeInsets.only(top: 6, bottom: 6),
//                       child: Column(
//                         crossAxisAlignment: CrossAxisAlignment.start,
//                         children: [
//                           _sectionTitle('PERSONAL INFORMATION'),
//                           const SizedBox(height: 12),

//                           _field(
//                             controller: _nameController,
//                             label: 'Full Name',
//                             icon: Icons.person_outline,
//                             requiredField: true,
//                           ),
//                           const SizedBox(height: 14),

//                           _field(
//                             controller: _phoneController,
//                             label: 'Phone',
//                             icon: Icons.phone_outlined,
//                             requiredField: true,
//                             keyboardType: TextInputType.phone,
//                           ),
//                           const SizedBox(height: 14),

//                           _field(
//                             controller: _cnicController,
//                             label: 'CNIC / National ID',
//                             icon: Icons.badge_outlined,
//                             keyboardType: TextInputType.number,
//                           ),

//                           const SizedBox(height: 22),

//                           _sectionTitle('PROFESSIONAL INFORMATION'),
//                           const SizedBox(height: 12),

//                           _field(
//                             controller: _qualificationController,
//                             label: 'Qualification',
//                             icon: Icons.school_outlined,
//                           ),
//                           const SizedBox(height: 14),

//                           Row(
//                             crossAxisAlignment: CrossAxisAlignment.start,
//                             children: [
//                               Expanded(
//                                 child: _field(
//                                   controller: _experienceController,
//                                   label: 'Experience (yrs)',
//                                   icon: Icons.workspace_premium_outlined,
//                                   keyboardType: TextInputType.number,
//                                   validator: _intValidator,
//                                 ),
//                               ),
//                               const SizedBox(width: 12),
//                               Expanded(
//                                 child: _field(
//                                   controller: _radiusController,
//                                   label: 'Radius (km)',
//                                   icon: Icons.social_distance_outlined,
//                                   keyboardType: TextInputType.number,
//                                   validator: _intValidator,
//                                 ),
//                               ),
//                             ],
//                           ),

//                           // EXTENDED TEACHING RADIUS (Visiting tutors only)
//                           if (_isVisitingTutor) ...[
//                             const SizedBox(height: 10),
//                             CheckboxListTile(
//                               contentPadding: EdgeInsets.zero,
//                               controlAffinity: ListTileControlAffinity.leading,
//                               activeColor: _mainColor,
//                               value: _teachOutsideRadius,
//                               onChanged: _saving
//                                   ? null
//                                   : (value) {
//                                       setState(() {
//                                         _teachOutsideRadius = value ?? false;
//                                         if (!_teachOutsideRadius) {
//                                           _extendedRadiusController.clear();
//                                         }
//                                       });
//                                     },
//                               title: const Text(
//                                 'I Also Teach Outside My Radius',
//                                 style: TextStyle(
//                                   fontSize: 13.5,
//                                   fontWeight: FontWeight.w600,
//                                 ),
//                               ),
//                               subtitle: const Text(
//                                 'Students outside your normal radius but within '
//                                 'your extended radius can book you through Urgent '
//                                 'Tutor Search and are charged DOUBLE your normal '
//                                 'teaching fee.',
//                                 style: TextStyle(fontSize: 11.5),
//                               ),
//                             ),
//                             if (_teachOutsideRadius) ...[
//                               const SizedBox(height: 8),
//                               _field(
//                                 controller: _extendedRadiusController,
//                                 label: 'Maximum Extended Radius (KM)',
//                                 icon: Icons.bolt_outlined,
//                                 keyboardType: TextInputType.number,
//                                 validator: (value) {
//                                   final text = value?.trim() ?? '';
//                                   final int? parsed = int.tryParse(text);
//                                   if (text.isEmpty || parsed == null) {
//                                     return 'Enter a whole number';
//                                   }
//                                   final int? normalRadius = int.tryParse(
//                                     _radiusController.text.trim(),
//                                   );
//                                   if (normalRadius == null ||
//                                       normalRadius <= 0) {
//                                     return 'Enter your normal radius first';
//                                   }
//                                   if (parsed <= normalRadius) {
//                                     return 'Must be greater than your normal '
//                                         'radius ($normalRadius KM)';
//                                   }
//                                   return null;
//                                 },
//                               ),
//                             ],
//                           ],

//                           const SizedBox(height: 22),

//                           _sectionTitle('LOCATION INFORMATION'),
//                           const SizedBox(height: 12),

//                           SizedBox(
//                             width: double.infinity,
//                             child: OutlinedButton.icon(
//                               onPressed: _saving ? null : _pickOnMap,
//                               icon:
//                                   Icon(Icons.map_outlined, color: _mainColor),
//                               label: Text(
//                                 'Pick Location on Map',
//                                 style: TextStyle(
//                                   color: _mainColor,
//                                   fontWeight: FontWeight.w600,
//                                 ),
//                               ),
//                               style: OutlinedButton.styleFrom(
//                                 padding: const EdgeInsets.symmetric(
//                                   vertical: 12,
//                                 ),
//                                 side: BorderSide(
//                                   color: _mainColor.withValues(alpha: 0.4),
//                                 ),
//                                 shape: RoundedRectangleBorder(
//                                   borderRadius: BorderRadius.circular(12),
//                                 ),
//                               ),
//                             ),
//                           ),
//                           const SizedBox(height: 12),

//                           _field(
//                             controller: _locationController,
//                             label: 'Location (area / city)',
//                             icon: Icons.location_on_outlined,
//                           ),
//                           const SizedBox(height: 14),

//                           Row(
//                             crossAxisAlignment: CrossAxisAlignment.start,
//                             children: [
//                               Expanded(
//                                 child: _field(
//                                   controller: _latitudeController,
//                                   label: 'Latitude',
//                                   icon: Icons.my_location_outlined,
//                                   keyboardType:
//                                       const TextInputType.numberWithOptions(
//                                     decimal: true,
//                                     signed: true,
//                                   ),
//                                 ),
//                               ),
//                               const SizedBox(width: 12),
//                               Expanded(
//                                 child: _field(
//                                   controller: _longitudeController,
//                                   label: 'Longitude',
//                                   icon: Icons.explore_outlined,
//                                   keyboardType:
//                                       const TextInputType.numberWithOptions(
//                                     decimal: true,
//                                     signed: true,
//                                   ),
//                                 ),
//                               ),
//                             ],
//                           ),

//                           const SizedBox(height: 8),
//                         ],
//                       ),
//                     ),
//                   ),

//                   const SizedBox(height: 12),

//                   // ---- ACTIONS ----
//                   Row(
//                     children: [
//                       Expanded(
//                         child: OutlinedButton(
//                           onPressed: _saving
//                               ? null
//                               : () => Navigator.of(context).pop(),
//                           style: OutlinedButton.styleFrom(
//                             padding: const EdgeInsets.symmetric(vertical: 13),
//                             side: BorderSide(color: Colors.grey.shade300),
//                             shape: RoundedRectangleBorder(
//                               borderRadius: BorderRadius.circular(12),
//                             ),
//                           ),
//                           child: const Text(
//                             'Cancel',
//                             style: TextStyle(
//                               fontWeight: FontWeight.w600,
//                               color: Color(0xff333333),
//                             ),
//                           ),
//                         ),
//                       ),
//                       const SizedBox(width: 12),
//                       Expanded(
//                         child: ElevatedButton(
//                           onPressed: _saving ? null : _submit,
//                           style: ElevatedButton.styleFrom(
//                             backgroundColor: _mainColor,
//                             foregroundColor: Colors.white,
//                             padding: const EdgeInsets.symmetric(vertical: 13),
//                             shape: RoundedRectangleBorder(
//                               borderRadius: BorderRadius.circular(12),
//                             ),
//                           ),
//                           child: _saving
//                               ? const SizedBox(
//                                   width: 18,
//                                   height: 18,
//                                   child: CircularProgressIndicator(
//                                     strokeWidth: 2,
//                                     color: Colors.white,
//                                   ),
//                                 )
//                               : const Text(
//                                   'Save Changes',
//                                   maxLines: 1,
//                                   overflow: TextOverflow.ellipsis,
//                                   style: TextStyle(
//                                     fontWeight: FontWeight.w700,
//                                   ),
//                                 ),
//                         ),
//                       ),
//                     ],
//                   ),
//                 ],
//               ),
//             ),
//           ),
//         ),
//       ),
//     );
//   }
// }

// // =============================================================
// // 2) TUTOR PROFILE (student-facing viewer)
// //
// // Complete tutor record opened by the "View Profile" button on the
// // Compare Tutors screen.
// //
// // GET api/Student/tutor-profile/{tutorId}
// // =============================================================

// class TutorProfile extends StatefulWidget {
//   final int tutorId;
//   final int? courseId;
//   final String? courseName;
//   final String? initialTutorName;

//   const TutorProfile({
//     super.key,
//     required this.tutorId,
//     this.courseId,
//     this.courseName,
//     this.initialTutorName,
//   });

//   @override
//   State<TutorProfile> createState() => _TutorProfileState();
// }

// class _TutorProfileState extends State<TutorProfile> {
//   static const Color primaryColor = CompareColors.primary;
//   static const Color darkPrimaryColor = CompareColors.darkPrimary;
//   static const Color backgroundColor = CompareColors.background;

//   Map<String, dynamic>? _profile;
//   bool _isLoading = true;
//   String _errorMessage = '';

//   @override
//   void initState() {
//     super.initState();
//     _loadProfile();
//   }

//   // ============================================================
//   // BACK
//   // ============================================================

//   void _goBack() {
//     Navigator.of(context).maybePop();
//   }

//   // ============================================================
//   // DATA
//   // ============================================================

//   Future<void> _loadProfile() async {
//     setState(() {
//       _isLoading = true;
//       _errorMessage = '';
//     });

//     try {
//       final String endpoint =
//           '/api/Student/tutor-profile/${widget.tutorId}'
//           '${widget.courseId != null ? '?courseId=${widget.courseId}' : ''}';

//       final response = await ApiClient.get(endpoint);
//       final dynamic data = await ApiClient.decodeJson(response);

//       if (!mounted) return;

//       if (response.statusCode >= 200 &&
//           response.statusCode < 300 &&
//           data is Map) {
//         setState(() {
//           _profile = Map<String, dynamic>.from(data);
//           _isLoading = false;
//         });
//         return;
//       }

//       setState(() {
//         _isLoading = false;
//         _profile = null;
//         _errorMessage = _extractErrorMessage(
//           data,
//           'Unable to load this tutor profile.',
//         );
//       });
//     } catch (error) {
//       if (!mounted) return;

//       setState(() {
//         _isLoading = false;
//         _profile = null;
//         _errorMessage = error
//             .toString()
//             .replaceFirst('Exception: ', '')
//             .replaceFirst('Exception', 'Unable to load this tutor profile.');
//       });
//     }
//   }

//   String _extractErrorMessage(dynamic data, String fallback) {
//     if (data is Map) {
//       final dynamic message = data['message'] ?? data['error'];

//       if (message != null && message.toString().trim().isNotEmpty) {
//         return message.toString();
//       }
//     }

//     return fallback;
//   }

//   // ============================================================
//   // SMALL HELPERS
//   // ============================================================

//   String _text(dynamic value, [String fallback = 'Not provided']) {
//     if (value == null) return fallback;

//     final String text = value.toString().trim();

//     if (text.isEmpty || text.toLowerCase() == 'null') return fallback;

//     return text;
//   }

//   double _toDouble(dynamic value) {
//     if (value is num) return value.toDouble();

//     return double.tryParse(value?.toString().trim() ?? '') ?? 0;
//   }

//   int _toInt(dynamic value) {
//     if (value is num) return value.toInt();

//     return int.tryParse(value?.toString().trim() ?? '') ?? 0;
//   }

//   String _formatFee(dynamic value) {
//     if (value == null) return 'Not provided';

//     final double? amount = double.tryParse(value.toString());

//     if (amount == null) return 'Not provided';

//     final String formatted = amount == amount.roundToDouble()
//         ? amount.toStringAsFixed(0)
//         : amount.toStringAsFixed(2);

//     return 'Rs. $formatted / hour';
//   }

//   String _formatDate(dynamic value) {
//     if (value == null) return '';

//     final DateTime? date = DateTime.tryParse(value.toString());

//     if (date == null) return value.toString();

//     final String day = date.day.toString().padLeft(2, '0');
//     final String month = date.month.toString().padLeft(2, '0');

//     return '$day/$month/${date.year}';
//   }

//   // ============================================================
//   // BUILD
//   // ============================================================

//   @override
//   Widget build(BuildContext context) {
//     final String name = _text(
//       _profile?['tutor_name'],
//       widget.initialTutorName ?? 'Tutor',
//     );

//     return Scaffold(
//       backgroundColor: backgroundColor,
//       appBar: AppBar(
//         elevation: 0,
//         backgroundColor: Colors.white,
//         surfaceTintColor: Colors.white,
//         foregroundColor: CompareColors.text,
//         centerTitle: true,
//         // BACK ARROW: returns to the previous screen.
//         leading: IconButton(
//           tooltip: 'Back',
//           icon: const Icon(Icons.arrow_back_rounded),
//           onPressed: _goBack,
//         ),
//         // OVERFLOW FIX: Column is now mainAxisSize.min and both texts
//         // are single-line with ellipsis, so a large font size or a long
//         // tutor name can never push the title past the AppBar height.
//         title: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             const Text(
//               'TUTOR PROFILE',
//               maxLines: 1,
//               style: TextStyle(
//                 color: primaryColor,
//                 fontSize: 10,
//                 fontWeight: FontWeight.bold,
//                 letterSpacing: 1.5,
//               ),
//             ),
//             const SizedBox(height: 2),
//             Text(
//               name,
//               maxLines: 1,
//               overflow: TextOverflow.ellipsis,
//               style: const TextStyle(
//                 fontSize: 15,
//                 fontWeight: FontWeight.bold,
//                 color: CompareColors.text,
//               ),
//             ),
//           ],
//         ),
//         actions: [
//           // FAVOURITE TUTORS: save / remove this tutor from the
//           // student's favourite list (heart icon).
//           FavouriteHeartButton(
//             tutorId: widget.tutorId,
//             tutorName: name,
//             iconSize: 22,
//           ),
//           const SizedBox(width: 4),
//         ],
//       ),
//       body: _buildBody(name),
//     );
//   }

//   Widget _buildBody(String name) {
//     if (_isLoading) {
//       return const Center(
//         child: CircularProgressIndicator(color: primaryColor),
//       );
//     }

//     if (_errorMessage.isNotEmpty || _profile == null) {
//       return Center(
//         child: SingleChildScrollView(
//           padding: const EdgeInsets.all(24),
//           child: Column(
//             mainAxisSize: MainAxisSize.min,
//             children: [
//               Icon(
//                 Icons.person_off_outlined,
//                 size: 46,
//                 color: Colors.grey.shade400,
//               ),
//               const SizedBox(height: 14),
//               Text(
//                 _errorMessage.isEmpty
//                     ? 'Unable to load this tutor profile.'
//                     : _errorMessage,
//                 textAlign: TextAlign.center,
//                 style: const TextStyle(
//                   fontSize: 13,
//                   height: 1.5,
//                   color: Colors.black54,
//                 ),
//               ),
//               const SizedBox(height: 16),
//               ElevatedButton.icon(
//                 onPressed: _loadProfile,
//                 icon: const Icon(Icons.refresh, size: 18),
//                 label: const Text('Try again'),
//                 style: ElevatedButton.styleFrom(
//                   backgroundColor: primaryColor,
//                   foregroundColor: Colors.white,
//                   elevation: 0,
//                   shape: RoundedRectangleBorder(
//                     borderRadius: BorderRadius.circular(11),
//                   ),
//                 ),
//               ),
//             ],
//           ),
//         ),
//       );
//     }

//     final Map<String, dynamic> profile = _profile!;
//     final List<dynamic> courses =
//         profile['courses'] is List ? profile['courses'] as List : <dynamic>[];
//     final List<dynamic> previousTeachers = profile['previous_teachers'] is List
//         ? profile['previous_teachers'] as List
//         : <dynamic>[];
//     final List<dynamic> languages = profile['programming_languages'] is List
//         ? profile['programming_languages'] as List
//         : <dynamic>[];
//     final List<dynamic> reviews =
//         profile['reviews'] is List ? profile['reviews'] as List : <dynamic>[];

//     return RefreshIndicator(
//       color: primaryColor,
//       onRefresh: _loadProfile,
//       child: ListView(
//         physics: const AlwaysScrollableScrollPhysics(),
//         padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
//         children: [
//           _buildHeaderCard(profile, name),
//           const SizedBox(height: 14),
//           _buildFactsCard(profile),
//           if (courses.isNotEmpty) ...[
//             const SizedBox(height: 14),
//             _buildCoursesCard(courses),
//           ],
//           if (previousTeachers.isNotEmpty) ...[
//             const SizedBox(height: 14),
//             _buildPreviousTeachersCard(previousTeachers),
//           ],
//           if (languages.isNotEmpty) ...[
//             const SizedBox(height: 14),
//             _buildLanguagesCard(languages),
//           ],
//           if (reviews.isNotEmpty) ...[
//             const SizedBox(height: 14),
//             _buildReviewsCard(reviews),
//           ],
//         ],
//       ),
//     );
//   }

//   // ============================================================
//   // CARDS
//   // ============================================================

//   Widget _card({required Widget child}) {
//     return Container(
//       width: double.infinity,
//       padding: const EdgeInsets.all(15),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(16),
//         border: Border.all(color: const Color(0xFFE3E8EA)),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.03),
//             blurRadius: 10,
//             offset: const Offset(0, 3),
//           ),
//         ],
//       ),
//       child: child,
//     );
//   }

//   Widget _sectionTitle(IconData icon, String title) {
//     return Row(
//       children: [
//         Icon(icon, size: 17, color: primaryColor),
//         const SizedBox(width: 8),
//         Expanded(
//           child: Text(
//             title,
//             maxLines: 1,
//             overflow: TextOverflow.ellipsis,
//             style: const TextStyle(
//               fontSize: 13,
//               fontWeight: FontWeight.bold,
//               color: CompareColors.text,
//             ),
//           ),
//         ),
//       ],
//     );
//   }

//   Widget _buildHeaderCard(Map<String, dynamic> profile, String name) {
//     final String initials = name
//         .trim()
//         .split(RegExp(r'\s+'))
//         .where((String word) => word.isNotEmpty)
//         .map((String word) => word[0])
//         .take(2)
//         .join()
//         .toUpperCase();

//     final double rating = _toDouble(profile['average_rating']);
//     final int reviews = _toInt(profile['total_reviews']);
//     final String? picture = profile['profile_picture_url']?.toString();

//     return _card(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             children: [
//               if (picture != null && picture.isNotEmpty)
//                 ClipOval(
//                   child: Image.network(
//                     picture,
//                     width: 62,
//                     height: 62,
//                     fit: BoxFit.cover,
//                     errorBuilder: (_, __, ___) =>
//                         _avatarBox(initials.isEmpty ? 'T' : initials),
//                   ),
//                 )
//               else
//                 _avatarBox(initials.isEmpty ? 'T' : initials),
//               const SizedBox(width: 13),
//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       name,
//                       style: const TextStyle(
//                         fontSize: 16,
//                         fontWeight: FontWeight.bold,
//                         color: CompareColors.text,
//                       ),
//                     ),
//                     const SizedBox(height: 5),
//                     Row(
//                       children: [
//                         const Icon(
//                           Icons.star_rounded,
//                           size: 16,
//                           color: Colors.amber,
//                         ),
//                         const SizedBox(width: 4),
//                         Expanded(
//                           child: Text(
//                             reviews == 0
//                                 ? 'No reviews yet'
//                                 : '${rating.toStringAsFixed(1)} ($reviews reviews)',
//                             maxLines: 1,
//                             overflow: TextOverflow.ellipsis,
//                             style: const TextStyle(
//                               fontSize: 11.5,
//                               fontWeight: FontWeight.w600,
//                               color: Colors.black54,
//                             ),
//                           ),
//                         ),
//                       ],
//                     ),
//                     const SizedBox(height: 7),
//                     Wrap(
//                       spacing: 6,
//                       runSpacing: 6,
//                       children: [
//                         _pill(
//                           _text(profile['teaching_mode'], 'Mode not set'),
//                           primaryColor,
//                         ),
//                         if (_text(profile['tutor_status'], '').isNotEmpty)
//                           _pill(
//                             _text(profile['tutor_status']),
//                             Colors.blueGrey,
//                           ),
//                       ],
//                     ),
//                   ],
//                 ),
//               ),
//             ],
//           ),
//           if (widget.courseName != null) ...[
//             const SizedBox(height: 13),
//             Container(
//               width: double.infinity,
//               padding: const EdgeInsets.all(10),
//               decoration: BoxDecoration(
//                 color: CompareColors.highlight,
//                 borderRadius: BorderRadius.circular(10),
//                 border: Border.all(color: const Color(0xFFC9E7E0)),
//               ),
//               child: Row(
//                 children: [
//                   const Icon(
//                     Icons.menu_book_outlined,
//                     size: 15,
//                     color: darkPrimaryColor,
//                   ),
//                   const SizedBox(width: 7),
//                   Expanded(
//                     child: Text(
//                       'Comparing for ${widget.courseName}',
//                       style: const TextStyle(
//                         fontSize: 11.5,
//                         fontWeight: FontWeight.w600,
//                         color: darkPrimaryColor,
//                       ),
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//           ],
//         ],
//       ),
//     );
//   }

//   Widget _avatarBox(String initials) {
//     return Container(
//       height: 62,
//       width: 62,
//       decoration: BoxDecoration(
//         color: const Color(0xFFE8F5F2),
//         borderRadius: BorderRadius.circular(16),
//         border: Border.all(color: const Color(0xFFC9E7E0)),
//       ),
//       child: Center(
//         child: Text(
//           initials,
//           style: const TextStyle(
//             fontSize: 20,
//             fontWeight: FontWeight.bold,
//             color: primaryColor,
//           ),
//         ),
//       ),
//     );
//   }

//   Widget _pill(String text, Color color) {
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
//       decoration: BoxDecoration(
//         color: color.withOpacity(0.10),
//         borderRadius: BorderRadius.circular(20),
//         border: Border.all(color: color.withOpacity(0.35)),
//       ),
//       child: Text(
//         text,
//         style: TextStyle(
//           fontSize: 10,
//           fontWeight: FontWeight.bold,
//           color: color,
//         ),
//       ),
//     );
//   }

//   Widget _buildFactsCard(Map<String, dynamic> profile) {
//     final int? selectedCourseId = widget.courseId;
//     final List<dynamic> courses =
//         profile['courses'] is List ? profile['courses'] as List : <dynamic>[];

//     dynamic selectedCourse;
//     if (selectedCourseId != null) {
//       for (final dynamic course in courses) {
//         if (course is Map && _toInt(course['course_id']) == selectedCourseId) {
//           selectedCourse = course;
//           break;
//         }
//       }
//     }

//     return _card(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           _sectionTitle(Icons.badge_outlined, 'Tutor details'),
//           const SizedBox(height: 12),
//           _factRow(
//             Icons.school_outlined,
//             'Qualification',
//             _text(profile['qualification']),
//           ),
//           _factRow(
//             Icons.workspace_premium_outlined,
//             'Experience',
//             profile['experience'] == null
//                 ? 'Not provided'
//                 : '${_toInt(profile['experience'])} year(s)',
//           ),
//           _factRow(
//             Icons.payments_outlined,
//             selectedCourse != null
//                 ? 'Hourly fee (${_text(selectedCourse['course_title'], 'this course')})'
//                 : 'Hourly fee',
//             _formatFee(selectedCourse?['hourly_rate']),
//             valueColor: primaryColor,
//           ),
//           _factRow(
//             Icons.star_border_rounded,
//             selectedCourseId != null
//                 ? 'Rating for this course'
//                 : 'Average rating',
//             selectedCourseId != null
//                 ? (_toInt(profile['selected_course_total_reviews']) == 0
//                     ? 'No reviews yet'
//                     : '${_toDouble(profile['selected_course_rating']).toStringAsFixed(1)} '
//                         '(${_toInt(profile['selected_course_total_reviews'])} reviews)')
//                 : (_toInt(profile['total_reviews']) == 0
//                     ? 'No reviews yet'
//                     : '${_toDouble(profile['average_rating']).toStringAsFixed(1)} '
//                         '(${_toInt(profile['total_reviews'])} reviews)'),
//           ),
//           _factRow(
//             Icons.location_on_outlined,
//             'Location',
//             _text(profile['location'], 'Location unavailable'),
//           ),
//           _factRow(
//             Icons.groups_outlined,
//             'Teaching mode',
//             _text(profile['teaching_mode']),
//           ),
//           if ((profile['teaching_mode'] ?? '').toString().toLowerCase() == 'visiting')
//             _factRow(
//               Icons.directions_walk_outlined,
//               'Outside-radius requests',
//               () {
//                 final bool acceptsOutside =
//                     profile['accepts_outside_radius'] == true ||
//                         profile['teach_outside_radius'] == true;
//                 final dynamic extended = profile['maximum_extended_radius'];
//                 if (!acceptsOutside) return 'Not accepted';
//                 if (extended != null &&
//                     extended.toString().trim().isNotEmpty) {
//                   return 'Accepted up to $extended km '
//                       '(Urgent Tutor / Double Fee beyond normal radius)';
//                 }
//                 return 'Accepted by request';
//               }(),
//               valueColor: (profile['accepts_outside_radius'] == true ||
//                       profile['teach_outside_radius'] == true)
//                   ? primaryColor
//                   : Colors.black54,
//             ),
//           if (selectedCourse != null) ...[
//             _factRow(
//               Icons.account_balance_outlined,
//               'Institute (this course)',
//               _text(selectedCourse['institute']),
//             ),
//             _factRow(
//               Icons.grade_outlined,
//               'Grade (this course)',
//               _text(selectedCourse['grade']),
//             ),
//           ],
//         ],
//       ),
//     );
//   }

//   Widget _factRow(
//     IconData icon,
//     String label,
//     String value, {
//     Color? valueColor,
//   }) {
//     return Padding(
//       padding: const EdgeInsets.only(bottom: 9),
//       child: Row(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Icon(icon, size: 15, color: const Color(0xFF90A4AE)),
//           const SizedBox(width: 9),
//           Expanded(
//             flex: 4,
//             child: Text(
//               label,
//               style: const TextStyle(
//                 fontSize: 11.5,
//                 color: Color(0xFF78909C),
//                 fontWeight: FontWeight.w600,
//               ),
//             ),
//           ),
//           Expanded(
//             flex: 6,
//             child: Text(
//               value,
//               style: TextStyle(
//                 fontSize: 11.5,
//                 fontWeight: FontWeight.w700,
//                 color: valueColor ?? CompareColors.text,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildCoursesCard(List<dynamic> courses) {
//     return _card(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           _sectionTitle(Icons.menu_book_outlined, 'Courses & hourly fees'),
//           const SizedBox(height: 10),
//           for (final dynamic item in courses)
//             if (item is Map)
//               Container(
//                 margin: const EdgeInsets.only(bottom: 8),
//                 padding: const EdgeInsets.all(10),
//                 decoration: BoxDecoration(
//                   color: const Color(0xFFF7FAFA),
//                   borderRadius: BorderRadius.circular(10),
//                   border: Border.all(color: const Color(0xFFE8EEEE)),
//                 ),
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Row(
//                       children: [
//                         Expanded(
//                           child: Text(
//                             _text(item['course_title'], 'Course'),
//                             style: const TextStyle(
//                               fontSize: 12.5,
//                               fontWeight: FontWeight.bold,
//                               color: CompareColors.text,
//                             ),
//                           ),
//                         ),
//                         const SizedBox(width: 8),
//                         Text(
//                           _formatFee(item['hourly_rate']),
//                           style: const TextStyle(
//                             fontSize: 12,
//                             fontWeight: FontWeight.bold,
//                             color: primaryColor,
//                           ),
//                         ),
//                       ],
//                     ),
//                     const SizedBox(height: 5),
//                     Text(
//                       'Grade: ${_text(item['grade'])}  •  '
//                       'Institute: ${_text(item['institute'])}',
//                       style: const TextStyle(
//                         fontSize: 10.5,
//                         color: Colors.black54,
//                         height: 1.35,
//                       ),
//                     ),
//                     if (item['lab_completed'] == true)
//                       const Padding(
//                         padding: EdgeInsets.only(top: 3),
//                         child: Text(
//                           'Lab completed',
//                           style: TextStyle(
//                             fontSize: 10.5,
//                             fontWeight: FontWeight.w600,
//                             color: Colors.green,
//                           ),
//                         ),
//                       ),
//                   ],
//                 ),
//               ),
//         ],
//       ),
//     );
//   }

//   Widget _buildPreviousTeachersCard(List<dynamic> teachers) {
//     return _card(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           _sectionTitle(
//               Icons.person_search_outlined, 'Previously studied under'),
//           const SizedBox(height: 10),
//           for (final dynamic item in teachers)
//             if (item is Map)
//               Container(
//                 width: double.infinity,
//                 margin: const EdgeInsets.only(bottom: 7),
//                 padding: const EdgeInsets.all(10),
//                 decoration: BoxDecoration(
//                   color: const Color(0xFFF7FAFA),
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       _text(item['teacher_name'], 'Teacher'),
//                       style: const TextStyle(
//                         fontSize: 12,
//                         fontWeight: FontWeight.bold,
//                       ),
//                     ),
//                     const SizedBox(height: 3),
//                     Text(
//                       'Institute: ${_text(item['institute'])}'
//                       '${item['study_year'] == null ? '' : '  •  Year: ${_toInt(item['study_year'])}'}',
//                       style: const TextStyle(
//                         fontSize: 10.5,
//                         color: Colors.black54,
//                       ),
//                     ),
//                     if (_text(item['description'], '').isNotEmpty)
//                       Padding(
//                         padding: const EdgeInsets.only(top: 3),
//                         child: Text(
//                           _text(item['description']),
//                           style: const TextStyle(
//                             fontSize: 10.5,
//                             color: Colors.black54,
//                             height: 1.35,
//                           ),
//                         ),
//                       ),
//                   ],
//                 ),
//               ),
//         ],
//       ),
//     );
//   }

//   Widget _buildLanguagesCard(List<dynamic> languages) {
//     final Set<String> names = <String>{};

//     for (final dynamic item in languages) {
//       if (item is Map) {
//         final String name = _text(item['language_name'], '');

//         if (name.isNotEmpty) names.add(name);
//       }
//     }

//     if (names.isEmpty) return const SizedBox.shrink();

//     return _card(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           _sectionTitle(Icons.code, 'Programming languages'),
//           const SizedBox(height: 10),
//           Wrap(
//             spacing: 7,
//             runSpacing: 7,
//             children: [
//               for (final String name in names)
//                 Container(
//                   padding: const EdgeInsets.symmetric(
//                     horizontal: 11,
//                     vertical: 6,
//                   ),
//                   decoration: BoxDecoration(
//                     color: Colors.deepPurple.shade50,
//                     borderRadius: BorderRadius.circular(20),
//                   ),
//                   child: Text(
//                     name,
//                     style: TextStyle(
//                       fontSize: 11,
//                       fontWeight: FontWeight.w600,
//                       color: Colors.deepPurple.shade700,
//                     ),
//                   ),
//                 ),
//             ],
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildReviewsCard(List<dynamic> reviews) {
//     return _card(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           _sectionTitle(Icons.rate_review_outlined, 'Student reviews'),
//           const SizedBox(height: 10),
//           for (final dynamic item in reviews)
//             if (item is Map)
//               Container(
//                 width: double.infinity,
//                 margin: const EdgeInsets.only(bottom: 8),
//                 padding: const EdgeInsets.all(10),
//                 decoration: BoxDecoration(
//                   color: const Color(0xFFF7FAFA),
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Row(
//                       children: [
//                         Row(
//                           children: [
//                             for (int i = 1; i <= 5; i++)
//                               Icon(
//                                 i <= _toInt(item['rating'])
//                                     ? Icons.star_rounded
//                                     : Icons.star_border_rounded,
//                                 size: 13,
//                                 color: Colors.amber,
//                               ),
//                           ],
//                         ),
//                         const Spacer(),
//                         Text(
//                           _formatDate(item['feedback_date']),
//                           style: const TextStyle(
//                             fontSize: 9.5,
//                             color: Color(0xFF90A4AE),
//                           ),
//                         ),
//                       ],
//                     ),
//                     const SizedBox(height: 4),
//                     Text(
//                       _text(item['comment'], ''),
//                       style: const TextStyle(
//                         fontSize: 11.5,
//                         height: 1.4,
//                         color: Colors.black87,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//         ],
//       ),
//     );
//   }
// }































// // import 'package:flutter/material.dart';
// // import 'package:house_of_tutor/CompareWidgets.dart';
// // import 'package:house_of_tutor/FavouriteTutorWidgets.dart';
// // import 'package:house_of_tutor/MapLocationScreen.dart';
// // import 'package:house_of_tutor/TutorDashboard.dart';
// // import 'package:house_of_tutor/services/api_client.dart';
// // import 'package:latlong2/latlong.dart';

// // // =============================================================
// // // THIS FILE CONTAINS TWO SCREENS
// // //
// // // 1) TutorMyProfile  -> the LOGGED-IN TUTOR's own profile
// // //                       (view + edit). Used from the Tutor drawer.
// // //                       GET /api/Tutor/my-profile
// // //                       PUT /api/Tutor/edit-profile
// // //
// // // 2) TutorProfile    -> a tutor's profile as seen by a STUDENT
// // //                       (opened from Compare Tutors / favourites).
// // //                       GET /api/Student/tutor-profile/{tutorId}
// // //
// // // TutorMyProfile.dart is no longer needed: delete that file and
// // // import this file (TutorProfile.dart) instead.
// // // =============================================================

// // // =============================================================
// // // 1) TUTOR MY PROFILE (own profile)
// // // =============================================================

// // class TutorMyProfile extends StatefulWidget {
// //   const TutorMyProfile({super.key});

// //   @override
// //   State<TutorMyProfile> createState() => _TutorMyProfileState();
// // }

// // class _TutorMyProfileState extends State<TutorMyProfile> {
// //   // ============================================================
// //   // THEME
// //   // ============================================================

// //   final Color mainColor = const Color(0xff1E8E7E);
// //   final Color backgroundColor = const Color(0xffF4F6F8);

// //   // ============================================================
// //   // STATE
// //   // ============================================================

// //   bool isLoading = true;
// //   bool isSaving = false;

// //   Map<String, dynamic> profileData = <String, dynamic>{};

// //   String errorMessage = '';

// //   // ============================================================
// //   // INIT
// //   // ============================================================

// //   @override
// //   void initState() {
// //     super.initState();
// //     fetchTutorProfile();
// //   }

// //   // ============================================================
// //   // BACK
// //   //
// //   // Goes to the previous screen. If there is no previous screen
// //   // (screen was opened with pushReplacement) go to the dashboard
// //   // so the user is never stuck on a black screen.
// //   // ============================================================

// //   void _goBack() {
// //     final navigator = Navigator.of(context);

// //     if (navigator.canPop()) {
// //       navigator.pop();
// //       return;
// //     }

// //     navigator.pushReplacement(
// //       MaterialPageRoute(builder: (_) => const TutorDashboard()),
// //     );
// //   }

// //   // ============================================================
// //   // GET TUTOR PROFILE API
// //   // GET /api/Tutor/my-profile
// //   // ============================================================

// //   Future<void> fetchTutorProfile({bool showLoader = true}) async {
// //     if (showLoader && mounted) {
// //       setState(() {
// //         isLoading = true;
// //         errorMessage = '';
// //       });
// //     }

// //     try {
// //       final response = await ApiClient.get(
// //         '/api/Tutor/my-profile',
// //       );

// //       final data = await ApiClient.decodeJson(response);

// //       if (!mounted) return;

// //       if (response.statusCode == 200) {
// //         if (data is Map) {
// //           final dynamic profile = data['data'] is Map ? data['data'] : data;

// //           setState(() {
// //             profileData = Map<String, dynamic>.from(profile as Map);
// //             isLoading = false;
// //             errorMessage = '';
// //           });
// //         } else {
// //           setState(() {
// //             isLoading = false;
// //             errorMessage = 'Invalid profile response from server.';
// //           });
// //         }
// //       } else {
// //         setState(() {
// //           isLoading = false;
// //           errorMessage = data is Map
// //               ? (data['message'] ?? 'Failed to load profile').toString()
// //               : 'Failed to load profile';
// //         });
// //       }
// //     } catch (e) {
// //       if (!mounted) return;

// //       setState(() {
// //         isLoading = false;
// //         errorMessage = 'Unable to connect to server. Please try again.';
// //       });
// //     }
// //   }

// //   // ============================================================
// //   // PUT EDIT PROFILE API
// //   // PUT /api/Tutor/edit-profile
// //   // ============================================================

// //   Future<bool> updateTutorProfile({
// //     required String fullName,
// //     required String phone,
// //     required String cnic,
// //     required String qualification,
// //     required String experience,
// //     required String radius,
// //     required String location,
// //     required String latitude,
// //     required String longitude,
// //   }) async {
// //     if (!mounted || isSaving) return false;

// //     setState(() {
// //       isSaving = true;
// //     });

// //     try {
// //       final String latText = latitude.trim();
// //       final String lngText = longitude.trim();

// //       final double? lat = latText.isEmpty ? null : double.tryParse(latText);
// //       final double? lng = lngText.isEmpty ? null : double.tryParse(lngText);

// //       if (latText.isNotEmpty && lat == null) {
// //         showMessage('Please enter a valid latitude.', isError: true);
// //         return false;
// //       }

// //       if (lngText.isNotEmpty && lng == null) {
// //         showMessage('Please enter a valid longitude.', isError: true);
// //         return false;
// //       }

// //       // Latitude and longitude must be entered together, or both empty.
// //       if ((lat == null) != (lng == null)) {
// //         showMessage(
// //           'Enter both latitude and longitude, or leave both empty.',
// //           isError: true,
// //         );
// //         return false;
// //       }

// //       final String experienceText = experience.trim();
// //       final int? experienceYears =
// //           experienceText.isEmpty ? null : int.tryParse(experienceText);

// //       if (experienceText.isNotEmpty && experienceYears == null) {
// //         showMessage(
// //           'Experience must be a whole number of years.',
// //           isError: true,
// //         );
// //         return false;
// //       }

// //       final String radiusText = radius.trim();
// //       final int? radiusKm =
// //           radiusText.isEmpty ? null : int.tryParse(radiusText);

// //       if (radiusText.isNotEmpty && radiusKm == null) {
// //         showMessage('Travel radius must be a whole number.', isError: true);
// //         return false;
// //       }

// //       final Map<String, dynamic> requestBody = {
// //         'fullName': fullName.trim(),
// //         'phone': phone.trim(),
// //         'cnic': cnic.trim().isEmpty ? null : cnic.trim(),
// //         'qualification':
// //             qualification.trim().isEmpty ? null : qualification.trim(),
// //         'experience': experienceYears,
// //         'radius': radiusKm,
// //         'location': location.trim().isEmpty ? null : location.trim(),
// //         'latitude': lat,
// //         'longitude': lng,
// //       };

// //       debugPrint('Updating tutor profile...');
// //       final response = await ApiClient.put(
// //         '/api/Tutor/edit-profile',
// //         requestBody,
// //       );

// //       debugPrint('TUTOR PROFILE UPDATE STATUS: ${response.statusCode}');
// //       debugPrint('TUTOR PROFILE UPDATE BODY: ${response.body}');

// //       final decoded = await ApiClient.decodeJson(response);

// //       if (!mounted) return false;

// //       if (response.statusCode == 200) {
// //         Map<String, dynamic> serverValues = <String, dynamic>{};

// //         if (decoded is Map) {
// //           final dynamic responseData =
// //               decoded['data'] is Map ? decoded['data'] : decoded;

// //           if (responseData is Map) {
// //             serverValues = Map<String, dynamic>.from(responseData);
// //             serverValues.remove('message');
// //           }
// //         }

// //         setState(() {
// //           // Merge instead of replacing the complete profile.
// //           profileData = {
// //             ...profileData,
// //             ...serverValues,
// //           };
// //         });

// //         return true;
// //       }

// //       final String message = decoded is Map
// //           ? (decoded['message'] ??
// //                   decoded['title'] ??
// //                   'Failed to update profile')
// //               .toString()
// //           : 'Failed to update profile (HTTP ${response.statusCode}).';

// //       showMessage(message, isError: true);
// //       return false;
// //     } catch (e, stackTrace) {
// //       debugPrint('TUTOR PROFILE UPDATE ERROR: $e');
// //       debugPrintStack(stackTrace: stackTrace);

// //       showMessage(
// //         'Unable to update profile. Please try again.',
// //         isError: true,
// //       );
// //       return false;
// //     } finally {
// //       if (mounted) {
// //         setState(() {
// //           isSaving = false;
// //         });
// //       }
// //     }
// //   }

// //   // ============================================================
// //   // SNACKBAR
// //   // ============================================================

// //   void showMessage(String message, {bool isError = false}) {
// //     if (!mounted) return;

// //     ScaffoldMessenger.of(context).hideCurrentSnackBar();

// //     ScaffoldMessenger.of(context).showSnackBar(
// //       SnackBar(
// //         content: Text(message),
// //         backgroundColor: isError ? Colors.red.shade700 : mainColor,
// //         behavior: SnackBarBehavior.floating,
// //         margin: const EdgeInsets.all(16),
// //         shape: RoundedRectangleBorder(
// //           borderRadius: BorderRadius.circular(12),
// //         ),
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // HELPERS
// //   // ============================================================

// //   String get initials {
// //     final name = (profileData['full_name'] ?? '').toString().trim();

// //     if (name.isEmpty) return 'T';

// //     final parts = name.split(' ').where((e) => e.isNotEmpty).toList();

// //     return parts.take(2).map((e) => e[0]).join().toUpperCase();
// //   }

// //   String getValue(String key) {
// //     final value = profileData[key];

// //     if (value == null || value.toString().trim().isEmpty) {
// //       return 'Not provided';
// //     }

// //     return value.toString();
// //   }

// //   // ============================================================
// //   // OPEN EDIT PROFILE DIALOG
// //   // ============================================================

// //   Future<void> openEditProfile() async {
// //     final bool? updated = await showDialog<bool>(
// //       context: context,
// //       barrierDismissible: false,
// //       builder: (dialogContext) {
// //         return _EditTutorProfileDialog(
// //           profileData: profileData,
// //           mainColor: mainColor,
// //           onSave: updateTutorProfile,
// //           onError: (message) => showMessage(message, isError: true),
// //         );
// //       },
// //     );

// //     if (updated == true && mounted) {
// //       showMessage('Profile updated successfully!');
// //     }
// //   }

// //   // ============================================================
// //   // UI BUILDING BLOCKS
// //   // ============================================================

// //   Widget _card({required Widget child}) {
// //     return Container(
// //       width: double.infinity,
// //       padding: const EdgeInsets.all(19),
// //       decoration: BoxDecoration(
// //         color: Colors.white,
// //         borderRadius: BorderRadius.circular(18),
// //         border: Border.all(
// //           color: Colors.grey.shade100,
// //         ),
// //         boxShadow: [
// //           BoxShadow(
// //             color: Colors.black.withOpacity(0.035),
// //             blurRadius: 15,
// //             offset: const Offset(0, 5),
// //           ),
// //         ],
// //       ),
// //       child: child,
// //     );
// //   }

// //   Widget _sectionTitle(String title, String subtitle) {
// //     return Padding(
// //       padding: const EdgeInsets.only(left: 3),
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           Text(
// //             title,
// //             style: const TextStyle(
// //               fontSize: 13,
// //               fontWeight: FontWeight.bold,
// //               letterSpacing: 1,
// //               color: Color(0xff333333),
// //             ),
// //           ),
// //           const SizedBox(height: 4),
// //           Text(
// //             subtitle,
// //             style: TextStyle(
// //               fontSize: 12,
// //               color: Colors.grey.shade500,
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _infoRow({
// //     required IconData icon,
// //     required Color iconColor,
// //     required Color iconBg,
// //     required String title,
// //     required String value,
// //   }) {
// //     return Row(
// //       children: [
// //         Container(
// //           height: 43,
// //           width: 43,
// //           decoration: BoxDecoration(
// //             color: iconBg,
// //             borderRadius: BorderRadius.circular(12),
// //           ),
// //           child: Icon(
// //             icon,
// //             color: iconColor,
// //             size: 21,
// //           ),
// //         ),
// //         const SizedBox(width: 13),
// //         Expanded(
// //           child: Column(
// //             crossAxisAlignment: CrossAxisAlignment.start,
// //             children: [
// //               Text(
// //                 title,
// //                 style: TextStyle(
// //                   fontSize: 11,
// //                   color: Colors.grey.shade500,
// //                   fontWeight: FontWeight.w500,
// //                 ),
// //               ),
// //               const SizedBox(height: 5),
// //               Text(
// //                 value,
// //                 style: const TextStyle(
// //                   fontSize: 14,
// //                   fontWeight: FontWeight.w600,
// //                   color: Color(0xff333333),
// //                 ),
// //               ),
// //             ],
// //           ),
// //         ),
// //       ],
// //     );
// //   }

// //   // ============================================================
// //   // ERROR VIEW
// //   // ============================================================

// //   Widget _buildErrorView() {
// //     return Center(
// //       child: SingleChildScrollView(
// //         padding: const EdgeInsets.all(30),
// //         child: Column(
// //           mainAxisSize: MainAxisSize.min,
// //           children: [
// //             Icon(
// //               Icons.error_outline_rounded,
// //               size: 48,
// //               color: Colors.red.shade300,
// //             ),
// //             const SizedBox(height: 14),
// //             Text(
// //               errorMessage.isEmpty
// //                   ? 'Unable to load your profile.'
// //                   : errorMessage,
// //               textAlign: TextAlign.center,
// //               style: TextStyle(
// //                 fontSize: 13.5,
// //                 color: Colors.grey.shade600,
// //                 height: 1.5,
// //               ),
// //             ),
// //             const SizedBox(height: 18),
// //             ElevatedButton.icon(
// //               style: ElevatedButton.styleFrom(
// //                 backgroundColor: mainColor,
// //                 foregroundColor: Colors.white,
// //                 shape: RoundedRectangleBorder(
// //                   borderRadius: BorderRadius.circular(12),
// //                 ),
// //               ),
// //               onPressed: () => fetchTutorProfile(),
// //               icon: const Icon(Icons.refresh_rounded),
// //               label: const Text('Try again'),
// //             ),
// //           ],
// //         ),
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // BUILD
// //   // ============================================================

// //   @override
// //   Widget build(BuildContext context) {
// //     return Scaffold(
// //       backgroundColor: backgroundColor,
// //       appBar: AppBar(
// //         backgroundColor: Colors.white,
// //         surfaceTintColor: Colors.transparent,
// //         elevation: 0,
// //         scrolledUnderElevation: 0,
// //         centerTitle: true,
// //         leading: IconButton(
// //           tooltip: 'Back',
// //           icon: const Icon(Icons.arrow_back_rounded, color: Color(0xff333333)),
// //           onPressed: _goBack,
// //         ),
// //         title: const Text(
// //           'My Profile',
// //           maxLines: 1,
// //           overflow: TextOverflow.ellipsis,
// //           style: TextStyle(
// //             color: Color(0xff333333),
// //             fontSize: 17,
// //             fontWeight: FontWeight.w800,
// //           ),
// //         ),
// //         actions: [
// //           IconButton(
// //             tooltip: 'Edit profile',
// //             icon: Icon(Icons.edit_rounded, color: mainColor),
// //             onPressed: isLoading ? null : openEditProfile,
// //           ),
// //           const SizedBox(width: 4),
// //         ],
// //         bottom: const PreferredSize(
// //           preferredSize: Size.fromHeight(1),
// //           child: Divider(height: 1, thickness: 1, color: Color(0xFFE7EDF2)),
// //         ),
// //       ),
// //       body: isLoading
// //           ? Center(
// //               child: CircularProgressIndicator(color: mainColor),
// //             )
// //           : (errorMessage.isNotEmpty || profileData.isEmpty)
// //               ? _buildErrorView()
// //               : RefreshIndicator(
// //                   color: mainColor,
// //                   onRefresh: () => fetchTutorProfile(showLoader: false),
// //                   child: SingleChildScrollView(
// //                     physics: const AlwaysScrollableScrollPhysics(),
// //                     padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
// //                     child: Column(
// //                       crossAxisAlignment: CrossAxisAlignment.start,
// //                       children: [
// //                         // ---- HEADER CARD ----
// //                         _card(
// //                           child: Row(
// //                             children: [
// //                               Container(
// //                                 height: 64,
// //                                 width: 64,
// //                                 decoration: BoxDecoration(
// //                                   color: const Color(0xFFE8F5F2),
// //                                   borderRadius: BorderRadius.circular(18),
// //                                 ),
// //                                 child: Center(
// //                                   child: Text(
// //                                     initials,
// //                                     style: TextStyle(
// //                                       fontSize: 23,
// //                                       fontWeight: FontWeight.bold,
// //                                       color: mainColor,
// //                                     ),
// //                                   ),
// //                                 ),
// //                               ),
// //                               const SizedBox(width: 15),
// //                               Expanded(
// //                                 child: Column(
// //                                   crossAxisAlignment: CrossAxisAlignment.start,
// //                                   children: [
// //                                     Text(
// //                                       getValue('full_name'),
// //                                       maxLines: 1,
// //                                       overflow: TextOverflow.ellipsis,
// //                                       style: const TextStyle(
// //                                         fontSize: 17,
// //                                         fontWeight: FontWeight.bold,
// //                                         color: Color(0xff333333),
// //                                       ),
// //                                     ),
// //                                     const SizedBox(height: 5),
// //                                     Text(
// //                                       getValue('email'),
// //                                       maxLines: 1,
// //                                       overflow: TextOverflow.ellipsis,
// //                                       style: TextStyle(
// //                                         fontSize: 12.5,
// //                                         color: Colors.grey.shade600,
// //                                       ),
// //                                     ),
// //                                     const SizedBox(height: 8),
// //                                     Container(
// //                                       padding: const EdgeInsets.symmetric(
// //                                         horizontal: 10,
// //                                         vertical: 4,
// //                                       ),
// //                                       decoration: BoxDecoration(
// //                                         color: const Color(0xFFE8F5F2),
// //                                         borderRadius: BorderRadius.circular(20),
// //                                       ),
// //                                       child: Text(
// //                                         getValue('teaching_mode'),
// //                                         maxLines: 1,
// //                                         overflow: TextOverflow.ellipsis,
// //                                         style: TextStyle(
// //                                           fontSize: 11,
// //                                           fontWeight: FontWeight.w700,
// //                                           color: mainColor,
// //                                         ),
// //                                       ),
// //                                     ),
// //                                   ],
// //                                 ),
// //                               ),
// //                             ],
// //                           ),
// //                         ),

// //                         const SizedBox(height: 22),

// //                         _sectionTitle(
// //                           'PROFESSIONAL DETAILS',
// //                           'Qualification, experience and travel radius.',
// //                         ),
// //                         const SizedBox(height: 12),

// //                         _card(
// //                           child: Column(
// //                             children: [
// //                               _infoRow(
// //                                 icon: Icons.school_outlined,
// //                                 iconColor: mainColor,
// //                                 iconBg: const Color(0xFFE8F5F2),
// //                                 title: 'Qualification',
// //                                 value: getValue('qualification'),
// //                               ),
// //                               const SizedBox(height: 15),
// //                               Divider(color: Colors.grey.shade100, height: 1),
// //                               const SizedBox(height: 15),
// //                               _infoRow(
// //                                 icon: Icons.workspace_premium_outlined,
// //                                 iconColor: const Color(0xFFB45309),
// //                                 iconBg: const Color(0xFFFFF4E5),
// //                                 title: 'Experience',
// //                                 value: getValue('experience') == 'Not provided'
// //                                     ? 'Not provided'
// //                                     : '${getValue('experience')} years',
// //                               ),
// //                               const SizedBox(height: 15),
// //                               Divider(color: Colors.grey.shade100, height: 1),
// //                               const SizedBox(height: 15),
// //                               _infoRow(
// //                                 icon: Icons.social_distance_outlined,
// //                                 iconColor: const Color(0xFF2563EB),
// //                                 iconBg: const Color(0xFFE7F0FF),
// //                                 title: 'Travel radius',
// //                                 value: getValue('radius') == 'Not provided'
// //                                     ? 'Not provided'
// //                                     : '${getValue('radius')} km',
// //                               ),
// //                             ],
// //                           ),
// //                         ),

// //                         const SizedBox(height: 22),

// //                         _sectionTitle(
// //                           'CONTACT DETAILS',
// //                           'Phone and national identity number.',
// //                         ),
// //                         const SizedBox(height: 12),

// //                         _card(
// //                           child: Column(
// //                             children: [
// //                               _infoRow(
// //                                 icon: Icons.phone_outlined,
// //                                 iconColor: mainColor,
// //                                 iconBg: const Color(0xFFE8F5F2),
// //                                 title: 'Phone',
// //                                 value: getValue('phone'),
// //                               ),
// //                               const SizedBox(height: 15),
// //                               Divider(color: Colors.grey.shade100, height: 1),
// //                               const SizedBox(height: 15),
// //                               _infoRow(
// //                                 icon: Icons.badge_outlined,
// //                                 iconColor: const Color(0xFF7C3AED),
// //                                 iconBg: const Color(0xFFF1E9FF),
// //                                 title: 'CNIC / National ID',
// //                                 value: getValue('cnic'),
// //                               ),
// //                             ],
// //                           ),
// //                         ),

// //                         const SizedBox(height: 22),

// //                         _sectionTitle(
// //                           'LOCATION',
// //                           'Area served for visiting classes.',
// //                         ),
// //                         const SizedBox(height: 12),

// //                         _card(
// //                           child: Column(
// //                             crossAxisAlignment: CrossAxisAlignment.start,
// //                             children: [
// //                               _infoRow(
// //                                 icon: Icons.location_on_outlined,
// //                                 iconColor: const Color(0xFFDC2626),
// //                                 iconBg: const Color(0xFFFDE8E8),
// //                                 title: 'Location',
// //                                 value: getValue('location'),
// //                               ),
// //                               const SizedBox(height: 15),
// //                               Divider(color: Colors.grey.shade100, height: 1),
// //                               const SizedBox(height: 15),
// //                               Row(
// //                                 children: [
// //                                   Expanded(
// //                                     child: _coordinateBox(
// //                                       title: 'Latitude',
// //                                       value: getValue('latitude'),
// //                                       icon: Icons.my_location_outlined,
// //                                     ),
// //                                   ),
// //                                   const SizedBox(width: 10),
// //                                   Expanded(
// //                                     child: _coordinateBox(
// //                                       title: 'Longitude',
// //                                       value: getValue('longitude'),
// //                                       icon: Icons.explore_outlined,
// //                                     ),
// //                                   ),
// //                                 ],
// //                               ),
// //                             ],
// //                           ),
// //                         ),

// //                         const SizedBox(height: 22),

// //                         // ---- EDIT BUTTON ----
// //                         SizedBox(
// //                           width: double.infinity,
// //                           child: ElevatedButton.icon(
// //                             style: ElevatedButton.styleFrom(
// //                               backgroundColor: mainColor,
// //                               foregroundColor: Colors.white,
// //                               padding: const EdgeInsets.symmetric(
// //                                 vertical: 14,
// //                               ),
// //                               shape: RoundedRectangleBorder(
// //                                 borderRadius: BorderRadius.circular(13),
// //                               ),
// //                             ),
// //                             onPressed: isSaving ? null : openEditProfile,
// //                             icon: const Icon(Icons.edit_rounded, size: 19),
// //                             label: const Text(
// //                               'Edit Profile',
// //                               style: TextStyle(
// //                                 fontSize: 14.5,
// //                                 fontWeight: FontWeight.w700,
// //                               ),
// //                             ),
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //                   ),
// //                 ),
// //     );
// //   }

// //   Widget _coordinateBox({
// //     required String title,
// //     required String value,
// //     required IconData icon,
// //   }) {
// //     return Container(
// //       padding: const EdgeInsets.all(13),
// //       decoration: BoxDecoration(
// //         color: backgroundColor,
// //         borderRadius: BorderRadius.circular(13),
// //         border: Border.all(
// //           color: Colors.grey.shade200,
// //         ),
// //       ),
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           Row(
// //             children: [
// //               Icon(
// //                 icon,
// //                 color: mainColor,
// //                 size: 16,
// //               ),
// //               const SizedBox(width: 6),
// //               Expanded(
// //                 child: Text(
// //                   title,
// //                   maxLines: 1,
// //                   overflow: TextOverflow.ellipsis,
// //                   style: TextStyle(
// //                     fontSize: 11,
// //                     color: Colors.grey.shade600,
// //                     fontWeight: FontWeight.w600,
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           ),
// //           const SizedBox(height: 7),
// //           Text(
// //             value,
// //             maxLines: 1,
// //             overflow: TextOverflow.ellipsis,
// //             style: const TextStyle(
// //               fontSize: 12.5,
// //               fontWeight: FontWeight.w700,
// //               color: Color(0xff333333),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }
// // }

// // // ============================================================
// // // EDIT PROFILE DIALOG
// // //
// // // OVERFLOW FIX:
// // // The old dialog added MediaQuery.viewInsets.bottom (keyboard height)
// // // to its own padding. Flutter's Dialog ALREADY shrinks itself for the
// // // keyboard, so the keyboard height was counted twice and the content
// // // overflowed ("BOTTOM OVERFLOWED BY ... PIXELS") when a text field was
// // // focused. The extra padding is removed and the form area is a
// // // scrollable Expanded, so it fits any screen / keyboard height.
// // // ============================================================

// // typedef _TutorSaveCallback = Future<bool> Function({
// //   required String fullName,
// //   required String phone,
// //   required String cnic,
// //   required String qualification,
// //   required String experience,
// //   required String radius,
// //   required String location,
// //   required String latitude,
// //   required String longitude,
// // });

// // class _EditTutorProfileDialog extends StatefulWidget {
// //   final Map<String, dynamic> profileData;
// //   final Color mainColor;
// //   final _TutorSaveCallback onSave;
// //   final void Function(String message) onError;

// //   const _EditTutorProfileDialog({
// //     required this.profileData,
// //     required this.mainColor,
// //     required this.onSave,
// //     required this.onError,
// //   });

// //   @override
// //   State<_EditTutorProfileDialog> createState() =>
// //       _EditTutorProfileDialogState();
// // }

// // class _EditTutorProfileDialogState extends State<_EditTutorProfileDialog> {
// //   final _formKey = GlobalKey<FormState>();

// //   late final TextEditingController _nameController;
// //   late final TextEditingController _phoneController;
// //   late final TextEditingController _cnicController;
// //   late final TextEditingController _qualificationController;
// //   late final TextEditingController _experienceController;
// //   late final TextEditingController _radiusController;
// //   late final TextEditingController _locationController;
// //   late final TextEditingController _latitudeController;
// //   late final TextEditingController _longitudeController;

// //   bool _saving = false;

// //   Color get _mainColor => widget.mainColor;

// //   @override
// //   void initState() {
// //     super.initState();

// //     final data = widget.profileData;

// //     _nameController =
// //         TextEditingController(text: data['full_name']?.toString() ?? '');
// //     _phoneController =
// //         TextEditingController(text: data['phone']?.toString() ?? '');
// //     _cnicController =
// //         TextEditingController(text: data['cnic']?.toString() ?? '');
// //     _qualificationController =
// //         TextEditingController(text: data['qualification']?.toString() ?? '');
// //     _experienceController =
// //         TextEditingController(text: data['experience']?.toString() ?? '');
// //     _radiusController =
// //         TextEditingController(text: data['radius']?.toString() ?? '');
// //     _locationController =
// //         TextEditingController(text: data['location']?.toString() ?? '');
// //     _latitudeController =
// //         TextEditingController(text: data['latitude']?.toString() ?? '');
// //     _longitudeController =
// //         TextEditingController(text: data['longitude']?.toString() ?? '');
// //   }

// //   @override
// //   void dispose() {
// //     _nameController.dispose();
// //     _phoneController.dispose();
// //     _cnicController.dispose();
// //     _qualificationController.dispose();
// //     _experienceController.dispose();
// //     _radiusController.dispose();
// //     _locationController.dispose();
// //     _latitudeController.dispose();
// //     _longitudeController.dispose();
// //     super.dispose();
// //   }

// //   Future<void> _submit() async {
// //     if (!_formKey.currentState!.validate()) return;

// //     final lat = _latitudeController.text.trim();
// //     final lng = _longitudeController.text.trim();

// //     // Latitude and longitude must be entered together, or both empty.
// //     if (lat.isEmpty != lng.isEmpty) {
// //       widget.onError(
// //         'Enter both latitude and longitude, or leave both empty.',
// //       );
// //       return;
// //     }

// //     FocusScope.of(context).unfocus();

// //     setState(() => _saving = true);

// //     final success = await widget.onSave(
// //       fullName: _nameController.text,
// //       phone: _phoneController.text,
// //       cnic: _cnicController.text,
// //       qualification: _qualificationController.text,
// //       experience: _experienceController.text,
// //       radius: _radiusController.text,
// //       location: _locationController.text,
// //       latitude: lat,
// //       longitude: lng,
// //     );

// //     if (!mounted) return;

// //     setState(() => _saving = false);

// //     if (success) {
// //       Navigator.of(context).pop(true);
// //     }
// //   }

// //   Future<void> _pickOnMap() async {
// //     final LatLng? picked = await Navigator.push<LatLng>(
// //       context,
// //       MaterialPageRoute(
// //         builder: (_) => const MapLocationScreen(),
// //       ),
// //     );

// //     if (picked != null && mounted) {
// //       setState(() {
// //         _latitudeController.text = picked.latitude.toStringAsFixed(6);
// //         _longitudeController.text = picked.longitude.toStringAsFixed(6);
// //       });
// //     }
// //   }

// //   Widget _sectionTitle(String title) {
// //     return Text(
// //       title,
// //       style: TextStyle(
// //         color: _mainColor,
// //         fontSize: 11,
// //         fontWeight: FontWeight.bold,
// //         letterSpacing: 1.2,
// //       ),
// //     );
// //   }

// //   Widget _field({
// //     required TextEditingController controller,
// //     required String label,
// //     required IconData icon,
// //     TextInputType keyboardType = TextInputType.text,
// //     bool requiredField = false,
// //     String? Function(String?)? validator,
// //   }) {
// //     return TextFormField(
// //       controller: controller,
// //       keyboardType: keyboardType,
// //       textCapitalization: TextCapitalization.words,
// //       style: const TextStyle(
// //         fontSize: 14,
// //         fontWeight: FontWeight.w500,
// //       ),
// //       decoration: InputDecoration(
// //         labelText: label,
// //         prefixIcon: Icon(
// //           icon,
// //           size: 19,
// //           color: _mainColor,
// //         ),
// //         border: OutlineInputBorder(
// //           borderRadius: BorderRadius.circular(12),
// //           borderSide: BorderSide(color: Colors.grey.shade300),
// //         ),
// //         enabledBorder: OutlineInputBorder(
// //           borderRadius: BorderRadius.circular(12),
// //           borderSide: BorderSide(color: Colors.grey.shade300),
// //         ),
// //         focusedBorder: OutlineInputBorder(
// //           borderRadius: BorderRadius.circular(12),
// //           borderSide: BorderSide(color: _mainColor, width: 1.6),
// //         ),
// //         contentPadding: const EdgeInsets.symmetric(
// //           horizontal: 14,
// //           vertical: 13,
// //         ),
// //         labelStyle: TextStyle(
// //           color: Colors.grey.shade600,
// //           fontSize: 13,
// //         ),
// //         suffixIcon: requiredField
// //             ? Icon(
// //                 Icons.star_rate_rounded,
// //                 size: 13,
// //                 color: Colors.red.shade400,
// //               )
// //             : null,
// //       ),
// //       validator: validator ??
// //           (requiredField
// //               ? (value) {
// //                   if (value == null || value.trim().isEmpty) {
// //                     return 'This field is required';
// //                   }
// //                   return null;
// //                 }
// //               : null),
// //     );
// //   }

// //   String? _intValidator(String? value) {
// //     final text = value?.trim() ?? '';

// //     if (text.isEmpty) return null;

// //     final int? parsed = int.tryParse(text);

// //     if (parsed == null) return 'Enter a whole number';

// //     if (parsed < 0) return 'Cannot be negative';

// //     return null;
// //   }

// //   @override
// //   Widget build(BuildContext context) {
// //     return PopScope(
// //       canPop: !_saving,
// //       child: Dialog(
// //         backgroundColor: Colors.white,
// //         insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
// //         shape: RoundedRectangleBorder(
// //           borderRadius: BorderRadius.circular(20),
// //         ),
// //         child: ConstrainedBox(
// //           constraints: BoxConstraints(
// //             maxWidth: 480,
// //             maxHeight: MediaQuery.sizeOf(context).height * 0.88,
// //           ),
// //           // NOTE: no keyboard padding here. Dialog already handles it.
// //           child: Padding(
// //             padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
// //             child: Form(
// //               key: _formKey,
// //               child: Column(
// //                 children: [
// //                   // ---- TITLE ----
// //                   Row(
// //                     children: [
// //                       Expanded(
// //                         child: Text(
// //                           'Edit Profile',
// //                           maxLines: 1,
// //                           overflow: TextOverflow.ellipsis,
// //                           style: TextStyle(
// //                             fontSize: 18,
// //                             fontWeight: FontWeight.bold,
// //                             color: _mainColor,
// //                           ),
// //                         ),
// //                       ),
// //                       IconButton(
// //                         onPressed:
// //                             _saving ? null : () => Navigator.of(context).pop(),
// //                         icon: const Icon(Icons.close_rounded),
// //                       ),
// //                     ],
// //                   ),

// //                   const SizedBox(height: 4),

// //                   // ---- SCROLLABLE FORM ----
// //                   Expanded(
// //                     child: SingleChildScrollView(
// //                       keyboardDismissBehavior:
// //                           ScrollViewKeyboardDismissBehavior.onDrag,
// //                       padding: const EdgeInsets.only(top: 6, bottom: 6),
// //                       child: Column(
// //                         crossAxisAlignment: CrossAxisAlignment.start,
// //                         children: [
// //                           _sectionTitle('PERSONAL INFORMATION'),
// //                           const SizedBox(height: 12),

// //                           _field(
// //                             controller: _nameController,
// //                             label: 'Full Name',
// //                             icon: Icons.person_outline,
// //                             requiredField: true,
// //                           ),
// //                           const SizedBox(height: 14),

// //                           _field(
// //                             controller: _phoneController,
// //                             label: 'Phone',
// //                             icon: Icons.phone_outlined,
// //                             requiredField: true,
// //                             keyboardType: TextInputType.phone,
// //                           ),
// //                           const SizedBox(height: 14),

// //                           _field(
// //                             controller: _cnicController,
// //                             label: 'CNIC / National ID',
// //                             icon: Icons.badge_outlined,
// //                             keyboardType: TextInputType.number,
// //                           ),

// //                           const SizedBox(height: 22),

// //                           _sectionTitle('PROFESSIONAL INFORMATION'),
// //                           const SizedBox(height: 12),

// //                           _field(
// //                             controller: _qualificationController,
// //                             label: 'Qualification',
// //                             icon: Icons.school_outlined,
// //                           ),
// //                           const SizedBox(height: 14),

// //                           Row(
// //                             crossAxisAlignment: CrossAxisAlignment.start,
// //                             children: [
// //                               Expanded(
// //                                 child: _field(
// //                                   controller: _experienceController,
// //                                   label: 'Experience (yrs)',
// //                                   icon: Icons.workspace_premium_outlined,
// //                                   keyboardType: TextInputType.number,
// //                                   validator: _intValidator,
// //                                 ),
// //                               ),
// //                               const SizedBox(width: 12),
// //                               Expanded(
// //                                 child: _field(
// //                                   controller: _radiusController,
// //                                   label: 'Radius (km)',
// //                                   icon: Icons.social_distance_outlined,
// //                                   keyboardType: TextInputType.number,
// //                                   validator: _intValidator,
// //                                 ),
// //                               ),
// //                             ],
// //                           ),

// //                           const SizedBox(height: 22),

// //                           _sectionTitle('LOCATION INFORMATION'),
// //                           const SizedBox(height: 12),

// //                           SizedBox(
// //                             width: double.infinity,
// //                             child: OutlinedButton.icon(
// //                               onPressed: _saving ? null : _pickOnMap,
// //                               icon:
// //                                   Icon(Icons.map_outlined, color: _mainColor),
// //                               label: Text(
// //                                 'Pick Location on Map',
// //                                 style: TextStyle(
// //                                   color: _mainColor,
// //                                   fontWeight: FontWeight.w600,
// //                                 ),
// //                               ),
// //                               style: OutlinedButton.styleFrom(
// //                                 padding: const EdgeInsets.symmetric(
// //                                   vertical: 12,
// //                                 ),
// //                                 side: BorderSide(
// //                                   color: _mainColor.withValues(alpha: 0.4),
// //                                 ),
// //                                 shape: RoundedRectangleBorder(
// //                                   borderRadius: BorderRadius.circular(12),
// //                                 ),
// //                               ),
// //                             ),
// //                           ),
// //                           const SizedBox(height: 12),

// //                           _field(
// //                             controller: _locationController,
// //                             label: 'Location (area / city)',
// //                             icon: Icons.location_on_outlined,
// //                           ),
// //                           const SizedBox(height: 14),

// //                           Row(
// //                             crossAxisAlignment: CrossAxisAlignment.start,
// //                             children: [
// //                               Expanded(
// //                                 child: _field(
// //                                   controller: _latitudeController,
// //                                   label: 'Latitude',
// //                                   icon: Icons.my_location_outlined,
// //                                   keyboardType:
// //                                       const TextInputType.numberWithOptions(
// //                                     decimal: true,
// //                                     signed: true,
// //                                   ),
// //                                 ),
// //                               ),
// //                               const SizedBox(width: 12),
// //                               Expanded(
// //                                 child: _field(
// //                                   controller: _longitudeController,
// //                                   label: 'Longitude',
// //                                   icon: Icons.explore_outlined,
// //                                   keyboardType:
// //                                       const TextInputType.numberWithOptions(
// //                                     decimal: true,
// //                                     signed: true,
// //                                   ),
// //                                 ),
// //                               ),
// //                             ],
// //                           ),

// //                           const SizedBox(height: 8),
// //                         ],
// //                       ),
// //                     ),
// //                   ),

// //                   const SizedBox(height: 12),

// //                   // ---- ACTIONS ----
// //                   Row(
// //                     children: [
// //                       Expanded(
// //                         child: OutlinedButton(
// //                           onPressed: _saving
// //                               ? null
// //                               : () => Navigator.of(context).pop(),
// //                           style: OutlinedButton.styleFrom(
// //                             padding: const EdgeInsets.symmetric(vertical: 13),
// //                             side: BorderSide(color: Colors.grey.shade300),
// //                             shape: RoundedRectangleBorder(
// //                               borderRadius: BorderRadius.circular(12),
// //                             ),
// //                           ),
// //                           child: const Text(
// //                             'Cancel',
// //                             style: TextStyle(
// //                               fontWeight: FontWeight.w600,
// //                               color: Color(0xff333333),
// //                             ),
// //                           ),
// //                         ),
// //                       ),
// //                       const SizedBox(width: 12),
// //                       Expanded(
// //                         child: ElevatedButton(
// //                           onPressed: _saving ? null : _submit,
// //                           style: ElevatedButton.styleFrom(
// //                             backgroundColor: _mainColor,
// //                             foregroundColor: Colors.white,
// //                             padding: const EdgeInsets.symmetric(vertical: 13),
// //                             shape: RoundedRectangleBorder(
// //                               borderRadius: BorderRadius.circular(12),
// //                             ),
// //                           ),
// //                           child: _saving
// //                               ? const SizedBox(
// //                                   width: 18,
// //                                   height: 18,
// //                                   child: CircularProgressIndicator(
// //                                     strokeWidth: 2,
// //                                     color: Colors.white,
// //                                   ),
// //                                 )
// //                               : const Text(
// //                                   'Save Changes',
// //                                   maxLines: 1,
// //                                   overflow: TextOverflow.ellipsis,
// //                                   style: TextStyle(
// //                                     fontWeight: FontWeight.w700,
// //                                   ),
// //                                 ),
// //                         ),
// //                       ),
// //                     ],
// //                   ),
// //                 ],
// //               ),
// //             ),
// //           ),
// //         ),
// //       ),
// //     );
// //   }
// // }

// // // =============================================================
// // // 2) TUTOR PROFILE (student-facing viewer)
// // //
// // // Complete tutor record opened by the "View Profile" button on the
// // // Compare Tutors screen.
// // //
// // // GET api/Student/tutor-profile/{tutorId}
// // // =============================================================

// // class TutorProfile extends StatefulWidget {
// //   final int tutorId;
// //   final int? courseId;
// //   final String? courseName;
// //   final String? initialTutorName;

// //   const TutorProfile({
// //     super.key,
// //     required this.tutorId,
// //     this.courseId,
// //     this.courseName,
// //     this.initialTutorName,
// //   });

// //   @override
// //   State<TutorProfile> createState() => _TutorProfileState();
// // }

// // class _TutorProfileState extends State<TutorProfile> {
// //   static const Color primaryColor = CompareColors.primary;
// //   static const Color darkPrimaryColor = CompareColors.darkPrimary;
// //   static const Color backgroundColor = CompareColors.background;

// //   Map<String, dynamic>? _profile;
// //   bool _isLoading = true;
// //   String _errorMessage = '';

// //   @override
// //   void initState() {
// //     super.initState();
// //     _loadProfile();
// //   }

// //   // ============================================================
// //   // BACK
// //   // ============================================================

// //   void _goBack() {
// //     Navigator.of(context).maybePop();
// //   }

// //   // ============================================================
// //   // DATA
// //   // ============================================================

// //   Future<void> _loadProfile() async {
// //     setState(() {
// //       _isLoading = true;
// //       _errorMessage = '';
// //     });

// //     try {
// //       final String endpoint =
// //           '/api/Student/tutor-profile/${widget.tutorId}'
// //           '${widget.courseId != null ? '?courseId=${widget.courseId}' : ''}';

// //       final response = await ApiClient.get(endpoint);
// //       final dynamic data = await ApiClient.decodeJson(response);

// //       if (!mounted) return;

// //       if (response.statusCode >= 200 &&
// //           response.statusCode < 300 &&
// //           data is Map) {
// //         setState(() {
// //           _profile = Map<String, dynamic>.from(data);
// //           _isLoading = false;
// //         });
// //         return;
// //       }

// //       setState(() {
// //         _isLoading = false;
// //         _profile = null;
// //         _errorMessage = _extractErrorMessage(
// //           data,
// //           'Unable to load this tutor profile.',
// //         );
// //       });
// //     } catch (error) {
// //       if (!mounted) return;

// //       setState(() {
// //         _isLoading = false;
// //         _profile = null;
// //         _errorMessage = error
// //             .toString()
// //             .replaceFirst('Exception: ', '')
// //             .replaceFirst('Exception', 'Unable to load this tutor profile.');
// //       });
// //     }
// //   }

// //   String _extractErrorMessage(dynamic data, String fallback) {
// //     if (data is Map) {
// //       final dynamic message = data['message'] ?? data['error'];

// //       if (message != null && message.toString().trim().isNotEmpty) {
// //         return message.toString();
// //       }
// //     }

// //     return fallback;
// //   }

// //   // ============================================================
// //   // SMALL HELPERS
// //   // ============================================================

// //   String _text(dynamic value, [String fallback = 'Not provided']) {
// //     if (value == null) return fallback;

// //     final String text = value.toString().trim();

// //     if (text.isEmpty || text.toLowerCase() == 'null') return fallback;

// //     return text;
// //   }

// //   double _toDouble(dynamic value) {
// //     if (value is num) return value.toDouble();

// //     return double.tryParse(value?.toString().trim() ?? '') ?? 0;
// //   }

// //   int _toInt(dynamic value) {
// //     if (value is num) return value.toInt();

// //     return int.tryParse(value?.toString().trim() ?? '') ?? 0;
// //   }

// //   String _formatFee(dynamic value) {
// //     if (value == null) return 'Not provided';

// //     final double? amount = double.tryParse(value.toString());

// //     if (amount == null) return 'Not provided';

// //     final String formatted = amount == amount.roundToDouble()
// //         ? amount.toStringAsFixed(0)
// //         : amount.toStringAsFixed(2);

// //     return 'Rs. $formatted / hour';
// //   }

// //   String _formatDate(dynamic value) {
// //     if (value == null) return '';

// //     final DateTime? date = DateTime.tryParse(value.toString());

// //     if (date == null) return value.toString();

// //     final String day = date.day.toString().padLeft(2, '0');
// //     final String month = date.month.toString().padLeft(2, '0');

// //     return '$day/$month/${date.year}';
// //   }

// //   // ============================================================
// //   // BUILD
// //   // ============================================================

// //   @override
// //   Widget build(BuildContext context) {
// //     final String name = _text(
// //       _profile?['tutor_name'],
// //       widget.initialTutorName ?? 'Tutor',
// //     );

// //     return Scaffold(
// //       backgroundColor: backgroundColor,
// //       appBar: AppBar(
// //         elevation: 0,
// //         backgroundColor: Colors.white,
// //         surfaceTintColor: Colors.white,
// //         foregroundColor: CompareColors.text,
// //         centerTitle: true,
// //         // BACK ARROW: returns to the previous screen.
// //         leading: IconButton(
// //           tooltip: 'Back',
// //           icon: const Icon(Icons.arrow_back_rounded),
// //           onPressed: _goBack,
// //         ),
// //         // OVERFLOW FIX: Column is now mainAxisSize.min and both texts
// //         // are single-line with ellipsis, so a large font size or a long
// //         // tutor name can never push the title past the AppBar height.
// //         title: Column(
// //           mainAxisSize: MainAxisSize.min,
// //           children: [
// //             const Text(
// //               'TUTOR PROFILE',
// //               maxLines: 1,
// //               style: TextStyle(
// //                 color: primaryColor,
// //                 fontSize: 10,
// //                 fontWeight: FontWeight.bold,
// //                 letterSpacing: 1.5,
// //               ),
// //             ),
// //             const SizedBox(height: 2),
// //             Text(
// //               name,
// //               maxLines: 1,
// //               overflow: TextOverflow.ellipsis,
// //               style: const TextStyle(
// //                 fontSize: 15,
// //                 fontWeight: FontWeight.bold,
// //                 color: CompareColors.text,
// //               ),
// //             ),
// //           ],
// //         ),
// //         actions: [
// //           // FAVOURITE TUTORS: save / remove this tutor from the
// //           // student's favourite list (heart icon).
// //           FavouriteHeartButton(
// //             tutorId: widget.tutorId,
// //             tutorName: name,
// //             iconSize: 22,
// //           ),
// //           const SizedBox(width: 4),
// //         ],
// //       ),
// //       body: _buildBody(name),
// //     );
// //   }

// //   Widget _buildBody(String name) {
// //     if (_isLoading) {
// //       return const Center(
// //         child: CircularProgressIndicator(color: primaryColor),
// //       );
// //     }

// //     if (_errorMessage.isNotEmpty || _profile == null) {
// //       return Center(
// //         child: SingleChildScrollView(
// //           padding: const EdgeInsets.all(24),
// //           child: Column(
// //             mainAxisSize: MainAxisSize.min,
// //             children: [
// //               Icon(
// //                 Icons.person_off_outlined,
// //                 size: 46,
// //                 color: Colors.grey.shade400,
// //               ),
// //               const SizedBox(height: 14),
// //               Text(
// //                 _errorMessage.isEmpty
// //                     ? 'Unable to load this tutor profile.'
// //                     : _errorMessage,
// //                 textAlign: TextAlign.center,
// //                 style: const TextStyle(
// //                   fontSize: 13,
// //                   height: 1.5,
// //                   color: Colors.black54,
// //                 ),
// //               ),
// //               const SizedBox(height: 16),
// //               ElevatedButton.icon(
// //                 onPressed: _loadProfile,
// //                 icon: const Icon(Icons.refresh, size: 18),
// //                 label: const Text('Try again'),
// //                 style: ElevatedButton.styleFrom(
// //                   backgroundColor: primaryColor,
// //                   foregroundColor: Colors.white,
// //                   elevation: 0,
// //                   shape: RoundedRectangleBorder(
// //                     borderRadius: BorderRadius.circular(11),
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           ),
// //         ),
// //       );
// //     }

// //     final Map<String, dynamic> profile = _profile!;
// //     final List<dynamic> courses =
// //         profile['courses'] is List ? profile['courses'] as List : <dynamic>[];
// //     final List<dynamic> previousTeachers = profile['previous_teachers'] is List
// //         ? profile['previous_teachers'] as List
// //         : <dynamic>[];
// //     final List<dynamic> languages = profile['programming_languages'] is List
// //         ? profile['programming_languages'] as List
// //         : <dynamic>[];
// //     final List<dynamic> reviews =
// //         profile['reviews'] is List ? profile['reviews'] as List : <dynamic>[];

// //     return RefreshIndicator(
// //       color: primaryColor,
// //       onRefresh: _loadProfile,
// //       child: ListView(
// //         physics: const AlwaysScrollableScrollPhysics(),
// //         padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
// //         children: [
// //           _buildHeaderCard(profile, name),
// //           const SizedBox(height: 14),
// //           _buildFactsCard(profile),
// //           if (courses.isNotEmpty) ...[
// //             const SizedBox(height: 14),
// //             _buildCoursesCard(courses),
// //           ],
// //           if (previousTeachers.isNotEmpty) ...[
// //             const SizedBox(height: 14),
// //             _buildPreviousTeachersCard(previousTeachers),
// //           ],
// //           if (languages.isNotEmpty) ...[
// //             const SizedBox(height: 14),
// //             _buildLanguagesCard(languages),
// //           ],
// //           if (reviews.isNotEmpty) ...[
// //             const SizedBox(height: 14),
// //             _buildReviewsCard(reviews),
// //           ],
// //         ],
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // CARDS
// //   // ============================================================

// //   Widget _card({required Widget child}) {
// //     return Container(
// //       width: double.infinity,
// //       padding: const EdgeInsets.all(15),
// //       decoration: BoxDecoration(
// //         color: Colors.white,
// //         borderRadius: BorderRadius.circular(16),
// //         border: Border.all(color: const Color(0xFFE3E8EA)),
// //         boxShadow: [
// //           BoxShadow(
// //             color: Colors.black.withOpacity(0.03),
// //             blurRadius: 10,
// //             offset: const Offset(0, 3),
// //           ),
// //         ],
// //       ),
// //       child: child,
// //     );
// //   }

// //   Widget _sectionTitle(IconData icon, String title) {
// //     return Row(
// //       children: [
// //         Icon(icon, size: 17, color: primaryColor),
// //         const SizedBox(width: 8),
// //         Expanded(
// //           child: Text(
// //             title,
// //             maxLines: 1,
// //             overflow: TextOverflow.ellipsis,
// //             style: const TextStyle(
// //               fontSize: 13,
// //               fontWeight: FontWeight.bold,
// //               color: CompareColors.text,
// //             ),
// //           ),
// //         ),
// //       ],
// //     );
// //   }

// //   Widget _buildHeaderCard(Map<String, dynamic> profile, String name) {
// //     final String initials = name
// //         .trim()
// //         .split(RegExp(r'\s+'))
// //         .where((String word) => word.isNotEmpty)
// //         .map((String word) => word[0])
// //         .take(2)
// //         .join()
// //         .toUpperCase();

// //     final double rating = _toDouble(profile['average_rating']);
// //     final int reviews = _toInt(profile['total_reviews']);
// //     final String? picture = profile['profile_picture_url']?.toString();

// //     return _card(
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           Row(
// //             children: [
// //               if (picture != null && picture.isNotEmpty)
// //                 ClipOval(
// //                   child: Image.network(
// //                     picture,
// //                     width: 62,
// //                     height: 62,
// //                     fit: BoxFit.cover,
// //                     errorBuilder: (_, __, ___) =>
// //                         _avatarBox(initials.isEmpty ? 'T' : initials),
// //                   ),
// //                 )
// //               else
// //                 _avatarBox(initials.isEmpty ? 'T' : initials),
// //               const SizedBox(width: 13),
// //               Expanded(
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Text(
// //                       name,
// //                       style: const TextStyle(
// //                         fontSize: 16,
// //                         fontWeight: FontWeight.bold,
// //                         color: CompareColors.text,
// //                       ),
// //                     ),
// //                     const SizedBox(height: 5),
// //                     Row(
// //                       children: [
// //                         const Icon(
// //                           Icons.star_rounded,
// //                           size: 16,
// //                           color: Colors.amber,
// //                         ),
// //                         const SizedBox(width: 4),
// //                         Expanded(
// //                           child: Text(
// //                             reviews == 0
// //                                 ? 'No reviews yet'
// //                                 : '${rating.toStringAsFixed(1)} ($reviews reviews)',
// //                             maxLines: 1,
// //                             overflow: TextOverflow.ellipsis,
// //                             style: const TextStyle(
// //                               fontSize: 11.5,
// //                               fontWeight: FontWeight.w600,
// //                               color: Colors.black54,
// //                             ),
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //                     const SizedBox(height: 7),
// //                     Wrap(
// //                       spacing: 6,
// //                       runSpacing: 6,
// //                       children: [
// //                         _pill(
// //                           _text(profile['teaching_mode'], 'Mode not set'),
// //                           primaryColor,
// //                         ),
// //                         if (_text(profile['tutor_status'], '').isNotEmpty)
// //                           _pill(
// //                             _text(profile['tutor_status']),
// //                             Colors.blueGrey,
// //                           ),
// //                       ],
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //             ],
// //           ),
// //           if (widget.courseName != null) ...[
// //             const SizedBox(height: 13),
// //             Container(
// //               width: double.infinity,
// //               padding: const EdgeInsets.all(10),
// //               decoration: BoxDecoration(
// //                 color: CompareColors.highlight,
// //                 borderRadius: BorderRadius.circular(10),
// //                 border: Border.all(color: const Color(0xFFC9E7E0)),
// //               ),
// //               child: Row(
// //                 children: [
// //                   const Icon(
// //                     Icons.menu_book_outlined,
// //                     size: 15,
// //                     color: darkPrimaryColor,
// //                   ),
// //                   const SizedBox(width: 7),
// //                   Expanded(
// //                     child: Text(
// //                       'Comparing for ${widget.courseName}',
// //                       style: const TextStyle(
// //                         fontSize: 11.5,
// //                         fontWeight: FontWeight.w600,
// //                         color: darkPrimaryColor,
// //                       ),
// //                     ),
// //                   ),
// //                 ],
// //               ),
// //             ),
// //           ],
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _avatarBox(String initials) {
// //     return Container(
// //       height: 62,
// //       width: 62,
// //       decoration: BoxDecoration(
// //         color: const Color(0xFFE8F5F2),
// //         borderRadius: BorderRadius.circular(16),
// //         border: Border.all(color: const Color(0xFFC9E7E0)),
// //       ),
// //       child: Center(
// //         child: Text(
// //           initials,
// //           style: const TextStyle(
// //             fontSize: 20,
// //             fontWeight: FontWeight.bold,
// //             color: primaryColor,
// //           ),
// //         ),
// //       ),
// //     );
// //   }

// //   Widget _pill(String text, Color color) {
// //     return Container(
// //       padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
// //       decoration: BoxDecoration(
// //         color: color.withOpacity(0.10),
// //         borderRadius: BorderRadius.circular(20),
// //         border: Border.all(color: color.withOpacity(0.35)),
// //       ),
// //       child: Text(
// //         text,
// //         style: TextStyle(
// //           fontSize: 10,
// //           fontWeight: FontWeight.bold,
// //           color: color,
// //         ),
// //       ),
// //     );
// //   }

// //   Widget _buildFactsCard(Map<String, dynamic> profile) {
// //     final int? selectedCourseId = widget.courseId;
// //     final List<dynamic> courses =
// //         profile['courses'] is List ? profile['courses'] as List : <dynamic>[];

// //     dynamic selectedCourse;
// //     if (selectedCourseId != null) {
// //       for (final dynamic course in courses) {
// //         if (course is Map && _toInt(course['course_id']) == selectedCourseId) {
// //           selectedCourse = course;
// //           break;
// //         }
// //       }
// //     }

// //     return _card(
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           _sectionTitle(Icons.badge_outlined, 'Tutor details'),
// //           const SizedBox(height: 12),
// //           _factRow(
// //             Icons.school_outlined,
// //             'Qualification',
// //             _text(profile['qualification']),
// //           ),
// //           _factRow(
// //             Icons.workspace_premium_outlined,
// //             'Experience',
// //             profile['experience'] == null
// //                 ? 'Not provided'
// //                 : '${_toInt(profile['experience'])} year(s)',
// //           ),
// //           _factRow(
// //             Icons.payments_outlined,
// //             selectedCourse != null
// //                 ? 'Hourly fee (${_text(selectedCourse['course_title'], 'this course')})'
// //                 : 'Hourly fee',
// //             _formatFee(selectedCourse?['hourly_rate']),
// //             valueColor: primaryColor,
// //           ),
// //           _factRow(
// //             Icons.star_border_rounded,
// //             selectedCourseId != null
// //                 ? 'Rating for this course'
// //                 : 'Average rating',
// //             selectedCourseId != null
// //                 ? (_toInt(profile['selected_course_total_reviews']) == 0
// //                     ? 'No reviews yet'
// //                     : '${_toDouble(profile['selected_course_rating']).toStringAsFixed(1)} '
// //                         '(${_toInt(profile['selected_course_total_reviews'])} reviews)')
// //                 : (_toInt(profile['total_reviews']) == 0
// //                     ? 'No reviews yet'
// //                     : '${_toDouble(profile['average_rating']).toStringAsFixed(1)} '
// //                         '(${_toInt(profile['total_reviews'])} reviews)'),
// //           ),
// //           _factRow(
// //             Icons.location_on_outlined,
// //             'Location',
// //             _text(profile['location'], 'Location unavailable'),
// //           ),
// //           _factRow(
// //             Icons.groups_outlined,
// //             'Teaching mode',
// //             _text(profile['teaching_mode']),
// //           ),
// //           if (selectedCourse != null) ...[
// //             _factRow(
// //               Icons.account_balance_outlined,
// //               'Institute (this course)',
// //               _text(selectedCourse['institute']),
// //             ),
// //             _factRow(
// //               Icons.grade_outlined,
// //               'Grade (this course)',
// //               _text(selectedCourse['grade']),
// //             ),
// //           ],
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _factRow(
// //     IconData icon,
// //     String label,
// //     String value, {
// //     Color? valueColor,
// //   }) {
// //     return Padding(
// //       padding: const EdgeInsets.only(bottom: 9),
// //       child: Row(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           Icon(icon, size: 15, color: const Color(0xFF90A4AE)),
// //           const SizedBox(width: 9),
// //           Expanded(
// //             flex: 4,
// //             child: Text(
// //               label,
// //               style: const TextStyle(
// //                 fontSize: 11.5,
// //                 color: Color(0xFF78909C),
// //                 fontWeight: FontWeight.w600,
// //               ),
// //             ),
// //           ),
// //           Expanded(
// //             flex: 6,
// //             child: Text(
// //               value,
// //               style: TextStyle(
// //                 fontSize: 11.5,
// //                 fontWeight: FontWeight.w700,
// //                 color: valueColor ?? CompareColors.text,
// //               ),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _buildCoursesCard(List<dynamic> courses) {
// //     return _card(
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           _sectionTitle(Icons.menu_book_outlined, 'Courses & hourly fees'),
// //           const SizedBox(height: 10),
// //           for (final dynamic item in courses)
// //             if (item is Map)
// //               Container(
// //                 margin: const EdgeInsets.only(bottom: 8),
// //                 padding: const EdgeInsets.all(10),
// //                 decoration: BoxDecoration(
// //                   color: const Color(0xFFF7FAFA),
// //                   borderRadius: BorderRadius.circular(10),
// //                   border: Border.all(color: const Color(0xFFE8EEEE)),
// //                 ),
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Row(
// //                       children: [
// //                         Expanded(
// //                           child: Text(
// //                             _text(item['course_title'], 'Course'),
// //                             style: const TextStyle(
// //                               fontSize: 12.5,
// //                               fontWeight: FontWeight.bold,
// //                               color: CompareColors.text,
// //                             ),
// //                           ),
// //                         ),
// //                         const SizedBox(width: 8),
// //                         Text(
// //                           _formatFee(item['hourly_rate']),
// //                           style: const TextStyle(
// //                             fontSize: 12,
// //                             fontWeight: FontWeight.bold,
// //                             color: primaryColor,
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //                     const SizedBox(height: 5),
// //                     Text(
// //                       'Grade: ${_text(item['grade'])}  •  '
// //                       'Institute: ${_text(item['institute'])}',
// //                       style: const TextStyle(
// //                         fontSize: 10.5,
// //                         color: Colors.black54,
// //                         height: 1.35,
// //                       ),
// //                     ),
// //                     if (item['lab_completed'] == true)
// //                       const Padding(
// //                         padding: EdgeInsets.only(top: 3),
// //                         child: Text(
// //                           'Lab completed',
// //                           style: TextStyle(
// //                             fontSize: 10.5,
// //                             fontWeight: FontWeight.w600,
// //                             color: Colors.green,
// //                           ),
// //                         ),
// //                       ),
// //                   ],
// //                 ),
// //               ),
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _buildPreviousTeachersCard(List<dynamic> teachers) {
// //     return _card(
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           _sectionTitle(
// //               Icons.person_search_outlined, 'Previously studied under'),
// //           const SizedBox(height: 10),
// //           for (final dynamic item in teachers)
// //             if (item is Map)
// //               Container(
// //                 width: double.infinity,
// //                 margin: const EdgeInsets.only(bottom: 7),
// //                 padding: const EdgeInsets.all(10),
// //                 decoration: BoxDecoration(
// //                   color: const Color(0xFFF7FAFA),
// //                   borderRadius: BorderRadius.circular(10),
// //                 ),
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Text(
// //                       _text(item['teacher_name'], 'Teacher'),
// //                       style: const TextStyle(
// //                         fontSize: 12,
// //                         fontWeight: FontWeight.bold,
// //                       ),
// //                     ),
// //                     const SizedBox(height: 3),
// //                     Text(
// //                       'Institute: ${_text(item['institute'])}'
// //                       '${item['study_year'] == null ? '' : '  •  Year: ${_toInt(item['study_year'])}'}',
// //                       style: const TextStyle(
// //                         fontSize: 10.5,
// //                         color: Colors.black54,
// //                       ),
// //                     ),
// //                     if (_text(item['description'], '').isNotEmpty)
// //                       Padding(
// //                         padding: const EdgeInsets.only(top: 3),
// //                         child: Text(
// //                           _text(item['description']),
// //                           style: const TextStyle(
// //                             fontSize: 10.5,
// //                             color: Colors.black54,
// //                             height: 1.35,
// //                           ),
// //                         ),
// //                       ),
// //                   ],
// //                 ),
// //               ),
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _buildLanguagesCard(List<dynamic> languages) {
// //     final Set<String> names = <String>{};

// //     for (final dynamic item in languages) {
// //       if (item is Map) {
// //         final String name = _text(item['language_name'], '');

// //         if (name.isNotEmpty) names.add(name);
// //       }
// //     }

// //     if (names.isEmpty) return const SizedBox.shrink();

// //     return _card(
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           _sectionTitle(Icons.code, 'Programming languages'),
// //           const SizedBox(height: 10),
// //           Wrap(
// //             spacing: 7,
// //             runSpacing: 7,
// //             children: [
// //               for (final String name in names)
// //                 Container(
// //                   padding: const EdgeInsets.symmetric(
// //                     horizontal: 11,
// //                     vertical: 6,
// //                   ),
// //                   decoration: BoxDecoration(
// //                     color: Colors.deepPurple.shade50,
// //                     borderRadius: BorderRadius.circular(20),
// //                   ),
// //                   child: Text(
// //                     name,
// //                     style: TextStyle(
// //                       fontSize: 11,
// //                       fontWeight: FontWeight.w600,
// //                       color: Colors.deepPurple.shade700,
// //                     ),
// //                   ),
// //                 ),
// //             ],
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _buildReviewsCard(List<dynamic> reviews) {
// //     return _card(
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           _sectionTitle(Icons.rate_review_outlined, 'Student reviews'),
// //           const SizedBox(height: 10),
// //           for (final dynamic item in reviews)
// //             if (item is Map)
// //               Container(
// //                 width: double.infinity,
// //                 margin: const EdgeInsets.only(bottom: 8),
// //                 padding: const EdgeInsets.all(10),
// //                 decoration: BoxDecoration(
// //                   color: const Color(0xFFF7FAFA),
// //                   borderRadius: BorderRadius.circular(10),
// //                 ),
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Row(
// //                       children: [
// //                         Row(
// //                           children: [
// //                             for (int i = 1; i <= 5; i++)
// //                               Icon(
// //                                 i <= _toInt(item['rating'])
// //                                     ? Icons.star_rounded
// //                                     : Icons.star_border_rounded,
// //                                 size: 13,
// //                                 color: Colors.amber,
// //                               ),
// //                           ],
// //                         ),
// //                         const Spacer(),
// //                         Text(
// //                           _formatDate(item['feedback_date']),
// //                           style: const TextStyle(
// //                             fontSize: 9.5,
// //                             color: Color(0xFF90A4AE),
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //                     const SizedBox(height: 4),
// //                     Text(
// //                       _text(item['comment'], ''),
// //                       style: const TextStyle(
// //                         fontSize: 11.5,
// //                         height: 1.4,
// //                         color: Colors.black87,
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //         ],
// //       ),
// //     );
// //   }
// // }

































// // import 'package:flutter/material.dart';
// // import 'package:house_of_tutor/CompareWidgets.dart';
// // import 'package:house_of_tutor/FavouriteTutorWidgets.dart';
// // import 'package:house_of_tutor/MapLocationScreen.dart';
// // import 'package:house_of_tutor/TutorDashboard.dart';
// // import 'package:house_of_tutor/services/api_client.dart';
// // import 'package:latlong2/latlong.dart';

// // // =============================================================
// // // THIS FILE CONTAINS TWO SCREENS
// // //
// // // 1) TutorMyProfile  -> the LOGGED-IN TUTOR's own profile
// // //                       (view + edit). Used from the Tutor drawer.
// // //                       GET /api/Tutor/my-profile
// // //                       PUT /api/Tutor/edit-profile
// // //
// // // 2) TutorProfile    -> a tutor's profile as seen by a STUDENT
// // //                       (opened from Compare Tutors / favourites).
// // //                       GET /api/Student/tutor-profile/{tutorId}
// // //
// // // TutorMyProfile.dart is no longer needed: delete that file and
// // // import this file (TutorProfile.dart) instead.
// // // =============================================================

// // // =============================================================
// // // 1) TUTOR MY PROFILE (own profile)
// // // =============================================================

// // class TutorMyProfile extends StatefulWidget {
// //   const TutorMyProfile({super.key});

// //   @override
// //   State<TutorMyProfile> createState() => _TutorMyProfileState();
// // }

// // class _TutorMyProfileState extends State<TutorMyProfile> {
// //   // ============================================================
// //   // THEME
// //   // ============================================================

// //   final Color mainColor = const Color(0xff1E8E7E);
// //   final Color backgroundColor = const Color(0xffF4F6F8);

// //   // ============================================================
// //   // STATE
// //   // ============================================================

// //   bool isLoading = true;
// //   bool isSaving = false;

// //   Map<String, dynamic> profileData = <String, dynamic>{};

// //   String errorMessage = '';

// //   // ============================================================
// //   // INIT
// //   // ============================================================

// //   @override
// //   void initState() {
// //     super.initState();
// //     fetchTutorProfile();
// //   }

// //   // ============================================================
// //   // BACK
// //   //
// //   // Goes to the previous screen. If there is no previous screen
// //   // (screen was opened with pushReplacement) go to the dashboard
// //   // so the user is never stuck on a black screen.
// //   // ============================================================

// //   void _goBack() {
// //     final navigator = Navigator.of(context);

// //     if (navigator.canPop()) {
// //       navigator.pop();
// //       return;
// //     }

// //     navigator.pushReplacement(
// //       MaterialPageRoute(builder: (_) => const TutorDashboard()),
// //     );
// //   }

// //   // ============================================================
// //   // GET TUTOR PROFILE API
// //   // GET /api/Tutor/my-profile
// //   // ============================================================

// //   Future<void> fetchTutorProfile({bool showLoader = true}) async {
// //     if (showLoader && mounted) {
// //       setState(() {
// //         isLoading = true;
// //         errorMessage = '';
// //       });
// //     }

// //     try {
// //       final response = await ApiClient.get(
// //         '/api/Tutor/my-profile',
// //       );

// //       final data = await ApiClient.decodeJson(response);

// //       if (!mounted) return;

// //       if (response.statusCode == 200) {
// //         if (data is Map) {
// //           final dynamic profile = data['data'] is Map ? data['data'] : data;

// //           setState(() {
// //             profileData = Map<String, dynamic>.from(profile as Map);
// //             isLoading = false;
// //             errorMessage = '';
// //           });
// //         } else {
// //           setState(() {
// //             isLoading = false;
// //             errorMessage = 'Invalid profile response from server.';
// //           });
// //         }
// //       } else {
// //         setState(() {
// //           isLoading = false;
// //           errorMessage = data is Map
// //               ? (data['message'] ?? 'Failed to load profile').toString()
// //               : 'Failed to load profile';
// //         });
// //       }
// //     } catch (e) {
// //       if (!mounted) return;

// //       setState(() {
// //         isLoading = false;
// //         errorMessage = 'Unable to connect to server. Please try again.';
// //       });
// //     }
// //   }

// //   Future<void> _setOutsideRadiusTeaching(bool enabled) async {
// //     if (isSaving) return;
// //     setState(() => isSaving = true);
// //     try {
// //       final response = await ApiClient.put(
// //         '/api/Tutor/outside-radius-setting',
// //         {'acceptOutsideRadius': enabled},
// //       );
// //       final data = await ApiClient.decodeJson(response);
// //       if (!mounted) return;
// //       if (response.statusCode == 200) {
// //         setState(() {
// //           profileData['accept_outside_radius'] = enabled;
// //           isSaving = false;
// //         });
// //         showMessage(enabled
// //             ? 'Outside-radius teaching enabled.'
// //             : 'Outside-radius teaching disabled.');
// //       } else {
// //         setState(() => isSaving = false);
// //         showMessage(data is Map ? (data['message'] ?? 'Could not update setting.').toString() : 'Could not update setting.', isError: true);
// //       }
// //     } catch (_) {
// //       if (!mounted) return;
// //       setState(() => isSaving = false);
// //       showMessage('Unable to update the setting. Please try again.', isError: true);
// //     }
// //   }

// //   // ============================================================
// //   // PUT EDIT PROFILE API
// //   // PUT /api/Tutor/edit-profile
// //   // ============================================================

// //   Future<bool> updateTutorProfile({
// //     required String fullName,
// //     required String phone,
// //     required String cnic,
// //     required String qualification,
// //     required String experience,
// //     required String radius,
// //     required String location,
// //     required String latitude,
// //     required String longitude,
// //   }) async {
// //     if (!mounted || isSaving) return false;

// //     setState(() {
// //       isSaving = true;
// //     });

// //     try {
// //       final String latText = latitude.trim();
// //       final String lngText = longitude.trim();

// //       final double? lat = latText.isEmpty ? null : double.tryParse(latText);
// //       final double? lng = lngText.isEmpty ? null : double.tryParse(lngText);

// //       if (latText.isNotEmpty && lat == null) {
// //         showMessage('Please enter a valid latitude.', isError: true);
// //         return false;
// //       }

// //       if (lngText.isNotEmpty && lng == null) {
// //         showMessage('Please enter a valid longitude.', isError: true);
// //         return false;
// //       }

// //       // Latitude and longitude must be entered together, or both empty.
// //       if ((lat == null) != (lng == null)) {
// //         showMessage(
// //           'Enter both latitude and longitude, or leave both empty.',
// //           isError: true,
// //         );
// //         return false;
// //       }

// //       final String experienceText = experience.trim();
// //       final int? experienceYears =
// //           experienceText.isEmpty ? null : int.tryParse(experienceText);

// //       if (experienceText.isNotEmpty && experienceYears == null) {
// //         showMessage(
// //           'Experience must be a whole number of years.',
// //           isError: true,
// //         );
// //         return false;
// //       }

// //       final String radiusText = radius.trim();
// //       final int? radiusKm =
// //           radiusText.isEmpty ? null : int.tryParse(radiusText);

// //       if (radiusText.isNotEmpty && radiusKm == null) {
// //         showMessage('Travel radius must be a whole number.', isError: true);
// //         return false;
// //       }

// //       final Map<String, dynamic> requestBody = {
// //         'fullName': fullName.trim(),
// //         'phone': phone.trim(),
// //         'cnic': cnic.trim().isEmpty ? null : cnic.trim(),
// //         'qualification':
// //             qualification.trim().isEmpty ? null : qualification.trim(),
// //         'experience': experienceYears,
// //         'radius': radiusKm,
// //         'location': location.trim().isEmpty ? null : location.trim(),
// //         'latitude': lat,
// //         'longitude': lng,
// //       };

// //       debugPrint('Updating tutor profile...');
// //       final response = await ApiClient.put(
// //         '/api/Tutor/edit-profile',
// //         requestBody,
// //       );

// //       debugPrint('TUTOR PROFILE UPDATE STATUS: ${response.statusCode}');
// //       debugPrint('TUTOR PROFILE UPDATE BODY: ${response.body}');

// //       final decoded = await ApiClient.decodeJson(response);

// //       if (!mounted) return false;

// //       if (response.statusCode == 200) {
// //         Map<String, dynamic> serverValues = <String, dynamic>{};

// //         if (decoded is Map) {
// //           final dynamic responseData =
// //               decoded['data'] is Map ? decoded['data'] : decoded;

// //           if (responseData is Map) {
// //             serverValues = Map<String, dynamic>.from(responseData);
// //             serverValues.remove('message');
// //           }
// //         }

// //         setState(() {
// //           // Merge instead of replacing the complete profile.
// //           profileData = {
// //             ...profileData,
// //             ...serverValues,
// //           };
// //         });

// //         return true;
// //       }

// //       final String message = decoded is Map
// //           ? (decoded['message'] ??
// //                   decoded['title'] ??
// //                   'Failed to update profile')
// //               .toString()
// //           : 'Failed to update profile (HTTP ${response.statusCode}).';

// //       showMessage(message, isError: true);
// //       return false;
// //     } catch (e, stackTrace) {
// //       debugPrint('TUTOR PROFILE UPDATE ERROR: $e');
// //       debugPrintStack(stackTrace: stackTrace);

// //       showMessage(
// //         'Unable to update profile. Please try again.',
// //         isError: true,
// //       );
// //       return false;
// //     } finally {
// //       if (mounted) {
// //         setState(() {
// //           isSaving = false;
// //         });
// //       }
// //     }
// //   }

// //   // ============================================================
// //   // SNACKBAR
// //   // ============================================================

// //   void showMessage(String message, {bool isError = false}) {
// //     if (!mounted) return;

// //     ScaffoldMessenger.of(context).hideCurrentSnackBar();

// //     ScaffoldMessenger.of(context).showSnackBar(
// //       SnackBar(
// //         content: Text(message),
// //         backgroundColor: isError ? Colors.red.shade700 : mainColor,
// //         behavior: SnackBarBehavior.floating,
// //         margin: const EdgeInsets.all(16),
// //         shape: RoundedRectangleBorder(
// //           borderRadius: BorderRadius.circular(12),
// //         ),
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // HELPERS
// //   // ============================================================

// //   String get initials {
// //     final name = (profileData['full_name'] ?? '').toString().trim();

// //     if (name.isEmpty) return 'T';

// //     final parts = name.split(' ').where((e) => e.isNotEmpty).toList();

// //     return parts.take(2).map((e) => e[0]).join().toUpperCase();
// //   }

// //   String getValue(String key) {
// //     final value = profileData[key];

// //     if (value == null || value.toString().trim().isEmpty) {
// //       return 'Not provided';
// //     }

// //     return value.toString();
// //   }

// //   // ============================================================
// //   // OPEN EDIT PROFILE DIALOG
// //   // ============================================================

// //   Future<void> openEditProfile() async {
// //     final bool? updated = await showDialog<bool>(
// //       context: context,
// //       barrierDismissible: false,
// //       builder: (dialogContext) {
// //         return _EditTutorProfileDialog(
// //           profileData: profileData,
// //           mainColor: mainColor,
// //           onSave: updateTutorProfile,
// //           onError: (message) => showMessage(message, isError: true),
// //         );
// //       },
// //     );

// //     if (updated == true && mounted) {
// //       showMessage('Profile updated successfully!');
// //     }
// //   }

// //   // ============================================================
// //   // UI BUILDING BLOCKS
// //   // ============================================================

// //   Widget _card({required Widget child}) {
// //     return Container(
// //       width: double.infinity,
// //       padding: const EdgeInsets.all(19),
// //       decoration: BoxDecoration(
// //         color: Colors.white,
// //         borderRadius: BorderRadius.circular(18),
// //         border: Border.all(
// //           color: Colors.grey.shade100,
// //         ),
// //         boxShadow: [
// //           BoxShadow(
// //             color: Colors.black.withOpacity(0.035),
// //             blurRadius: 15,
// //             offset: const Offset(0, 5),
// //           ),
// //         ],
// //       ),
// //       child: child,
// //     );
// //   }

// //   Widget _sectionTitle(String title, String subtitle) {
// //     return Padding(
// //       padding: const EdgeInsets.only(left: 3),
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           Text(
// //             title,
// //             style: const TextStyle(
// //               fontSize: 13,
// //               fontWeight: FontWeight.bold,
// //               letterSpacing: 1,
// //               color: Color(0xff333333),
// //             ),
// //           ),
// //           const SizedBox(height: 4),
// //           Text(
// //             subtitle,
// //             style: TextStyle(
// //               fontSize: 12,
// //               color: Colors.grey.shade500,
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _infoRow({
// //     required IconData icon,
// //     required Color iconColor,
// //     required Color iconBg,
// //     required String title,
// //     required String value,
// //   }) {
// //     return Row(
// //       children: [
// //         Container(
// //           height: 43,
// //           width: 43,
// //           decoration: BoxDecoration(
// //             color: iconBg,
// //             borderRadius: BorderRadius.circular(12),
// //           ),
// //           child: Icon(
// //             icon,
// //             color: iconColor,
// //             size: 21,
// //           ),
// //         ),
// //         const SizedBox(width: 13),
// //         Expanded(
// //           child: Column(
// //             crossAxisAlignment: CrossAxisAlignment.start,
// //             children: [
// //               Text(
// //                 title,
// //                 style: TextStyle(
// //                   fontSize: 11,
// //                   color: Colors.grey.shade500,
// //                   fontWeight: FontWeight.w500,
// //                 ),
// //               ),
// //               const SizedBox(height: 5),
// //               Text(
// //                 value,
// //                 style: const TextStyle(
// //                   fontSize: 14,
// //                   fontWeight: FontWeight.w600,
// //                   color: Color(0xff333333),
// //                 ),
// //               ),
// //             ],
// //           ),
// //         ),
// //       ],
// //     );
// //   }

// //   // ============================================================
// //   // ERROR VIEW
// //   // ============================================================

// //   Widget _buildErrorView() {
// //     return Center(
// //       child: SingleChildScrollView(
// //         padding: const EdgeInsets.all(30),
// //         child: Column(
// //           mainAxisSize: MainAxisSize.min,
// //           children: [
// //             Icon(
// //               Icons.error_outline_rounded,
// //               size: 48,
// //               color: Colors.red.shade300,
// //             ),
// //             const SizedBox(height: 14),
// //             Text(
// //               errorMessage.isEmpty
// //                   ? 'Unable to load your profile.'
// //                   : errorMessage,
// //               textAlign: TextAlign.center,
// //               style: TextStyle(
// //                 fontSize: 13.5,
// //                 color: Colors.grey.shade600,
// //                 height: 1.5,
// //               ),
// //             ),
// //             const SizedBox(height: 18),
// //             ElevatedButton.icon(
// //               style: ElevatedButton.styleFrom(
// //                 backgroundColor: mainColor,
// //                 foregroundColor: Colors.white,
// //                 shape: RoundedRectangleBorder(
// //                   borderRadius: BorderRadius.circular(12),
// //                 ),
// //               ),
// //               onPressed: () => fetchTutorProfile(),
// //               icon: const Icon(Icons.refresh_rounded),
// //               label: const Text('Try again'),
// //             ),
// //           ],
// //         ),
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // BUILD
// //   // ============================================================

// //   @override
// //   Widget build(BuildContext context) {
// //     return Scaffold(
// //       backgroundColor: backgroundColor,
// //       appBar: AppBar(
// //         backgroundColor: Colors.white,
// //         surfaceTintColor: Colors.transparent,
// //         elevation: 0,
// //         scrolledUnderElevation: 0,
// //         centerTitle: true,
// //         leading: IconButton(
// //           tooltip: 'Back',
// //           icon: const Icon(Icons.arrow_back_rounded, color: Color(0xff333333)),
// //           onPressed: _goBack,
// //         ),
// //         title: const Text(
// //           'My Profile',
// //           maxLines: 1,
// //           overflow: TextOverflow.ellipsis,
// //           style: TextStyle(
// //             color: Color(0xff333333),
// //             fontSize: 17,
// //             fontWeight: FontWeight.w800,
// //           ),
// //         ),
// //         actions: [
// //           IconButton(
// //             tooltip: 'Edit profile',
// //             icon: Icon(Icons.edit_rounded, color: mainColor),
// //             onPressed: isLoading ? null : openEditProfile,
// //           ),
// //           const SizedBox(width: 4),
// //         ],
// //         bottom: const PreferredSize(
// //           preferredSize: Size.fromHeight(1),
// //           child: Divider(height: 1, thickness: 1, color: Color(0xFFE7EDF2)),
// //         ),
// //       ),
// //       body: isLoading
// //           ? Center(
// //               child: CircularProgressIndicator(color: mainColor),
// //             )
// //           : (errorMessage.isNotEmpty || profileData.isEmpty)
// //               ? _buildErrorView()
// //               : RefreshIndicator(
// //                   color: mainColor,
// //                   onRefresh: () => fetchTutorProfile(showLoader: false),
// //                   child: SingleChildScrollView(
// //                     physics: const AlwaysScrollableScrollPhysics(),
// //                     padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
// //                     child: Column(
// //                       crossAxisAlignment: CrossAxisAlignment.start,
// //                       children: [
// //                         // ---- HEADER CARD ----
// //                         _card(
// //                           child: Row(
// //                             children: [
// //                               Container(
// //                                 height: 64,
// //                                 width: 64,
// //                                 decoration: BoxDecoration(
// //                                   color: const Color(0xFFE8F5F2),
// //                                   borderRadius: BorderRadius.circular(18),
// //                                 ),
// //                                 child: Center(
// //                                   child: Text(
// //                                     initials,
// //                                     style: TextStyle(
// //                                       fontSize: 23,
// //                                       fontWeight: FontWeight.bold,
// //                                       color: mainColor,
// //                                     ),
// //                                   ),
// //                                 ),
// //                               ),
// //                               const SizedBox(width: 15),
// //                               Expanded(
// //                                 child: Column(
// //                                   crossAxisAlignment: CrossAxisAlignment.start,
// //                                   children: [
// //                                     Text(
// //                                       getValue('full_name'),
// //                                       maxLines: 1,
// //                                       overflow: TextOverflow.ellipsis,
// //                                       style: const TextStyle(
// //                                         fontSize: 17,
// //                                         fontWeight: FontWeight.bold,
// //                                         color: Color(0xff333333),
// //                                       ),
// //                                     ),
// //                                     const SizedBox(height: 5),
// //                                     Text(
// //                                       getValue('email'),
// //                                       maxLines: 1,
// //                                       overflow: TextOverflow.ellipsis,
// //                                       style: TextStyle(
// //                                         fontSize: 12.5,
// //                                         color: Colors.grey.shade600,
// //                                       ),
// //                                     ),
// //                                     const SizedBox(height: 8),
// //                                     Container(
// //                                       padding: const EdgeInsets.symmetric(
// //                                         horizontal: 10,
// //                                         vertical: 4,
// //                                       ),
// //                                       decoration: BoxDecoration(
// //                                         color: const Color(0xFFE8F5F2),
// //                                         borderRadius: BorderRadius.circular(20),
// //                                       ),
// //                                       child: Text(
// //                                         getValue('teaching_mode'),
// //                                         maxLines: 1,
// //                                         overflow: TextOverflow.ellipsis,
// //                                         style: TextStyle(
// //                                           fontSize: 11,
// //                                           fontWeight: FontWeight.w700,
// //                                           color: mainColor,
// //                                         ),
// //                                       ),
// //                                     ),
// //                                   ],
// //                                 ),
// //                               ),
// //                             ],
// //                           ),
// //                         ),

// //                         const SizedBox(height: 22),

// //                         _sectionTitle(
// //                           'PROFESSIONAL DETAILS',
// //                           'Qualification, experience and travel radius.',
// //                         ),
// //                         const SizedBox(height: 12),

// //                         _card(
// //                           child: Column(
// //                             children: [
// //                               _infoRow(
// //                                 icon: Icons.school_outlined,
// //                                 iconColor: mainColor,
// //                                 iconBg: const Color(0xFFE8F5F2),
// //                                 title: 'Qualification',
// //                                 value: getValue('qualification'),
// //                               ),
// //                               const SizedBox(height: 15),
// //                               Divider(color: Colors.grey.shade100, height: 1),
// //                               const SizedBox(height: 15),
// //                               _infoRow(
// //                                 icon: Icons.workspace_premium_outlined,
// //                                 iconColor: const Color(0xFFB45309),
// //                                 iconBg: const Color(0xFFFFF4E5),
// //                                 title: 'Experience',
// //                                 value: getValue('experience') == 'Not provided'
// //                                     ? 'Not provided'
// //                                     : '${getValue('experience')} years',
// //                               ),
// //                               const SizedBox(height: 15),
// //                               Divider(color: Colors.grey.shade100, height: 1),
// //                               const SizedBox(height: 15),
// //                               _infoRow(
// //                                 icon: Icons.social_distance_outlined,
// //                                 iconColor: const Color(0xFF2563EB),
// //                                 iconBg: const Color(0xFFE7F0FF),
// //                                 title: 'Travel radius',
// //                                 value: getValue('radius') == 'Not provided'
// //                                     ? 'Not provided'
// //                                     : '${getValue('radius')} km',
// //                               ),
// //                             ],
// //                           ),
// //                         ),

// //                         const SizedBox(height: 22),

// //                         _card(
// //                           child: SwitchListTile.adaptive(
// //                             contentPadding: EdgeInsets.zero,
// //                             activeColor: mainColor,
// //                             value: profileData['accept_outside_radius'] == true,
// //                             onChanged: isSaving ? null : _setOutsideRadiusTeaching,
// //                             title: const Text('Accept outside-radius requests', style: TextStyle(fontWeight: FontWeight.w700)),
// //                             subtitle: const Text('Students beyond your selected radius can request a class. You must accept each request; bookings are never confirmed automatically.'),
// //                           ),
// //                         ),
// //                         const SizedBox(height: 22),

// //                         _sectionTitle(
// //                           'CONTACT DETAILS',
// //                           'Phone and national identity number.',
// //                         ),
// //                         const SizedBox(height: 12),

// //                         _card(
// //                           child: Column(
// //                             children: [
// //                               _infoRow(
// //                                 icon: Icons.phone_outlined,
// //                                 iconColor: mainColor,
// //                                 iconBg: const Color(0xFFE8F5F2),
// //                                 title: 'Phone',
// //                                 value: getValue('phone'),
// //                               ),
// //                               const SizedBox(height: 15),
// //                               Divider(color: Colors.grey.shade100, height: 1),
// //                               const SizedBox(height: 15),
// //                               _infoRow(
// //                                 icon: Icons.badge_outlined,
// //                                 iconColor: const Color(0xFF7C3AED),
// //                                 iconBg: const Color(0xFFF1E9FF),
// //                                 title: 'CNIC / National ID',
// //                                 value: getValue('cnic'),
// //                               ),
// //                             ],
// //                           ),
// //                         ),

// //                         const SizedBox(height: 22),

// //                         _sectionTitle(
// //                           'LOCATION',
// //                           'Area served for visiting classes.',
// //                         ),
// //                         const SizedBox(height: 12),

// //                         _card(
// //                           child: Column(
// //                             crossAxisAlignment: CrossAxisAlignment.start,
// //                             children: [
// //                               _infoRow(
// //                                 icon: Icons.location_on_outlined,
// //                                 iconColor: const Color(0xFFDC2626),
// //                                 iconBg: const Color(0xFFFDE8E8),
// //                                 title: 'Location',
// //                                 value: getValue('location'),
// //                               ),
// //                               const SizedBox(height: 15),
// //                               Divider(color: Colors.grey.shade100, height: 1),
// //                               const SizedBox(height: 15),
// //                               Row(
// //                                 children: [
// //                                   Expanded(
// //                                     child: _coordinateBox(
// //                                       title: 'Latitude',
// //                                       value: getValue('latitude'),
// //                                       icon: Icons.my_location_outlined,
// //                                     ),
// //                                   ),
// //                                   const SizedBox(width: 10),
// //                                   Expanded(
// //                                     child: _coordinateBox(
// //                                       title: 'Longitude',
// //                                       value: getValue('longitude'),
// //                                       icon: Icons.explore_outlined,
// //                                     ),
// //                                   ),
// //                                 ],
// //                               ),
// //                             ],
// //                           ),
// //                         ),

// //                         const SizedBox(height: 22),

// //                         // ---- EDIT BUTTON ----
// //                         SizedBox(
// //                           width: double.infinity,
// //                           child: ElevatedButton.icon(
// //                             style: ElevatedButton.styleFrom(
// //                               backgroundColor: mainColor,
// //                               foregroundColor: Colors.white,
// //                               padding: const EdgeInsets.symmetric(
// //                                 vertical: 14,
// //                               ),
// //                               shape: RoundedRectangleBorder(
// //                                 borderRadius: BorderRadius.circular(13),
// //                               ),
// //                             ),
// //                             onPressed: isSaving ? null : openEditProfile,
// //                             icon: const Icon(Icons.edit_rounded, size: 19),
// //                             label: const Text(
// //                               'Edit Profile',
// //                               style: TextStyle(
// //                                 fontSize: 14.5,
// //                                 fontWeight: FontWeight.w700,
// //                               ),
// //                             ),
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //                   ),
// //                 ),
// //     );
// //   }

// //   Widget _coordinateBox({
// //     required String title,
// //     required String value,
// //     required IconData icon,
// //   }) {
// //     return Container(
// //       padding: const EdgeInsets.all(13),
// //       decoration: BoxDecoration(
// //         color: backgroundColor,
// //         borderRadius: BorderRadius.circular(13),
// //         border: Border.all(
// //           color: Colors.grey.shade200,
// //         ),
// //       ),
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           Row(
// //             children: [
// //               Icon(
// //                 icon,
// //                 color: mainColor,
// //                 size: 16,
// //               ),
// //               const SizedBox(width: 6),
// //               Expanded(
// //                 child: Text(
// //                   title,
// //                   maxLines: 1,
// //                   overflow: TextOverflow.ellipsis,
// //                   style: TextStyle(
// //                     fontSize: 11,
// //                     color: Colors.grey.shade600,
// //                     fontWeight: FontWeight.w600,
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           ),
// //           const SizedBox(height: 7),
// //           Text(
// //             value,
// //             maxLines: 1,
// //             overflow: TextOverflow.ellipsis,
// //             style: const TextStyle(
// //               fontSize: 12.5,
// //               fontWeight: FontWeight.w700,
// //               color: Color(0xff333333),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }
// // }

// // // ============================================================
// // // EDIT PROFILE DIALOG
// // //
// // // OVERFLOW FIX:
// // // The old dialog added MediaQuery.viewInsets.bottom (keyboard height)
// // // to its own padding. Flutter's Dialog ALREADY shrinks itself for the
// // // keyboard, so the keyboard height was counted twice and the content
// // // overflowed ("BOTTOM OVERFLOWED BY ... PIXELS") when a text field was
// // // focused. The extra padding is removed and the form area is a
// // // scrollable Expanded, so it fits any screen / keyboard height.
// // // ============================================================

// // typedef _TutorSaveCallback = Future<bool> Function({
// //   required String fullName,
// //   required String phone,
// //   required String cnic,
// //   required String qualification,
// //   required String experience,
// //   required String radius,
// //   required String location,
// //   required String latitude,
// //   required String longitude,
// // });

// // class _EditTutorProfileDialog extends StatefulWidget {
// //   final Map<String, dynamic> profileData;
// //   final Color mainColor;
// //   final _TutorSaveCallback onSave;
// //   final void Function(String message) onError;

// //   const _EditTutorProfileDialog({
// //     required this.profileData,
// //     required this.mainColor,
// //     required this.onSave,
// //     required this.onError,
// //   });

// //   @override
// //   State<_EditTutorProfileDialog> createState() =>
// //       _EditTutorProfileDialogState();
// // }

// // class _EditTutorProfileDialogState extends State<_EditTutorProfileDialog> {
// //   final _formKey = GlobalKey<FormState>();

// //   late final TextEditingController _nameController;
// //   late final TextEditingController _phoneController;
// //   late final TextEditingController _cnicController;
// //   late final TextEditingController _qualificationController;
// //   late final TextEditingController _experienceController;
// //   late final TextEditingController _radiusController;
// //   late final TextEditingController _locationController;
// //   late final TextEditingController _latitudeController;
// //   late final TextEditingController _longitudeController;

// //   bool _saving = false;

// //   Color get _mainColor => widget.mainColor;

// //   @override
// //   void initState() {
// //     super.initState();

// //     final data = widget.profileData;

// //     _nameController =
// //         TextEditingController(text: data['full_name']?.toString() ?? '');
// //     _phoneController =
// //         TextEditingController(text: data['phone']?.toString() ?? '');
// //     _cnicController =
// //         TextEditingController(text: data['cnic']?.toString() ?? '');
// //     _qualificationController =
// //         TextEditingController(text: data['qualification']?.toString() ?? '');
// //     _experienceController =
// //         TextEditingController(text: data['experience']?.toString() ?? '');
// //     _radiusController =
// //         TextEditingController(text: data['radius']?.toString() ?? '');
// //     _locationController =
// //         TextEditingController(text: data['location']?.toString() ?? '');
// //     _latitudeController =
// //         TextEditingController(text: data['latitude']?.toString() ?? '');
// //     _longitudeController =
// //         TextEditingController(text: data['longitude']?.toString() ?? '');
// //   }

// //   @override
// //   void dispose() {
// //     _nameController.dispose();
// //     _phoneController.dispose();
// //     _cnicController.dispose();
// //     _qualificationController.dispose();
// //     _experienceController.dispose();
// //     _radiusController.dispose();
// //     _locationController.dispose();
// //     _latitudeController.dispose();
// //     _longitudeController.dispose();
// //     super.dispose();
// //   }

// //   Future<void> _submit() async {
// //     if (!_formKey.currentState!.validate()) return;

// //     final lat = _latitudeController.text.trim();
// //     final lng = _longitudeController.text.trim();

// //     // Latitude and longitude must be entered together, or both empty.
// //     if (lat.isEmpty != lng.isEmpty) {
// //       widget.onError(
// //         'Enter both latitude and longitude, or leave both empty.',
// //       );
// //       return;
// //     }

// //     FocusScope.of(context).unfocus();

// //     setState(() => _saving = true);

// //     final success = await widget.onSave(
// //       fullName: _nameController.text,
// //       phone: _phoneController.text,
// //       cnic: _cnicController.text,
// //       qualification: _qualificationController.text,
// //       experience: _experienceController.text,
// //       radius: _radiusController.text,
// //       location: _locationController.text,
// //       latitude: lat,
// //       longitude: lng,
// //     );

// //     if (!mounted) return;

// //     setState(() => _saving = false);

// //     if (success) {
// //       Navigator.of(context).pop(true);
// //     }
// //   }

// //   Future<void> _pickOnMap() async {
// //     final LatLng? picked = await Navigator.push<LatLng>(
// //       context,
// //       MaterialPageRoute(
// //         builder: (_) => const MapLocationScreen(),
// //       ),
// //     );

// //     if (picked != null && mounted) {
// //       setState(() {
// //         _latitudeController.text = picked.latitude.toStringAsFixed(6);
// //         _longitudeController.text = picked.longitude.toStringAsFixed(6);
// //       });
// //     }
// //   }

// //   Widget _sectionTitle(String title) {
// //     return Text(
// //       title,
// //       style: TextStyle(
// //         color: _mainColor,
// //         fontSize: 11,
// //         fontWeight: FontWeight.bold,
// //         letterSpacing: 1.2,
// //       ),
// //     );
// //   }

// //   Widget _field({
// //     required TextEditingController controller,
// //     required String label,
// //     required IconData icon,
// //     TextInputType keyboardType = TextInputType.text,
// //     bool requiredField = false,
// //     String? Function(String?)? validator,
// //   }) {
// //     return TextFormField(
// //       controller: controller,
// //       keyboardType: keyboardType,
// //       textCapitalization: TextCapitalization.words,
// //       style: const TextStyle(
// //         fontSize: 14,
// //         fontWeight: FontWeight.w500,
// //       ),
// //       decoration: InputDecoration(
// //         labelText: label,
// //         prefixIcon: Icon(
// //           icon,
// //           size: 19,
// //           color: _mainColor,
// //         ),
// //         border: OutlineInputBorder(
// //           borderRadius: BorderRadius.circular(12),
// //           borderSide: BorderSide(color: Colors.grey.shade300),
// //         ),
// //         enabledBorder: OutlineInputBorder(
// //           borderRadius: BorderRadius.circular(12),
// //           borderSide: BorderSide(color: Colors.grey.shade300),
// //         ),
// //         focusedBorder: OutlineInputBorder(
// //           borderRadius: BorderRadius.circular(12),
// //           borderSide: BorderSide(color: _mainColor, width: 1.6),
// //         ),
// //         contentPadding: const EdgeInsets.symmetric(
// //           horizontal: 14,
// //           vertical: 13,
// //         ),
// //         labelStyle: TextStyle(
// //           color: Colors.grey.shade600,
// //           fontSize: 13,
// //         ),
// //         suffixIcon: requiredField
// //             ? Icon(
// //                 Icons.star_rate_rounded,
// //                 size: 13,
// //                 color: Colors.red.shade400,
// //               )
// //             : null,
// //       ),
// //       validator: validator ??
// //           (requiredField
// //               ? (value) {
// //                   if (value == null || value.trim().isEmpty) {
// //                     return 'This field is required';
// //                   }
// //                   return null;
// //                 }
// //               : null),
// //     );
// //   }

// //   String? _intValidator(String? value) {
// //     final text = value?.trim() ?? '';

// //     if (text.isEmpty) return null;

// //     final int? parsed = int.tryParse(text);

// //     if (parsed == null) return 'Enter a whole number';

// //     if (parsed < 0) return 'Cannot be negative';

// //     return null;
// //   }

// //   @override
// //   Widget build(BuildContext context) {
// //     return PopScope(
// //       canPop: !_saving,
// //       child: Dialog(
// //         backgroundColor: Colors.white,
// //         insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
// //         shape: RoundedRectangleBorder(
// //           borderRadius: BorderRadius.circular(20),
// //         ),
// //         child: ConstrainedBox(
// //           constraints: BoxConstraints(
// //             maxWidth: 480,
// //             maxHeight: MediaQuery.sizeOf(context).height * 0.88,
// //           ),
// //           // NOTE: no keyboard padding here. Dialog already handles it.
// //           child: Padding(
// //             padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
// //             child: Form(
// //               key: _formKey,
// //               child: Column(
// //                 children: [
// //                   // ---- TITLE ----
// //                   Row(
// //                     children: [
// //                       Expanded(
// //                         child: Text(
// //                           'Edit Profile',
// //                           maxLines: 1,
// //                           overflow: TextOverflow.ellipsis,
// //                           style: TextStyle(
// //                             fontSize: 18,
// //                             fontWeight: FontWeight.bold,
// //                             color: _mainColor,
// //                           ),
// //                         ),
// //                       ),
// //                       IconButton(
// //                         onPressed:
// //                             _saving ? null : () => Navigator.of(context).pop(),
// //                         icon: const Icon(Icons.close_rounded),
// //                       ),
// //                     ],
// //                   ),

// //                   const SizedBox(height: 4),

// //                   // ---- SCROLLABLE FORM ----
// //                   Expanded(
// //                     child: SingleChildScrollView(
// //                       keyboardDismissBehavior:
// //                           ScrollViewKeyboardDismissBehavior.onDrag,
// //                       padding: const EdgeInsets.only(top: 6, bottom: 6),
// //                       child: Column(
// //                         crossAxisAlignment: CrossAxisAlignment.start,
// //                         children: [
// //                           _sectionTitle('PERSONAL INFORMATION'),
// //                           const SizedBox(height: 12),

// //                           _field(
// //                             controller: _nameController,
// //                             label: 'Full Name',
// //                             icon: Icons.person_outline,
// //                             requiredField: true,
// //                           ),
// //                           const SizedBox(height: 14),

// //                           _field(
// //                             controller: _phoneController,
// //                             label: 'Phone',
// //                             icon: Icons.phone_outlined,
// //                             requiredField: true,
// //                             keyboardType: TextInputType.phone,
// //                           ),
// //                           const SizedBox(height: 14),

// //                           _field(
// //                             controller: _cnicController,
// //                             label: 'CNIC / National ID',
// //                             icon: Icons.badge_outlined,
// //                             keyboardType: TextInputType.number,
// //                           ),

// //                           const SizedBox(height: 22),

// //                           _sectionTitle('PROFESSIONAL INFORMATION'),
// //                           const SizedBox(height: 12),

// //                           _field(
// //                             controller: _qualificationController,
// //                             label: 'Qualification',
// //                             icon: Icons.school_outlined,
// //                           ),
// //                           const SizedBox(height: 14),

// //                           Row(
// //                             crossAxisAlignment: CrossAxisAlignment.start,
// //                             children: [
// //                               Expanded(
// //                                 child: _field(
// //                                   controller: _experienceController,
// //                                   label: 'Experience (yrs)',
// //                                   icon: Icons.workspace_premium_outlined,
// //                                   keyboardType: TextInputType.number,
// //                                   validator: _intValidator,
// //                                 ),
// //                               ),
// //                               const SizedBox(width: 12),
// //                               Expanded(
// //                                 child: _field(
// //                                   controller: _radiusController,
// //                                   label: 'Radius (km)',
// //                                   icon: Icons.social_distance_outlined,
// //                                   keyboardType: TextInputType.number,
// //                                   validator: _intValidator,
// //                                 ),
// //                               ),
// //                             ],
// //                           ),

// //                           const SizedBox(height: 22),

// //                           _sectionTitle('LOCATION INFORMATION'),
// //                           const SizedBox(height: 12),

// //                           SizedBox(
// //                             width: double.infinity,
// //                             child: OutlinedButton.icon(
// //                               onPressed: _saving ? null : _pickOnMap,
// //                               icon:
// //                                   Icon(Icons.map_outlined, color: _mainColor),
// //                               label: Text(
// //                                 'Pick Location on Map',
// //                                 style: TextStyle(
// //                                   color: _mainColor,
// //                                   fontWeight: FontWeight.w600,
// //                                 ),
// //                               ),
// //                               style: OutlinedButton.styleFrom(
// //                                 padding: const EdgeInsets.symmetric(
// //                                   vertical: 12,
// //                                 ),
// //                                 side: BorderSide(
// //                                   color: _mainColor.withValues(alpha: 0.4),
// //                                 ),
// //                                 shape: RoundedRectangleBorder(
// //                                   borderRadius: BorderRadius.circular(12),
// //                                 ),
// //                               ),
// //                             ),
// //                           ),
// //                           const SizedBox(height: 12),

// //                           _field(
// //                             controller: _locationController,
// //                             label: 'Location (area / city)',
// //                             icon: Icons.location_on_outlined,
// //                           ),
// //                           const SizedBox(height: 14),

// //                           Row(
// //                             crossAxisAlignment: CrossAxisAlignment.start,
// //                             children: [
// //                               Expanded(
// //                                 child: _field(
// //                                   controller: _latitudeController,
// //                                   label: 'Latitude',
// //                                   icon: Icons.my_location_outlined,
// //                                   keyboardType:
// //                                       const TextInputType.numberWithOptions(
// //                                     decimal: true,
// //                                     signed: true,
// //                                   ),
// //                                 ),
// //                               ),
// //                               const SizedBox(width: 12),
// //                               Expanded(
// //                                 child: _field(
// //                                   controller: _longitudeController,
// //                                   label: 'Longitude',
// //                                   icon: Icons.explore_outlined,
// //                                   keyboardType:
// //                                       const TextInputType.numberWithOptions(
// //                                     decimal: true,
// //                                     signed: true,
// //                                   ),
// //                                 ),
// //                               ),
// //                             ],
// //                           ),

// //                           const SizedBox(height: 8),
// //                         ],
// //                       ),
// //                     ),
// //                   ),

// //                   const SizedBox(height: 12),

// //                   // ---- ACTIONS ----
// //                   Row(
// //                     children: [
// //                       Expanded(
// //                         child: OutlinedButton(
// //                           onPressed: _saving
// //                               ? null
// //                               : () => Navigator.of(context).pop(),
// //                           style: OutlinedButton.styleFrom(
// //                             padding: const EdgeInsets.symmetric(vertical: 13),
// //                             side: BorderSide(color: Colors.grey.shade300),
// //                             shape: RoundedRectangleBorder(
// //                               borderRadius: BorderRadius.circular(12),
// //                             ),
// //                           ),
// //                           child: const Text(
// //                             'Cancel',
// //                             style: TextStyle(
// //                               fontWeight: FontWeight.w600,
// //                               color: Color(0xff333333),
// //                             ),
// //                           ),
// //                         ),
// //                       ),
// //                       const SizedBox(width: 12),
// //                       Expanded(
// //                         child: ElevatedButton(
// //                           onPressed: _saving ? null : _submit,
// //                           style: ElevatedButton.styleFrom(
// //                             backgroundColor: _mainColor,
// //                             foregroundColor: Colors.white,
// //                             padding: const EdgeInsets.symmetric(vertical: 13),
// //                             shape: RoundedRectangleBorder(
// //                               borderRadius: BorderRadius.circular(12),
// //                             ),
// //                           ),
// //                           child: _saving
// //                               ? const SizedBox(
// //                                   width: 18,
// //                                   height: 18,
// //                                   child: CircularProgressIndicator(
// //                                     strokeWidth: 2,
// //                                     color: Colors.white,
// //                                   ),
// //                                 )
// //                               : const Text(
// //                                   'Save Changes',
// //                                   maxLines: 1,
// //                                   overflow: TextOverflow.ellipsis,
// //                                   style: TextStyle(
// //                                     fontWeight: FontWeight.w700,
// //                                   ),
// //                                 ),
// //                         ),
// //                       ),
// //                     ],
// //                   ),
// //                 ],
// //               ),
// //             ),
// //           ),
// //         ),
// //       ),
// //     );
// //   }
// // }

// // // =============================================================
// // // 2) TUTOR PROFILE (student-facing viewer)
// // //
// // // Complete tutor record opened by the "View Profile" button on the
// // // Compare Tutors screen.
// // //
// // // GET api/Student/tutor-profile/{tutorId}
// // // =============================================================

// // class TutorProfile extends StatefulWidget {
// //   final int tutorId;
// //   final int? courseId;
// //   final String? courseName;
// //   final String? initialTutorName;

// //   const TutorProfile({
// //     super.key,
// //     required this.tutorId,
// //     this.courseId,
// //     this.courseName,
// //     this.initialTutorName,
// //   });

// //   @override
// //   State<TutorProfile> createState() => _TutorProfileState();
// // }

// // class _TutorProfileState extends State<TutorProfile> {
// //   static const Color primaryColor = CompareColors.primary;
// //   static const Color darkPrimaryColor = CompareColors.darkPrimary;
// //   static const Color backgroundColor = CompareColors.background;

// //   Map<String, dynamic>? _profile;
// //   bool _isLoading = true;
// //   String _errorMessage = '';

// //   @override
// //   void initState() {
// //     super.initState();
// //     _loadProfile();
// //   }

// //   // ============================================================
// //   // BACK
// //   // ============================================================

// //   void _goBack() {
// //     Navigator.of(context).maybePop();
// //   }

// //   // ============================================================
// //   // DATA
// //   // ============================================================

// //   Future<void> _loadProfile() async {
// //     setState(() {
// //       _isLoading = true;
// //       _errorMessage = '';
// //     });

// //     try {
// //       final String endpoint =
// //           '/api/Student/tutor-profile/${widget.tutorId}'
// //           '${widget.courseId != null ? '?courseId=${widget.courseId}' : ''}';

// //       final response = await ApiClient.get(endpoint);
// //       final dynamic data = await ApiClient.decodeJson(response);

// //       if (!mounted) return;

// //       if (response.statusCode >= 200 &&
// //           response.statusCode < 300 &&
// //           data is Map) {
// //         setState(() {
// //           _profile = Map<String, dynamic>.from(data);
// //           _isLoading = false;
// //         });
// //         return;
// //       }

// //       setState(() {
// //         _isLoading = false;
// //         _profile = null;
// //         _errorMessage = _extractErrorMessage(
// //           data,
// //           'Unable to load this tutor profile.',
// //         );
// //       });
// //     } catch (error) {
// //       if (!mounted) return;

// //       setState(() {
// //         _isLoading = false;
// //         _profile = null;
// //         _errorMessage = error
// //             .toString()
// //             .replaceFirst('Exception: ', '')
// //             .replaceFirst('Exception', 'Unable to load this tutor profile.');
// //       });
// //     }
// //   }

// //   String _extractErrorMessage(dynamic data, String fallback) {
// //     if (data is Map) {
// //       final dynamic message = data['message'] ?? data['error'];

// //       if (message != null && message.toString().trim().isNotEmpty) {
// //         return message.toString();
// //       }
// //     }

// //     return fallback;
// //   }

// //   // ============================================================
// //   // SMALL HELPERS
// //   // ============================================================

// //   String _text(dynamic value, [String fallback = 'Not provided']) {
// //     if (value == null) return fallback;

// //     final String text = value.toString().trim();

// //     if (text.isEmpty || text.toLowerCase() == 'null') return fallback;

// //     return text;
// //   }

// //   double _toDouble(dynamic value) {
// //     if (value is num) return value.toDouble();

// //     return double.tryParse(value?.toString().trim() ?? '') ?? 0;
// //   }

// //   int _toInt(dynamic value) {
// //     if (value is num) return value.toInt();

// //     return int.tryParse(value?.toString().trim() ?? '') ?? 0;
// //   }

// //   String _formatFee(dynamic value) {
// //     if (value == null) return 'Not provided';

// //     final double? amount = double.tryParse(value.toString());

// //     if (amount == null) return 'Not provided';

// //     final String formatted = amount == amount.roundToDouble()
// //         ? amount.toStringAsFixed(0)
// //         : amount.toStringAsFixed(2);

// //     return 'Rs. $formatted / hour';
// //   }

// //   String _formatDate(dynamic value) {
// //     if (value == null) return '';

// //     final DateTime? date = DateTime.tryParse(value.toString());

// //     if (date == null) return value.toString();

// //     final String day = date.day.toString().padLeft(2, '0');
// //     final String month = date.month.toString().padLeft(2, '0');

// //     return '$day/$month/${date.year}';
// //   }

// //   // ============================================================
// //   // BUILD
// //   // ============================================================

// //   @override
// //   Widget build(BuildContext context) {
// //     final String name = _text(
// //       _profile?['tutor_name'],
// //       widget.initialTutorName ?? 'Tutor',
// //     );

// //     return Scaffold(
// //       backgroundColor: backgroundColor,
// //       appBar: AppBar(
// //         elevation: 0,
// //         backgroundColor: Colors.white,
// //         surfaceTintColor: Colors.white,
// //         foregroundColor: CompareColors.text,
// //         centerTitle: true,
// //         // BACK ARROW: returns to the previous screen.
// //         leading: IconButton(
// //           tooltip: 'Back',
// //           icon: const Icon(Icons.arrow_back_rounded),
// //           onPressed: _goBack,
// //         ),
// //         // OVERFLOW FIX: Column is now mainAxisSize.min and both texts
// //         // are single-line with ellipsis, so a large font size or a long
// //         // tutor name can never push the title past the AppBar height.
// //         title: Column(
// //           mainAxisSize: MainAxisSize.min,
// //           children: [
// //             const Text(
// //               'TUTOR PROFILE',
// //               maxLines: 1,
// //               style: TextStyle(
// //                 color: primaryColor,
// //                 fontSize: 10,
// //                 fontWeight: FontWeight.bold,
// //                 letterSpacing: 1.5,
// //               ),
// //             ),
// //             const SizedBox(height: 2),
// //             Text(
// //               name,
// //               maxLines: 1,
// //               overflow: TextOverflow.ellipsis,
// //               style: const TextStyle(
// //                 fontSize: 15,
// //                 fontWeight: FontWeight.bold,
// //                 color: CompareColors.text,
// //               ),
// //             ),
// //           ],
// //         ),
// //         actions: [
// //           // FAVOURITE TUTORS: save / remove this tutor from the
// //           // student's favourite list (heart icon).
// //           FavouriteHeartButton(
// //             tutorId: widget.tutorId,
// //             tutorName: name,
// //             iconSize: 22,
// //           ),
// //           const SizedBox(width: 4),
// //         ],
// //       ),
// //       body: _buildBody(name),
// //     );
// //   }

// //   Widget _buildBody(String name) {
// //     if (_isLoading) {
// //       return const Center(
// //         child: CircularProgressIndicator(color: primaryColor),
// //       );
// //     }

// //     if (_errorMessage.isNotEmpty || _profile == null) {
// //       return Center(
// //         child: SingleChildScrollView(
// //           padding: const EdgeInsets.all(24),
// //           child: Column(
// //             mainAxisSize: MainAxisSize.min,
// //             children: [
// //               Icon(
// //                 Icons.person_off_outlined,
// //                 size: 46,
// //                 color: Colors.grey.shade400,
// //               ),
// //               const SizedBox(height: 14),
// //               Text(
// //                 _errorMessage.isEmpty
// //                     ? 'Unable to load this tutor profile.'
// //                     : _errorMessage,
// //                 textAlign: TextAlign.center,
// //                 style: const TextStyle(
// //                   fontSize: 13,
// //                   height: 1.5,
// //                   color: Colors.black54,
// //                 ),
// //               ),
// //               const SizedBox(height: 16),
// //               ElevatedButton.icon(
// //                 onPressed: _loadProfile,
// //                 icon: const Icon(Icons.refresh, size: 18),
// //                 label: const Text('Try again'),
// //                 style: ElevatedButton.styleFrom(
// //                   backgroundColor: primaryColor,
// //                   foregroundColor: Colors.white,
// //                   elevation: 0,
// //                   shape: RoundedRectangleBorder(
// //                     borderRadius: BorderRadius.circular(11),
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           ),
// //         ),
// //       );
// //     }

// //     final Map<String, dynamic> profile = _profile!;
// //     final List<dynamic> courses =
// //         profile['courses'] is List ? profile['courses'] as List : <dynamic>[];
// //     final List<dynamic> previousTeachers = profile['previous_teachers'] is List
// //         ? profile['previous_teachers'] as List
// //         : <dynamic>[];
// //     final List<dynamic> languages = profile['programming_languages'] is List
// //         ? profile['programming_languages'] as List
// //         : <dynamic>[];
// //     final List<dynamic> reviews =
// //         profile['reviews'] is List ? profile['reviews'] as List : <dynamic>[];

// //     return RefreshIndicator(
// //       color: primaryColor,
// //       onRefresh: _loadProfile,
// //       child: ListView(
// //         physics: const AlwaysScrollableScrollPhysics(),
// //         padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
// //         children: [
// //           _buildHeaderCard(profile, name),
// //           const SizedBox(height: 14),
// //           _buildFactsCard(profile),
// //           if (courses.isNotEmpty) ...[
// //             const SizedBox(height: 14),
// //             _buildCoursesCard(courses),
// //           ],
// //           if (previousTeachers.isNotEmpty) ...[
// //             const SizedBox(height: 14),
// //             _buildPreviousTeachersCard(previousTeachers),
// //           ],
// //           if (languages.isNotEmpty) ...[
// //             const SizedBox(height: 14),
// //             _buildLanguagesCard(languages),
// //           ],
// //           if (reviews.isNotEmpty) ...[
// //             const SizedBox(height: 14),
// //             _buildReviewsCard(reviews),
// //           ],
// //         ],
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // CARDS
// //   // ============================================================

// //   Widget _card({required Widget child}) {
// //     return Container(
// //       width: double.infinity,
// //       padding: const EdgeInsets.all(15),
// //       decoration: BoxDecoration(
// //         color: Colors.white,
// //         borderRadius: BorderRadius.circular(16),
// //         border: Border.all(color: const Color(0xFFE3E8EA)),
// //         boxShadow: [
// //           BoxShadow(
// //             color: Colors.black.withOpacity(0.03),
// //             blurRadius: 10,
// //             offset: const Offset(0, 3),
// //           ),
// //         ],
// //       ),
// //       child: child,
// //     );
// //   }

// //   Widget _sectionTitle(IconData icon, String title) {
// //     return Row(
// //       children: [
// //         Icon(icon, size: 17, color: primaryColor),
// //         const SizedBox(width: 8),
// //         Expanded(
// //           child: Text(
// //             title,
// //             maxLines: 1,
// //             overflow: TextOverflow.ellipsis,
// //             style: const TextStyle(
// //               fontSize: 13,
// //               fontWeight: FontWeight.bold,
// //               color: CompareColors.text,
// //             ),
// //           ),
// //         ),
// //       ],
// //     );
// //   }

// //   Widget _buildHeaderCard(Map<String, dynamic> profile, String name) {
// //     final String initials = name
// //         .trim()
// //         .split(RegExp(r'\s+'))
// //         .where((String word) => word.isNotEmpty)
// //         .map((String word) => word[0])
// //         .take(2)
// //         .join()
// //         .toUpperCase();

// //     final double rating = _toDouble(profile['average_rating']);
// //     final int reviews = _toInt(profile['total_reviews']);
// //     final String? picture = profile['profile_picture_url']?.toString();

// //     return _card(
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           Row(
// //             children: [
// //               if (picture != null && picture.isNotEmpty)
// //                 ClipOval(
// //                   child: Image.network(
// //                     picture,
// //                     width: 62,
// //                     height: 62,
// //                     fit: BoxFit.cover,
// //                     errorBuilder: (_, __, ___) =>
// //                         _avatarBox(initials.isEmpty ? 'T' : initials),
// //                   ),
// //                 )
// //               else
// //                 _avatarBox(initials.isEmpty ? 'T' : initials),
// //               const SizedBox(width: 13),
// //               Expanded(
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Text(
// //                       name,
// //                       style: const TextStyle(
// //                         fontSize: 16,
// //                         fontWeight: FontWeight.bold,
// //                         color: CompareColors.text,
// //                       ),
// //                     ),
// //                     const SizedBox(height: 5),
// //                     Row(
// //                       children: [
// //                         const Icon(
// //                           Icons.star_rounded,
// //                           size: 16,
// //                           color: Colors.amber,
// //                         ),
// //                         const SizedBox(width: 4),
// //                         Expanded(
// //                           child: Text(
// //                             reviews == 0
// //                                 ? 'No reviews yet'
// //                                 : '${rating.toStringAsFixed(1)} ($reviews reviews)',
// //                             maxLines: 1,
// //                             overflow: TextOverflow.ellipsis,
// //                             style: const TextStyle(
// //                               fontSize: 11.5,
// //                               fontWeight: FontWeight.w600,
// //                               color: Colors.black54,
// //                             ),
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //                     const SizedBox(height: 7),
// //                     Wrap(
// //                       spacing: 6,
// //                       runSpacing: 6,
// //                       children: [
// //                         _pill(
// //                           _text(profile['teaching_mode'], 'Mode not set'),
// //                           primaryColor,
// //                         ),
// //                         if (_text(profile['tutor_status'], '').isNotEmpty)
// //                           _pill(
// //                             _text(profile['tutor_status']),
// //                             Colors.blueGrey,
// //                           ),
// //                       ],
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //             ],
// //           ),
// //           if (widget.courseName != null) ...[
// //             const SizedBox(height: 13),
// //             Container(
// //               width: double.infinity,
// //               padding: const EdgeInsets.all(10),
// //               decoration: BoxDecoration(
// //                 color: CompareColors.highlight,
// //                 borderRadius: BorderRadius.circular(10),
// //                 border: Border.all(color: const Color(0xFFC9E7E0)),
// //               ),
// //               child: Row(
// //                 children: [
// //                   const Icon(
// //                     Icons.menu_book_outlined,
// //                     size: 15,
// //                     color: darkPrimaryColor,
// //                   ),
// //                   const SizedBox(width: 7),
// //                   Expanded(
// //                     child: Text(
// //                       'Comparing for ${widget.courseName}',
// //                       style: const TextStyle(
// //                         fontSize: 11.5,
// //                         fontWeight: FontWeight.w600,
// //                         color: darkPrimaryColor,
// //                       ),
// //                     ),
// //                   ),
// //                 ],
// //               ),
// //             ),
// //           ],
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _avatarBox(String initials) {
// //     return Container(
// //       height: 62,
// //       width: 62,
// //       decoration: BoxDecoration(
// //         color: const Color(0xFFE8F5F2),
// //         borderRadius: BorderRadius.circular(16),
// //         border: Border.all(color: const Color(0xFFC9E7E0)),
// //       ),
// //       child: Center(
// //         child: Text(
// //           initials,
// //           style: const TextStyle(
// //             fontSize: 20,
// //             fontWeight: FontWeight.bold,
// //             color: primaryColor,
// //           ),
// //         ),
// //       ),
// //     );
// //   }

// //   Widget _pill(String text, Color color) {
// //     return Container(
// //       padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
// //       decoration: BoxDecoration(
// //         color: color.withOpacity(0.10),
// //         borderRadius: BorderRadius.circular(20),
// //         border: Border.all(color: color.withOpacity(0.35)),
// //       ),
// //       child: Text(
// //         text,
// //         style: TextStyle(
// //           fontSize: 10,
// //           fontWeight: FontWeight.bold,
// //           color: color,
// //         ),
// //       ),
// //     );
// //   }

// //   Widget _buildFactsCard(Map<String, dynamic> profile) {
// //     final int? selectedCourseId = widget.courseId;
// //     final List<dynamic> courses =
// //         profile['courses'] is List ? profile['courses'] as List : <dynamic>[];

// //     dynamic selectedCourse;
// //     if (selectedCourseId != null) {
// //       for (final dynamic course in courses) {
// //         if (course is Map && _toInt(course['course_id']) == selectedCourseId) {
// //           selectedCourse = course;
// //           break;
// //         }
// //       }
// //     }

// //     return _card(
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           _sectionTitle(Icons.badge_outlined, 'Tutor details'),
// //           const SizedBox(height: 12),
// //           _factRow(
// //             Icons.school_outlined,
// //             'Qualification',
// //             _text(profile['qualification']),
// //           ),
// //           _factRow(
// //             Icons.workspace_premium_outlined,
// //             'Experience',
// //             profile['experience'] == null
// //                 ? 'Not provided'
// //                 : '${_toInt(profile['experience'])} year(s)',
// //           ),
// //           _factRow(
// //             Icons.payments_outlined,
// //             selectedCourse != null
// //                 ? 'Hourly fee (${_text(selectedCourse['course_title'], 'this course')})'
// //                 : 'Hourly fee',
// //             _formatFee(selectedCourse?['hourly_rate']),
// //             valueColor: primaryColor,
// //           ),
// //           _factRow(
// //             Icons.star_border_rounded,
// //             selectedCourseId != null
// //                 ? 'Rating for this course'
// //                 : 'Average rating',
// //             selectedCourseId != null
// //                 ? (_toInt(profile['selected_course_total_reviews']) == 0
// //                     ? 'No reviews yet'
// //                     : '${_toDouble(profile['selected_course_rating']).toStringAsFixed(1)} '
// //                         '(${_toInt(profile['selected_course_total_reviews'])} reviews)')
// //                 : (_toInt(profile['total_reviews']) == 0
// //                     ? 'No reviews yet'
// //                     : '${_toDouble(profile['average_rating']).toStringAsFixed(1)} '
// //                         '(${_toInt(profile['total_reviews'])} reviews)'),
// //           ),
// //           _factRow(
// //             Icons.location_on_outlined,
// //             'Location',
// //             _text(profile['location'], 'Location unavailable'),
// //           ),
// //           _factRow(
// //             Icons.groups_outlined,
// //             'Teaching mode',
// //             _text(profile['teaching_mode']),
// //           ),
// //           if ((profile['teaching_mode'] ?? '').toString().toLowerCase() == 'visiting')
// //             _factRow(
// //               Icons.directions_walk_outlined,
// //               'Outside-radius requests',
// //               profile['accepts_outside_radius'] == true ? 'Accepted by request' : 'Not accepted',
// //               valueColor: profile['accepts_outside_radius'] == true ? primaryColor : Colors.black54,
// //             ),
// //           if (selectedCourse != null) ...[
// //             _factRow(
// //               Icons.account_balance_outlined,
// //               'Institute (this course)',
// //               _text(selectedCourse['institute']),
// //             ),
// //             _factRow(
// //               Icons.grade_outlined,
// //               'Grade (this course)',
// //               _text(selectedCourse['grade']),
// //             ),
// //           ],
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _factRow(
// //     IconData icon,
// //     String label,
// //     String value, {
// //     Color? valueColor,
// //   }) {
// //     return Padding(
// //       padding: const EdgeInsets.only(bottom: 9),
// //       child: Row(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           Icon(icon, size: 15, color: const Color(0xFF90A4AE)),
// //           const SizedBox(width: 9),
// //           Expanded(
// //             flex: 4,
// //             child: Text(
// //               label,
// //               style: const TextStyle(
// //                 fontSize: 11.5,
// //                 color: Color(0xFF78909C),
// //                 fontWeight: FontWeight.w600,
// //               ),
// //             ),
// //           ),
// //           Expanded(
// //             flex: 6,
// //             child: Text(
// //               value,
// //               style: TextStyle(
// //                 fontSize: 11.5,
// //                 fontWeight: FontWeight.w700,
// //                 color: valueColor ?? CompareColors.text,
// //               ),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _buildCoursesCard(List<dynamic> courses) {
// //     return _card(
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           _sectionTitle(Icons.menu_book_outlined, 'Courses & hourly fees'),
// //           const SizedBox(height: 10),
// //           for (final dynamic item in courses)
// //             if (item is Map)
// //               Container(
// //                 margin: const EdgeInsets.only(bottom: 8),
// //                 padding: const EdgeInsets.all(10),
// //                 decoration: BoxDecoration(
// //                   color: const Color(0xFFF7FAFA),
// //                   borderRadius: BorderRadius.circular(10),
// //                   border: Border.all(color: const Color(0xFFE8EEEE)),
// //                 ),
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Row(
// //                       children: [
// //                         Expanded(
// //                           child: Text(
// //                             _text(item['course_title'], 'Course'),
// //                             style: const TextStyle(
// //                               fontSize: 12.5,
// //                               fontWeight: FontWeight.bold,
// //                               color: CompareColors.text,
// //                             ),
// //                           ),
// //                         ),
// //                         const SizedBox(width: 8),
// //                         Text(
// //                           _formatFee(item['hourly_rate']),
// //                           style: const TextStyle(
// //                             fontSize: 12,
// //                             fontWeight: FontWeight.bold,
// //                             color: primaryColor,
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //                     const SizedBox(height: 5),
// //                     Text(
// //                       'Grade: ${_text(item['grade'])}  •  '
// //                       'Institute: ${_text(item['institute'])}',
// //                       style: const TextStyle(
// //                         fontSize: 10.5,
// //                         color: Colors.black54,
// //                         height: 1.35,
// //                       ),
// //                     ),
// //                     if (item['lab_completed'] == true)
// //                       const Padding(
// //                         padding: EdgeInsets.only(top: 3),
// //                         child: Text(
// //                           'Lab completed',
// //                           style: TextStyle(
// //                             fontSize: 10.5,
// //                             fontWeight: FontWeight.w600,
// //                             color: Colors.green,
// //                           ),
// //                         ),
// //                       ),
// //                   ],
// //                 ),
// //               ),
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _buildPreviousTeachersCard(List<dynamic> teachers) {
// //     return _card(
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           _sectionTitle(
// //               Icons.person_search_outlined, 'Previously studied under'),
// //           const SizedBox(height: 10),
// //           for (final dynamic item in teachers)
// //             if (item is Map)
// //               Container(
// //                 width: double.infinity,
// //                 margin: const EdgeInsets.only(bottom: 7),
// //                 padding: const EdgeInsets.all(10),
// //                 decoration: BoxDecoration(
// //                   color: const Color(0xFFF7FAFA),
// //                   borderRadius: BorderRadius.circular(10),
// //                 ),
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Text(
// //                       _text(item['teacher_name'], 'Teacher'),
// //                       style: const TextStyle(
// //                         fontSize: 12,
// //                         fontWeight: FontWeight.bold,
// //                       ),
// //                     ),
// //                     const SizedBox(height: 3),
// //                     Text(
// //                       'Institute: ${_text(item['institute'])}'
// //                       '${item['study_year'] == null ? '' : '  •  Year: ${_toInt(item['study_year'])}'}',
// //                       style: const TextStyle(
// //                         fontSize: 10.5,
// //                         color: Colors.black54,
// //                       ),
// //                     ),
// //                     if (_text(item['description'], '').isNotEmpty)
// //                       Padding(
// //                         padding: const EdgeInsets.only(top: 3),
// //                         child: Text(
// //                           _text(item['description']),
// //                           style: const TextStyle(
// //                             fontSize: 10.5,
// //                             color: Colors.black54,
// //                             height: 1.35,
// //                           ),
// //                         ),
// //                       ),
// //                   ],
// //                 ),
// //               ),
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _buildLanguagesCard(List<dynamic> languages) {
// //     final Set<String> names = <String>{};

// //     for (final dynamic item in languages) {
// //       if (item is Map) {
// //         final String name = _text(item['language_name'], '');

// //         if (name.isNotEmpty) names.add(name);
// //       }
// //     }

// //     if (names.isEmpty) return const SizedBox.shrink();

// //     return _card(
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           _sectionTitle(Icons.code, 'Programming languages'),
// //           const SizedBox(height: 10),
// //           Wrap(
// //             spacing: 7,
// //             runSpacing: 7,
// //             children: [
// //               for (final String name in names)
// //                 Container(
// //                   padding: const EdgeInsets.symmetric(
// //                     horizontal: 11,
// //                     vertical: 6,
// //                   ),
// //                   decoration: BoxDecoration(
// //                     color: Colors.deepPurple.shade50,
// //                     borderRadius: BorderRadius.circular(20),
// //                   ),
// //                   child: Text(
// //                     name,
// //                     style: TextStyle(
// //                       fontSize: 11,
// //                       fontWeight: FontWeight.w600,
// //                       color: Colors.deepPurple.shade700,
// //                     ),
// //                   ),
// //                 ),
// //             ],
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   Widget _buildReviewsCard(List<dynamic> reviews) {
// //     return _card(
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           _sectionTitle(Icons.rate_review_outlined, 'Student reviews'),
// //           const SizedBox(height: 10),
// //           for (final dynamic item in reviews)
// //             if (item is Map)
// //               Container(
// //                 width: double.infinity,
// //                 margin: const EdgeInsets.only(bottom: 8),
// //                 padding: const EdgeInsets.all(10),
// //                 decoration: BoxDecoration(
// //                   color: const Color(0xFFF7FAFA),
// //                   borderRadius: BorderRadius.circular(10),
// //                 ),
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Row(
// //                       children: [
// //                         Row(
// //                           children: [
// //                             for (int i = 1; i <= 5; i++)
// //                               Icon(
// //                                 i <= _toInt(item['rating'])
// //                                     ? Icons.star_rounded
// //                                     : Icons.star_border_rounded,
// //                                 size: 13,
// //                                 color: Colors.amber,
// //                               ),
// //                           ],
// //                         ),
// //                         const Spacer(),
// //                         Text(
// //                           _formatDate(item['feedback_date']),
// //                           style: const TextStyle(
// //                             fontSize: 9.5,
// //                             color: Color(0xFF90A4AE),
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //                     const SizedBox(height: 4),
// //                     Text(
// //                       _text(item['comment'], ''),
// //                       style: const TextStyle(
// //                         fontSize: 11.5,
// //                         height: 1.4,
// //                         color: Colors.black87,
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //         ],
// //       ),
// //     );
// //   }
// // }































// // // import 'package:flutter/material.dart';
// // // import 'package:house_of_tutor/CompareWidgets.dart';
// // // import 'package:house_of_tutor/FavouriteTutorWidgets.dart';
// // // import 'package:house_of_tutor/MapLocationScreen.dart';
// // // import 'package:house_of_tutor/TutorDashboard.dart';
// // // import 'package:house_of_tutor/services/api_client.dart';
// // // import 'package:latlong2/latlong.dart';

// // // // =============================================================
// // // // THIS FILE CONTAINS TWO SCREENS
// // // //
// // // // 1) TutorMyProfile  -> the LOGGED-IN TUTOR's own profile
// // // //                       (view + edit). Used from the Tutor drawer.
// // // //                       GET /api/Tutor/my-profile
// // // //                       PUT /api/Tutor/edit-profile
// // // //
// // // // 2) TutorProfile    -> a tutor's profile as seen by a STUDENT
// // // //                       (opened from Compare Tutors / favourites).
// // // //                       GET /api/Student/tutor-profile/{tutorId}
// // // //
// // // // TutorMyProfile.dart is no longer needed: delete that file and
// // // // import this file (TutorProfile.dart) instead.
// // // // =============================================================

// // // // =============================================================
// // // // 1) TUTOR MY PROFILE (own profile)
// // // // =============================================================

// // // class TutorMyProfile extends StatefulWidget {
// // //   const TutorMyProfile({super.key});

// // //   @override
// // //   State<TutorMyProfile> createState() => _TutorMyProfileState();
// // // }

// // // class _TutorMyProfileState extends State<TutorMyProfile> {
// // //   // ============================================================
// // //   // THEME
// // //   // ============================================================

// // //   final Color mainColor = const Color(0xff1E8E7E);
// // //   final Color backgroundColor = const Color(0xffF4F6F8);

// // //   // ============================================================
// // //   // STATE
// // //   // ============================================================

// // //   bool isLoading = true;
// // //   bool isSaving = false;

// // //   Map<String, dynamic> profileData = <String, dynamic>{};

// // //   String errorMessage = '';

// // //   // ============================================================
// // //   // INIT
// // //   // ============================================================

// // //   @override
// // //   void initState() {
// // //     super.initState();
// // //     fetchTutorProfile();
// // //   }

// // //   // ============================================================
// // //   // BACK
// // //   //
// // //   // Goes to the previous screen. If there is no previous screen
// // //   // (screen was opened with pushReplacement) go to the dashboard
// // //   // so the user is never stuck on a black screen.
// // //   // ============================================================

// // //   void _goBack() {
// // //     final navigator = Navigator.of(context);

// // //     if (navigator.canPop()) {
// // //       navigator.pop();
// // //       return;
// // //     }

// // //     navigator.pushReplacement(
// // //       MaterialPageRoute(builder: (_) => const TutorDashboard()),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // GET TUTOR PROFILE API
// // //   // GET /api/Tutor/my-profile
// // //   // ============================================================

// // //   Future<void> fetchTutorProfile({bool showLoader = true}) async {
// // //     if (showLoader && mounted) {
// // //       setState(() {
// // //         isLoading = true;
// // //         errorMessage = '';
// // //       });
// // //     }

// // //     try {
// // //       final response = await ApiClient.get(
// // //         '/api/Tutor/my-profile',
// // //       );

// // //       final data = await ApiClient.decodeJson(response);

// // //       if (!mounted) return;

// // //       if (response.statusCode == 200) {
// // //         if (data is Map) {
// // //           final dynamic profile = data['data'] is Map ? data['data'] : data;

// // //           setState(() {
// // //             profileData = Map<String, dynamic>.from(profile as Map);
// // //             isLoading = false;
// // //             errorMessage = '';
// // //           });
// // //         } else {
// // //           setState(() {
// // //             isLoading = false;
// // //             errorMessage = 'Invalid profile response from server.';
// // //           });
// // //         }
// // //       } else {
// // //         setState(() {
// // //           isLoading = false;
// // //           errorMessage = data is Map
// // //               ? (data['message'] ?? 'Failed to load profile').toString()
// // //               : 'Failed to load profile';
// // //         });
// // //       }
// // //     } catch (e) {
// // //       if (!mounted) return;

// // //       setState(() {
// // //         isLoading = false;
// // //         errorMessage = 'Unable to connect to server. Please try again.';
// // //       });
// // //     }
// // //   }

// // //   // ============================================================
// // //   // PUT EDIT PROFILE API
// // //   // PUT /api/Tutor/edit-profile
// // //   // ============================================================

// // //   Future<bool> updateTutorProfile({
// // //     required String fullName,
// // //     required String phone,
// // //     required String cnic,
// // //     required String qualification,
// // //     required String experience,
// // //     required String radius,
// // //     required String location,
// // //     required String latitude,
// // //     required String longitude,
// // //   }) async {
// // //     if (!mounted || isSaving) return false;

// // //     setState(() {
// // //       isSaving = true;
// // //     });

// // //     try {
// // //       final String latText = latitude.trim();
// // //       final String lngText = longitude.trim();

// // //       final double? lat = latText.isEmpty ? null : double.tryParse(latText);
// // //       final double? lng = lngText.isEmpty ? null : double.tryParse(lngText);

// // //       if (latText.isNotEmpty && lat == null) {
// // //         showMessage('Please enter a valid latitude.', isError: true);
// // //         return false;
// // //       }

// // //       if (lngText.isNotEmpty && lng == null) {
// // //         showMessage('Please enter a valid longitude.', isError: true);
// // //         return false;
// // //       }

// // //       // Latitude and longitude must be entered together, or both empty.
// // //       if ((lat == null) != (lng == null)) {
// // //         showMessage(
// // //           'Enter both latitude and longitude, or leave both empty.',
// // //           isError: true,
// // //         );
// // //         return false;
// // //       }

// // //       final String experienceText = experience.trim();
// // //       final int? experienceYears =
// // //           experienceText.isEmpty ? null : int.tryParse(experienceText);

// // //       if (experienceText.isNotEmpty && experienceYears == null) {
// // //         showMessage(
// // //           'Experience must be a whole number of years.',
// // //           isError: true,
// // //         );
// // //         return false;
// // //       }

// // //       final String radiusText = radius.trim();
// // //       final int? radiusKm =
// // //           radiusText.isEmpty ? null : int.tryParse(radiusText);

// // //       if (radiusText.isNotEmpty && radiusKm == null) {
// // //         showMessage('Travel radius must be a whole number.', isError: true);
// // //         return false;
// // //       }

// // //       final Map<String, dynamic> requestBody = {
// // //         'fullName': fullName.trim(),
// // //         'phone': phone.trim(),
// // //         'cnic': cnic.trim().isEmpty ? null : cnic.trim(),
// // //         'qualification':
// // //             qualification.trim().isEmpty ? null : qualification.trim(),
// // //         'experience': experienceYears,
// // //         'radius': radiusKm,
// // //         'location': location.trim().isEmpty ? null : location.trim(),
// // //         'latitude': lat,
// // //         'longitude': lng,
// // //       };

// // //       debugPrint('Updating tutor profile...');
// // //       final response = await ApiClient.put(
// // //         '/api/Tutor/edit-profile',
// // //         requestBody,
// // //       );

// // //       debugPrint('TUTOR PROFILE UPDATE STATUS: ${response.statusCode}');
// // //       debugPrint('TUTOR PROFILE UPDATE BODY: ${response.body}');

// // //       final decoded = await ApiClient.decodeJson(response);

// // //       if (!mounted) return false;

// // //       if (response.statusCode == 200) {
// // //         Map<String, dynamic> serverValues = <String, dynamic>{};

// // //         if (decoded is Map) {
// // //           final dynamic responseData =
// // //               decoded['data'] is Map ? decoded['data'] : decoded;

// // //           if (responseData is Map) {
// // //             serverValues = Map<String, dynamic>.from(responseData);
// // //             serverValues.remove('message');
// // //           }
// // //         }

// // //         setState(() {
// // //           // Merge instead of replacing the complete profile.
// // //           profileData = {
// // //             ...profileData,
// // //             ...serverValues,
// // //           };
// // //         });

// // //         return true;
// // //       }

// // //       final String message = decoded is Map
// // //           ? (decoded['message'] ??
// // //                   decoded['title'] ??
// // //                   'Failed to update profile')
// // //               .toString()
// // //           : 'Failed to update profile (HTTP ${response.statusCode}).';

// // //       showMessage(message, isError: true);
// // //       return false;
// // //     } catch (e, stackTrace) {
// // //       debugPrint('TUTOR PROFILE UPDATE ERROR: $e');
// // //       debugPrintStack(stackTrace: stackTrace);

// // //       showMessage(
// // //         'Unable to update profile. Please try again.',
// // //         isError: true,
// // //       );
// // //       return false;
// // //     } finally {
// // //       if (mounted) {
// // //         setState(() {
// // //           isSaving = false;
// // //         });
// // //       }
// // //     }
// // //   }

// // //   // ============================================================
// // //   // SNACKBAR
// // //   // ============================================================

// // //   void showMessage(String message, {bool isError = false}) {
// // //     if (!mounted) return;

// // //     ScaffoldMessenger.of(context).hideCurrentSnackBar();

// // //     ScaffoldMessenger.of(context).showSnackBar(
// // //       SnackBar(
// // //         content: Text(message),
// // //         backgroundColor: isError ? Colors.red.shade700 : mainColor,
// // //         behavior: SnackBarBehavior.floating,
// // //         margin: const EdgeInsets.all(16),
// // //         shape: RoundedRectangleBorder(
// // //           borderRadius: BorderRadius.circular(12),
// // //         ),
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // HELPERS
// // //   // ============================================================

// // //   String get initials {
// // //     final name = (profileData['full_name'] ?? '').toString().trim();

// // //     if (name.isEmpty) return 'T';

// // //     final parts = name.split(' ').where((e) => e.isNotEmpty).toList();

// // //     return parts.take(2).map((e) => e[0]).join().toUpperCase();
// // //   }

// // //   String getValue(String key) {
// // //     final value = profileData[key];

// // //     if (value == null || value.toString().trim().isEmpty) {
// // //       return 'Not provided';
// // //     }

// // //     return value.toString();
// // //   }

// // //   // ============================================================
// // //   // OPEN EDIT PROFILE DIALOG
// // //   // ============================================================

// // //   Future<void> openEditProfile() async {
// // //     final bool? updated = await showDialog<bool>(
// // //       context: context,
// // //       barrierDismissible: false,
// // //       builder: (dialogContext) {
// // //         return _EditTutorProfileDialog(
// // //           profileData: profileData,
// // //           mainColor: mainColor,
// // //           onSave: updateTutorProfile,
// // //           onError: (message) => showMessage(message, isError: true),
// // //         );
// // //       },
// // //     );

// // //     if (updated == true && mounted) {
// // //       showMessage('Profile updated successfully!');
// // //     }
// // //   }

// // //   // ============================================================
// // //   // UI BUILDING BLOCKS
// // //   // ============================================================

// // //   Widget _card({required Widget child}) {
// // //     return Container(
// // //       width: double.infinity,
// // //       padding: const EdgeInsets.all(19),
// // //       decoration: BoxDecoration(
// // //         color: Colors.white,
// // //         borderRadius: BorderRadius.circular(18),
// // //         border: Border.all(
// // //           color: Colors.grey.shade100,
// // //         ),
// // //         boxShadow: [
// // //           BoxShadow(
// // //             color: Colors.black.withOpacity(0.035),
// // //             blurRadius: 15,
// // //             offset: const Offset(0, 5),
// // //           ),
// // //         ],
// // //       ),
// // //       child: child,
// // //     );
// // //   }

// // //   Widget _sectionTitle(String title, String subtitle) {
// // //     return Padding(
// // //       padding: const EdgeInsets.only(left: 3),
// // //       child: Column(
// // //         crossAxisAlignment: CrossAxisAlignment.start,
// // //         children: [
// // //           Text(
// // //             title,
// // //             style: const TextStyle(
// // //               fontSize: 13,
// // //               fontWeight: FontWeight.bold,
// // //               letterSpacing: 1,
// // //               color: Color(0xff333333),
// // //             ),
// // //           ),
// // //           const SizedBox(height: 4),
// // //           Text(
// // //             subtitle,
// // //             style: TextStyle(
// // //               fontSize: 12,
// // //               color: Colors.grey.shade500,
// // //             ),
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   Widget _infoRow({
// // //     required IconData icon,
// // //     required Color iconColor,
// // //     required Color iconBg,
// // //     required String title,
// // //     required String value,
// // //   }) {
// // //     return Row(
// // //       children: [
// // //         Container(
// // //           height: 43,
// // //           width: 43,
// // //           decoration: BoxDecoration(
// // //             color: iconBg,
// // //             borderRadius: BorderRadius.circular(12),
// // //           ),
// // //           child: Icon(
// // //             icon,
// // //             color: iconColor,
// // //             size: 21,
// // //           ),
// // //         ),
// // //         const SizedBox(width: 13),
// // //         Expanded(
// // //           child: Column(
// // //             crossAxisAlignment: CrossAxisAlignment.start,
// // //             children: [
// // //               Text(
// // //                 title,
// // //                 style: TextStyle(
// // //                   fontSize: 11,
// // //                   color: Colors.grey.shade500,
// // //                   fontWeight: FontWeight.w500,
// // //                 ),
// // //               ),
// // //               const SizedBox(height: 5),
// // //               Text(
// // //                 value,
// // //                 style: const TextStyle(
// // //                   fontSize: 14,
// // //                   fontWeight: FontWeight.w600,
// // //                   color: Color(0xff333333),
// // //                 ),
// // //               ),
// // //             ],
// // //           ),
// // //         ),
// // //       ],
// // //     );
// // //   }

// // //   // ============================================================
// // //   // ERROR VIEW
// // //   // ============================================================

// // //   Widget _buildErrorView() {
// // //     return Center(
// // //       child: SingleChildScrollView(
// // //         padding: const EdgeInsets.all(30),
// // //         child: Column(
// // //           mainAxisSize: MainAxisSize.min,
// // //           children: [
// // //             Icon(
// // //               Icons.error_outline_rounded,
// // //               size: 48,
// // //               color: Colors.red.shade300,
// // //             ),
// // //             const SizedBox(height: 14),
// // //             Text(
// // //               errorMessage.isEmpty
// // //                   ? 'Unable to load your profile.'
// // //                   : errorMessage,
// // //               textAlign: TextAlign.center,
// // //               style: TextStyle(
// // //                 fontSize: 13.5,
// // //                 color: Colors.grey.shade600,
// // //                 height: 1.5,
// // //               ),
// // //             ),
// // //             const SizedBox(height: 18),
// // //             ElevatedButton.icon(
// // //               style: ElevatedButton.styleFrom(
// // //                 backgroundColor: mainColor,
// // //                 foregroundColor: Colors.white,
// // //                 shape: RoundedRectangleBorder(
// // //                   borderRadius: BorderRadius.circular(12),
// // //                 ),
// // //               ),
// // //               onPressed: () => fetchTutorProfile(),
// // //               icon: const Icon(Icons.refresh_rounded),
// // //               label: const Text('Try again'),
// // //             ),
// // //           ],
// // //         ),
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // BUILD
// // //   // ============================================================

// // //   @override
// // //   Widget build(BuildContext context) {
// // //     return Scaffold(
// // //       backgroundColor: backgroundColor,
// // //       appBar: AppBar(
// // //         backgroundColor: Colors.white,
// // //         surfaceTintColor: Colors.transparent,
// // //         elevation: 0,
// // //         scrolledUnderElevation: 0,
// // //         centerTitle: true,
// // //         leading: IconButton(
// // //           tooltip: 'Back',
// // //           icon: const Icon(Icons.arrow_back_rounded, color: Color(0xff333333)),
// // //           onPressed: _goBack,
// // //         ),
// // //         title: const Text(
// // //           'My Profile',
// // //           maxLines: 1,
// // //           overflow: TextOverflow.ellipsis,
// // //           style: TextStyle(
// // //             color: Color(0xff333333),
// // //             fontSize: 17,
// // //             fontWeight: FontWeight.w800,
// // //           ),
// // //         ),
// // //         actions: [
// // //           IconButton(
// // //             tooltip: 'Edit profile',
// // //             icon: Icon(Icons.edit_rounded, color: mainColor),
// // //             onPressed: isLoading ? null : openEditProfile,
// // //           ),
// // //           const SizedBox(width: 4),
// // //         ],
// // //         bottom: const PreferredSize(
// // //           preferredSize: Size.fromHeight(1),
// // //           child: Divider(height: 1, thickness: 1, color: Color(0xFFE7EDF2)),
// // //         ),
// // //       ),
// // //       body: isLoading
// // //           ? Center(
// // //               child: CircularProgressIndicator(color: mainColor),
// // //             )
// // //           : (errorMessage.isNotEmpty || profileData.isEmpty)
// // //               ? _buildErrorView()
// // //               : RefreshIndicator(
// // //                   color: mainColor,
// // //                   onRefresh: () => fetchTutorProfile(showLoader: false),
// // //                   child: SingleChildScrollView(
// // //                     physics: const AlwaysScrollableScrollPhysics(),
// // //                     padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
// // //                     child: Column(
// // //                       crossAxisAlignment: CrossAxisAlignment.start,
// // //                       children: [
// // //                         // ---- HEADER CARD ----
// // //                         _card(
// // //                           child: Row(
// // //                             children: [
// // //                               Container(
// // //                                 height: 64,
// // //                                 width: 64,
// // //                                 decoration: BoxDecoration(
// // //                                   color: const Color(0xFFE8F5F2),
// // //                                   borderRadius: BorderRadius.circular(18),
// // //                                 ),
// // //                                 child: Center(
// // //                                   child: Text(
// // //                                     initials,
// // //                                     style: TextStyle(
// // //                                       fontSize: 23,
// // //                                       fontWeight: FontWeight.bold,
// // //                                       color: mainColor,
// // //                                     ),
// // //                                   ),
// // //                                 ),
// // //                               ),
// // //                               const SizedBox(width: 15),
// // //                               Expanded(
// // //                                 child: Column(
// // //                                   crossAxisAlignment: CrossAxisAlignment.start,
// // //                                   children: [
// // //                                     Text(
// // //                                       getValue('full_name'),
// // //                                       maxLines: 1,
// // //                                       overflow: TextOverflow.ellipsis,
// // //                                       style: const TextStyle(
// // //                                         fontSize: 17,
// // //                                         fontWeight: FontWeight.bold,
// // //                                         color: Color(0xff333333),
// // //                                       ),
// // //                                     ),
// // //                                     const SizedBox(height: 5),
// // //                                     Text(
// // //                                       getValue('email'),
// // //                                       maxLines: 1,
// // //                                       overflow: TextOverflow.ellipsis,
// // //                                       style: TextStyle(
// // //                                         fontSize: 12.5,
// // //                                         color: Colors.grey.shade600,
// // //                                       ),
// // //                                     ),
// // //                                     const SizedBox(height: 8),
// // //                                     Container(
// // //                                       padding: const EdgeInsets.symmetric(
// // //                                         horizontal: 10,
// // //                                         vertical: 4,
// // //                                       ),
// // //                                       decoration: BoxDecoration(
// // //                                         color: const Color(0xFFE8F5F2),
// // //                                         borderRadius: BorderRadius.circular(20),
// // //                                       ),
// // //                                       child: Text(
// // //                                         getValue('teaching_mode'),
// // //                                         maxLines: 1,
// // //                                         overflow: TextOverflow.ellipsis,
// // //                                         style: TextStyle(
// // //                                           fontSize: 11,
// // //                                           fontWeight: FontWeight.w700,
// // //                                           color: mainColor,
// // //                                         ),
// // //                                       ),
// // //                                     ),
// // //                                   ],
// // //                                 ),
// // //                               ),
// // //                             ],
// // //                           ),
// // //                         ),

// // //                         const SizedBox(height: 22),

// // //                         _sectionTitle(
// // //                           'PROFESSIONAL DETAILS',
// // //                           'Qualification, experience and travel radius.',
// // //                         ),
// // //                         const SizedBox(height: 12),

// // //                         _card(
// // //                           child: Column(
// // //                             children: [
// // //                               _infoRow(
// // //                                 icon: Icons.school_outlined,
// // //                                 iconColor: mainColor,
// // //                                 iconBg: const Color(0xFFE8F5F2),
// // //                                 title: 'Qualification',
// // //                                 value: getValue('qualification'),
// // //                               ),
// // //                               const SizedBox(height: 15),
// // //                               Divider(color: Colors.grey.shade100, height: 1),
// // //                               const SizedBox(height: 15),
// // //                               _infoRow(
// // //                                 icon: Icons.workspace_premium_outlined,
// // //                                 iconColor: const Color(0xFFB45309),
// // //                                 iconBg: const Color(0xFFFFF4E5),
// // //                                 title: 'Experience',
// // //                                 value: getValue('experience') == 'Not provided'
// // //                                     ? 'Not provided'
// // //                                     : '${getValue('experience')} years',
// // //                               ),
// // //                               const SizedBox(height: 15),
// // //                               Divider(color: Colors.grey.shade100, height: 1),
// // //                               const SizedBox(height: 15),
// // //                               _infoRow(
// // //                                 icon: Icons.social_distance_outlined,
// // //                                 iconColor: const Color(0xFF2563EB),
// // //                                 iconBg: const Color(0xFFE7F0FF),
// // //                                 title: 'Travel radius',
// // //                                 value: getValue('radius') == 'Not provided'
// // //                                     ? 'Not provided'
// // //                                     : '${getValue('radius')} km',
// // //                               ),
// // //                             ],
// // //                           ),
// // //                         ),

// // //                         const SizedBox(height: 22),

// // //                         _sectionTitle(
// // //                           'CONTACT DETAILS',
// // //                           'Phone and national identity number.',
// // //                         ),
// // //                         const SizedBox(height: 12),

// // //                         _card(
// // //                           child: Column(
// // //                             children: [
// // //                               _infoRow(
// // //                                 icon: Icons.phone_outlined,
// // //                                 iconColor: mainColor,
// // //                                 iconBg: const Color(0xFFE8F5F2),
// // //                                 title: 'Phone',
// // //                                 value: getValue('phone'),
// // //                               ),
// // //                               const SizedBox(height: 15),
// // //                               Divider(color: Colors.grey.shade100, height: 1),
// // //                               const SizedBox(height: 15),
// // //                               _infoRow(
// // //                                 icon: Icons.badge_outlined,
// // //                                 iconColor: const Color(0xFF7C3AED),
// // //                                 iconBg: const Color(0xFFF1E9FF),
// // //                                 title: 'CNIC / National ID',
// // //                                 value: getValue('cnic'),
// // //                               ),
// // //                             ],
// // //                           ),
// // //                         ),

// // //                         const SizedBox(height: 22),

// // //                         _sectionTitle(
// // //                           'LOCATION',
// // //                           'Area served for visiting classes.',
// // //                         ),
// // //                         const SizedBox(height: 12),

// // //                         _card(
// // //                           child: Column(
// // //                             crossAxisAlignment: CrossAxisAlignment.start,
// // //                             children: [
// // //                               _infoRow(
// // //                                 icon: Icons.location_on_outlined,
// // //                                 iconColor: const Color(0xFFDC2626),
// // //                                 iconBg: const Color(0xFFFDE8E8),
// // //                                 title: 'Location',
// // //                                 value: getValue('location'),
// // //                               ),
// // //                               const SizedBox(height: 15),
// // //                               Divider(color: Colors.grey.shade100, height: 1),
// // //                               const SizedBox(height: 15),
// // //                               Row(
// // //                                 children: [
// // //                                   Expanded(
// // //                                     child: _coordinateBox(
// // //                                       title: 'Latitude',
// // //                                       value: getValue('latitude'),
// // //                                       icon: Icons.my_location_outlined,
// // //                                     ),
// // //                                   ),
// // //                                   const SizedBox(width: 10),
// // //                                   Expanded(
// // //                                     child: _coordinateBox(
// // //                                       title: 'Longitude',
// // //                                       value: getValue('longitude'),
// // //                                       icon: Icons.explore_outlined,
// // //                                     ),
// // //                                   ),
// // //                                 ],
// // //                               ),
// // //                             ],
// // //                           ),
// // //                         ),

// // //                         const SizedBox(height: 22),

// // //                         // ---- EDIT BUTTON ----
// // //                         SizedBox(
// // //                           width: double.infinity,
// // //                           child: ElevatedButton.icon(
// // //                             style: ElevatedButton.styleFrom(
// // //                               backgroundColor: mainColor,
// // //                               foregroundColor: Colors.white,
// // //                               padding: const EdgeInsets.symmetric(
// // //                                 vertical: 14,
// // //                               ),
// // //                               shape: RoundedRectangleBorder(
// // //                                 borderRadius: BorderRadius.circular(13),
// // //                               ),
// // //                             ),
// // //                             onPressed: isSaving ? null : openEditProfile,
// // //                             icon: const Icon(Icons.edit_rounded, size: 19),
// // //                             label: const Text(
// // //                               'Edit Profile',
// // //                               style: TextStyle(
// // //                                 fontSize: 14.5,
// // //                                 fontWeight: FontWeight.w700,
// // //                               ),
// // //                             ),
// // //                           ),
// // //                         ),
// // //                       ],
// // //                     ),
// // //                   ),
// // //                 ),
// // //     );
// // //   }

// // //   Widget _coordinateBox({
// // //     required String title,
// // //     required String value,
// // //     required IconData icon,
// // //   }) {
// // //     return Container(
// // //       padding: const EdgeInsets.all(13),
// // //       decoration: BoxDecoration(
// // //         color: backgroundColor,
// // //         borderRadius: BorderRadius.circular(13),
// // //         border: Border.all(
// // //           color: Colors.grey.shade200,
// // //         ),
// // //       ),
// // //       child: Column(
// // //         crossAxisAlignment: CrossAxisAlignment.start,
// // //         children: [
// // //           Row(
// // //             children: [
// // //               Icon(
// // //                 icon,
// // //                 color: mainColor,
// // //                 size: 16,
// // //               ),
// // //               const SizedBox(width: 6),
// // //               Expanded(
// // //                 child: Text(
// // //                   title,
// // //                   maxLines: 1,
// // //                   overflow: TextOverflow.ellipsis,
// // //                   style: TextStyle(
// // //                     fontSize: 11,
// // //                     color: Colors.grey.shade600,
// // //                     fontWeight: FontWeight.w600,
// // //                   ),
// // //                 ),
// // //               ),
// // //             ],
// // //           ),
// // //           const SizedBox(height: 7),
// // //           Text(
// // //             value,
// // //             maxLines: 1,
// // //             overflow: TextOverflow.ellipsis,
// // //             style: const TextStyle(
// // //               fontSize: 12.5,
// // //               fontWeight: FontWeight.w700,
// // //               color: Color(0xff333333),
// // //             ),
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }
// // // }

// // // // ============================================================
// // // // EDIT PROFILE DIALOG
// // // //
// // // // OVERFLOW FIX:
// // // // The old dialog added MediaQuery.viewInsets.bottom (keyboard height)
// // // // to its own padding. Flutter's Dialog ALREADY shrinks itself for the
// // // // keyboard, so the keyboard height was counted twice and the content
// // // // overflowed ("BOTTOM OVERFLOWED BY ... PIXELS") when a text field was
// // // // focused. The extra padding is removed and the form area is a
// // // // scrollable Expanded, so it fits any screen / keyboard height.
// // // // ============================================================

// // // typedef _TutorSaveCallback = Future<bool> Function({
// // //   required String fullName,
// // //   required String phone,
// // //   required String cnic,
// // //   required String qualification,
// // //   required String experience,
// // //   required String radius,
// // //   required String location,
// // //   required String latitude,
// // //   required String longitude,
// // // });

// // // class _EditTutorProfileDialog extends StatefulWidget {
// // //   final Map<String, dynamic> profileData;
// // //   final Color mainColor;
// // //   final _TutorSaveCallback onSave;
// // //   final void Function(String message) onError;

// // //   const _EditTutorProfileDialog({
// // //     required this.profileData,
// // //     required this.mainColor,
// // //     required this.onSave,
// // //     required this.onError,
// // //   });

// // //   @override
// // //   State<_EditTutorProfileDialog> createState() =>
// // //       _EditTutorProfileDialogState();
// // // }

// // // class _EditTutorProfileDialogState extends State<_EditTutorProfileDialog> {
// // //   final _formKey = GlobalKey<FormState>();

// // //   late final TextEditingController _nameController;
// // //   late final TextEditingController _phoneController;
// // //   late final TextEditingController _cnicController;
// // //   late final TextEditingController _qualificationController;
// // //   late final TextEditingController _experienceController;
// // //   late final TextEditingController _radiusController;
// // //   late final TextEditingController _locationController;
// // //   late final TextEditingController _latitudeController;
// // //   late final TextEditingController _longitudeController;

// // //   bool _saving = false;

// // //   Color get _mainColor => widget.mainColor;

// // //   @override
// // //   void initState() {
// // //     super.initState();

// // //     final data = widget.profileData;

// // //     _nameController =
// // //         TextEditingController(text: data['full_name']?.toString() ?? '');
// // //     _phoneController =
// // //         TextEditingController(text: data['phone']?.toString() ?? '');
// // //     _cnicController =
// // //         TextEditingController(text: data['cnic']?.toString() ?? '');
// // //     _qualificationController =
// // //         TextEditingController(text: data['qualification']?.toString() ?? '');
// // //     _experienceController =
// // //         TextEditingController(text: data['experience']?.toString() ?? '');
// // //     _radiusController =
// // //         TextEditingController(text: data['radius']?.toString() ?? '');
// // //     _locationController =
// // //         TextEditingController(text: data['location']?.toString() ?? '');
// // //     _latitudeController =
// // //         TextEditingController(text: data['latitude']?.toString() ?? '');
// // //     _longitudeController =
// // //         TextEditingController(text: data['longitude']?.toString() ?? '');
// // //   }

// // //   @override
// // //   void dispose() {
// // //     _nameController.dispose();
// // //     _phoneController.dispose();
// // //     _cnicController.dispose();
// // //     _qualificationController.dispose();
// // //     _experienceController.dispose();
// // //     _radiusController.dispose();
// // //     _locationController.dispose();
// // //     _latitudeController.dispose();
// // //     _longitudeController.dispose();
// // //     super.dispose();
// // //   }

// // //   Future<void> _submit() async {
// // //     if (!_formKey.currentState!.validate()) return;

// // //     final lat = _latitudeController.text.trim();
// // //     final lng = _longitudeController.text.trim();

// // //     // Latitude and longitude must be entered together, or both empty.
// // //     if (lat.isEmpty != lng.isEmpty) {
// // //       widget.onError(
// // //         'Enter both latitude and longitude, or leave both empty.',
// // //       );
// // //       return;
// // //     }

// // //     FocusScope.of(context).unfocus();

// // //     setState(() => _saving = true);

// // //     final success = await widget.onSave(
// // //       fullName: _nameController.text,
// // //       phone: _phoneController.text,
// // //       cnic: _cnicController.text,
// // //       qualification: _qualificationController.text,
// // //       experience: _experienceController.text,
// // //       radius: _radiusController.text,
// // //       location: _locationController.text,
// // //       latitude: lat,
// // //       longitude: lng,
// // //     );

// // //     if (!mounted) return;

// // //     setState(() => _saving = false);

// // //     if (success) {
// // //       Navigator.of(context).pop(true);
// // //     }
// // //   }

// // //   Future<void> _pickOnMap() async {
// // //     final LatLng? picked = await Navigator.push<LatLng>(
// // //       context,
// // //       MaterialPageRoute(
// // //         builder: (_) => const MapLocationScreen(),
// // //       ),
// // //     );

// // //     if (picked != null && mounted) {
// // //       setState(() {
// // //         _latitudeController.text = picked.latitude.toStringAsFixed(6);
// // //         _longitudeController.text = picked.longitude.toStringAsFixed(6);
// // //       });
// // //     }
// // //   }

// // //   Widget _sectionTitle(String title) {
// // //     return Text(
// // //       title,
// // //       style: TextStyle(
// // //         color: _mainColor,
// // //         fontSize: 11,
// // //         fontWeight: FontWeight.bold,
// // //         letterSpacing: 1.2,
// // //       ),
// // //     );
// // //   }

// // //   Widget _field({
// // //     required TextEditingController controller,
// // //     required String label,
// // //     required IconData icon,
// // //     TextInputType keyboardType = TextInputType.text,
// // //     bool requiredField = false,
// // //     String? Function(String?)? validator,
// // //   }) {
// // //     return TextFormField(
// // //       controller: controller,
// // //       keyboardType: keyboardType,
// // //       textCapitalization: TextCapitalization.words,
// // //       style: const TextStyle(
// // //         fontSize: 14,
// // //         fontWeight: FontWeight.w500,
// // //       ),
// // //       decoration: InputDecoration(
// // //         labelText: label,
// // //         prefixIcon: Icon(
// // //           icon,
// // //           size: 19,
// // //           color: _mainColor,
// // //         ),
// // //         border: OutlineInputBorder(
// // //           borderRadius: BorderRadius.circular(12),
// // //           borderSide: BorderSide(color: Colors.grey.shade300),
// // //         ),
// // //         enabledBorder: OutlineInputBorder(
// // //           borderRadius: BorderRadius.circular(12),
// // //           borderSide: BorderSide(color: Colors.grey.shade300),
// // //         ),
// // //         focusedBorder: OutlineInputBorder(
// // //           borderRadius: BorderRadius.circular(12),
// // //           borderSide: BorderSide(color: _mainColor, width: 1.6),
// // //         ),
// // //         contentPadding: const EdgeInsets.symmetric(
// // //           horizontal: 14,
// // //           vertical: 13,
// // //         ),
// // //         labelStyle: TextStyle(
// // //           color: Colors.grey.shade600,
// // //           fontSize: 13,
// // //         ),
// // //         suffixIcon: requiredField
// // //             ? Icon(
// // //                 Icons.star_rate_rounded,
// // //                 size: 13,
// // //                 color: Colors.red.shade400,
// // //               )
// // //             : null,
// // //       ),
// // //       validator: validator ??
// // //           (requiredField
// // //               ? (value) {
// // //                   if (value == null || value.trim().isEmpty) {
// // //                     return 'This field is required';
// // //                   }
// // //                   return null;
// // //                 }
// // //               : null),
// // //     );
// // //   }

// // //   String? _intValidator(String? value) {
// // //     final text = value?.trim() ?? '';

// // //     if (text.isEmpty) return null;

// // //     final int? parsed = int.tryParse(text);

// // //     if (parsed == null) return 'Enter a whole number';

// // //     if (parsed < 0) return 'Cannot be negative';

// // //     return null;
// // //   }

// // //   @override
// // //   Widget build(BuildContext context) {
// // //     return PopScope(
// // //       canPop: !_saving,
// // //       child: Dialog(
// // //         backgroundColor: Colors.white,
// // //         insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
// // //         shape: RoundedRectangleBorder(
// // //           borderRadius: BorderRadius.circular(20),
// // //         ),
// // //         child: ConstrainedBox(
// // //           constraints: BoxConstraints(
// // //             maxWidth: 480,
// // //             maxHeight: MediaQuery.sizeOf(context).height * 0.88,
// // //           ),
// // //           // NOTE: no keyboard padding here. Dialog already handles it.
// // //           child: Padding(
// // //             padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
// // //             child: Form(
// // //               key: _formKey,
// // //               child: Column(
// // //                 children: [
// // //                   // ---- TITLE ----
// // //                   Row(
// // //                     children: [
// // //                       Expanded(
// // //                         child: Text(
// // //                           'Edit Profile',
// // //                           maxLines: 1,
// // //                           overflow: TextOverflow.ellipsis,
// // //                           style: TextStyle(
// // //                             fontSize: 18,
// // //                             fontWeight: FontWeight.bold,
// // //                             color: _mainColor,
// // //                           ),
// // //                         ),
// // //                       ),
// // //                       IconButton(
// // //                         onPressed:
// // //                             _saving ? null : () => Navigator.of(context).pop(),
// // //                         icon: const Icon(Icons.close_rounded),
// // //                       ),
// // //                     ],
// // //                   ),

// // //                   const SizedBox(height: 4),

// // //                   // ---- SCROLLABLE FORM ----
// // //                   Expanded(
// // //                     child: SingleChildScrollView(
// // //                       keyboardDismissBehavior:
// // //                           ScrollViewKeyboardDismissBehavior.onDrag,
// // //                       padding: const EdgeInsets.only(top: 6, bottom: 6),
// // //                       child: Column(
// // //                         crossAxisAlignment: CrossAxisAlignment.start,
// // //                         children: [
// // //                           _sectionTitle('PERSONAL INFORMATION'),
// // //                           const SizedBox(height: 12),

// // //                           _field(
// // //                             controller: _nameController,
// // //                             label: 'Full Name',
// // //                             icon: Icons.person_outline,
// // //                             requiredField: true,
// // //                           ),
// // //                           const SizedBox(height: 14),

// // //                           _field(
// // //                             controller: _phoneController,
// // //                             label: 'Phone',
// // //                             icon: Icons.phone_outlined,
// // //                             requiredField: true,
// // //                             keyboardType: TextInputType.phone,
// // //                           ),
// // //                           const SizedBox(height: 14),

// // //                           _field(
// // //                             controller: _cnicController,
// // //                             label: 'CNIC / National ID',
// // //                             icon: Icons.badge_outlined,
// // //                             keyboardType: TextInputType.number,
// // //                           ),

// // //                           const SizedBox(height: 22),

// // //                           _sectionTitle('PROFESSIONAL INFORMATION'),
// // //                           const SizedBox(height: 12),

// // //                           _field(
// // //                             controller: _qualificationController,
// // //                             label: 'Qualification',
// // //                             icon: Icons.school_outlined,
// // //                           ),
// // //                           const SizedBox(height: 14),

// // //                           Row(
// // //                             crossAxisAlignment: CrossAxisAlignment.start,
// // //                             children: [
// // //                               Expanded(
// // //                                 child: _field(
// // //                                   controller: _experienceController,
// // //                                   label: 'Experience (yrs)',
// // //                                   icon: Icons.workspace_premium_outlined,
// // //                                   keyboardType: TextInputType.number,
// // //                                   validator: _intValidator,
// // //                                 ),
// // //                               ),
// // //                               const SizedBox(width: 12),
// // //                               Expanded(
// // //                                 child: _field(
// // //                                   controller: _radiusController,
// // //                                   label: 'Radius (km)',
// // //                                   icon: Icons.social_distance_outlined,
// // //                                   keyboardType: TextInputType.number,
// // //                                   validator: _intValidator,
// // //                                 ),
// // //                               ),
// // //                             ],
// // //                           ),

// // //                           const SizedBox(height: 22),

// // //                           _sectionTitle('LOCATION INFORMATION'),
// // //                           const SizedBox(height: 12),

// // //                           SizedBox(
// // //                             width: double.infinity,
// // //                             child: OutlinedButton.icon(
// // //                               onPressed: _saving ? null : _pickOnMap,
// // //                               icon:
// // //                                   Icon(Icons.map_outlined, color: _mainColor),
// // //                               label: Text(
// // //                                 'Pick Location on Map',
// // //                                 style: TextStyle(
// // //                                   color: _mainColor,
// // //                                   fontWeight: FontWeight.w600,
// // //                                 ),
// // //                               ),
// // //                               style: OutlinedButton.styleFrom(
// // //                                 padding: const EdgeInsets.symmetric(
// // //                                   vertical: 12,
// // //                                 ),
// // //                                 side: BorderSide(
// // //                                   color: _mainColor.withValues(alpha: 0.4),
// // //                                 ),
// // //                                 shape: RoundedRectangleBorder(
// // //                                   borderRadius: BorderRadius.circular(12),
// // //                                 ),
// // //                               ),
// // //                             ),
// // //                           ),
// // //                           const SizedBox(height: 12),

// // //                           _field(
// // //                             controller: _locationController,
// // //                             label: 'Location (area / city)',
// // //                             icon: Icons.location_on_outlined,
// // //                           ),
// // //                           const SizedBox(height: 14),

// // //                           Row(
// // //                             crossAxisAlignment: CrossAxisAlignment.start,
// // //                             children: [
// // //                               Expanded(
// // //                                 child: _field(
// // //                                   controller: _latitudeController,
// // //                                   label: 'Latitude',
// // //                                   icon: Icons.my_location_outlined,
// // //                                   keyboardType:
// // //                                       const TextInputType.numberWithOptions(
// // //                                     decimal: true,
// // //                                     signed: true,
// // //                                   ),
// // //                                 ),
// // //                               ),
// // //                               const SizedBox(width: 12),
// // //                               Expanded(
// // //                                 child: _field(
// // //                                   controller: _longitudeController,
// // //                                   label: 'Longitude',
// // //                                   icon: Icons.explore_outlined,
// // //                                   keyboardType:
// // //                                       const TextInputType.numberWithOptions(
// // //                                     decimal: true,
// // //                                     signed: true,
// // //                                   ),
// // //                                 ),
// // //                               ),
// // //                             ],
// // //                           ),

// // //                           const SizedBox(height: 8),
// // //                         ],
// // //                       ),
// // //                     ),
// // //                   ),

// // //                   const SizedBox(height: 12),

// // //                   // ---- ACTIONS ----
// // //                   Row(
// // //                     children: [
// // //                       Expanded(
// // //                         child: OutlinedButton(
// // //                           onPressed: _saving
// // //                               ? null
// // //                               : () => Navigator.of(context).pop(),
// // //                           style: OutlinedButton.styleFrom(
// // //                             padding: const EdgeInsets.symmetric(vertical: 13),
// // //                             side: BorderSide(color: Colors.grey.shade300),
// // //                             shape: RoundedRectangleBorder(
// // //                               borderRadius: BorderRadius.circular(12),
// // //                             ),
// // //                           ),
// // //                           child: const Text(
// // //                             'Cancel',
// // //                             style: TextStyle(
// // //                               fontWeight: FontWeight.w600,
// // //                               color: Color(0xff333333),
// // //                             ),
// // //                           ),
// // //                         ),
// // //                       ),
// // //                       const SizedBox(width: 12),
// // //                       Expanded(
// // //                         child: ElevatedButton(
// // //                           onPressed: _saving ? null : _submit,
// // //                           style: ElevatedButton.styleFrom(
// // //                             backgroundColor: _mainColor,
// // //                             foregroundColor: Colors.white,
// // //                             padding: const EdgeInsets.symmetric(vertical: 13),
// // //                             shape: RoundedRectangleBorder(
// // //                               borderRadius: BorderRadius.circular(12),
// // //                             ),
// // //                           ),
// // //                           child: _saving
// // //                               ? const SizedBox(
// // //                                   width: 18,
// // //                                   height: 18,
// // //                                   child: CircularProgressIndicator(
// // //                                     strokeWidth: 2,
// // //                                     color: Colors.white,
// // //                                   ),
// // //                                 )
// // //                               : const Text(
// // //                                   'Save Changes',
// // //                                   maxLines: 1,
// // //                                   overflow: TextOverflow.ellipsis,
// // //                                   style: TextStyle(
// // //                                     fontWeight: FontWeight.w700,
// // //                                   ),
// // //                                 ),
// // //                         ),
// // //                       ),
// // //                     ],
// // //                   ),
// // //                 ],
// // //               ),
// // //             ),
// // //           ),
// // //         ),
// // //       ),
// // //     );
// // //   }
// // // }

// // // // =============================================================
// // // // 2) TUTOR PROFILE (student-facing viewer)
// // // //
// // // // Complete tutor record opened by the "View Profile" button on the
// // // // Compare Tutors screen.
// // // //
// // // // GET api/Student/tutor-profile/{tutorId}
// // // // =============================================================

// // // class TutorProfile extends StatefulWidget {
// // //   final int tutorId;
// // //   final int? courseId;
// // //   final String? courseName;
// // //   final String? initialTutorName;

// // //   const TutorProfile({
// // //     super.key,
// // //     required this.tutorId,
// // //     this.courseId,
// // //     this.courseName,
// // //     this.initialTutorName,
// // //   });

// // //   @override
// // //   State<TutorProfile> createState() => _TutorProfileState();
// // // }

// // // class _TutorProfileState extends State<TutorProfile> {
// // //   static const Color primaryColor = CompareColors.primary;
// // //   static const Color darkPrimaryColor = CompareColors.darkPrimary;
// // //   static const Color backgroundColor = CompareColors.background;

// // //   Map<String, dynamic>? _profile;
// // //   bool _isLoading = true;
// // //   String _errorMessage = '';

// // //   @override
// // //   void initState() {
// // //     super.initState();
// // //     _loadProfile();
// // //   }

// // //   // ============================================================
// // //   // BACK
// // //   // ============================================================

// // //   void _goBack() {
// // //     Navigator.of(context).maybePop();
// // //   }

// // //   // ============================================================
// // //   // DATA
// // //   // ============================================================

// // //   Future<void> _loadProfile() async {
// // //     setState(() {
// // //       _isLoading = true;
// // //       _errorMessage = '';
// // //     });

// // //     try {
// // //       final String endpoint =
// // //           '/api/Student/tutor-profile/${widget.tutorId}'
// // //           '${widget.courseId != null ? '?courseId=${widget.courseId}' : ''}';

// // //       final response = await ApiClient.get(endpoint);
// // //       final dynamic data = await ApiClient.decodeJson(response);

// // //       if (!mounted) return;

// // //       if (response.statusCode >= 200 &&
// // //           response.statusCode < 300 &&
// // //           data is Map) {
// // //         setState(() {
// // //           _profile = Map<String, dynamic>.from(data);
// // //           _isLoading = false;
// // //         });
// // //         return;
// // //       }

// // //       setState(() {
// // //         _isLoading = false;
// // //         _profile = null;
// // //         _errorMessage = _extractErrorMessage(
// // //           data,
// // //           'Unable to load this tutor profile.',
// // //         );
// // //       });
// // //     } catch (error) {
// // //       if (!mounted) return;

// // //       setState(() {
// // //         _isLoading = false;
// // //         _profile = null;
// // //         _errorMessage = error
// // //             .toString()
// // //             .replaceFirst('Exception: ', '')
// // //             .replaceFirst('Exception', 'Unable to load this tutor profile.');
// // //       });
// // //     }
// // //   }

// // //   String _extractErrorMessage(dynamic data, String fallback) {
// // //     if (data is Map) {
// // //       final dynamic message = data['message'] ?? data['error'];

// // //       if (message != null && message.toString().trim().isNotEmpty) {
// // //         return message.toString();
// // //       }
// // //     }

// // //     return fallback;
// // //   }

// // //   // ============================================================
// // //   // SMALL HELPERS
// // //   // ============================================================

// // //   String _text(dynamic value, [String fallback = 'Not provided']) {
// // //     if (value == null) return fallback;

// // //     final String text = value.toString().trim();

// // //     if (text.isEmpty || text.toLowerCase() == 'null') return fallback;

// // //     return text;
// // //   }

// // //   double _toDouble(dynamic value) {
// // //     if (value is num) return value.toDouble();

// // //     return double.tryParse(value?.toString().trim() ?? '') ?? 0;
// // //   }

// // //   int _toInt(dynamic value) {
// // //     if (value is num) return value.toInt();

// // //     return int.tryParse(value?.toString().trim() ?? '') ?? 0;
// // //   }

// // //   String _formatFee(dynamic value) {
// // //     if (value == null) return 'Not provided';

// // //     final double? amount = double.tryParse(value.toString());

// // //     if (amount == null) return 'Not provided';

// // //     final String formatted = amount == amount.roundToDouble()
// // //         ? amount.toStringAsFixed(0)
// // //         : amount.toStringAsFixed(2);

// // //     return 'Rs. $formatted / hour';
// // //   }

// // //   String _formatDate(dynamic value) {
// // //     if (value == null) return '';

// // //     final DateTime? date = DateTime.tryParse(value.toString());

// // //     if (date == null) return value.toString();

// // //     final String day = date.day.toString().padLeft(2, '0');
// // //     final String month = date.month.toString().padLeft(2, '0');

// // //     return '$day/$month/${date.year}';
// // //   }

// // //   // ============================================================
// // //   // BUILD
// // //   // ============================================================

// // //   @override
// // //   Widget build(BuildContext context) {
// // //     final String name = _text(
// // //       _profile?['tutor_name'],
// // //       widget.initialTutorName ?? 'Tutor',
// // //     );

// // //     return Scaffold(
// // //       backgroundColor: backgroundColor,
// // //       appBar: AppBar(
// // //         elevation: 0,
// // //         backgroundColor: Colors.white,
// // //         surfaceTintColor: Colors.white,
// // //         foregroundColor: CompareColors.text,
// // //         centerTitle: true,
// // //         // BACK ARROW: returns to the previous screen.
// // //         leading: IconButton(
// // //           tooltip: 'Back',
// // //           icon: const Icon(Icons.arrow_back_rounded),
// // //           onPressed: _goBack,
// // //         ),
// // //         // OVERFLOW FIX: Column is now mainAxisSize.min and both texts
// // //         // are single-line with ellipsis, so a large font size or a long
// // //         // tutor name can never push the title past the AppBar height.
// // //         title: Column(
// // //           mainAxisSize: MainAxisSize.min,
// // //           children: [
// // //             const Text(
// // //               'TUTOR PROFILE',
// // //               maxLines: 1,
// // //               style: TextStyle(
// // //                 color: primaryColor,
// // //                 fontSize: 10,
// // //                 fontWeight: FontWeight.bold,
// // //                 letterSpacing: 1.5,
// // //               ),
// // //             ),
// // //             const SizedBox(height: 2),
// // //             Text(
// // //               name,
// // //               maxLines: 1,
// // //               overflow: TextOverflow.ellipsis,
// // //               style: const TextStyle(
// // //                 fontSize: 15,
// // //                 fontWeight: FontWeight.bold,
// // //                 color: CompareColors.text,
// // //               ),
// // //             ),
// // //           ],
// // //         ),
// // //         actions: [
// // //           // FAVOURITE TUTORS: save / remove this tutor from the
// // //           // student's favourite list (heart icon).
// // //           FavouriteHeartButton(
// // //             tutorId: widget.tutorId,
// // //             tutorName: name,
// // //             iconSize: 22,
// // //           ),
// // //           const SizedBox(width: 4),
// // //         ],
// // //       ),
// // //       body: _buildBody(name),
// // //     );
// // //   }

// // //   Widget _buildBody(String name) {
// // //     if (_isLoading) {
// // //       return const Center(
// // //         child: CircularProgressIndicator(color: primaryColor),
// // //       );
// // //     }

// // //     if (_errorMessage.isNotEmpty || _profile == null) {
// // //       return Center(
// // //         child: SingleChildScrollView(
// // //           padding: const EdgeInsets.all(24),
// // //           child: Column(
// // //             mainAxisSize: MainAxisSize.min,
// // //             children: [
// // //               Icon(
// // //                 Icons.person_off_outlined,
// // //                 size: 46,
// // //                 color: Colors.grey.shade400,
// // //               ),
// // //               const SizedBox(height: 14),
// // //               Text(
// // //                 _errorMessage.isEmpty
// // //                     ? 'Unable to load this tutor profile.'
// // //                     : _errorMessage,
// // //                 textAlign: TextAlign.center,
// // //                 style: const TextStyle(
// // //                   fontSize: 13,
// // //                   height: 1.5,
// // //                   color: Colors.black54,
// // //                 ),
// // //               ),
// // //               const SizedBox(height: 16),
// // //               ElevatedButton.icon(
// // //                 onPressed: _loadProfile,
// // //                 icon: const Icon(Icons.refresh, size: 18),
// // //                 label: const Text('Try again'),
// // //                 style: ElevatedButton.styleFrom(
// // //                   backgroundColor: primaryColor,
// // //                   foregroundColor: Colors.white,
// // //                   elevation: 0,
// // //                   shape: RoundedRectangleBorder(
// // //                     borderRadius: BorderRadius.circular(11),
// // //                   ),
// // //                 ),
// // //               ),
// // //             ],
// // //           ),
// // //         ),
// // //       );
// // //     }

// // //     final Map<String, dynamic> profile = _profile!;
// // //     final List<dynamic> courses =
// // //         profile['courses'] is List ? profile['courses'] as List : <dynamic>[];
// // //     final List<dynamic> previousTeachers = profile['previous_teachers'] is List
// // //         ? profile['previous_teachers'] as List
// // //         : <dynamic>[];
// // //     final List<dynamic> languages = profile['programming_languages'] is List
// // //         ? profile['programming_languages'] as List
// // //         : <dynamic>[];
// // //     final List<dynamic> reviews =
// // //         profile['reviews'] is List ? profile['reviews'] as List : <dynamic>[];

// // //     return RefreshIndicator(
// // //       color: primaryColor,
// // //       onRefresh: _loadProfile,
// // //       child: ListView(
// // //         physics: const AlwaysScrollableScrollPhysics(),
// // //         padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
// // //         children: [
// // //           _buildHeaderCard(profile, name),
// // //           const SizedBox(height: 14),
// // //           _buildFactsCard(profile),
// // //           if (courses.isNotEmpty) ...[
// // //             const SizedBox(height: 14),
// // //             _buildCoursesCard(courses),
// // //           ],
// // //           if (previousTeachers.isNotEmpty) ...[
// // //             const SizedBox(height: 14),
// // //             _buildPreviousTeachersCard(previousTeachers),
// // //           ],
// // //           if (languages.isNotEmpty) ...[
// // //             const SizedBox(height: 14),
// // //             _buildLanguagesCard(languages),
// // //           ],
// // //           if (reviews.isNotEmpty) ...[
// // //             const SizedBox(height: 14),
// // //             _buildReviewsCard(reviews),
// // //           ],
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // CARDS
// // //   // ============================================================

// // //   Widget _card({required Widget child}) {
// // //     return Container(
// // //       width: double.infinity,
// // //       padding: const EdgeInsets.all(15),
// // //       decoration: BoxDecoration(
// // //         color: Colors.white,
// // //         borderRadius: BorderRadius.circular(16),
// // //         border: Border.all(color: const Color(0xFFE3E8EA)),
// // //         boxShadow: [
// // //           BoxShadow(
// // //             color: Colors.black.withOpacity(0.03),
// // //             blurRadius: 10,
// // //             offset: const Offset(0, 3),
// // //           ),
// // //         ],
// // //       ),
// // //       child: child,
// // //     );
// // //   }

// // //   Widget _sectionTitle(IconData icon, String title) {
// // //     return Row(
// // //       children: [
// // //         Icon(icon, size: 17, color: primaryColor),
// // //         const SizedBox(width: 8),
// // //         Expanded(
// // //           child: Text(
// // //             title,
// // //             maxLines: 1,
// // //             overflow: TextOverflow.ellipsis,
// // //             style: const TextStyle(
// // //               fontSize: 13,
// // //               fontWeight: FontWeight.bold,
// // //               color: CompareColors.text,
// // //             ),
// // //           ),
// // //         ),
// // //       ],
// // //     );
// // //   }

// // //   Widget _buildHeaderCard(Map<String, dynamic> profile, String name) {
// // //     final String initials = name
// // //         .trim()
// // //         .split(RegExp(r'\s+'))
// // //         .where((String word) => word.isNotEmpty)
// // //         .map((String word) => word[0])
// // //         .take(2)
// // //         .join()
// // //         .toUpperCase();

// // //     final double rating = _toDouble(profile['average_rating']);
// // //     final int reviews = _toInt(profile['total_reviews']);
// // //     final String? picture = profile['profile_picture_url']?.toString();

// // //     return _card(
// // //       child: Column(
// // //         crossAxisAlignment: CrossAxisAlignment.start,
// // //         children: [
// // //           Row(
// // //             children: [
// // //               if (picture != null && picture.isNotEmpty)
// // //                 ClipOval(
// // //                   child: Image.network(
// // //                     picture,
// // //                     width: 62,
// // //                     height: 62,
// // //                     fit: BoxFit.cover,
// // //                     errorBuilder: (_, __, ___) =>
// // //                         _avatarBox(initials.isEmpty ? 'T' : initials),
// // //                   ),
// // //                 )
// // //               else
// // //                 _avatarBox(initials.isEmpty ? 'T' : initials),
// // //               const SizedBox(width: 13),
// // //               Expanded(
// // //                 child: Column(
// // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // //                   children: [
// // //                     Text(
// // //                       name,
// // //                       style: const TextStyle(
// // //                         fontSize: 16,
// // //                         fontWeight: FontWeight.bold,
// // //                         color: CompareColors.text,
// // //                       ),
// // //                     ),
// // //                     const SizedBox(height: 5),
// // //                     Row(
// // //                       children: [
// // //                         const Icon(
// // //                           Icons.star_rounded,
// // //                           size: 16,
// // //                           color: Colors.amber,
// // //                         ),
// // //                         const SizedBox(width: 4),
// // //                         Expanded(
// // //                           child: Text(
// // //                             reviews == 0
// // //                                 ? 'No reviews yet'
// // //                                 : '${rating.toStringAsFixed(1)} ($reviews reviews)',
// // //                             maxLines: 1,
// // //                             overflow: TextOverflow.ellipsis,
// // //                             style: const TextStyle(
// // //                               fontSize: 11.5,
// // //                               fontWeight: FontWeight.w600,
// // //                               color: Colors.black54,
// // //                             ),
// // //                           ),
// // //                         ),
// // //                       ],
// // //                     ),
// // //                     const SizedBox(height: 7),
// // //                     Wrap(
// // //                       spacing: 6,
// // //                       runSpacing: 6,
// // //                       children: [
// // //                         _pill(
// // //                           _text(profile['teaching_mode'], 'Mode not set'),
// // //                           primaryColor,
// // //                         ),
// // //                         if (_text(profile['tutor_status'], '').isNotEmpty)
// // //                           _pill(
// // //                             _text(profile['tutor_status']),
// // //                             Colors.blueGrey,
// // //                           ),
// // //                       ],
// // //                     ),
// // //                   ],
// // //                 ),
// // //               ),
// // //             ],
// // //           ),
// // //           if (widget.courseName != null) ...[
// // //             const SizedBox(height: 13),
// // //             Container(
// // //               width: double.infinity,
// // //               padding: const EdgeInsets.all(10),
// // //               decoration: BoxDecoration(
// // //                 color: CompareColors.highlight,
// // //                 borderRadius: BorderRadius.circular(10),
// // //                 border: Border.all(color: const Color(0xFFC9E7E0)),
// // //               ),
// // //               child: Row(
// // //                 children: [
// // //                   const Icon(
// // //                     Icons.menu_book_outlined,
// // //                     size: 15,
// // //                     color: darkPrimaryColor,
// // //                   ),
// // //                   const SizedBox(width: 7),
// // //                   Expanded(
// // //                     child: Text(
// // //                       'Comparing for ${widget.courseName}',
// // //                       style: const TextStyle(
// // //                         fontSize: 11.5,
// // //                         fontWeight: FontWeight.w600,
// // //                         color: darkPrimaryColor,
// // //                       ),
// // //                     ),
// // //                   ),
// // //                 ],
// // //               ),
// // //             ),
// // //           ],
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   Widget _avatarBox(String initials) {
// // //     return Container(
// // //       height: 62,
// // //       width: 62,
// // //       decoration: BoxDecoration(
// // //         color: const Color(0xFFE8F5F2),
// // //         borderRadius: BorderRadius.circular(16),
// // //         border: Border.all(color: const Color(0xFFC9E7E0)),
// // //       ),
// // //       child: Center(
// // //         child: Text(
// // //           initials,
// // //           style: const TextStyle(
// // //             fontSize: 20,
// // //             fontWeight: FontWeight.bold,
// // //             color: primaryColor,
// // //           ),
// // //         ),
// // //       ),
// // //     );
// // //   }

// // //   Widget _pill(String text, Color color) {
// // //     return Container(
// // //       padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
// // //       decoration: BoxDecoration(
// // //         color: color.withOpacity(0.10),
// // //         borderRadius: BorderRadius.circular(20),
// // //         border: Border.all(color: color.withOpacity(0.35)),
// // //       ),
// // //       child: Text(
// // //         text,
// // //         style: TextStyle(
// // //           fontSize: 10,
// // //           fontWeight: FontWeight.bold,
// // //           color: color,
// // //         ),
// // //       ),
// // //     );
// // //   }

// // //   Widget _buildFactsCard(Map<String, dynamic> profile) {
// // //     final int? selectedCourseId = widget.courseId;
// // //     final List<dynamic> courses =
// // //         profile['courses'] is List ? profile['courses'] as List : <dynamic>[];

// // //     dynamic selectedCourse;
// // //     if (selectedCourseId != null) {
// // //       for (final dynamic course in courses) {
// // //         if (course is Map && _toInt(course['course_id']) == selectedCourseId) {
// // //           selectedCourse = course;
// // //           break;
// // //         }
// // //       }
// // //     }

// // //     return _card(
// // //       child: Column(
// // //         crossAxisAlignment: CrossAxisAlignment.start,
// // //         children: [
// // //           _sectionTitle(Icons.badge_outlined, 'Tutor details'),
// // //           const SizedBox(height: 12),
// // //           _factRow(
// // //             Icons.school_outlined,
// // //             'Qualification',
// // //             _text(profile['qualification']),
// // //           ),
// // //           _factRow(
// // //             Icons.workspace_premium_outlined,
// // //             'Experience',
// // //             profile['experience'] == null
// // //                 ? 'Not provided'
// // //                 : '${_toInt(profile['experience'])} year(s)',
// // //           ),
// // //           _factRow(
// // //             Icons.payments_outlined,
// // //             selectedCourse != null
// // //                 ? 'Hourly fee (${_text(selectedCourse['course_title'], 'this course')})'
// // //                 : 'Hourly fee',
// // //             _formatFee(selectedCourse?['hourly_rate']),
// // //             valueColor: primaryColor,
// // //           ),
// // //           _factRow(
// // //             Icons.star_border_rounded,
// // //             selectedCourseId != null
// // //                 ? 'Rating for this course'
// // //                 : 'Average rating',
// // //             selectedCourseId != null
// // //                 ? (_toInt(profile['selected_course_total_reviews']) == 0
// // //                     ? 'No reviews yet'
// // //                     : '${_toDouble(profile['selected_course_rating']).toStringAsFixed(1)} '
// // //                         '(${_toInt(profile['selected_course_total_reviews'])} reviews)')
// // //                 : (_toInt(profile['total_reviews']) == 0
// // //                     ? 'No reviews yet'
// // //                     : '${_toDouble(profile['average_rating']).toStringAsFixed(1)} '
// // //                         '(${_toInt(profile['total_reviews'])} reviews)'),
// // //           ),
// // //           _factRow(
// // //             Icons.location_on_outlined,
// // //             'Location',
// // //             _text(profile['location'], 'Location unavailable'),
// // //           ),
// // //           _factRow(
// // //             Icons.groups_outlined,
// // //             'Teaching mode',
// // //             _text(profile['teaching_mode']),
// // //           ),
// // //           if (selectedCourse != null) ...[
// // //             _factRow(
// // //               Icons.account_balance_outlined,
// // //               'Institute (this course)',
// // //               _text(selectedCourse['institute']),
// // //             ),
// // //             _factRow(
// // //               Icons.grade_outlined,
// // //               'Grade (this course)',
// // //               _text(selectedCourse['grade']),
// // //             ),
// // //           ],
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   Widget _factRow(
// // //     IconData icon,
// // //     String label,
// // //     String value, {
// // //     Color? valueColor,
// // //   }) {
// // //     return Padding(
// // //       padding: const EdgeInsets.only(bottom: 9),
// // //       child: Row(
// // //         crossAxisAlignment: CrossAxisAlignment.start,
// // //         children: [
// // //           Icon(icon, size: 15, color: const Color(0xFF90A4AE)),
// // //           const SizedBox(width: 9),
// // //           Expanded(
// // //             flex: 4,
// // //             child: Text(
// // //               label,
// // //               style: const TextStyle(
// // //                 fontSize: 11.5,
// // //                 color: Color(0xFF78909C),
// // //                 fontWeight: FontWeight.w600,
// // //               ),
// // //             ),
// // //           ),
// // //           Expanded(
// // //             flex: 6,
// // //             child: Text(
// // //               value,
// // //               style: TextStyle(
// // //                 fontSize: 11.5,
// // //                 fontWeight: FontWeight.w700,
// // //                 color: valueColor ?? CompareColors.text,
// // //               ),
// // //             ),
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   Widget _buildCoursesCard(List<dynamic> courses) {
// // //     return _card(
// // //       child: Column(
// // //         crossAxisAlignment: CrossAxisAlignment.start,
// // //         children: [
// // //           _sectionTitle(Icons.menu_book_outlined, 'Courses & hourly fees'),
// // //           const SizedBox(height: 10),
// // //           for (final dynamic item in courses)
// // //             if (item is Map)
// // //               Container(
// // //                 margin: const EdgeInsets.only(bottom: 8),
// // //                 padding: const EdgeInsets.all(10),
// // //                 decoration: BoxDecoration(
// // //                   color: const Color(0xFFF7FAFA),
// // //                   borderRadius: BorderRadius.circular(10),
// // //                   border: Border.all(color: const Color(0xFFE8EEEE)),
// // //                 ),
// // //                 child: Column(
// // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // //                   children: [
// // //                     Row(
// // //                       children: [
// // //                         Expanded(
// // //                           child: Text(
// // //                             _text(item['course_title'], 'Course'),
// // //                             style: const TextStyle(
// // //                               fontSize: 12.5,
// // //                               fontWeight: FontWeight.bold,
// // //                               color: CompareColors.text,
// // //                             ),
// // //                           ),
// // //                         ),
// // //                         const SizedBox(width: 8),
// // //                         Text(
// // //                           _formatFee(item['hourly_rate']),
// // //                           style: const TextStyle(
// // //                             fontSize: 12,
// // //                             fontWeight: FontWeight.bold,
// // //                             color: primaryColor,
// // //                           ),
// // //                         ),
// // //                       ],
// // //                     ),
// // //                     const SizedBox(height: 5),
// // //                     Text(
// // //                       'Grade: ${_text(item['grade'])}  •  '
// // //                       'Institute: ${_text(item['institute'])}',
// // //                       style: const TextStyle(
// // //                         fontSize: 10.5,
// // //                         color: Colors.black54,
// // //                         height: 1.35,
// // //                       ),
// // //                     ),
// // //                     if (item['lab_completed'] == true)
// // //                       const Padding(
// // //                         padding: EdgeInsets.only(top: 3),
// // //                         child: Text(
// // //                           'Lab completed',
// // //                           style: TextStyle(
// // //                             fontSize: 10.5,
// // //                             fontWeight: FontWeight.w600,
// // //                             color: Colors.green,
// // //                           ),
// // //                         ),
// // //                       ),
// // //                   ],
// // //                 ),
// // //               ),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   Widget _buildPreviousTeachersCard(List<dynamic> teachers) {
// // //     return _card(
// // //       child: Column(
// // //         crossAxisAlignment: CrossAxisAlignment.start,
// // //         children: [
// // //           _sectionTitle(
// // //               Icons.person_search_outlined, 'Previously studied under'),
// // //           const SizedBox(height: 10),
// // //           for (final dynamic item in teachers)
// // //             if (item is Map)
// // //               Container(
// // //                 width: double.infinity,
// // //                 margin: const EdgeInsets.only(bottom: 7),
// // //                 padding: const EdgeInsets.all(10),
// // //                 decoration: BoxDecoration(
// // //                   color: const Color(0xFFF7FAFA),
// // //                   borderRadius: BorderRadius.circular(10),
// // //                 ),
// // //                 child: Column(
// // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // //                   children: [
// // //                     Text(
// // //                       _text(item['teacher_name'], 'Teacher'),
// // //                       style: const TextStyle(
// // //                         fontSize: 12,
// // //                         fontWeight: FontWeight.bold,
// // //                       ),
// // //                     ),
// // //                     const SizedBox(height: 3),
// // //                     Text(
// // //                       'Institute: ${_text(item['institute'])}'
// // //                       '${item['study_year'] == null ? '' : '  •  Year: ${_toInt(item['study_year'])}'}',
// // //                       style: const TextStyle(
// // //                         fontSize: 10.5,
// // //                         color: Colors.black54,
// // //                       ),
// // //                     ),
// // //                     if (_text(item['description'], '').isNotEmpty)
// // //                       Padding(
// // //                         padding: const EdgeInsets.only(top: 3),
// // //                         child: Text(
// // //                           _text(item['description']),
// // //                           style: const TextStyle(
// // //                             fontSize: 10.5,
// // //                             color: Colors.black54,
// // //                             height: 1.35,
// // //                           ),
// // //                         ),
// // //                       ),
// // //                   ],
// // //                 ),
// // //               ),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   Widget _buildLanguagesCard(List<dynamic> languages) {
// // //     final Set<String> names = <String>{};

// // //     for (final dynamic item in languages) {
// // //       if (item is Map) {
// // //         final String name = _text(item['language_name'], '');

// // //         if (name.isNotEmpty) names.add(name);
// // //       }
// // //     }

// // //     if (names.isEmpty) return const SizedBox.shrink();

// // //     return _card(
// // //       child: Column(
// // //         crossAxisAlignment: CrossAxisAlignment.start,
// // //         children: [
// // //           _sectionTitle(Icons.code, 'Programming languages'),
// // //           const SizedBox(height: 10),
// // //           Wrap(
// // //             spacing: 7,
// // //             runSpacing: 7,
// // //             children: [
// // //               for (final String name in names)
// // //                 Container(
// // //                   padding: const EdgeInsets.symmetric(
// // //                     horizontal: 11,
// // //                     vertical: 6,
// // //                   ),
// // //                   decoration: BoxDecoration(
// // //                     color: Colors.deepPurple.shade50,
// // //                     borderRadius: BorderRadius.circular(20),
// // //                   ),
// // //                   child: Text(
// // //                     name,
// // //                     style: TextStyle(
// // //                       fontSize: 11,
// // //                       fontWeight: FontWeight.w600,
// // //                       color: Colors.deepPurple.shade700,
// // //                     ),
// // //                   ),
// // //                 ),
// // //             ],
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   Widget _buildReviewsCard(List<dynamic> reviews) {
// // //     return _card(
// // //       child: Column(
// // //         crossAxisAlignment: CrossAxisAlignment.start,
// // //         children: [
// // //           _sectionTitle(Icons.rate_review_outlined, 'Student reviews'),
// // //           const SizedBox(height: 10),
// // //           for (final dynamic item in reviews)
// // //             if (item is Map)
// // //               Container(
// // //                 width: double.infinity,
// // //                 margin: const EdgeInsets.only(bottom: 8),
// // //                 padding: const EdgeInsets.all(10),
// // //                 decoration: BoxDecoration(
// // //                   color: const Color(0xFFF7FAFA),
// // //                   borderRadius: BorderRadius.circular(10),
// // //                 ),
// // //                 child: Column(
// // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // //                   children: [
// // //                     Row(
// // //                       children: [
// // //                         Row(
// // //                           children: [
// // //                             for (int i = 1; i <= 5; i++)
// // //                               Icon(
// // //                                 i <= _toInt(item['rating'])
// // //                                     ? Icons.star_rounded
// // //                                     : Icons.star_border_rounded,
// // //                                 size: 13,
// // //                                 color: Colors.amber,
// // //                               ),
// // //                           ],
// // //                         ),
// // //                         const Spacer(),
// // //                         Text(
// // //                           _formatDate(item['feedback_date']),
// // //                           style: const TextStyle(
// // //                             fontSize: 9.5,
// // //                             color: Color(0xFF90A4AE),
// // //                           ),
// // //                         ),
// // //                       ],
// // //                     ),
// // //                     const SizedBox(height: 4),
// // //                     Text(
// // //                       _text(item['comment'], ''),
// // //                       style: const TextStyle(
// // //                         fontSize: 11.5,
// // //                         height: 1.4,
// // //                         color: Colors.black87,
// // //                       ),
// // //                     ),
// // //                   ],
// // //                 ),
// // //               ),
// // //         ],
// // //       ),
// // //     );
// // //   }
// // // }