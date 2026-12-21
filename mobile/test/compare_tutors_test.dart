import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:house_of_tutor/CompareTutorsScreen.dart';
import 'package:house_of_tutor/StudentFindTutor.dart';
import 'package:house_of_tutor/TutorMyProfile.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/auth_store.dart';
import 'package:house_of_tutor/services/compare_selection_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ------------------------------------------------------------------
/// Shared fixtures
/// ------------------------------------------------------------------

Map<String, dynamic> _tutor({
  required int id,
  required String name,
  required String qualification,
  required int experience,
  required num fee,
  required String location,
  required double rating,
  required int reviews,
  double? distanceKm,
  int? travelMinutes,
  String institute = 'NUST',
  String grade = 'A',
}) {
  return {
    'tutor_id': id,
    'tutor_name': name,
    'profile_picture_url': null,
    'qualification': qualification,
    'experience': experience,
    'hourly_rate': fee,
    'teaching_mode': 'Visiting',
    'tutor_status': 'Approved',
    'institute': institute,
    'grade': grade,
    'lab_completed': true,
    'grade_verification_status': 'Approved',
    'location': location,
    'latitude': 33.68,
    'longitude': 73.04,
    'is_location_available': true,
    'tutor_radius': 20,
    'distance_km': distanceKm,
    'straight_line_distance_km': distanceKm,
    'travel_time_minutes': travelMinutes,
    'travel_mode': 'driving',
    'travel_status': distanceKm == null ? 'routing_error' : 'ok',
    'travel_message': distanceKm == null
        ? 'Unable to calculate road travel time right now.'
        : null,
    'average_rating': rating,
    'total_reviews': reviews,
  };
}

final List<Map<String, dynamic>> _compareTutors = <Map<String, dynamic>>[
  _tutor(
    id: 1,
    name: 'Sara Khan',
    qualification: 'MSc Computer Science',
    experience: 6,
    fee: 1800,
    location: 'G-10 Markaz, Islamabad',
    rating: 4.8,
    reviews: 12,
    distanceKm: 6.4,
    travelMinutes: 18,
  ),
  _tutor(
    id: 2,
    name: 'Bilal Ahmed',
    qualification: 'BS Software Engineering',
    experience: 3,
    fee: 1200,
    location: 'H-13, Islamabad',
    rating: 4.2,
    reviews: 5,
    distanceKm: 2.1,
    travelMinutes: 8,
    institute: 'FAST',
    grade: 'A-',
  ),
  _tutor(
    id: 3,
    name: 'Usman Tariq',
    qualification: 'MPhil Computer Science',
    experience: 9,
    fee: 2400,
    location: 'Bahria Town, Rawalpindi',
    rating: 4.5,
    reviews: 21,
    distanceKm: 11.2,
    travelMinutes: 27,
    institute: 'COMSATS',
    grade: 'B+',
  ),
];

String _compareBody(List<Map<String, dynamic>> tutors) {
  return jsonEncode({
    'course_id': 1,
    'course_title': 'Programming Fundamentals',
    'has_lab_component': true,
    'minimum_required': 2,
    'maximum_allowed': 3,
    'total_tutors': tutors.length,
    'missing_tutor_ids': <int>[],
    'student_location_available': true,
    'student_location': {
      'location': 'Rawalpindi',
      'latitude': 33.6844,
      'longitude': 73.0479,
    },
    'tutors': tutors,
  });
}

Map<String, dynamic> _searchTutor(int index) {
  final Map<String, dynamic> tutor = _compareTutors[index];

  return {
    ...tutor,
    'common_slots': [
      {
        'day': 'Monday',
        'time': '10:00 - 11:00',
        'is_available': true,
      },
    ],
    'previous_teachers': <dynamic>[],
    'programming_languages': <dynamic>[],
  };
}

