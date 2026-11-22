import 'package:url_launcher/url_launcher.dart';

/// Public legal pages. The privacy policy lives on the website; the Terms of
/// Service are bundled in the app (see TermsOfServiceScreen).
abstract final class LegalLinks {
  static const privacyPolicy = 'https://guzomy.com/privacy-policy';

  /// Opens the privacy policy in the external browser. Calls launchUrl
  /// directly: canLaunchUrl returns false on Android 11+ without a `<queries>`
  /// entry for https, which would make the link silently do nothing.
  static Future<void> openPrivacyPolicy() async {
    try {
      await launchUrl(
        Uri.parse(privacyPolicy),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
  }
}
