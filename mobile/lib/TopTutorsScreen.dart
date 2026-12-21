import 'package:flutter/material.dart';
import 'package:house_of_tutor/FavouriteTutorWidgets.dart';
import 'package:house_of_tutor/StudentFindTutor.dart';
import 'package:house_of_tutor/StudentFindNonVisitingTutor.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/auth_store.dart';

class TopTutorsScreen extends StatefulWidget {
  const TopTutorsScreen({
    super.key,
    required this.courseId,
    required this.courseName,
    required this.isEnrolled,
    this.planKey,
    this.planType,
    this.planWeeks,
    this.planClassesPerWeek,
    this.userLat,
    this.userLng,
  });

  final int courseId;
  final String courseName;
  final bool isEnrolled;
  final String? planKey;
  final String? planType;
  final int? planWeeks;
  final int? planClassesPerWeek;
  final double? userLat;
  final double? userLng;

  @override
  State<TopTutorsScreen> createState() => _TopTutorsScreenState();
}

class _TopTutorsScreenState extends State<TopTutorsScreen> {
  static const Color _teal = Color(0xFF1E8E7E);
  static const Color _ink = Color(0xFF172033);
  static const Color _muted = Color(0xFF64748B);

  List<Map<String, dynamic>> _tutors = [];
  Map<String, dynamic> _meta = {};
  bool _loading = true;
  bool _enrolled = false;
  int? _selectingTutorId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _enrolled = widget.isEnrolled;
    _loadTutors();
  }

  dynamic _value(Map data, List<String> keys, [dynamic fallback]) {
    for (final key in keys) {
      if (data[key] != null) return data[key];
    }
    return fallback;
  }

  String _initial(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? 'T' : text.substring(0, 1).toUpperCase();
  }

  int _int(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  double _double(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  Future<void> _loadTutors() async {
    if (widget.courseId <= 0) {
      setState(() {
        _loading = false;
        _error = 'Course information is missing.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final response = await ApiClient.get(
        '/api/Student/top-tutors?courseId=${widget.courseId}',
      );
      final decoded = await ApiClient.decodeJson(response);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          ApiClient.messageFromBody(response.body) ??
              'Unable to load tutor recommendations.',
        );
      }
      if (decoded is! Map) {
        throw Exception('The server returned an invalid tutor response.');
      }

      final rawTutors = decoded['tutors'] ?? decoded['Tutors'];
      final rows = rawTutors is List
          ? rawTutors.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList()
          : <Map<String, dynamic>>[];

      if (!mounted) return;
      setState(() {
        _tutors = rows;
        _meta = Map<String, dynamic>.from(decoded);
        final isEnrolled = decoded['is_enrolled'] ?? decoded['IsEnrolled'];
        if (isEnrolled is bool) _enrolled = isEnrolled;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _tutors = [];
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  bool _isNonVisiting(Map<String, dynamic> tutor) {
    final mode = _value(tutor, ['teaching_mode', 'TeachingMode'], '')
        .toString()
        .toLowerCase()
        .replaceAll(RegExp(r'[\s_-]'), '');
    return mode == 'nonvisiting';
  }

  Future<Map<String, double>?> _location() async {
    if (widget.userLat != null && widget.userLng != null) {
      return {'lat': widget.userLat!, 'lng': widget.userLng!};
    }
    await AuthStore.instance.hydrate();
    final lat = AuthStore.instance.lastLat;
    final lng = AuthStore.instance.lastLng;
    if (lat == null || lng == null) return null;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
    return {'lat': lat, 'lng': lng};
  }

  Future<void> _selectTutor(Map<String, dynamic> tutor) async {
    final tutorId = _int(_value(tutor, ['tutor_id', 'TutorId', 'tutorId']));
    if (tutorId <= 0 || _selectingTutorId != null) return;

    final nonVisiting = _isNonVisiting(tutor);
    final location = nonVisiting ? null : await _location();
    if (!nonVisiting && location == null) {
      _message('Enable or update your location before choosing a visiting tutor.', error: true);
      return;
    }

    final alreadyEnrolled = _enrolled ||
        _meta['is_enrolled'] == true || _meta['IsEnrolled'] == true;
    final planKey = widget.planKey?.toLowerCase();
    if (!alreadyEnrolled && !['normal', 'fast8', 'fast4'].contains(planKey)) {
      _message('Choose a course plan before selecting a tutor.', error: true);
      return;
    }

    setState(() => _selectingTutorId = tutorId);
    try {
      var newlyEnrolled = false;
      if (!alreadyEnrolled) {
        final response = await ApiClient.post(
          '/api/Student/add-courses',
          {
            'courseIds': [widget.courseId],
            'planKey': planKey,
          },
        );
        if (response.statusCode >= 200 && response.statusCode < 300) {
          newlyEnrolled = true;
          if (mounted) setState(() => _enrolled = true);
        } else if (response.statusCode == 409) {
          // A duplicate enrollment is already the target state for this flow.
          if (mounted) setState(() => _enrolled = true);
        } else {
          throw Exception(
            ApiClient.messageFromBody(response.body) ??
                'Unable to enroll in this course.',
          );
        }
      }

      if (newlyEnrolled && mounted) {
        final continueToSearch = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Course enrolled'),
            content: Text(
              'Your course plan is saved. Continue to choose an available schedule with ${_value(tutor, ['tutor_name', 'TutorName'], 'this tutor')}?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Later'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Continue'),
              ),
            ],
          ),
        );
        if (continueToSearch != true || !mounted) return;
      }

      if (!mounted) return;
      final name = _value(tutor, ['tutor_name', 'TutorName'], 'Tutor').toString();
      final Widget destination = nonVisiting
          ? StudentFindTutorNonVisiting(
              courseId: widget.courseId,
              courseName: widget.courseName,
              recommendedTutorId: tutorId,
            )
          : StudentFindTutor(
              courseId: widget.courseId,
              courseName: widget.courseName,
              userLat: location!['lat'],
              userLng: location!['lng'],
              recommendedTutorId: tutorId,
            );

      Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => destination),
      );
      _message('Showing ${name} first in tutor search results.');
    } catch (error) {
      if (mounted) {
        _message(error.toString().replaceFirst('Exception: ', ''), error: true);
      }
    } finally {
      if (mounted) setState(() => _selectingTutorId = null);
    }
  }

  void _message(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          backgroundColor: error ? Colors.red.shade700 : _teal,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _showProfile(Map<String, dynamic> tutor) {
    final previous = _value(tutor, ['previous_teachers', 'PreviousTeachers'], []);
    final languages = _value(tutor, ['programming_languages', 'ProgrammingLanguages'], []);
    final previousTeachers = previous is List ? previous.whereType<Map>().toList() : <Map>[];
    final programmingLanguages = languages is List ? languages.whereType<Map>().toList() : <Map>[];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => DraggableScrollableSheet(
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (context, controller) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.all(20),
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              CircleAvatar(
                radius: 42,
                backgroundColor: const Color(0xFFE8F5F2),
                child: Text(
                  _initial(_value(tutor, ['tutor_name', 'TutorName'], 'T')),
                  style: const TextStyle(color: _teal, fontSize: 25, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _value(tutor, ['tutor_name', 'TutorName'], 'Tutor').toString(),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _ink),
              ),
              const SizedBox(height: 6),
              Text(
                'Rank #${_value(tutor, ['rank', 'Rank'], '—')} · ${_value(tutor, ['teaching_mode', 'TeachingMode'], 'Tutor')}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted),
              ),
              const SizedBox(height: 15),
              _profileValue('Institute', _value(tutor, ['institute', 'Institute'])),
              _profileValue('Qualification', _value(tutor, ['qualification', 'Qualification'])),
              _profileValue('Experience', _value(tutor, ['experience', 'Experience']) == null ? null : '${_value(tutor, ['experience', 'Experience'])} years'),
              _profileValue('Course grade', _value(tutor, ['grade', 'Grade'])),
              _profileValue('Location', _value(tutor, ['location', 'Location'])),
              _profileValue('Lab', _value(tutor, ['lab_completed', 'LabCompleted']) == null ? null : (_value(tutor, ['lab_completed', 'LabCompleted']) == true ? 'Completed' : 'Not completed')),
              const SizedBox(height: 14),
              const Text('Previous teachers', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              if (previousTeachers.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('No previous teacher information provided.', style: TextStyle(color: _muted)),
                )
              else
                ...previousTeachers.map((teacher) => Card(
                      color: const Color(0xFFF8FAFC),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_value(teacher, ['teacher_name', 'TeacherName'], 'Teacher').toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
                            Text([_value(teacher, ['institute', 'Institute']), _value(teacher, ['study_year', 'StudyYear'])].where((v) => v != null && v.toString().trim().isNotEmpty).join(' · '), style: const TextStyle(color: _muted)),
                            if (_value(teacher, ['description', 'Description']) != null) Text(_value(teacher, ['description', 'Description']).toString()),
                          ],
                        ),
                      ),
                    )),
              if (programmingLanguages.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text('Programming languages', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: programmingLanguages.map((language) => Chip(
                    label: Text(_value(language, ['language_name', 'LanguageName'], 'Language').toString()),
                    backgroundColor: const Color(0xFFE8F5F2),
                  )).toList(),
                ),
              ],
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _selectingTutorId == null
                    ? () {
                        Navigator.pop(sheetContext);
                        _selectTutor(tutor);
                      }
                    : null,
                icon: const Icon(Icons.how_to_reg_rounded),
                label: Text(_enrolled ? 'Select this tutor' : 'Enroll & select tutor'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _profileValue(String label, dynamic value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 105, child: Text(label, style: const TextStyle(color: _muted))),
            Expanded(child: Text(value == null || value.toString().trim().isEmpty ? 'Not provided' : value.toString(), style: const TextStyle(color: _ink, fontWeight: FontWeight.w600))),
          ],
        ),
      );

  Widget _tutorCard(Map<String, dynamic> tutor, int index) {
    final tutorId = _int(_value(tutor, ['tutor_id', 'TutorId', 'tutorId']));
    final rating = _double(_value(tutor, ['average_rating', 'AverageRating'], 0));
    final count = _int(_value(tutor, ['total_feedback', 'total_reviews', 'TotalFeedback'], 0));
    final name = _value(tutor, ['tutor_name', 'TutorName'], 'Tutor').toString();
    final isSelecting = _selectingTutorId == tutorId;

    return Container(
      margin: const EdgeInsets.only(bottom: 13),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE7EDF2)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(.035), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: Color(0xFFE8F5F2), shape: BoxShape.circle),
                child: Text('#${_value(tutor, ['rank', 'Rank'], index + 1)}', style: const TextStyle(color: _teal, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 11),
              CircleAvatar(
                radius: 29,
                backgroundColor: const Color(0xFFE8F5F2),
                child: Text(name.trim().isEmpty ? 'T' : name.trim()[0].toUpperCase(), style: const TextStyle(color: _teal, fontSize: 19, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _ink)),
                    const SizedBox(height: 4),
                    Text(_value(tutor, ['teaching_mode', 'TeachingMode'], 'Tutor').toString(), style: const TextStyle(color: _muted, fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(width: 5),
              Column(
                children: [
                  const Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 21),
                  Text(count > 0 ? rating.toStringAsFixed(1) : 'New', style: const TextStyle(fontWeight: FontWeight.bold, color: _ink)),
                ],
              ),
              // FAVOURITE TUTORS: save / remove this tutor from the
              // student's favourite list (heart icon).
              FavouriteHeartButton(
                key: ValueKey('favourite-heart-$tutorId'),
                tutorId: tutorId > 0 ? tutorId : null,
                tutorName: name,
                iconSize: 22,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              count > 0 ? '$count student feedback entr${count == 1 ? 'y' : 'ies'}' : 'No course feedback yet',
              style: const TextStyle(fontSize: 11, color: _muted),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: OutlinedButton.icon(onPressed: () => _showProfile(tutor), icon: const Icon(Icons.person_outline_rounded), label: const Text('View profile'))),
              const SizedBox(width: 9),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _selectingTutorId != null ? null : () => _selectTutor(tutor),
                  icon: isSelecting ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.how_to_reg_rounded, size: 18),
                  label: Text(_enrolled ? 'Select' : 'Enroll & select'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final available = _int(_meta['total_eligible_tutors'] ?? _meta['totalEligibleTutors']);
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Top 5 Tutors', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            Text(widget.courseName, style: const TextStyle(fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
        backgroundColor: Colors.white,
        foregroundColor: _ink,
        elevation: 0,
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.star_rounded, color: Color(0xFFF59E0B)),
                SizedBox(width: 9),
                Expanded(child: Text('Ranked by student feedback. Only active tutors teaching this course are shown; tutors with no course feedback appear after rated tutors.', style: TextStyle(color: _muted, height: 1.35, fontSize: 12))),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: _teal))
                : RefreshIndicator(
                    color: _teal,
                    onRefresh: _loadTutors,
                    child: _tutors.isNotEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Text(
                                  '${_tutors.length} tutor${_tutors.length == 1 ? '' : 's'} shown${_tutors.length < 5 ? ' · fewer than five available' : ''}${available > 0 ? ' of $available eligible' : ''}',
                                  style: const TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ),
                              ...List.generate(_tutors.length, (index) => _tutorCard(_tutors[index], index)),
                            ],
                          )
                        : ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              const SizedBox(height: 70),
                              Icon(_error == null ? Icons.person_search_rounded : Icons.cloud_off_rounded, size: 52, color: Colors.grey.shade400),
                              const SizedBox(height: 12),
                              Center(child: Text(_error == null ? 'No eligible tutors' : 'Unable to load tutors', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: _ink))),
                              Padding(
                                padding: const EdgeInsets.all(20),
                                child: Text(_error ?? 'No eligible tutors are currently teaching this course.', textAlign: TextAlign.center, style: const TextStyle(color: _muted)),
                              ),
                              if (_error != null)
                                Center(child: OutlinedButton.icon(onPressed: _loadTutors, icon: const Icon(Icons.refresh), label: const Text('Try again'))),
                            ],
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}
































// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/StudentFindTutor.dart';
// import 'package:house_of_tutor/StudentFindNonVisitingTutor.dart';
// import 'package:house_of_tutor/services/api_client.dart';
// import 'package:house_of_tutor/services/auth_store.dart';

// class TopTutorsScreen extends StatefulWidget {
//   const TopTutorsScreen({
//     super.key,
//     required this.courseId,
//     required this.courseName,
//     required this.isEnrolled,
//     this.planKey,
//     this.planType,
//     this.planWeeks,
//     this.planClassesPerWeek,
//     this.userLat,
//     this.userLng,
//   });

//   final int courseId;
//   final String courseName;
//   final bool isEnrolled;
//   final String? planKey;
//   final String? planType;
//   final int? planWeeks;
//   final int? planClassesPerWeek;
//   final double? userLat;
//   final double? userLng;

//   @override
//   State<TopTutorsScreen> createState() => _TopTutorsScreenState();
// }

// class _TopTutorsScreenState extends State<TopTutorsScreen> {
//   static const Color _teal = Color(0xFF1E8E7E);
//   static const Color _ink = Color(0xFF172033);
//   static const Color _muted = Color(0xFF64748B);

//   List<Map<String, dynamic>> _tutors = [];
//   Map<String, dynamic> _meta = {};
//   bool _loading = true;
//   bool _enrolled = false;
//   int? _selectingTutorId;
//   String? _error;

