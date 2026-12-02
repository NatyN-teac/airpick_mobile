import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_logger.dart';
import '../../../core/utils/phone_number.dart';
import '../../offers/widgets/form_widgets.dart';
import '../cubit/current_user_cubit.dart';
import '../repository/user_repository.dart';
import '../screens/user_detail_screen.dart';

/// True when the signed-in profile has a phone number. Otherwise asks for one
/// in a bottom sheet and saves it to the profile; returns whether it was saved.
/// Used before agreeing to a match's price, since agreeing reveals the number
/// to the other party.
Future<bool> ensurePhoneNumber(BuildContext context) async {
  if (hasPhoneNumber(context.read<CurrentUserCubit>().state?.phoneNumber)) {
    return true;
  }
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _AddPhoneSheet(),
  );
  return saved == true;
}

class _AddPhoneSheet extends StatefulWidget {
  const _AddPhoneSheet();

  @override
  State<_AddPhoneSheet> createState() => _AddPhoneSheetState();
}

class _AddPhoneSheetState extends State<_AddPhoneSheet> {
  final _phone = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = l10n(context);
    final phone = normalizePhoneNumber(_phone.text);
    final error = phone.isEmpty
        ? l.phoneNumberRequired
        : (isValidPhoneNumber(phone) ? null : l.phoneNumberInvalid);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      await context.read<CurrentUserCubit>().savePhoneNumber(
        context.read<UserRepository>(),
        phone,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ProfileIncompleteException {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = l.phoneProfileIncomplete;
      });
    } catch (e, st) {
      appLogger.e('[AddPhoneSheet] save failed', e, st);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = l10n(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.darkSurface : Colors.white;
    final textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.textPrimary;
    final textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;
    final incomplete = _error == l.phoneProfileIncomplete;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(
          24,
          20,
          24,
          24 + MediaQuery.of(context).padding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkBorder : AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              l.addPhoneTitle,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: textPrimary,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l.addPhoneBody,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 13,
                height: 1.5,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            AbsorbPointer(
              absorbing: _saving,
              child: FormTextField(
                isDark: isDark,
                hint: '+251911234567',
                controller: _phone,
                keyboardType: TextInputType.phone,
                errorText: _error,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
            ),
            if (incomplete) ...[
              const SizedBox(height: 4),
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop(false);
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      settings: const RouteSettings(name: 'user_detail'),
                      builder: (_) => const UserDetailScreen(),
                    ),
                  );
                },
                child: Text(l.profileUserDetails),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: _saving ? null : AppColors.primaryGradient,
                  color: _saving ? AppColors.textDisabled : null,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _saving ? null : _save,
                    borderRadius: BorderRadius.circular(14),
                    child: Center(
                      child: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.onPrimary,
                              ),
                            )
                          : Text(
                              l.addPhoneSave,
                              style: const TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppColors.onPrimary,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
