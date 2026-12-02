import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../core/api/api_exception.dart';
import '../../core/models/resale_model.dart';
import '../../core/models/ticket_model.dart';
import '../../core/services/moderation_service.dart';
import '../../core/services/resale_service.dart';
import '../../core/utils/format.dart';
import '../../theme/colors.dart';
import '../../theme/shadows.dart';
import '../../theme/spacing.dart';
import '../../theme/theme_ext.dart';
import '../../widgets/tp_avatar.dart';
import '../../widgets/tp_button.dart';
import '../../widgets/tp_field.dart';
import '../../widgets/tp_toast.dart';

/// Message d'erreur lisible depuis une exception d'API.
String resaleErrorMessage(Object e, [String fallback = 'Une erreur est survenue.']) {
  if (e is ApiException) return e.message;
  return fallback;
}

/// Avertissement légal : TrackParty n'intervient pas dans la transaction.
class ResaleDisclaimer extends StatelessWidget {
  final bool compact;
  const ResaleDisclaimer({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kWarning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: kWarning.withValues(alpha: 0.35)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(PhosphorIcons.info(PhosphorIconsStyle.fill), color: kWarning, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            compact
                ? "Paiement entre vous, hors application. TrackParty n'intervient pas dans la transaction."
                : "TrackParty met seulement en relation l'acheteur et le vendeur. Le paiement se fait "
                    "entre vous, hors application : TrackParty n'intervient pas dans la transaction "
                    "et n'en est pas responsable. Le billet n'est transféré (avec un nouveau QR code) "
                    "que lorsque le vendeur valide la vente. En cas de fraude, signale l'annonce : "
                    "l'équipe demandera les preuves de la transaction.",
            style: TextStyle(fontSize: 12, height: 1.4, fontWeight: FontWeight.w600, color: context.tpInkSub),
          ),
        ),
      ]),
    );
  }
}

class ResaleStatusChip extends StatelessWidget {
  final ResaleListingModel listing;
  const ResaleStatusChip({super.key, required this.listing});

  @override
  Widget build(BuildContext context) {
    final color = switch (listing.status) {
      'active' => kSuccess,
      'pending_approval' => kWarning,
      'sold' => kViolet,
      _ => context.tpInkMute,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Text(listing.statusLabel,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
    );
  }
}

/// Carte d'annonce (liste marketplace / mes annonces).
class ResaleListingCard extends StatelessWidget {
  final ResaleListingModel listing;
  final VoidCallback onTap;
  const ResaleListingCard({super.key, required this.listing, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final date = DateFormat("EEE d MMM · HH'h'mm", 'fr_FR').format(listing.event.startAt.toLocal());
    final below = listing.askingPrice < listing.originalPrice;
    return Semantics(
      button: true,
      label: 'Billet ${listing.event.title}, ${formatFcfa(listing.askingPrice)}',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.tpCard,
            borderRadius: BorderRadius.circular(Radii.lg),
            boxShadow: Shadows.card,
          ),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(Radii.md),
              child: SizedBox(
                width: 64, height: 64,
                child: listing.event.cover != null
                    ? CachedNetworkImage(imageUrl: listing.event.cover!, fit: BoxFit.cover)
                    : Container(
                        color: context.tpCardAlt,
                        child: Icon(PhosphorIcons.ticket(), color: context.tpInkMute),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(listing.event.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: context.tpInk)),
                const SizedBox(height: 2),
                Text(
                  [date, if (listing.categoryName != null) listing.categoryName!].join(' · '),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.tpInkSub),
                ),
                const SizedBox(height: 6),
                Row(children: [
                  Text(formatFcfa(listing.askingPrice),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: kPrimary)),
                  const SizedBox(width: 8),
                  if (listing.originalPrice > 0 && listing.originalPrice != listing.askingPrice)
                    Flexible(
                      child: Text(
                        'Prix d\'origine ${formatFcfa(listing.originalPrice)}',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w600,
                          color: below ? kSuccess : context.tpInkMute,
                        ),
                      ),
                    ),
                ]),
              ]),
            ),
            if (listing.isMine) ...[
              const SizedBox(width: 8),
              ResaleStatusChip(listing: listing),
            ] else
              Icon(PhosphorIcons.caretRight(), color: context.tpInkMute, size: 16),
          ]),
        ),
      ),
    );
  }
}

/// Feuille « Revendre ce billet » : prix, message, acceptation de l'avertissement.
class SellTicketSheet extends ConsumerStatefulWidget {
  final TicketModel ticket;
  const SellTicketSheet({super.key, required this.ticket});

  static Future<ResaleListingModel?> show(BuildContext context, TicketModel ticket) {
    return showModalBottomSheet<ResaleListingModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SellTicketSheet(ticket: ticket),
    );
  }

  @override
  ConsumerState<SellTicketSheet> createState() => _SellTicketSheetState();
}

class _SellTicketSheetState extends ConsumerState<SellTicketSheet> {
  late final TextEditingController _price =
      TextEditingController(text: widget.ticket.originalPrice > 0 ? '${widget.ticket.originalPrice}' : '');
  final _note = TextEditingController();
  bool _accepted = false;
  bool _busy = false;

