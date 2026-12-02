import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Non-régression du bug « impossible de décrocher » (déc. 2026) :
/// - l'écran d'appel actif était un MaterialPageRoute impératif posé sur une
///   page go_router → il disparaissait au moindre `refresh` du routeur ;
/// - les écrans d'appel raccrochaient dans `onPopInvokedWithResult` même quand
///   la page était retirée par le code (didPop == true).
void main() {
  testWidgets("l'écran actif (route go_router) survit à un refresh du routeur", (t) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const Text('chat')),
      GoRoute(
        path: '/call/outgoing',
        builder: (ctx, _) => TextButton(
          onPressed: () => GoRouter.of(ctx).pushReplacement('/call/active'),
          child: const Text('sonnerie'),
        ),
      ),
      GoRoute(path: '/call/active', builder: (_, _) => const Text('appel actif')),
    ]);
    await t.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/call/outgoing');
    await t.pumpAndSettle();
    await t.tap(find.text('sonnerie'));
    await t.pumpAndSettle();
    expect(find.text('appel actif'), findsOneWidget);

    router.refresh(); // ex. ré-émission de l'état d'auth
    await t.pumpAndSettle();
    expect(find.text('appel actif'), findsOneWidget);
    expect(find.text('sonnerie'), findsNothing);
  });

  testWidgets('un retrait programmatique ne raccroche pas', (t) async {
    var hangups = 0;
    final key = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(navigatorKey: key, home: const Text('chat')));
    key.currentState!.push(MaterialPageRoute(
      builder: (_) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) hangups++; // même garde que outgoing_call_screen.dart
        },
        child: const Text('sonnerie'),
      ),
    ));
    await t.pumpAndSettle();
    key.currentState!.pop(); // fin d'appel → l'écran se ferme tout seul
    await t.pumpAndSettle();
    expect(hangups, 0);
  });
}
