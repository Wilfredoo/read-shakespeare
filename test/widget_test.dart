import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:read_shakespeare_app/main.dart';
import 'package:read_shakespeare_app/providers/book_provider.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const ReadShakespeareApp());

    // Verify that the app loads with the correct title
    expect(find.text('Read Shakespeare'), findsOneWidget);
    expect(find.text('No books yet'), findsOneWidget);
  });
}
