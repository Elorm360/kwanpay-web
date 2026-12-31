import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/primary_button.dart';

/// Full-screen camera that returns the first QR code it reads.
class QrScannerScreen extends StatefulWidget {
  /// Returned when they'd rather type a code.
  static const typeInstead = 'type-instead';

  final String hint;

  /// Offers "Type a code instead", which returns [typeInstead].
  final bool canType;

  const QrScannerScreen({
    super.key,
    this.hint = "Point the camera at the business's KwanPay QR code",
    this.canType = false,
  });

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('Scan to pay')),
      bottomNavigationBar: !widget.canType
          ? null
          : SafeArea(
              child: TextButton(
                onPressed: () => Navigator.pop(context, QrScannerScreen.typeInstead),
                style: TextButton.styleFrom(minimumSize: const Size.fromHeight(64), foregroundColor: Colors.white),
                child: const Text('Type a code instead', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ),
            ),
      body: Stack(
        children: [
          MobileScanner(
            errorBuilder: (context, error) => ScannerProblem(error),
            overlayBuilder: (context, _) => Align(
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
        ],
      ),
    );
  }
}

/// Says why the camera isn't showing, and how to carry on without it.
class ScannerProblem extends StatelessWidget {
  final MobileScannerException error;

  const ScannerProblem(this.error, {super.key});

  @override
  Widget build(BuildContext context) {
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography_outlined, color: Colors.white, size: 48),
              const SizedBox(height: AppSpacing.md),
              Text(
                denied ? "KwanPay can't use the camera" : "The camera didn't open",
                textAlign: TextAlign.center,
                style: AppTextStyles.title.copyWith(color: Colors.white),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                denied
                    ? 'Allow the camera for KwanPay in your phone settings, then try again. '
                          'You can also go back and type the tag or code.'
                    : 'Close other apps that use the camera and try again. '
                          'You can also go back and type the tag or code.',
                textAlign: TextAlign.center,
                style: AppTextStyles.body.copyWith(color: Colors.white70),
              ),
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(text: 'Go back', onPressed: () => Navigator.pop(context)),
            ],
          ),
        ),
      ),
    );
  }
}
