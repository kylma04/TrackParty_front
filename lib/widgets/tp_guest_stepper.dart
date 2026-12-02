import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../theme/colors.dart';
import '../theme/spacing.dart';
import '../theme/theme_ext.dart';
import 'tp_button.dart';

/// Libellé « 2 accompagnants » / « aucun accompagnant ».
String guestsLabel(int n) =>
    n == 0 ? 'aucun accompagnant' : '$n accompagnant${n > 1 ? 's' : ''}';

/// Sélecteur −/+ du nombre d'accompagnants (événement privé).
class TpGuestStepper extends StatelessWidget {
  final int value;
  final int max;
  final ValueChanged<int> onChanged;
  const TpGuestStepper({super.key, required this.value, required this.max, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData icon, bool enabled, int delta, String label) => Semantics(
          button: true,
          label: label,
          enabled: enabled,
          child: GestureDetector(
            onTap: enabled
                ? () {
                    HapticFeedback.selectionClick();
                    onChanged(value + delta);
                  }
                : null,
            child: Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: enabled ? kPrimary.withValues(alpha: 0.12) : context.tpHair,
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Icon(icon, size: 18, color: enabled ? kPrimary : context.tpInkMute),
            ),
          ),
        );
    return Row(mainAxisSize: MainAxisSize.min, children: [
      btn(PhosphorIcons.minus(), value > 0, -1, 'Retirer un accompagnant'),
      SizedBox(
        width: 48,
        child: Text('$value',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: context.tpInk)),
      ),
      btn(PhosphorIcons.plus(), value < max, 1, 'Ajouter un accompagnant'),
    ]);
  }
}

/// Feuille « Combien d'accompagnants ? ». Retourne le nombre choisi, ou null
/// si annulé.
Future<int?> showGuestCountSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required int max,
  int initial = 0,
  required String confirmLabel,
  bool forSelf = true,
}) {
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _GuestSheet(
      title: title, subtitle: subtitle, max: max, initial: initial, confirmLabel: confirmLabel,
      forSelf: forSelf,
    ),
  );
}

class _GuestSheet extends StatefulWidget {
  final String title;
  final String? subtitle;
  final int max;
  final int initial;
  final String confirmLabel;
  final bool forSelf;
  const _GuestSheet({
    required this.title,
    this.subtitle,
    required this.max,
    required this.initial,
    required this.confirmLabel,
    this.forSelf = true,
  });

  @override
  State<_GuestSheet> createState() => _GuestSheetState();
}

class _GuestSheetState extends State<_GuestSheet> {
  late int _n = widget.initial.clamp(0, widget.max);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.tpBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.cardLg)),
      ),
      padding: EdgeInsets.fromLTRB(Sp.md, 12, Sp.md, MediaQuery.of(context).padding.bottom + 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 36, height: 4,
          decoration: BoxDecoration(color: context.tpHair, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(height: 16),
        Icon(PhosphorIcons.usersThree(PhosphorIconsStyle.fill), color: kPrimary, size: 32),
        const SizedBox(height: 10),
        Text(widget.title,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: context.tpInk)),
        if (widget.subtitle != null) ...[
          const SizedBox(height: 6),
          Text(widget.subtitle!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w600, color: context.tpInkSub)),
        ],
        const SizedBox(height: 18),
        TpGuestStepper(value: _n, max: widget.max, onChanged: (v) => setState(() => _n = v)),
        const SizedBox(height: 6),
        Text(
            widget.forSelf
                ? (_n == 0 ? 'Je viens seul(e)' : 'Moi + ${guestsLabel(_n)} · ${_n + 1} billets')
                : '${guestsLabel(_n)} accordé${_n > 1 ? 's' : ''} · ${_n + 1} billets max',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.tpInkSub)),
        const SizedBox(height: 18),
        TpButton(
          label: widget.confirmLabel,
          fullWidth: true,
          onPressed: () => Navigator.pop(context, _n),
        ),
      ]),
    );
  }
}
