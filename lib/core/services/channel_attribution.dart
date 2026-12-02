import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../config/env.dart';

/// Attribution des achats aux liens de suivi promoteur (`?src=CODE`).
///
/// Quand l'app est ouverte via `…/event/<id>?src=CODE`, on mémorise le code
/// pour CET événement pendant [window] ; la commande suivante l'envoie
/// (`channel_code`) et le promoteur voit quel canal a fait vendre. Aucun effet
/// sur le prix. L'ouverture est comptée côté serveur, sauf si le site l'a déjà
/// fait (`c=1`, passage par la page web).
class ChannelAttribution {
  static const window = Duration(days: 7);
  static final _codeRe = RegExp(r'^[a-z0-9-]{3,24}$');
  static Map<String, dynamic>? _cache;

  static Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/channel_attribution.json');
  }

  static Future<Map<String, dynamic>> _load() async {
    if (_cache != null) return _cache!;
    try {
      final f = await _file();
      if (await f.exists()) {
        _cache = Map<String, dynamic>.from(jsonDecode(await f.readAsString()) as Map);
        return _cache!;
      }
    } catch (_) {}
    return _cache = <String, dynamic>{};
  }

  /// À appeler à l'ouverture d'un deep link d'événement.
  static Future<void> recordFromUri(String eventId, Uri uri) async {
    final code = uri.queryParameters['src'];
    if (code == null || !_codeRe.hasMatch(code)) return;
    final data = await _load();
    data[eventId] = {'code': code, 'at': DateTime.now().toIso8601String()};
    try {
      await (await _file()).writeAsString(jsonEncode(data), flush: true);
    } catch (_) {}
    if (uri.queryParameters['c'] != '1') {
      try {
        await Dio(BaseOptions(baseUrl: '${Env.apiBaseUrl}/'))
            .post('events/channels/$code/click/')
            .timeout(const Duration(seconds: 5));
      } catch (e) {
        debugPrint('Attribution : clic non compté ($e)');
      }
    }
  }

  /// Code du lien de suivi encore valable pour [eventId], sinon null.
  static Future<String?> codeFor(String eventId) async {
    final entry = (await _load())[eventId];
    if (entry is! Map) return null;
    final at = DateTime.tryParse('${entry['at']}');
    if (at == null || DateTime.now().difference(at) > window) return null;
    return entry['code'] as String?;
  }
}