//   @override
//   void initState() {
//     super.initState();
//     _enrolled = widget.isEnrolled;
//     _loadTutors();
//   }

//   dynamic _value(Map data, List<String> keys, [dynamic fallback]) {
//     for (final key in keys) {
//       if (data[key] != null) return data[key];
//     }
//     return fallback;
//   }

//   String _initial(dynamic value) {
//     final text = value?.toString().trim() ?? '';
//     return text.isEmpty ? 'T' : text.substring(0, 1).toUpperCase();
//   }

//   int _int(dynamic value) {
//     if (value is int) return value;
//     if (value is num) return value.toInt();
//     return int.tryParse(value?.toString() ?? '') ?? 0;
//   }

//   double _double(dynamic value) {
//     if (value is num) return value.toDouble();
//     return double.tryParse(value?.toString() ?? '') ?? 0;
//   }

//   Future<void> _loadTutors() async {
//     if (widget.courseId <= 0) {
//       setState(() {
//         _loading = false;
//         _error = 'Course information is missing.';
//       });
//       return;
//     }

//     setState(() {
//       _loading = true;
//       _error = null;
//     });

//     try {
//       final response = await ApiClient.get(
//         '/api/Student/top-tutors?courseId=${widget.courseId}',
//       );
//       final decoded = await ApiClient.decodeJson(response);
//       if (response.statusCode < 200 || response.statusCode >= 300) {
//         throw Exception(
//           ApiClient.messageFromBody(response.body) ??
//               'Unable to load tutor recommendations.',
//         );
//       }
//       if (decoded is! Map) {
//         throw Exception('The server returned an invalid tutor response.');
//       }

