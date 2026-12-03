import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../widgets/friends_going_row.dart';
import '../../widgets/tp_guest_stepper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:trackparty/core/providers/chat_provider.dart';

import '../../core/api/api_exception.dart';
import '../../core/models/chat_model.dart';
import '../../core/models/event_model.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/providers/event_provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/event_service.dart';
import '../../core/services/invitation_service.dart';
import '../../core/utils/ticket_rules.dart';
import '../../theme/colors.dart';
import '../../theme/gradients.dart';

import '../../theme/shadows.dart';
import '../../theme/spacing.dart';
import '../../theme/theme_ext.dart';
import '../../widgets/event_share_sheet.dart';
import '../../core/utils/format.dart';
import 'order_cart_screen.dart';
import '../../widgets/tp_avatar.dart';
import '../../widgets/tp_badge.dart';
import '../../widgets/tp_pro_badge.dart';
import '../../widgets/tp_button.dart';
import '../../widgets/tp_screen_header.dart';
import '../../widgets/tp_confirm_sheet.dart';
import '../../widgets/tp_photo.dart';
import '../../widgets/tp_skeleton.dart';
import '../../widgets/tp_toast.dart';

void _exitEventDetail(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go('/feed');
  }
}

PreferredSizeWidget _backOnlyAppBar(BuildContext context) => AppBar(
  backgroundColor: Colors.transparent,
  elevation: 0,
  automaticallyImplyLeading: false,
  leadingWidth: 68,
  leading: Padding(
    padding: const EdgeInsets.only(left: Sp.md),
    child: Center(child: TpBackButton(onTap: () => _exitEventDetail(context))),
  ),
);

/// Fond neutre des boutons superposés à une photo (hero) — volontairement
/// indépendant du thème clair/sombre puisqu'il repose sur une image, pas
/// sur une surface de l'app.
const _kHeroOverlay = Color(0xFF616161); // = Colors.grey.shade700

/// Ombre de la barre d'action fixée en bas d'écran (billetterie/CTA) —
/// dupliquée 2× dans ce fichier avant extraction ici.
const _kBottomBarShadow = [
  BoxShadow(color: Color(0x1F1B1A2E), blurRadius: 24, offset: Offset(0, -4)),
];

class EventDetailScreen extends ConsumerStatefulWidget {
  final String id;
  // Code d'invitation issu d'un lien partagé (deeplink ?invite=CODE).
  final String? inviteCode;
  const EventDetailScreen({super.key, required this.id, this.inviteCode});

