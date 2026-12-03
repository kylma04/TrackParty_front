import 'package:flutter/material.dart';

import '../core/models/friends_going.dart';
import '../theme/theme_ext.dart';
import 'tp_avatar.dart';

/// Avatars superposés + « Koffi et 2 amis y vont ». Rien si aucun ami.
class FriendsGoingRow extends StatelessWidget {
  final FriendsGoing data;
  final double avatarSize;
  final double fontSize;
  final Color? color;

  const FriendsGoingRow({
    super.key,
    required this.data,
    this.avatarSize = 20,
    this.fontSize = 11,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) return const SizedBox.shrink();
    final faces = data.friends.take(3).toList();
    final overlap = avatarSize * 0.62;
    return Semantics(
      label: data.label,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: avatarSize + overlap * (faces.length - 1),
            height: avatarSize,
            child: Stack(
              children: [
                for (var i = 0; i < faces.length; i++)
                  Positioned(
                    left: overlap * i,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: context.tpCard, width: 1.5),
                      ),
                      child: TpAvatar(
                        name: faces[i].displayName,
                        imageUrl: faces[i].avatarUrl,
                        size: avatarSize - 3,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              data.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: FontWeight.w800,
                color: color ?? context.tpInk,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
