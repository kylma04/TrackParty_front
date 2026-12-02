/// Marketplace de revente de billets entre utilisateurs.
///
/// TrackParty ne sert que d'intermédiaire d'information : le paiement se fait
/// HORS application entre l'acheteur et le vendeur, sans commission.
library;

class ResaleUser {
  final String id;
  final String displayName;
  final String? avatarUrl;
  final bool isVerified;

  const ResaleUser({
    required this.id,
    required this.displayName,
    this.avatarUrl,
    this.isVerified = false,
  });

  factory ResaleUser.fromJson(Map<String, dynamic> j) => ResaleUser(
        id: j['id'] as String,
        displayName: (j['display_name'] as String?) ?? 'Utilisateur',
        avatarUrl: j['avatar_url'] as String?,
        isVerified: j['identity_verification_status'] == 'approved',
      );
}

class ResaleEvent {
  final String id;
  final String title;
  final String? cover;
  final DateTime startAt;
  final String city;
  final bool isPrivate;

  const ResaleEvent({
    required this.id,
    required this.title,
    this.cover,
    required this.startAt,
    this.city = '',
    this.isPrivate = false,
  });

  factory ResaleEvent.fromJson(Map<String, dynamic> j) => ResaleEvent(
        id: j['id'] as String,
        title: (j['title'] as String?) ?? '',
        cover: j['cover'] as String?,
        startAt: DateTime.parse(j['start_at'] as String),
        city: (j['city'] as String?) ?? '',
        isPrivate: j['is_private'] as bool? ?? false,
      );
}

class ResaleListingModel {
  final String id;
  /// active | pending_approval | sold | cancelled | closed | suspended
  final String status;
  final int askingPrice;
  final int originalPrice;
  final String note;
  final ResaleEvent event;
  final ResaleUser seller;
  final String? categoryName;
  final String? categoryColor;
  final bool isMine;
  final int? interestsCount;
  final String? myChatRoomId;
  final ResaleUser? buyer;
  final DateTime createdAt;

  const ResaleListingModel({
    required this.id,
    required this.status,
    required this.askingPrice,
    required this.originalPrice,
    required this.note,
    required this.event,
    required this.seller,
    this.categoryName,
    this.categoryColor,
    this.isMine = false,
    this.interestsCount,
    this.myChatRoomId,
    this.buyer,
    required this.createdAt,
  });

  bool get isActive => status == 'active';
  bool get isPendingApproval => status == 'pending_approval';
  bool get isSold => status == 'sold';

  String get statusLabel => switch (status) {
        'active' => 'En vente',
        'pending_approval' => 'En attente du promoteur',
        'sold' => 'Vendu',
        'cancelled' => 'Retiré',
        'closed' => 'Clôturé',
        'suspended' => 'Suspendu',
        _ => status,
      };

  factory ResaleListingModel.fromJson(Map<String, dynamic> j) => ResaleListingModel(
        id: j['id'] as String,
        status: j['status'] as String,
        askingPrice: (j['asking_price'] as num).toInt(),
        originalPrice: (j['original_price'] as num?)?.toInt() ?? 0,
        note: (j['note'] as String?) ?? '',
        event: ResaleEvent.fromJson(j['event'] as Map<String, dynamic>),
        seller: ResaleUser.fromJson(j['seller'] as Map<String, dynamic>),
        categoryName: j['category_name'] as String?,
        categoryColor: j['category_color'] as String?,
        isMine: j['is_mine'] as bool? ?? false,
        interestsCount: (j['interests_count'] as num?)?.toInt(),
        myChatRoomId: j['my_chat_room_id'] as String?,
        buyer: j['buyer'] != null
            ? ResaleUser.fromJson(j['buyer'] as Map<String, dynamic>)
            : null,
        createdAt: DateTime.parse(j['created_at'] as String),
      );
}

class ResaleInterestModel {
  final String id;
  final ResaleUser buyer;
  final String? chatRoomId;
  final DateTime createdAt;

  const ResaleInterestModel({
    required this.id,
    required this.buyer,
    this.chatRoomId,
    required this.createdAt,
  });

  factory ResaleInterestModel.fromJson(Map<String, dynamic> j) => ResaleInterestModel(
        id: j['id'] as String,
        buyer: ResaleUser.fromJson(j['buyer'] as Map<String, dynamic>),
        chatRoomId: j['chat_room_id'] as String?,
        createdAt: DateTime.parse(j['created_at'] as String),
      );
}

/// Transfert d'un billet d'événement privé en attente de validation promoteur.
class TransferRequestModel {
  final String id;
  final String status;
  /// gift | resale
  final String kind;
  final ResaleEvent event;
  final ResaleUser fromUser;
  final ResaleUser toUser;
  final String? categoryName;
  final int? askingPrice;
  final DateTime createdAt;

  const TransferRequestModel({
    required this.id,
    required this.status,
    required this.kind,
    required this.event,
    required this.fromUser,
    required this.toUser,
    this.categoryName,
    this.askingPrice,
    required this.createdAt,
  });

  bool get isResale => kind == 'resale';

  factory TransferRequestModel.fromJson(Map<String, dynamic> j) => TransferRequestModel(
        id: j['id'] as String,
        status: j['status'] as String,
        kind: (j['kind'] as String?) ?? 'gift',
        event: ResaleEvent.fromJson(j['event'] as Map<String, dynamic>),
        fromUser: ResaleUser.fromJson(j['from_user'] as Map<String, dynamic>),
        toUser: ResaleUser.fromJson(j['to_user'] as Map<String, dynamic>),
        categoryName: j['category_name'] as String?,
        askingPrice: (j['asking_price'] as num?)?.toInt(),
        createdAt: DateTime.parse(j['created_at'] as String),
      );
}

/// Résultat d'un transfert direct : immédiat, ou en attente du promoteur
/// (événement privé).
class TransferOutcome {
  final bool pendingApproval;
  const TransferOutcome({required this.pendingApproval});
}
