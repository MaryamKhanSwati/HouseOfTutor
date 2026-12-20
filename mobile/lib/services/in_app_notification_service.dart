import 'package:flutter/foundation.dart';
import 'package:house_of_tutor/services/api_client.dart';

class InAppNotification {
  final int notificationId;
  final String notificationType;
  final String title;
  final String message;
  final int? relatedRequestId;
  final int? relatedPaymentId;
  final int? relatedClassId;
  final bool isRead;
  final DateTime? createdAt;
  final DateTime? readAt;
  final String? actionRoute;
  final int? actionId;

  const InAppNotification({
    required this.notificationId,
    required this.notificationType,
    required this.title,
    required this.message,
    required this.isRead,
    this.relatedRequestId,
    this.relatedPaymentId,
    this.relatedClassId,
    this.createdAt,
    this.readAt,
    this.actionRoute,
    this.actionId,
  });

  factory InAppNotification.fromJson(Map<dynamic, dynamic> json) {
    dynamic value(String camel, [String? pascal]) =>
        json[camel] ?? (pascal == null ? null : json[pascal]);

    return InAppNotification(
      notificationId: _int(value('notificationId', 'NotificationId')) ?? 0,
      notificationType: _string(value('notificationType', 'NotificationType')),
      title: _string(value('title', 'Title'), fallback: 'Notification'),
      message: _string(value('message', 'Message')),
      relatedRequestId: _int(value('relatedRequestId', 'RelatedRequestId')),
      relatedPaymentId: _int(value('relatedPaymentId', 'RelatedPaymentId')),
      relatedClassId: _int(value('relatedClassId', 'RelatedClassId')),
      isRead: value('isRead', 'IsRead') == true,
      createdAt: _date(value('createdAt', 'CreatedAt')),
      readAt: _date(value('readAt', 'ReadAt')),
      actionRoute: _optionalString(value('actionRoute', 'ActionRoute')),
      actionId: _int(value('actionId', 'ActionId')),
    );
  }

  InAppNotification copyWith({bool? isRead, DateTime? readAt}) =>
      InAppNotification(
        notificationId: notificationId,
        notificationType: notificationType,
        title: title,
        message: message,
        relatedRequestId: relatedRequestId,
        relatedPaymentId: relatedPaymentId,
        relatedClassId: relatedClassId,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
        readAt: readAt ?? this.readAt,
        actionRoute: actionRoute,
        actionId: actionId,
      );

  static int? _int(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  static String _string(dynamic value, {String fallback = ''}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty || text.toLowerCase() == 'null' ? fallback : text;
  }

  static String? _optionalString(dynamic value) {
    final text = _string(value);
    return text.isEmpty ? null : text;
  }

  static DateTime? _date(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }
}

class InAppNotificationService {
  InAppNotificationService._();

  static Future<List<InAppNotification>> fetchMine() async {
    final response = await ApiClient.get('/api/Notification/my-notifications');
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_errorMessage(response));
    }

    final decoded = await ApiClient.decodeJson(response);
    if (decoded is! Map) {
      throw Exception('The server returned an invalid notification response.');
    }
    final dynamic rows = decoded['notifications'] ?? decoded['Notifications'];
    if (rows is! List) return [];
    return rows
        .whereType<Map>()
        .map(InAppNotification.fromJson)
        .where((item) => item.notificationId > 0)
        .toList();
  }

  static Future<int> fetchUnreadCount() async {
    final response = await ApiClient.get('/api/Notification/unread-count');
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_errorMessage(response));
    }
    final decoded = await ApiClient.decodeJson(response);
    if (decoded is Map) {
      final dynamic count = decoded['count'] ?? decoded['Count'];
      if (count is num) return count.toInt();
      return int.tryParse(count?.toString() ?? '') ?? 0;
    }
    return 0;
  }

  static Future<void> markRead(int id) async {
    final response = await ApiClient.put(
      '/api/Notification/mark-read/$id',
      null,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_errorMessage(response));
    }
  }

  static Future<void> markAllRead() async {
    final response = await ApiClient.put(
      '/api/Notification/mark-all-read',
      null,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_errorMessage(response));
    }
  }

  static String _errorMessage(dynamic response) =>
      ApiClient.messageFromBody(response.body) ??
      'Notification request failed (HTTP ${response.statusCode}).';
}

/// Shared unread badge count, refreshed by NotificationWatcher and after
/// notification actions.
class NotificationCountStore {
  NotificationCountStore._();

  static final ValueNotifier<int> unreadCount = ValueNotifier<int>(0);
  static bool _refreshInFlight = false;

  static Future<void> refresh() async {
    if (_refreshInFlight) return;
    _refreshInFlight = true;
    try {
      final count = await InAppNotificationService.fetchUnreadCount();
      unreadCount.value = count < 0 ? 0 : count;
    } catch (error) {
      // Keep the last good count during a temporary network outage.
      debugPrint('Notification count refresh failed: $error');
    } finally {
      _refreshInFlight = false;
    }
  }

  static void clear() => unreadCount.value = 0;
}
