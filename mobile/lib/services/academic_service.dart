import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/api_config.dart';
import 'package:house_of_tutor/services/attendance_service.dart';
import 'package:house_of_tutor/services/auth_store.dart';
import 'package:house_of_tutor/services/earnings_service.dart';

/// Calls for the assessment and progress screens. Errors arrive as
/// [AttendanceException], the same type the other class screens show.
class AcademicService {
  AcademicService._();

  static Future<dynamic> get(String path) =>
      AttendanceService.read(ApiClient.get(path));

  static Future<dynamic> post(String path, [Object? body]) =>
      AttendanceService.read(ApiClient.post(path, body ?? const {}));

  static Future<dynamic> put(String path, Object? body) =>
      AttendanceService.read(ApiClient.put(path, body));

  static Future<dynamic> submit(int assessmentId, List<PlatformFile> files) async {
    await AuthStore.instance.hydrate();
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$apiBaseUrl/api/student/assessments/$assessmentId/submit'),
    );
    request.headers['Authorization'] = 'Bearer ${AuthStore.instance.token}';
    request.headers['Accept'] = 'application/json';
    for (final file in files) {
      final path = file.path;
      request.files.add(path != null
          ? await http.MultipartFile.fromPath('files', path, filename: file.name)
          : http.MultipartFile.fromBytes('files', file.bytes!,
              filename: file.name));
    }
    return AttendanceService.read(request
        .send()
        .timeout(const Duration(minutes: 5))
        .then(http.Response.fromStream));
  }

  /// Saves a PDF report or a submitted file where the user chooses.
  static Future<bool> download(String path, String fileName) =>
      EarningsService.downloadReport(path, fileName);
}
