import 'package:dartvel_contact/dartvel_client/dartvel_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the contact page draws its form', (WidgetTester tester) async {
    await tester.pumpWidget(createDartvelApp());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Get in touch'), findsOneWidget);
    expect(find.text('Send message'), findsOneWidget);
  });

  testWidgets('sending it empty puts each problem next to its field', (WidgetTester tester) async {
    await tester.pumpWidget(createDartvelApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Send message'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your name.'), findsOneWidget);
    expect(find.text('Enter an email address like name@example.com.'), findsOneWidget);
    expect(find.text('Write your message.'), findsOneWidget);
  });
}