//       final rawTutors = decoded['tutors'] ?? decoded['Tutors'];
//       final rows = rawTutors is List
//           ? rawTutors.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList()
//           : <Map<String, dynamic>>[];

//       if (!mounted) return;
//       setState(() {
//         _tutors = rows;
//         _meta = Map<String, dynamic>.from(decoded);
//         final isEnrolled = decoded['is_enrolled'] ?? decoded['IsEnrolled'];
//         if (isEnrolled is bool) _enrolled = isEnrolled;
//         _loading = false;
//       });
//     } catch (error) {
//       if (!mounted) return;
//       setState(() {
//         _tutors = [];
//         _loading = false;
//         _error = error.toString().replaceFirst('Exception: ', '');
//       });
//     }
//   }

//   bool _isNonVisiting(Map<String, dynamic> tutor) {
//     final mode = _value(tutor, ['teaching_mode', 'TeachingMode'], '')
//         .toString()
//         .toLowerCase()
//         .replaceAll(RegExp(r'[\s_-]'), '');
//     return mode == 'nonvisiting';
//   }

//   Future<Map<String, double>?> _location() async {
//     if (widget.userLat != null && widget.userLng != null) {
//       return {'lat': widget.userLat!, 'lng': widget.userLng!};
//     }
//     await AuthStore.instance.hydrate();
//     final lat = AuthStore.instance.lastLat;
//     final lng = AuthStore.instance.lastLng;
//     if (lat == null || lng == null) return null;
//     if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
//     return {'lat': lat, 'lng': lng};
//   }

