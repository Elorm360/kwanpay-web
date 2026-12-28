import 'package:flutter/material.dart';

/// Keeps the app phone-shaped when the web app is opened on a wide screen.
class PhoneWidth extends StatelessWidget {
  static const maxWidth = 480.0;

  final Widget child;

  const PhoneWidth({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.size.width <= maxWidth) return child;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: SizedBox(
          width: maxWidth,
          child: ClipRect(
            child: MediaQuery(
              data: media.copyWith(size: Size(maxWidth, media.size.height)),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