  @override
  ConsumerState<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends ConsumerState<EventDetailScreen>
    with WidgetsBindingObserver {
  bool _expanded = false;
  Timer? _pollTimer;
  bool _redeeming = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final code = widget.inviteCode;
    if (code != null && code.isNotEmpty) {
      _redeeming = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _redeemInvite(code));
    }
    _startPollingIfPending();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(eventDetailProvider(widget.id).notifier).refresh();
    }
  }

  void _startPollingIfPending() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      final event = ref.read(eventDetailProvider(widget.id)).valueOrNull;
      if (event == null) return;
      if (event.myJoinRequestStatus == 'pending') {
        ref.read(eventDetailProvider(widget.id).notifier).refresh();
      } else {
        _pollTimer?.cancel();
      }
    });
  }

  Future<void> _redeemInvite(String code) async {
    try {
      final res = await ref
          .read(invitationServiceProvider)
          .joinByLink(widget.id, code);
      if (!mounted) return;
      TpToast.success(
        context,
        res.requiresPurchase
            ? 'Accès débloqué — choisis ta place'
            : 'Tu as rejoint l\'événement !',
      );
    } catch (e) {
      if (!mounted) return;
      TpToast.error(
        context,
        e is ApiException ? e.message : 'Lien d\'invitation invalide.',
      );
    } finally {
      if (mounted) {
        setState(() => _redeeming = false);
        ref.invalidate(eventDetailProvider(widget.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final eventAsync = ref.watch(eventDetailProvider(widget.id));
    if (_redeeming) {
      return const Scaffold(
        body: SingleChildScrollView(child: SkEventDetail()),
      );
    }

    return eventAsync.when(
      loading: () =>
          const Scaffold(body: SingleChildScrollView(child: SkEventDetail())),
      error: (e, _) {
        final code = e is ApiException ? e.statusCode : null;
        if (code == 403) return _PrivateEventGate(eventId: widget.id);
        final isNotFound = code == 404;
        return Scaffold(
          backgroundColor: context.tpBg,
          appBar: _backOnlyAppBar(context),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Sp.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    PhosphorIcons.warningCircle(),
                    size: 48,
                    color: context.tpInkMute,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isNotFound
                        ? 'Cet événement n\'est plus disponible'
                        : 'Impossible de charger l\'événement',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: context.tpInkSub,
                    ),
                  ),
                  const SizedBox(height: 20),
                  TpButton(
                    label: isNotFound ? 'Retour' : 'Réessayer',
                    icon: isNotFound
                        ? PhosphorIcons.arrowLeft()
                        : PhosphorIcons.arrowCounterClockwise(),
                    size: TpButtonSize.md,
                    state: TpButtonState.idle,
                    onPressed: isNotFound
                        ? () => _exitEventDetail(context)
                        : () => ref.invalidate(eventDetailProvider(widget.id)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
      data: (event) => _EventDetailContent(
        event: event,
        expanded: _expanded,
        onToggleExpand: () => setState(() => _expanded = !_expanded),
        onParticipate: (itemId, qty) => ref
            .read(eventDetailProvider(widget.id).notifier)
            .participate(contributionItemId: itemId, quantity: qty),
        onCancelParticipation: () => ref
            .read(eventDetailProvider(widget.id).notifier)
            .cancelParticipation(),
        onJoinWaitlist: () =>
            ref.read(eventDetailProvider(widget.id).notifier).participate(),
      ),
    );
  }
}

class _EventDetailContent extends ConsumerStatefulWidget {
  final EventModel event;
  final bool expanded;
  final VoidCallback onToggleExpand;
  final Future<void> Function(String? itemId, int quantity) onParticipate;
  final Future<void> Function() onCancelParticipation;
  final Future<void> Function() onJoinWaitlist;

  const _EventDetailContent({
    required this.event,
    required this.expanded,
    required this.onToggleExpand,
    required this.onParticipate,
    required this.onCancelParticipation,
    required this.onJoinWaitlist,
  });

  @override
  ConsumerState<_EventDetailContent> createState() =>
      _EventDetailContentState();
}

class _EventDetailContentState extends ConsumerState<_EventDetailContent> {
  late bool _following;
  int _tab = 0; // 0 Tickets · 1 Détails · 2 Gestion
  // Panier intégré à l'onglet Tickets : le bouton principal en dépend.
  final _cartKey = GlobalKey<EventCartPanelState>();
  final ValueNotifier<CartSummary?> _cart = ValueNotifier(null);
  double? _distanceKm; // distance user → event (km), si la position est connue

  @override
  void dispose() {
    _cart.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _following = widget.event.organizerIsFollowing;
    _loadDistanceToEvent();
  }

  /// Calcule la distance jusqu'à l'événement à partir de la position GPS — mais
  /// seulement si la permission est DÉJÀ accordée (on n'ouvre aucune popup à
  /// l'ouverture du détail). Sert au marqueur « Moi » et au badge de distance.
  Future<void> _loadDistanceToEvent() async {
    final lat = widget.event.latitude, lng = widget.event.longitude;
    if (lat == null || lng == null) return;
    try {
      final perm = await Geolocator.checkPermission();
      if (perm != LocationPermission.always &&
          perm != LocationPermission.whileInUse) {
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      final meters = Geolocator.distanceBetween(
        pos.latitude,
        pos.longitude,
        lat,
        lng,
      );
      if (mounted) setState(() => _distanceKm = meters / 1000);
    } catch (e) {
      debugPrint('EventDetail: échec calcul distance — $e');
    }
  }

  String _fmtKm(double km) {
    if (km < 1) return '${(km * 1000).round()} m';
    return '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
  }

  @override
  void didUpdateWidget(_EventDetailContent old) {
    super.didUpdateWidget(old);
    if (old.event.organizerIsFollowing != widget.event.organizerIsFollowing) {
      _following = widget.event.organizerIsFollowing;
    }
  }

  EventModel get event => widget.event;

  String? get _myUserId {
    final authState = ref.read(authNotifierProvider).valueOrNull;
    return authState is AuthAuthenticated ? authState.user.id : null;
  }

  bool get _isOrganizer => _myUserId != null && event.organizerId == _myUserId;

  bool get _locked {
    final isCoOrganizer = event.isCoOrganizer;
    return event.isLocked && !_isOrganizer && !isCoOrganizer;
  }

  Future<void> _confirmDeleteEvent() async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await TpConfirmSheet.show(
      context,
      title: 'Supprimer cet événement ?',
      body:
          'Cette action est irréversible. L\'événement « ${event.title} » et '
          'ses billets seront définitivement supprimés. Les participants '
          'confirmés seront prévenus.',
      confirmLabel: 'Supprimer',
      icon: PhosphorIcons.trash(),
    );
    if (!confirmed) return;
    try {
      await ref.read(eventServiceProvider).deleteEvent(event.id);
      // Rafraîchir les feeds pour que l'événement disparaisse immédiatement.
      ref.invalidate(nearbyEventsFeedProvider);
      ref.invalidate(trendingEventsFeedProvider);
      ref.invalidate(myEventStatsProvider);
      if (!mounted) return;
      context.pop();
      messenger.showSnackBar(
        const SnackBar(content: Text('Événement supprimé.')),
      );
    } catch (e) {
      if (mounted) TpToast.error(context, 'Échec de la suppression.');
    }
  }

  bool get _canManage => _isOrganizer || event.isCoOrganizer || event.canScan;

  /// Le panier (billets / nature / proposition) n'existe que pour un event payant
  /// encore ouvert et accessible. Gratuit : participation directe (bouton).
  bool get _showCartPanel =>
      event.contributionType == 'monetaire' &&
      !event.isPast &&
      event.status != 'cancelled' &&
      !_locked;

  @override
  Widget build(BuildContext context) {
    final heroH = (MediaQuery.of(context).size.height * 0.42).clamp(
      260.0,
      420.0,
    );
    final canManage = _canManage;
    // Si les droits changent (ex. retiré du staff), on évite un onglet fantôme.
    final tab = (_tab == 2 && !canManage) ? 0 : _tab;

    return Scaffold(
      backgroundColor: context.tpBg,
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: heroH, child: _buildHero(context)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Sp.md, 8, Sp.md, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: Sp.sm,
                            runSpacing: Sp.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              TpBadge.eventCategory(
                                category: event.category,
                                label: event.displayCategoryName,
                                emoji: event.displayEmoji,
                              ),
                              TpBadge.visibility(event.visibility == 'private'),
                              if (event.contributionType != 'gratuit')
                                TpBadge.contrib(
                                  _contribLabel(event.contributionType),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${event.title}${event.quartier.isNotEmpty ? ' · ${event.quartier}' : ''}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              color: context.tpInk,
                              letterSpacing: -0.8,
                              height: 1.05,
                              shadows: const [
                                Shadow(
                                  color: Color(0x66000000),
                                  blurRadius: 12,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                      child: _buildOrganizerCard(context),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
              // Onglets collés en haut au scroll : Tickets · Détails · Gestion
              SliverPersistentHeader(
                pinned: true,
                delegate: _DetailTabsDelegate(
                  selected: tab,
                  showManage: canManage,
                  bg: context.tpBg,
                  onSelect: (i) => setState(() => _tab = i),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: Sp.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Toujours monté (masqué hors onglet) : la sélection de
                      // billets et un paiement en cours survivent au changement d'onglet.
                      Offstage(
                        offstage: tab != 0,
                        child: _buildTicketsTab(context),
                      ),
                      if (tab == 1) _buildDetailsTab(context),
                      if (tab == 2) _buildManageTab(context),
                    ],
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ),
          // CTA de réservation : sur Tickets et Détails, pas sur Gestion.
          if (tab != 2)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: ValueListenableBuilder<CartSummary?>(
                valueListenable: _cart,
                builder: (context, _, _) => _buildBottomCta(context),
              ),
            ),
        ],
      ),
    );
  }

  // ── Onglet 1 : Tickets (prix + tout ce qui concerne la réservation) ────────
  Widget _buildTicketsTab(BuildContext context) {
    final cart = _showCartPanel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_locked) _buildPrivateLockedNotice(context),
        _buildPriceSummary(context),
        if (cart)
          // Billets par catégorie / prix unique / nature / proposition : tout
          // se choisit ici, le bouton du bas valide la sélection.
          EventCartPanel(
            key: _cartKey,
            event: event,
            onSummary: (s) => _cart.value = s,
          )
        else ...[
          if (event.ticketCategories.isNotEmpty)
            _buildTicketCategories(context),
          if (event.contributionItems.isNotEmpty ||
              event.allowInKindProposals ||
              event.myInKindProposal != null)
            _buildContributions(context),
        ],
        if (event.myGuestAllowance > 0) _buildGuestAllowanceNote(context),
        _buildParticipantActions(context, tickets: true),
        if (event.resaleListingsCount > 0) _buildResaleLink(context),
      ],
    );
  }

  /// Event privé : l'invité peut prendre les billets de ses accompagnants.
  Widget _buildGuestAllowanceNote(BuildContext context) {
    final n = event.myGuestAllowance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: kViolet.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
        child: Row(children: [
          Icon(PhosphorIcons.usersThree(PhosphorIconsStyle.fill), color: kViolet, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Tu peux prendre jusqu\'à ${n + 1} billets : le tien + ${guestsLabel(n)}. '
              'Garde leurs billets sur ton téléphone, ou transfère-les à ceux qui ont un compte.',
              style: TextStyle(fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w600, color: context.tpInkSub),
            ),
          ),
        ]),
      ),
    );
  }

  /// Billets revendus par des participants (marketplace, paiement hors app).
  Widget _buildResaleLink(BuildContext context) {
    final n = event.resaleListingsCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
      child: Semantics(
        button: true,
        label: '$n billet${n > 1 ? 's' : ''} en revente',
        child: GestureDetector(
          onTap: () => context.push('/resale', extra: {'eventId': event.id, 'title': event.title}),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: context.tpCard,
              borderRadius: BorderRadius.circular(Radii.lg),
              border: Border.all(color: kPrimary.withValues(alpha: 0.30)),
            ),
            child: Row(children: [
              Icon(PhosphorIcons.storefront(PhosphorIconsStyle.fill), color: kPrimary, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$n billet${n > 1 ? 's' : ''} en revente',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: context.tpInk)),
                  Text('Proposés par des participants qui ne peuvent plus venir',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.tpInkSub)),
                ]),
              ),
              Icon(PhosphorIcons.caretRight(), color: context.tpInkMute, size: 16),
            ]),
          ),
        ),
      ),
    );
  }

  // ── Onglet 2 : Détails (tout sur l'événement) ──────────────────────────────
  Widget _buildDetailsTab(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildInfoGrid(context),
        _buildDescription(context),
        _buildMinimap(context),
      ],
    );
  }

  // ── Onglet 3 : Gestion (organisateur, co-organisateurs, staff) ─────────────
  Widget _buildManageTab(BuildContext context) {
    final isOrganizer = _isOrganizer;
    final canManage = isOrganizer || event.isCoOrganizer; // hors simple staff
    final canBoost =
        isOrganizer &&
        event.status == 'published' &&
        (event.visibility == 'public' || event.showPrivateEventPublicly);
    final title = {'title': event.title};

    Widget section(String label, List<Widget> tiles) => Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: Sp.sm),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: context.tpInkSub,
                letterSpacing: 0.4,
              ),
            ),
          ),
          ...tiles,
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Accès rapide à l'entrée (staff inclus)
        if (event.canScan)
          section('ENTRÉES', [
            _ManageTile(
              icon: PhosphorIcons.qrCode(),
              title: 'Scanner les entrées',
              subtitle: 'Scanner le QR code d\'un billet',
              highlight: true,
              onTap: () => context.push('/event/${event.id}/scan'),
            ),
            _ManageTile(
              icon: PhosphorIcons.listChecks(),
              title: 'Entrées validées',
              subtitle: 'Liste des billets scannés',
              onTap: () =>
                  context.push('/event/${event.id}/checkins', extra: title),
            ),
          ]),
        if (canManage)
          section('PILOTAGE', [
            _buildDashboardEntry(context),
            _ManageTile(
              icon: PhosphorIcons.users(),
              title: 'Participants',
              subtitle: event.showTicketCounts && event.maxParticipants != null
                  ? '${event.participantsCount} / ${event.maxParticipants}'
                  : '${event.participantsCount} inscrits',
              onTap: () =>
                  context.push('/event/${event.id}/participants', extra: title),
            ),
            _ManageTile(
              icon: PhosphorIcons.userPlus(),
              title: 'Inviter des personnes',
              subtitle: 'Invitations et lien de partage',
              onTap: () =>
                  context.push('/event/${event.id}/invite', extra: title),
            ),
            _ManageTile(
              icon: PhosphorIcons.identificationBadge(),
              title: 'Staff',
              subtitle: 'Membres autorisés à scanner',
              onTap: () =>
                  context.push('/event/${event.id}/staff', extra: title),
            ),
            if (isOrganizer)
              _ManageTile(
                icon: PhosphorIcons.usersThree(),
                title: 'Co-organisateurs',
                subtitle: 'Gérer qui co-organise',
                onTap: () => context.push(
                  '/event/${event.id}/co-organizers',
                  extra: title,
                ),
              ),
          ]),
        if (canBoost) section('PROMOTION', [_buildBoostEntry(context)]),
        if (isOrganizer)
          section('ÉVÉNEMENT', [
            _ManageTile(
              icon: PhosphorIcons.pencilSimple(),
              title: 'Modifier l\'événement',
              subtitle: 'Infos, billets, date, lieu…',
              onTap: () =>
                  context.push('/event/${event.id}/edit', extra: event),
            ),
            _ManageTile(
              icon: PhosphorIcons.copySimple(),
              title: 'Dupliquer l\'événement',
              subtitle: 'Créer une copie à modifier',
              onTap: () =>
                  context.push('/event/${event.id}/clone', extra: event),
            ),
            _ManageTile(
              icon: PhosphorIcons.trash(),
              title: 'Supprimer l\'événement',
              subtitle: 'Action irréversible',
              danger: true,
              onTap: _confirmDeleteEvent,
            ),
          ]),
      ],
    );
  }

  Widget _buildPrivateLockedNotice(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: kWarning.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(color: kWarning.withValues(alpha: 0.35)),
        ),
        child: const Text(
          'Cet événement est privé. Pour participer, envoyez une demande à l’organisateur.',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _buildHero(BuildContext context) {
    return SizedBox(
      height: 380,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Hero(
            tag: 'event_cover_${event.id}',
            child: event.coverImageUrl != null
                ? CachedNetworkImage(
                    imageUrl: event.coverImageUrl!,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: double.infinity,
                    errorWidget: (ctx, url, err) => const TpPhoto(),
                    placeholder: (ctx, url) => const TpPhoto(),
                  )
                : const TpPhoto(),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0x11000000), // subtle overlay
                  Colors.transparent,
                  Colors.transparent,
                  context.tpBg,
                ],
                stops: const [0.0, 0.12, 0.88, 1.0],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Sp.md,
                vertical: Sp.sm,
              ),
              child: Builder(
                builder: (context) {
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Pas de bouton retour ici : la navigation système
                      // suffit sur cet écran. Le spacer équilibre la Row
                      // avec les actions organisateur à droite.
                      const SizedBox(width: 44),
                      Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: Column(
                          children: [
                            _HeroBtn(
                              icon: event.isSaved
                                  ? PhosphorIcons.heart(PhosphorIconsStyle.fill)
                                  : PhosphorIcons.heart(),
                              semanticLabel: event.isSaved
                                  ? 'Retirer des favoris'
                                  : 'Sauvegarder',
                              activeColor: kTertiary,
                              active: event.isSaved,
                              backgroundColor: event.isSaved
                                  ? null
                                  : _kHeroOverlay.withValues(alpha: 0.9),
                              onTap: () async {
                                final svc = ref.read(eventServiceProvider);
                                if (event.isSaved) {
                                  await svc.unsaveEvent(event.id);
                                } else {
                                  await svc.saveEvent(event.id);
                                }
                                ref.invalidate(eventDetailProvider(event.id));
                                ref.invalidate(savedEventsProvider);
                              },
                            ),
                            const SizedBox(height: 8),
                            _HeroBtn(
                              icon: PhosphorIcons.shareNetwork(),
                              semanticLabel: 'Partager',
                              backgroundColor: _kHeroOverlay.withValues(
                                alpha: 0.9,
                              ),
                              onTap: () => showEventShareSheet(
                                context,
                                eventId: event.id,
                                eventTitle: event.title,
                                isPrivate: event.visibility == 'private',
                                //canInvite: _isOrganizer || event.isCoOrganizer,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          // badges and title moved out of the hero to avoid duplication
        ],
      ),
    );
  }

  Widget _buildOrganizerCard(BuildContext context) {
    final org = event.organizer;
    final name = org?.displayName ?? event.organizerName;
    final avatarUrl = org?.avatarUrl ?? event.organizerAvatarUrl;
    final rating = org?.promoterProfile?.avgRating ?? event.avgRating;

    final isMyEvent = _isOrganizer;

    return Semantics(
      button: event.organizerId.isNotEmpty,
      label: 'Voir le profil de $name',
      child: GestureDetector(
        onTap: event.organizerId.isNotEmpty
            ? () => context.push('/promoter/${event.organizerId}')
            : null,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.tpCard,
            borderRadius: BorderRadius.circular(Radii.card),
            boxShadow: Shadows.md,
          ),
          child: Row(
            children: [
              TpAvatar(
                name: name,
                imageUrl: avatarUrl,
                size: 52,
                ringColor: kAccent,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: context.tpInk,
                            ),
                          ),
                        ),
                        if (event.organizerIsPromoter) ...[
                          const SizedBox(width: Sp.sm),
                          TpBadge.promoter(),
                        ],
                        if (event.organizerIsPro) ...[
                          const SizedBox(width: 6),
                          const TpProBadge(),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        ...List.generate(
                          rating.round().clamp(0, 5),
                          (_) => Icon(
                            PhosphorIcons.star(PhosphorIconsStyle.fill),
                            color: kWarning,
                            size: 14,
                          ),
                        ),
                        ...List.generate(
                          (5 - rating.round()).clamp(0, 5),
                          (_) => Icon(
                            PhosphorIcons.star(),
                            color: kWarning,
                            size: 14,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          rating.toStringAsFixed(1),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: context.tpInkSub,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!isMyEvent && event.organizerId.isNotEmpty) ...[
                const SizedBox(width: 10),
                Semantics(
                  button: true,
                  label: _following
                      ? 'Se désabonner'
                      : 'Suivre ${event.organizerName}',
                  child: GestureDetector(
                    onTap: () async {
                      final wasFollowing = _following;
                      setState(() => _following = !_following);
                      try {
                        if (wasFollowing) {
                          await ref
                              .read(authServiceProvider)
                              .unfollowPromoter(event.organizerId);
                        } else {
                          await ref
                              .read(authServiceProvider)
                              .followPromoter(event.organizerId);
                        }
                      } catch (_) {
                        if (mounted) {
                          setState(() => _following = wasFollowing);
                          TpToast.error(
                            context,
                            wasFollowing
                                ? 'Impossible de se désabonner'
                                : 'Impossible de suivre ce promoteur',
                          );
                        }
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: _following ? kPrimary : Colors.transparent,
                        borderRadius: BorderRadius.circular(Radii.tag),
                        border: Border.all(color: kPrimary, width: 1.5),
                      ),
                      child: Text(
                        _following ? 'Abonné ✓' : 'Suivre',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _following ? Colors.white : kPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Onglet « Détails » : date, lieu et (si public) nombre d'inscrits.
  Widget _buildInfoGrid(BuildContext context) {
    final startFormatted = DateFormat(
      'EEE d MMM · HH\'h\'mm',
      'fr_FR',
    ).format(event.startAt.toLocal());
    final location = [
      event.quartier,
      event.city,
    ].where((s) => s.isNotEmpty).join(', ');
    final participantLabel = !event.showTicketCounts
        ? 'Participants'
        : event.maxParticipants != null
        ? '${event.participantsCount} / ${event.maxParticipants}'
        : '${event.participantsCount} participants';
    final canSeeParticipants = _isOrganizer || event.isCoOrganizer;

    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _InfoCard(
                  icon: PhosphorIcons.calendar(),
                  iconColor: kPrimary,
                  title: startFormatted,
                  subtitle: _relativeDate(event.startAt),
                ),
              ),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: _InfoCard(
                  icon: PhosphorIcons.mapPin(),
                  iconColor: kError,
                  title: location.isNotEmpty ? location : event.addressLabel,
                  subtitle: event.addressLabel,
                ),
              ),
            ],
          ),
          if (canSeeParticipants || event.showTicketCounts) ...[
            const SizedBox(height: Sp.sm),
            _InfoCard(
              icon: PhosphorIcons.users(),
              iconColor: kSuccess,
              title: participantLabel,
              subtitle: 'Inscrits',
            ),
          ],
          // « 3 amis y vont » : contacts qui ont accepté de partager.
          if (!event.friendsGoing.isEmpty) ...[
            const SizedBox(height: Sp.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: kPrimary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(Radii.card),
                border: Border.all(color: kPrimary.withValues(alpha: 0.18)),
              ),
              child: FriendsGoingRow(
                data: event.friendsGoing,
                avatarSize: 28,
                fontSize: 14,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Onglet « Tickets » : résumé du tarif (gratuit / dès X FCFA / en nature).
  Widget _buildPriceSummary(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
      child: _InfoCard(
        icon: PhosphorIcons.gift(),
        iconColor: kWarning,
        title: _contribLabel(event.contributionType),
        subtitle: event.contributionType != 'monetaire'
            ? 'Entrée libre'
            : [
                if (event.priceFrom != null)
                  'Dès ${event.priceFrom} FCFA'
                else if (event.contributionAmount != null)
                  '${event.contributionAmount!.toStringAsFixed(0)} FCFA',
                if (event.contributionItems.isNotEmpty)
                  '${event.contributionItems.length} en nature',
              ].join(' · '),
      ),
    );
  }

  Widget _buildDashboardEntry(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
      child: Semantics(
        button: true,
        label: 'Tableau de bord de l\'événement',
        child: GestureDetector(
          onTap: () => context.push(
            '/event/${event.id}/dashboard',
            extra: {'title': event.title},
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: kPrimary,
              borderRadius: BorderRadius.circular(Radii.lg),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x28FF4B26),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.20),
                    borderRadius: BorderRadius.circular(Radii.md),
                  ),
                  child: Icon(
                    PhosphorIcons.chartBar(PhosphorIconsStyle.fill),
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Dashboard',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        'Entrées · Staff · Co-orgas →',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.75),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  PhosphorIcons.caretRight(),
                  color: Colors.white.withValues(alpha: 0.75),
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBoostEntry(BuildContext context) {
    final sponsored = event.isSponsored;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
      child: Semantics(
        button: true,
        label: 'Booster cet événement',
        child: GestureDetector(
          onTap: () => context.push(
            '/event/${event.id}/boost',
            extra: {'title': event.title},
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: context.tpCard,
              borderRadius: BorderRadius.circular(Radii.lg),
              border: Border.all(color: kWarning.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [kWarning, kTertiary],
                    ),
                    borderRadius: BorderRadius.circular(Radii.md),
                  ),
                  child: const Icon(
                    Icons.rocket_launch_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sponsored ? 'Boost actif' : 'Booster mon événement',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: context.tpInk,
                        ),
                      ),
                      Text(
                        sponsored
                            ? 'En avant dans le fil et sur la carte'
                            : 'Plus de visibilité dans le fil et la carte →',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: context.tpInkSub,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  PhosphorIcons.caretRight(),
                  color: context.tpInkSub,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDescription(BuildContext context) {
    final desc = event.description ?? '';
    if (desc.isEmpty) return const SizedBox.shrink();
    final short = desc.length > 120 ? '${desc.substring(0, 120)}…' : desc;

    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'À propos',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: context.tpInk,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: Sp.sm),
          Text(
            widget.expanded ? desc : short,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: context.tpInkSub,
              height: 1.5,
            ),
          ),
          if (desc.length > 120)
            Semantics(
              button: true,
              label: widget.expanded ? 'Voir moins' : 'Voir plus',
              child: GestureDetector(
                onTap: widget.onToggleExpand,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    widget.expanded ? 'Voir moins' : 'Voir plus',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: kPrimary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildContributions(BuildContext context) {
    final proposal = event.myInKindProposal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Contributions en nature',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: context.tpInk,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: Sp.sm),
          if (event.contributionItems.isNotEmpty) ...[
            ...event.contributionItems.map((item) => _ContribRow(item: item)),
          ],
          if (proposal != null) ...[
            if (event.contributionItems.isNotEmpty) const SizedBox(height: 8),
            _MyProposalStatusBanner(proposal: proposal),
          ] else if (event.allowInKindProposals) ...[
            if (event.contributionItems.isNotEmpty) const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: context.tpCard,
                borderRadius: BorderRadius.circular(Radii.md),
                border: Border.all(color: kPrimary.withValues(alpha: 0.28)),
              ),
              child: Row(
                children: [
                  const Text('🎁', style: TextStyle(fontSize: 20)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Propositions libres acceptées',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: context.tpInk,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Propose un apport en nature au promoteur depuis « Je participe ».',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: context.tpInkSub,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTicketCategories(BuildContext context) {
    final cats = [...event.ticketCategories]
      ..sort((a, b) => a.order.compareTo(b.order));
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Billets',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: context.tpInk,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: Sp.sm),
          // Les cartes de billets sont purement informatives (aucune action au tap).
          ...cats.map(
            (c) =>
                _CategoryCard(category: c, showCounts: event.showTicketCounts),
          ),
        ],
      ),
    );
  }

  Widget _buildMinimap(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Localisation',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: context.tpInk,
                  letterSpacing: -0.3,
                ),
              ),
              Semantics(
                button: true,
                label: 'Voir sur la carte',
                child: GestureDetector(
                  onTap: () => context.go(
                    '/map?eventLat=${event.latitude ?? ''}&eventLng=${event.longitude ?? ''}&eventTitle=${Uri.encodeComponent(event.title)}&eventId=${event.id}',
                  ),
                  child: const Text(
                    'Itinéraire →',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: kPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Semantics(
            label: 'Carte de localisation — ${event.addressLabel}',
            button: true,
            child: GestureDetector(
              onTap: () => context.go(
                '/map?eventLat=${event.latitude ?? ''}&eventLng=${event.longitude ?? ''}&eventTitle=${Uri.encodeComponent(event.title)}&eventId=${event.id}',
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Radii.card),
                child: SizedBox(
                  height: 140,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CustomPaint(painter: _MinimapPainter()),
                      Center(
                        child: Transform.translate(
                          offset: const Offset(0, -28),
                          child: _MinimapPin(emoji: event.displayEmoji),
                        ),
                      ),
                      // Marqueur « ma position » (visible si le GPS est connu)
                      if (_distanceKm != null)
                        const Positioned(
                          left: 22,
                          bottom: 42,
                          child: _MinimapMeMarker(),
                        ),
                      // Badge de distance réelle
                      if (_distanceKm != null)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xE61B1A2E),
                              borderRadius: BorderRadius.circular(Radii.pill),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  PhosphorIcons.personSimpleWalk(),
                                  size: 12,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'à ${_fmtKm(_distanceKm!)}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [Color(0xBB000000), Colors.transparent],
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                PhosphorIcons.mapPin(PhosphorIconsStyle.fill),
                                size: 13,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  event.addressLabel,
                                  maxLines: 1,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const Text(
                                'Voir →',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParticipantActions(
    BuildContext context, {
    bool tickets = false,
    bool scan = false,
  }) {
    final participating = tickets && event.isParticipating;
    final canScan = scan && event.canScan;
    if (!participating && !canScan) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
      child: Column(
        children: [
          if (participating) ...[
            Semantics(
              button: true,
              label: event.myTicketsCount > 1 ? 'Mes billets' : 'Mon billet',
              child: GestureDetector(
                onTap: () => context.push(
                  event.myTicketsCount > 1
                      ? '/my-tickets'
                      : '/ticket/${event.id}',
                ),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: context.tpCard,
                    borderRadius: BorderRadius.circular(Radii.lg),
                    border: Border.all(color: kSuccess.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: kSuccess.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(Radii.md),
                        ),
                        child: Icon(
                          PhosphorIcons.ticket(PhosphorIconsStyle.fill),
                          color: kSuccess,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              event.myTicketsCount > 1
                                  ? 'Mes billets (${event.myTicketsCount})'
                                  : 'Mon billet',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: context.tpInk,
                              ),
                            ),
                            Text(
                              event.myTicketsCount > 1
                                  ? 'Voir tes QR codes d\'entrée'
                                  : 'Voir mon QR code d\'entrée',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: context.tpInkSub,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        PhosphorIcons.caretRight(),
                        color: context.tpInkMute,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          if (canScan) ...[
            if (participating) const SizedBox(height: 10),
            Semantics(
              button: true,
              label: 'Scanner les entrées',
              child: GestureDetector(
                onTap: () => context.push('/event/${event.id}/scan'),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: context.tpCard,
                    borderRadius: BorderRadius.circular(Radii.lg),
                    border: Border.all(color: kPrimary.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: kPrimary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(Radii.md),
                        ),
                        child: Icon(
                          PhosphorIcons.qrCode(),
                          color: kPrimary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Scanner les entrées',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: context.tpInk,
                              ),
                            ),
                            Text(
                              'Scanner le QR code d\'un billet',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: context.tpInkSub,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        PhosphorIcons.caretRight(),
                        color: context.tpInkMute,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBottomCta(BuildContext context) {
    final participating = event.isParticipating;
    final waitlisted = event.isWaitlisted;
    final past = event.isPast;
    final cancelled = event.status == 'cancelled';
    final fullNoSlot = event.isFull && !participating && !waitlisted;
    // Panier intégré (event payant) : le bouton suit la sélection de l'onglet Tickets.
    final cart = _showCartPanel ? _cart.value : null;
    if (cart != null && !cart.inCartPhase) return const SizedBox.shrink();

    // Event payant : acquisition de billets via le panier (jamais d'annulation
    // au niveau de l'event ; les billets payants ne s'annulent pas).
    final isPaid = event.contributionType == 'monetaire';
    final atLimit = isPaid && hasReachedTicketLimit(event);
    final hasTickets = event.myTicketsCount > 0;
    final canAccessChat = _isOrganizer || event.isCoOrganizer || hasTickets;

    // Event payant par catégorie « complet » : plus aucune catégorie en vente
    // NI option en nature disponible. (max_participants est null dans ce mode,
    // donc event.isFull ne le détecte pas — on regarde le stock réel.)
    final usesCategories = event.ticketCategories.isNotEmpty;
    final paidSoldOut =
        isPaid &&
        usesCategories &&
        !event.ticketCategories.any(
          (c) => c.price > 0 && c.onSale && !c.isSoldOut,
        ) &&
        !event.contributionItems.any((i) => i.isAvailable) &&
        !event.allowInKindProposals;

    final IconData? iconData = isPaid
        ? ((atLimit || paidSoldOut)
              ? null
              : PhosphorIcons.ticket()) // pas d'icône → texte centré
        : participating
        ? PhosphorIcons.xCircle()
        : waitlisted
        ? PhosphorIcons.clockCountdown()
        : fullNoSlot
        ? PhosphorIcons.listPlus()
        : PhosphorIcons.checkCircle();

    String label;
    if (cancelled) {
      label = 'Événement annulé';
    } else if (past) {
      label = 'Événement terminé';
    } else if (isPaid) {
      if (paidSoldOut) {
        label = 'Événement complet';
      } else if (atLimit) {
        label = 'Déjà ${event.maxTicketsPerUserPerEvent} billets (max)';
      } else if (cart != null) {
        if (!cart.purchasable) {
          label = 'Proposer un apport en nature';
        } else if (cart.total == 0) {
          label = _tab != 0
              ? (hasTickets
                    ? 'Acheter d\'autres billets'
                    : 'Choisir mes billets')
              : 'Sélectionne un billet';
        } else if (cart.paidAmount > 0) {
          label = 'Payer ${formatFcfa(cart.paidAmount)}';
        } else {
          label = cart.hasNature
              ? 'Confirmer ma contribution'
              : 'Confirmer ma participation';
        }
      } else if (hasTickets) {
        label = 'Acheter d\'autres billets';
      } else {
        label = 'Je participe';
      }
    } else if (participating) {
      if (event.myTicketsCount > 0) {
        label = 'Annuler ma participation';
      } else {
        label = 'Je participe';
      }
    } else if (waitlisted) {
      final pos = event.waitlistPosition;
      label = pos != null
          ? 'En attente — #$pos · Quitter'
          : 'En liste d\'attente · Quitter';
    } else if (fullNoSlot) {
      label = 'Rejoindre la liste d\'attente';
    } else if (event.showTicketCounts) {
      final count = event.maxParticipants != null
          ? '${event.participantsCount} / ${event.maxParticipants}'
          : '${event.participantsCount}';
      label = 'Je participe — $count';
    } else {
      label = 'Je participe';
    }

    final cartBlocks =
        cart != null &&
        cart.purchasable &&
        _tab == 0 &&
        (cart.total == 0 || !cart.withinLimit);
    final isDisabled =
        cancelled || past || atLimit || paidSoldOut || cartBlocks;

    if (_locked) {
      //verifie si l'utilisateur a deja une invitation en attente pour cet evenement
      final invitations = ref.watch(invitationsProvider).valueOrNull ?? [];

      final pendingInvitation = invitations.any(
        (inv) =>
            inv.isPending &&
            inv.invitationType == 'event' &&
            inv.event?.id == event.id,
      );
      final status = event.myJoinRequestStatus;

      final String ctaLabel;
      final IconData ctaIcon;
      final bool ctaDisabled;

      if (pendingInvitation) {
        ctaLabel = 'Répondre à l’invitation';
        ctaIcon = PhosphorIcons.envelopeOpen();
        ctaDisabled = false;
      } else if (status == 'pending') {
        ctaLabel = 'Demande envoyée — en attente';
        ctaIcon = PhosphorIcons.clockCountdown();
        ctaDisabled = true;
      } else if (status == 'rejected') {
        ctaLabel = 'Demande refusée — Renvoyer';
        ctaIcon = PhosphorIcons.arrowCounterClockwise();
        ctaDisabled = false;
      } else {
        ctaLabel = 'Envoyer une demande de participation';
        ctaIcon = PhosphorIcons.paperPlaneTilt();
        ctaDisabled = false;
      }

      return Container(
        decoration: BoxDecoration(
          color: context.tpCard,
          boxShadow: _kBottomBarShadow,
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.md),
            child: TpButton(
              label: ctaLabel,
              icon: ctaIcon,
              fullWidth: true,
              state: ctaDisabled ? TpButtonState.disabled : TpButtonState.idle,
              onPressed: ctaDisabled
                  ? null
                  : () async {
                      if (pendingInvitation) {
                        if (!context.mounted) return;

                        context.push('/invitations');
                        return;
                      }

                      final guests = await showGuestCountSheet(
                        context,
                        title: 'Tu viens accompagné(e) ?',
                        subtitle: "Indique combien de personnes t'accompagnent "
                            "(conjoint, enfants…). L'organisateur valide ta demande.",
                        max: 10,
                        confirmLabel: 'Envoyer la demande',
                      );
                      if (guests == null) return;
                      try {
                        await ref
                            .read(eventServiceProvider)
                            .requestPrivateJoin(event.id, guests: guests);

                        if (!context.mounted) return;

                        TpToast.success(
                          context,
                          'Demande envoyée à l\'organisateur.',
                        );

                        // Rafraîchir l'événement pour mettre à jour le statut
                        ref.invalidate(eventDetailProvider(event.id));
                      } catch (_) {
                        if (!context.mounted) return;

                        TpToast.error(
                          context,
                          'Impossible d\'envoyer la demande.',
                        );
                      }
                    },
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: context.tpCard,
        boxShadow: _kBottomBarShadow,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.md),
          child: Row(
            children: [
              Semantics(
                button: true,
                label: canAccessChat
                    ? 'Ouvrir le chat de l\'événement'
                    : 'Chat verrouillé — billet requis',
                child: GestureDetector(
                  onTap: canAccessChat
                      ? () => context.push('/chat/${event.chatRoomId}')
                      : () {
                          showDialog(
                            context: context,
                            builder: (_) => AlertDialog(
                              title: const Text('Billet requis'),
                              content: const Text(
                                'Vous devez avoir un billet pour rejoindre le chat de cet événement.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('OK'),
                                ),
                              ],
                            ),
                          );
                        },
                  child: Opacity(
                    opacity: canAccessChat ? 1.0 : 0.4,
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: _kHeroOverlay.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(Radii.lg),
                        border: Border.all(color: context.tpHair),
                      ),
                      child: Icon(
                        PhosphorIcons.chatCircle(),
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: Sp.md),
              Builder(
                builder: (context) {
                  // Organisateur / co-organisateur → invite directement (sheet de
                  // recherche ou écran bulk pour un event privé). Participant simple
                  // → partage le lien de l'event (pas de pouvoir d'invitation).
                  final canInviteDirectly = _isOrganizer || event.isCoOrganizer;
                  return Semantics(
                    button: true,
                    label: canInviteDirectly
                        ? 'Inviter un ami'
                        : 'Partager l\'événement',
                    child: GestureDetector(
                      onTap: () => canInviteDirectly
                          ? _showInviteSheet(context)
                          : showEventShareSheet(
                              context,
                              eventId: event.id,
                              eventTitle: event.title,
                            ),
                      child: Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade700.withOpacity(0.9),
                          borderRadius: BorderRadius.circular(Radii.lg),
                          border: Border.all(color: context.tpHair),
                        ),
                        child: Icon(
                          canInviteDirectly
                              ? PhosphorIcons.userPlus()
                              : PhosphorIcons.shareNetwork(),
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: TpButton(
                  label: label,
                  icon: iconData,
                  fullWidth: true,
                  state: isDisabled
                      ? TpButtonState.disabled
                      : (cart?.submitting == true
                            ? TpButtonState.loading
                            : TpButtonState.idle),
                  onPressed: isDisabled
                      ? null
                      : () async {
                          if (isPaid) {
                            // Le panier vit dans l'onglet Tickets : depuis un
                            // autre onglet on y revient, sinon on valide.
                            if (_tab != 0) {
                              setState(() => _tab = 0);
                              return;
                            }
                            if (cart != null &&
                                cart.purchasable &&
                                cart.total > 0) {
                              await _cartKey.currentState?.submit();
                            }
                            return;
                          }
                          try {
                            if (participating || waitlisted) {
                              await widget.onCancelParticipation();
                            } else if (fullNoSlot) {
                              await widget.onJoinWaitlist();
                            } else {
                              await widget.onParticipate(null, 1);
                            }
                          } catch (e) {
                            if (!mounted) return;
                            TpToast.error(
                              context,
                              e is ApiException
                                  ? e.message
                                  : 'Action impossible.',
                            );
                          }
                        },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showInviteSheet(BuildContext context) {
    // Organisateur / co-org d'un événement privé → écran d'invitation complet
    // (sélection par listes + « tout sélectionner » + lien partageable). Sinon,
    // sheet simple d'invitation par recherche (un destinataire à la fois).
    final canBulk =
        (_isOrganizer || event.isCoOrganizer) && event.visibility == 'private';
    if (canBulk) {
      context.push('/event/${event.id}/invite', extra: {'title': event.title});
      return;
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _InviteSheet(eventId: event.id, eventTitle: event.title),
    );
  }

  String _relativeDate(DateTime dt) {
    final now = DateTime.now();
    if (dt.isBefore(now)) return 'Terminé';

    // Comparaison en jours CALENDAIRES (pas en tranches de 24 h).
    final today = DateTime(now.year, now.month, now.day);
    final eventDay = DateTime(dt.year, dt.month, dt.day);
    final days = eventDay.difference(today).inDays;

    if (days == 0) return dt.hour >= 18 ? 'Ce soir' : "Aujourd'hui";
    if (days == 1) return 'Demain';
    if (days < 7) return 'Dans $days jours';
    if (days < 14) return 'Dans une semaine';
    return 'Dans ${days ~/ 7} semaines';
  }
}

String _contribLabel(String type) => switch (type) {
  'monetaire' => 'Payant',
  _ => 'Gratuit',
};

// ── Hero button ───────────────────────────────────────────────────────────────

class _HeroBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String semanticLabel;
  final bool active;
  final Color? activeColor;
  final Color? backgroundColor;

  const _HeroBtn({
    required this.icon,
    required this.onTap,
    required this.semanticLabel,
    this.active = false,
    this.activeColor,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: backgroundColor != null
                ? backgroundColor
                : (active && activeColor != null
                      ? activeColor!.withValues(alpha: 0.85)
                      : Colors.black.withValues(alpha: 0.45)),
            borderRadius: BorderRadius.circular(Radii.md),
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

// ── Info card ─────────────────────────────────────────────────────────────────

class _InfoCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;

  const _InfoCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: context.tpCard,
        borderRadius: BorderRadius.circular(Radii.button),
        border: Border.all(color: context.tpHair),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(Radii.tag),
            ),
            child: Icon(icon, color: iconColor, size: 17),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: context.tpInk,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: context.tpInkSub,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Carte catégorie de billet ─────────────────────────────────────────────────

class _CategoryCard extends StatelessWidget {
  final TicketCategoryModel category;
  final bool showCounts;
  const _CategoryCard({required this.category, this.showCounts = false});

  Color get _accent {
    final c = category.color;
    if (c.length == 7 && c.startsWith('#')) {
      final v = int.tryParse(c.substring(1), radix: 16);
      if (v != null) return Color(0xFF000000 | v);
    }
    return kPrimary;
  }

  @override
  Widget build(BuildContext context) {
    // Catégorie épuisée → carte grisée (avec le badge « Complet » conservé).
    return Opacity(
      opacity: category.isSoldOut ? 0.5 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.tpCard,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(color: context.tpHair),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    category.name,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: context.tpInk,
                    ),
                  ),
                ),
                Text(
                  '${category.price} FCFA',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: _accent,
                  ),
                ),
              ],
            ),
            if (category.advantages.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...category.advantages.map(
                (a) => Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 6, right: 8),
                        child: Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            color: _accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          a,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                            color: context.tpInkSub,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_stockLabel != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _stockColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
                child: Text(
                  _stockLabel!,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: _stockColor,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String? get _stockLabel {
    // « Complet » est toujours montré (info d'achat essentielle) ; les compteurs
    // de places ne sont révélés que si le promoteur l'a activé.
    if (category.isSoldOut) return 'Complet';
    if (!showCounts) return null;
    if (category.isLowStock) return 'Dernières places';
    if (category.remaining != null)
      return '${category.remaining} billets restants';
    return null;
  }

  Color get _stockColor {
    if (category.isSoldOut) return kError;
    if (category.isLowStock) return kAccent;
    return kSuccess;
  }
}

// ── Contribution row ──────────────────────────────────────────────────────────

class _ContribRow extends StatelessWidget {
  final ContributionItemModel item;
  const _ContribRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final ratio = item.quantityTotal > 0
        ? item.quantityTaken / item.quantityTotal
        : 0.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.sm),
      child: Opacity(
        opacity: item.isAvailable ? 1 : 0.5,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.tpCard,
            borderRadius: BorderRadius.circular(Radii.button),
            border: Border.all(color: context.tpHair),
          ),
          child: Row(
            children: [
              Text(item.emoji, style: const TextStyle(fontSize: 24)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: context.tpInk,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          item.isAvailable
                              ? '${item.quantityRemaining} restant${item.quantityRemaining > 1 ? 's' : ''}'
                              : 'Épuisé',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: item.isAvailable ? kSuccess : kError,
                          ),
                        ),
                      ],
                    ),
                    if (item.categoryName != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        'Donne un billet ${item.categoryName}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: kPrimary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.xs),
                      child: LinearProgressIndicator(
                        value: ratio,
                        backgroundColor: context.tpHair,
                        valueColor: AlwaysStoppedAnimation(
                          item.isAvailable ? kPrimary : kError,
                        ),
                        minHeight: 6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${item.quantityTaken} / ${item.quantityTotal} pris',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: context.tpInkSub,
                      ),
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

// ── Minimap ───────────────────────────────────────────────────────────────────

// ── Invite sheet ──────────────────────────────────────────────────────────────

class _InviteSheet extends ConsumerStatefulWidget {
  final String eventId;
  final String eventTitle;
  const _InviteSheet({required this.eventId, required this.eventTitle});

  @override
  ConsumerState<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends ConsumerState<_InviteSheet> {
  final _searchCtrl = TextEditingController();
  List<UserSearchResult> _results = [];
  bool _searching = false;
  String? _sending; // userId being invited
  final Set<String> _done = {};
  Timer? _debounce;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearch(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _search(q));
  }

  Future<void> _search(String q) async {
    if (q.trim().length < 2) {
      setState(() {
        _results = [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    try {
      final results = await ref
          .read(invitationServiceProvider)
          .searchUsers(q.trim());
      if (mounted)
        setState(() {
          _results = results;
          _searching = false;
        });
    } catch (e) {
      debugPrint('EventDetail: échec recherche utilisateurs à inviter — $e');
      if (mounted) {
        setState(() => _searching = false);
        TpToast.error(context, 'Recherche indisponible.');
      }
    }
  }

  void _invite(UserSearchResult user) {
    if (_done.contains(user.id)) return;
    setState(() => _done.add(user.id));
    unawaited(_sendInviteAsync(user));
  }

  Future<void> _sendInviteAsync(UserSearchResult user) async {
    try {
      await ref
          .read(invitationServiceProvider)
          .sendInvitation(receiverId: user.id, eventId: widget.eventId);
    } catch (e) {
      if (!mounted) return;
      setState(() => _done.remove(user.id));
      // Affiche le motif (ex. « passe au plan Pro », opt-out, blocage…).
      final msg = e is ApiException ? e.message : 'Invitation impossible.';
      TpToast.error(context, msg);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.tpCard,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Radii.cardLg),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        Sp.md,
        12,
        Sp.md,
        Sp.md + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: context.tpHair,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Inviter un ami',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: context.tpInk,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.eventTitle,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.tpInkSub,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 16),

            // Search field
            Container(
              decoration: BoxDecoration(
                color: context.tpBg,
                borderRadius: BorderRadius.circular(Radii.button),
                border: Border.all(color: context.tpHair),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                children: [
                  Icon(
                    PhosphorIcons.magnifyingGlass(),
                    color: context.tpInkMute,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      autofocus: true,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: context.tpInk,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Recherche par nom…',
                        hintStyle: TextStyle(
                          fontSize: 14,
                          color: context.tpInkMute,
                          fontWeight: FontWeight.w500,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 10,
                        ),
                      ),
                      onChanged: _onSearch,
                    ),
                  ),
                  if (_searching)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: kPrimary,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Results
            if (_results.isEmpty && !_searching && _searchCtrl.text.length >= 2)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Aucun utilisateur trouvé',
                  style: TextStyle(
                    fontSize: 14,
                    color: context.tpInkSub,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.35,
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _results.length,
                  itemBuilder: (_, i) {
                    final user = _results[i];
                    final invited = _done.contains(user.id);
                    final sending = _sending == user.id;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          TpAvatar(
                            name: user.displayName,
                            imageUrl: user.avatarUrl,
                            size: 44,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user.displayName,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                    color: context.tpInk,
                                  ),
                                ),
                                if (user.isPromoter)
                                  Text(
                                    'Promoteur',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: kPrimary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Semantics(
                            button: true,
                            label: invited
                                ? 'Déjà invité'
                                : 'Inviter ${user.displayName}',
                            child: GestureDetector(
                              onTap: invited || sending
                                  ? null
                                  : () => _invite(user),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  gradient: invited ? null : trackpartyGradient,
                                  color: invited ? context.tpHair : null,
                                  borderRadius: BorderRadius.circular(
                                    Radii.tag,
                                  ),
                                ),
                                child: sending
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(
                                        invited ? '✓ Invité' : 'Inviter',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: invited
                                              ? context.tpInkMute
                                              : Colors.white,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

// ── Minimap ───────────────────────────────────────────────────────────────────

class _MinimapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = const Color(0xFFE8E4DC),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.30, h * 0.40),
        width: w * 0.7,
        height: h * 1.0,
      ),
      Paint()
        ..shader =
            RadialGradient(
              colors: [const Color(0xFFC9D9C2), Colors.transparent],
            ).createShader(
              Rect.fromCenter(
                center: Offset(w * 0.30, h * 0.40),
                width: w * 0.7,
                height: h * 1.0,
              ),
            ),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.70, h * 0.60),
        width: w * 0.7,
        height: h * 0.9,
      ),
      Paint()
        ..shader =
            RadialGradient(
              colors: [const Color(0xFFA8D5E5), Colors.transparent],
            ).createShader(
              Rect.fromCenter(
                center: Offset(w * 0.70, h * 0.60),
                width: w * 0.7,
                height: h * 0.9,
              ),
            ),
    );
    final roadPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final sx = w / 380, sy = h / 140;
    canvas.drawPath(
      Path()
        ..moveTo(-20 * sx, 60 * sy)
        ..quadraticBezierTo(150 * sx, 80 * sy, 380 * sx, 100 * sy),
      roadPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(120 * sx, -20 * sy)
        ..quadraticBezierTo(140 * sx, 80 * sy, 130 * sx, 160 * sy),
      roadPaint,
    );
  }

  @override
  bool shouldRepaint(_) => false;
}

/// Marqueur « ma position » sur la mini-carte (point bleu façon GPS + label).
class _MinimapMeMarker extends StatelessWidget {
  const _MinimapMeMarker();

  static const _blue = Color(0xFF3B82F6);

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: const Text(
            'Moi',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w900,
              color: _blue,
            ),
          ),
        ),
        const SizedBox(height: 3),
        // Halo + point
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _blue.withValues(alpha: 0.22),
          ),
          alignment: Alignment.center,
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _blue,
              border: Border.all(color: Colors.white, width: 2.5),
            ),
          ),
        ),
      ],
    );
  }
}

class _MinimapPin extends StatelessWidget {
  final String emoji;
  const _MinimapPin({required this.emoji});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: trackpartyGradient,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 8,
            offset: Offset(0, 4),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(emoji, style: const TextStyle(fontSize: 18)),
    );
  }
}

class _PrivateEventGate extends ConsumerStatefulWidget {
  final String eventId;
  const _PrivateEventGate({required this.eventId});

  @override
  ConsumerState<_PrivateEventGate> createState() => _PrivateEventGateState();
}

class _PrivateEventGateState extends ConsumerState<_PrivateEventGate> {
  bool _sending = false;
  bool _sent = false;

  Future<void> _request() async {
    final guests = await showGuestCountSheet(
      context,
      title: 'Tu viens accompagné(e) ?',
      subtitle: "Indique combien de personnes t'accompagnent "
          "(conjoint, enfants…). L'organisateur valide ta demande.",
      max: 10,
      confirmLabel: 'Envoyer la demande',
    );
    if (guests == null || !mounted) return;
    setState(() => _sending = true);
    try {
      await ref.read(eventServiceProvider).requestPrivateJoin(widget.eventId, guests: guests);
      if (!mounted) return;
      setState(() => _sent = true);
      TpToast.success(context, 'Demande envoyée à l\'organisateur.');
    } catch (e) {
      if (!mounted) return;
      TpToast.error(
        context,
        e is ApiException ? e.message : 'Impossible d\'envoyer la demande.',
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final disabled = _sent || _sending;
    return Scaffold(
      backgroundColor: context.tpBg,
      appBar: _backOnlyAppBar(context),
      body: Padding(
        padding: const EdgeInsets.all(Sp.md),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(PhosphorIcons.lock(), size: 48, color: context.tpInkSub),
              const SizedBox(height: 12),
              Text(
                'Événement privé',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: context.tpInk,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Envoie une demande à l\'organisateur pour accéder à cet événement.',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.tpInkSub),
              ),
              const SizedBox(height: 20),
              TpButton(
                label: _sent ? 'Demande envoyée' : 'Envoyer une demande',
                icon: PhosphorIcons.paperPlaneTilt(),
                fullWidth: true,
                state: disabled ? TpButtonState.disabled : TpButtonState.idle,
                onPressed: disabled ? null : _request,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MyProposalStatusBanner extends StatelessWidget {
  final InKindProposalModel proposal;

  const _MyProposalStatusBanner({required this.proposal});

  @override
  Widget build(BuildContext context) {
    final (
      Color color,
      String title,
      String subtitle,
    ) = switch (proposal.status) {
      'accepted' => (
        kSuccess,
        'Proposition acceptée · Billet généré',
        proposal.ticketCategoryName != null
            ? 'Catégorie : ${proposal.ticketCategoryName}'
            : 'Consulte « Mes billets » pour ton QR code.',
      ),
      'rejected' => (
        kError,
        'Proposition refusée',
        (proposal.rejectionReason != null &&
                proposal.rejectionReason!.isNotEmpty)
            ? 'Motif : ${proposal.rejectionReason}'
            : 'Tu peux envoyer une nouvelle proposition ou prendre un billet.',
      ),
      'cancelled' => (
        context.tpInkMute,
        'Proposition annulée',
        'Tu peux proposer un autre apport depuis « Je participe ».',
      ),
      _ => (
        kWarning,
        'Proposition en attente de validation',
        'L\'organisateur examine ton offre.',
      ),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.tpCard,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(proposal.emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  proposal.title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: context.tpInk,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: context.tpInkSub,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Onglets collants : Tickets · Détails · Gestion ───────────────────────────

class _DetailTabsDelegate extends SliverPersistentHeaderDelegate {
  final int selected;
  final bool showManage;
  final Color bg;
  final ValueChanged<int> onSelect;

  const _DetailTabsDelegate({
    required this.selected,
    required this.showManage,
    required this.bg,
    required this.onSelect,
  });

  static const _h = 52.0;

  @override
  double get minExtent => _h;
  @override
  double get maxExtent => _h;

  @override
  bool shouldRebuild(covariant _DetailTabsDelegate old) =>
      old.selected != selected || old.showManage != showManage || old.bg != bg;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final tabs = <(IconData, String)>[
      (PhosphorIcons.ticket(), 'Tickets'),
      (PhosphorIcons.info(), 'Détails'),
      if (showManage) (PhosphorIcons.gearSix(), 'Gestion'),
    ];
    return Container(
      height: _h,
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: context.tpHair)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == selected,
                label: tabs[i].$2,
                child: InkWell(
                  onTap: () => onSelect(i),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: i == selected ? kPrimary : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          tabs[i].$1,
                          size: 18,
                          color: i == selected ? kPrimary : context.tpInkSub,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          tabs[i].$2,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: i == selected
                                ? FontWeight.w900
                                : FontWeight.w700,
                            color: i == selected ? kPrimary : context.tpInkSub,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Tuile d'action de l'onglet Gestion ───────────────────────────────────────

class _ManageTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlight;
  final bool danger;

  const _ManageTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlight = false,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final accent = danger ? kError : kPrimary;
    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.sm),
      child: Semantics(
        button: true,
        label: title,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: highlight ? kPrimary : context.tpCard,
              borderRadius: BorderRadius.circular(Radii.lg),
              border: Border.all(color: highlight ? kPrimary : context.tpHair),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: highlight
                        ? Colors.white.withValues(alpha: 0.2)
                        : accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(Radii.md),
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: highlight ? Colors.white : accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: highlight
                              ? Colors.white
                              : (danger ? kError : context.tpInk),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: highlight
                              ? Colors.white.withValues(alpha: 0.85)
                              : context.tpInkSub,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  PhosphorIcons.caretRight(),
                  size: 16,
                  color: highlight ? Colors.white : context.tpInkMute,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
