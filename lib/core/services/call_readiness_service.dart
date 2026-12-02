import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

/// Pont natif + préférences pour la « préparation aux appels en arrière-plan ».
///
/// Sur beaucoup de constructeurs Android (Xiaomi/MIUI, Oppo/ColorOS, Vivo,
/// Huawei, Samsung…), une app **tuée** n'est PAS réveillée par le push d'appel
/// tant qu'elle n'est pas **exemptée de l'optimisation batterie** (et parfois
/// autorisée au **démarrage automatique**). Ces réglages ne sont accordables que
/// par l'utilisateur : ce service ouvre les bonnes pages système.
///
/// iOS n'a pas ce problème (PushKit/CallKit gère le réveil) → tout est neutre.
class CallReadinessService {
  static const _channel = MethodChannel('trackparty/battery');
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static const _kReminderOff = '_tp_call_bg_reminder_off';
  static const _kPrompted    = '_tp_call_bg_prompted';

  /// true si l'app est déjà exemptée d'optimisation batterie (ou hors Android).
  static Future<bool> isBatteryExempted() async {
    if (!Platform.isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('isIgnoringBatteryOptimizations') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Ouvre la boîte de dialogue système d'exemption d'optimisation batterie.
  static Future<void> requestBatteryExemption() async {
    if (!Platform.isAndroid) return;
    try { await _channel.invokeMethod('requestBatteryExemption'); } catch (_) {}
  }

  /// Ouvre la page « Démarrage automatique » du constructeur (repli : réglages app).
  static Future<void> openAutoStartSettings() async {
    if (!Platform.isAndroid) return;
    try { await _channel.invokeMethod('openAutoStartSettings'); } catch (_) {}
  }

  /// Ouvre la fiche de l'app dans les réglages système.
  static Future<void> openAppSettings() async {
    if (!Platform.isAndroid) return;
    try { await _channel.invokeMethod('openAppSettings'); } catch (_) {}
  }

  // ── Préférences : rappel désactivé / déjà proposé ──────────────────────────
  //
  // Stockées dans un petit fichier JSON (dossier support de l'app), PAS dans le
  // stockage chiffré : sur certains Android (keystore indisponible au boot,
  // surcouches Tecno/Infinix/Xiaomi…), EncryptedSharedPreferences peut renvoyer
  // vide après un redémarrage ou une longue inactivité → l'écran « Appels en
  // arrière-plan » se ré-affichait à chaque démarrage à froid. Ces drapeaux ne
  // sont pas sensibles. Les anciennes valeurs chiffrées sont relues en repli
  // (migration).

  static Map<String, dynamic>? _prefsCache;

  static Future<File> _prefsFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/call_readiness.json');
  }

  static Future<Map<String, dynamic>> _prefs() async {
    if (_prefsCache != null) return _prefsCache!;
    var prefs = <String, dynamic>{};
    try {
      final f = await _prefsFile();
      if (await f.exists()) {
        prefs = Map<String, dynamic>.from(jsonDecode(await f.readAsString()) as Map);
      }
    } catch (_) {}
    // Migration depuis l'ancien stockage chiffré (best-effort).
    if (!prefs.containsKey('prompted') || !prefs.containsKey('reminder_off')) {
      try {
        if (!prefs.containsKey('prompted') &&
            await _storage.read(key: _kPrompted) == '1') {
          prefs['prompted'] = true;
        }
        if (!prefs.containsKey('reminder_off') &&
            await _storage.read(key: _kReminderOff) == '1') {
          prefs['reminder_off'] = true;
        }
      } catch (_) {}
    }
    _prefsCache = prefs;
    return prefs;
  }

  static Future<void> _setPref(String key, bool value) async {
    final prefs = await _prefs();
    prefs[key] = value;
    try {
      await (await _prefsFile()).writeAsString(jsonEncode(prefs), flush: true);
    } catch (_) {}
  }

  /// true si l'utilisateur a désactivé le rappel automatique au démarrage.
  static Future<bool> reminderDisabled() async =>
      (await _prefs())['reminder_off'] == true;

  static Future<void> setReminderDisabled(bool off) =>
      _setPref('reminder_off', off);

  static Future<bool> _alreadyPrompted() async =>
      (await _prefs())['prompted'] == true;

  /// Marque l'onboarding comme déjà proposé automatiquement (une seule fois).
  static Future<void> markAutoPrompted() => _setPref('prompted', true);

  // Garde contre les appels concurrents (plusieurs émissions d'auth au démarrage) :
  // un seul appelant peut obtenir `true`.
  static bool _checking = false;

  /// Faut-il afficher l'onboarding automatiquement après login ?
  /// Oui si : Android, pas encore exempté, rappel non désactivé, jamais proposé.
  /// Renvoie true AU PLUS UNE FOIS par installation (le drapeau est posé avant
  /// de rendre la main) — l'écran reste accessible depuis les Paramètres.
  static Future<bool> shouldAutoPrompt() async {
    if (_checking) return false;
    _checking = true;
    try {
      return await _computeShouldAutoPrompt();
    } finally {
      _checking = false;
    }
  }

  /// Page système « notifications plein écran » (Android 14+) : ouverte
  /// automatiquement UNE seule fois. Avant, elle s'ouvrait à chaque démarrage à
  /// froid tant que l'autorisation n'était pas accordée (redémarrage du
  /// téléphone, app tuée après quelques jours…).
  static Future<bool> shouldAutoAskFullScreenIntent() async {
    if (!Platform.isAndroid) return false;
    if ((await _prefs())['fsi_asked'] == true) return false;
    await _setPref('fsi_asked', true);
    return true;
  }

  static Future<bool> _computeShouldAutoPrompt() async {
    if (!Platform.isAndroid) return false;
    if (await reminderDisabled()) return false;
    if (await _alreadyPrompted()) return false;
    if (await isBatteryExempted()) return false;
    await markAutoPrompted();
    return true;
  }
}
