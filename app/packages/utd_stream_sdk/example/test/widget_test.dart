// Smoke test for the example app's home screen.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:utd_stream_sdk_example/main.dart';

void main() {
  testWidgets('home screen renders the credential fields and entry buttons', (tester) async {
    await tester.pumpWidget(const ExampleApp());

    expect(find.widgetWithText(TextField, 'appId'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'token endpoint (your server, e.g. https://api.example.com/utd/token)'), findsOneWidget);
    expect(find.text('Join audio room as host'), findsOneWidget);
    expect(find.text('Voice room (full example) as host'), findsOneWidget);
    // The list grew by three entries: the lower buttons are built only when scrolled to.
    await tester.scrollUntilVisible(find.text('Go live (host)'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Go live (host)'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Start 1:1 video call'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Start 1:1 video call'), findsOneWidget);
  });
}