/// Scrolls the (lazy) tutor list until the Compare chip of [tutorId] is
/// built and visible, then returns its finder.
Future<Finder> _revealCompareChip(
  WidgetTester tester,
  int tutorId,
) async {
  final Finder chip = find.byKey(ValueKey('compare-toggle-$tutorId'));

  for (int attempt = 0; attempt < 15; attempt++) {
    if (chip.evaluate().isNotEmpty) {
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      return chip;
    }

    await tester.drag(find.byType(ListView), const Offset(0, -240));
    await tester.pumpAndSettle();
  }

  fail('Compare chip for tutor $tutorId was not found');
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AuthStore.instance.hydrate();
    CompareSelectionStore.instance.clear();
  });

  tearDown(() {
    ApiClient.testClient = null;
    CompareSelectionStore.instance.clear();
  });

  // ================================================================
  // STORE
  // ================================================================

  group('CompareSelectionStore', () {
    test('allows a maximum of 3 tutors and reports the limit', () {
      final CompareSelectionStore store = CompareSelectionStore.instance;
      store.startSession(9);

      for (int id = 1; id <= 3; id++) {
        expect(
          store.toggle(id, {'tutor_id': id, 'tutor_name': 'Tutor $id'}),
          CompareToggleResult.selected,
        );
      }

      expect(store.count, 3);
      expect(store.isFull, isTrue);
      expect(store.canCompare, isTrue);

      expect(
        store.toggle(4, {'tutor_id': 4, 'tutor_name': 'Tutor 4'}),
        CompareToggleResult.limitReached,
      );
      expect(store.count, 3);
      expect(store.contains(4), isFalse);
    });

    test('toggling the same tutor removes it and keeps the order', () {
      final CompareSelectionStore store = CompareSelectionStore.instance;
      store.startSession(9);

      store.toggle(7, {'tutor_id': 7, 'tutor_name': 'A'});
      store.toggle(3, {'tutor_id': 3, 'tutor_name': 'B'});

      expect(store.tutorIds, <int>[7, 3]);
      expect(store.positionOf(3), 2);
      expect(store.canCompare, isTrue);

      expect(
        store.toggle(7, {'tutor_id': 7, 'tutor_name': 'A'}),
        CompareToggleResult.unselected,
      );
      expect(store.count, 1);
      expect(store.canCompare, isFalse);
    });

    test('starting a session for another course clears the selection', () {
      final CompareSelectionStore store = CompareSelectionStore.instance;
      store.startSession(1);
      store.toggle(1, {'tutor_id': 1, 'tutor_name': 'A'});

      store.startSession(2);

      expect(store.count, 0);
      expect(store.courseId, 2);
    });
  });

  // ================================================================
  // PARSING + HIGHLIGHTS
  // ================================================================

  group('CompareTutor', () {
    test('parses the API payload and formats each detail', () {
      final CompareTutor tutor =
          CompareTutor.fromJson(_compareTutors.first);

      expect(tutor.tutorId, 1);
      expect(tutor.name, 'Sara Khan');
      expect(tutor.initials, 'SK');
      expect(tutor.qualificationText, 'MSc Computer Science');
      expect(tutor.experienceText, '6 year(s)');
      expect(tutor.feeText, 'Rs. 1800 / hour');
      expect(tutor.ratingText, '4.8');
      expect(tutor.reviewsText, '12 reviews');
      expect(tutor.locationText, 'G-10 Markaz, Islamabad');
      expect(tutor.distanceText, '6.4 km • 18 min drive');
    });

    test('falls back gracefully when the database value is missing', () {
      final CompareTutor tutor = CompareTutor.fromJson({
        'tutor_id': 5,
        'tutor_name': 'Ali',
        'qualification': null,
        'experience': null,
        'hourly_rate': null,
        'location': null,
        'average_rating': 0,
        'total_reviews': 0,
      });

      expect(tutor.qualificationText, 'Not provided');
      expect(tutor.experienceText, 'Not provided');
      expect(tutor.feeText, 'Not provided');
      expect(tutor.ratingText, 'No reviews yet');
      expect(tutor.locationText, 'Location unavailable');
    });
  });

  group('CompareHighlights', () {
    test('finds the best tutor for every highlighted attribute', () {
      final List<CompareTutor> tutors = _compareTutors
          .map((Map<String, dynamic> json) => CompareTutor.fromJson(json))
          .toList();

      final CompareHighlights highlights = CompareHighlights.from(tutors);

      expect(highlights.cheapestTutorId, 2); // Rs. 1200
      expect(highlights.mostExperiencedTutorId, 3); // 9 years
      expect(highlights.bestRatedTutorId, 1); // 4.8
      expect(highlights.mostReviewedTutorId, 3); // 21 reviews
      expect(highlights.nearestTutorId, 2); // 2.1 km

      expect(highlights.badgesFor(2), contains('Lowest fee'));
      expect(highlights.badgesFor(3), contains('Most experience'));
      expect(highlights.badgesFor(1), contains('Top rated'));
    });

    test('does not highlight a value that is identical for every tutor', () {
      final List<CompareTutor> tutors = <CompareTutor>[
        CompareTutor.fromJson(_tutor(
          id: 1,
          name: 'A',
          qualification: 'BS',
          experience: 4,
          fee: 1500,
          location: 'X',
          rating: 4.0,
          reviews: 3,
        )),
        CompareTutor.fromJson(_tutor(
          id: 2,
          name: 'B',
          qualification: 'BS',
          experience: 4,
          fee: 1500,
          location: 'Y',
          rating: 4.0,
          reviews: 3,
        )),
      ];

      final CompareHighlights highlights = CompareHighlights.from(tutors);

      expect(highlights.cheapestTutorId, isNull);
      expect(highlights.mostExperiencedTutorId, isNull);
      expect(highlights.bestRatedTutorId, isNull);
      expect(highlights.mostReviewedTutorId, isNull);
    });
  });

  // ================================================================
  // COMPARE SCREEN
  // ================================================================

  testWidgets('shows 3 tutors side by side with fees, ratings, reviews, '
      'qualification, experience, location and highlighted differences',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    ApiClient.testClient = MockClient((http.Request request) async {
      if (request.url.path.endsWith('/api/Student/compare-tutors')) {
        expect(request.url.queryParameters['tutorIds'], '1,2,3');
        expect(request.url.queryParameters['courseId'], '1');

        return http.Response(_compareBody(_compareTutors), 200);
      }

      return http.Response('{}', 404);
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: CompareTutorsScreen(
          courseId: 1,
          courseName: 'Programming Fundamentals',
          tutorIds: <int>[1, 2, 3],
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Tutor names
    expect(find.text('Sara Khan'), findsOneWidget);
    expect(find.text('Bilal Ahmed'), findsOneWidget);
    expect(find.text('Usman Tariq'), findsOneWidget);

    // Requirement 6: details for every tutor
    expect(find.text('MSc Computer Science'), findsOneWidget);
    expect(find.text('BS Software Engineering'), findsOneWidget);

    expect(find.text('6 year(s)'), findsOneWidget);
    expect(find.text('Rs. 1800 / hour'), findsOneWidget);
    expect(find.text('Rs. 1200 / hour'), findsOneWidget);

    expect(find.text('4.8'), findsOneWidget);
    expect(find.text('12 reviews'), findsOneWidget);
    expect(find.text('21 reviews'), findsOneWidget);

    expect(find.text('G-10 Markaz, Islamabad'), findsOneWidget);
    expect(find.text('6.4 km • 18 min drive'), findsOneWidget);

    // Requirement 7: differences highlighted
    expect(find.text('Lowest fee'), findsWidgets);
    expect(find.text('Most experience'), findsWidgets);
    expect(find.text('Top rated'), findsWidgets);
    expect(find.text('Most reviewed'), findsWidgets);
    expect(find.text('Closest'), findsWidgets);

    // Requirement 8 & 9: per-tutor actions
    expect(find.widgetWithText(ElevatedButton, 'View Profile'), findsNWidgets(3));
    expect(find.widgetWithText(OutlinedButton, 'Remove'), findsNWidgets(3));

    // Only Teaching Mode and Course Lab are identical for all three
    // tutors in this fixture, so exactly those two rows are marked.
    expect(find.text('Same for all'), findsNWidgets(2));
  });

  testWidgets('marks rows that are identical for every tutor',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final List<Map<String, dynamic>> sameMode = <Map<String, dynamic>>[
      {..._compareTutors[0], 'teaching_mode': 'Visiting', 'lab_completed': true},
      {..._compareTutors[1], 'teaching_mode': 'Visiting', 'lab_completed': true},
    ];

    ApiClient.testClient = MockClient((http.Request request) async {
      return http.Response(_compareBody(sameMode), 200);
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: CompareTutorsScreen(
          courseId: 1,
          courseName: 'Programming Fundamentals',
          tutorIds: <int>[1, 2],
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Teaching mode and lab are the same for both tutors.
    expect(find.text('Same for all'), findsWidgets);
  });

  testWidgets('removing tutors below 2 shows the clear message',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    ApiClient.testClient = MockClient((http.Request request) async {
      return http.Response(_compareBody(_compareTutors), 200);
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: CompareTutorsScreen(
          courseId: 1,
          courseName: 'Programming Fundamentals',
          tutorIds: <int>[1, 2, 3],
        ),
      ),
    );

    await tester.pumpAndSettle();

    final Finder removeButtons =
        find.widgetWithText(OutlinedButton, 'Remove');

    // Remove the first tutor -> 2 left, table still usable.
    await tester.ensureVisible(removeButtons.first);
    await tester.tap(removeButtons.first);
    await tester.pumpAndSettle();

    expect(find.text('Sara Khan'), findsNothing);
    expect(find.text('Bilal Ahmed'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Remove'), findsNWidgets(2));

    // Remove another tutor -> only 1 left -> requirement 10 message.
    await tester.ensureVisible(find.widgetWithText(OutlinedButton, 'Remove').first);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Remove').first);
    await tester.pumpAndSettle();

    expect(find.text('Select at least 2 tutors'), findsOneWidget);
    expect(
      find.textContaining('Only 1 tutor is selected'),
      findsOneWidget,
    );
    expect(find.widgetWithText(ElevatedButton, 'Back to tutor list'), findsOneWidget);
  });

  testWidgets('opening the screen with a single tutor shows the message '
      'without calling the API', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    bool called = false;

    ApiClient.testClient = MockClient((http.Request request) async {
      called = true;
      return http.Response(_compareBody(_compareTutors), 200);
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: CompareTutorsScreen(
          courseId: 1,
          courseName: 'Programming Fundamentals',
          tutorIds: <int>[1],
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(called, isFalse);
    expect(find.text('Select at least 2 tutors'), findsOneWidget);
    expect(find.textContaining('Only 1 tutor is selected'), findsOneWidget);
  });

  testWidgets('API error is shown with a retry option',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    ApiClient.testClient = MockClient((http.Request request) async {
      return http.Response(
        jsonEncode({'message': 'The selected tutors are not available for this course.'}),
        404,
      );
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: CompareTutorsScreen(
          courseId: 1,
          courseName: 'Programming Fundamentals',
          tutorIds: <int>[1, 2],
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Comparison not available'), findsOneWidget);
    expect(
      find.text('The selected tutors are not available for this course.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(OutlinedButton, 'Try again'), findsOneWidget);
  });

  // ================================================================
  // PROFILE SCREEN
  // ================================================================

  testWidgets('View Profile shows the complete tutor record',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    ApiClient.testClient = MockClient((http.Request request) async {
      if (request.url.path.endsWith('/api/Student/tutor-profile/1')) {
        return http.Response(
          jsonEncode({
            'tutor_id': 1,
            'tutor_name': 'Sara Khan',
            'profile_picture_url': null,
            'qualification': 'MSc Computer Science',
            'experience': 6,
            'teaching_mode': 'Visiting',
            'tutor_status': 'Approved',
            'location': 'G-10 Markaz, Islamabad',
            'latitude': 33.68,
            'longitude': 73.04,
            'tutor_radius': 20,
            'average_rating': 4.8,
            'total_reviews': 12,
            'selected_course_id': 1,
            'selected_course_rating': 4.7,
            'selected_course_total_reviews': 9,
            'courses': [
              {
                'course_id': 1,
                'course_title': 'Programming Fundamentals',
                'hourly_rate': 1800,
                'grade': 'A',
                'institute': 'NUST',
                'is_completed': true,
                'completed_date': '2025-05-01T00:00:00',
                'lab_completed': true,
                'verification_status': 'Approved',
              },
            ],
            'previous_teachers': [
              {
                'previous_teacher_id': 2,
                'teacher_name': 'Dr. Ahmed',
                'institute': 'NUST',
                'course_id': 1,
                'study_year': 2023,
                'description': 'Taught data structures',
              },
            ],
            'programming_languages': [
              {
                'course_id': 1,
                'language_id': 1,
                'language_name': 'Dart',
              },
            ],
            'reviews': [
              {
                'rating': 5,
                'comment': 'Very clear explanations.',
                'feedback_date': '2025-06-11T00:00:00',
                'course_id': 1,
              },
            ],
          }),
          200,
        );
      }

      return http.Response('{}', 404);
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: TutorProfile(
          tutorId: 1,
          courseId: 1,
          courseName: 'Programming Fundamentals',
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Sara Khan'), findsWidgets);
    expect(find.text('MSc Computer Science'), findsOneWidget);
    expect(find.text('6 year(s)'), findsOneWidget);
    expect(find.text('Rs. 1800 / hour'), findsWidgets);
    expect(find.text('G-10 Markaz, Islamabad'), findsOneWidget);
    expect(
      find.textContaining('Comparing for Programming Fundamentals'),
      findsOneWidget,
    );

    // The remaining sections are further down the (lazy) list.
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.text('Dr. Ahmed'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('Dart'), findsOneWidget);
    expect(find.text('Very clear explanations.'), findsOneWidget);
  });

  // ================================================================
  // TUTOR SEARCH SCREEN INTEGRATION
  // ================================================================

  testWidgets('tutor cards expose Compare, the bar appears and Compare '
      'opens the comparison screen', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final List<String> compareCalls = <String>[];

    ApiClient.testClient = MockClient((http.Request request) async {
      if (request.url.path.endsWith(
        '/api/Student/search-by-time-location-visiting-tutor',
      )) {
        return http.Response(
          jsonEncode({
            'sort_by': 'feedback',
            'course_id': 1,
            'teaching_mode': 'Visiting',
            'plan_type': 'Normal',
            'required_slots_per_week': 1,
            'total_tutors': 3,
            'tutors': <Map<String, dynamic>>[
              _searchTutor(0),
              _searchTutor(1),
              _searchTutor(2),
            ],
          }),
          200,
        );
      }

      if (request.url.path.endsWith('/api/Student/compare-tutors')) {
        compareCalls.add(request.url.queryParameters['tutorIds'] ?? '');

        return http.Response(_compareBody(_compareTutors), 200);
      }

      return http.Response('{}', 404);
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: StudentFindTutor(
          courseId: 1,
          courseName: 'Programming Fundamentals',
          userLat: 33.6844,
          userLng: 73.0479,
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Every tutor card offers a Compare option (requirement 1).
    // The list is lazy, so only the cards currently laid out are built.
    expect(find.text('Compare'), findsWidgets);
    expect(find.text('Compare tutors'), findsNothing);

    // Select the first tutor -> hint that one more is needed.
    await tester.tap(find.byKey(const ValueKey('compare-toggle-1')));
    await tester.pumpAndSettle();

    expect(find.text('1 / 3 selected'), findsOneWidget);
    expect(find.text('Comparing'), findsOneWidget);
    expect(
      find.textContaining('Select 1 more tutor'),
      findsWidgets,
    );

    // The button is disabled until 2 tutors are selected (requirement 3).
    final ElevatedButton disabledButton = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Compare (select 1 more)'),
    );
    expect(disabledButton.onPressed, isNull);

    // Select a second tutor -> Compare becomes active.
    await tester.tap(await _revealCompareChip(tester, 2));
    await tester.pumpAndSettle();

    expect(find.text('2 / 3 selected'), findsOneWidget);
    expect(find.text('Compare 2 Tutors'), findsOneWidget);

    // Open the comparison screen (requirement 4).
    await tester.tap(find.text('Compare 2 Tutors'));
    await tester.pumpAndSettle();

    expect(compareCalls.single, '1,2');
    expect(find.text('COMPARE TUTORS'), findsOneWidget);
    expect(find.text('Sara Khan'), findsOneWidget);
    expect(find.text('Bilal Ahmed'), findsOneWidget);
  });

  testWidgets('a fourth tutor cannot be added to the comparison',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final List<Map<String, dynamic>> fourTutors = <Map<String, dynamic>>[
      _searchTutor(0),
      _searchTutor(1),
      _searchTutor(2),
      {
        ..._searchTutor(0),
        'tutor_id': 4,
        'tutor_name': 'Hina Malik',
      },
    ];

    ApiClient.testClient = MockClient((http.Request request) async {
      return http.Response(
        jsonEncode({
          'sort_by': 'feedback',
          'course_id': 1,
          'teaching_mode': 'Visiting',
          'plan_type': 'Normal',
          'required_slots_per_week': 1,
          'total_tutors': fourTutors.length,
          'tutors': fourTutors,
        }),
        200,
      );
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: StudentFindTutor(
          courseId: 1,
          courseName: 'Programming Fundamentals',
          userLat: 33.6844,
          userLng: 73.0479,
        ),
      ),
    );

    await tester.pumpAndSettle();

    for (int i = 1; i <= 3; i++) {
      await tester.tap(await _revealCompareChip(tester, i));
      await tester.pumpAndSettle();
    }

    expect(find.text('3 / 3 selected'), findsOneWidget);

    // The fourth tutor can be reached but not added (maximum 3).
    await tester.tap(await _revealCompareChip(tester, 4));
    await tester.pumpAndSettle();

    expect(find.text('3 / 3 selected'), findsOneWidget);
    expect(
      find.textContaining('maximum of 3 tutors'),
      findsOneWidget,
    );
  });
}
