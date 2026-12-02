import 'dart:convert';

import 'package:crypto/crypto.dart';

/// QR dynamique des billets — MÊME calcul que le backend (`apps/events/qr.py`).
///
/// Contenu : `TP1.<ticket_id hex>.<fenêtre>.<code>` où
/// - fenêtre = floor(timestamp / rotation) (30 min par défaut, fournie par l'API) ;
/// - code = 16 premiers hex de HMAC-SHA256(clé = token, msg = `ticket_id_hex:fenêtre`).
///
/// Calculé localement (fonctionne hors connexion). Le `token` n'est jamais
/// affiché : une capture d'écran du QR n'est valable que pour la fenêtre en cours.
class TicketQr {
  static const prefix = 'TP1';

  static String _hex(String uuid) => uuid.replaceAll('-', '').toLowerCase();

  static int windowFor(DateTime t, int rotationSeconds) =>
      (t.millisecondsSinceEpoch ~/ 1000) ~/ rotationSeconds;

  static String code(String token, String ticketId, int window) {
    final mac = Hmac(sha256, utf8.encode(token));
    final digest = mac.convert(utf8.encode('${_hex(ticketId)}:$window'));
    return digest.toString().substring(0, 16);
  }

  static String payload({
    required String token,
    required String ticketId,
    required DateTime now,
    required int rotationSeconds,
  }) {
    final w = windowFor(now, rotationSeconds);
    return '$prefix.${_hex(ticketId)}.$w.${code(token, ticketId, w)}';
  }

  /// Instant du prochain changement de QR.
  static DateTime nextRotation(DateTime now, int rotationSeconds) {
    final w = windowFor(now, rotationSeconds);
    return DateTime.fromMillisecondsSinceEpoch((w + 1) * rotationSeconds * 1000);
  }
}
