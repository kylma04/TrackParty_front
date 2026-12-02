import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../config/env.dart';
import '../models/chat_model.dart';
import 'token_storage.dart';

final chatWebSocketServiceProvider = Provider.autoDispose
    .family<ChatWebSocketService, String>((ref, roomId) {
  final service = ChatWebSocketService(roomId);
  ref.onDispose(service.disconnect);
  return service;
});

/// WebSocket d'une salle de chat.
///
/// Robustesse mobile : la connexion est **reconnectée automatiquement** quand
/// elle tombe (réseau instable, app mise en arrière-plan par l'OS, timeout du
/// proxy…), avec un backoff exponentiel. Au retour au premier plan
/// (`AppLifecycleState.resumed`), on force une reconnexion immédiate. À chaque
/// reconnexion réussie, on émet sur [reconnected] pour que le provider
/// re-synchronise via REST les messages reçus pendant la coupure (le WS ne
/// rejoue pas l'historique).
class ChatWebSocketService with WidgetsBindingObserver {
  final String roomId;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  final _messageCtrl       = StreamController<ChatMessage>.broadcast();
  final _typingCtrl        = StreamController<TypingEvent>.broadcast();
  final _recordingCtrl     = StreamController<RecordingEvent>.broadcast();
  final _reactionCtrl      = StreamController<ReactionEvent>.broadcast();
  final _readReceiptCtrl   = StreamController<ReadReceiptEvent>.broadcast();
  final _presenceCtrl      = StreamController<PresenceEvent>.broadcast();
  final _reconnectedCtrl   = StreamController<void>.broadcast();

  bool _connected = false;
  bool _everConnected = false;
  bool _manualClose = false;
  int _retryCount = 0;
  Timer? _reconnectTimer;

  // Paliers de backoff (secondes) entre deux tentatives de reconnexion.
  static const _backoff = [1, 2, 4, 8, 15, 30];

  ChatWebSocketService(this.roomId) {
    WidgetsBinding.instance.addObserver(this);
  }

  Stream<ChatMessage>      get messages     => _messageCtrl.stream;
  Stream<TypingEvent>      get typing       => _typingCtrl.stream;
  Stream<RecordingEvent>   get recording    => _recordingCtrl.stream;
  Stream<ReactionEvent>    get reactions    => _reactionCtrl.stream;
  Stream<ReadReceiptEvent> get readReceipts => _readReceiptCtrl.stream;
  Stream<PresenceEvent>    get presence     => _presenceCtrl.stream;

  /// Émet à chaque reconnexion réussie (après une coupure). Le provider doit
  /// alors recharger les messages via REST pour rattraper ceux manqués.
  Stream<void> get reconnected => _reconnectedCtrl.stream;

  bool get isConnected => _connected;

  // Incrémenté à chaque tentative : une tentative dépassée par une plus récente
  // (ex. _forceReconnect pendant un handshake) s'abandonne sans rien toucher.
  int _attempt = 0;

  Future<void> connect() async {
    if (_connected || _manualClose) return;
    final attempt = ++_attempt;
    WebSocketChannel? channel;
    try {
      final token = await TokenStorage.getAccessToken();
      if (token == null || attempt != _attempt) return;

      // Jeton dans l'en-tête Authorization, JAMAIS dans l'URL (logs serveur).
      final uri = Uri.parse('${Env.wsBaseUrl}/chat/$roomId/');
      // pingInterval : un ping toutes les 15 s ; sans pong, le socket est fermé
      // → onDone → reconnexion. Indispensable sur mobile : l'OS coupe souvent la
      // connexion en arrière-plan SANS fermeture propre (socket « zombie » : on se
      // croit connecté mais plus rien n'arrive → messages invisibles jusqu'au
      // redémarrage de l'app).
      channel = IOWebSocketChannel.connect(
        uri,
        headers: {'Authorization': 'Bearer $token'},
        pingInterval: const Duration(seconds: 15),
        connectTimeout: const Duration(seconds: 10),
      );
      // Attendre l'établissement réel : `ready` lève sur échec de handshake
      // (403, DNS, réseau) → capté par le catch → reconnexion propre (sinon
      // l'erreur s'échappe en exception async non gérée). Timeout : un handshake
      // qui ne répond jamais ne doit pas bloquer l'ouverture de la conversation.
      await channel.ready.timeout(const Duration(seconds: 12));
      if (_manualClose || attempt != _attempt) {
        await channel.sink.close();
        return;
      }
      _channel = channel;
      _connected = true;
      _retryCount = 0;

      _sub?.cancel();
      _sub = channel.stream.listen(
        _onData,
        onDone:  _onDisconnected,
        onError: (_) => _onDisconnected(),
        cancelOnError: false,
      );

      // Reconnexion réussie : prévenir le provider pour qu'il rattrape les
      // messages reçus pendant la coupure. (Au tout premier connect, rien à
      // rattraper.)
      if (_everConnected && !_reconnectedCtrl.isClosed) {
        _reconnectedCtrl.add(null);
      }
      _everConnected = true;
    } catch (_) {
      try { channel?.sink.close(); } catch (_) {}
      if (attempt != _attempt) return;
      _connected = false;
      _scheduleReconnect();
    }
  }

