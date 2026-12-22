import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/api_config.dart';

/// Carries a user-friendly server or connection message.
///
/// [toString] intentionally returns only [message], so screens can pass
/// `e.toString()` straight to a SnackBar or an error card.
class AttendanceException implements Exception {
  const AttendanceException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Test seam used by widget/unit tests. Receives a canonical endpoint such as
/// `Attendance/student/summary` (without a host or leading `/api/`).
typedef AttendanceDebugHandler =
    Future<dynamic> Function(String method, String endpoint, Object? body);

/// Thin wrapper around the app's shared [ApiClient].
///
/// Using [ApiClient] keeps authentication (`Bearer` token via `AuthStore`) and
/// networking in one place, matching the rest of the Flutter project. This
/// wrapper adds canonical endpoint handling, timeout/error normalization and
/// the notification-count refresh signal used by attendance screens.
class AttendanceApi {
  AttendanceApi._();

  static const Duration timeout = Duration(seconds: 45);

  /// Incremented when make-up notifications or group attendance are changed.
  /// Unread-count banners listen to this and refresh automatically.
  static final ValueNotifier<int> notificationRevision = ValueNotifier<int>(0);

  @visibleForTesting
  static AttendanceDebugHandler? debugHandler;

  static void refreshNotifications() {
    notificationRevision.value = notificationRevision.value + 1;
  }

  @visibleForTesting
  static void resetForTests() {
    debugHandler = null;
    notificationRevision.value = 0;
  }

  static Future<dynamic> get(String endpoint) => _call('GET', endpoint);

  static Future<dynamic> post(String endpoint, [Object? body]) =>
      _call('POST', endpoint, body);

  static Future<dynamic> put(String endpoint, [Object? body]) =>
      _call('PUT', endpoint, body);

  static Future<dynamic> delete(String endpoint) => _call('DELETE', endpoint);

  /// Converts `/api/Attendance/...`, `Attendance/...` or
  /// `/Attendance/...` into `Attendance/...` while preserving query strings.
  static String canonicalEndpoint(String endpoint) {
    var value = endpoint.trim().replaceFirst(RegExp(r'^/+'), '');
    if (RegExp(r'^api/', caseSensitive: false).hasMatch(value)) {
      value = value.replaceFirst(RegExp(r'^api/', caseSensitive: false), '');
    }
    return value;
  }

  /// Path to hand to `ApiClient`, whose `_uri` joins `apiBaseUrl + path` directly.
  ///
  /// Works whether `apiBaseUrl` is `http://host:5020` or ends in `/api`, and
  /// prevents accidental `http://host:5020/api/api/...` URLs.
  static String apiClientPathFor(String endpoint, String baseUrl) {
    final logical = canonicalEndpoint(endpoint);
    final cleanBase = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final baseEndsWithApi = cleanBase.toLowerCase().endsWith('/api');
    return baseEndsWithApi ? '/$logical' : '/api/$logical';
  }

  static Future<dynamic> _call(
    String method,
    String endpoint, [
    Object? body,
  ]) async {
    final logical = canonicalEndpoint(endpoint);

    final testHandler = debugHandler;
    if (testHandler != null) {
      try {
        return await testHandler(method, logical, body).timeout(timeout);
      } on TimeoutException {
        throw const AttendanceException(
          'Connection timed out. Please try again.',
          statusCode: 408,
        );
      } on AttendanceException {
        rethrow;
      } catch (e) {
        throw AttendanceException(messageFromError(e));
      }
    }

    final path = apiClientPathFor(logical, apiBaseUrl);

    try {
      final Future<http.Response> request = switch (method) {
        'POST' => ApiClient.post(path, body),
        'PUT' => ApiClient.put(path, body),
        'DELETE' => ApiClient.delete(path),
        _ => ApiClient.get(path),
      };

      final response = await request.timeout(timeout);
      return parseResponse(response);
    } on TimeoutException {
      throw const AttendanceException(
        'Connection timed out. Make sure the API is running and reachable.',
        statusCode: 408,
      );
    } on AttendanceException {
      rethrow;
    } catch (e) {
      throw AttendanceException(messageFromError(e));
    }
  }

