import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/api/api_client.dart';
import 'core/providers/auth_provider.dart';
import 'core/providers/call_history_provider.dart';
import 'core/providers/chat_provider.dart';
import 'core/providers/co_organizer_provider.dart';
import 'core/providers/notification_provider.dart';
import 'core/providers/event_provider.dart';
import 'core/providers/theme_provider.dart';
import 'core/providers/ticket_provider.dart';
import 'core/router/app_router.dart';
import 'core/services/call_readiness_service.dart';
import 'core/services/call_service.dart';
import 'core/services/channel_attribution.dart';
import 'core/services/support_service.dart';
import 'core/services/user_channel_service.dart';
import 'theme/app_theme.dart';
import 'dart:async';

/// Écrans (sans paramètre) qu'une annonce admin `broadcast` peut cibler.
/// Toute autre valeur de `screen` est ignorée → on ouvre les notifications.
const Set<String> _allowedBroadcastScreens = {
  'notifications',
  'feed',
  'my-events',
  'my-tickets',
  'saved-events',
  'plans',
  'help',
  'support',
  'settings',
};

class TrackPartyApp extends ConsumerStatefulWidget {
  const TrackPartyApp({super.key});

  @override
  ConsumerState<TrackPartyApp> createState() => _TrackPartyAppState();
}

class _TrackPartyAppState extends ConsumerState<TrackPartyApp> {
  @override
  void initState() {
    super.initState();
    _setupFcmListeners();
    _setupCallService();
    _setupCallListener();
    _setupCallKitListener();
    _requestCallPermissions();
    _setupDeepLinks();
    _setupRoleRevokedListener();
  }

  /// Autorisations nécessaires pour qu'un appel entrant s'affiche en plein écran
  /// même app en arrière-plan / tuée / écran verrouillé.
  /// NB : sur certains constructeurs (Xiaomi/MIUI, Oppo/ColorOS, Samsung…), le
  /// réveil d'un appel quand l'app est TOTALEMENT fermée exige en plus que
  /// l'utilisateur retire l'app de l'optimisation batterie — non demandable de
  /// façon fiable par programme (restriction OS), à documenter dans l'onboarding.
  Future<void> _requestCallPermissions() async {
    if (!Platform.isAndroid) return;
    try {
      await FlutterCallkitIncoming.requestNotificationPermission({
        'rationaleMessagePermission':
            'TrackParty a besoin des notifications pour t\'avertir des appels et messages.',
        'postNotificationMessageRequired':
            'Autorise les notifications dans les réglages pour recevoir les appels.',
      });
      // Android 14+ : autorisation d'affichage plein écran (full-screen intent).
      // Demandée automatiquement une seule fois ; ensuite via Paramètres >
      // Appels en arrière-plan (sinon la page système revient à chaque démarrage).
      final canFull = await FlutterCallkitIncoming.canUseFullScreenIntent();
      if (canFull == false &&
          await CallReadinessService.shouldAutoAskFullScreenIntent()) {
        await FlutterCallkitIncoming.requestFullIntentPermission();
      }
    } catch (_) {}
  }

  /// Réagit aux actions de l'écran d'appel natif (CallKit) : décrocher / refuser.
  void _setupCallKitListener() {
    FlutterCallkitIncoming.onEvent.listen((event) async {
      if (event == null) return;
      final body = event.body;
      final extra = (body is Map && body['extra'] is Map)
          ? Map<String, dynamic>.from(body['extra'] as Map)
          : <String, dynamic>{};
      final callId = (extra['call_id'] ?? '').toString();

      switch (event.event) {
        case Event.actionCallAccept:
          await _handleCallKitAccept(extra);
        case Event.actionCallDecline:
          await CallService().declineFromCallKit(callId);
        case Event.actionCallEnded:
        case Event.actionCallTimeout:
          final s = CallService().state;
          if (s.callId == callId && s.status == CallStatus.incoming) {
            await CallService().leaveCall();
          }
        default:
          break;
      }
    });
    // App lancée À FROID par « Répondre » : l'événement d'acceptation part
    // avant que Flutter n'écoute (il est perdu) → on relit les appels CallKit
    // déjà acceptés au démarrage.
    _resumeAcceptedCallKitCall();
  }

