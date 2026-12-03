import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/env.dart';
import '../../core/models/custom_category.dart';
import '../../core/models/event_model.dart';
import '../../core/providers/event_provider.dart';
import '../../core/services/event_service.dart';
import '../../theme/colors.dart';
import '../../theme/gradients.dart';
import '../../theme/shadows.dart';
import '../../theme/spacing.dart';
import '../../theme/theme_ext.dart';
import '../../widgets/tp_badge.dart';
import '../../widgets/tp_icons.dart';
import '../../widgets/attendance_sharing_sheet.dart';
import 'map_style.dart';
import '../../core/models/friends_going.dart';
import '../../widgets/friends_going_row.dart';

// ── Décodage de l'encoded polyline Google ─────────────────────────────────────

List<LatLng> _decodePolyline(String encoded) {
  final points = <LatLng>[];
  int index = 0;
  final len = encoded.length;
  int lat = 0, lng = 0;

  while (index < len) {
    int result = 1, shift = 0, b;
    do {
      b = encoded.codeUnitAt(index++) - 63 - 1;
      result += b << shift;
      shift += 5;
    } while (b >= 0x1f);
    lat += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);

    result = 1; shift = 0;
    do {
      b = encoded.codeUnitAt(index++) - 63 - 1;
      result += b << shift;
      shift += 5;
    } while (b >= 0x1f);
    lng += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);

    points.add(LatLng(lat / 1e5, lng / 1e5));
  }
  return points;
}

// ── Catégories ────────────────────────────────────────────────────────────────

class _Cat {
  final Color color;
  final IconData icon;
  final String label;
  const _Cat(this.color, this.icon, this.label);
}

_Cat _catFor(String? cat) {
  final m = tpCategoryMeta(cat ?? 'autre');
  return _Cat(m.color, m.icon, m.label);
}

// ── Specs de marqueurs (avant écartement) ───────────────────────────────────────

class _MarkerSpec {
  final String id;
  final LatLng base;
  final BitmapDescriptor icon;
  final Offset anchor;
  final int zIndex;
  final VoidCallback? onTap;
  const _MarkerSpec({
    required this.id,
    required this.base,
    required this.icon,
    required this.anchor,
    required this.zIndex,
    this.onTap,
  });
}

class _PositionedMarker {
  final _MarkerSpec spec;
  final LatLng position;
  const _PositionedMarker(this.spec, this.position);
}

// ── Helpers ───────────────────────────────────────────────────────────────────

String _fmtDistance(double km) {
  if (km < 1) return '${(km * 1000).round()} m';
  return '${km.toStringAsFixed(1)} km';
}

String _fmtDateShort(DateTime dt) {
  final now      = DateTime.now();
  final isToday  = dt.year == now.year && dt.month == now.month && dt.day == now.day;
  final tomorrow = now.add(const Duration(days: 1));
  final isTomorrow = dt.year == tomorrow.year && dt.month == tomorrow.month && dt.day == tomorrow.day;

  final hhmm = DateFormat("HH'h'mm").format(dt).replaceAll('h00', 'h');
  if (isToday)    return 'Ce soir · $hhmm';
  if (isTomorrow) return 'Demain · $hhmm';
  return '${DateFormat('EEE d MMM', 'fr_FR').format(dt)} · $hhmm';
}

/// Couleur des repères « en ce moment » (halo + étiquette LIVE).
const Color _kLive = Color(0xFFFF3B5C);

/// Événement en cours : commencé et pas encore terminé (fin inconnue →
/// on considère 6 h de durée).
bool _isLive(EventModel e, [DateTime? now]) {
  final t = now ?? DateTime.now();
  final end = e.endAt ?? e.startAt.add(const Duration(hours: 6));
  return !t.isBefore(e.startAt) && t.isBefore(end);
}

double _kmBetween(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  final dLat = (lat2 - lat1) * pi / 180;
  final dLng = (lng2 - lng1) * pi / 180;
  final a = sin(dLat / 2) * sin(dLat / 2) +
      cos(lat1 * pi / 180) * cos(lat2 * pi / 180) * sin(dLng / 2) * sin(dLng / 2);
  return r * 2 * atan2(sqrt(a), sqrt(1 - a));
}

// ═══════════════════════════════════════════════════════════════════════════
// Screen
// ═══════════════════════════════════════════════════════════════════════════

class MapScreen extends ConsumerStatefulWidget {
  final double? destinationLat;
  final double? destinationLng;
  final String? destinationTitle;
  final String? destinationId;

  const MapScreen({
    super.key,
    this.destinationLat,
    this.destinationLng,
    this.destinationTitle,
    this.destinationId,
  });

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  GoogleMapController?              _ctrl;
  String?                           _selectedId;
  bool                              _listMode    = false;
  int                               _filterIndex = 0;
  String?                           _visibilityFilter = 'all';
  String?                           _category;     // catégorie standard ou 'autre'
  String?                           _customLabel;  // catégorie personnalisée précise
  bool                              _filtersVisible = false; // chips de filtres affichés ?
  LatLng?                           _userPos;
  BitmapDescriptor?                 _positionIcon;
  Map<String, BitmapDescriptor>     _markerIcons = {};
  // Ancre verticale (pointe du marqueur) par icône — varie pour les « LIVE ».
  Map<String, double>               _markerAnchors = {};

  // Pulsation des repères « en ce moment » (alterne 2 images de halo).
  Timer? _pulseTimer;
  bool   _pulse = false;

  // Carrousel d'événements en bas, synchronisé avec la carte.
  final PageController _pageCtrl = PageController(viewportFraction: 0.88);
  bool _carouselHidden = false;     // masqué par un tap sur le fond de carte
  bool _pageFromMarker = false;     // défilement déclenché par un tap marqueur
  // « 3 amis y vont » par événement (seulement les contacts consentants).
  Map<String, FriendsGoing> _friendsGoing = {};

  // Zoom courant de la carte (sert à écarter les marqueurs superposés)
  double _zoom = 13.5;

  // Marqueurs distants de moins de ce seuil = « même lieu » → écartés en éventail
  static const double _coincidentThresholdMeters = 15.0;
  // Rayon d'écartement à l'écran (px), ~ la taille d'un marqueur
  static const double _spreadPixelRadius = 30.0;

  // Recherche
  final _searchCtrl  = TextEditingController();
  final _searchFocus = FocusNode();
  String _searchQuery = '';

  // API state
  List<EventModel> _events  = [];
  bool             _loading = true;
  String?          _error;

  // Itinéraire réel (Directions API)
  List<LatLng> _routePoints   = [];
  bool         _routeLoading  = false;
  String?      _routeDistance; // ex: "3,2 km"
  String?      _routeDuration; // ex: "8 min"

  static const _abidjan = LatLng(5.3600, -4.0083);
  static const _chips   = ['Tous', '5 km', 'Ce soir', 'Gratuit'];

  IconData _chipIcon(int index) => switch (index) {
    1 => PhosphorIcons.mapPin(PhosphorIconsStyle.fill),
    2 => PhosphorIcons.moon(PhosphorIconsStyle.fill),
    3 => PhosphorIcons.ticket(PhosphorIconsStyle.fill),
    _ => PhosphorIcons.squaresFour(PhosphorIconsStyle.fill),
  };

