import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/app_colors.dart';
import '../../profile/cubit/current_user_cubit.dart';
import '../cubit/chat_state.dart';

String formatAgreedPrice(double price) => '\$${price.toStringAsFixed(2)}';

/// Below the match banner. Until both sides agree: the fixed price, each
/// side's status and the one-way "Agree" button. Afterwards: both phone
/// numbers with call and copy actions.
class PriceAgreementCard extends StatelessWidget {
  final ChatState state;
  final bool isDark;
  final VoidCallback onAgree;
  final VoidCallback onRetryReveal;

  /// One-row version shown while the keyboard is open, so the thread keeps
  /// room on small phones without the agreement disappearing.
  final bool compact;

  const PriceAgreementCard({
    super.key,
    required this.state,
    required this.isDark,
    required this.onAgree,
    required this.onRetryReveal,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    if (compact) {
      if (!state.priceAgreed && !state.canAgreeOnPrice) {
        return const SizedBox.shrink();
      }
      return _CompactStrip(state: state, isDark: isDark, onAgree: onAgree);
    }
    if (state.priceAgreed) {
      return _ContactUnlockedPanel(
        state: state,
        isDark: isDark,
        onRetryReveal: onRetryReveal,
      );
    }
    if (!state.canAgreeOnPrice) return const SizedBox.shrink();

    final l = l10n(context);
    final surface = isDark ? AppColors.darkSurface : Colors.white;
    final textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.textPrimary;
    final textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;
    final otherName = _firstName(state.context?.otherPartyName);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.priceAgreementFinalPrice.toUpperCase(),
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            formatAgreedPrice(state.totalPrice),
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.lock_outline_rounded, size: 13, color: textSecondary),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  l.priceAgreementNote,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 11,
                    color: textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _SideRow(
            label: l.priceAgreementYou,
            textPrimary: textPrimary,
            trailing: state.iAgreedOnPrice
                ? _AgreedChip(label: l.priceAgreementYouAgreed)
                : _AgreeButton(
                    label: l.priceAgreementAgreeButton,
                    busy: state.agreeingPrice,
                    onTap: onAgree,
                  ),
          ),
          const SizedBox(height: 8),
          _SideRow(
            label: otherName,
            textPrimary: textPrimary,
            trailing: state.otherPartyAgreedOnPrice
                ? _AgreedChip(label: l.priceAgreementTheyAgreed)
                : _WaitingLabel(
                    label: state.iAgreedOnPrice
                        ? l.priceAgreementWaitingFor(otherName)
                        : l.priceAgreementHasntAgreed,
                  ),
          ),
        ],
      ),
    );
  }
}

class _CompactStrip extends StatelessWidget {
  final ChatState state;
  final bool isDark;
  final VoidCallback onAgree;

  const _CompactStrip({
    required this.state,
    required this.isDark,
    required this.onAgree,
  });

  @override
  Widget build(BuildContext context) {
    final l = l10n(context);
    final textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.textPrimary;
    final agreed = state.priceAgreed;
    final successFg = isDark ? AppColors.success : _successText;
    final price = formatAgreedPrice(state.totalPrice);

    final Widget leading;
    final Widget? trailing;
    if (agreed) {
      leading = Row(
        children: [
          Icon(Icons.lock_open_rounded, size: 15, color: successFg),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              l.priceAgreementBothAgreedOn(price),
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: successFg,
              ),
            ),
          ),
        ],
      );
      trailing = null;
    } else {
      leading = Text(
        price,
        style: TextStyle(
          fontFamily: 'Manrope',
          fontSize: 17,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
          color: textPrimary,
        ),
      );
      trailing = state.iAgreedOnPrice
          ? _WaitingLabel(
              label: l.priceAgreementWaitingFor(
                _firstName(state.context?.otherPartyName),
              ),
            )
          : _AgreeButton(
              label: l.priceAgreementAgreeButton,
              busy: state.agreeingPrice,
              onTap: onAgree,
            );
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      padding: EdgeInsets.fromLTRB(14, agreed ? 10 : 6, 8, agreed ? 10 : 6),
      decoration: BoxDecoration(
        color: agreed
            ? AppColors.success.withValues(alpha: isDark ? 0.12 : 0.08)
            : (isDark ? AppColors.darkSurface : Colors.white),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: agreed
              ? AppColors.success.withValues(alpha: 0.35)
              : AppColors.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Expanded(child: leading),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            Flexible(
              flex: 2,
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: trailing,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String _firstName(String? fullName) {
  final name = fullName?.trim() ?? '';
  if (name.isEmpty) return '—';
  return name.split(RegExp(r'\s+')).first;
}

/// "Selam Abebe" → "Selam A."
String _shortName(String? fullName) {
  final parts = (fullName?.trim() ?? '').split(RegExp(r'\s+'))
    ..removeWhere((p) => p.isEmpty);
  if (parts.isEmpty) return '—';
  if (parts.length == 1) return parts.first;
  return '${parts.first} ${parts.last[0].toUpperCase()}.';
}

class _SideRow extends StatelessWidget {
  final String label;
  final Color textPrimary;
  final Widget trailing;

  const _SideRow({
    required this.label,
    required this.textPrimary,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          flex: 2,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: trailing,
          ),
        ),
      ],
    );
  }
}

