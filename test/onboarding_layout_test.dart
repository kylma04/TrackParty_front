import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trackparty/features/auth/onboarding_screen.dart';

/// Le bouton « Suivant » doit rester entièrement visible, sans débordement,
/// sur petits écrans et avec une police système agrandie.
Future<void> _loadRealFont() async {
  // Police réelle (Noto Sans, OFL) : la police de test par défaut (Ahem)
  // dessine des carrés bien plus larges que la vraie police → débordements
  // exagérés. Noto Sans a des métriques proches de la police de l'app.
  final loader = FontLoader('TestSans');
  for (final w in ['Regular', 'Bold', 'Black']) {
    final bytes = File('test/fonts/NotoSans-$w.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

void main() {
  setUpAll(_loadRealFont);
  const screens = <String, (Size, double, double)>{
    // nom: (taille logique, densité, échelle de texte)
    'petit 320×568': (Size(320, 568), 2.0, 1.0),
    'Android 360×640 police 1.3': (Size(360, 640), 3.0, 1.3),
    'Android 360×720 police 1.15': (Size(360, 720), 3.0, 1.15),
    'grand 412×915': (Size(412, 915), 2.6, 1.0),
  };

  for (final e in screens.entries) {
    testWidgets('bouton visible — ${e.key}', (tester) async {
      final (size, dpr, scale) = e.value;
      tester.view.physicalSize = size * dpr;
      tester.view.devicePixelRatio = dpr;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, _) => const OnboardingScreen()),
        GoRoute(path: '/login', builder: (_, _) => const SizedBox()),
      ]);
      await tester.pumpWidget(MaterialApp.router(
        theme: ThemeData(fontFamily: 'TestSans'),
        routerConfig: router,
      ));
      await tester.pump(const Duration(milliseconds: 50));

      for (var page = 0; page < 6; page++) {
        expect(tester.takeException(), isNull, reason: 'débordement page $page');
        final label = page == 5 ? 'Commencer' : 'Suivant';
        final btn = tester.getRect(find.text(label));
        expect(btn.bottom, lessThanOrEqualTo(size.height),
            reason: 'bouton hors écran page $page (${btn.bottom} > ${size.height})');
        if (page < 5) {
          await tester.tap(find.text('Suivant'));
          await tester.pump(); // démarre l'animation de page
          await tester.pump(const Duration(milliseconds: 400));
        }
      }
    });
  }
}