  @override
  void dispose() {
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  int? get _priceValue => int.tryParse(_price.text.replaceAll(RegExp(r'\s'), ''));

  Future<void> _submit() async {
    final price = _priceValue;
    if (price == null || price <= 0) {
      TpToast.warning(context, 'Indique un prix valide.');
      return;
    }
    setState(() => _busy = true);
    try {
      final listing = await ref.read(resaleServiceProvider).createListing(
            widget.ticket.id, askingPrice: price, note: _note.text.trim());
      if (!mounted) return;
      Navigator.pop(context, listing);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      TpToast.error(context, resaleErrorMessage(e, 'Mise en vente impossible.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.ticket;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: context.tpBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.cardLg)),
        ),
        padding: EdgeInsets.fromLTRB(Sp.md, 12, Sp.md, MediaQuery.of(context).padding.bottom + 16),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
              child: Container(
                width: 36, height: 4,
                decoration: BoxDecoration(color: context.tpHair, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Icon(PhosphorIcons.storefront(), color: kPrimary, size: 20),
              const SizedBox(width: 10),
              Text('Revendre ce billet',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: context.tpInk)),
            ]),
            const SizedBox(height: 6),
            Text(
              'Tu ne peux plus y aller ? Mets ton billet en vente : les intéressés te contactent '
              'dans l\'app. Tu gardes ton billet tant que tu n\'as pas validé la vente.'
              '${t.isPrivateEvent ? '\nÉvénement privé : la vente devra être validée par l\'organisateur.' : ''}',
              style: TextStyle(fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w600, color: context.tpInkSub),
            ),
            const SizedBox(height: 16),
            TpField(
              label: 'Prix demandé (FCFA)',
              hint: t.originalPrice > 0 ? 'Prix d\'origine : ${formatFcfa(t.originalPrice)}' : null,
              prefixIcon: PhosphorIcons.money(),
              keyboardType: TextInputType.number,
              controller: _price,
            ),
            const SizedBox(height: 10),
            TpField(
              label: 'Message (optionnel)',
              hint: 'Ex. Empêchement de dernière minute',
              prefixIcon: PhosphorIcons.chatText(),
              controller: _note,
              maxLength: 300,
            ),
            const SizedBox(height: 12),
            const ResaleDisclaimer(),
            const SizedBox(height: 8),
            InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _accepted = !_accepted);
              },
              borderRadius: BorderRadius.circular(Radii.md),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Checkbox(
                    value: _accepted,
                    activeColor: kPrimary,
                    onChanged: (v) => setState(() => _accepted = v ?? false),
                  ),
                  Expanded(
                    child: Text(
                      "J'ai compris que TrackParty n'intervient pas dans le paiement.",
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.tpInk),
                    ),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            TpButton(
              label: 'Mettre en vente',
              icon: PhosphorIcons.storefront(),
              fullWidth: true,
              state: _busy
                  ? TpButtonState.loading
                  : (_accepted ? TpButtonState.idle : TpButtonState.disabled),
              onPressed: _submit,
            ),
          ]),
        ),
      ),
    );
  }
}

/// Signalement d'une revente frauduleuse.
class ResaleReportSheet extends ConsumerStatefulWidget {
  final String listingId;
  const ResaleReportSheet({super.key, required this.listingId});

  static Future<void> show(BuildContext context, String listingId) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ResaleReportSheet(listingId: listingId),
    );
  }

  @override
  ConsumerState<ResaleReportSheet> createState() => _ResaleReportSheetState();
}

class _ResaleReportSheetState extends ConsumerState<ResaleReportSheet> {
  final _desc = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _desc.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_desc.text.trim().length < 10) {
      TpToast.warning(context, 'Décris ce qui s\'est passé (10 caractères min.).');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(moderationServiceProvider).report(
            targetType: 'resale',
            targetId: widget.listingId,
            reason: 'fraud',
            description: _desc.text.trim(),
          );
      if (!mounted) return;
      Navigator.pop(context);
      TpToast.success(context, 'Signalement envoyé. L\'équipe te contactera via le Support.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      TpToast.error(context, resaleErrorMessage(e, 'Envoi impossible.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: context.tpBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.cardLg)),
        ),
        padding: EdgeInsets.fromLTRB(Sp.md, 12, Sp.md, MediaQuery.of(context).padding.bottom + 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(
            child: Container(
              width: 36, height: 4,
              decoration: BoxDecoration(color: context.tpHair, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 16),
          Row(children: [
            Icon(PhosphorIcons.flag(PhosphorIconsStyle.fill), color: kError, size: 20),
            const SizedBox(width: 10),
            Text('Signaler une vente frauduleuse',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: context.tpInk)),
          ]),
          const SizedBox(height: 6),
          Text(
            'Explique ce qui s\'est passé (paiement sans billet, faux billet…). '
            'L\'équipe TrackParty te demandera les preuves de la transaction '
            '(référence mobile money, montant, date) via le Support.',
            style: TextStyle(fontSize: 12.5, height: 1.4, fontWeight: FontWeight.w600, color: context.tpInkSub),
          ),
          const SizedBox(height: 12),
          TpField(label: 'Description', controller: _desc, maxLines: 4, maxLength: 1000),
          const SizedBox(height: 12),
          TpButton(
            label: 'Envoyer le signalement',
            variant: TpButtonVariant.danger,
            fullWidth: true,
            state: _busy ? TpButtonState.loading : TpButtonState.idle,
            onPressed: _submit,
          ),
        ]),
      ),
    );
  }
}

/// Ligne utilisateur (avatar + nom) réutilisée dans les écrans de revente.
class ResaleUserRow extends StatelessWidget {
  final ResaleUser user;
  final String? subtitle;
  final Widget? trailing;
  const ResaleUserRow({super.key, required this.user, this.subtitle, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      TpAvatar(name: user.displayName, imageUrl: user.avatarUrl, size: 40),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Flexible(
              child: Text(user.displayName,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: context.tpInk)),
            ),
            if (user.isVerified) ...[
              const SizedBox(width: 4),
              Icon(PhosphorIcons.sealCheck(PhosphorIconsStyle.fill), color: kViolet, size: 14),
            ],
          ]),
          if (subtitle != null)
            Text(subtitle!,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.tpInkSub)),
        ]),
      ),
      ?trailing,
    ]);
  }
}
