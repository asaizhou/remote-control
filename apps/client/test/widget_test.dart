// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';

import 'package:client/app/remote_control_app.dart';

void main() {
  testWidgets('shows remote control title', (WidgetTester tester) async {
    await tester.pumpWidget(const RemoteControlApp());

    expect(find.text('Remote Control'), findsOneWidget);
    expect(find.text('本机设备码'), findsOneWidget);
  });
}
