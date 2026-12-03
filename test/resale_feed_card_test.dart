import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:trackparty/core/models/resale_model.dart';
import 'package:trackparty/features/feed/feed_screen.dart';

ResaleListingModel _listing({String title = 'Festival des Grillades — Édition Spéciale Nuit', String? cat = 'VIP Carré Or Premium', bool verified = true}) =>
    ResaleListingModel(
      id: 'l1', status: 'active', askingPrice: 15000, originalPrice: 25000, note: '',
      event: ResaleEvent(id: 'e1', title: title, startAt: DateTime(2026, 12, 20, 21), city: 'Abidjan, Cocody Riviera'),
      seller: ResaleUser(id: 'u1', displayName: 'Koffi Jean-Baptiste Kouassi', isVerified: verified),
      categoryName: cat,
      createdAt: DateTime(2026, 12, 1),
    );

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));
  for (final textScale in [1.0, 1.15]) {
    testWidgets('carte revente sans débordement (texte x$textScale)', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            body: Center(child: SizedBox(height: 280, child: ResaleFeedCard(listing: _listing()))),
          ),
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Revente'), findsOneWidget);
    });
  }
}
