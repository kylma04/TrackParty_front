import '../models/friends_going.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../models/custom_category.dart';
import '../models/event_model.dart';

final eventServiceProvider = Provider<EventService>((ref) {
  return EventService(ref.read(dioProvider));
});

class EventService {
  final Dio _dio;
  EventService(this._dio);

  Future<PaginatedEvents> getFeed({
    String? category,
    String? customCategory,
    String? filter,
    String? contribution,
    double? lat,
    double? lng,
    double radius = 25,
    String ordering = 'start_at',
    int page = 1,
  }) async {
    try {
      final params = <String, dynamic>{'page': page};
      if (category != null) params['category'] = category;
      if (customCategory != null) params['custom_category'] = customCategory;
      if (filter != null) params['filter'] = filter;
      if (contribution != null) params['contribution'] = contribution;
      if (lat != null) params['lat'] = lat;
      if (lng != null) params['lng'] = lng;
      if (lat != null) params['radius'] = radius;
      params['ordering'] = ordering;

      final res = await _dio.get('events/', queryParameters: params);
      return PaginatedEvents.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Catégories personnalisées existantes, triées par popularité.
  Future<List<CustomCategory>> getCustomCategories() async {
    try {
      final res = await _dio.get('events/custom-categories/');
      final list = res.data as List<dynamic>;
      return list
          .map((e) => CustomCategory.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// « 3 amis y vont » en lot pour une liste d'événements (carte).
  /// Les événements sans ami participant sont absents de la map.
  Future<Map<String, FriendsGoing>> getFriendsGoing(List<String> eventIds) async {
    if (eventIds.isEmpty) return {};
    try {
      final res = await _dio.get('events/friends-going/',
          queryParameters: {'ids': eventIds.take(100).join(',')});
      final data = Map<String, dynamic>.from(res.data as Map);
      return data.map((k, v) =>
          MapEntry(k, FriendsGoing.fromJson(Map<String, dynamic>.from(v as Map))));
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<EventModel> getEvent(String id) async {
    try {
      final res = await _dio.get('events/$id/');
      return EventModel.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<EventModel> createEvent(Map<String, dynamic> data) async {
    try {
      final res = await _dio.post('events/', data: data);
      return EventModel.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<EventModel> updateEvent(String id, Map<String, dynamic> data) async {
    try {
      final res = await _dio.patch('events/$id/', data: data);
      return EventModel.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> cancelEvent(String id) async {
    try {
      await _dio.post('events/$id/cancel/');
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> deleteEvent(String id) async {
    try {
      await _dio.delete('events/$id/');
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Catégories complètes d'un event (vue organisateur, incl. capacité/code).
  Future<List<Map<String, dynamic>>> getEventCategories(String eventId) async {
    try {
      final res = await _dio.get('events/$eventId/categories/');
      return (res.data as List<dynamic>).cast<Map<String, dynamic>>();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Events boostés à proposer en popup d'ouverture (ordonnés épinglé → plus proche).
  Future<List<EventModel>> getBoostedPopup() async {
    try {
      final res = await _dio.get('events/boosted-popup/');
      return (res.data as List<dynamic>)
          .map((e) => EventModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Boost — devis + boost actif courant pour un événement.
  Future<Map<String, dynamic>> getBoost(String eventId) async {
    try {
      final res = await _dio.get('events/$eventId/boost/');
      return res.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Boost — crée une demande de boost (statut `pending_payment`).
  /// `mode` optionnel (`pro_free` pour un jour offert Pro), `days` pour le mode au jour.
  Future<Map<String, dynamic>> createBoost(
    String eventId, {
    String? mode,
    int? days,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (mode != null) body['mode'] = mode;
      if (days != null) body['days'] = days;
      final res = await _dio.post('events/$eventId/boost/', data: body);
      return res.data as Map<String, dynamic>;
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// `type` : organizing | organized | participating | participated
  Future<List<EventModel>> getMyEvents(String type) async {
    try {
      final res = await _dio.get('events/mine/', queryParameters: {'type': type});
      final list = res.data as List<dynamic>;
      return list
          .map((e) => EventModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> participate(
    String eventId, {
    String? contributionItemId,
    int quantity = 1,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (contributionItemId != null) {
        body['contribution_item_id'] = contributionItemId;
        body['quantity'] = quantity;
      }
      await _dio.post('events/$eventId/participate/', data: body);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> cancelParticipation(String eventId) async {
    try {
      await _dio.delete('events/$eventId/participate/');
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<List<ParticipantModel>> getParticipants(String eventId) async {
    try {
      final res = await _dio.get('events/$eventId/participants/');
      final list = res.data as List<dynamic>;
      return list
          .map((j) => ParticipantModel.fromJson(j as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> submitReview(
    String eventId, {
    required int rating,
    String? comment,
    bool isPublic = true,
    List<String> tags = const [],
  }) async {
    try {
      await _dio.post('events/$eventId/reviews/', data: {
        'rating': rating,
        'comment': comment,
        'is_public': isPublic,
        'tags': tags,
      });
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// L'utilisateur refuse les rappels d'avis pour cet événement.
  Future<void> declineReview(String eventId) async {
    try {
      await _dio.post('events/$eventId/review/decline/');
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> saveEvent(String eventId) async {
    try {
      await _dio.post('events/$eventId/save/');
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> unsaveEvent(String eventId) async {
    try {
      await _dio.delete('events/$eventId/save/');
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<List<EventModel>> getSavedEvents() async {
    try {
      final res = await _dio.get('events/saved/');
      final data = res.data;
      final List<dynamic> list = data is Map ? (data['results'] as List) : (data as List);
      return list.map((e) => EventModel.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<List<ParticipantModel>> getWaitlist(String eventId) async {
    try {
      final res = await _dio.get('events/$eventId/waitlist/');
      final list = res.data as List<dynamic>;
      return list.map((j) => ParticipantModel.fromJson(j as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> waitlistAction(String eventId, String participationId, {required bool accept}) async {
    try {
      await _dio.patch('events/$eventId/waitlist/$participationId/', data: {
        'action': accept ? 'accept' : 'reject',
      });
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<EventStats> getEventStats(String eventId) async {
    try {
      final res = await _dio.get('events/$eventId/stats/');
      return EventStats.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<Map<String, int>> getMyEventStats() async {
    try {
      final res = await _dio.get('auth/me/stats/');
      final data = res.data as Map<String, dynamic>;
      return {
        'organized_upcoming': (data['organized_upcoming'] as num).toInt(),
        'confirmed_participations': (data['confirmed_participations'] as num).toInt(),
        'past_events': (data['past_events'] as num).toInt(),
      };
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// [guests] : accompagnants demandés (l'organisateur accorde tout ou partie).
  Future<void> requestPrivateJoin(String eventId, {int guests = 0}) async {
    try {
      await _dio.post('events/$eventId/join-request/', data: {'guests': guests});
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<List<PrivateJoinRequestModel>> getPrivateJoinRequests(String eventId) async {
    try {
      final res = await _dio.get('events/$eventId/join-requests/');
      final list = res.data as List<dynamic>;
      return list
          .map((j) => PrivateJoinRequestModel.fromJson(j as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> respondPrivateJoinRequest(
    String eventId,
    String requestId, {
    required bool accept,
    int? guestsAllowed,
  }) async {
    try {
      await _dio.patch(
        'events/$eventId/join-requests/$requestId/respond/',
        data: {'accept': accept, 'guests_allowed': ?guestsAllowed},
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Liste les propositions libres en nature d'un événement (organisateur / co-organisateur).
  Future<List<InKindProposalModel>> getInKindProposals(
    String eventId, {
    String status = 'all',
  }) async {
    try {
      final res = await _dio.get(
        'events/$eventId/in-kind-proposals/',
        queryParameters: {'status': status},
      );
      final list = res.data as List<dynamic>;
      return list
          .map((j) => InKindProposalModel.fromJson(j as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Récupère la dernière proposition en nature de l'utilisateur courant pour un événement.
  Future<InKindProposalModel?> getMyInKindProposal(String eventId) async {
    try {
      final res = await _dio.get('events/$eventId/in-kind-proposals/mine/');
      return InKindProposalModel.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      throw ApiException.fromDioException(e);
    }
  }

  /// Soumet une proposition libre de contribution en nature à l'organisateur.
  Future<InKindProposalModel> submitInKindProposal(
    String eventId, {
    required String title,
    String? description,
    String emoji = '🎁',
  }) async {
    try {
      final res = await _dio.post(
        'events/$eventId/in-kind-proposals/',
        data: {
          'title': title,
          if (description != null && description.isNotEmpty)
            'description': description,
          'emoji': emoji,
        },
      );
      return InKindProposalModel.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Retire la proposition en nature en attente de l'utilisateur courant.
  Future<void> withdrawInKindProposal(String eventId) async {
    try {
      await _dio.delete('events/$eventId/in-kind-proposals/mine/');
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Accepte (avec catégorie éventuelle) ou refuse une proposition en nature.
  Future<InKindProposalModel> respondInKindProposal(
    String eventId,
    String proposalId, {
    required bool accept,
    String? ticketCategoryId,
    String? rejectionReason,
  }) async {
    try {
      final res = await _dio.patch(
        'events/$eventId/in-kind-proposals/$proposalId/respond/',
        data: {
          'accept': accept,
          if (ticketCategoryId != null && ticketCategoryId.isNotEmpty)
            'ticket_category_id': ticketCategoryId,
          if (rejectionReason != null && rejectionReason.isNotEmpty)
            'rejection_reason': rejectionReason,
        },
      );
      return InKindProposalModel.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }
}