//   Future<void> _selectTutor(Map<String, dynamic> tutor) async {
//     final tutorId = _int(_value(tutor, ['tutor_id', 'TutorId', 'tutorId']));
//     if (tutorId <= 0 || _selectingTutorId != null) return;

//     final nonVisiting = _isNonVisiting(tutor);
//     final location = nonVisiting ? null : await _location();
//     if (!nonVisiting && location == null) {
//       _message('Enable or update your location before choosing a visiting tutor.', error: true);
//       return;
//     }

//     final alreadyEnrolled = _enrolled ||
//         _meta['is_enrolled'] == true || _meta['IsEnrolled'] == true;
//     final planKey = widget.planKey?.toLowerCase();
//     if (!alreadyEnrolled && !['normal', 'fast8', 'fast4'].contains(planKey)) {
//       _message('Choose a course plan before selecting a tutor.', error: true);
//       return;
//     }

//     setState(() => _selectingTutorId = tutorId);
//     try {
//       var newlyEnrolled = false;
//       if (!alreadyEnrolled) {
//         final response = await ApiClient.post(
//           '/api/Student/add-courses',
//           {
//             'courseIds': [widget.courseId],
//             'planKey': planKey,
//           },
//         );
//         if (response.statusCode >= 200 && response.statusCode < 300) {
//           newlyEnrolled = true;
//           if (mounted) setState(() => _enrolled = true);
//         } else if (response.statusCode == 409) {
//           // A duplicate enrollment is already the target state for this flow.
//           if (mounted) setState(() => _enrolled = true);
//         } else {
//           throw Exception(
//             ApiClient.messageFromBody(response.body) ??
//                 'Unable to enroll in this course.',
//           );
//         }
//       }

//       if (newlyEnrolled && mounted) {
//         final continueToSearch = await showDialog<bool>(
//           context: context,
//           builder: (dialogContext) => AlertDialog(
//             title: const Text('Course enrolled'),
//             content: Text(
//               'Your course plan is saved. Continue to choose an available schedule with ${_value(tutor, ['tutor_name', 'TutorName'], 'this tutor')}?',
//             ),
//             actions: [
//               TextButton(
//                 onPressed: () => Navigator.pop(dialogContext, false),
//                 child: const Text('Later'),
//               ),
//               ElevatedButton(
//                 onPressed: () => Navigator.pop(dialogContext, true),
//                 child: const Text('Continue'),
//               ),
//             ],
//           ),
//         );
//         if (continueToSearch != true || !mounted) return;
//       }

//       if (!mounted) return;
//       final name = _value(tutor, ['tutor_name', 'TutorName'], 'Tutor').toString();
//       final Widget destination = nonVisiting
//           ? StudentFindTutorNonVisiting(
//               courseId: widget.courseId,
//               courseName: widget.courseName,
//               recommendedTutorId: tutorId,
//             )
//           : StudentFindTutor(
//               courseId: widget.courseId,
//               courseName: widget.courseName,
//               userLat: location!['lat'],
//               userLng: location!['lng'],
//               recommendedTutorId: tutorId,
//             );

