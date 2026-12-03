import 'package:flutter_test/flutter_test.dart';

import 'package:udit_chat/main.dart';

void main() {
  testWidgets('La app arranca en la pantalla del nombre', (WidgetTester tester) async {
    await tester.pumpWidget(const UditChatApp());

    expect(find.text('¿Cómo te llamas?'), findsOneWidget);
    expect(find.text('Entrar al chat'), findsOneWidget);
  });
}
