import 'dart:async';
import 'package:flutter/material.dart';
import 'package:house_of_tutor/ChatScreens.dart';
import 'package:house_of_tutor/services/chat_service.dart';

/// Dashboard shortcut + unread badge. Polls periodically so it also updates
/// when the app is backgrounded/reconnected and SignalR wasn't open.
class ChatBadgeButton extends StatefulWidget {
  final Color color;
  const ChatBadgeButton({super.key, this.color = const Color(0xFF1F2937)});
  @override
  State<ChatBadgeButton> createState() => _ChatBadgeButtonState();
}

class _ChatBadgeButtonState extends State<ChatBadgeButton> {
  int _count = 0;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 12), (_) => _refresh());
  }
  @override
  void dispose() { _timer?.cancel(); super.dispose(); }
  Future<void> _refresh() async {
    try { final count = await ChatService.unreadCount(); if (mounted) setState(() => _count = count); } catch (_) {}
  }
  Future<void> _open() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ChatListScreen()));
    _refresh();
  }
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: _count > 0 ? 'Chats, $_count unread' : 'Chats',
    onPressed: _open,
    icon: SizedBox(width: 32, height: 32, child: Stack(clipBehavior: Clip.none, children: [
      Center(child: Icon(Icons.chat_bubble_outline_rounded, color: widget.color, size: 23)),
      if (_count > 0) Positioned(right: -5, top: -3, child: Container(
        constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: const Color(0xFFEF4444), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white, width: 1.2)),
        child: Text(_count > 99 ? '99+' : '$_count', style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)),
      )),
    ])),
  );
}
