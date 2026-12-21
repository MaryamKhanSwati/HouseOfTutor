import 'dart:async';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/auth_store.dart';
import 'package:house_of_tutor/services/chat_service.dart';
import 'package:signalr_netcore/signalr_client.dart';

const _chatTeal = Color(0xFF168E80);
const _chatInk = Color(0xFF1F2937);
const _chatBg = Color(0xFFF5F8F8);

/// Shared conversation list for both Student and Tutor dashboards.
class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});
  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  List<ChatConversation> _items = [];
  bool _loading = true;
  String? _error;
  Timer? _poller;

  @override
  void initState() {
    super.initState();
    _load();
    _poller = Timer.periodic(const Duration(seconds: 12), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _poller?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final rows = await ChatService.conversations();
      if (!mounted) return;
      setState(() { _items = rows; _error = null; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString().replaceFirst('Exception: ', ''); _loading = false; });
    }
  }

  Future<void> _open(ChatConversation item) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ChatThreadScreen(conversation: item),
    ));
    if (mounted) _load(silent: true);
  }

  String _when(DateTime? value) {
    if (value == null) return '';
    final local = value.toLocal();
    final now = DateTime.now();
    if (local.year == now.year && local.month == now.month && local.day == now.day) {
      return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    }
    return '${local.day}/${local.month}/${local.year}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: _chatBg,
        appBar: AppBar(
          title: const Text('Chats', style: TextStyle(fontWeight: FontWeight.w800, color: _chatInk)),
          backgroundColor: Colors.white,
          foregroundColor: _chatInk,
          elevation: 0,
          actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded), tooltip: 'Refresh')],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: _chatTeal))
            : _error != null && _items.isEmpty
                ? _MessageState(icon: Icons.cloud_off_outlined, title: 'Could not load chats', message: _error!, onRetry: _load)
                : _items.isEmpty
                    ? const _MessageState(icon: Icons.forum_outlined, title: 'No eligible chats yet', message: 'Once you have an accepted or previous class booking, you can message your student or tutor here.')
                    : RefreshIndicator(
                        color: _chatTeal,
                        onRefresh: _load,
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                          itemCount: _items.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 9),
                          itemBuilder: (context, index) {
                            final item = _items[index];
                            final initial = item.otherName.trim().isEmpty ? '?' : item.otherName.trim()[0].toUpperCase();
                            return Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () => _open(item),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                                  child: Row(children: [
                                    CircleAvatar(radius: 25, backgroundColor: const Color(0xFFE2F3EF), child: Text(initial, style: const TextStyle(color: _chatTeal, fontWeight: FontWeight.w800, fontSize: 18))),
                                    const SizedBox(width: 12),
                                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Row(children: [Expanded(child: Text(item.otherName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _chatInk, fontWeight: FontWeight.w800, fontSize: 15))), Text(_when(item.lastMessageAt), style: const TextStyle(color: Colors.blueGrey, fontSize: 11))]),
                                      const SizedBox(height: 5),
                                      Text(item.subjects.isEmpty ? item.otherRole : item.subjects.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _chatTeal, fontWeight: FontWeight.w600, fontSize: 11)),
                                      const SizedBox(height: 4),
                                      Text(item.lastMessage?.isNotEmpty == true ? item.lastMessage! : 'Start a conversation about classes, timing, or topics.', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: item.unreadCount > 0 ? _chatInk : Colors.blueGrey, fontWeight: item.unreadCount > 0 ? FontWeight.w700 : FontWeight.w400, fontSize: 13)),
                                    ])),
                                    if (item.unreadCount > 0) ...[
                                      const SizedBox(width: 8),
                                      Container(width: 22, height: 22, padding: const EdgeInsets.symmetric(horizontal: 6), alignment: Alignment.center, decoration: const BoxDecoration(color: _chatTeal, shape: BoxShape.circle), child: Text(item.unreadCount > 99 ? '99+' : '${item.unreadCount}', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800))),
                                    ],
                                  ]),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
      );
}

class ChatThreadScreen extends StatefulWidget {
  final ChatConversation conversation;
  const ChatThreadScreen({super.key, required this.conversation});
  @override
  State<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends State<ChatThreadScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final Map<int, ChatMessage> _messages = {};
  Timer? _poller;
  HubConnection? _hub;
  int? _relatedRequestId;
  bool _loading = true;
  bool _sending = false;
  String? _error;
  int? _myUserId;

  @override
  void initState() {
    super.initState();
    _myUserId = AuthStore.instance.userId;
    _relatedRequestId = widget.conversation.requestIds.length == 1 ? widget.conversation.requestIds.first : null;
    _load(); // API auto-marks incoming messages as read when opened.
    _connect();
    // Polling provides recovery if the realtime transport is unavailable.
    _poller = Timer.periodic(const Duration(seconds: 5), (_) => _load(silent: true));
  }

  Future<void> _connect() async {
    final hub = await ChatService.connect(
      otherUserId: widget.conversation.otherUserId,
      onMessage: (message) {
        if (!mounted) return;
        setState(() => _messages[message.messageId] = message);
        _scrollToBottom();
        // Refreshing history also marks any inbound message read on the server.
        if (message.senderUserId != _myUserId) _load(silent: true);
      },
    );
    if (!mounted) { if (hub != null) await hub.stop(); return; }
    _hub = hub;
  }

