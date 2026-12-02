import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../models/resale_model.dart';

final resaleServiceProvider = Provider<ResaleService>((ref) {
  return ResaleService(ref.read(dioProvider));
});

/// Marketplace de revente (paiement HORS app) + validation promoteur des
/// transferts de billets d'événements privés.
class ResaleService {
  final Dio _dio;
  ResaleService(this._dio);

  Future<T> _call<T>(Future<T> Function() fn) async {
    try {
      return await fn();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  List<ResaleListingModel> _parseList(dynamic data) {
    final list = data is Map<String, dynamic> ? data['results'] as List<dynamic> : data as List<dynamic>;
    return list.map((e) => ResaleListingModel.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Annonces actives (marketplace), filtrables par événement.
  Future<List<ResaleListingModel>> getListings({String? eventId}) => _call(() async {
        final res = await _dio.get('events/resale/', queryParameters: {
          'event': ?eventId,
        });
        return _parseList(res.data);
      });

  /// Mes annonces (tous statuts).
  Future<List<ResaleListingModel>> getMyListings() => _call(() async {
        final res = await _dio.get('events/resale/', queryParameters: {'mine': '1'});
        return _parseList(res.data);
      });

  Future<ResaleListingModel> getListing(String id) => _call(() async {
        final res = await _dio.get('events/resale/$id/');
        return ResaleListingModel.fromJson(res.data as Map<String, dynamic>);
      });

  Future<ResaleListingModel> createListing(
    String ticketId, {
    required int askingPrice,
    String note = '',
  }) =>
      _call(() async {
        final res = await _dio.post('events/tickets/$ticketId/resale/', data: {
          'asking_price': askingPrice,
          'note': note,
          'accept_terms': true,
        });
        return ResaleListingModel.fromJson(res.data as Map<String, dynamic>);
      });

  Future<ResaleListingModel> updateListing(String id, {int? askingPrice, String? note}) =>
      _call(() async {
        final res = await _dio.patch('events/resale/$id/', data: {
          'asking_price': ?askingPrice,
          'note': ?note,
        });
        return ResaleListingModel.fromJson(res.data as Map<String, dynamic>);
      });

  Future<void> withdrawListing(String id) => _call(() => _dio.delete('events/resale/$id/'));

  /// L'acheteur contacte le vendeur → retourne l'id du DM ouvert.
  Future<String> contactSeller(String id) => _call(() async {
        final res = await _dio.post('events/resale/$id/contact/');
        return (res.data as Map<String, dynamic>)['chat_room_id'] as String;
      });

  Future<List<ResaleInterestModel>> getInterests(String id) => _call(() async {
        final res = await _dio.get('events/resale/$id/interests/');
        return (res.data as List<dynamic>)
            .map((e) => ResaleInterestModel.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  /// Le vendeur valide la vente. Retourne l'annonce à jour
  /// (`sold`, ou `pending_approval` pour un événement privé).
  Future<ResaleListingModel> sell(String id, String buyerId) => _call(() async {
        final res = await _dio.post('events/resale/$id/sell/', data: {'buyer_id': buyerId});
        return ResaleListingModel.fromJson(res.data as Map<String, dynamic>);
      });

  // ── Validation promoteur (événements privés) ──────────────────────────────

  Future<List<TransferRequestModel>> getTransferRequests(String eventId) => _call(() async {
        final res = await _dio.get('events/$eventId/transfer-requests/');
        return (res.data as List<dynamic>)
            .map((e) => TransferRequestModel.fromJson(e as Map<String, dynamic>))
            .toList();
      });

  Future<void> respondTransferRequest(String eventId, String requestId, {required bool accept}) =>
      _call(() => _dio.patch(
            'events/$eventId/transfer-requests/$requestId/respond/',
            data: {'accept': accept},
          ));

  Future<void> cancelTransferRequest(String requestId) =>
      _call(() => _dio.post('events/transfer-requests/$requestId/cancel/'));
}

final resaleListingsProvider =
    FutureProvider.autoDispose.family<List<ResaleListingModel>, String?>(
  (ref, eventId) => ref.read(resaleServiceProvider).getListings(eventId: eventId),
);

final myResaleListingsProvider = FutureProvider.autoDispose<List<ResaleListingModel>>(
  (ref) => ref.read(resaleServiceProvider).getMyListings(),
);

final resaleListingProvider = FutureProvider.autoDispose.family<ResaleListingModel, String>(
  (ref, id) => ref.read(resaleServiceProvider).getListing(id),
);

final resaleInterestsProvider =
    FutureProvider.autoDispose.family<List<ResaleInterestModel>, String>(
  (ref, id) => ref.read(resaleServiceProvider).getInterests(id),
);

final transferRequestsProvider =
    FutureProvider.autoDispose.family<List<TransferRequestModel>, String>(
  (ref, eventId) => ref.read(resaleServiceProvider).getTransferRequests(eventId),
);
