import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../core/models/resale_model.dart';
import '../../core/services/resale_service.dart';
import '../../theme/colors.dart';
import '../../theme/spacing.dart';
import '../../theme/theme_ext.dart';
import '../../widgets/tp_screen_header.dart';
import 'resale_widgets.dart';

/// Marketplace de revente : billets mis en vente par d'autres utilisateurs
/// (onglet « En vente ») et mes propres annonces (« Mes annonces »).
class MarketplaceScreen extends ConsumerStatefulWidget {
  /// Filtre optionnel sur un événement (depuis la fiche d'un event).
  final String? eventId;
  final String? eventTitle;
  const MarketplaceScreen({super.key, this.eventId, this.eventTitle});

  @override
  ConsumerState<MarketplaceScreen> createState() => _MarketplaceScreenState();
}

class _MarketplaceScreenState extends ConsumerState<MarketplaceScreen> {
  bool _mine = false;

  @override
  Widget build(BuildContext context) {
    final async = _mine
        ? ref.watch(myResaleListingsProvider)
        : ref.watch(resaleListingsProvider(widget.eventId));

    return Scaffold(
      backgroundColor: context.tpBg,
      body: SafeArea(
        child: Column(children: [
          TpScreenHeader(
            title: 'Billets en revente',
            subtitle: (widget.eventTitle?.isNotEmpty ?? false) ? widget.eventTitle : null,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sp.md),
            child: Row(children: [
              _Tab(label: 'En vente', selected: !_mine, onTap: () => setState(() => _mine = false)),
              const SizedBox(width: 8),
              _Tab(label: 'Mes annonces', selected: _mine, onTap: () => setState(() => _mine = true)),
            ]),
          ),
          const SizedBox(height: 10),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: Sp.md),
            child: ResaleDisclaimer(compact: true),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: RefreshIndicator(
              color: kPrimary,
              onRefresh: () => _mine
                  ? ref.refresh(myResaleListingsProvider.future)
                  : ref.refresh(resaleListingsProvider(widget.eventId).future),
              child: async.when(
                loading: () => const Center(child: CircularProgressIndicator(color: kPrimary)),
                error: (_, _) => _empty(context, 'Impossible de charger les annonces.'),
                data: (list) => list.isEmpty
                    ? _empty(
                        context,
                        _mine
                            ? 'Tu n\'as mis aucun billet en vente.\nOuvre un billet dans « Mes billets » → « Revendre ».'
                            : 'Aucun billet en revente pour le moment.',
                      )
                    : _list(list),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _list(List<ResaleListingModel> list) => ListView.separated(
        padding: const EdgeInsets.fromLTRB(Sp.md, 8, Sp.md, 24),
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, i) => ResaleListingCard(
          listing: list[i],
          onTap: () async {
            await context.push('/resale/${list[i].id}');
            ref.invalidate(resaleListingsProvider(widget.eventId));
            ref.invalidate(myResaleListingsProvider);
          },
        ),
      );

  Widget _empty(BuildContext context, String msg) => ListView(children: [
        SizedBox(
          height: 320,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(PhosphorIcons.storefront(), size: 48, color: context.tpInkMute),
              const SizedBox(height: 12),
              Text(msg,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.tpInkSub)),
            ]),
          ),
        ),
      ]);
}

class _Tab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Tab({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? kPrimary : context.tpCard,
            borderRadius: BorderRadius.circular(Radii.pill),
          ),
          child: Text(label,
              style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w800,
                color: selected ? Colors.white : context.tpInkSub,
              )),
        ),
      ),
    );
  }
}
