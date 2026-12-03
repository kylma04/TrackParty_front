import 'friends_going.dart';
import 'user_model.dart';

class ContributionItemModel {
  final String id;
  final String name;
  final String emoji;
  final int quantityTotal;
  final int quantityTaken;
  final int quantityRemaining;
  final bool isAvailable;
  final String? categoryName; // catégorie obtenue via cette option (mode catégorie)

  const ContributionItemModel({
    required this.id,
    required this.name,
    required this.emoji,
    required this.quantityTotal,
    required this.quantityTaken,
    required this.quantityRemaining,
    required this.isAvailable,
    this.categoryName,
  });

  factory ContributionItemModel.fromJson(Map<String, dynamic> j) =>
      ContributionItemModel(
        id: j['id'] as String,
        name: j['name'] as String,
        emoji: (j['emoji'] as String?) ?? '',
        quantityTotal: j['quantity_total'] as int,
        quantityTaken: j['quantity_taken'] as int,
        quantityRemaining: j['quantity_remaining'] as int,
        isAvailable: j['is_available'] as bool,
        categoryName: (j['ticket_category'] as Map<String, dynamic>?)?['name'] as String?,
      );
}

/// Catégorie de billet d'un événement payant (vue publique).
class TicketCategoryModel {
  final String id;
  final String name;
  final int price;
  final List<String> advantages;
  final String description;
  final String color; // hex (#RRGGBB) ou vide
  final int order;
  final bool onSale;
  final int? remaining; // null si illimité OU masqué par le promoteur
  final bool isSoldOut;
  final bool isLowStock;

  const TicketCategoryModel({
    required this.id,
    required this.name,
    required this.price,
    this.advantages = const [],
    this.description = '',
    this.color = '',
    this.order = 0,
    this.onSale = true,
    this.remaining,
    this.isSoldOut = false,
    this.isLowStock = false,
  });

