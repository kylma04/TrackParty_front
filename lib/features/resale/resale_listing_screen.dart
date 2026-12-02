import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../core/models/resale_model.dart';
import '../../core/providers/ticket_provider.dart';
import '../../core/services/resale_service.dart';
import '../../core/utils/format.dart';
import '../../theme/colors.dart';
import '../../theme/shadows.dart';
import '../../theme/spacing.dart';
import '../../theme/theme_ext.dart';
import '../../widgets/tp_button.dart';
import '../../widgets/tp_confirm_sheet.dart';
import '../../widgets/tp_screen_header.dart';
import '../../widgets/tp_toast.dart';
import 'resale_widgets.dart';

/// Détail d'une annonce de revente.
/// - Acheteur : contacter le vendeur (DM in-app) / signaler.
/// - Vendeur  : voir les intéressés, discuter, valider la vente, retirer l'annonce.
class ResaleListingScreen extends ConsumerWidget {
  final String listingId;
  const ResaleListingScreen({super.key, required this.listingId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(resaleListingProvider(listingId));
    return Scaffold(
      backgroundColor: context.tpBg,
      body: SafeArea(
        child: Column(children: [
          TpScreenHeader(
            title: 'Billet en revente',
            trailing: async.valueOrNull != null && !async.value!.isMine
                ? IconButton(
                    tooltip: 'Signaler',
                    icon: Icon(PhosphorIcons.flag(), color: context.tpInkSub),
                    onPressed: () => ResaleReportSheet.show(context, listingId),
                  )
                : null,
          ),
          Expanded(
            child: async.when(
              loading: () => const Center(child: CircularProgressIndicator(color: kPrimary)),
              error: (_, _) => Center(
                child: Text('Annonce introuvable ou plus disponible.',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.tpInkSub)),
              ),
              data: (l) => _Body(listing: l),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Body extends ConsumerStatefulWidget {
  final ResaleListingModel listing;
  const _Body({required this.listing});

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  bool _busy = false;
  String? _sellingTo;

  ResaleListingModel get l => widget.listing;

  void _refresh() {
    ref.invalidate(resaleListingProvider(l.id));
    ref.invalidate(resaleInterestsProvider(l.id));
    ref.invalidate(myResaleListingsProvider);
    ref.invalidate(myTicketsProvider);
  }

  Future<void> _contact() async {
    if (l.myChatRoomId != null) {
      context.push('/chat/${l.myChatRoomId}');
      return;
    }
    setState(() => _busy = true);
    try {
      final roomId = await ref.read(resaleServiceProvider).contactSeller(l.id);
      if (!mounted) return;
      setState(() => _busy = false);
      _refresh();
      context.push('/chat/$roomId');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      TpToast.error(context, resaleErrorMessage(e, 'Contact impossible.'));
    }
  }

  Future<void> _sell(ResaleInterestModel interest) async {
    final ok = await TpConfirmSheet.show(
      context,
      title: 'Vendre à ${interest.buyer.displayName} ?',
      body: l.event.isPrivate
          ? "Événement privé : l'organisateur doit valider la vente. Une fois validée, "
              "le billet devient le sien avec un nouveau QR code et tu perds l'accès."
          : "Assure-toi d'avoir bien reçu le paiement. Le billet devient le sien avec un "
              "nouveau QR code : ton ancien QR ne fonctionnera plus. Action définitive.",
      confirmLabel: 'Valider la vente',
      confirmColor: kPrimary,
      icon: PhosphorIcons.handshake(),
    );
    if (!ok) return;
    setState(() => _sellingTo = interest.buyer.id);
    try {
      final updated = await ref.read(resaleServiceProvider).sell(l.id, interest.buyer.id);
      if (!mounted) return;
      setState(() => _sellingTo = null);
      _refresh();
      TpToast.success(
        context,
        updated.isPendingApproval
            ? 'Vente envoyée à l\'organisateur pour validation.'
            : 'Billet transféré à ${interest.buyer.displayName} !',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _sellingTo = null);
      TpToast.error(context, resaleErrorMessage(e, 'Vente impossible.'));
    }
  }

  Future<void> _withdraw() async {
    final ok = await TpConfirmSheet.show(
      context,
      title: 'Retirer l\'annonce ?',
      body: 'Ton billet ne sera plus visible sur la marketplace. Tu le gardes.',
      confirmLabel: 'Retirer',
      icon: PhosphorIcons.trash(),
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await ref.read(resaleServiceProvider).withdrawListing(l.id);
      if (!mounted) return;
      _refresh();
      context.pop();
      TpToast.success(context, 'Annonce retirée.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      TpToast.error(context, resaleErrorMessage(e, 'Retrait impossible.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final date = DateFormat("EEEE d MMMM · HH'h'mm", 'fr_FR').format(l.event.startAt.toLocal());
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(Sp.md, 4, Sp.md, 16), children: [
          // Carte event + prix
          Container(
            decoration: BoxDecoration(
              color: context.tpCard,
              borderRadius: BorderRadius.circular(Radii.card),
              boxShadow: Shadows.card,
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (l.event.cover != null)
                AspectRatio(
                  aspectRatio: 16 / 8,
                  child: CachedNetworkImage(imageUrl: l.event.cover!, fit: BoxFit.cover),
                ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => context.push('/event/${l.event.id}'),
                        child: Text(l.event.title,
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: context.tpInk)),
                      ),
                    ),
                    if (l.isMine) ResaleStatusChip(listing: l),
                  ]),
                  const SizedBox(height: 4),
                  Text([date, if (l.event.city.isNotEmpty) l.event.city].join(' · '),
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.tpInkSub)),
                  if (l.categoryName != null) ...[
                    const SizedBox(height: 8),
                    Text('Catégorie : ${l.categoryName}',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: context.tpInk)),
                  ],
                  const SizedBox(height: 12),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(formatFcfa(l.askingPrice),
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: kPrimary)),
                    const SizedBox(width: 10),
                    if (l.originalPrice > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('Prix d\'origine ${formatFcfa(l.originalPrice)}',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.tpInkMute)),
                      ),
                  ]),
                  if (l.note.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text('« ${l.note} »',
                        style: TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: context.tpInkSub)),
                  ],
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          if (!l.isMine) ...[
            Text('Vendeur', style: _sectionStyle(context)),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: () => context.push('/promoter/${l.seller.id}'),
              child: ResaleUserRow(user: l.seller),
            ),
            const SizedBox(height: 14),
          ],
          if (l.event.isPrivate) ...[
            _InfoNote(
              icon: PhosphorIcons.lock(),
              text: "Événement privé : la vente doit être validée par l'organisateur avant le transfert du billet.",
            ),
            const SizedBox(height: 10),
          ],
          const ResaleDisclaimer(),
          if (l.isMine) ...[
            const SizedBox(height: 18),
            if (l.buyer != null && !l.isActive) ...[
              Text(l.isSold ? 'Vendu à' : 'En attente de validation pour', style: _sectionStyle(context)),
              const SizedBox(height: 8),
              ResaleUserRow(user: l.buyer!),
              const SizedBox(height: 14),
            ],
            if (l.isActive) _interests(context),
          ],
        ]),
      ),
      // Actions principales (zone du pouce)
      Padding(
        padding: EdgeInsets.fromLTRB(Sp.md, 8, Sp.md, MediaQuery.of(context).padding.bottom + 12),
        child: l.isMine
            ? (l.isActive || l.isPendingApproval
                ? TpButton(
                    label: 'Retirer l\'annonce',
                    variant: TpButtonVariant.outline,
                    icon: PhosphorIcons.trash(),
                    fullWidth: true,
                    state: _busy ? TpButtonState.loading : TpButtonState.idle,
                    onPressed: _withdraw,
                  )
                : const SizedBox.shrink())
            : (l.isActive
                ? TpButton(
                    label: l.myChatRoomId != null ? 'Reprendre la discussion' : 'Contacter le vendeur',
                    icon: PhosphorIcons.chatCircleDots(),
                    fullWidth: true,
                    state: _busy ? TpButtonState.loading : TpButtonState.idle,
                    onPressed: _contact,
                  )
                : const SizedBox.shrink()),
      ),
    ]);
  }

  Widget _interests(BuildContext context) {
    final async = ref.watch(resaleInterestsProvider(l.id));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Acheteurs intéressés', style: _sectionStyle(context)),
      const SizedBox(height: 4),
      Text('Discute avec eux, puis valide la vente une fois le paiement reçu.',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.tpInkSub)),
      const SizedBox(height: 10),
      async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator(color: kPrimary)),
        ),
        error: (_, _) => Text('Impossible de charger les intéressés.',
            style: TextStyle(color: context.tpInkSub)),
        data: (list) => list.isEmpty
            ? Text('Personne pour le moment.',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.tpInkMute))
            : Column(children: [
                for (final i in list)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.tpCard,
                      borderRadius: BorderRadius.circular(Radii.lg),
                    ),
                    child: ResaleUserRow(
                      user: i.buyer,
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (i.chatRoomId != null)
                          IconButton(
                            tooltip: 'Discuter',
                            icon: Icon(PhosphorIcons.chatCircleDots(), color: kViolet),
                            onPressed: () => context.push('/chat/${i.chatRoomId}'),
                          ),
                        _sellingTo == i.buyer.id
                            ? const SizedBox(
                                width: 20, height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: kPrimary))
                            : TpButton(
                                label: 'Vendre',
                                size: TpButtonSize.sm,
                                onPressed: _sellingTo == null ? () => _sell(i) : null,
                              ),
                      ]),
                    ),
                  ),
              ]),
      ),
    ]);
  }

  TextStyle _sectionStyle(BuildContext context) =>
      TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: context.tpInk, letterSpacing: 0.2);
}

class _InfoNote extends StatelessWidget {
  final IconData icon;
  final String text;
  const _InfoNote({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kViolet.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Row(children: [
        Icon(icon, color: kViolet, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text,
              style: TextStyle(fontSize: 12, height: 1.4, fontWeight: FontWeight.w600, color: context.tpInkSub)),
        ),
      ]),
    );
  }
}
