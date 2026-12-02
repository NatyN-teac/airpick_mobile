import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import '../utils/app_logger.dart';

/// Thin wrapper over Firebase Analytics so screens and cubits log through one
/// place, with event names kept in one list.
///
/// - Collection is off in debug builds unless built with
///   `--dart-define=ANALYTICS_DEBUG=true`; release, TestFlight and Play
///   builds send data. DebugView also needs `-FIRDebugEnabled` (iOS launch
///   argument) or `adb shell setprop debug.firebase.analytics.app <id>`.
/// - Every call is fire-and-forget and never throws, so analytics can't break
///   a user flow.
/// - Until [init] runs (tests, desktop) every call is a no-op.
/// - Only opaque IDs are sent: never names, emails, phone numbers or message
///   text.
class AppAnalytics {
  AppAnalytics._();

  static FirebaseAnalytics? _analytics;

  /// Opt-in for testing a debug build against DebugView:
  /// `--dart-define=ANALYTICS_DEBUG=true` (plus `-FIRDebugEnabled` on iOS).
  static const _debugCollection = bool.fromEnvironment('ANALYTICS_DEBUG');

  /// Screen shown on the root route ('/'), which swaps between onboarding,
  /// sign-in and the home tabs without a push. Kept current by [rootScreen]
  /// so popping back to '/' logs the right screen.
  static String? _rootScreen;

  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Call once, after `Firebase.initializeApp`.
  static Future<void> init() async {
    if (!_supported) return;
    try {
      final analytics = FirebaseAnalytics.instance;
      await analytics.setAnalyticsCollectionEnabled(
        !kDebugMode || _debugCollection,
      );
      _analytics = analytics;
    } catch (e, st) {
      appLogger.e('[Analytics] init failed', e, st);
    }
  }

  /// Logs a `screen_view` for every named page route (and named sheets),
  /// using `RouteSettings.name`.
  static List<NavigatorObserver> get navigatorObservers {
    final analytics = _analytics;
    if (analytics == null) return const [];
    return [
      FirebaseAnalyticsObserver(
        analytics: analytics,
        nameExtractor: (settings) =>
            settings.name == '/' ? _rootScreen : settings.name,
        routeFilter: (route) =>
            route is PageRoute || route?.settings.name != null,
      ),
    ];
  }

  // ── Screens ───────────────────────────────────────────────────────────────

  /// For views that change without a route push (root screen, home tabs).
  static void rootScreen(String name) {
    if (_rootScreen == name) return;
    _rootScreen = name;
    _run((a) => a.logScreenView(screenName: name));
  }

  // ── User ──────────────────────────────────────────────────────────────────

  /// The backend user ID, or null on sign-out.
  static void setUserId(String? id) => _run(
    (a) => a.setUserId(id: (id == null || id.isEmpty) ? null : id),
  );

  static void login({required String method, required bool isNewUser}) =>
      _run(
        (a) => isNewUser
            ? a.logSignUp(signUpMethod: method)
            : a.logLogin(loginMethod: method),
      );

  // ── Funnel ────────────────────────────────────────────────────────────────

  static void verificationSubmitted() => _log('verification_submitted');
  static void verificationApproved() => _log('verification_approved');

  /// The "verify your identity" sheet was shown. [source] is `preemptive`
  /// (the app knew) or `server` (a `BIZ_021` came back).
  static void verificationPromptShown({required String source}) =>
      _log('verification_prompt_shown', {'source': source});

  static void offerCreated() => _log('offer_created');
  static void offerRequestCreated() => _log('offer_request_created');
  static void proposalSent() => _log('proposal_sent');
  static void proposalAccepted() => _log('proposal_accepted');
  static void matchCreated() => _log('match_created');
  static void matchAccepted() => _log('match_accepted');

  /// The user sent their first message in a chat.
  static void chatStarted() => _log('chat_started');

  /// The carrier marked the delivery done ([role] `carrier`), or the sender
  /// confirmed receipt ([role] `sender`).
  static void deliveryCompleted({required String role}) =>
      _log('delivery_completed', {'role': role});

  // ── Internals ─────────────────────────────────────────────────────────────

  static void _log(String name, [Map<String, Object>? parameters]) =>
      _run((a) => a.logEvent(name: name, parameters: parameters));

  static void _run(Future<void> Function(FirebaseAnalytics a) call) {
    final analytics = _analytics;
    if (analytics == null) return;
    call(analytics).catchError((Object e) {
      appLogger.w('[Analytics] call failed: $e');
    });
  }
}
