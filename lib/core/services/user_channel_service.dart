import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../config/env.dart';
import 'call_service.dart';
import 'token_storage.dart';

/// Canal WebSocket personnel de l'utilisateur.
/// Reçoit les appels entrants, les annulations d'appels et les mises à jour de salles.
class UserChannelService with WidgetsBindingObserver {
  static final UserChannelService _instance = UserChannelService._();
  factory UserChannelService() => _instance;
  UserChannelService._() {
    WidgetsBinding.instance.addObserver(this);
  }

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  bool _connected = false;
  Timer? _reconnectTimer;

    final _roomsUpdatedCtrl  = StreamController<String>.broadcast();
  final _newMessageCtrl    = StreamController<Map<String, dynamic>>.broadcast();
  final _eventStatsCtrl    = StreamController<String>.broadcast();
  final _roleRevokedCtrl   = StreamController<Map<String, dynamic>>.broadcast();

  /// Émis quand la salle a été marquée comme lue (compteur → 0).
  Stream<String> get roomsUpdated => _roomsUpdatedCtrl.stream;

  /// Émis quand un nouveau message arrive dans une salle (mise à jour du preview).
  Stream<Map<String, dynamic>> get newMessages => _newMessageCtrl.stream;

  /// Émis avec l'ID de l'event quand ses stats (participants/stock) ont changé.
  Stream<String> get eventStatsUpdated => _eventStatsCtrl.stream;

  /// Émis quand le rôle de l'utilisateur (co-organisateur/staff) est révoqué
  /// sur un event, pour affichage d'une popup instantanée. Contient
  /// event_id, event_title, role, actor_id, actor_name.
  Stream<Map<String, dynamic>> get roleRevoked => _roleRevokedCtrl.stream;
  
  Future<void> connect() async {
    if (_connected) return;
    try {
      final token = await TokenStorage.getAccessToken();
      if (token == null) return;

      // Jeton dans l'en-tête Authorization, JAMAIS dans l'URL (sinon il
      // finit en clair dans les logs serveur / proxys).
      final uri = Uri.parse('${Env.wsBaseUrl}/user/');
      // Ping 15 s : détecte un socket coupé silencieusement par l'OS (zombie).
      _channel = IOWebSocketChannel.connect(
        uri,
        headers: {'Authorization': 'Bearer $token'},
        pingInterval: const Duration(seconds: 15),
        connectTimeout: const Duration(seconds: 10),
      );
      // Attendre l'établissement réel : `ready` lève sur échec (403, DNS) → capté
      // par le catch → reconnexion propre (sinon exception async non gérée).
      await _channel!.ready.timeout(const Duration(seconds: 12));
      _connected = true;

      _sub = _channel!.stream.listen(
        _onMessage,
        onDone:  _onDisconnected,
        onError: (_) => _onDisconnected(),
        cancelOnError: false,
      );
    } catch (_) {
      _connected = false;
      _scheduleReconnect();
    }
  }

  void _onMessage(dynamic raw) {
    try {
      final data = jsonDecode(raw as String) as Map<String, dynamic>;
      final type = data['type'] as String?;

      if (type == 'call_invite') {
        CallService().notifyIncomingCall(
          callId:          data['call_id'] as String,
          callType:        data['call_type'] as String,
          roomId:          data['room_id'] as String,
          isGroup:         data['is_group'] as bool? ?? false,
          callerName:      data['caller_name'] as String?,
          callerAvatarUrl: data['caller_avatar'] as String?,
        );
      } else if (type == 'call_cancelled') {
        CallService().cancelIncomingCall(data['call_id'] as String);
      } else if (type == 'rooms_updated') {
        final roomId = data['room_id'] as String?;
        if (roomId != null && !_roomsUpdatedCtrl.isClosed) {
          _roomsUpdatedCtrl.add(roomId);
        }//*************** */
        } else if (type == 'event_stats') {
          final eventId = data['event_id'] as String?;
          if (eventId != null && !_eventStatsCtrl.isClosed) {
            _eventStatsCtrl.add(eventId);
          }
        } else if (type == 'role_revoked') {
          if (!_roleRevokedCtrl.isClosed) _roleRevokedCtrl.add(data);
        } else if (type == 'new_message') {
          if (!_newMessageCtrl.isClosed) _newMessageCtrl.add(data);
        }
    } catch (_) {}//**** */
  }

  void _onDisconnected() {
    _connected = false;
    _sub?.cancel();
    _sub = null;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 5), connect);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Retour au premier plan : reconnecter tout de suite (l'OS coupe les
    // sockets en arrière-plan) au lieu d'attendre le timer de 5 s. `connect()`
    // est idempotent et ne fait rien si déjà connecté ou si l'user est déconnecté.
    if (state == AppLifecycleState.resumed && !_connected) {
      _reconnectTimer?.cancel();
      connect();
    }
  }

  void disconnect() {
    _reconnectTimer?.cancel();
    _sub?.cancel();
    _sub = null;
    try { _channel?.sink.close(); } catch (_) {}
    _channel = null;
    _connected = false;
  }
}
