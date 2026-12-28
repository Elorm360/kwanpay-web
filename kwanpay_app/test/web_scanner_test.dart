import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/widgets/phone_width.dart';
import 'package:kwanpay_app/features/pay/presentation/qr_scanner_screen.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

void main() {
  test("the web app's QR reader is the published one, unchanged", () {
    String hash(String name) =>
        sha256.convert(File('web/scanner/$name').readAsBytesSync()).toString();
    expect(hash('zxing_reader.js'), 'ffd72d59d54082194f7c086b384dcd930bdeb0c5b39fbb13779694e69bb0d344');
    expect(hash('zxing_reader.wasm'), '5003fb4b88c4fbd1fd518a2fd8c8ad365c519e183a08c03a322dddfea3cea84e');
  });

  testWidgets('a refused camera says what to do instead', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: ScannerProblem(MobileScannerException(errorCode: MobileScannerErrorCode.permissionDenied)),
      ),
    ));
    expect(find.text("KwanPay can't use the camera"), findsOneWidget);
    expect(find.textContaining('type the tag or code'), findsOneWidget);
  });

  testWidgets('the web app stays phone-shaped on a wide screen', (tester) async {
    late Size size;
    await tester.pumpWidget(MaterialApp(
      home: PhoneWidth(child: Builder(builder: (context) {
        size = MediaQuery.sizeOf(context);
        return const SizedBox.expand(key: Key('app'));
      })),
    ));
    expect(size.width, PhoneWidth.maxWidth);
    expect(tester.getSize(find.byKey(const Key('app'))).width, PhoneWidth.maxWidth);
  });
}