//       Navigator.of(context).push<void>(
//         MaterialPageRoute(builder: (_) => destination),
//       );
//       _message('Showing ${name} first in tutor search results.');
//     } catch (error) {
//       if (mounted) {
//         _message(error.toString().replaceFirst('Exception: ', ''), error: true);
//       }
//     } finally {
//       if (mounted) setState(() => _selectingTutorId = null);
//     }
//   }

//   void _message(String text, {bool error = false}) {
//     if (!mounted) return;
//     ScaffoldMessenger.of(context)
//       ..hideCurrentSnackBar()
//       ..showSnackBar(
//         SnackBar(
//           content: Text(text),
//           backgroundColor: error ? Colors.red.shade700 : _teal,
//           behavior: SnackBarBehavior.floating,
//         ),
//       );
//   }

//   void _showProfile(Map<String, dynamic> tutor) {
//     final previous = _value(tutor, ['previous_teachers', 'PreviousTeachers'], []);
//     final languages = _value(tutor, ['programming_languages', 'ProgrammingLanguages'], []);
//     final previousTeachers = previous is List ? previous.whereType<Map>().toList() : <Map>[];
//     final programmingLanguages = languages is List ? languages.whereType<Map>().toList() : <Map>[];

//     showModalBottomSheet<void>(
//       context: context,
//       isScrollControlled: true,
//       backgroundColor: Colors.transparent,
//       builder: (sheetContext) => DraggableScrollableSheet(
//         initialChildSize: 0.78,
//         minChildSize: 0.45,
//         maxChildSize: 0.94,
//         builder: (context, controller) => Container(
//           decoration: const BoxDecoration(
//             color: Colors.white,
//             borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
//           ),
//           child: ListView(
//             controller: controller,
//             padding: const EdgeInsets.all(20),
//             children: [
//               Center(
//                 child: Container(
//                   width: 42,
//                   height: 5,
//                   decoration: BoxDecoration(
//                     color: Colors.grey.shade300,
//                     borderRadius: BorderRadius.circular(8),
//                   ),
//                 ),
//               ),
//               const SizedBox(height: 18),
//               CircleAvatar(
//                 radius: 42,
//                 backgroundColor: const Color(0xFFE8F5F2),
//                 child: Text(
//                   _initial(_value(tutor, ['tutor_name', 'TutorName'], 'T')),
//                   style: const TextStyle(color: _teal, fontSize: 25, fontWeight: FontWeight.bold),
//                 ),
//               ),
//               const SizedBox(height: 10),
//               Text(
//                 _value(tutor, ['tutor_name', 'TutorName'], 'Tutor').toString(),
//                 textAlign: TextAlign.center,
//                 style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _ink),
//               ),
//               const SizedBox(height: 6),
//               Text(
//                 'Rank #${_value(tutor, ['rank', 'Rank'], '—')} · ${_value(tutor, ['teaching_mode', 'TeachingMode'], 'Tutor')}',
//                 textAlign: TextAlign.center,
//                 style: const TextStyle(color: _muted),
//               ),
//               const SizedBox(height: 15),
//               _profileValue('Institute', _value(tutor, ['institute', 'Institute'])),
//               _profileValue('Qualification', _value(tutor, ['qualification', 'Qualification'])),
//               _profileValue('Experience', _value(tutor, ['experience', 'Experience']) == null ? null : '${_value(tutor, ['experience', 'Experience'])} years'),
//               _profileValue('Course grade', _value(tutor, ['grade', 'Grade'])),
//               _profileValue('Location', _value(tutor, ['location', 'Location'])),
//               _profileValue('Lab', _value(tutor, ['lab_completed', 'LabCompleted']) == null ? null : (_value(tutor, ['lab_completed', 'LabCompleted']) == true ? 'Completed' : 'Not completed')),
//               const SizedBox(height: 14),
//               const Text('Previous teachers', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
//               if (previousTeachers.isEmpty)
//                 const Padding(
//                   padding: EdgeInsets.only(top: 8),
//                   child: Text('No previous teacher information provided.', style: TextStyle(color: _muted)),
//                 )
//               else
//                 ...previousTeachers.map((teacher) => Card(
//                       color: const Color(0xFFF8FAFC),
//                       child: Padding(
//                         padding: const EdgeInsets.all(12),
//                         child: Column(
//                           crossAxisAlignment: CrossAxisAlignment.start,
//                           children: [
//                             Text(_value(teacher, ['teacher_name', 'TeacherName'], 'Teacher').toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
//                             Text([_value(teacher, ['institute', 'Institute']), _value(teacher, ['study_year', 'StudyYear'])].where((v) => v != null && v.toString().trim().isNotEmpty).join(' · '), style: const TextStyle(color: _muted)),
//                             if (_value(teacher, ['description', 'Description']) != null) Text(_value(teacher, ['description', 'Description']).toString()),
//                           ],
//                         ),
//                       ),
//                     )),
//               if (programmingLanguages.isNotEmpty) ...[
//                 const SizedBox(height: 14),
//                 const Text('Programming languages', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
//                 const SizedBox(height: 8),
//                 Wrap(
//                   spacing: 8,
//                   runSpacing: 8,
//                   children: programmingLanguages.map((language) => Chip(
//                     label: Text(_value(language, ['language_name', 'LanguageName'], 'Language').toString()),
//                     backgroundColor: const Color(0xFFE8F5F2),
//                   )).toList(),
//                 ),
//               ],
//               const SizedBox(height: 18),
//               FilledButton.icon(
//                 onPressed: _selectingTutorId == null
//                     ? () {
//                         Navigator.pop(sheetContext);
//                         _selectTutor(tutor);
//                       }
//                     : null,
//                 icon: const Icon(Icons.how_to_reg_rounded),
//                 label: Text(_enrolled ? 'Select this tutor' : 'Enroll & select tutor'),
//               ),
//             ],
//           ),
//         ),
//       ),
//     );
//   }

