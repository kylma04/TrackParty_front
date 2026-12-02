import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/support_service.dart';
import 'co_organizer_provider.dart';
import 'notification_provider.dart';

/// Types de notifications dont l'action se traite depuis l'onglet Profil
/// (section « Identité »). Marquées lues à l'ouverture de l'écran de vérification.
const profileIdentityNotifTypes = {'identity_approved', 'identity_rejected'};

/// Bulle de l'onglet Profil du footer : uniquement ce qui est consultable /
/// actionnable DEPUIS le Profil (sinon la bulle mène à un écran sans rien à voir) :
///  - réponses du support non lues (tuile « Aide & support ») ;
///  - invitations co-organisateur en attente (tuile « Collaboration ») ;
///  - verdict de vérification d'identité non lu (tuile « Identité »).
/// Les autres notifications restent signalées par la cloche de l'Accueil.
final profileBadgeProvider = Provider<int>((ref) {
  final support = ref.watch(supportUnreadProvider).valueOrNull ?? 0;
  final coOrg = ref.watch(coOrganizerInvitationsProvider).valueOrNull?.length ?? 0;
  final identity = (ref.watch(notificationsProvider).valueOrNull?.items ?? const [])
      .where((n) => !n.isRead && profileIdentityNotifTypes.contains(n.notificationType))
      .length;
  return support + coOrg + identity;
});