  @override
  void dispose() {
    _poller?.cancel();
    _text.dispose();
    _scroll.dispose();
    final hub = _hub;
    if (hub != null) {
      hub.invoke('LeaveConversation', args: [widget.conversation.otherUserId]).catchError((_) {});
      hub.stop();
    }
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final rows = await ChatService.messages(widget.conversation.otherUserId);
      if (!mounted) return;
      setState(() {
        for (final row in rows) { _messages[row.messageId] = row; }
        _error = null;
        _loading = false;
      });
      if (!silent) _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString().replaceFirst('Exception: ', ''); _loading = false; });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
    });
  }

  Future<void> _send() async {
    final content = _text.text.trim();
    if (content.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final saved = await ChatService.send(
        otherUserId: widget.conversation.otherUserId,
        text: content,
        relatedRequestId: _relatedRequestId,
      );
      if (!mounted) return;
      setState(() { _messages[saved.messageId] = saved; _text.clear(); _sending = false; });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  String _format(DateTime value) {
    final local = value.toLocal();
    return '${local.day}/${local.month}/${local.year}  ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final messages = _messages.values.toList()..sort((a, b) => a.sentAt.compareTo(b.sentAt));
    return Scaffold(
      backgroundColor: _chatBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _chatInk,
        elevation: 0,
        titleSpacing: 0,
        title: Row(children: [CircleAvatar(radius: 18, backgroundColor: const Color(0xFFE2F3EF), child: Text(widget.conversation.otherName.isEmpty ? '?' : widget.conversation.otherName[0].toUpperCase(), style: const TextStyle(color: _chatTeal, fontSize: 14, fontWeight: FontWeight.bold))), const SizedBox(width: 9), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(widget.conversation.otherName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)), Text(widget.conversation.otherRole, style: const TextStyle(fontSize: 11, color: Colors.blueGrey))]))]),
        actions: [IconButton(onPressed: () => _load(), icon: const Icon(Icons.refresh_rounded))],
      ),
      body: Column(children: [
        if (widget.conversation.subjects.isNotEmpty)
          Container(width: double.infinity, padding: const EdgeInsets.fromLTRB(14, 8, 14, 8), color: const Color(0xFFE7F4F1), child: Row(children: [const Icon(Icons.menu_book_outlined, size: 16, color: _chatTeal), const SizedBox(width: 7), Expanded(child: Text('Class topics: ${widget.conversation.subjects.join(', ')}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _chatTeal, fontSize: 12, fontWeight: FontWeight.w600)))])),
        if (widget.conversation.requestIds.length > 1)
          Container(color: const Color(0xFFE7F4F1), padding: const EdgeInsets.symmetric(horizontal: 12), child: DropdownButtonFormField<int?>(
            value: _relatedRequestId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Link new message to a class (optional)', border: InputBorder.none, isDense: true),
            items: [const DropdownMenuItem<int?>(value: null, child: Text('General conversation')), ...widget.conversation.requestIds.map((id) => DropdownMenuItem<int?>(value: id, child: Text('Class / booking #$id')))],
            onChanged: (value) => setState(() => _relatedRequestId = value),
          )),
        Expanded(child: _loading
            ? const Center(child: CircularProgressIndicator(color: _chatTeal))
            : messages.isEmpty
                ? Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.chat_bubble_outline_rounded, size: 48, color: Color(0xFF9AA9A6)), const SizedBox(height: 12), const Text('Start your conversation', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: _chatInk)), const SizedBox(height: 6), Text('Ask about subjects, schedules, timings, or learning topics with ${widget.conversation.otherName}.', textAlign: TextAlign.center, style: const TextStyle(color: Colors.blueGrey))])))
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[index];
                      final mine = message.senderUserId == _myUserId;
                      return Align(
                        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .78),
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
                            decoration: BoxDecoration(color: mine ? _chatTeal : Colors.white, borderRadius: BorderRadius.only(topLeft: const Radius.circular(16), topRight: const Radius.circular(16), bottomLeft: Radius.circular(mine ? 16 : 4), bottomRight: Radius.circular(mine ? 4 : 16)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(.04), blurRadius: 5, offset: const Offset(0, 2))]),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              if (!mine) Padding(padding: const EdgeInsets.only(bottom: 3), child: Text(message.senderName, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _chatTeal))),
                              Text(message.messageText, style: TextStyle(color: mine ? Colors.white : _chatInk, fontSize: 14, height: 1.3)),
                              const SizedBox(height: 4),
                              Text(_format(message.sentAt), style: TextStyle(color: mine ? Colors.white70 : Colors.blueGrey, fontSize: 9)),
                            ]),
                          ),
                        ),
                      );
                    },
                  )),
        if (_error != null && !_loading) Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12))),
        SafeArea(top: false, child: Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: TextField(controller: _text, minLines: 1, maxLines: 5, maxLength: 2000, textCapitalization: TextCapitalization.sentences, onSubmitted: (_) => _send(), decoration: InputDecoration(counterText: '', hintText: 'Message your ${widget.conversation.otherRole.toLowerCase()}…', filled: true, fillColor: _chatBg, contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11), border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none)))),
            const SizedBox(width: 8),
            SizedBox(width: 46, height: 46, child: IconButton.filled(onPressed: _sending ? null : _send, style: IconButton.styleFrom(backgroundColor: _chatTeal, foregroundColor: Colors.white), icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send_rounded, size: 20))),
          ]),
        )),
      ]),
    );
  }
}

class _MessageState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onRetry;
  const _MessageState({required this.icon, required this.title, required this.message, this.onRetry});
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 46, color: const Color(0xFF93A5A1)), const SizedBox(height: 14), Text(title, textAlign: TextAlign.center, style: const TextStyle(color: _chatInk, fontSize: 17, fontWeight: FontWeight.w800)), const SizedBox(height: 7), Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.blueGrey)), if (onRetry != null) ...[const SizedBox(height: 14), OutlinedButton(onPressed: onRetry, child: const Text('Try again'))]])));
}
