import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trackparty/core/models/friends_going.dart';
import 'package:trackparty/widgets/friends_going_row.dart';

FriendsGoing _fg(int count, List<String> names) => FriendsGoing.fromJson({
      'count': count,
      'friends': [for (var i = 0; i < names.length; i++) {'id': 'u$i', 'display_name': names[i]}],
    });

void main() {
  test('libellés', () {
    expect(FriendsGoing.fromJson(null).isEmpty, isTrue);
    expect(_fg(1, ['Koffi Kouassi']).label, 'Koffi y va');
    expect(_fg(2, ['Koffi', 'Awa Traoré']).label, 'Koffi et Awa y vont');
    expect(_fg(3, ['Koffi', 'Awa', 'Yao']).label, 'Koffi et 2 amis y vont');
    expect(_fg(9, ['Koffi', 'Awa', 'Yao']).label, 'Koffi et 8 amis y vont');
  });

  testWidgets('rangée : rien si vide, pas de débordement si étroit', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          FriendsGoingRow(data: FriendsGoing.empty),
          SizedBox(
            width: 120,
            child: FriendsGoingRow(data: _fg(12, ['Jean-Baptiste', 'Awa', 'Yao'])),
          ),
        ]),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.text('Jean-Baptiste et 11 amis y vont'), findsOneWidget);
  });
}
