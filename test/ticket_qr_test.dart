import 'package:flutter_test/flutter_test.dart';
import 'package:trackparty/core/utils/ticket_qr.dart';

void main() {
  test('code QR identique au backend (vecteur de référence)', () {
    // Même vecteur que apps/events/tests/test_ticket_qr.py
    expect(
      TicketQr.code('3f2504e0-4f89-11d3-9a0c-0305e82c3301',
          '6fa459ea-ee8a-3ca4-894e-db77e160355e', 1000),
      '804cff0531e89ea4',
    );
  });

  test('payload change à chaque fenêtre', () {
    final t0 = DateTime.fromMillisecondsSinceEpoch(1800 * 1000 * 1000);
    final a = TicketQr.payload(token: 't', ticketId: 'ab-cd', now: t0, rotationSeconds: 1800);
    final b = TicketQr.payload(
        token: 't', ticketId: 'ab-cd', now: t0.add(const Duration(minutes: 30)), rotationSeconds: 1800);
    expect(a, isNot(b));
    expect(a, startsWith('TP1.abcd.1000.'));
  });
}
