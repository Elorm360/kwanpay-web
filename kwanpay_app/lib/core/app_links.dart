import 'package:url_launcher/url_launcher.dart';

/// The KwanPay website, where help, contact and legal pages live.
class AppLinks {
  static const site = 'https://kwanpay.vercel.app';
  static const faq = '$site/#faq';
  static const contact = '$site/contact?topic=traveler';
  static const privacy = '$site/privacy';
  static const terms = '$site/terms';
  static const businessSignUp = '$site/business/portal';

  /// Shown in Profile. Keep in step with `version:` in pubspec.yaml.
  static const appVersion = '1.0.0';

  /// Opens [url] in the browser. Returns false if it couldn't be opened.
  static Future<bool> open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}
