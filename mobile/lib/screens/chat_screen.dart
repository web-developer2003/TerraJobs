import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/api_client.dart';
import '../core/config.dart';
import '../models/chat.dart';
import '../providers/auth_provider.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.jobId, this.withUserId});
  final int jobId;
  /// For hirers: the worker user-id they want to talk to. Required when there
  /// are multiple applicants. Workers don't need to set this.
  final int? withUserId;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<Message> _messages = [];
  int? _conversationId;
  int _meId = 0;
  WebSocketChannel? _channel;
  late ApiClient _api;
  String? _error;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthProvider>();
    _api = auth.api;
    _meId = auth.user!.id;
    _init();
  }

  Future<void> _init() async {
    try {
      // 1. Open / fetch the conversation for this job (optionally with a specific user).
      final convo = await _api.get(
        '/jobs/${widget.jobId}/conversation/',
        query: widget.withUserId != null ? {'with': widget.withUserId} : null,
      );
      _conversationId = convo['id'] as int?;
      // 2. Load history.
      final data = await _api.get('/conversations/$_conversationId/messages/');
      final results = data is Map ? (data['results'] ?? []) : data;
      if (mounted) {
        setState(() {
          _messages
            ..clear()
            ..addAll((results as List).map((m) => Message.fromJson(m)));
        });
      }
      _connectSocket();
      _jumpToBottom();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _connectSocket() {
    final token = _api.tokens.accessToken;
    final url = '${AppConfig.wsBase}/ws/chat/$_conversationId/?token=$token';
    _channel = WebSocketChannel.connect(Uri.parse(url));
    _channel!.stream.listen((event) {
      final data = jsonDecode(event);
      setState(() => _messages.add(Message.fromJson(data)));
      _jumpToBottom();
    }, onError: (_) {});
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    if (_channel != null) {
      _channel!.sink.add(jsonEncode({'text': text}));
    } else {
      // REST fallback if the socket is down.
      final m = await _api
          .post('/conversations/$_conversationId/messages/', body: {'text': text});
      setState(() => _messages.add(Message.fromJson(m)));
      _jumpToBottom();
    }
  }

  void _jumpToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _channel?.sink.close();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Chat')),
      body: Column(
        children: [
          Expanded(
            child: _error != null && _conversationId == null
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 16),
                        TextButton(
                          onPressed: () {
                            setState(() => _error = null);
                            _init();
                          },
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                : _conversationId == null
                    ? const Center(child: CircularProgressIndicator())
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.all(16),
                        itemCount: _messages.length,
                        itemBuilder: (_, i) {
                          final m = _messages[i];
                          final mine = m.senderId == _meId;
                          return Align(
                            alignment: mine
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.of(context).size.width * 0.72),
                              decoration: BoxDecoration(
                                color: mine
                                    ? scheme.primary
                                    : scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(m.text,
                                  style: TextStyle(
                                      color: mine ? Colors.white : null)),
                            ),
                          );
                        },
                      ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      decoration:
                          const InputDecoration(hintText: 'Message…'),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                      onPressed: _send, icon: const Icon(Icons.send)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
