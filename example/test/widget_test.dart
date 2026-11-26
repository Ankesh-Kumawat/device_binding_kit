import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:example/main.dart';

void main() {
  testWidgets('AuthScreen renders signup and login actions', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));

    expect(find.text('Device Binding Kit'), findsOneWidget);
    expect(find.text('Sign Up (Bind Device)'), findsOneWidget);
    expect(find.text('Login (Verify Device)'), findsOneWidget);
  });
}
