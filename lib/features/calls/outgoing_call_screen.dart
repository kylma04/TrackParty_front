import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../core/services/call_service.dart';
import '../../theme/colors.dart';
import '../../theme/gradients.dart';
import '../../theme/haptics.dart';

class OutgoingCallScreen extends StatefulWidget {
  final String callType;
  final String remoteUserName;
  final String? remoteUserAvatarUrl;

  const OutgoingCallScreen({
    super.key,
    required this.callType,
    required this.remoteUserName,
    this.remoteUserAvatarUrl,
  });

  @override
  State<OutgoingCallScreen> createState() => _OutgoingCallScreenState();
}

class _OutgoingCallScreenState extends State<OutgoingCallScreen> {
  bool _popped = false;

  // Aperçu caméra locale pendant la sonnerie (appel vidéo)
  final _localRenderer = RTCVideoRenderer();
  bool _rendererReady  = false;

  @override
  void initState() {
    super.initState();
    if (widget.callType == 'video') _initLocalPreview();
    CallService().stateNotifier.addListener(_onStateChanged);
  }

  Future<void> _initLocalPreview() async {
    await _localRenderer.initialize();
    _localRenderer.srcObject = CallService().state.localStream;
    if (mounted) setState(() => _rendererReady = true);
  }

  @override
  void dispose() {
    _localRenderer.dispose();
    CallService().stateNotifier.removeListener(_onStateChanged);
    super.dispose();
  }

  void _onStateChanged() {
    if (!mounted || _popped) return;
    final s = CallService().state;
    // Mettre à jour le renderer si le stream est disponible après coup
    if (widget.callType == 'video' && _rendererReady) {
      _localRenderer.srcObject = s.localStream;
    }
    if (s.status == CallStatus.active) {
      _popped = true;
      // Via go_router (route /call/active) : un écran ajouté hors routeur
      // disparaît à la moindre reconstruction de la navigation.
      GoRouter.of(context).pushReplacement('/call/active');
    } else if (s.status == CallStatus.idle) {
      _pop();
    } else if (s.status == CallStatus.connecting) {
      setState(() {}); // « Sonnerie… » → « Connexion… »
    }
  }

  void _pop() {
    if (!mounted || _popped) return;
    _popped = true;
    Navigator.pop(context);
  }

  void _hangup() {
    Haptics.heavy();
    _pop();
    CallService().leaveCall().catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final isVideo = widget.callType == 'video';
    final isGroup = CallService().state.isGroup;

    return PopScope(
      canPop: false,
      // `didPop` = la page a DÉJÀ été retirée par le code (fin d'appel,
      // remplacement…) : surtout ne pas raccrocher. Seul un vrai geste
      // retour de l'utilisateur (didPop == false) annule l'appel.
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _hangup();
      },
      child: Scaffold(
        backgroundColor: kCallBg,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Fond : aperçu caméra locale pour les appels vidéo
            if (isVideo && _rendererReady) ...[
              RTCVideoView(
                _localRenderer,
                mirror: true,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
              ),
              // Scrim sombre pour garder le texte lisible
              Container(color: kCallBg.withValues(alpha: 0.62)),
            ],

            // UI principale
            SafeArea(
              child: Column(
                children: [
                  const Spacer(flex: 2),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isVideo ? PhosphorIcons.videoCamera() : PhosphorIcons.phone(),
                        color: Colors.white38, size: 14,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        [
                          isVideo ? 'Appel vidéo' : 'Appel audio',
                          if (isGroup) 'de groupe',
                        ].join(' '),
                        style: const TextStyle(color: Colors.white38, fontSize: 13),
                      ),
                    ],
                  ),

                  const SizedBox(height: 40),

                  _PulsingOutgoingAvatar(
                    name: widget.remoteUserName,
                    avatarUrl: widget.remoteUserAvatarUrl,
                  ),

                  const SizedBox(height: 28),

                  Text(
                    widget.remoteUserName,
                    style: const TextStyle(
                      color: Colors.white, fontSize: 30,
                      fontWeight: FontWeight.w800, letterSpacing: -0.8,
                    ),
                  ),

                  const SizedBox(height: 12),

                  _StatusDotsText(
                    label: CallService().state.status == CallStatus.connecting
                        ? 'Connexion'
                        : 'Sonnerie',
                  ),

                  // Indicateur "Votre caméra est active" pour appel vidéo
                  if (isVideo) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(PhosphorIcons.videoCamera(),
                              color: Colors.white54, size: 12),
                          const SizedBox(width: 6),
                          const Text('Votre caméra est active',
                            style: TextStyle(
                                color: Colors.white54, fontSize: 12)),
                        ],
                      ),
                    ),
                  ],

                  const Spacer(flex: 3),

                  Semantics(
                    button: true, label: 'Raccrocher',
                    child: GestureDetector(
                      onTap: _hangup,
                      child: Container(
                        width: 68, height: 68,
                        decoration: const BoxDecoration(
                          color: kCallDecline,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(PhosphorIcons.phoneSlash(),
                            color: Colors.white, size: 28),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),
                  const Text('Raccrocher',
                    style: TextStyle(
                        color: Colors.white38, fontSize: 13,
                        fontWeight: FontWeight.w600)),

                  const SizedBox(height: 56),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Texte de statut animé ("Sonnerie…" / "Connexion…") ────────────────────────

class _StatusDotsText extends StatefulWidget {
  final String label;
  const _StatusDotsText({required this.label});

  @override
  State<_StatusDotsText> createState() => _StatusDotsTextState();
}

class _StatusDotsTextState extends State<_StatusDotsText> {
  int _dots = 1;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() => _dots = _dots % 3 + 1);
    });
  }

  @override
  void dispose() { _timer?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Text(
      '${widget.label}${'.' * _dots}',
      style: const TextStyle(color: Colors.white54, fontSize: 16),
    );
  }
}

// ── Avatar avec pulse ─────────────────────────────────────────────────────────

class _PulsingOutgoingAvatar extends StatefulWidget {
  final String name;
  final String? avatarUrl;
  const _PulsingOutgoingAvatar({required this.name, this.avatarUrl});

  @override
  State<_PulsingOutgoingAvatar> createState() => _PulsingOutgoingAvatarState();
}

class _PulsingOutgoingAvatarState extends State<_PulsingOutgoingAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1400))
      ..repeat(reverse: true);
    _scale   = Tween(begin: 1.0, end: 1.28).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
    _opacity = Tween(begin: 0.25, end: 0.0).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  String _initials() {
    final p = widget.name.trim().split(' ');
    if (p.length >= 2) return '${p[0][0]}${p[1][0]}'.toUpperCase();
    return widget.name.isNotEmpty ? widget.name[0].toUpperCase() : '?';
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        AnimatedBuilder(
          animation: _ctrl,
          builder: (_, _) => Transform.scale(
            scale: _scale.value,
            child: Container(
              width: 110, height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: kPrimary.withValues(alpha: _opacity.value),
              ),
            ),
          ),
        ),
        Container(
          width: 90, height: 90,
          decoration: const BoxDecoration(
              shape: BoxShape.circle, gradient: trackpartyGradient),
          child: widget.avatarUrl != null && widget.avatarUrl!.isNotEmpty
              ? ClipOval(child: CachedNetworkImage(
                  imageUrl: widget.avatarUrl!,
                  width: 90, height: 90, fit: BoxFit.cover))
              : Center(
                  child: Text(_initials(),
                    style: const TextStyle(
                        color: Colors.white, fontSize: 32,
                        fontWeight: FontWeight.w800)),
                ),
        ),
      ],
    );
  }
}