  Future<void> _resumeAcceptedCallKitCall() async {
    try {
      final calls = await FlutterCallkitIncoming.activeCalls();
      if (calls is! List) return;
      for (final c in calls) {
        if (c is! Map || c['isAccepted'] != true) continue;
        final extra = c['extra'] is Map
            ? Map<String, dynamic>.from(c['extra'] as Map)
            : <String, dynamic>{};
        await _handleCallKitAccept(extra);
        break;
      }
    } catch (e) {
      debugPrint('📞 activeCalls CallKit illisible: $e');
    }
  }

  final Set<String> _callKitAccepting = {};

  /// Décroché depuis l'écran natif (app en arrière-plan OU tuée) : affiche
  /// l'écran d'appel (« Connexion… ») et rejoint l'appel. Idempotent : à froid,
  /// l'événement et la relecture des appels actifs peuvent arriver tous deux.
  Future<void> _handleCallKitAccept(Map<String, dynamic> extra) async {
    final callId = (extra['call_id'] ?? '').toString();
    final cs = CallService();
    if (callId.isEmpty || cs.wasEndedLocally(callId)) return;
    if (!_callKitAccepting.add(callId)) return;
    try {
      final current = cs.state;
      if (current.callId == callId && current.status != CallStatus.incoming) {
        return; // déjà en cours de connexion / connecté
      }
      // Laisser le routeur se monter (démarrage à froid) avant de pousser
      // l'écran d'appel.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final avatar = extra['caller_avatar']?.toString();
      cs.notifyIncomingCall(
        callId: callId,
        callType: (extra['call_type'] ?? 'audio').toString(),
        roomId: (extra['room_id'] ?? '').toString(),
        isGroup: (extra['is_group']?.toString().toLowerCase() ?? '') == 'true',
        callerName: extra['caller_name']?.toString(),
        callerAvatarUrl: (avatar?.isNotEmpty ?? false) ? avatar : null,
        ring: false, // déjà décroché : pas de sonnerie
      );
      try {
        await cs.acceptCall();
      } catch (_) {}
    } finally {
      _callKitAccepting.remove(callId);
    }
  }

  void _setupCallService() {
    // Injecter le Dio dans le CallService singleton
    final dio = ref.read(dioProvider);
    CallService().init(dio);
  }

  void _setupCallListener() {
    // Connecter le canal utilisateur dès que l'auth est confirmée
    ref.listenManual(authNotifierProvider, (_, next) {
      next.whenData((state) {
        if (state is AuthAuthenticated) {
          UserChannelService().connect();
          // Uniquement pour un compte vérifié : sinon la redirection force
          // /verify-email et le prompt unique serait « consommé » sans s'afficher.
          if (state.user.isVerified) _maybePromptCallReadiness();
        } else {
          UserChannelService().disconnect();
        }
      });
    });

    // Afficher l'écran appel entrant quand le statut passe à 'incoming'
    CallService().stateNotifier.addListener(_onCallStateChanged);
  }

  StreamSubscription? _roleRevokedSub;

  /// Popup instantanée quand un co-organisateur/staff se fait retirer son rôle
  /// pendant que l'app est ouverte (canal WS personnel, event `role_revoked`).
  void _setupRoleRevokedListener() {
    _roleRevokedSub = UserChannelService().roleRevoked.listen((data) {
      if (!mounted) return;
      _showRoleRevokedDialog(data);
    });
  }

