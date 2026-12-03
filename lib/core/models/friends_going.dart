/// « 3 amis y vont » : contacts (conversation privée) qui participent à un
/// événement public ET ont accepté de partager leurs participations.
class FriendGoing {
  final String id;
  final String displayName;
  final String? avatarUrl;

  const FriendGoing({required this.id, required this.displayName, this.avatarUrl});

  factory FriendGoing.fromJson(Map<String, dynamic> j) => FriendGoing(
        id: j['id'] as String,
        displayName: (j['display_name'] as String?) ?? '',
        avatarUrl: j['avatar_url'] as String?,
      );
}

class FriendsGoing {
  /// Nombre total de contacts participants (peut dépasser les visages affichés).
  final int count;
  /// Jusqu'à 3 visages.
  final List<FriendGoing> friends;

  const FriendsGoing({required this.count, required this.friends});

  static const empty = FriendsGoing(count: 0, friends: []);

  bool get isEmpty => count == 0;

  factory FriendsGoing.fromJson(Map<String, dynamic>? j) {
    if (j == null) return empty;
    return FriendsGoing(
      count: (j['count'] as num?)?.toInt() ?? 0,
      friends: (j['friends'] as List<dynamic>? ?? [])
          .map((e) => FriendGoing.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  /// « Koffi y va », « Koffi et Awa y vont », « Koffi et 3 amis y vont ».
  String get label {
    if (count == 0 || friends.isEmpty) return '';
    final first = friends.first.displayName.split(' ').first;
    if (count == 1) return '$first y va';
    if (count == 2 && friends.length >= 2) {
      return '$first et ${friends[1].displayName.split(' ').first} y vont';
    }
    final others = count - 1;
    return '$first et $others ami${others > 1 ? 's' : ''} y vont';
  }
}
