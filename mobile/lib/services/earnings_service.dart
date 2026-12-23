import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:house_of_tutor/services/api_client.dart';

/// API access for tutor earnings and admin payment management.
class EarningsService {
  EarningsService._();

  static Future<Map<String, dynamic>> getJson(
    String path, [
    Map<String, Object?> query = const {},
  ]) async {
    final response = await ApiClient.get(withQuery(path, query));
    if (response.statusCode != 200) {
      throw EarningsException(_message(response.statusCode, response.body));
    }
    final decoded = await ApiClient.decodeJson(response);
    if (decoded is! Map) {
      throw const EarningsException('The server sent an unexpected response.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  static Future<void> confirmPayment(
    int paymentId,
    String reference,
    String note,
  ) async {
    final response = await ApiClient.post(
      '/api/AdminPayments/transactions/$paymentId/confirm',
      {'confirmationReference': reference, 'note': note},
    );
    if (response.statusCode != 200) {
      throw EarningsException(_message(response.statusCode, response.body));
    }
  }

  /// Downloads a report and lets the user choose where to keep it.
  /// Returns false when the user cancels the save dialog.
  static Future<bool> downloadReport(
    String path,
    String fileName, [
    Map<String, Object?> query = const {},
  ]) async {
    final response = await ApiClient.getBytes(withQuery(path, query));
    if (response.statusCode != 200) {
      throw EarningsException(_message(response.statusCode, response.body));
    }
    final Uint8List bytes = response.bodyBytes;
    final saved = await FilePicker.platform.saveFile(
      dialogTitle: 'Save report',
      fileName: fileName,
      bytes: bytes,
    );
    if (saved == null) return false;
    // Android / iOS write the bytes themselves; desktop only returns a path.
    if (!Platform.isAndroid && !Platform.isIOS) {
      await File(saved).writeAsBytes(bytes);
    }
    return true;
  }

  static String withQuery(String path, Map<String, Object?> query) {
    final parameters = <String, String>{
      for (final entry in query.entries)
        if (entry.value != null && '${entry.value}'.isNotEmpty)
          entry.key: '${entry.value}',
    };
    if (parameters.isEmpty) return path;
    return '$path?${Uri(queryParameters: parameters).query}';
  }

  static String _message(int status, String body) {
    if (status == 401) return 'Your session has expired. Please log in again.';
    if (status == 403) return 'You do not have permission to view this.';
    return ApiClient.messageFromBody(body) ??
        'Something went wrong (error $status).';
  }
}

class EarningsException implements Exception {
  const EarningsException(this.message);
  final String message;

  @override
  String toString() => message;
}
