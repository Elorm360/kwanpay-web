import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kwanpay_app/core/utils/transaction_reference.dart';

void main() {
  test('every payment gets its own reference', () {
    final references = {for (var i = 0; i < 500; i++) newTransactionReference()};
    expect(references, hasLength(500));
    expect(references, everyElement(matches(RegExp(r'^KWP-TXN-[0-9A-Z]+-[0-9A-Z]+$'))));
  });

  // These tests run outside a browser, where the web app would fail: there,
  // shifting by 32 or more gives a wrong number.
  test('nothing shifts a number further than a browser can', () {
    final tooFar = RegExp(r'<<\s*(3[2-9]|[4-9]\d)\b');
    final found = [
      for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
        for (final line in file.readAsLinesSync())
          if (!line.trim().startsWith('//') && tooFar.hasMatch(line)) '${file.path}: $line',
    ];
    expect(found, isEmpty);
  });
}
