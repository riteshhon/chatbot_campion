import 'package:flutter_test/flutter_test.dart';

import 'package:campion_chatbot/main.dart';

void main() {
  testWidgets('App loads chat home', (tester) async {
    await tester.pumpWidget(const CampionChatApp());
    expect(find.textContaining('Pyro-Morph'), findsWidgets);
  });
}
