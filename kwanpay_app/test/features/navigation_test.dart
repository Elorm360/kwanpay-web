import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/features/business/data/business_provider.dart';
import 'package:kwanpay_app/features/navigation/main_navigation_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'one_wallet_test.dart' show FakeBusiness;
import 'people/fakes.dart';

void main() {
  testWidgets('the clock and battery can be read on every tab', (tester) async {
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
    await tester.pumpWidget(
      app(
        const MainNavigationScreen(),
        overrides: [businessServiceProvider.overrideWithValue(FakeBusiness('approved'))],
      ),
    );
    for (final tab in ['Home', 'Trips', 'Activity', 'Profile']) {
      // A white-on-light style left by the screen before, as the splash does.
      SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text(tab).last);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.dark, reason: tab);
      expect(SystemChrome.latestStyle?.systemNavigationBarIconBrightness, Brightness.dark, reason: tab);
    }
    await tester.pump(const Duration(seconds: 30));
  });
}
