import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../bloc/app_bloc.dart';
import '../../core/analytics/app_analytics.dart';
import '../../core/notifications/app_notifications.dart';
import '../../core/notifications/device_registration_service.dart';
import '../../core/navigation/app_navigator.dart';
import '../../core/session/app_session.dart';
import '../../core/utils/app_refresh_bus.dart';
import '../../core/utils/verification_gate.dart';
import '../../core/theme/app_colors.dart';
import '../../features/auth/bloc/auth_bloc.dart';
import '../../features/auth/screens/auth_screen.dart';
import '../../features/home/cubit/user_mode_cubit.dart';
import '../../features/home/screens/home_screen.dart';
import '../../features/onboarding/screens/onboarding_screen.dart';
import '../../core/storage/token_storage.dart';
import '../../features/profile/cubit/current_user_cubit.dart';
import '../../features/profile/repository/user_repository.dart';
import '../../features/profile/screens/account_verification_screen.dart';
import '../../features/profile/screens/blocked_account_screen.dart';

class AppRouter extends StatefulWidget {
  const AppRouter({super.key});

  @override
  State<AppRouter> createState() => _AppRouterState();
}

class _AppRouterState extends State<AppRouter>
    with WidgetsBindingObserver {
  StreamSubscription<void>? _unauthorizedSub;
  StreamSubscription<void>? _blockedSub;
  StreamSubscription<void>? _verificationSub;
  StreamSubscription<void>? _verificationRequiredSub;
  bool _blockedShown = false;
  bool _verificationRequiredShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Already signed in from a previous launch: tie events to that user.
    context.read<TokenStorage>().getUserId().then(AppAnalytics.setUserId);
    _unauthorizedSub = AppSession.onUnauthorized.listen((_) {
      AppAnalytics.setUserId(null);
      if (mounted) {
        context.read<CurrentUserCubit>().clear();
        context.read<AppBloc>().add(const AppLoggedOut());
      }
    });
    _blockedSub = AppSession.onBlocked.listen((_) => _showBlocked());
    _verificationRequiredSub = AppSession.onVerificationRequired
        .listen((_) => _showVerificationRequired());
    // Keep the profile's verified flag (used by requireVerified) current when
    // a reviewer decides while the verification screen isn't open.
    _verificationSub =
        AppRefreshBus.instance.on(RefreshTopic.verification).listen((_) {
      if (!mounted) return;
      context.read<CurrentUserCubit>().refreshFromServer(
            context.read<UserRepository>(),
            context.read<TokenStorage>(),
          );
    });
  }

  /// Every authenticated call fails with 403 USER_BLOCKED once the account is
  /// blocked, so show the blocked screen once on top of everything.
  void _showBlocked() {
    if (_blockedShown || !mounted) return;
    final navigator = appNavigatorKey.currentState;
    if (navigator == null) return;
    _blockedShown = true;
    navigator.popUntil((route) => route.isFirst);
    navigator
        .push(
          MaterialPageRoute(
            settings: const RouteSettings(name: 'blocked_account'),
            builder: (_) => const BlockedAccountScreen(),
          ),
        )
        .whenComplete(() => _blockedShown = false);
  }

  /// The server refused an engagement action with `BIZ_021` (or the chat
  /// socket's verification error): the saved verified flag was stale. Mark
  /// the user unverified and show the verify prompt once, whichever screen
  /// made the call. The request itself is never retried.
  void _showVerificationRequired() {
    if (!mounted) return;
    context.read<CurrentUserCubit>().markUnverified();
    if (_verificationRequiredShown) return;
    final navContext = appNavigatorKey.currentContext;
    if (navContext == null) return;
    _verificationRequiredShown = true;
    showVerificationRequired(navContext, reactive: true)
        .whenComplete(() => _verificationRequiredShown = false);
  }

  // A reviewer may approve the user while the app sits in the background and
  // the push is missed or never tapped. Re-check on return so the verified
  // flag (Unverified badge, requireVerified) doesn't stay stale.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    final currentUser = context.read<CurrentUserCubit>();
    final profile = currentUser.state;
    if (profile == null || profile.isVerified) return;
    currentUser.refreshVerification(context.read<UserRepository>()).ignore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _unauthorizedSub?.cancel();
    _blockedSub?.cancel();
    _verificationSub?.cancel();
    _verificationRequiredSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<AuthBloc, AuthState>(
          listener: (context, state) {
            if (state is AuthSuccess) {
              context.read<CurrentUserCubit>().setFromUser(state.user);
              context.read<CurrentUserCubit>().refreshFromServer(
                    context.read<UserRepository>(),
                    context.read<TokenStorage>(),
                  );
              final activeMode = state.user.activeMode;
              if (activeMode != null && activeMode.isNotEmpty) {
                context
                    .read<UserModeCubit>()
                    .syncFromServer(UserModeX.fromApi(activeMode));
              }
              context.read<AppBloc>().add(const AppAuthCompleted());

              // Register this device's FCM token so the backend can send push
              // notifications. Best-effort; runs after the JWT is stored.
              context.read<DeviceRegistrationService>().registerAfterLogin();

              // Brand-new account (no mode chosen yet and not verified): greet
              // them with a welcome notification.
              final isNewUser = !state.user.profile.isVerified &&
                  (activeMode == null || activeMode.isEmpty);
              if (isNewUser) {
                AppNotifications.welcome();
              }
              AppAnalytics.setUserId(state.user.id);
              AppAnalytics.login(
                method: state.user.providerId,
                isNewUser: isNewUser,
              );

              // A freshly signed-in user who isn't verified yet is taken
              // straight to account verification (on top of Home) so they can
              // complete it before using the app. Verified users go to Home.
              if (!state.user.profile.isVerified) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  final navigator = Navigator.of(context, rootNavigator: true);
                  navigator.push(
                    MaterialPageRoute(
                      settings: const RouteSettings(name: 'account_verification'),
                      builder: (_) => const AccountVerificationScreen(),
                    ),
                  );
                });
              }
            }
          },
        ),
      ],
      child: BlocConsumer<AppBloc, AppState>(
        // The root route swaps these without a push, so log them by hand.
        // Home starts on its first tab; HomeScreen logs later tab changes.
        listener: (context, state) {
          switch (state) {
            case ShowOnboarding():
              AppAnalytics.rootScreen('onboarding');
            case ShowAuth():
              AppAnalytics.rootScreen('sign_in');
            case ShowHome():
              AppAnalytics.rootScreen('home');
            default:
              break;
          }
        },
        builder: (context, state) {
          return switch (state) {
            AppLoading() => const _LoadingView(),
            ShowOnboarding() => const OnboardingScreen(),
            ShowAuth() => const AuthScreen(),
            ShowHome() => const HomeScreen(),
            _ => const SizedBox.shrink(),
          };
        },
      ),
    );
  }
}

