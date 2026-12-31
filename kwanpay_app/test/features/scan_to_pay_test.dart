import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/features/home/presentation/home_screen.dart';
import 'package:kwanpay_app/features/pay/presentation/pay_request_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'people/fakes.dart';

void main() {
  testWidgets('Scan to pay also lets someone type the code', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(
      () => Supabase.initialize(
        url: 'http://127.0.0.1:1',
        publishableKey: 'test',
        authOptions: const FlutterAuthClientOptions(
          localStorage: EmptyLocalStorage(),
          detectSessionInUri: false,
          autoRefreshToken: false,
        ),
      ),
    );
    await tester.pumpWidget(app(const HomeScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Scan to pay'), findsNothing); // it's inside Send
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scan to pay'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Type a code instead'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PayRequestScreen), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Find payment'), findsOneWidget);
  });
}
