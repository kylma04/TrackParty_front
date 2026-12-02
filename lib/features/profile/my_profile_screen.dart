import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import '../../core/models/user_model.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/providers/co_organizer_provider.dart';
import '../../core/providers/event_provider.dart';
import '../../core/services/billing_service.dart';
import '../../core/services/support_service.dart';
import '../../theme/colors.dart';
import '../../theme/gradients.dart';
import '../../theme/spacing.dart';
import '../../theme/theme_ext.dart';
import '../../widgets/tp_avatar.dart';
import '../../widgets/tp_confirm_sheet.dart';
import '../../widgets/tp_pro_badge.dart';

class MyProfileScreen extends ConsumerStatefulWidget {
  const MyProfileScreen({super.key});

  @override
  ConsumerState<MyProfileScreen> createState() => _MyProfileScreenState();
}

class _MyProfileScreenState extends ConsumerState<MyProfileScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Statut de vérification à jour dès l'affichage du profil.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(authNotifierProvider.notifier).refreshUser();
      ref.invalidate(supportUnreadProvider);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Au retour au premier plan, on resynchronise l'utilisateur (statut vérif, etc.).
    if (state == AppLifecycleState.resumed) {
      ref.read(authNotifierProvider.notifier).refreshUser();
      ref.invalidate(supportUnreadProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider).valueOrNull;
    final user = authState is AuthAuthenticated ? authState.user : null;

    return Scaffold(
      backgroundColor: context.tpBg,
      body: RefreshIndicator(
        onRefresh: () => ref.read(authNotifierProvider.notifier).refreshUser(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            children: [
              _buildHeader(context, user),
              _buildMiniStats(context, user),
              _buildMyEvents(context),
              _buildMyTickets(context),
              _buildPlans(context),
              _buildSavedEvents(context),
              _buildCoOrgaInvitations(context),
              _buildDocuments(context, user),
              _buildSupport(context),
              _buildLogout(context),
              const SizedBox(height: 12),
              Text(
                'TrackParty · v1.0.0',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: context.tpInkMute,
                ),
              ),
              const SizedBox(height: 100),
            ],
          ),
        ),
      ),
    );
  }

  // ── Header ──────────────────────────────────────────────────────────────────
  Widget _buildHeader(BuildContext context, UserModel? user) {
    final name = user?.displayName ?? '—';
    final avatarUrl = user?.avatarUrl;
    final location = [
      user?.quartier,
      user?.city,
    ].where((s) => s != null && s.isNotEmpty).join(', ');
    final memberYear = user?.createdAt.year.toString() ?? '—';
    final isPro = ref.watch(entitlementsProvider).valueOrNull?.isPro ?? false;

    return SizedBox(
      height: 220,
      child: Stack(
        children: [
          Container(
            height: 220,
            decoration: const BoxDecoration(
              gradient: trackpartyGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
            ),
            child: Stack(
              children: [
                Positioned(
                  top: -60,
                  right: -40,
                  child: Container(
                    width: 180,
                    height: 180,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.18),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: -40,
                  left: -40,
                  child: Container(
                    width: 200,
                    height: 200,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          kAccent.withValues(alpha: 0.32),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Sp.md),
              child: Row(
                children: [
                  const Text(
                    'Mon profil',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const Spacer(),
                  Semantics(
                    button: true,
                    label: 'Paramètres',
                    child: _ProfileGlassBtn(
                      icon: PhosphorIcons.gear(),
                      onTap: () => context.push('/settings'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    button: true,
                    label: 'Modifier le profil',
                    child: _ProfileGlassBtn(
                      icon: PhosphorIcons.pencilSimple(),
                      onTap: () => context.push('/me/edit'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 90,
            left: Sp.md,
            right: Sp.md,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.3),
                  ),
                  child: Stack(
                    children: [
                      TpAvatar(
                        name: name,
                        imageUrl: avatarUrl,
                        size: 70,
                        ringColor: Colors.white,
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: kAccent,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                          ),
                          child: Icon(
                            PhosphorIcons.camera(),
                            color: Colors.white,
                            size: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        location.isNotEmpty
                            ? location
                            : 'Abidjan, Côte d\'Ivoire',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(Radii.pill),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(PhosphorIcons.ticket(PhosphorIconsStyle.fill),
                                    size: 12, color: Colors.white),
                                const SizedBox(width: 5),
                                Text(
                                  'Membre depuis $memberYear',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (isPro) const TpProBadge(),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Mini stats ──────────────────────────────────────────────────────────────
  Widget _buildMiniStats(BuildContext context, UserModel? user) {
    final profile = user?.promoterProfile;
    final events = profile?.totalEvents.toString() ?? '0';
    final rating = profile?.avgRating.toStringAsFixed(1) ?? '—';

    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 14, Sp.md, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: context.tpCard,
          borderRadius: BorderRadius.circular(Radii.lg),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D1B1A2E),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _StatPill(icon: PhosphorIcons.ticket(PhosphorIconsStyle.fill), n: '0', l: 'Participations'),
            _Divider(),
            _StatPill(icon: PhosphorIcons.usersThree(PhosphorIconsStyle.fill), n: events, l: 'Organisés'),
            _Divider(),
            _StatPill(icon: PhosphorIcons.star(PhosphorIconsStyle.fill), n: rating, l: 'Note'),
          ],
        ),
      ),
    );
  }

  // ── My events ───────────────────────────────────────────────────────────────
  Widget _buildMyEvents(BuildContext context) {
    final statsAsync = ref.watch(myEventStatsProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 18, Sp.md, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'MES EVENTS',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: context.tpInkSub,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 10),
          statsAsync.when(
            loading: () => Row(
              children: [
                Expanded(
                  child: _ActionTile(
                    icon: PhosphorIcons.calendarBlank(PhosphorIconsStyle.fill),
                    label: 'À venir',
                    count: '…',
                    color: kPrimary,
                    active: true,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionTile(
                    icon: PhosphorIcons.checkCircle(PhosphorIconsStyle.fill),
                    label: 'Confirmés',
                    count: '…',
                    color: kSecondary,
                    active: false,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionTile(
                    icon: PhosphorIcons.clockCounterClockwise(PhosphorIconsStyle.fill),
                    label: 'Historique',
                    count: '…',
                    color: kAccent,
                    active: false,
                  ),
                ),
              ],
            ),
            error: (_, _) => Row(
              children: [
                Expanded(
                  child: _ActionTile(
                    icon: PhosphorIcons.calendarBlank(PhosphorIconsStyle.fill),
                    label: 'À venir',
                    count: '—',
                    color: kPrimary,
                    active: true,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionTile(
                    icon: PhosphorIcons.checkCircle(PhosphorIconsStyle.fill),
                    label: 'Confirmés',
                    count: '—',
                    color: kSecondary,
                    active: false,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionTile(
                    icon: PhosphorIcons.clockCounterClockwise(PhosphorIconsStyle.fill),
                    label: 'Historique',
                    count: '—',
                    color: kAccent,
                    active: false,
                  ),
                ),
              ],
            ),
            data: (stats) => Row(
              children: [
                Expanded(
                  child: _ActionTile(
                    icon: PhosphorIcons.calendarBlank(PhosphorIconsStyle.fill),
                    label: 'À venir',
                    count: '${stats['organized_upcoming'] ?? 0}',
                    color: kPrimary,
                    active: true,
                    onTap: () => context.push('/my-events?tab=organizing'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionTile(
                    icon: PhosphorIcons.checkCircle(PhosphorIconsStyle.fill),
                    label: 'Confirmés',
                    count: '${stats['confirmed_participations'] ?? 0}',
                    color: kSecondary,
                    active: false,
                    onTap: () => context.push('/my-events?tab=participating'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ActionTile(
                    icon: PhosphorIcons.clockCounterClockwise(PhosphorIconsStyle.fill),
                    label: 'Historique',
                    count: '${stats['past_events'] ?? 0}',
                    color: kAccent,
                    active: false,
                    onTap: () => context.push('/my-events?tab=participated'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Mes billets ─────────────────────────────────────────────────────────────
  Widget _buildMyTickets(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 18, Sp.md, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'MES BILLETS',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: context.tpInkSub,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 10),
          Semantics(
            button: true,
            label: 'Mes billets',
            child: GestureDetector(
              onTap: () => context.push('/my-tickets'),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: context.tpCard,
                  borderRadius: BorderRadius.circular(Radii.lg),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D1B1A2E),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: trackpartyGradient,
                        borderRadius: BorderRadius.circular(Radii.md),
                      ),
                      child: Icon(
                        PhosphorIcons.ticket(PhosphorIconsStyle.fill),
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
                            'Mes billets',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: context.tpInk,
                            ),
                          ),
                          Text(
                            'Accède à tes QR codes d\'entrée',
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
                      size: 16,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Marketplace de revente (billets proposés par d'autres participants).
          Semantics(
            button: true,
            label: 'Marketplace de revente',
            child: GestureDetector(
              onTap: () => context.push('/resale'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: context.tpCard,
                  borderRadius: BorderRadius.circular(Radii.lg),
                  boxShadow: const [
                    BoxShadow(color: Color(0x0D1B1A2E), blurRadius: 8, offset: Offset(0, 2)),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: kPrimary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(Radii.md),
                      ),
                      child: Icon(PhosphorIcons.storefront(PhosphorIconsStyle.fill),
                          color: kPrimary, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Marketplace de revente',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: context.tpInk)),
                          Text('Achète ou revends un billet entre participants',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.tpInkSub)),
                        ],
                      ),
                    ),
                    Icon(PhosphorIcons.caretRight(), color: context.tpInkMute, size: 16),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Offres & tarifs ─────────────────────────────────────────────────────────
  Widget _buildPlans(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 18, Sp.md, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PROMOTEUR',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: context.tpInkSub,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 10),
          Semantics(
            button: true,
            label: 'Offres et tarifs',
            child: GestureDetector(
              onTap: () => context.push('/plans'),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: context.tpCard,
                  borderRadius: BorderRadius.circular(Radii.lg),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D1B1A2E),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: kWarning,
                        borderRadius: BorderRadius.circular(Radii.md),
                      ),
                      child: Icon(
                        PhosphorIcons.crown(PhosphorIconsStyle.fill),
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
                            'Offres & tarifs',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: context.tpInk,
                            ),
                          ),
                          Text(
                            'Plan gratuit, plan Pro & avantages',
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
                      size: 16,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Favoris ─────────────────────────────────────────────────────────────────
  Widget _buildSavedEvents(BuildContext context) {
    final savedAsync = ref.watch(savedEventsProvider);
    final count = savedAsync.valueOrNull?.length ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 18, Sp.md, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'MES ENVIES',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: context.tpInkSub,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 10),
          Semantics(
            button: true,
            label: 'Événements sauvegardés',
            child: GestureDetector(
              onTap: () => context.push('/saved-events'),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: context.tpCard,
                  borderRadius: BorderRadius.circular(Radii.lg),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D1B1A2E),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: kTertiary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(Radii.md),
                      ),
                      child: Icon(
                        PhosphorIcons.heart(PhosphorIconsStyle.fill),
                        color: kTertiary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Événements sauvegardés',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: context.tpInk,
                            ),
                          ),
                          Text(
                            count > 0
                                ? '$count événement${count > 1 ? 's' : ''} sauvegardé${count > 1 ? 's' : ''}'
                                : 'Découvre et sauvegarde des events',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: context.tpInkSub,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (count > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: kTertiary,
                          borderRadius: BorderRadius.circular(Radii.pill),
                        ),
                        child: Text(
                          '$count',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      )
                    else
                      Icon(
                        PhosphorIcons.caretRight(),
                        color: context.tpInkMute,
                        size: 16,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Co-organisateur invitations ──────────────────────────────────────────────
  Widget _buildCoOrgaInvitations(BuildContext context) {
    final invitationsAsync = ref.watch(coOrganizerInvitationsProvider);
    final count = invitationsAsync.valueOrNull?.length ?? 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 18, Sp.md, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'COLLABORATION',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: context.tpInkSub,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 10),
          Semantics(
            button: true,
            label: 'Invitations co-organisateur',
            child: GestureDetector(
              onTap: () => context.push('/co-organizer-invitations'),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: context.tpCard,
                  borderRadius: BorderRadius.circular(Radii.lg),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D1B1A2E),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: kViolet.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(Radii.md),
                      ),
                      child: Icon(
                        PhosphorIcons.usersThree(),
                        color: kViolet,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Invitations co-organisateur',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: context.tpInk,
                            ),
                          ),
                          Text(
                            count > 0
                                ? '$count invitation${count > 1 ? 's' : ''} en attente'
                                : 'Gérer tes co-organisations',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: context.tpInkSub,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (count > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: kViolet,
                          borderRadius: BorderRadius.circular(Radii.pill),
                        ),
                        child: Text(
                          '$count',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      )
                    else
                      Icon(
                        PhosphorIcons.caretRight(),
                        color: context.tpInkMute,
                        size: 16,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Document ──────────────────────────────────────────────────────────────────

  Widget _buildDocuments(BuildContext context, UserModel? user) {
    final (
      String label,
      Color color,
      IconData icon,
      String subtitle,
    ) = switch (user?.identityVerificationStatus) {
      'pending' => (
        'En attente',
        kWarning,
        PhosphorIcons.clockCountdown(),
        'Vérification en cours d\'examen',
      ),
      'approved' => (
        'Vérifié',
        kSuccess,
        PhosphorIcons.sealCheck(PhosphorIconsStyle.fill),
        'Ton identité est confirmée',
      ),
      'rejected' => (
        'Refusé',
        kError,
        PhosphorIcons.xCircle(PhosphorIconsStyle.fill),
        'Action requise — reprends tes photos',
      ),
      'manual_review' => (
        'En revue',
        kInfo,
        PhosphorIcons.eye(PhosphorIconsStyle.fill),
        'Examen manuel en cours',
      ),
      _ => (
        'À vérifier',
        kPrimary,
        PhosphorIcons.identificationCard(PhosphorIconsStyle.fill),
        'Confirme ton identité',
      ),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 18, Sp.md, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'IDENTITÉ',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: context.tpInkSub,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 10),
          Semantics(
            button: true,
            label: 'Vérification d\'identité',
            child: GestureDetector(
              onTap: () => context.push('/identity-verification'),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: context.tpCard,
                  borderRadius: BorderRadius.circular(Radii.lg),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D1B1A2E),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(Radii.md),
                      ),
                      child: Icon(icon, color: color, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Vérification d\'identité',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: context.tpInk,
                            ),
                          ),
                          Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: context.tpInkSub,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(Radii.pill),
                      ),
                      child: Text(
                        label.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: color,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      PhosphorIcons.caretRight(),
                      color: context.tpInkMute,
                      size: 16,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Aide & support ────────────────────────────────────────────────────────────
  Widget _buildSupport(BuildContext context) {
    final unread = ref.watch(supportUnreadProvider).valueOrNull ?? 0;
    final hasUnread = unread > 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 18, Sp.md, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'AIDE',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: context.tpInkSub,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 10),
          Semantics(
            button: true,
            label: 'Aide et support',
            child: GestureDetector(
              // S'il y a des réponses en attente, on va droit aux demandes.
              onTap: () => context.push(hasUnread ? '/support' : '/help'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: context.tpCard,
                  borderRadius: BorderRadius.circular(Radii.lg),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D1B1A2E),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: kTertiary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(Radii.md),
                          ),
                          child: Icon(
                            PhosphorIcons.lifebuoy(),
                            color: kTertiary,
                            size: 20,
                          ),
                        ),
                        if (hasUnread)
                          Positioned(
                            right: -5,
                            top: -5,
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                  horizontal: unread > 9 ? 4 : 0),
                              constraints: const BoxConstraints(minWidth: 18),
                              height: 18,
                              decoration: BoxDecoration(
                                color: kError,
                                borderRadius: BorderRadius.circular(9),
                                border:
                                    Border.all(color: context.tpCard, width: 2),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                unread > 9 ? '9+' : '$unread',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  height: 1,
                                ),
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
                          Text(
                            'Aide & support',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: context.tpInk,
                            ),
                          ),
                          Text(
                            hasUnread
                                ? '$unread réponse${unread > 1 ? 's' : ''} du support en attente'
                                : 'FAQ, contact, mes demandes',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: hasUnread ? kError : context.tpInkSub,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      PhosphorIcons.caretRight(),
                      color: context.tpInkMute,
                      size: 16,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Logout ──────────────────────────────────────────────────────────────────
  Widget _buildLogout(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.md, 14, Sp.md, 0),
      child: Semantics(
        button: true,
        label: 'Se déconnecter',
        child: GestureDetector(
          onTap: () => _confirmLogout(context),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: context.tpCard,
              borderRadius: BorderRadius.circular(Radii.button),
              border: Border.all(color: context.tpHair),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(PhosphorIcons.signOut(), color: kError, size: 18),
                SizedBox(width: 8),
                Text(
                  'Se déconnecter',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: kError,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await TpConfirmSheet.show(
      context,
      title: 'Se déconnecter ?',
      body: 'Tu devras te reconnecter pour accéder à ton compte.',
      confirmLabel: 'Déconnecter',
    );
    if (confirmed) await ref.read(authNotifierProvider.notifier).logout();
  }
}

// ── Widgets ───────────────────────────────────────────────────────────────────

class _ProfileGlassBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _ProfileGlassBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Icon(icon, color: Colors.white, size: 20),
    ),
  );
}

class _StatPill extends StatelessWidget {
  final IconData icon;
  final String n, l;
  const _StatPill({required this.icon, required this.n, required this.l});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: kPrimary),
          const SizedBox(width: 5),
          Text(
            n,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: context.tpInk,
              letterSpacing: -0.4,
            ),
          ),
        ],
      ),
      const SizedBox(height: 2),
      Text(
        l,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: context.tpInkSub,
        ),
      ),
    ],
  );
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: 32, color: context.tpHair);
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label, count;
  final Color color;
  final bool active;
  final VoidCallback? onTap;
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.count,
    required this.color,
    required this.active,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
    padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
    decoration: BoxDecoration(
      color: active ? color : context.tpCard,
      borderRadius: BorderRadius.circular(Radii.lg),
      boxShadow: active
          ? [
              BoxShadow(
                color: color.withValues(alpha: 0.32),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ]
          : const [
              BoxShadow(
                color: Color(0x0D0B1118),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: active ? Colors.white : color),
        const SizedBox(height: 4),
        Text(
          count,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: active ? Colors.white : context.tpInk,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: active
                ? Colors.white.withValues(alpha: 0.85)
                : context.tpInkSub,
          ),
        ),
      ],
    ),
    ),
  );
}