// Animated splash shown while the app resolves its initial route.
// Performant: one entrance controller (logo) + one repeating shimmer (text).
class _LoadingView extends StatefulWidget {
  const _LoadingView();

  @override
  State<_LoadingView> createState() => _LoadingViewState();
}

class _LoadingViewState extends State<_LoadingView>
    with TickerProviderStateMixin {
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();

  // One short shimmer sweep, played once shortly after the logo appears.
  late final AnimationController _shimmer = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  late final Animation<double> _logoScale = Tween(begin: 0.6, end: 1.0)
      .animate(CurvedAnimation(parent: _entrance, curve: Curves.easeOutBack));
  late final Animation<double> _fade =
      CurvedAnimation(parent: _entrance, curve: Curves.easeOut);

  @override
  void initState() {
    super.initState();
    // Let the logo settle, then sweep the shimmer once.
    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) _shimmer.forward();
    });
  }

  @override
  void dispose() {
    _entrance.dispose();
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.darkBackground : Colors.white;
    // Solid readable colour; the shimmer highlight sweeps over it once.
    final base = isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;

    return Scaffold(
      backgroundColor: bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Logo — scale + fade in
            FadeTransition(
              opacity: _fade,
              child: ScaleTransition(
                scale: _logoScale,
                child: Image.asset(
                  isDark ? 'assets/logo_me_dark.png' : 'assets/logo_me.png',
                  width: 64,
                  height: 64,
                ),
              ),
            ),
            const SizedBox(height: 14),
            // "GuzoMy" — solid text with a single shimmer sweep
            FadeTransition(
              opacity: _fade,
              child: AnimatedBuilder(
                animation: _shimmer,
                builder: (context, _) {
                  final running = _shimmer.value > 0 && _shimmer.value < 1;
                  if (!running) {
                    return Text('GuzoMy',
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                          color: base,
                        ));
                  }
                  final p = _shimmer.value;
                  return ShaderMask(
                    blendMode: BlendMode.srcIn,
                    shaderCallback: (bounds) => LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [base, AppColors.primary, base],
                      stops: [
                        (p - 0.25).clamp(0.0, 1.0),
                        p.clamp(0.0, 1.0),
                        (p + 0.25).clamp(0.0, 1.0),
                      ],
                    ).createShader(
                        Rect.fromLTWH(0, 0, bounds.width, bounds.height)),
                    child: const Text(
                      'GuzoMy',
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                        color: Colors.white,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 6),
            FadeTransition(
              opacity: _fade,
              child: Text(
                'Peer-to-peer delivery',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 13,
                  color: isDark
                      ? AppColors.darkTextTertiary
                      : AppColors.textTertiary,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