  /// Decodes a response or throws [AttendanceException] with the server's
  /// message (including ASP.NET `[ApiController]` validation `errors`).
  static dynamic parseResponse(http.Response response) {
    final status = response.statusCode;
    final body = utf8.decode(response.bodyBytes, allowMalformed: true).trim();

    if (status >= 200 && status < 300) {
      if (body.isEmpty) return null;
      try {
        return jsonDecode(body);
      } catch (_) {
        throw AttendanceException(
          'The server returned an unreadable response. Please try again.',
          statusCode: status,
        );
      }
    }

    if (status == 401) {
      return _throwHttp(
        status,
        'Your session has expired. Please log in again.',
      );
    }

    String? serverMessage;
    if (body.isNotEmpty) {
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map) {
          final message = decoded['message'];
          final detail = decoded['detail'];
          final title = decoded['title'];
          if (message != null && message.toString().trim().isNotEmpty) {
            serverMessage = message.toString();
          } else if (decoded['errors'] is Map) {
            serverMessage = _flattenValidationErrors(decoded['errors'] as Map);
          }
          serverMessage ??= detail?.toString().trim().isNotEmpty == true
              ? detail.toString()
              : (title?.toString().trim().isNotEmpty == true
                    ? title.toString()
                    : null);
        } else if (decoded is String && decoded.trim().isNotEmpty) {
          serverMessage = decoded.trim();
        }
      } catch (_) {
        if (!body.startsWith('<') && body.length <= 300) {
          serverMessage = body;
        }
      }
    }

    if (serverMessage == null || serverMessage.trim().isEmpty) {
      if (status == 408) {
        serverMessage = 'Connection timed out. Please try again.';
      } else if (status == 403) {
        serverMessage = 'You do not have permission to do this.';
      } else {
        serverMessage = 'Request failed ($status).';
      }
    }

    return _throwHttp(status, serverMessage);
  }

  static dynamic _throwHttp(int status, String message) {
    throw AttendanceException(message, statusCode: status);
  }

  static String _flattenValidationErrors(Map errors) {
    final messages = <String>[];
    for (final value in errors.values) {
      if (value is Iterable) {
        for (final item in value) {
          if (item != null && item.toString().trim().isNotEmpty) {
            messages.add(item.toString());
          }
        }
      } else if (value != null && value.toString().trim().isNotEmpty) {
        messages.add(value.toString());
      }
    }
    return messages.isEmpty
        ? 'One or more fields contain invalid values.'
        : messages.join('\n');
  }
}

/// Clean message for SnackBars, cards and dialogues.
String attendanceMessageOf(Object error) {
  if (error is AttendanceException) return error.message;
  return error.toString().replaceFirst(
    RegExp(r'^(Exception|AttendanceException):\s*'),
    '',
  );
}

String messageFromError(Object error) {
  if (error is AttendanceException) return error.message;
  final text = error.toString();
  if (text.contains('SocketException') || text.contains('ClientException')) {
    return 'Unable to connect to the server. Check the API URL and your connection.';
  }
  return attendanceMessageOf(error);
}















































// import 'dart:async';

// import 'package:http/http.dart' as http;

// import 'package:house_of_tutor/services/api_client.dart';

// // =====================================================
// // ATTENDANCE API
// //
// // A thin wrapper around ApiClient for the attendance,
// // make-up class, topic and notification endpoints.
// //
// // Every method returns the decoded JSON, or throws an
// // AttendanceException carrying the server's message.
// // =====================================================

// class AttendanceException implements Exception {
//   const AttendanceException(this.message);

//   final String message;

//   @override
//   String toString() => message;
// }

// class AttendanceApi {
//   AttendanceApi._();

//   static Future<dynamic> get(String path) => _send(ApiClient.get(path));

//   static Future<dynamic> post(String path, Object body) =>
//       _send(ApiClient.post(path, body));

//   static Future<dynamic> put(String path, [Object? body]) =>
//       _send(ApiClient.put(path, body));

//   static Future<dynamic> delete(String path) => _send(ApiClient.delete(path));

//   static Future<dynamic> _send(Future<http.Response> request) async {
//     final http.Response response;

//     try {
//       response = await request.timeout(const Duration(seconds: 30));
//     } on TimeoutException {
//       throw const AttendanceException(
//         'Connection timed out. Please try again.',
//       );
//     }

//     if (response.statusCode >= 200 && response.statusCode < 300) {
//       return ApiClient.decodeJson(response);
//     }

//     if (response.statusCode == 401) {
//       throw const AttendanceException(
//         'Your session has expired. Please log in again.',
//       );
//     }

//     throw AttendanceException(
//       ApiClient.messageFromBody(response.body) ??
//           'Request failed (${response.statusCode}).',
//     );
//   }
// }
