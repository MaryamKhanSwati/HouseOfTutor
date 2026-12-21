import 'dart:convert';

import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/api_config.dart';
import 'package:house_of_tutor/services/auth_store.dart';
import 'package:signalr_netcore/signalr_client.dart';

class ChatConversation {
  final int otherUserId;
  final String otherName;
  final String otherRole;
  final String? lastMessage;
  final DateTime? lastMessageAt;
  final int unreadCount;
  final List<int> requestIds;
  final List<String> subjects;

  const ChatConversation({
    required this.otherUserId,
    required this.otherName,
    required this.otherRole,
    required this.unreadCount,
    this.lastMessage,
    this.lastMessageAt,
    this.requestIds = const [],
    this.subjects = const [],
  });

  factory ChatConversation.fromJson(Map<dynamic, dynamic> json) => ChatConversation(
        otherUserId: _int(json['otherUserId'] ?? json['OtherUserId']) ?? 0,
        otherName: (json['otherName'] ?? json['OtherName'] ?? 'User').toString(),
        otherRole: (json['otherRole'] ?? json['OtherRole'] ?? '').toString(),
        lastMessage: (json['lastMessage'] ?? json['LastMessage'])?.toString(),
        lastMessageAt: _date(json['lastMessageAt'] ?? json['LastMessageAt']),
        unreadCount: _int(json['unreadCount'] ?? json['UnreadCount']) ?? 0,
        requestIds: _intList(json['requestIds'] ?? json['RequestIds']),
        subjects: _stringList(json['subjects'] ?? json['Subjects']),
      );
}

class ChatMessage {
  final int messageId;
  final int senderUserId;
  final int receiverUserId;
  final int? relatedRequestId;
  final String messageText;
  final String senderName;
  final DateTime sentAt;
  final bool isRead;

  const ChatMessage({
    required this.messageId,
    required this.senderUserId,
    required this.receiverUserId,
    required this.messageText,
    required this.senderName,
    required this.sentAt,
    required this.isRead,
    this.relatedRequestId,
  });

  factory ChatMessage.fromJson(Map<dynamic, dynamic> json) => ChatMessage(
        messageId: _int(json['messageId'] ?? json['MessageId']) ?? 0,
        senderUserId: _int(json['senderUserId'] ?? json['SenderUserId']) ?? 0,
        receiverUserId: _int(json['receiverUserId'] ?? json['ReceiverUserId']) ?? 0,
        relatedRequestId: _int(json['relatedRequestId'] ?? json['RelatedRequestId']),
        messageText: (json['messageText'] ?? json['MessageText'] ?? '').toString(),
        senderName: (json['senderName'] ?? json['SenderName'] ?? 'User').toString(),
        sentAt: _date(json['sentAt'] ?? json['SentAt']) ?? DateTime.now(),
        isRead: (json['isRead'] ?? json['IsRead']) == true,
      );
}

class ChatService {
  static Future<List<ChatConversation>> conversations() async {
    final response = await ApiClient.get('/api/Chat/conversations');
    if (response.statusCode != 200) throw Exception(_error(response));
    final data = await ApiClient.decodeJson(response);
    final rows = data is Map ? (data['conversations'] ?? data['Conversations']) : data;
    if (rows is! List) return [];
    return rows.whereType<Map>().map(ChatConversation.fromJson).toList();
  }

  /// Opening a thread requests history and marks all incoming messages read on the server.
  static Future<List<ChatMessage>> messages(int otherUserId) async {
    final response = await ApiClient.get('/api/Chat/messages/$otherUserId');
    if (response.statusCode != 200) throw Exception(_error(response));
    final data = await ApiClient.decodeJson(response);
    final rows = data is Map ? (data['messages'] ?? data['Messages']) : data;
    if (rows is! List) return [];
    return rows.whereType<Map>().map(ChatMessage.fromJson).toList();
  }

  static Future<ChatMessage> send({
    required int otherUserId,
    required String text,
    int? relatedRequestId,
  }) async {
    final response = await ApiClient.post('/api/Chat/messages', {
      'otherUserId': otherUserId,
      'messageText': text,
      'relatedRequestId': relatedRequestId,
    });
    if (response.statusCode < 200 || response.statusCode >= 300) throw Exception(_error(response));
    final data = await ApiClient.decodeJson(response);
    if (data is! Map) throw Exception('Invalid message response.');
    return ChatMessage.fromJson(data);
  }

  static Future<int> unreadCount() async {
    final response = await ApiClient.get('/api/Chat/unread-count');
    if (response.statusCode != 200) throw Exception(_error(response));
    final data = await ApiClient.decodeJson(response);
    return data is Map ? _int(data['count'] ?? data['Count']) ?? 0 : 0;
  }

  static Future<HubConnection?> connect({
    required int otherUserId,
    required void Function(ChatMessage message) onMessage,
  }) async {
    await AuthStore.instance.hydrate();
    final token = AuthStore.instance.token;
    if (token == null || token.isEmpty) return null;
    final root = apiBaseUrl;
    final hub = HubConnectionBuilder()
        .withUrl('$root/hubs/chat', options: HttpConnectionOptions(
          accessTokenFactory: () async => token,
          transport: HttpTransportType.WebSockets,
        ))
        .withAutomaticReconnect()
        .build();
    hub.on('NewMessage', (args) {
      if (args != null && args.isNotEmpty && args.first is Map) {
        onMessage(ChatMessage.fromJson(args.first as Map));
      }
    });
    try {
      await hub.start();
      await hub.invoke('JoinConversation', args: [otherUserId]);
      return hub;
    } catch (_) {
      try { await hub.stop(); } catch (_) {}
      return null; // REST polling continues if SignalR is not reachable.
    }
  }

  static String _error(dynamic response) {
    try {
      final body = jsonDecode(response.body);
      if (body is Map) return (body['message'] ?? body['title'] ?? body['detail'] ?? 'Chat request failed.').toString();
    } catch (_) {}
    return 'Chat request failed (${response.statusCode}).';
  }
}

int? _int(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

DateTime? _date(dynamic value) => value == null ? null : DateTime.tryParse(value.toString());
List<int> _intList(dynamic value) => value is List ? value.map(_int).whereType<int>().toList() : [];
List<String> _stringList(dynamic value) => value is List ? value.map((x) => x.toString()).where((x) => x.isNotEmpty).toList() : [];