class _AgreeButton extends StatelessWidget {
  final String label;
  final bool busy;
  final VoidCallback onTap;

  const _AgreeButton({
    required this.label,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: busy ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          gradient: busy ? null : AppColors.primaryGradient,
          color: busy ? AppColors.textDisabled : null,
          borderRadius: BorderRadius.circular(12),
        ),
        child: busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.onPrimary,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.check_rounded,
                    size: 15,
                    color: AppColors.onPrimary,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppColors.onPrimary,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _AgreedChip extends StatelessWidget {
  final String label;
  const _AgreedChip({required this.label});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? AppColors.success : _successText;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_rounded, size: 14, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WaitingLabel extends StatelessWidget {
  final String label;
  const _WaitingLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.hourglass_top_rounded,
          size: 14,
          color: AppColors.warning,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.warning,
            ),
          ),
        ),
      ],
    );
  }
}

// Darker than AppColors.success so text on its light tint stays readable.
const _successText = Color(0xFF2F855A);

class _ContactUnlockedPanel extends StatelessWidget {
  final ChatState state;
  final bool isDark;
  final VoidCallback onRetryReveal;

  const _ContactUnlockedPanel({
    required this.state,
    required this.isDark,
    required this.onRetryReveal,
  });

  @override
  Widget build(BuildContext context) {
    final l = l10n(context);
    final textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;
    final myPhone =
        state.context?.myPhone ??
        context.watch<CurrentUserCubit>().state?.phoneNumber;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.lock_open_rounded,
                size: 17,
                color: isDark ? AppColors.success : _successText,
              ),
              const SizedBox(width: 6),
              Text(
                l.priceAgreementContactUnlocked,
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: isDark ? AppColors.success : _successText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            l.priceAgreementBothAgreedOn(formatAgreedPrice(state.totalPrice)),
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 11,
              color: textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          _PhoneRow(
            name: _shortName(state.context?.otherPartyName),
            phone: state.otherPartyPhone,
            missingLabel: l.priceAgreementPhoneLoading,
            onMissingTap: onRetryReveal,
            isDark: isDark,
          ),
          const SizedBox(height: 6),
          _PhoneRow(
            name: l.priceAgreementYou,
            phone: myPhone,
            missingLabel: l.priceAgreementNoPhone,
            isDark: isDark,
          ),
        ],
      ),
    );
  }
}

class _PhoneRow extends StatelessWidget {
  final String name;
  final String? phone;
  final String missingLabel;
  final VoidCallback? onMissingTap;
  final bool isDark;

  const _PhoneRow({
    required this.name,
    required this.phone,
    required this.missingLabel,
    required this.isDark,
    this.onMissingTap,
  });

  bool get _hasPhone => phone != null && phone!.trim().isNotEmpty;

  Future<void> _call() async {
    if (!_hasPhone) return;
    await launchUrl(Uri(scheme: 'tel', path: phone!.trim()));
  }

  Future<void> _copy(BuildContext context) async {
    if (!_hasPhone) return;
    final message = l10n(context).priceAgreementCopied;
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: phone!.trim()));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l = l10n(context);
    final textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.textPrimary;
    final textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;
    final actionBg = AppColors.info.withValues(alpha: isDark ? 0.2 : 0.12);
    final actionFg = isDark ? AppColors.info : const Color(0xFF2B6CB0);

    return Row(
      children: [
        Tooltip(
          message: l.priceAgreementCall,
          child: Material(
            color: actionBg,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: _hasPhone ? _call : null,
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 36,
                height: 36,
                child: Icon(
                  Icons.phone_outlined,
                  size: 18,
                  color: _hasPhone ? actionFg : AppColors.textDisabled,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: textPrimary,
                ),
              ),
              GestureDetector(
                onTap: _hasPhone ? null : onMissingTap,
                child: Text(
                  _hasPhone ? phone!.trim() : missingLabel,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 12,
                    color: textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_hasPhone)
          Material(
            color: actionBg,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: () => _copy(context),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Text(
                  l.priceAgreementCopy,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: actionFg,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Local-only marker in the thread when both sides agree during this visit.
class PriceAgreedNotice extends StatelessWidget {
  final bool isDark;
  const PriceAgreedNotice({super.key, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final color = isDark ? AppColors.success : _successText;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.success.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.celebration_outlined, size: 14, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  l10n(context).priceAgreementSystemMessage,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Carrier's pickup row while the price isn't agreed yet — dimmed, no action.
class LockedPickupBar extends StatelessWidget {
  final bool isDark;
  const LockedPickupBar({super.key, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final l = l10n(context);
    final surface = isDark ? AppColors.darkSurface : Colors.white;
    final muted = isDark ? AppColors.darkTextTertiary : AppColors.textDisabled;
    return Container(
      color: surface,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkBackground : AppColors.surface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.lock_outline_rounded, size: 17, color: muted),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.pickupLockedTitle,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: muted,
                  ),
                ),
                Text(
                  l.pickupLockedNote,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 11,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
