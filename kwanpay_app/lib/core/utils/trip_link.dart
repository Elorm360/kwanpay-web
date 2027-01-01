import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';

final _code = RegExp(r'^[A-HJ-NP-Z2-9]{10}$');

/// What a business shares. Opens the app on Android phones that have it, and
/// a web page showing the trip everywhere else.
String tripLink(String code) => 'https://www.kwanpay.app/t/$code';

/// The trip in a link, or null: a shared link, or the web app's own address
/// after "Pay with KwanPay" on that page.
String? tripCode(Uri uri) {
  final host = uri.host;
  var code = '';
  if (host == 'www.kwanpay.app' || host == 'kwanpay.app') {
    final parts = uri.pathSegments;
    if (parts.length == 2 && parts.first == 't') code = parts.last.toUpperCase();
  } else if (host == 'app.kwanpay.app' || (kDebugMode && host == 'localhost')) {
    code = (uri.queryParameters['trip'] ?? '').toUpperCase();
  }
  return _code.hasMatch(code) ? code : null;
}

/// A trip link that was tapped and hasn't been shown yet. It waits here
/// through sign-in, until Home is ready to open it.
final tappedTrip = ValueNotifier<String?>(null);

Future<void> listenForTripLinks() async {
  void take(Uri? uri) {
    final code = uri == null ? null : tripCode(uri);
    if (code != null) tappedTrip.value = code;
  }

  if (kIsWeb) return take(Uri.base);
  if (defaultTargetPlatform != TargetPlatform.android) return;
  try {
    AppLinks().uriLinkStream.listen(take, onError: (_) {});
    take(await AppLinks().getInitialLink());
  } catch (_) {
    // The app still opens, just not at the trip.
  }
}