  void _showRoleRevokedDialog(Map<String, dynamic> data) {
    final context = ref
        .read(routerProvider)
        .routerDelegate
        .navigatorKey
        .currentContext;
    if (context == null) return;

    final eventId = data['event_id'] as String?;
    final eventTitle = (data['event_title'] as String?) ?? 'cet événement';
    final role = data['role'] as String?;
    final actorName = (data['actor_name'] as String?) ?? "L'organisateur";
    final roleLabel = role == 'co_organizer' ? 'co-organisateur' : 'staff';

    // Les écrans qui dépendaient de ce rôle (dashboard event, listes staff…)
    // doivent perdre l'accès dès maintenant, pas seulement au prochain refresh.
    if (eventId != null) {
      ref.invalidate(eventDetailProvider(eventId));
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Accès retiré'),
        content: Text(
          '$actorName t\'a retiré du rôle $roleLabel sur "$eventTitle".',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  /// Après login : propose UNE fois l'écran « Appels en arrière-plan » si le
  /// téléphone n'est pas encore exempté d'optimisation batterie (Android, et
  /// tant que l'utilisateur n'a pas désactivé le rappel).
  Future<void> _maybePromptCallReadiness() async {
    // shouldAutoPrompt pose lui-même le drapeau « déjà proposé » (une fois).
    if (!await CallReadinessService.shouldAutoPrompt()) return;
    // Laisser la redirection post-login atterrir (sur /feed) avant de pousser.
    await Future.delayed(const Duration(milliseconds: 1400));
    if (!mounted) return;
    ref.read(routerProvider).push('/calls/background');
  }

  void _onCallStateChanged() {
    if (!mounted) return;
    final s = CallService().state;
    if (s.status == CallStatus.incoming) {
      final router = ref.read(routerProvider);
      router.push('/call/incoming');
    }
  }

  @override
  void dispose() {
    CallService().stateNotifier.removeListener(_onCallStateChanged);
    _roleRevokedSub?.cancel();
    super.dispose();
  }

  // Canal natif Android pour afficher une notif locale au premier plan.
  static const _androidNotif = MethodChannel('trackparty/notifications');

  /// Android : FCM n'affiche PAS les notifications quand l'app est au premier
  /// plan → on poste une notif locale (bannière + son) nous-mêmes. iOS est géré
  /// par `setForegroundNotificationPresentationOptions` (cf main.dart).
  void _showForegroundNotification(RemoteMessage message) {
    if (!Platform.isAndroid) return;
    final n = message.notification;
    if (n == null)
      return; // messages data-only (appels, contrôle) → pas de bannière
    _androidNotif
        .invokeMethod('show', {
          'title': n.title ?? 'TrackParty',
          'body': n.body ?? '',
        })
        .catchError((_) {});
  }

  void _setupFcmListeners() {
    // Foreground: app is open, message arrives → notif locale + refresh in-app
    FirebaseMessaging.onMessage.listen((message) {
      _showForegroundNotification(message);
      ref.invalidate(notificationsProvider);
      _maybeRefreshUser(message);
      _maybeRefreshTickets(message);
      _maybeRefreshCalls(message);
      _maybeRefreshProfileBadge(message);
      _maybeResyncChatThread(message);
    });

    // Background: user taps a notification from the system tray → navigate + refresh
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      ref.invalidate(notificationsProvider);
      _maybeRefreshUser(message);
      _maybeRefreshTickets(message);
      _maybeRefreshCalls(message);
      _maybeRefreshProfileBadge(message);
      _maybeResyncChatThread(message);
      _navigateFromMessage(message);
    });

    // Terminated: user tapped the notification that launched the app
    FirebaseMessaging.instance.getInitialMessage().then((message) {
      if (message == null) return;
      ref.invalidate(notificationsProvider);
      _maybeRefreshUser(message);
      _maybeRefreshTickets(message);
      _maybeRefreshCalls(message);
      _maybeRefreshProfileBadge(message);
      _maybeResyncChatThread(message);
      // Use addPostFrameCallback to ensure the router is ready
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navigateFromMessage(message);
      });
    });
  }

  /// Resynchronise l'utilisateur en live quand une notification le concernant
  /// arrive (ex. décision de vérification d'identité par l'admin OU par n8n).
  /// Les écrans qui observent `authNotifierProvider` (profil, vérification) se
  /// mettent alors à jour immédiatement, sans quitter l'app.
  void _maybeRefreshUser(RemoteMessage message) {
    final data = message.data;
    final type = (data['type'] ?? '').toString();
    final category = (data['category'] ?? '').toString();
    if (category == 'identity' || type.startsWith('identity_')) {
      ref.read(authNotifierProvider.notifier).refreshUser();
    }
  }

  /// Quand un push lié aux billets arrive (transfert reçu, promotion liste
  /// d'attente…), on purge le cache des billets : le destinataire d'un transfert
  /// doit récupérer le NOUVEAU token, sinon son QR (ancien token) échoue au scan.
  void _maybeRefreshTickets(RemoteMessage message) {
    final data = message.data;
    final type = (data['type'] ?? '').toString();
    if (type == 'ticket_transferred' || type == 'waitlist_promoted') {
      ref.invalidate(myTicketsProvider);
      final eventId = data['event_id'];
      if (eventId is String && eventId.isNotEmpty) {
        ref.invalidate(myTicketProvider(eventId));
      }
    }
  }

  // Message reçu pour une salle dont la conversation est en mémoire : on force
  // un rattrapage REST (le WebSocket de la salle a pu être coupé par l'OS sans
  // qu'on le sache → sinon le message n'apparaît qu'au redémarrage de l'app).
  void _maybeResyncChatThread(RemoteMessage message) {
    if ((message.data['type'] ?? '').toString() != 'new_message') return;
    final roomId = (message.data['room_id'] ?? '').toString();
    if (roomId.isEmpty || !ref.exists(chatThreadProvider(roomId))) return;
    ref.read(chatThreadProvider(roomId).notifier).resync();
  }

  // Bulle de l'onglet Profil : resynchronise les compteurs qui ne viennent pas
  // de la liste des notifications (support, invitations co-organisateur).
  void _maybeRefreshProfileBadge(RemoteMessage message) {
    final type = (message.data['type'] ?? '').toString();
    if (type == 'support_reply') ref.invalidate(supportUnreadProvider);
    if (type == 'co_org_invite') ref.invalidate(coOrganizerInvitationsProvider);
  }

  // Appel manqué reçu → rafraîchit l'historique et donc la pastille du header.
  void _maybeRefreshCalls(RemoteMessage message) {
    final type = (message.data['type'] ?? '').toString();
    if (type == 'missed_call') {
      ref.invalidate(callHistoryProvider);
    }
  }

  void _setupDeepLinks() async {
    final appLinks = AppLinks();

    // App lancée depuis un deeplink (cold start)
    try {
      final initial = await appLinks.getInitialLink();
      if (initial != null) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _handleDeepLink(initial),
        );
      }
    } catch (_) {}

    // App déjà en cours (foreground / background)
    appLinks.uriLinkStream.listen(_handleDeepLink, onError: (_) {});
  }

  Future<void> _pushRoute(String route, {Object? extra}) async {
    if (!mounted) return;
    var authValue = ref.read(authNotifierProvider);
    if (authValue.isLoading) {
      try {
        final resolved = await ref.read(authNotifierProvider.future);
        if (!mounted) return;
        authValue = AsyncData(resolved);
      } catch (_) {
        return;
      }
    }
    if (authValue.valueOrNull is! AuthAuthenticated) return;

    final router = ref.read(routerProvider);
    final loc = router.routerDelegate.currentConfiguration.uri.path;
    if (loc == '/splash') {
      router.go('/feed');
    }
    router.push(route, extra: extra);
  }

  void _handleDeepLink(Uri uri) {
    if (!mounted) return;
    // Lien de suivi promoteur (?src=) : mémorisé pour attribuer l'achat.
    final eventId = deepLinkEventId(uri);
    if (eventId != null) ChannelAttribution.recordFromUri(eventId, uri);
    final route = parseDeepLinkRoute(uri);
    if (route != null) {
      _pushRoute(route);
    }
  }

  void _navigateFromMessage(RemoteMessage message) {
    final data = message.data;
    final type = data['type'] as String?;

    switch (type) {
      case 'new_message':
      case 'missed_call':
        final roomId = data['room_id'];
        if (roomId != null) {
          _pushRoute('/chat/$roomId');
          return;
        }

      case 'co_org_invite':
        _pushRoute('/co-organizer-invitations');
        return;

      case 'invitation':
      case 'invitation_accepted':
        _pushRoute('/invitations');
        return;

      case 'broadcast':
        // Annonce admin : ouvre l'écran ciblé si fourni ET autorisé, sinon les notifs.
        // Whitelist : on ne route jamais vers une route arbitraire issue du payload.
        final screen = (data['screen'] ?? '').toString();
        _pushRoute(
          _allowedBroadcastScreens.contains(screen)
              ? '/$screen'
              : '/notifications',
        );
        return;

      case 'new_follower':
        final followerId = data['follower_id'];
        if (followerId != null) {
          _pushRoute('/promoter/$followerId');
          return;
        }
        _pushRoute('/notifications');
        return;

      case 'co_org_accepted':
        final eventId = data['event_id'];
        if (eventId != null) {
          _pushRoute('/event/$eventId/dashboard', extra: {'title': ''});
          return;
        }

      case 'resale_interest':
        final listingId = data['listing_id'];
        if (listingId != null) {
          _pushRoute('/resale/$listingId');
          return;
        }
        _pushRoute('/resale');
        return;

      case 'transfer_approval':
        final eventId = data['event_id'];
        if (data['screen'] == 'transfer_requests' && eventId != null) {
          _pushRoute('/event/$eventId/transfer-requests', extra: {'title': ''});
          return;
        }
        _pushRoute('/my-tickets');
        return;

      case 'transfer_approved':
      case 'transfer_rejected':
      case 'ticket_transferred':
      case 'waitlist_promoted':
      case 'in_kind_accepted':
        _pushRoute('/my-tickets');
        return;

      case 'in_kind_proposal':
        final eventId = data['event_id'];
        if (eventId != null) {
          _pushRoute('/event/$eventId/in-kind-proposals', extra: {'title': ''});
          return;
        }
    }

    // Types avec event_id : event_reminder, event_updated, event_cancelled,
    // participation_confirmed, waitlist_promoted, new_review, review_reply, review_request, checkin_review
    final eventId = data['event_id'];
    if (eventId != null) {
      final screen = data['screen'] as String?;
      if (screen == 'event_rate') {
        _pushRoute('/event/$eventId/rate');
      } else {
        _pushRoute('/event/$eventId');
      }
      return;
    }

    _pushRoute('/notifications');
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      title: 'TrackParty',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      locale: const Locale('fr', 'FR'),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('fr', 'FR'), Locale('en', 'US')],
    );
  }
}

