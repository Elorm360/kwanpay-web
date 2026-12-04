import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/services/auth_service.dart';
import 'package:kwanpay_app/features/auth/widgets/otp_code_field.dart';

void main() {
  testWidgets('code box takes 6 digits and submits on the 6th', (tester) async {
    final controller = TextEditingController();
    final submitted = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: OtpCodeField(controller: controller, onCompleted: submitted.add)),
    ));

    expect(AuthService.emailCodeLength, 6);
    expect(find.text('000000'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '12345');
    expect(submitted, isEmpty);

    await tester.enterText(find.byType(TextField), '123456');
    expect(submitted, ['123456']);

    await tester.enterText(find.byType(TextField), '12345678');
    expect(controller.text, '123456');
  });
}