//   Widget _profileValue(String label, dynamic value) => Padding(
//         padding: const EdgeInsets.symmetric(vertical: 5),
//         child: Row(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             SizedBox(width: 105, child: Text(label, style: const TextStyle(color: _muted))),
//             Expanded(child: Text(value == null || value.toString().trim().isEmpty ? 'Not provided' : value.toString(), style: const TextStyle(color: _ink, fontWeight: FontWeight.w600))),
//           ],
//         ),
//       );

//   Widget _tutorCard(Map<String, dynamic> tutor, int index) {
//     final tutorId = _int(_value(tutor, ['tutor_id', 'TutorId', 'tutorId']));
//     final rating = _double(_value(tutor, ['average_rating', 'AverageRating'], 0));
//     final count = _int(_value(tutor, ['total_feedback', 'total_reviews', 'TotalFeedback'], 0));
//     final name = _value(tutor, ['tutor_name', 'TutorName'], 'Tutor').toString();
//     final isSelecting = _selectingTutorId == tutorId;

//     return Container(
//       margin: const EdgeInsets.only(bottom: 13),
//       padding: const EdgeInsets.all(15),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(18),
//         border: Border.all(color: const Color(0xFFE7EDF2)),
//         boxShadow: [BoxShadow(color: Colors.black.withOpacity(.035), blurRadius: 10, offset: const Offset(0, 3))],
//       ),
//       child: Column(
//         children: [
//           Row(
//             children: [
//               Container(
//                 width: 36,
//                 height: 36,
//                 alignment: Alignment.center,
//                 decoration: const BoxDecoration(color: Color(0xFFE8F5F2), shape: BoxShape.circle),
//                 child: Text('#${_value(tutor, ['rank', 'Rank'], index + 1)}', style: const TextStyle(color: _teal, fontWeight: FontWeight.w800)),
//               ),
//               const SizedBox(width: 11),
//               CircleAvatar(
//                 radius: 29,
//                 backgroundColor: const Color(0xFFE8F5F2),
//                 child: Text(name.trim().isEmpty ? 'T' : name.trim()[0].toUpperCase(), style: const TextStyle(color: _teal, fontSize: 19, fontWeight: FontWeight.bold)),
//               ),
//               const SizedBox(width: 11),
//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _ink)),
//                     const SizedBox(height: 4),
//                     Text(_value(tutor, ['teaching_mode', 'TeachingMode'], 'Tutor').toString(), style: const TextStyle(color: _muted, fontSize: 12)),
//                   ],
//                 ),
//               ),
//               const SizedBox(width: 5),
//               Column(
//                 children: [
//                   const Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 21),
//                   Text(count > 0 ? rating.toStringAsFixed(1) : 'New', style: const TextStyle(fontWeight: FontWeight.bold, color: _ink)),
//                 ],
//               ),
//             ],
//           ),
//           const SizedBox(height: 10),
//           Align(
//             alignment: Alignment.centerLeft,
//             child: Text(
//               count > 0 ? '$count student feedback entr${count == 1 ? 'y' : 'ies'}' : 'No course feedback yet',
//               style: const TextStyle(fontSize: 11, color: _muted),
//             ),
//           ),
//           const SizedBox(height: 10),
//           Row(
//             children: [
//               Expanded(child: OutlinedButton.icon(onPressed: () => _showProfile(tutor), icon: const Icon(Icons.person_outline_rounded), label: const Text('View profile'))),
//               const SizedBox(width: 9),
//               Expanded(
//                 child: FilledButton.icon(
//                   onPressed: _selectingTutorId != null ? null : () => _selectTutor(tutor),
//                   icon: isSelecting ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.how_to_reg_rounded, size: 18),
//                   label: Text(_enrolled ? 'Select' : 'Enroll & select'),
//                 ),
//               ),
//             ],
//           ),
//         ],
//       ),
//     );
//   }