  void _onData(dynamic raw) {
    // Première frame reçue après (re)connexion : la liaison est vivante, on
    // remet le backoff à zéro.
    _retryCount = 0;
    try {
      final data = jsonDecode(raw as String) as Map<String, dynamic>;
      final type = data['type'] as String?;
      if (type == 'message') {
        _messageCtrl.add(ChatMessage.fromWsEvent(data));
      } else if (type == 'typing') {
        _typingCtrl.add(TypingEvent(
          userId:   data['user_id'] as String,
          userName: data['user_name'] as String,
        ));
      } else if (type == 'recording') {
        _recordingCtrl.add(RecordingEvent(
          userId:   data['user_id'] as String,
          userName: data['user_name'] as String,
          state:    data['state'] as bool? ?? true,
        ));
      } else if (type == 'reaction') {
        final rawReactions = data['reactions'] as List<dynamic>;
        _reactionCtrl.add(ReactionEvent(
          messageId: data['message_id'] as String,
          reactions: rawReactions
              .map((e) => MessageReaction.fromJson(e as Map<String, dynamic>))
              .toList(),
        ));
      } else if (type == 'read_receipt') {
        final readAtStr = data['read_at'] as String?;
        if (readAtStr != null) {
          _readReceiptCtrl.add(ReadReceiptEvent(
            userId: data['user_id'] as String,
            readAt: DateTime.parse(readAtStr),
          ));
        }
      } else if (type == 'presence') {
        _presenceCtrl.add(PresenceEvent(
          userId: data['user_id'] as String,
          online: data['online'] as bool? ?? false,
        ));
      }
    } catch (_) {}
  }

  void _onDisconnected() {
    _connected = false;
    _sub?.cancel();
    _sub = null;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_manualClose) return;
    _reconnectTimer?.cancel();
    final delay = _backoff[_retryCount.clamp(0, _backoff.length - 1)];
    if (_retryCount < _backoff.length - 1) _retryCount++;
    _reconnectTimer = Timer(Duration(seconds: delay), connect);
  }

  DateTime? _backgroundedAt;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_manualClose) return;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _backgroundedAt ??= DateTime.now();
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    final wasAway = _backgroundedAt != null &&
        DateTime.now().difference(_backgroundedAt!) > const Duration(seconds: 3);
    _backgroundedAt = null;
    // Retour au premier plan : l'OS a probablement tué le socket en arrière-plan,
    // parfois sans qu'on en soit notifié (`_connected` reste vrai). On ne s'y fie
    // pas : après une vraie absence, on repart sur une connexion neuve — la
    // reconnexion émet [reconnected] → le provider rattrape via REST.
    if (!_connected || wasAway) {
      _forceReconnect();
    }
  }

  /// Ferme la connexion courante (sans déclencher le backoff) et en ouvre une neuve.
  void _forceReconnect() {
    _reconnectTimer?.cancel();
    _retryCount = 0;
    _sub?.cancel();
    _sub = null;
    try { _channel?.sink.close(); } catch (_) {}
    _channel = null;
    _connected = false;
    _attempt++; // abandonne un éventuel handshake en cours
    // Considéré comme une reconnexion même si le 1er connect n'avait pas abouti :
    // il faut rattraper ce qui est arrivé pendant l'absence.
    _everConnected = true;
    connect();
  }

  void sendText(String content, {bool attachEvent = true}) {
    _send({'type': 'text', 'content': content, 'attach_event': attachEvent});
  }

  void sendEventInvite(String eventId) {
    _send({'type': 'event_invite', 'content': '', 'event_invite_id': eventId});
  }

  void sendTyping() {
    _send({'type': 'typing'});
  }

  void sendRecording(bool state) {
    _send({'type': 'recording', 'state': state});
  }

  void _send(Map<String, dynamic> payload) {
    if (!_connected || _channel == null) return;
    _channel!.sink.add(jsonEncode(payload));
  }

  void disconnect() {
    _manualClose = true;
    _reconnectTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _sub = null;
    _channel?.sink.close();
    _connected = false;
    if (!_messageCtrl.isClosed)      _messageCtrl.close();
    if (!_typingCtrl.isClosed)       _typingCtrl.close();
    if (!_recordingCtrl.isClosed)    _recordingCtrl.close();
    if (!_reactionCtrl.isClosed)     _reactionCtrl.close();
    if (!_readReceiptCtrl.isClosed)  _readReceiptCtrl.close();
    if (!_presenceCtrl.isClosed)     _presenceCtrl.close();
    if (!_reconnectedCtrl.isClosed)  _reconnectedCtrl.close();
  }
}

class TypingEvent {
  final String userId;
  final String userName;
  const TypingEvent({required this.userId, required this.userName});
}

class RecordingEvent {
  final String userId;
  final String userName;
  final bool state; // true = enregistre, false = arrêté
  const RecordingEvent({required this.userId, required this.userName, required this.state});
}

class ReactionEvent {
  final String messageId;
  final List<MessageReaction> reactions;
  const ReactionEvent({required this.messageId, required this.reactions});
}

class ReadReceiptEvent {
  final String userId;
  final DateTime readAt;
  const ReadReceiptEvent({required this.userId, required this.readAt});
}

class PresenceEvent {
  final String userId;
  final bool online;
  const PresenceEvent({required this.userId, required this.online});
}
