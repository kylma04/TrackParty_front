import 'package:flutter_test/flutter_test.dart';
import 'package:trackparty/core/models/chat_model.dart';

void main() {
  test('message resale_interest : annonce jointe parsée (API et WebSocket)', () {
    final listing = {
      'id': 'l1', 'status': 'active', 'asking_price': 7000,
      'original_price': 10000, 'category_name': 'VIP',
    };
    final api = ChatMessage.fromJson({
      'id': 'm1',
      'sender': {'id': 'u1', 'display_name': 'Awa'},
      'content': "Bonsoir, votre billet en vente m'intéresse. Est-il toujours disponible ?",
      'message_type': 'resale_interest',
      'resale_listing_data': listing,
      'created_at': '2026-12-05T20:00:00Z',
    });
    expect(api.isResaleInterest, isTrue);
    expect(api.resaleListing!.askingPrice, 7000);
    expect(api.resaleListing!.categoryName, 'VIP');
    expect(api.resaleListing!.isOpen, isTrue);

    final ws = ChatMessage.fromWsEvent({
      'id': 'm1', 'sender_id': 'u1', 'sender_name': 'Awa',
      'content': 'x', 'message_type': 'resale_interest',
      'resale_listing_data': {...listing, 'status': 'sold'},
      'created_at': '2026-12-05T20:00:00Z',
    });
    expect(ws.resaleListing!.isOpen, isFalse);

    final plain = ChatMessage.fromWsEvent({
      'id': 'm2', 'sender_id': 'u1', 'sender_name': 'Awa', 'content': 'salut',
      'message_type': 'text', 'created_at': '2026-12-05T20:00:00Z',
    });
    expect(plain.resaleListing, isNull);
  });
}