//   @override
//   Widget build(BuildContext context) {
//     final available = _int(_meta['total_eligible_tutors'] ?? _meta['totalEligibleTutors']);
//     return Scaffold(
//       backgroundColor: const Color(0xFFF7F9FC),
//       appBar: AppBar(
//         title: Column(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             const Text('Top 5 Tutors', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
//             Text(widget.courseName, style: const TextStyle(fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
//           ],
//         ),
//         backgroundColor: Colors.white,
//         foregroundColor: _ink,
//         elevation: 0,
//       ),
//       body: Column(
//         children: [
//           Container(
//             width: double.infinity,
//             margin: const EdgeInsets.fromLTRB(14, 14, 14, 8),
//             padding: const EdgeInsets.all(13),
//             decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
//             child: const Row(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Icon(Icons.star_rounded, color: Color(0xFFF59E0B)),
//                 SizedBox(width: 9),
//                 Expanded(child: Text('Ranked by student feedback. Only active tutors teaching this course are shown; tutors with no course feedback appear after rated tutors.', style: TextStyle(color: _muted, height: 1.35, fontSize: 12))),
//               ],
//             ),
//           ),
//           Expanded(
//             child: _loading
//                 ? const Center(child: CircularProgressIndicator(color: _teal))
//                 : RefreshIndicator(
//                     color: _teal,
//                     onRefresh: _loadTutors,
//                     child: _tutors.isNotEmpty
//                         ? ListView(
//                             physics: const AlwaysScrollableScrollPhysics(),
//                             padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
//                             children: [
//                               Padding(
//                                 padding: const EdgeInsets.only(bottom: 10),
//                                 child: Text(
//                                   '${_tutors.length} tutor${_tutors.length == 1 ? '' : 's'} shown${_tutors.length < 5 ? ' · fewer than five available' : ''}${available > 0 ? ' of $available eligible' : ''}',
//                                   style: const TextStyle(color: _muted, fontSize: 12, fontWeight: FontWeight.w600),
//                                 ),
//                               ),
//                               ...List.generate(_tutors.length, (index) => _tutorCard(_tutors[index], index)),
//                             ],
//                           )
//                         : ListView(
//                             physics: const AlwaysScrollableScrollPhysics(),
//                             children: [
//                               const SizedBox(height: 70),
//                               Icon(_error == null ? Icons.person_search_rounded : Icons.cloud_off_rounded, size: 52, color: Colors.grey.shade400),
//                               const SizedBox(height: 12),
//                               Center(child: Text(_error == null ? 'No eligible tutors' : 'Unable to load tutors', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: _ink))),
//                               Padding(
//                                 padding: const EdgeInsets.all(20),
//                                 child: Text(_error ?? 'No eligible tutors are currently teaching this course.', textAlign: TextAlign.center, style: const TextStyle(color: _muted)),
//                               ),
//                               if (_error != null)
//                                 Center(child: OutlinedButton.icon(onPressed: _loadTutors, icon: const Icon(Icons.refresh), label: const Text('Try again'))),
//                             ],
//                           ),
//                   ),
//           ),
//         ],
//       ),
//     );
//   }
// }
