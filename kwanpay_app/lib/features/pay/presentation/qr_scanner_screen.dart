import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

/// Full-screen camera that returns the first QR code it reads.
class QrScannerScreen extends StatefulWidget {
  final String hint;

  const QrScannerScreen({super.key, this.hint = "Point the camera at the business's KwanPay QR code"});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('Scan QR code')),
      body: Stack(
        children: [
          MobileScanner(
            onDetect: (capture) {
              if (_done) return;
              for (final code in capture.barcodes) {
                final value = code.rawValue;
                if (value != null && value.isNotEmpty) {
                  _done = true;
                  Navigator.pop(context, value);
                  return;
                }
              }
            },
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Text(
                widget.hint,
                textAlign: TextAlign.center,
                style: AppTextStyles.body.copyWith(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
