import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../core/providers/auth_provider.dart';
import '../theme/colors.dart';
import '../theme/gradients.dart';
import '../theme/haptics.dart';
import '../theme/spacing.dart';
import '../theme/theme_ext.dart';
import 'tp_toast.dart';

/// Consentement « montrer mes participations à mes contacts » (opt-in).
///
/// Proposé UNE fois (tant que l'utilisateur n'a jamais choisi), modifiable à
/// tout moment dans Paramètres → Confidentialité. Fermer la feuille sans
/// choisir n'enregistre rien (le partage reste désactivé) ; on ne redemande
/// pas pendant la session.
class AttendanceSharingSheet extends StatelessWidget {
  const AttendanceSharingSheet({super.key});

  static bool _askedThisSession = false;

  /// Affiche la demande si l'utilisateur connecté n'a encore jamais choisi.
  static Future<void> maybeAsk(BuildContext context, WidgetRef ref) async {
    if (_askedThisSession) return;
    final auth = ref.read(authNotifierProvider).valueOrNull;
    if (auth is! AuthAuthenticated) return;
    if (auth.user.attendanceSharingDecidedAt != null) return;
    _askedThisSession = true;

    final choice = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => const AttendanceSharingSheet(),
    );
    if (choice == null) return;
    try {
      await ref
          .read(authNotifierProvider.notifier)
          .updateProfile({'share_attendance_with_contacts': choice});
      if (context.mounted) {
        TpToast.success(
          context,
          choice
              ? 'Tes contacts verront les événements où tu vas.'
              : 'C\'est noté : tes participations restent privées.',
        );
      }
    } catch (_) {
      if (context.mounted) {
        TpToast.error(context, 'Choix non enregistré, réessaie depuis les paramètres.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    TextStyle bullet() => TextStyle(
          fontSize: 13, fontWeight: FontWeight.w600,
          color: context.tpInkSub, height: 1.4,
        );
    Widget line(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: kPrimary),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: bullet())),
            ],
          ),
        );

    return Container(
      decoration: BoxDecoration(
        color: context.tpCard,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
      ),
      padding: EdgeInsets.fromLTRB(Sp.md, 12, Sp.md, bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 44, height: 5,
              decoration: BoxDecoration(
                color: context.tpHair,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: Container(
              width: 56, height: 56,
              decoration: const BoxDecoration(
                gradient: trackpartyGradient, shape: BoxShape.circle,
              ),
              child: Icon(PhosphorIcons.usersThree(PhosphorIconsStyle.fill),
                  color: Colors.white, size: 28),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Fais savoir à tes amis où tu sors ?',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 19, fontWeight: FontWeight.w900, color: context.tpInk,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Tes contacts pourront voir « 3 amis y vont » sur les événements '
            'publics auxquels tu participes.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14, fontWeight: FontWeight.w600,
              color: context.tpInkSub, height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          line(PhosphorIcons.chatsCircle(),
              'Contacts = personnes avec qui une demande de contact a été '
              'acceptée (pas les vendeurs de la revente, par exemple).'),
          line(PhosphorIcons.eye(),
              'Seuls ton nom et ta photo s\'affichent. Jamais tes billets, '
              'ta position ni les événements privés.'),
          line(PhosphorIcons.toggleRight(),
              'Désactivé tant que tu n\'acceptes pas. Modifiable à tout moment '
              'dans Paramètres → Confidentialité.'),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => context.push('/privacy'),
              child: const Text('Lire la politique de confidentialité',
                  style: TextStyle(fontWeight: FontWeight.w800, color: kPrimary)),
            ),
          ),
          const SizedBox(height: 8),
          Semantics(
            button: true,
            label: 'Accepter',
            child: GestureDetector(
              onTap: () {
                Haptics.medium();
                Navigator.pop(context, true);
              },
              child: Container(
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: trackpartyGradient,
                  borderRadius: BorderRadius.circular(Radii.button),
                ),
                child: const Text('Oui, mes contacts peuvent voir',
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Non merci, garder privé',
                style: TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w800, color: context.tpInkSub)),
          ),
        ],
      ),
    );
  }
}
