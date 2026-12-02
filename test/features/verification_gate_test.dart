import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guzomy/src/core/network/api_exception.dart';
import 'package:guzomy/src/core/session/session_expiry.dart';
import 'package:guzomy/src/features/notifications/models/app_notification.dart';

DioException _forbidden(Object body) {
  final request = RequestOptions(
    path: '/api/v1/matches',
    headers: {'Authorization': 'Bearer t'},
  );
  return DioException(
    requestOptions: request,
    response: Response(requestOptions: request, statusCode: 403, data: body),
  );
}

void main() {
  group('BIZ_021 verification wall', () {
    test('error code is read from both the errors.errorCode and the '
        'error.code shapes', () {
      expect(
        ApiException.errorCodeFrom({
          'errors': {'errorCode': 'BIZ_021'},
        }),
        'BIZ_021',
      );
      expect(
        ApiException.errorCodeFrom({
          'success': false,
          'error': {
            'code': 'BIZ_021',
            'message': 'Account verification is required to create a match.',
          },
        }),
        'BIZ_021',
      );
    });

    test('isVerificationRequiredError keys off the code, not the text', () {
      expect(
        isVerificationRequiredError(
          const ApiException('anything', statusCode: 403, errorCode: 'BIZ_021'),
        ),
        isTrue,
      );
      expect(
        isVerificationRequiredError(
          const ApiException(
            'Account verification is required to send a chat message.',
            statusCode: 403,
            errorCode: 'ACL_001',
          ),
        ),
        isFalse,
      );
      expect(isVerificationRequiredError(Exception('x')), isFalse);
    });

    test('a 403 BIZ_021 never signs the user out', () {
      // Messages with none of the "business rule" keywords used to be judged
      // by text alone; the code now short-circuits that.
      for (final action in [
        'create a match',
        'accept a match',
        'create an offer',
        'send a chat message',
      ]) {
        final err = _forbidden({
          'success': false,
          'error': {
            'code': 'BIZ_021',
            'message': 'Account verification is required to $action.',
          },
        });
        expect(isVerificationRequiredResponse(err), isTrue);
        expect(isSessionExpiredResponse(err), isFalse, reason: action);
      }
    });
  });

  group('VERIFICATION_REMINDER notification', () {
    test('gets its own display bucket instead of the system default', () {
      final n = AppNotification.fromJson({
        'id': 'n-1',
        'type': 'VERIFICATION_REMINDER',
        'title': 'One step left',
        'body': 'Verify your ID to send proposals.',
        'refType': 'USER',
        'refId': 'user-1',
      });
      expect(n.type, NotificationType.verificationReminder);
      expect(n.rawType, 'VERIFICATION_REMINDER');
    });

    test('unknown types still fall back to system', () {
      final n = AppNotification.fromJson({'id': 'n-2', 'type': 'SOMETHING_NEW'});
      expect(n.type, NotificationType.system);
    });
  });
}
