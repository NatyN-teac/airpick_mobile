import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../l10n/l10n.dart';
import '../theme/app_colors.dart';
import '../../features/profile/cubit/current_user_cubit.dart';
import '../../features/profile/repository/user_repository.dart';
import '../../features/profile/screens/account_verification_screen.dart';
import '../analytics/app_analytics.dart';

/// Returns true if the user is verified and the action can proceed.
/// If not verified, shows a bottom sheet explaining the requirement and
/// offering a shortcut to the verification screen, then returns false.
///
/// The saved profile can be stale: a reviewer may approve the user while the
/// app stays open and the push never arrives. So when the local flag says
/// "not verified", the server is asked before the sheet is shown.
///
/// [action] is folded into the explanation so the message reflects the exact
/// scenario, e.g. `requireVerified(context, action: 'create an offer')`.
Future<bool> requireVerified(BuildContext context, {String? action}) async {
  final currentUser = context.read<CurrentUserCubit>();
  if (currentUser.state?.isVerified == true) return true;

  final verified = await currentUser.refreshVerification(
    context.read<UserRepository>(),
  );
  if (verified) return true;

  if (context.mounted) showVerificationRequired(context, action: action);
  return false;
}

/// The "verify your identity" sheet with a shortcut into the verification
/// flow. [action] is folded into the default body; [reactive] uses the
/// shorter "verify your account to do this" wording shown after the server
/// refused an action (`BIZ_021`), where the exact action isn't known.
Future<void> showVerificationRequired(
  BuildContext context, {
  String? action,
  bool reactive = false,
}) {
  AppAnalytics.verificationPromptShown(
    source: reactive ? 'server' : 'preemptive',
  );
  final l = l10n(context);
  final body = reactive
      ? l.verifyRequiredReactiveBody
      : l.verifyRequiredBody(action ?? l.verifyActionDefault);
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final bg = isDark ? AppColors.darkSurface : Colors.white;
  final textPrimary = isDark
      ? AppColors.darkTextPrimary
      : AppColors.textPrimary;
  final textSecondary = isDark
      ? AppColors.darkTextSecondary
      : AppColors.textSecondary;

  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkBorder : AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 24),
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.verified_user_outlined,
              size: 32,
              color: AppColors.warning,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            reactive ? l.verifyRequiredReactiveTitle : l.verifyRequiredTitle,
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 13,
              color: textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: GestureDetector(
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    settings: const RouteSettings(name: 'account_verification'),
                    builder: (_) => const AccountVerificationScreen(),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Text(
                  l.verifyMyIdentity,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.onPrimary,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                l.maybeLater,
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
