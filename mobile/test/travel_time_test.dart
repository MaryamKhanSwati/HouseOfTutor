import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:house_of_tutor/StudentFindNonVisitingTutor.dart';
import 'package:house_of_tutor/StudentFindTutor.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/auth_store.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AuthStore.instance.hydrate();
  });

  tearDown(() {
    ApiClient.testClient = null;
  });

  testWidgets(
    'Visiting tutor cards display distance & travel time, unavailable location, route error, and filters cleanly',
    (WidgetTester tester) async {
      ApiClient.testClient = MockClient((request) async {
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
              'total_tutors': 4,
              'tutors': [
                {
                  'tutor_id': 1,
                  'tutor_name': 'Sara Khan',
                  'location': 'G-10 Markaz, Islamabad',
                  'is_location_available': true,
                  'distance': 5.2,
                  'distance_km': 5.2,
                  'travel_time_minutes': 15,
                  'travel_mode': 'driving',
                  'travel_status': 'ok',
                  'travel_message': null,
                  'institute': 'NUST',
                  'grade': 'A',
                  'hourly_rate': 1500,
                  'average_rating': 4.8,
                  'total_reviews': 12,
                  'lab_completed': true,
                  'common_slots': [
                    {'day': 'Monday', 'time': '10:00 - 11:00', 'is_available': true}
                  ],
                },
                {
                  'tutor_id': 2,
                  'tutor_name': 'Bilal Ahmed',
                  'location': 'Location unavailable',
                  'is_location_available': false,
                  'distance': null,
                  'distance_km': null,
                  'travel_time_minutes': null,
                  'travel_mode': 'driving',
                  'travel_status': 'location_unavailable',
                  'travel_message': 'Tutor location is unavailable.',
                  'institute': 'FAST',
                  'grade': 'A-',
                  'hourly_rate': 1200,
                  'average_rating': 4.5,
                  'total_reviews': 6,
                  'lab_completed': false,
                  'common_slots': [
                    {'day': 'Tuesday', 'time': '11:00 - 12:00', 'is_available': true}
                  ],
                },
                {
                  'tutor_id': 3,
                  'tutor_name': 'Usman Tariq',
                  'location': 'Remote Sector',
                  'is_location_available': true,
                  'distance': null,
                  'distance_km': null,
                  'travel_time_minutes': null,
                  'travel_mode': 'driving',
                  'travel_status': 'route_unavailable',
                  'travel_message': 'No drivable road route available between student and tutor locations.',
                  'institute': 'COMSATS',
                  'grade': 'B+',
                  'hourly_rate': 1100,
                  'average_rating': 4.2,
                  'total_reviews': 3,
                  'lab_completed': false,
                  'common_slots': [
                    {'day': 'Wednesday', 'time': '12:00 - 13:00', 'is_available': true}
                  ],
                },
                {
                  'tutor_id': 4,
                  'tutor_name': 'Hina Malik',
                  'location': 'F-7 Islamabad',
                  'is_location_available': true,
                  'distance': null,
                  'distance_km': null,
                  'travel_time_minutes': null,
                  'travel_mode': 'driving',
                  'travel_status': 'routing_error',
                  'travel_message': 'Unable to calculate road travel time right now.',
                  'institute': 'NUST',
                  'grade': 'A',
                  'hourly_rate': 1400,
                  'average_rating': 4.6,
                  'total_reviews': 8,
                  'lab_completed': true,
                  'common_slots': [
                    {'day': 'Thursday', 'time': '14:00 - 15:00', 'is_available': true}
                  ],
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
          home: StudentFindTutor(
            courseId: 1,
            courseName: 'Programming Fundamentals',
            userLat: 33.6844,
            userLng: 73.0479,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Card 1: Sara Khan displays exact combined distance + travel time
      expect(find.text('Sara Khan'), findsOneWidget);
      expect(
        find.text('Distance: 5.2 KM | Travel Time: 15 minutes'),
        findsOneWidget,
      );

      // Scroll to see the rest of the tutor cards cleanly
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.text('Tutor location is unavailable.'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'No drivable road route available between student and tutor locations.',
        ),
        findsOneWidget,
      );

      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(
        find.text('Unable to calculate road travel time right now.'),
        findsOneWidget,
      );

      // Search box still filters cleanly without disturbing existing search
      await tester.enterText(find.byType(TextField).first, 'Sara');
      await tester.pumpAndSettle();
      expect(find.text('1 matching tutors'), findsOneWidget);
      expect(find.text('Sara Khan'), findsOneWidget);
    },
  );

  testWidgets(
    'Refreshing Visiting Tutor search syncs updated student location and recalculates travel time',
    (WidgetTester tester) async {
      double profileLat = 33.6844;
      double profileLng = 73.0479;
      final List<String> searchUrls = [];

      ApiClient.testClient = MockClient((request) async {
        if (request.url.path.endsWith('/api/Student/my-profile')) {
          return http.Response(
            jsonEncode({'latitude': profileLat, 'longitude': profileLng}),
            200,
          );
        }
        if (request.url.path.endsWith(
          '/api/Student/search-by-time-location-visiting-tutor',
        )) {
          searchUrls.add(request.url.toString());
          final lat = double.parse(request.url.queryParameters['userLat']!);
          final bool moved = (lat - 33.6000).abs() < 0.001;
          return http.Response(
            jsonEncode({
              'plan_type': 'Normal',
              'required_slots_per_week': 1,
              'tutors': [
                {
                  'tutor_id': 1,
                  'tutor_name': 'Sara Khan',
                  'location': 'G-10 Markaz',
                  'is_location_available': true,
                  'distance': moved ? 11.4 : 5.2,
                  'distance_km': moved ? 11.4 : 5.2,
                  'travel_time_minutes': moved ? 26 : 15,
                  'travel_mode': 'driving',
                  'travel_status': 'ok',
                  'institute': 'NUST',
                  'grade': 'A',
                  'hourly_rate': 1500,
                  'average_rating': 4.8,
                  'total_reviews': 12,
                  'common_slots': [
                    {'day': 'Monday', 'time': '10:00 - 11:00', 'is_available': true}
                  ],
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
          home: StudentFindTutor(
            courseId: 1,
            courseName: 'Data Structures',
            userLat: 33.6844,
            userLng: 73.0479,
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(
        find.text('Distance: 5.2 KM | Travel Time: 15 minutes'),
        findsOneWidget,
      );

      // Simulate student changing location on profile before tapping Refresh
      profileLat = 33.6000;
      profileLng = 73.0700;

      await tester.tap(find.byTooltip('Refresh'));
      await tester.pumpAndSettle();

      expect(searchUrls.last, contains('userLat=33.6'));
      expect(
        find.text('Distance: 11.4 KM | Travel Time: 26 minutes'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Non-visiting tutor cards display optional travel estimate when present and stay clean when absent',
    (WidgetTester tester) async {
      ApiClient.testClient = MockClient((request) async {
        if (request.url.path.endsWith('/api/Student/search-non-visiting-tutors')) {
          return http.Response(
            jsonEncode({
              'plan_type': 'Normal',
              'required_slots_per_week': 1,
              'tutors': [
                {
                  'tutor_id': 10,
                  'tutor_name': 'Dr. Kamran',
                  'location': 'Campus LT-1',
                  'teaching_mode': 'Non-Visiting',
                  'distance': 4.3,
                  'distance_km': 4.3,
                  'travel_time_minutes': 12,
                  'travel_status': 'ok',
                  'qualification': 'PhD CS',
                  'experience': 7,
                  'institute': 'NUST',
                  'grade': 'A+',
                  'hourly_rate': 2000,
                  'average_rating': 4.9,
                  'total_reviews': 20,
                  'lab_completed': true,
                  'common_slots': [
                    {
                      'day': 'Monday',
                      'time': '10:00 - 11:00',
                      'is_available': true,
                      'lt_room_name': 'LT-1',
                    }
                  ],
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
          home: StudentFindTutorNonVisiting(
            courseId: 1,
            courseName: 'Algorithms',
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Dr. Kamran'), findsOneWidget);
      expect(
        find.text('Distance: 4.3 KM | Travel Time: 12 minutes'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Advanced filters Max distance filters visiting tutors by road distance_km cleanly',
    (WidgetTester tester) async {
      ApiClient.testClient = MockClient((request) async {
        if (request.url.path.endsWith(
          '/api/Student/search-by-time-location-visiting-tutor',
        )) {
          return http.Response(
            jsonEncode({
              'plan_type': 'Normal',
              'required_slots_per_week': 1,
              'tutors': [
                {
                  'tutor_id': 1,
                  'tutor_name': 'Near Tutor',
                  'location': 'G-10',
                  'is_location_available': true,
                  'distance': 4.8,
                  'distance_km': 4.8,
                  'travel_time_minutes': 12,
                  'travel_status': 'ok',
                  'institute': 'NUST',
                  'grade': 'A',
                  'hourly_rate': 1500,
                  'average_rating': 4.8,
                  'total_reviews': 10,
                  'common_slots': [
                    {'day': 'Monday', 'time': '10:00 - 11:00', 'is_available': true}
                  ],
                },
                {
                  'tutor_id': 2,
                  'tutor_name': 'Far Tutor',
                  'location': 'Bahria Town',
                  'is_location_available': true,
                  'distance': 18.5,
                  'distance_km': 18.5,
                  'travel_time_minutes': 35,
                  'travel_status': 'ok',
                  'institute': 'FAST',
                  'grade': 'A',
                  'hourly_rate': 1500,
                  'average_rating': 4.7,
                  'total_reviews': 9,
                  'common_slots': [
                    {'day': 'Monday', 'time': '10:00 - 11:00', 'is_available': true}
                  ],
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
          home: StudentFindTutor(
            courseId: 1,
            courseName: 'Calculus',
            userLat: 33.6844,
            userLng: 73.0479,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 matching tutors'), findsOneWidget);

      await tester.tap(find.text('Advanced filters'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Max distance'),
        '6',
      );
      await tester.tap(find.text('Apply filters'));
      await tester.pumpAndSettle();

      expect(find.text('1 matching tutors'), findsOneWidget);
      expect(find.text('Near Tutor'), findsOneWidget);
      expect(find.text('Far Tutor'), findsNothing);
    },
  );

  testWidgets(
    'Missing student location displays clear prompt and Set Location button',
    (WidgetTester tester) async {
      ApiClient.testClient = MockClient((request) async {
        return http.Response('{}', 404);
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: StudentFindTutor(
            courseId: 1,
            courseName: 'Physics',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unable to Load Tutors'), findsOneWidget);
      expect(
        find.text(
          'Your location is not available. Please update your location and try again.',
        ),
        findsOneWidget,
      );
      expect(find.text('Set Location'), findsOneWidget);
    },
  );
}
