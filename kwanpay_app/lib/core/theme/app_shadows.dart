import 'package:flutter/material.dart';

class AppShadows {
  AppShadows._();

  static List<BoxShadow> card = [
    BoxShadow(
      color: Colors.black.withValues(alpha: .04),
      blurRadius: 18,
      offset: const Offset(0, 8),
    ),
  ];

  /// Under the dark card, so it sits above the page.
  static const List<BoxShadow> raised = [
    BoxShadow(color: Color(0x401E2340), blurRadius: 28, offset: Offset(0, 14)),
  ];
}

