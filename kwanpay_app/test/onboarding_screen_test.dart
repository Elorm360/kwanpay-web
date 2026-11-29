import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/features/onboarding/onboarding_data.dart';
import 'package:kwanpay_app/features/onboarding/onboarding_screen.dart';

Future<void> _frames(WidgetTester tester, Duration total) async {
  for (var waited = Duration.zero; waited < total; waited += const Duration(milliseconds: 50)) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  for (final size in const [Size(390, 844), Size(360, 640)]) {
    testWidgets('welcome fits ${size.width.toInt()}x${size.height.toInt()}, keeps both actions, moves through slides',
        (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(const MaterialApp(home: OnboardingScreen()));
      await tester.pump();

      expect(find.text('Create account'), findsOneWidget);
      expect(find.text('I already have an account'), findsOneWidget);
      expect(find.text(onboardingPages[0].title), findsOneWidget);

      // Slides advance on their own after five seconds.
      await _frames(tester, const Duration(milliseconds: 5800));
      expect(find.text(onboardingPages[1].title), findsOneWidget);

      // Swiping works too.
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
      await _frames(tester, const Duration(milliseconds: 800));
      expect(find.text(onboardingPages[2].title), findsOneWidget);
      expect(find.text('Create account'), findsOneWidget);
    });
  }
}