  factory TicketCategoryModel.fromJson(Map<String, dynamic> j) =>
      TicketCategoryModel(
        id: j['id'].toString(),
        name: j['name'] as String? ?? '',
        price: (j['price'] as num?)?.toInt() ?? 0,
        advantages: (j['advantages'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        description: j['description'] as String? ?? '',
        color: j['color'] as String? ?? '',
        order: (j['order'] as num?)?.toInt() ?? 0,
        onSale: j['on_sale'] as bool? ?? true,
        remaining: (j['remaining'] as num?)?.toInt(),
        isSoldOut: j['is_sold_out'] as bool? ?? false,
        isLowStock: j['is_low_stock'] as bool? ?? false,
      );
}

class CoOrganizerUser {
  final String id;
  final String displayName;
  final String? avatarUrl;

  const CoOrganizerUser({
    required this.id,
    required this.displayName,
    this.avatarUrl,
  });

  factory CoOrganizerUser.fromJson(Map<String, dynamic> j) => CoOrganizerUser(
        id: j['id'] as String,
        displayName: (j['display_name'] as String?) ?? '',
        avatarUrl: j['avatar_url'] as String?,
      );
}

class UserParticipation {
  final String id;
  final String status;
  final String? contributionItemId;
  final bool isInKind;

  const UserParticipation({
    required this.id,
    required this.status,
    this.contributionItemId,
    this.isInKind = false,
  });

  factory UserParticipation.fromJson(Map<String, dynamic> j) =>
      UserParticipation(
        id: j['id'] as String,
        status: j['status'] as String,
        contributionItemId: j['contribution_item_id'] as String?,
        isInKind: (j['is_in_kind'] as bool?) ?? false,
      );
}

class EventModel {
  final String id;
  final String title;
  final String? description;
  final String category;
  final String? customCategoryLabel;
  final String? customCategoryEmoji;
  final String? coverImageUrl;
  final DateTime startAt;
  final DateTime? endAt;
  final double? latitude;
  final double? longitude;
  final String addressLabel;
  final String city;
  final String quartier;
  final String visibility;
  final String status;
  final String contributionType;
  final double? contributionAmount;
  final int? maxParticipants;
  final int? minAge;
  final int participantsCount;
  final double avgRating;
  final String organizerId;
  final String organizerName;
  final String? organizerAvatarUrl;
  final bool organizerIsPromoter;
  final bool organizerIsFollowing;
  final String? organizerBadgeLevel; // bronze | silver | gold (popup)
  final bool organizerIsPro;
  final int? priceFrom; // prix de départ (null = gratuit) — popup
  final bool isPast;
  final bool isFull;
  final bool isParticipating;
  final bool isWaitlisted;
  final int? waitlistPosition;
  final bool canScan;
  final bool isCoOrganizer;
  final bool isSaved;
  final bool isSponsored;
  final List<CoOrganizerUser> coOrganizers;
  final UserModel? organizer;
  final List<ContributionItemModel> contributionItems;
  final bool allowInKindProposals;
  final InKindProposalModel? myInKindProposal;
  final List<TicketCategoryModel> ticketCategories;
  final UserParticipation? userParticipation;
  final bool showPrivateEventPublicly;
  final bool showTicketCounts;
  final int? maxTicketsPerUserPerEvent;
  // Event privé : accompagnants par invité (réglage orga), accordés à moi, quota consommé.
  final int privateGuestsPerPerson;
  final int myGuestAllowance;
  /// « 3 amis y vont » (détail uniquement ; vide dans les listes).
  final FriendsGoing friendsGoing;
  final int? myTicketQuotaUsed;
  final int myTicketsCount;
  final int resaleListingsCount;
  final String? chatRoomId;
  final bool isLocked;
  final String? myJoinRequestStatus; // null | 'pending' | 'accepted' | 'rejected'
  final DateTime? createdAt;

  const EventModel({
    required this.id,
    required this.title,
    this.description,
    required this.category,
    this.customCategoryLabel,
    this.customCategoryEmoji,
    this.coverImageUrl,
    required this.startAt,
    this.endAt,
    this.latitude,
    this.longitude,
    required this.addressLabel,
    required this.city,
    required this.quartier,
    required this.visibility,
    required this.status,
    required this.contributionType,
    this.contributionAmount,
    this.maxParticipants,
    this.minAge,
    required this.participantsCount,
    required this.avgRating,
    required this.organizerId,
    required this.organizerName,
    this.organizerAvatarUrl,
    required this.organizerIsPromoter,
    this.organizerIsFollowing = false,
    this.organizerBadgeLevel,
    this.organizerIsPro = false,
    this.priceFrom,
    required this.isPast,
    required this.isFull,
    required this.isParticipating,
    this.isWaitlisted = false,
    this.waitlistPosition,
    this.canScan = false,
    this.isCoOrganizer = false,
    this.isSaved = false,
    this.isSponsored = false,
    this.coOrganizers = const [],
    this.organizer,
    this.contributionItems = const [],
    this.allowInKindProposals = false,
    this.myInKindProposal,
    this.ticketCategories = const [],
    this.userParticipation,
    this.showPrivateEventPublicly = false,
    this.showTicketCounts = false,
    this.maxTicketsPerUserPerEvent = 5,
    this.privateGuestsPerPerson = 0,
    this.myGuestAllowance = 0,
    this.friendsGoing = FriendsGoing.empty,
    this.myTicketQuotaUsed,
    this.myTicketsCount = 0,
    this.resaleListingsCount = 0,
    this.chatRoomId,
    this.isLocked = false,
    this.myJoinRequestStatus,
    this.createdAt,
  });

  factory EventModel.fromJson(Map<String, dynamic> j) => EventModel(
        id: j['id'] as String,
        title: j['title'] as String,
        description: j['description'] as String?,
        category: j['category'] as String,
        customCategoryLabel: j['custom_category_label'] as String?,
        customCategoryEmoji: j['custom_category_emoji'] as String?,
        coverImageUrl: j['cover_image_url'] as String?,
        startAt: DateTime.parse(j['start_at'] as String),
        endAt: j['end_at'] != null ? DateTime.parse(j['end_at'] as String) : null,
        latitude: (j['latitude'] as num?)?.toDouble(),
        longitude: (j['longitude'] as num?)?.toDouble(),
        addressLabel: (j['address_label'] as String?) ?? '',
        city: (j['city'] as String?) ?? '',
        quartier: (j['quartier'] as String?) ?? '',
        visibility: j['visibility'] as String,
        status: j['status'] as String,
        contributionType: j['contribution_type'] as String,
        contributionAmount: (j['contribution_amount'] as num?)?.toDouble(),
        maxParticipants: j['max_participants'] as int?,
        minAge: j['min_age'] as int?,
        participantsCount: j['participants_count'] as int,
        avgRating: (j['avg_rating'] as num?)?.toDouble() ?? 0.0,
        organizerId: j['organizer_id'] as String,
        organizerName: j['organizer_name'] as String,
        organizerAvatarUrl: j['organizer_avatar_url'] as String?,
        organizerIsPromoter: j['organizer_is_promoter'] as bool,
        organizerBadgeLevel: j['organizer_badge_level'] as String?,
        organizerIsPro: j['organizer_is_pro'] as bool? ?? false,
        priceFrom: (j['price_from'] as num?)?.toInt(),
        organizerIsFollowing: j['organizer_is_following'] as bool? ?? false,
        isPast: j['is_past'] as bool,
        isFull: j['is_full'] as bool,
        isParticipating: j['is_participating'] as bool,
        isWaitlisted: j['is_waitlisted'] as bool? ?? false,
        waitlistPosition: j['waitlist_position'] as int?,
        canScan: j['can_scan'] as bool? ?? false,
        isCoOrganizer: j['is_co_organizer'] as bool? ?? false,
        isSaved: j['is_saved'] as bool? ?? false,
        isSponsored: j['is_sponsored'] as bool? ?? false,
        showPrivateEventPublicly:
          j['show_private_event_publicly'] as bool? ?? false,
        showTicketCounts: j['show_ticket_counts'] as bool? ?? false,
        maxTicketsPerUserPerEvent: (j['max_tickets_per_user_per_event'] as num?)?.toInt(),
        privateGuestsPerPerson: (j['private_guests_per_person'] as num?)?.toInt() ?? 0,
        myGuestAllowance: (j['my_guest_allowance'] as num?)?.toInt() ?? 0,
        friendsGoing: FriendsGoing.fromJson(j['friends_going'] as Map<String, dynamic>?),
        myTicketQuotaUsed: (j['my_ticket_quota_used'] as num?)?.toInt(),
        myTicketsCount: (j['my_tickets_count'] as num?)?.toInt() ?? 0,
        resaleListingsCount: (j['resale_listings_count'] as num?)?.toInt() ?? 0,
        chatRoomId: j['chat_room_id'] as String?,

        isLocked:
          j['is_locked'] as bool? ?? false,
        myJoinRequestStatus: j['my_join_request_status'] as String?,
        coOrganizers: (j['co_organizers'] as List<dynamic>?)
                ?.map((e) => CoOrganizerUser.fromJson(e as Map<String, dynamic>))
                .toList() ??
            [],
          
        organizer: j['organizer'] != null
            ? UserModel.fromJson(j['organizer'] as Map<String, dynamic>)
            : null,
        contributionItems: (j['contribution_items'] as List<dynamic>?)
                ?.map((e) => ContributionItemModel.fromJson(e as Map<String, dynamic>))
                .toList() ??
            [],
        allowInKindProposals: j['allow_in_kind_proposals'] as bool? ?? false,
        myInKindProposal: j['my_in_kind_proposal'] != null
            ? InKindProposalModel.fromJson(
                j['my_in_kind_proposal'] as Map<String, dynamic>,
              )
            : null,
        ticketCategories: (j['ticket_categories'] as List<dynamic>?)
                ?.map((e) => TicketCategoryModel.fromJson(e as Map<String, dynamic>))
                .toList() ??
            [],
        userParticipation: j['user_participation'] != null
            ? UserParticipation.fromJson(j['user_participation'] as Map<String, dynamic>)
            : null,
        createdAt: j['created_at'] != null
            ? DateTime.parse(j['created_at'] as String)
            : null,
      );

  /// Emoji à afficher pour cette catégorie (priorité au custom)
  String get displayEmoji {
    if (category == 'autre' && customCategoryEmoji != null && customCategoryEmoji!.isNotEmpty) {
      return customCategoryEmoji!;
    }
    const emojis = {
      'musique': '🎵', 'soiree': '🎉', 'cuisine': '🍽',
      'sport': '⚽', 'art': '🎨', 'plage': '🏖',
    };
    return emojis[category] ?? '✨';
  }

  /// Label à afficher pour cette catégorie (priorité au custom)
  String get displayCategoryName {
    if (category == 'autre' && customCategoryLabel != null && customCategoryLabel!.isNotEmpty) {
      return customCategoryLabel!;
    }
    const labels = {
      'musique': 'Musique', 'soiree': 'Soirée', 'cuisine': 'Cuisine',
      'sport': 'Sport', 'art': 'Art', 'plage': 'Plage', 'autre': 'Autre',
    };
    return labels[category] ?? category;
  }

  bool get isCustomCategory =>
      category == 'autre' &&
      customCategoryLabel != null &&
      customCategoryLabel!.isNotEmpty;

  EventModel copyWith({
    bool? isParticipating,
    int? participantsCount,
    UserParticipation? userParticipation,
    bool? allowInKindProposals,
    InKindProposalModel? myInKindProposal,
    bool clearMyInKindProposal = false,
    bool? isFull,
    bool? isWaitlisted,
    int? waitlistPosition,
    String? myJoinRequestStatus,
    String? chatRoomId,
    bool? isSaved,
  }) => EventModel(
        id: id,
        title: title,
        description: description,
        category: category,
        coverImageUrl: coverImageUrl,
        startAt: startAt,
        endAt: endAt,
        latitude: latitude,
        longitude: longitude,
        addressLabel: addressLabel,
        city: city,
        quartier: quartier,
        visibility: visibility,
        status: status,
        contributionType: contributionType,
        contributionAmount: contributionAmount,
        maxParticipants: maxParticipants,
        minAge: minAge,
        participantsCount: participantsCount ?? this.participantsCount,
        avgRating: avgRating,
        organizerId: organizerId,
        organizerName: organizerName,
        organizerAvatarUrl: organizerAvatarUrl,
        organizerIsPromoter: organizerIsPromoter,
        organizerBadgeLevel: organizerBadgeLevel,
        organizerIsPro: organizerIsPro,
        priceFrom: priceFrom,
        isPast: isPast,
        isFull: isFull ?? this.isFull,
        isParticipating: isParticipating ?? this.isParticipating,
        isWaitlisted: isWaitlisted ?? this.isWaitlisted,
        waitlistPosition: waitlistPosition ?? this.waitlistPosition,
        isSaved: isSaved ?? this.isSaved,
        isSponsored: isSponsored,
        canScan: canScan,
        isCoOrganizer: isCoOrganizer,
        coOrganizers: coOrganizers,
        organizer: organizer,
        contributionItems: contributionItems,
        allowInKindProposals: allowInKindProposals ?? this.allowInKindProposals,
        myInKindProposal: clearMyInKindProposal
            ? null
            : (myInKindProposal ?? this.myInKindProposal),
        ticketCategories: ticketCategories,
        userParticipation: userParticipation ?? this.userParticipation,
        showPrivateEventPublicly: showPrivateEventPublicly,
        showTicketCounts: showTicketCounts,
        maxTicketsPerUserPerEvent: maxTicketsPerUserPerEvent,
        privateGuestsPerPerson: privateGuestsPerPerson,
        myGuestAllowance: myGuestAllowance,
        friendsGoing: friendsGoing,
        myTicketQuotaUsed: myTicketQuotaUsed,
        myTicketsCount: myTicketsCount,
        resaleListingsCount: resaleListingsCount,
        chatRoomId: chatRoomId ?? this.chatRoomId,
        isLocked: isLocked,
        myJoinRequestStatus: myJoinRequestStatus ?? this.myJoinRequestStatus,
        createdAt: createdAt,
      );
}

class ParticipantModel {
  final String id;
  final String status;
  final String registeredAt;
  final String userId;
  final String userName;
  final String? userAvatarUrl;
  final String? contributionItemId;
  final String? contributionItemName;
  final String? contributionItemEmoji;
  final bool isInKind;
  final String? inKindSource;
  final int quantity;

  const ParticipantModel({
    required this.id,
    required this.status,
    required this.registeredAt,
    required this.userId,
    required this.userName,
    this.userAvatarUrl,
    this.contributionItemId,
    this.contributionItemName,
    this.contributionItemEmoji,
    this.isInKind = false,
    this.inKindSource,
    this.quantity = 1,
  });

  bool get isPending => status == 'pending';
  bool get isConfirmed => status == 'confirmed';

  factory ParticipantModel.fromJson(Map<String, dynamic> j) => ParticipantModel(
        id: j['id'] as String,
        status: j['status'] as String,
        registeredAt: j['registered_at'] as String,
        userId: j['user_id'] as String,
        userName: j['user_name'] as String,
        userAvatarUrl: j['user_avatar_url'] as String?,
        contributionItemId: j['contribution_item_id'] as String?,
        contributionItemName: j['contribution_item_name'] as String?,
        contributionItemEmoji: j['contribution_item_emoji'] as String?,
        isInKind: j['is_in_kind'] as bool? ?? (j['contribution_item_id'] != null),
        inKindSource: j['in_kind_source'] as String?,
        quantity: (j['quantity'] as int?) ?? 1,
      );
}


class PaginatedEvents {
  final int count;
  final String? next;
  final String? previous;
  final List<EventModel> results;

  const PaginatedEvents({
    required this.count,
    this.next,
    this.previous,
    required this.results,
  });

  factory PaginatedEvents.fromJson(Map<String, dynamic> j) => PaginatedEvents(
        count: j['count'] as int,
        next: j['next'] as String?,
        previous: j['previous'] as String?,
        results: (j['results'] as List<dynamic>)
            .map((e) => EventModel.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

// ── Statistiques événement (dashboard organisateur) ───────────────────────────

class EventStats {
  final int participantsCount;
  final int? maxParticipants;
  final int checkinsCount;
  final int waitlistCount;
  final int staffCount;
  final int coOrganizersCount;
  final double avgRating;
  final int reviewsCount;
  final String contributionType;
  final double? contributionAmount;
  final String status;
  final String title;
  final int pendingInKindProposalsCount;
  final bool isPrivate;
  final int pendingTransferRequestsCount;
  final int openResaleListingsCount;

  const EventStats({
    required this.participantsCount,
    this.maxParticipants,
    required this.checkinsCount,
    required this.waitlistCount,
    required this.staffCount,
    required this.coOrganizersCount,
    required this.avgRating,
    required this.reviewsCount,
    required this.contributionType,
    this.contributionAmount,
    required this.status,
    required this.title,
    this.pendingInKindProposalsCount = 0,
    this.isPrivate = false,
    this.pendingTransferRequestsCount = 0,
    this.openResaleListingsCount = 0,
  });

  factory EventStats.fromJson(Map<String, dynamic> j) => EventStats(
        participantsCount:  j['participants_count'] as int,
        maxParticipants:    j['max_participants'] as int?,
        checkinsCount:      j['checkins_count'] as int,
        waitlistCount:      j['waitlist_count'] as int,
        staffCount:         j['staff_count'] as int,
        coOrganizersCount:  j['co_organizers_count'] as int,
        avgRating:          (j['avg_rating'] as num).toDouble(),
        reviewsCount:       j['reviews_count'] as int,
        contributionType:   j['contribution_type'] as String,
        contributionAmount: (j['contribution_amount'] as num?)?.toDouble(),
        status:             j['status'] as String,
        title:              j['title'] as String,
        pendingInKindProposalsCount:
            (j['pending_in_kind_proposals_count'] as int?) ?? 0,
        isPrivate: j['is_private'] as bool? ?? false,
        pendingTransferRequestsCount:
            (j['pending_transfer_requests_count'] as int?) ?? 0,
        openResaleListingsCount: (j['open_resale_listings_count'] as int?) ?? 0,
      );

  double get fillRate => maxParticipants != null && maxParticipants! > 0
      ? participantsCount / maxParticipants!
      : 0;

  double get checkinRate => participantsCount > 0
      ? checkinsCount / participantsCount
      : 0;
}

class PrivateJoinRequestModel {
  final String id;
  final String eventId;
  final String eventTitle;
  final String userId;
  final String userName;
  final String? userAvatarUrl;
  final String status;
  final DateTime createdAt;
  final DateTime? reviewedAt;
  final int guestsRequested;
  final int guestsAllowed;

  const PrivateJoinRequestModel({
    required this.id,
    required this.eventId,
    required this.eventTitle,
    required this.userId,
    required this.userName,
    this.userAvatarUrl,
    required this.status,
    required this.createdAt,
    this.reviewedAt,
    this.guestsRequested = 0,
    this.guestsAllowed = 0,
  });

  factory PrivateJoinRequestModel.fromJson(Map<String, dynamic> j) {
    return PrivateJoinRequestModel(
      guestsRequested: (j['guests_requested'] as num?)?.toInt() ?? 0,
      guestsAllowed: (j['guests_allowed'] as num?)?.toInt() ?? 0,
      id: j['id'] as String,
      eventId: j['event_id'] as String,
      eventTitle: j['event_title'] as String,
      userId: j['user_id'] as String,
      userName: j['user_name'] as String,
      userAvatarUrl: j['user_avatar_url'] as String?,
      status: j['status'] as String,
      createdAt: DateTime.parse(j['created_at'] as String),
      reviewedAt: j['reviewed_at'] != null
          ? DateTime.parse(j['reviewed_at'] as String)
          : null,
    );
  }
}

/// Proposition libre de contribution en nature soumise par un participant.
class InKindProposalModel {
  final String id;
  final String eventId;
  final String eventTitle;
  final String userId;
  final String userName;
  final String? userAvatarUrl;
  final String title;
  final String description;
  final String emoji;
  final String status; // 'pending' | 'accepted' | 'rejected' | 'cancelled'
  final String? ticketCategoryId;
  final String? ticketCategoryName;
  final String? ticketCategoryColor;
  final String? rejectionReason;
  final String? reviewedByName;
  final DateTime? reviewedAt;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const InKindProposalModel({
    required this.id,
    required this.eventId,
    required this.eventTitle,
    required this.userId,
    required this.userName,
    this.userAvatarUrl,
    required this.title,
    this.description = '',
    this.emoji = '🎁',
    required this.status,
    this.ticketCategoryId,
    this.ticketCategoryName,
    this.ticketCategoryColor,
    this.rejectionReason,
    this.reviewedByName,
    this.reviewedAt,
    required this.createdAt,
    this.updatedAt,
  });

  bool get isPending => status == 'pending';
  bool get isAccepted => status == 'accepted';
  bool get isRejected => status == 'rejected';
  bool get isCancelled => status == 'cancelled';

  factory InKindProposalModel.fromJson(Map<String, dynamic> j) =>
      InKindProposalModel(
        id: j['id'] as String,
        eventId: j['event_id'] as String,
        eventTitle: (j['event_title'] as String?) ?? '',
        userId: j['user_id'] as String,
        userName: (j['user_name'] as String?) ?? '',
        userAvatarUrl: j['user_avatar_url'] as String?,
        title: (j['title'] as String?) ?? '',
        description: (j['description'] as String?) ?? '',
        emoji: (j['emoji'] as String?) ?? '🎁',
        status: j['status'] as String,
        ticketCategoryId: j['ticket_category_id'] as String?,
        ticketCategoryName: j['ticket_category_name'] as String?,
        ticketCategoryColor: j['ticket_category_color'] as String?,
        rejectionReason: j['rejection_reason'] as String?,
        reviewedByName: j['reviewed_by_name'] as String?,
        reviewedAt: j['reviewed_at'] != null
            ? DateTime.parse(j['reviewed_at'] as String)
            : null,
        createdAt: DateTime.parse(j['created_at'] as String),
        updatedAt: j['updated_at'] != null
            ? DateTime.parse(j['updated_at'] as String)
            : null,
      );
}
