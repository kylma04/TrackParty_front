import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../core/models/resale_model.dart';
import '../../core/services/resale_service.dart';
import '../../core/utils/format.dart';
import '../../theme/colors.dart';
import '../../theme/shadows.dart';
import '../../theme/spacing.dart';
import '../../theme/theme_ext.dart';
import '../../widgets/tp_button.dart';
import '../../widgets/tp_screen_header.dart';
import '../../widgets/tp_toast.dart';
import 'resale_widgets.dart';

/// Organisateur : transferts / reventes de billets d'un ÉVÉNEMENT PRIVÉ à
/// valider. À l'acceptation, le billet change de détenteur (nouveau QR) et
/// le destinataire obtient l'accès à l'événement.
class TransferRequestsScreen extends ConsumerStatefulWidget {
  final String eventId;
  final String eventTitle;
  const TransferRequestsScreen({super.key, required this.eventId, this.eventTitle = ''});

  @override
  ConsumerState<TransferRequestsScreen> createState() => _TransferRequestsScreenState();
}

class _TransferRequestsScreenState extends ConsumerState<TransferRequestsScreen> {
  final Set<String> _busy = {};

  Future<void> _respond(TransferRequestModel r, bool accept) async {
    setState(() => _busy.add(r.id));
    try {
      await ref.read(resaleServiceProvider)
          .respondTransferRequest(widget.eventId, r.id, accept: accept);
      if (!mounted) return;
      TpToast.success(context, accept ? 'Transfert validé.' : 'Transfert refusé.');
    } catch (e) {
      if (!mounted) return;
      TpToast.error(context, resaleErrorMessage(e));
    } finally {
      if (mounted) {
        setState(() => _busy.remove(r.id));
        ref.invalidate(transferRequestsProvider(widget.eventId));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(transferRequestsProvider(widget.eventId));
    return Scaffold(
      backgroundColor: context.tpBg,
      body: SafeArea(
        child: Column(children: [
          TpScreenHeader(
            title: 'Transferts à valider',
            subtitle: widget.eventTitle.isNotEmpty ? widget.eventTitle : null,
          ),
          Expanded(
            child: RefreshIndicator(
              color: kPrimary,
              onRefresh: () => ref.refresh(transferRequestsProvider(widget.eventId).future),
              child: async.when(
                loading: () => const Center(child: CircularProgressIndicator(color: kPrimary)),
                error: (_, _) => _empty(context, 'Impossible de charger les demandes.'),
                data: (list) => list.isEmpty
                    ? _empty(context, 'Aucun transfert en attente.')
                    : ListView.separated(
                        padding: const EdgeInsets.all(Sp.md),
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (_, i) => _card(context, list[i]),
                      ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _card(BuildContext context, TransferRequestModel r) {
    final busy = _busy.contains(r.id);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.tpCard,
        borderRadius: BorderRadius.circular(Radii.lg),
        boxShadow: Shadows.card,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(r.isResale ? PhosphorIcons.storefront() : PhosphorIcons.gift(),
              color: kPrimary, size: 16),
          const SizedBox(width: 6),
          Text(
            [
              r.isResale ? 'Revente' : 'Don de billet',
              if (r.categoryName != null) r.categoryName!,
              if (r.askingPrice != null) formatFcfa(r.askingPrice!),
            ].join(' · '),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: context.tpInkSub),
          ),
        ]),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: () => context.push('/promoter/${r.fromUser.id}'),
          child: ResaleUserRow(user: r.fromUser, subtitle: 'Détenteur actuel'),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 12, top: 4, bottom: 4),
          child: Icon(PhosphorIcons.arrowDown(), color: context.tpInkMute, size: 16),
        ),
        GestureDetector(
          onTap: () => context.push('/promoter/${r.toUser.id}'),
          child: ResaleUserRow(user: r.toUser, subtitle: 'Nouveau détenteur (recevra l\'accès)'),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: TpButton(
              label: 'Refuser',
              variant: TpButtonVariant.outline,
              size: TpButtonSize.md,
              state: busy ? TpButtonState.disabled : TpButtonState.idle,
              onPressed: () => _respond(r, false),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TpButton(
              label: 'Valider',
              size: TpButtonSize.md,
              state: busy ? TpButtonState.loading : TpButtonState.idle,
              onPressed: () => _respond(r, true),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _empty(BuildContext context, String msg) => ListView(children: [
        SizedBox(
          height: 300,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(PhosphorIcons.arrowsLeftRight(), size: 48, color: context.tpInkMute),
              const SizedBox(height: 12),
              Text(msg,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.tpInkSub)),
            ]),
          ),
        ),
      ]);
}
