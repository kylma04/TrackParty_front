import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trackparty/core/services/call_service.dart';
import 'package:trackparty/features/calls/incoming_call_screen.dart';

void main() {
  tearDown(() => CallService().stateNotifier.value = CallState.idle);

  testWidgets('« Connexion… » reste centré (pas de décalage à gauche)', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    CallService().stateNotifier.value = const CallState(
      status: CallStatus.connecting,
      callId: 'c1',
      callType: 'video',
      remoteUserName: 'Joseph',
    );
    await tester.pumpWidget(const MaterialApp(home: IncomingCallScreen()));
    await tester.pump(const Duration(milliseconds: 100));

    final screenCenter = tester.view.physicalSize.width / tester.view.devicePixelRatio / 2;
    for (final f in [find.text('Connexion…'), find.text('Joseph'), find.text('Raccrocher')]) {
      expect(tester.getCenter(f).dx, moreOrLessEquals(screenCenter, epsilon: 1));
    }
  });
}