  bool get _itineraryMode =>
      widget.destinationLat != null && widget.destinationLng != null;

  LatLng? get _destination => _itineraryMode
      ? LatLng(widget.destinationLat!, widget.destinationLng!)
      : null;

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _buildBitmojiMarker().then((icon) {
      if (mounted) setState(() => _positionIcon = icon);
    });
    _requestLocation().then((_) {
      if (_itineraryMode) {
        _fitItinerary();
        _fetchRoute();
      }
    });
    if (!_itineraryMode) {
      _loadEvents();
      // Consentement « mes contacts voient mes participations » : proposé
      // une seule fois, une fois la carte affichée.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future.delayed(const Duration(milliseconds: 1500), () {
          if (mounted) AttendanceSharingSheet.maybeAsk(context, ref);
        });
      });
    }
  }

  @override
  void dispose() {
    _pulseTimer?.cancel();
    _pageCtrl.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// Events filtrés par la recherche texte (en plus des chips de filtre).
  List<EventModel> get _filteredEvents {
      var events = _events;

      if (_visibilityFilter == 'public') {
        events = events.where((e) => e.visibility == 'public').toList();
      } else if (_visibilityFilter == 'private') {
        events = events.where((e) => e.visibility == 'private').toList();
      }

      if (_searchQuery.isEmpty) return events;

      final q = _searchQuery.toLowerCase().trim();
      return events.where((e) =>
      e.title.toLowerCase().contains(q) ||
      e.city.toLowerCase().contains(q) ||
      e.quartier.toLowerCase().contains(q) ||
      e.organizerName.toLowerCase().contains(q) ||
      e.displayCategoryName.toLowerCase().contains(q),
    ).toList();
  }

  // ── GPS ────────────────────────────────────────────────────────────────────

  Future<void> _requestLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return;
      // 1) Position déjà connue → recentrage INSTANTANÉ (évite de rester sur Abidjan
      //    le temps que le GPS précis réponde).
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) _applyUserPos(last);
      // 2) Position précise (bornée dans le temps pour ne pas bloquer).
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );
      _applyUserPos(pos);
    } catch (_) {}
  }

  /// Applique la position de l'utilisateur et recentre la carte dessus.
  void _applyUserPos(Position pos) {
    if (!mounted) return;
    setState(() => _userPos = LatLng(pos.latitude, pos.longitude));
    if (!_itineraryMode) {
      // Si la carte est prête on l'anime ; sinon `initialCameraPosition` (et
      // onMapCreated) prendront _userPos comme cible.
      _ctrl?.animateCamera(CameraUpdate.newLatLngZoom(_userPos!, 13.0));
      if (_filterIndex == 1) _loadEvents();
    }
  }

  Future<void> _fitItinerary() async {
    if (_destination == null) return;
    // Attend que la carte soit prête (max 2 s)
    for (var i = 0; i < 20; i++) {
      if (_ctrl != null) break;
      await Future.delayed(const Duration(milliseconds: 100));
    }
    if (_ctrl == null || !mounted) return;

    final dest = _destination!;
    final origin = _userPos ?? _abidjan;

    final sw = LatLng(
      min(origin.latitude, dest.latitude),
      min(origin.longitude, dest.longitude),
    );
    final ne = LatLng(
      max(origin.latitude, dest.latitude),
      max(origin.longitude, dest.longitude),
    );
    _ctrl!.animateCamera(CameraUpdate.newLatLngBounds(
      LatLngBounds(southwest: sw, northeast: ne),
      72,
    ));
  }

  Future<void> _fetchRoute() async {
    if (_destination == null || _userPos == null) return;
    if (Env.googleMapsApiKey.isEmpty) return; // Clé non configurée → ligne droite
    if (mounted) setState(() => _routeLoading = true);

    try {
      final response = await Dio().get(
        'https://maps.googleapis.com/maps/api/directions/json',
        queryParameters: {
          'origin':      '${_userPos!.latitude},${_userPos!.longitude}',
          'destination': '${_destination!.latitude},${_destination!.longitude}',
          'mode':        'driving',
          'language':    'fr',
          'key':         Env.googleMapsApiKey,
        },
      );

      final data = response.data as Map<String, dynamic>;
      final status = data['status'] as String?;

      if (status != 'OK') return; // Pas de résultat → on garde la ligne droite

      final routes = data['routes'] as List<dynamic>;
      if (routes.isEmpty) return;

      final route   = routes.first as Map<String, dynamic>;
      final encoded = (route['overview_polyline'] as Map<String, dynamic>)['points'] as String;
      final legs    = (route['legs'] as List<dynamic>).first as Map<String, dynamic>;

      final dist     = (legs['distance'] as Map<String, dynamic>)['text'] as String?;
      final duration = (legs['duration'] as Map<String, dynamic>)['text'] as String?;

      if (mounted) {
        setState(() {
          _routePoints   = _decodePolyline(encoded);
          _routeDistance = dist;
          _routeDuration = duration;
          _routeLoading  = false;
        });
        // Recadrer la carte sur le vrai tracé
        _fitRouteToScreen();
      }
    } catch (_) {
      // Silencieux : on garde la ligne droite en fallback
      if (mounted) setState(() => _routeLoading = false);
    }
  }

  void _fitRouteToScreen() {
    if (_routePoints.isEmpty || _ctrl == null) return;
    double minLat = double.infinity,  maxLat = -double.infinity;
    double minLng = double.infinity,  maxLng = -double.infinity;
    for (final p in _routePoints) {
      minLat = min(minLat, p.latitude);  maxLat = max(maxLat, p.latitude);
      minLng = min(minLng, p.longitude); maxLng = max(maxLng, p.longitude);
    }
    _ctrl!.animateCamera(CameraUpdate.newLatLngBounds(
      LatLngBounds(
        southwest: LatLng(minLat, minLng),
        northeast: LatLng(maxLat, maxLng),
      ),
      80,
    ));
  }

  Future<void> _openGoogleMaps() async {
    if (_destination == null) return;
    final dest = _destination!;
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1'
      '&destination=${dest.latitude},${dest.longitude}'
      '&travelmode=driving',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  // ── Chargement API ─────────────────────────────────────────────────────────

  Future<void> _loadEvents() async {
    setState(() { _loading = true; _error = null; });
    try {
      final service = ref.read(eventServiceProvider);
      String? filter;
      String? contribution;
      double? lat, lng;
      double  radius = 25;

      switch (_filterIndex) {
        case 1: // 5 km
          if (_userPos != null) {
            lat    = _userPos!.latitude;
            lng    = _userPos!.longitude;
            radius = 5;
          }
        case 2: // Ce soir
          filter = 'tonight';
        case 3: // Gratuit
          contribution = 'free';
      }

      final result = await service.getFeed(
        filter: filter,
        contribution: contribution,
        category: _category,
        customCategory: _customLabel,
        lat: lat,
        lng: lng,
        radius: radius,
        ordering: lat != null ? 'start_at' : 'start_at',
      );

      final withCoords = result.results
          .where((e) => e.latitude != null && e.longitude != null && !e.isPast)
          .toList();

      if (mounted) {
        setState(() {
          _events  = withCoords;
          _loading = false;
        });
        _generateMarkersForEvents(withCoords);
        _loadFriendsGoing(withCoords);
      }
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.toString(); });
    }
  }

  /// Non bloquant : en cas d'échec, les cartes affichent juste le nombre
  /// de participants.
  Future<void> _loadFriendsGoing(List<EventModel> events) async {
    try {
      final data = await ref
          .read(eventServiceProvider)
          .getFriendsGoing(events.map((e) => e.id).toList());
      if (mounted) setState(() => _friendsGoing = data);
    } catch (_) {}
  }

  void _setFilter(int index) {
    setState(() { _filterIndex = index; _selectedId = null; _carouselHidden = false; });
    _loadEvents();
  }

  void _selectCategory({String? category, String? customLabel}) {
    setState(() {
      _category    = category;
      _customLabel = customLabel;
      _selectedId  = null;
      _carouselHidden = false;
    });
    _loadEvents();
  }

  // ── Bitmoji marker ─────────────────────────────────────────────────────────

  Future<BitmapDescriptor> _buildBitmojiMarker() async {
    const ratio   = 3.0;
    const circleD = 62.0;
    const border  = 5.0;
    const triH    = 14.0;
    const triW    = 18.0;
    const pad     = 10.0;
    final totalW  = circleD + pad * 2;
    final totalH  = circleD + triH + pad * 2;
    final cx = totalW / 2, cy = pad + circleD / 2;

    final recorder = ui.PictureRecorder();
    final canvas   = Canvas(recorder);
    canvas.scale(ratio);

    final shape = Path()
      ..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: circleD / 2))
      ..moveTo(cx - triW / 2, cy + circleD / 2 - 2)
      ..lineTo(cx + triW / 2, cy + circleD / 2 - 2)
      ..lineTo(cx,            cy + circleD / 2 + triH)
      ..close();
    canvas.drawPath(shape.shift(const Offset(0, 4)),
      Paint()..color = Colors.black.withValues(alpha: 0.22)
             ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7));
    canvas.drawPath(shape, Paint()..color = Colors.white);

    final avatarR = circleD / 2 - border;
    canvas.drawCircle(Offset(cx, cy), avatarR,
      Paint()..shader = const LinearGradient(
        colors: [kPrimary, kTertiary],
        begin: Alignment.topLeft, end: Alignment.bottomRight,
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: avatarR)));

    final pb = ui.ParagraphBuilder(ui.ParagraphStyle(
      textAlign: TextAlign.center, fontSize: avatarR * 0.72, maxLines: 1,
    ))..pushStyle(ui.TextStyle(color: const ui.Color(0xFFFFFFFF), fontWeight: ui.FontWeight.bold))
      ..addText('Moi');
    final para = pb.build()..layout(ui.ParagraphConstraints(width: circleD));
    canvas.drawParagraph(para, Offset(pad, cy - para.height / 2));

    final picture = recorder.endRecording();
    final img  = await picture.toImage((totalW * ratio).round(), (totalH * ratio).round());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.bytes(data!.buffer.asUint8List(), imagePixelRatio: ratio);
  }

  // ── Marqueurs d'événements ─────────────────────────────────────────────────

  Future<void> _generateMarkersForEvents(List<EventModel> events) async {
    final icons = <String, BitmapDescriptor>{};
    final anchors = <String, double>{};
    var anyLive = false;
    for (final e in events) {
      final cat = _catFor(e.category);
      final customEmoji = e.category == 'autre' &&
              hasCustomUserEmoji(e.customCategoryEmoji)
          ? e.customCategoryEmoji
          : null;
      final live = _isLive(e);
      anyLive |= live;
      Future<void> add(String key, {required bool selected, bool pulse = false}) async {
        final m = await _buildEventMarker(
          e.category,
          cat.color,
          selected: selected,
          isLocked: e.isLocked,
          customEmoji: customEmoji,
          live: live,
          pulse: pulse,
        );
        icons[key] = m.icon;
        anchors[key] = m.anchorY;
      }
      if (live) {
        await add('${e.id}_n0', selected: false);
        await add('${e.id}_n1', selected: false, pulse: true);
      } else {
        await add('${e.id}_n', selected: false);
      }
      await add('${e.id}_s', selected: true);
    }
    if (!mounted) return;
    setState(() {
      _markerIcons = icons;
      _markerAnchors = anchors;
    });
    _pulseTimer?.cancel();
    if (anyLive) {
      _pulseTimer = Timer.periodic(const Duration(milliseconds: 900), (_) {
        if (mounted && !_listMode) setState(() => _pulse = !_pulse);
      });
    }
  }

  /// [live] : halo rouge + étiquette « LIVE » au-dessus (événement en cours) ;
  /// [pulse] : variante au halo élargi (alternée par un timer → pulsation).
  /// Renvoie aussi l'ancre verticale (pointe) car la hauteur varie.
  Future<({BitmapDescriptor icon, double anchorY})> _buildEventMarker(
    String category,
    Color color, {
    required bool selected,
    bool isLocked = false,
    String? customEmoji,
    bool live = false,
    bool pulse = false,
  }) async {
    const ratio   = 3.0;
    final circle  = selected ? 56.0 : 40.0;
    const border  = 3.0;
    const triW    = 16.0;
    const triH    = 12.0;
    const pad     = 12.0;
    final topExtra = live ? 18.0 : 0.0; // place pour l'étiquette LIVE
    final totalW  = max(circle + pad * 2, 64.0);
    final totalH  = circle + triH + pad * 2 + topExtra;
    final cx = totalW / 2, cy = pad + topExtra + circle / 2;

    final recorder = ui.PictureRecorder();
    final canvas   = Canvas(recorder);
    canvas.scale(ratio);

    if (live) {
      // Halo « en ce moment » (2 tailles alternées = pulsation)
      final haloR = circle / 2 + (pulse ? 11.0 : 6.0);
      canvas.drawCircle(Offset(cx, cy), haloR,
          Paint()..color = _kLive.withValues(alpha: pulse ? 0.18 : 0.32));
      canvas.drawCircle(Offset(cx, cy), haloR,
          Paint()
            ..color = _kLive.withValues(alpha: pulse ? 0.35 : 0.6)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }

    final fullShape = Path()
      ..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: circle / 2))
      ..moveTo(cx - triW / 2, cy + circle / 2 - 1)
      ..lineTo(cx + triW / 2, cy + circle / 2 - 1)
      ..lineTo(cx,            cy + circle / 2 + triH)
      ..close();
    canvas.drawPath(fullShape.shift(const Offset(0, 4)),
      Paint()..color = const Color(0x40000000)
             ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));

    canvas.drawCircle(Offset(cx, cy), circle / 2, Paint()..color = Colors.white);
    canvas.drawCircle(Offset(cx, cy), circle / 2 - border, Paint()..color = color);
    canvas.drawPath(
      Path()
        ..moveTo(cx - triW / 2, cy + circle / 2 - 1)
        ..lineTo(cx + triW / 2, cy + circle / 2 - 1)
        ..lineTo(cx,            cy + circle / 2 + triH)
        ..close(),
      Paint()..color = color,
    );

    if (isLocked) {
      final s = (selected ? 26.0 : 19.0) / 24.0;
      canvas.save();
      canvas.translate(cx - 12 * s, cy - 12 * s);
      canvas.scale(s, s);
      final lockStroke = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(5.5, 11, 13, 9.5),
          const Radius.circular(2.5),
        ),
        Paint()..color = Colors.white,
      );
      canvas.drawArc(
        const Rect.fromLTWH(7.8, 4.5, 8.4, 9.5),
        3.14159,
        3.14159,
        false,
        lockStroke,
      );
      canvas.restore();
    } else if (customEmoji != null && customEmoji.isNotEmpty) {
      final fontSize = selected ? 24.0 : 18.0;
      final pb = ui.ParagraphBuilder(ui.ParagraphStyle(
        textAlign: TextAlign.center, fontSize: fontSize, maxLines: 1,
      ))..addText(customEmoji);
      final para = pb.build()..layout(ui.ParagraphConstraints(width: circle));
      canvas.drawParagraph(para, Offset(pad, pad + (circle - para.height) / 2));
    } else {
      drawTpCategoryGlyph(
        canvas,
        category,
        Offset(cx, cy),
        selected ? 26.0 : 19.0,
        Colors.white,
      );
    }

    if (live) {
      // Étiquette « ● LIVE » au-dessus du rond
      final pb = ui.ParagraphBuilder(ui.ParagraphStyle(
        textAlign: TextAlign.center, fontSize: 9, maxLines: 1,
        fontWeight: FontWeight.w900,
      ))
        ..pushStyle(ui.TextStyle(color: Colors.white, letterSpacing: 0.6))
        ..addText('● LIVE');
      final para = pb.build()..layout(const ui.ParagraphConstraints(width: 60));
      const pillW = 44.0, pillH = 15.0;
      final pillTop = max(1.0, cy - circle / 2 - pillH - 6);
      final pill = RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - pillW / 2, pillTop, pillW, pillH),
        const Radius.circular(8),
      );
      canvas.drawRRect(pill, Paint()..color = _kLive);
      canvas.drawRRect(pill, Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2);
      canvas.drawParagraph(
        para,
        Offset(cx - 30, pillTop + (pillH - para.height) / 2),
      );
    }

    final picture = recorder.endRecording();
    final img  = await picture.toImage((totalW * ratio).round(), (totalH * ratio).round());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return (
      icon: BitmapDescriptor.bytes(data!.buffer.asUint8List(), imagePixelRatio: ratio),
      anchorY: (cy + circle / 2 + triH) / totalH,
    );
  }

  // ── Markers set ────────────────────────────────────────────────────────────

  Set<Marker> get _markers {
    // Mode itinéraire : destination + position uniquement (pas d'écartement)
    if (_itineraryMode) {
      final set = <Marker>{};
      if (_destination != null) {
        set.add(Marker(
          markerId: const MarkerId('_destination'),
          position: _destination!,
          icon: _markerIcons.values.firstOrNull ?? BitmapDescriptor.defaultMarker,
          anchor: const Offset(0.5, 0.84),
          zIndexInt: 1,
        ));
      }
      if (_userPos != null && _positionIcon != null) {
        set.add(Marker(
          markerId: const MarkerId('_me'),
          position: _userPos!,
          icon: _positionIcon!,
          anchor: const Offset(0.5, 0.896),
          zIndexInt: 10,
        ));
      }
      return set;
    }

    // Mode normal : on rassemble events + position, puis on écarte ceux qui
    // partagent (quasi) la même localisation pour qu'ils s'affichent côte à côte.
    final specs = <_MarkerSpec>[];
    final now = DateTime.now();
    for (final e in _filteredEvents) {
      final sel = _selectedId == e.id;
      final live = _isLive(e, now);
      final key = sel
          ? '${e.id}_s'
          : live
              ? '${e.id}_n${_pulse ? 1 : 0}'
              : '${e.id}_n';
      specs.add(_MarkerSpec(
        id: e.id,
        base: LatLng(e.latitude!, e.longitude!),
        icon: _markerIcons[key] ?? BitmapDescriptor.defaultMarker,
        anchor: Offset(0.5, _markerAnchors[key] ?? (sel ? 0.87 : 0.84)),
        zIndex: sel ? 3 : (live ? 2 : 0),
        onTap: () => _onMarkerTap(e.id),
      ));
    }
    if (_userPos != null && _positionIcon != null) {
      specs.add(_MarkerSpec(
        id: '_me',
        base: _userPos!,
        icon: _positionIcon!,
        anchor: const Offset(0.5, 0.896),
        zIndex: 10,
      ));
    }

    return _applySpread(specs)
        .map((p) => Marker(
              markerId: MarkerId(p.spec.id),
              position: p.position,
              icon: p.spec.icon,
              anchor: p.spec.anchor,
              zIndexInt: p.spec.zIndex,
              onTap: p.spec.onTap,
            ))
        .toSet();
  }

  /// Mètres au sol par pixel écran, au zoom et à la latitude courants
  /// (formule Web Mercator). Sert à garder un écartement constant à l'écran.
  double _metersPerPixel(double lat) =>
      156543.03392 * cos(lat * pi / 180) / pow(2, _zoom);

  /// Regroupe les marqueurs « au même endroit » (< [_coincidentThresholdMeters])
  /// et dispose chaque groupe de >1 en éventail circulaire autour du vrai point.
  List<_PositionedMarker> _applySpread(List<_MarkerSpec> specs) {
    final out  = <_PositionedMarker>[];
    final used = List<bool>.filled(specs.length, false);

    for (var i = 0; i < specs.length; i++) {
      if (used[i]) continue;
      final group = <_MarkerSpec>[specs[i]];
      used[i] = true;
      for (var j = i + 1; j < specs.length; j++) {
        if (used[j]) continue;
        final d = _kmBetween(
              specs[i].base.latitude, specs[i].base.longitude,
              specs[j].base.latitude, specs[j].base.longitude,
            ) * 1000;
        if (d <= _coincidentThresholdMeters) {
          group.add(specs[j]);
          used[j] = true;
        }
      }

      if (group.length == 1) {
        out.add(_PositionedMarker(group.first, group.first.base));
        continue;
      }

      // Écartement en cercle autour du point commun (i=0 → droite, puis sens horaire)
      final center  = group.first.base;
      final offsetM = _spreadPixelRadius * _metersPerPixel(center.latitude);
      for (var k = 0; k < group.length; k++) {
        final angle = 2 * pi * k / group.length;
        final dLat  = (offsetM * sin(angle)) / 111320.0;
        final dLng  = (offsetM * cos(angle)) / (111320.0 * cos(center.latitude * pi / 180));
        out.add(_PositionedMarker(
          group[k],
          LatLng(center.latitude + dLat, center.longitude + dLng),
        ));
      }
    }
    return out;
  }

  Set<Polyline> get _polylines {
    if (!_itineraryMode || _destination == null || _userPos == null) return {};

    // Vrai tracé routier si disponible, sinon ligne droite en pointillés
    final points = _routePoints.isNotEmpty
        ? _routePoints
        : [_userPos!, _destination!];

    final isFallback = _routePoints.isEmpty;

    return {
      Polyline(
        polylineId: const PolylineId('route'),
        points: points,
        color: kPrimary,
        width: isFallback ? 3 : 5,
        patterns: isFallback
            ? [PatternItem.dash(16), PatternItem.gap(8)]
            : [],
        jointType: JointType.round,
        endCap: Cap.roundCap,
        startCap: Cap.roundCap,
      ),
    };
  }

  String _distanceFor(EventModel e) {
    if (_userPos == null) return '? km';
    final km = _kmBetween(_userPos!.latitude, _userPos!.longitude, e.latitude!, e.longitude!);
    return _fmtDistance(km);
  }

  // ── Carrousel synchronisé ──────────────────────────────────────────────────

  /// Ordre du carrousel : en cours d'abord, puis par date de début (stable).
  List<EventModel> get _carouselEvents {
    final now = DateTime.now();
    final list = List<EventModel>.from(_filteredEvents);
    list.sort((a, b) {
      final la = _isLive(a, now), lb = _isLive(b, now);
      if (la != lb) return la ? -1 : 1;
      return a.startAt.compareTo(b.startAt);
    });
    return list;
  }

  /// Tap sur un marqueur → sélection + le carrousel défile jusqu'à sa carte.
  void _onMarkerTap(String id) {
    final idx = _carouselEvents.indexWhere((e) => e.id == id);
    setState(() {
      _selectedId = id;
      _carouselHidden = false;
    });
    if (idx < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!_pageCtrl.hasClients) return;
      _pageFromMarker = true;
      await _pageCtrl.animateToPage(idx,
          duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
      _pageFromMarker = false;
    });
  }

  /// Glissement du carrousel → sélection + la carte se recentre dessus.
  void _onCarouselPage(int i) {
    final list = _carouselEvents;
    if (i < 0 || i >= list.length) return;
    final e = list[i];
    setState(() => _selectedId = e.id);
    if (_pageFromMarker) return; // vient d'un tap marqueur : déjà visible
    _ctrl?.animateCamera(CameraUpdate.newLatLng(LatLng(e.latitude!, e.longitude!)));
  }

  bool get _showCarousel =>
      !_listMode && !_carouselHidden && _filteredEvents.isNotEmpty;

  // ═══════════════════════════════════════════════════════════════════════════
  // Build
  // ═══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    if (_itineraryMode) return _buildItineraryScaffold();

    return Scaffold(
      body: Stack(
        children: [
          _listMode ? _buildListBody() : _buildMap(),
          _buildTopOverlay(),
          if (!_listMode) _buildMapControls(),
          if (_showCarousel)
            Positioned(
              bottom: 86, left: 0, right: 0,
              child: SizedBox(
                height: 116,
                child: Builder(builder: (context) {
                  final list = _carouselEvents;
                  return PageView.builder(
                    // Nouvelle liste (filtres, recherche) → repart de la 1re carte.
                    key: ValueKey(list.map((e) => e.id).join(',').hashCode),
                    controller: _pageCtrl,
                    itemCount: list.length,
                    onPageChanged: _onCarouselPage,
                    itemBuilder: (_, i) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: _PinCard(
                        event: list[i],
                        distance: _distanceFor(list[i]),
                        selected: list[i].id == _selectedId,
                        friends: _friendsGoing[list[i].id] ?? FriendsGoing.empty,
                        onView: () => context.push('/event/${list[i].id}'),
                      ),
                    ),
                  );
                }),
              ),
            ),
          if (_loading)
            const Positioned.fill(
              child: Center(child: _LoadingChip()),
            ),
          if (!_loading && _error != null)
            Positioned(
              top: MediaQuery.of(context).padding.top + 170,
              left: Sp.md, right: Sp.md,
              child: _ErrorBanner(onRetry: _loadEvents),
            ),
        ],
      ),
    );
  }

  Widget _buildItineraryScaffold() {
    // Distance affichée : vraie route > vol d'oiseau > null
    final distStr = _routeDistance ??
        (_userPos != null && _destination != null
            ? _fmtDistance(_kmBetween(
                _userPos!.latitude, _userPos!.longitude,
                _destination!.latitude, _destination!.longitude))
            : null);

    return Scaffold(
      body: Stack(
        children: [
          _buildMap(),
          // Header
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Sp.md, Sp.sm, Sp.md, 0),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: context.tpCard,
                  borderRadius: BorderRadius.circular(Radii.lg),
                  boxShadow: Shadows.md,
                ),
                child: Row(
                  children: [
                    Semantics(
                      button: true,
                      label: 'Retour',
                      child: GestureDetector(
                        onTap: () => context.go('/map'),
                        child: Container(
                          width: 44, height: 44,
                          decoration: BoxDecoration(color: context.tpBg, borderRadius: BorderRadius.circular(Radii.tag)),
                          child: Icon(PhosphorIcons.caretLeft(), color: context.tpInk, size: 18),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Itinéraire',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: context.tpInkSub)),
                          Text(
                            widget.destinationTitle ?? 'Destination',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: context.tpInk),
                          ),
                        ],
                      ),
                    ),
                    if (_routeLoading)
                      const SizedBox(
                        width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: kPrimary),
                      )
                    else if (distStr != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: kPrimary.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(Radii.tag),
                        ),
                        child: Text(
                          _routeDuration != null ? '$distStr · $_routeDuration' : distStr,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: kPrimary),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          // Bouton ma position
          Positioned(
            right: Sp.md,
            bottom: 160,
            child: Semantics(
              button: true,
              label: 'Recentrer l\'itinéraire',
              child: GestureDetector(
                onTap: _fitItinerary,
                child: Container(
                  width: 50, height: 50,
                  decoration: BoxDecoration(
                    gradient: trackpartyGradient,
                    borderRadius: BorderRadius.circular(Radii.lg),
                    boxShadow: Shadows.brand,
                  ),
                  child: Icon(PhosphorIcons.arrowsOut(), color: Colors.white, size: 22),
                ),
              ),
            ),
          ),
          // Bandeau bas : naviguer
          Positioned(
            bottom: 0, left: 0, right: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.md + MediaQuery.of(context).padding.bottom),
              decoration: BoxDecoration(
                color: context.tpCard,
                boxShadow: const [BoxShadow(color: Color(0x1F1B1A2E), blurRadius: 24, offset: Offset(0, -4))],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(widget.destinationTitle ?? 'Destination',
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: context.tpInk)),
                        if (_routeLoading)
                          Row(children: [
                            const SizedBox(
                              width: 10, height: 10,
                              child: CircularProgressIndicator(strokeWidth: 1.5, color: kPrimary),
                            ),
                            const SizedBox(width: 6),
                            Text('Calcul de l\'itinéraire…',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.tpInkMute)),
                          ])
                        else if (_routeDistance != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(PhosphorIcons.car(PhosphorIconsStyle.fill), size: 13, color: kPrimary),
                              const SizedBox(width: 5),
                              Text(
                                '$_routeDistance · $_routeDuration',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kPrimary),
                              ),
                            ],
                          )
                        else if (distStr != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(PhosphorIcons.mapPin(PhosphorIconsStyle.fill), size: 13, color: context.tpInkSub),
                              const SizedBox(width: 4),
                              Text('$distStr (vol d\'oiseau)',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.tpInkSub)),
                            ],
                          )
                        else if (_userPos == null)
                          Text('Position GPS en cours…',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.tpInkMute)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Semantics(
                    button: true,
                    label: 'Ouvrir la navigation dans Google Maps',
                    child: GestureDetector(
                      onTap: _openGoogleMaps,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                        decoration: BoxDecoration(
                          gradient: trackpartyGradient,
                          borderRadius: BorderRadius.circular(Radii.button),
                          boxShadow: Shadows.brand,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(PhosphorIcons.navigationArrow(PhosphorIconsStyle.fill), color: Colors.white, size: 18),
                            const SizedBox(width: 8),
                            const Text('Naviguer', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Google Map ─────────────────────────────────────────────────────────────

  Widget _buildMap() {
    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: _userPos ?? (_destination ?? _abidjan),
        zoom: 13.5,
      ),
      // Style Google par défaut : carte complète (routes, POI, libellés) partout.
      onMapCreated: (ctrl) {
        _ctrl = ctrl;
        if (_itineraryMode) {
          _fitItinerary();
        } else if (_userPos != null) {
          // La position a été obtenue avant que la carte soit prête → on recentre.
          ctrl.animateCamera(CameraUpdate.newLatLngZoom(_userPos!, 13.0));
        }
      },
      onCameraMove: (pos) => _zoom = pos.zoom,
      // Recalcule l'écartement avec le zoom final une fois la caméra stabilisée
      onCameraIdle: () { if (mounted) setState(() {}); },
      markers: _markers,
      polylines: _polylines,
      // Tap sur le fond : désélectionne et replie le carrousel (un tap sur un
      // marqueur le fait revenir).
      onTap: (_) => setState(() {
        _selectedId = null;
        _carouselHidden = true;
      }),
      // Mode sombre : fond « nuit TrackParty » ; mode clair : style Google.
      style: context.isDark ? kTrackPartyNightMapStyle : null,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: false,
    );
  }

  // ── Corps liste ────────────────────────────────────────────────────────────

  Widget _buildListBody() {
    final topPad   = MediaQuery.of(context).padding.top + 162.0;
    final filtered = _filteredEvents;

    if (!_loading && filtered.isEmpty) {
      return Padding(
        padding: EdgeInsets.only(top: topPad + 20),
        child: Center(
          child: Column(
            children: [
              Icon(
                _searchQuery.isNotEmpty
                    ? PhosphorIcons.magnifyingGlass()
                    : PhosphorIcons.ticket(PhosphorIconsStyle.duotone),
                size: 48,
                color: context.tpInkMute,
              ),
              const SizedBox(height: 12),
              Text(
                _searchQuery.isNotEmpty
                    ? 'Aucun résultat pour « $_searchQuery »'
                    : 'Aucun événement ici',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900,
                    color: context.tpInk), textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text(_searchQuery.isNotEmpty
                    ? 'Essaie un autre mot-clé.'
                    : 'Sois le premier à en créer un !',
                style: TextStyle(fontSize: 13, color: context.tpInkSub)),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(Sp.md, topPad + 4, Sp.md, 100),
      itemCount: filtered.length,
      addAutomaticKeepAlives: false,
      separatorBuilder: (context, index) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final e = filtered[i];
        return _MapListRow(
          event: e,
          distance: _distanceFor(e),
          onTap: () => context.push('/event/${e.id}'),
        );
      },
    );
  }

  // ── Overlay supérieur (search + toggle + chips) ────────────────────────────

  Widget _buildTopOverlay() {
    return SafeArea(
      bottom: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Search bar ─────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.md, Sp.sm, Sp.md, 0),
            child: Container(
              height: 50,
              decoration: BoxDecoration(
                color: context.tpCard,
                borderRadius: BorderRadius.circular(Radii.lg),
                border: Border.all(
                  color: _searchFocus.hasFocus
                      ? kPrimary.withValues(alpha: 0.5)
                      : context.tpHair,
                ),
                boxShadow: Shadows.md,
              ),
              padding: const EdgeInsets.symmetric(horizontal: Sp.md),
              child: Row(
                children: [
                  Icon(PhosphorIcons.magnifyingGlass(),
                    color: _searchQuery.isNotEmpty ? kPrimary : context.tpInkMute,
                    size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      focusNode: _searchFocus,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.tpInk),
                      decoration: InputDecoration(
                        hintText: 'Recherche un event, quartier…',
                        hintStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.tpInkMute),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                      onChanged: (v) => setState(() => _searchQuery = v),
                      textInputAction: TextInputAction.search,
                    ),
                  ),
                  if (_searchQuery.isNotEmpty) ...[
                    Semantics(
                      button: true,
                      label: 'Effacer la recherche',
                      child: GestureDetector(
                        onTap: () {
                          _searchCtrl.clear();
                          _searchFocus.unfocus();
                          setState(() => _searchQuery = '');
                        },
                        child: Icon(PhosphorIcons.x(), color: context.tpInkMute, size: 18),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  // Bouton activateur des filtres (toggle)
                  Semantics(
                    button: true,
                    label: 'Filtres',
                    selected: _filtersVisible,
                    child: GestureDetector(
                      onTap: () => setState(() => _filtersVisible = !_filtersVisible),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 32, height: 32,
                        decoration: BoxDecoration(
                          gradient: _filtersVisible ? trackpartyGradient : null,
                          color: _filtersVisible ? null : context.tpBg,
                          borderRadius: BorderRadius.circular(Radii.tag),
                          border: _filtersVisible ? null : Border.all(color: context.tpHair),
                        ),
                        child: Icon(PhosphorIcons.slidersHorizontal(),
                            color: _filtersVisible ? Colors.white : context.tpInkSub, size: 16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Toggle Carte / Liste + compteur ────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.md, 12, Sp.md, 0),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: context.tpCard,
                    borderRadius: BorderRadius.circular(Radii.md),
                    border: Border.all(color: context.tpHair),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ToggleTab(
                        icon: PhosphorIcons.mapPin(),
                        label: 'Carte',
                        active: !_listMode,
                        onTap: () => setState(() { _listMode = false; _selectedId = null; }),
                      ),
                      const SizedBox(width: 2),
                      _ToggleTab(
                        icon: PhosphorIcons.list(),
                        label: 'Liste',
                        active: _listMode,
                        onTap: () => setState(() => _listMode = true),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                if (_loading)
                  const SizedBox(
                    width: 14, height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: kPrimary),
                  )
                else
                  RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: '${_filteredEvents.length}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: kPrimary),
                        ),
                        const TextSpan(
                          text: ' events',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kPrimary),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          // ── Filtres (affichés via le bouton de la barre de recherche) ───
          if (_filtersVisible) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                child: Row(
                  children: [
                    _visibilityChip('Tous', 'all'),
                    _visibilityChip('Publics', 'public'),
                    _visibilityChip('Privés', 'private'),
                  ],
                ),
              ),
            ),
            // Chips filtres rapides
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                child: Row(
                  children: List.generate(_chips.length, (i) {
                    final active = i == _filterIndex;
                    return Semantics(
                      button: true,
                      label: _chips[i],
                      selected: active,
                      child: GestureDetector(
                        onTap: () => _setFilter(i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          margin: const EdgeInsets.only(right: Sp.sm),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: active ? kPrimary : context.tpCard,
                            borderRadius: BorderRadius.circular(Radii.md),
                            border: active ? null : Border.all(color: context.tpHair),
                            boxShadow: active
                                ? [const BoxShadow(color: Color(0x38FF4B26), blurRadius: 10, offset: Offset(0, 4))]
                                : Shadows.sm,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _chipIcon(i),
                                size: 14,
                                color: active ? Colors.white : context.tpInkSub,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _chips[i],
                                style: TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w800,
                                  color: active ? Colors.white : context.tpInkSub,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),

            // Chips catégories
            _buildCategoryRow(),
          ],
        ],
      ),
    );
  }

  Widget _buildCategoryRow() {
    final customCats =
        ref.watch(customCategoriesProvider).valueOrNull ?? const <CustomCategory>[];

    final chips = <({
      String label,
      IconData? icon,
      String? emoji,
      bool active,
      VoidCallback onTap,
    })>[
      (
        label: 'Tout',
        icon: PhosphorIcons.squaresFour(PhosphorIconsStyle.fill),
        emoji: null,
        active: _category == null && _customLabel == null,
        onTap: () => _selectCategory(),
      ),
      for (final c in kStandardCategories)
        (
          label: c.label,
          icon: tpCategoryMeta(c.slug).icon,
          emoji: null,
          active: _category == c.slug && _customLabel == null,
          onTap: () => _selectCategory(category: c.slug),
        ),
      (
        label: 'Autre',
        icon: PhosphorIcons.ticket(PhosphorIconsStyle.fill),
        emoji: null,
        active: _category == 'autre' && _customLabel == null,
        onTap: () => _selectCategory(category: 'autre'),
      ),
      for (final cc in customCats.take(12))
        (
          label: cc.label,
          icon: hasCustomUserEmoji(cc.emoji)
              ? null
              : PhosphorIcons.ticket(PhosphorIconsStyle.fill),
          emoji: hasCustomUserEmoji(cc.emoji) ? cc.emoji : null,
          active: _customLabel?.toLowerCase() == cc.label.toLowerCase(),
          onTap: () => _selectCategory(category: 'autre', customLabel: cc.label),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Sp.md),
        child: Row(
          children: chips
              .map((c) => Padding(
                    padding: const EdgeInsets.only(right: Sp.sm),
                    child: _categoryChip(
                      c.label,
                      c.active,
                      c.onTap,
                      icon: c.icon,
                      emoji: c.emoji,
                    ),
                  ))
              .toList(),
        ),
      ),
    );
  }

  Widget _categoryChip(
    String label,
    bool active,
    VoidCallback onTap, {
    IconData? icon,
    String? emoji,
  }) {
    return Semantics(
      button: true,
      label: label,
      selected: active,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active ? kPrimary : context.tpCard,
            borderRadius: BorderRadius.circular(Radii.md),
            border: active ? null : Border.all(color: context.tpHair),
            boxShadow: active
                ? [const BoxShadow(color: Color(0x38FF4B26), blurRadius: 10, offset: Offset(0, 4))]
                : Shadows.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: active ? Colors.white : context.tpInkSub),
                const SizedBox(width: 5),
              ] else if (emoji != null && emoji.isNotEmpty) ...[
                Text(emoji, style: const TextStyle(fontSize: 12)),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: active ? Colors.white : context.tpInkSub,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _visibilityChip(String label, String value) {
  final active = _visibilityFilter == value;

  return Padding(
    padding: const EdgeInsets.only(right: Sp.sm),
    child: GestureDetector(
      onTap: () {
        setState(() {
          _visibilityFilter = value;
          _selectedId = null;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? kPrimary : context.tpCard,
          borderRadius: BorderRadius.circular(Radii.md),
          border: active ? null : Border.all(color: context.tpHair),
          boxShadow: active
              ? [const BoxShadow(color: Color(0x38FF4B26), blurRadius: 10, offset: Offset(0, 4))]
              : Shadows.sm,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: active ? Colors.white : context.tpInkSub,
          ),
        ),
      ),
    ),
  );
}

  // ── GPS + Zoom ─────────────────────────────────────────────────────────────

  Widget _buildMapControls() {
    return Positioned(
      right: Sp.md,
      bottom: _showCarousel ? 214 : 120,
      child: Column(
        children: [
          Semantics(
            button: true,
            label: 'Ma position',
            child: GestureDetector(
              onTap: () => _ctrl?.animateCamera(
                CameraUpdate.newLatLng(_userPos ?? _abidjan)),
              child: Container(
                width: 50, height: 50,
                decoration: BoxDecoration(
                  gradient: trackpartyGradient,
                  borderRadius: BorderRadius.circular(Radii.lg),
                  boxShadow: Shadows.brand,
                ),
                child: Icon(PhosphorIcons.navigationArrow(), color: Colors.white, size: 24),
              ),
            ),
          ),
          const SizedBox(height: Sp.sm),
          Container(
            width: 50,
            decoration: BoxDecoration(
              color: context.tpCard,
              borderRadius: BorderRadius.circular(Radii.lg),
              boxShadow: Shadows.md,
            ),
            child: Column(
              children: [
                _ZoomBtn(label: '+', onTap: () => _ctrl?.animateCamera(CameraUpdate.zoomIn())),
                Divider(height: 1, color: context.tpHair),
                _ZoomBtn(label: '−', onTap: () => _ctrl?.animateCamera(CameraUpdate.zoomOut())),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// Widgets utilitaires
// ══════════════════════════════════════════════════════════════════════════════

class _LoadingChip extends StatelessWidget {
  const _LoadingChip();
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: context.tpCard,
        borderRadius: BorderRadius.circular(Radii.card),
        boxShadow: Shadows.md,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 12, height: 12,
            child: CircularProgressIndicator(strokeWidth: 2, color: kPrimary),
          ),
          const SizedBox(width: 8),
          Text('Chargement…',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.tpInkSub)),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final VoidCallback onRetry;
  const _ErrorBanner({required this.onRetry});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: kError.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Row(
        children: [
          Icon(PhosphorIcons.warning(), color: kError, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text('Impossible de charger les événements',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kError)),
          ),
          Semantics(
            button: true,
            label: 'Réessayer',
            child: GestureDetector(
              onTap: onRetry,
              child: Text('Réessayer',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: kPrimary)),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Toggle tab (Carte / Liste) ────────────────────────────────────────────────

class _ToggleTab extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _ToggleTab({required this.icon, required this.label,
    required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      selected: active,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: active ? kPrimary : null,
            borderRadius: BorderRadius.circular(9),
            boxShadow: active
                ? [const BoxShadow(color: Color(0x38FF4B26), blurRadius: 6, offset: Offset(0, 2))]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: active ? Colors.white : context.tpInkSub),
              const SizedBox(width: 5),
              Text(label,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800,
                    color: active ? Colors.white : context.tpInkSub)),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Zoom button ───────────────────────────────────────────────────────────────

class _ZoomBtn extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _ZoomBtn({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label == '+' ? 'Zoom avant' : 'Zoom arrière',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 50, height: 50,
          child: Center(
            child: Text(label, style: TextStyle(
              fontSize: 26, fontWeight: FontWeight.w800,
              color: context.tpInk, height: 1)),
          ),
        ),
      ),
    );
  }
}

// ── Pin card (bottom sheet sur tap marqueur) ──────────────────────────────────

class _PinCard extends StatelessWidget {
  final EventModel event;
  final String distance;
  final bool selected;
  final FriendsGoing friends;
  final VoidCallback onView;

  const _PinCard({
    required this.event,
    required this.distance,
    required this.onView,
    this.selected = false,
    this.friends = FriendsGoing.empty,
  });

  @override
  Widget build(BuildContext context) {
    final cat = _catFor(event.category);
    final live = _isLive(event);
    return Semantics(
      button: true,
      label: '${live ? 'En ce moment : ' : ''}${event.title}, $distance'
          '${friends.isEmpty ? '' : ', ${friends.label}'}. Voir l\'événement',
      child: GestureDetector(
        onTap: onView,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: context.tpCard,
            borderRadius: BorderRadius.circular(Radii.sheet),
            border: Border.all(
              color: selected ? kPrimary.withValues(alpha: 0.7) : Colors.transparent,
              width: 1.5,
            ),
            boxShadow: const [BoxShadow(color: Color(0x2E1B1A2E), blurRadius: 24, offset: Offset(0, 6))],
          ),
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Stack(
                children: [
                  Container(
                    width: 84, height: 84,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(Radii.button),
                      image: event.coverImageUrl != null
                          ? DecorationImage(
                              image: CachedNetworkImageProvider(event.coverImageUrl!),
                              fit: BoxFit.cover,
                            )
                          : null,
                      color: event.coverImageUrl == null ? cat.color : null,
                    ),
                    alignment: event.coverImageUrl == null ? Alignment.center : null,
                    child: event.coverImageUrl == null
                        ? Icon(cat.icon, size: 30, color: Colors.white)
                        : null,
                  ),
                  Positioned(
                    top: 4, left: 4,
                    child: live ? const _LiveBadge() : TpBadge.category(event.category),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(event.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900,
                          color: context.tpInk, letterSpacing: -0.3)),
                    const SizedBox(height: 4),
                    Row(children: [
                      Icon(PhosphorIcons.mapPin(PhosphorIconsStyle.fill),
                        size: 12, color: context.tpInkSub),
                      const SizedBox(width: 3),
                      Text(distance,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: context.tpInkSub)),
                      Text(' · ', style: TextStyle(color: context.tpInkMute)),
                      Expanded(child: Text(
                        live ? 'En ce moment' : _fmtDateShort(event.startAt),
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800,
                            color: live ? _kLive : context.tpInkSub),
                        overflow: TextOverflow.ellipsis)),
                    ]),
                    const SizedBox(height: 6),
                    Row(children: [
                      Expanded(
                        child: friends.isEmpty
                            ? Text('${event.participantsCount} viennent',
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kSuccess))
                            : Align(
                                alignment: Alignment.centerLeft,
                                child: FriendsGoingRow(data: friends, avatarSize: 20, fontSize: 11),
                              ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          gradient: trackpartyGradient,
                          borderRadius: BorderRadius.circular(Radii.md),
                        ),
                        child: const Text('Voir →',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
                      ),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: _kLive,
          borderRadius: BorderRadius.circular(Radii.xs),
        ),
        child: const Text('● LIVE',
            style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900,
                color: Colors.white, letterSpacing: 0.5)),
      );
}

// ── Row liste ─────────────────────────────────────────────────────────────────

class _MapListRow extends StatelessWidget {
  final EventModel event;
  final String distance;
  final VoidCallback onTap;

  const _MapListRow({required this.event, required this.distance, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cat = _catFor(event.category);
    final max = event.maxParticipants ?? 0;
    final pct = max > 0 ? event.participantsCount / max : 0.0;
    final locked = event.visibility == 'private' && event.isLocked;

    return Semantics(
      button: true,
      label: event.title,
      child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: context.tpCard,
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [BoxShadow(color: Color(0x0D1B1A2E), blurRadius: 8, offset: Offset(0, 2))],
        ),
        child: Row(
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.button),
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      image: event.coverImageUrl != null
                          ? DecorationImage(
                              image: CachedNetworkImageProvider(event.coverImageUrl!),
                              fit: BoxFit.cover,
                            )
                          : null,
                      color: event.coverImageUrl == null ? cat.color : null,
                    ),
                    alignment: event.coverImageUrl == null ? Alignment.center : null,
                    child: event.coverImageUrl == null
                        ? Icon(cat.icon, size: 28, color: Colors.white)
                        : null,
                  ),
                ),

                if (locked)
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(Radii.button),
                      ),
                      child: const Center(
                        child: Icon(Icons.lock, color: Colors.white, size: 28),
                      ),
                    ),
                  ),

                Positioned(
                  top: 4,
                  left: 4,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: locked ? kWarning : cat.color,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(
                      locked
                          ? PhosphorIcons.lockSimple(PhosphorIconsStyle.fill)
                          : cat.icon,
                      size: 11,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(locked ? 'Événement privé' : event.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900,
                        color: context.tpInk, letterSpacing: -0.3)),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: Text(locked ? 'Organisateur masqué' : 'par ${event.organizerName}',
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                              color: context.tpInkSub)),
                      ),
                      if (event.organizerIsPromoter) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: kPrimary,
                            borderRadius: BorderRadius.circular(Radii.xs),
                          ),
                          child: const Text('★',
                            style: TextStyle(fontSize: 8, fontWeight: FontWeight.w900,
                                color: Colors.white)),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(PhosphorIcons.mapPin(PhosphorIconsStyle.fill),
                          size: 12, color: context.tpInkSub),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          locked
                              ? 'Informations masquées'
                              : '$distance · ${_fmtDateShort(event.startAt)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: context.tpInkSub,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 4),

                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        event.visibility == 'private'
                            ? PhosphorIcons.lockSimple(PhosphorIconsStyle.fill)
                            : PhosphorIcons.globeSimple(PhosphorIconsStyle.fill),
                        size: 12,
                        color: event.visibility == 'private' ? kWarning : kSuccess,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        event.visibility == 'private'
                            ? (event.isLocked ? 'Privé verrouillé' : 'Privé')
                            : 'Public',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: event.visibility == 'private' ? kWarning : kSuccess,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 6),
                  if (max > 0)
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: pct,
                              backgroundColor: context.tpHair,
                              valueColor: AlwaysStoppedAnimation(cat.color),
                              minHeight: 4,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text('${event.participantsCount}/$max',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800,
                              color: context.tpInkSub)),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
