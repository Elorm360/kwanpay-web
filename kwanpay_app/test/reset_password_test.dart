import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/services/auth_service.dart';
import 'package:kwanpay_app/core/widgets/password_text_field.dart';
import 'package:kwanpay_app/features/auth/presentation/reset_password_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FakeAuth implements AuthService {
  final calls = <String>[];
  bool refuse;

  @override
  bool isSignedIn;

  FakeAuth({this.refuse = false, this.isSignedIn = false});

  @override
  Future<void> acceptResetCode({required String email, required String code}) async => calls.add('code');

  @override
  Future<void> setNewPassword(String newPassword) async {
    calls.add('password');
    if (refuse) throw const AuthException('weak', code: 'weak_password');
  }

  @override
  Future<void> signOut() async => calls.add('sign out');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<void> open(WidgetTester tester, FakeAuth auth) async {
    tester.view.physicalSize = const Size(1170, 2600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: ResetPasswordScreen(email: 'ama@example.com', auth: auth)));
  }

  Future<void> save(WidgetTester tester, String password) async {
    await tester.enterText(find.byType(PasswordTextField).first, password);
    await tester.enterText(find.byType(PasswordTextField).last, password);
    await tester.tap(find.text('Update password'));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('a weak password never uses up the code', (tester) async {
    final auth = FakeAuth();
    await open(tester, auth);
    await tester.enterText(find.byType(TextField).first, '123456');
    await save(tester, 'travel2026');

    expect(auth.calls, isEmpty);
    expect(find.textContaining('still needs: a capital letter; a symbol'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('if the server refuses the password, trying again needs no new code', (tester) async {
    final auth = FakeAuth(refuse: true);
    await open(tester, auth);
    await tester.enterText(find.byType(TextField).first, '123456');
    await save(tester, 'Travel2026!');
    expect(find.text('Code accepted'), findsOneWidget);

    await save(tester, 'Harmattan42?');
    expect(auth.calls, ['code', 'password', 'password']);

    // Leaving now mustn't leave them signed in without a new password.
    await tester.pumpWidget(const SizedBox());
    expect(auth.calls.last, 'sign out');
  });

  testWidgets('someone already signed in stays signed in if they leave', (tester) async {
    final auth = FakeAuth(refuse: true, isSignedIn: true);
    await open(tester, auth);
    await tester.enterText(find.byType(TextField).first, '123456');
    await save(tester, 'Travel2026!');
    await tester.pumpWidget(const SizedBox());
    expect(auth.calls, ['code', 'password']);
  });

  testWidgets('the rules are ticked off while typing', (tester) async {
    await open(tester, FakeAuth());
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
    await tester.enterText(find.byType(PasswordTextField).first, 'Travel2026!');
    await tester.pump();
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(5));
    await tester.pumpWidget(const SizedBox());
  });
}