/// Convertit un URI deep link (`trackparty://event/{id}[/scan]?invite=CODE` ou
/// `https://trackparty.vercel.app/event/{id}[/scan]?invite=CODE`) en route interne
/// GoRouter, ou `null` si l'URI ne correspond à aucune route gérée.
/// Identifiant d'événement d'un deep link `…/event/{id}…`, sinon null.
String? deepLinkEventId(Uri uri) {
  final segments = [
    if (uri.scheme == 'trackparty' && uri.host.isNotEmpty) uri.host,
    ...uri.pathSegments.where((s) => s.isNotEmpty),
  ];
  return (segments.length >= 2 && segments[0] == 'event') ? segments[1] : null;
}

String? parseDeepLinkRoute(Uri uri) {
  final segments = [
    if (uri.scheme == 'trackparty' && uri.host.isNotEmpty) uri.host,
    ...uri.pathSegments.where((s) => s.isNotEmpty),
  ];
  if (segments.length >= 3 && segments[0] == 'event' && segments[2] == 'scan') {
    return '/event/${segments[1]}/scan';
  }
  if (segments.length >= 2 && segments[0] == 'event') {
    final invite = uri.queryParameters['invite'];
    return Uri(
      path: '/event/${segments[1]}',
      queryParameters: (invite != null && invite.isNotEmpty)
          ? {'invite': invite}
          : null,
    ).toString();
  }
  return null;
}
