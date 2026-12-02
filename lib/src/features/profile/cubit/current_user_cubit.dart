import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/utils/app_logger.dart';
import '../../../core/storage/token_storage.dart';
import '../../auth/models/user_model.dart';
import '../../settings/repository/settings_repository.dart';
import '../models/profile_snapshot.dart';
import '../models/user_profile_detail.dart';
import '../repository/user_repository.dart';
import '../../../core/analytics/app_analytics.dart';

// Holds the signed-in user's profile snapshot (persisted, so it survives
// restarts without a /users/me endpoint).
class CurrentUserCubit extends Cubit<ProfileSnapshot?> {
  final SettingsRepository _settings;
  int _profileSyncGen = 0;

  CurrentUserCubit(this._settings) : super(_settings.getProfile());

  void setFromUser(UserModel user) {
    updateProfile(ProfileSnapshot.fromUser(user));
  }

  void updateProfile(ProfileSnapshot profile) {
    // Fire a one-off local notification the moment the user becomes verified
    // (false -> true), regardless of which path flipped it (Veriff result or a
    // server refresh).
    final previous = state;
    final wasVerified = previous?.isVerified ?? false;
    // Only a known unverified profile turning verified counts — not signing
    // in as an already-verified user (previous == null).
    if (previous != null && !wasVerified && profile.isVerified) {
      AppAnalytics.verificationApproved();
    }
    //TODO: Local notification should not be there because verification notification should be pushed.
    // if (!wasVerified && profile.isVerified) {
    //   AppNotifications.verified();
    // }
    _profileSyncGen++;
    emit(profile);
    _settings.saveProfile(profile);
  }

  void applySavedDetails({
    required UpdateUserProfileRequest request,
    UserProfileDetail? detail,
    String? emailFallback,
  }) {
    final base = state ?? ProfileSnapshot(email: emailFallback ?? '');
    updateProfile(
      ProfileSnapshot.mergeAfterSave(
        request: request,
        detail: detail,
        current: base,
      ),
    );
  }

  /// Saves [phoneNumber] (already normalized) through PUT /users/update, the
  /// only endpoint that stores it. That call also needs the basic profile
  /// fields, so they're sent back unchanged from the saved snapshot. Throws
  /// [ProfileIncompleteException] when those fields are missing, so the caller
  /// can send the user to complete their profile first. A no-op when the
  /// number is already saved.
  Future<void> savePhoneNumber(UserRepository users, String phoneNumber) async {
    final current = state;
    if (current != null && current.phoneNumber?.trim() == phoneNumber) return;
    if (current == null || current.needsBasicInfo) {
      throw const ProfileIncompleteException();
    }
    final dob = parseProfileDob(current.dob);
    if (dob == null) throw const ProfileIncompleteException();

    final request = UpdateUserProfileRequest(
      firstName: current.firstName!,
      middleName: current.middleName,
      lastName: current.lastName!,
      city: current.city ?? '',
      state: current.state,
      country: current.country!,
      bio: current.bio,
      profilePictureUrl: current.profilePictureUrl,
      dob: formatProfileDob(dob),
      phoneNumber: phoneNumber,
    );
    final detail = await users.updateUserProfile(request);
    if (isClosed) return;
    applySavedDetails(request: request, detail: detail);
  }

  void updateVerification({required bool isVerified, String? status}) {
    final current = state;
    if (current == null) return;
    updateProfile(
      current.copyWith(isVerified: isVerified, verificationStatus: status),
    );
  }

  /// The server refused an action with `BIZ_021`, so the saved verified flag
  /// was stale. Drop it so the pre-emptive gates kick in from now on.
  void markUnverified() {
    final current = state;
    if (current == null || !current.isVerified) return;
    updateProfile(current.copyWith(isVerified: false));
  }

  /// Re-reads GET /users/verification/status and stores the result, so an
  /// approval made while the app stayed open is picked up without a push.
  /// Returns whether the user is verified; on a network error it keeps the
  /// local value.
  Future<bool> refreshVerification(UserRepository users) async {
    try {
      final verification = (await users.getVerificationStatus())
          .toAccountVerification();
      if (isClosed) return verification.isApproved;
      updateVerification(
        isVerified: verification.isApproved,
        status: verification.verificationStatus,
      );
      return verification.isApproved;
    } catch (e, st) {
      appLogger.e('[CurrentUserCubit] verification refresh failed', e, st);
      return state?.isVerified ?? false;
    }
  }

  void clear() {
    _profileSyncGen++;
    emit(null);
    _settings.clearProfile();
  }

  /// Loads the latest profile from GET /users/{id}/profile and merges it
  /// into the persisted snapshot so the profile tab stays in sync.
  Future<void> refreshFromServer(
    UserRepository users,
    TokenStorage tokens,
  ) async {
    final userId = await tokens.getUserId();
    if (userId == null || userId.isEmpty) return;

    final gen = ++_profileSyncGen;
    try {
      final detail = await users.getUserProfile(userId);
      appLogger.d("Is am ai verified: ${detail.isVerified}");
      if (isClosed || gen != _profileSyncGen) return;
      final base = state ?? const ProfileSnapshot(email: '');
      updateProfile(ProfileSnapshot.fromDetail(detail, current: base));
    } catch (_) {
      // Keep whatever local snapshot we already have.
    }
  }
}

/// The basic profile fields PUT /users/update requires (name, date of birth,
/// country) aren't saved yet, so a phone number can't be stored on its own.
class ProfileIncompleteException implements Exception {
  const ProfileIncompleteException();
}
