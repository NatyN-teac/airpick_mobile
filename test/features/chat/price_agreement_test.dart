import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guzomy/l10n/app_localizations.dart';
import 'package:guzomy/src/features/chat/widgets/price_agreement_card.dart';
import 'package:guzomy/src/core/session/app_session.dart';
import 'package:guzomy/src/core/storage/token_storage.dart';
import 'package:guzomy/src/features/chat/cubit/chat_cubit.dart';
import 'package:guzomy/src/features/chat/cubit/chat_state.dart';
import 'package:guzomy/src/features/chat/models/chat.dart';
import 'package:guzomy/src/features/chat/models/chat_message.dart';
import 'package:guzomy/src/features/chat/repository/chat_repository.dart';
import 'package:guzomy/src/features/chat/service/chat_socket.dart';
import 'package:guzomy/src/features/matches/models/match_models.dart';
import 'package:guzomy/src/features/matches/repository/match_repository.dart';
import 'package:guzomy/src/features/profile/cubit/current_user_cubit.dart';
import 'package:guzomy/src/features/profile/models/profile_snapshot.dart';
import 'package:guzomy/src/features/profile/models/user_profile_detail.dart';
import 'package:guzomy/src/features/profile/repository/user_repository.dart';
import 'package:guzomy/src/features/settings/repository/settings_repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockChatRepository extends Mock implements ChatRepository {}

class _MockMatchRepository extends Mock implements MatchRepository {}

class _MockTokenStorage extends Mock implements TokenStorage {}

class _MockUserRepository extends Mock implements UserRepository {}

/// Records the callbacks so tests can push socket frames by hand.
class _FakeSocket extends Fake implements ChatSocket {
  void Function(Map<String, dynamic>)? onPriceEvent;
  void Function(ChatConnState)? onState;
  void Function(String)? onUserError;
  final sent = <String>[];

  @override
  Future<void> connect({
    required String matchId,
    required void Function(ChatMessage) onMessage,
    required void Function(ChatConnState) onState,
    void Function(Map<String, dynamic>)? onPriceEvent,
    void Function(String)? onUserError,
  }) async {
    this.onPriceEvent = onPriceEvent;
    this.onState = onState;
    this.onUserError = onUserError;
    onState(ChatConnState.connected);
  }

  @override
  void send(String content) => sent.add(content);

  @override
  Future<void> disconnect() async {}
}

const _carrierId = 'carrier-1';
const _shipperId = 'shipper-1';

Map<String, dynamic> _matchJson({
  bool shipperAgreed = false,
  bool carrierAgreed = false,
  String? agreedAt,
}) => {
  'matchId': 'match-1',
  'offerId': 'offer-1',
  'status': 'ACCEPTED',
  'totalPrice': 42.5,
  'receiverNeeded': false,
  'chatId': 'chat-1',
  'carrierId': _carrierId,
  'shipperId': _shipperId,
  'matchedItems': <dynamic>[],
  'shipperAgreedPrice': shipperAgreed,
  'carrierAgreedPrice': carrierAgreed,
  'priceAgreedAt': agreedAt,
};

Chat _chat({String? carrierPhone, String? shipperPhone}) => Chat.fromJson({
  'chatId': 'chat-1',
  'matchId': 'match-1',
  'matchStatus': 'ACCEPTED',
  'carrier': {
    'id': _carrierId,
    'firstName': 'Abel',
    'lastName': 'Tesfaye',
    'email': 'c@example.com',
    'phoneNumber': carrierPhone,
  },
  'shipper': {
    'id': _shipperId,
    'firstName': 'Selam',
    'lastName': 'Abebe',
    'email': 's@example.com',
    'phoneNumber': shipperPhone,
  },
  'messages': <dynamic>[],
});

void main() {
  group('models', () {
    test('MatchResponse reads the agreement flags, defaulting to false', () {
      final none = MatchResponse.fromJson(
        {..._matchJson()}..remove('shipperAgreedPrice'),
      );
      expect(none.shipperAgreedPrice, isFalse);
      expect(none.priceAgreed, isFalse);

      final both = MatchResponse.fromJson(
        _matchJson(
          shipperAgreed: true,
          carrierAgreed: true,
          agreedAt: '2026-11-24T11:23:35',
        ),
      );
      expect(both.priceAgreed, isTrue);
      expect(both.priceAgreedAt, '2026-11-24T11:23:35');
    });

    test('withPriceAgreement never clears a flag already set', () {
      final match = MatchResponse.fromJson(_matchJson(shipperAgreed: true));
      final updated = match.withPriceAgreement(
        shipperAgreed: false,
        carrierAgreed: true,
      );
      expect(updated.shipperAgreedPrice, isTrue);
      expect(updated.carrierAgreedPrice, isTrue);
      expect(updated.totalPrice, 42.5);
    });

    test('chat context exposes the other party and own phone', () {
      final ctx = _chat(
        carrierPhone: '+251922349090',
        shipperPhone: '+251912345678',
      ).contextForUser(_carrierId);
      expect(ctx.otherPartyPhone, '+251912345678');
      expect(ctx.myPhone, '+251922349090');

      final hidden = _chat().contextForUser(_carrierId);
      expect(hidden.otherPartyPhone, isNull);
    });
  });

  group('ChatState', () {
    ChatState stateFor({
      required bool isCarrier,
      bool shipperAgreed = false,
      bool carrierAgreed = false,
    }) => ChatState(
      isCarrier: isCarrier,
      match: MatchResponse.fromJson(
        _matchJson(shipperAgreed: shipperAgreed, carrierAgreed: carrierAgreed),
      ),
    );

    test('own vs other side follows the role', () {
      final carrier = stateFor(isCarrier: true, carrierAgreed: true);
      expect(carrier.iAgreedOnPrice, isTrue);
      expect(carrier.otherPartyAgreedOnPrice, isFalse);

      final shipper = stateFor(isCarrier: false, carrierAgreed: true);
      expect(shipper.iAgreedOnPrice, isFalse);
      expect(shipper.otherPartyAgreedOnPrice, isTrue);
    });

    test('pickup stays locked until both agree', () {
      final oneSide = stateFor(isCarrier: true, carrierAgreed: true);
      expect(oneSide.canPickUp, isFalse);
      expect(oneSide.pickupLockedByPrice, isTrue);

      final both = stateFor(
        isCarrier: true,
        carrierAgreed: true,
        shipperAgreed: true,
      );
      expect(both.canPickUp, isTrue);
      expect(both.pickupLockedByPrice, isFalse);
      expect(both.canAgreeOnPrice, isFalse);
    });
  });

  group('PriceAgreementCard compact', () {
    Future<void> pump(WidgetTester tester, ChatState state) =>
        tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SizedBox(
                width: 320,
                child: PriceAgreementCard(
                  state: state,
                  isDark: false,
                  compact: true,
                  onAgree: () {},
                  onRetryReveal: () {},
                ),
              ),
            ),
          ),
        );

    ChatState stateFor({
      bool shipperAgreed = false,
      bool carrierAgreed = false,
    }) => ChatState(
      isCarrier: true,
      match: MatchResponse.fromJson(
        _matchJson(shipperAgreed: shipperAgreed, carrierAgreed: carrierAgreed),
      ),
    );

    testWidgets('shows price and agree button before agreeing', (t) async {
      await pump(t, stateFor());
      expect(find.text('Agree to this price'), findsOneWidget);
      expect(find.textContaining(r'$'), findsOneWidget);
      expect(find.text('Final price'.toUpperCase()), findsNothing);
    });

    testWidgets('shows waiting status after own agreement', (t) async {
      await pump(t, stateFor(carrierAgreed: true));
      expect(find.text('Agree to this price'), findsNothing);
      expect(find.textContaining('Waiting for'), findsOneWidget);
    });

    testWidgets('shows a single agreed row once both agree', (t) async {
      await pump(t, stateFor(carrierAgreed: true, shipperAgreed: true));
      expect(find.textContaining('You both agreed on'), findsOneWidget);
      expect(find.text('Contact unlocked'), findsNothing);
    });
  });

  group('ChatCubit', () {
    late _MockChatRepository chats;
    late _MockMatchRepository matches;
    late _MockTokenStorage tokens;
    late _FakeSocket socket;

    setUp(() {
      chats = _MockChatRepository();
      matches = _MockMatchRepository();
      tokens = _MockTokenStorage();
      socket = _FakeSocket();
      when(() => tokens.getUserId()).thenAnswer((_) async => _carrierId);
      when(
        () => matches.getMatch('match-1'),
      ).thenAnswer((_) async => MatchResponse.fromJson(_matchJson()));
      when(() => chats.markRead(any())).thenAnswer((_) async {});
    });

    ChatCubit build() => ChatCubit(
      repo: chats,
      socket: socket,
      matches: matches,
      tokenStorage: tokens,
      matchId: 'match-1',
    );

    test('PRICE_AGREEMENT_UPDATED flips the other side live', () async {
      when(
        () => chats.getChatByMatch('match-1'),
      ).thenAnswer((_) async => _chat());
      final cubit = build();
      await cubit.open();

      socket.onPriceEvent!({
        'type': 'PRICE_AGREEMENT_UPDATED',
        'matchId': 'match-1',
        'shipperAgreedPrice': true,
        'carrierAgreedPrice': false,
      });

      expect(cubit.state.otherPartyAgreedOnPrice, isTrue);
      expect(cubit.state.iAgreedOnPrice, isFalse);
      expect(cubit.state.priceAgreed, isFalse);
      await cubit.close();
    });

    test('PRICE_AGREED re-reads the chat, reveals the phone and adds the '
        'notice once', () async {
      var calls = 0;
      when(() => chats.getChatByMatch('match-1')).thenAnswer((_) async {
        calls++;
        return calls == 1 ? _chat() : _chat(shipperPhone: '+251912345678');
      });
      final cubit = build();
      await cubit.open();
      expect(cubit.state.otherPartyPhone, isNull);

      final event = {
        'type': 'PRICE_AGREED',
        'matchId': 'match-1',
        'shipperAgreedPrice': true,
        'carrierAgreedPrice': true,
        'priceAgreedAt': '2026-11-24T11:23:35',
      };
      socket.onPriceEvent!(event);
      socket.onPriceEvent!(event);
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.priceAgreed, isTrue);
      expect(cubit.state.canPickUp, isTrue);
      expect(cubit.state.otherPartyPhone, '+251912345678');
      expect(cubit.state.messages.where((m) => m.isSystemNotice).length, 1);
      expect(calls, 2);
      await cubit.close();
    });

    test('agreeToPrice keeps flags a socket event already set', () async {
      when(
        () => chats.getChatByMatch('match-1'),
      ).thenAnswer((_) async => _chat());
      when(() => matches.agreePrice('match-1')).thenAnswer(
        (_) async => MatchResponse.fromJson(_matchJson(carrierAgreed: true)),
      );
      final cubit = build();
      await cubit.open();
      socket.onPriceEvent!({
        'type': 'PRICE_AGREEMENT_UPDATED',
        'shipperAgreedPrice': true,
        'carrierAgreedPrice': false,
      });

      await cubit.agreeToPrice();

      expect(cubit.state.priceAgreed, isTrue);
      expect(cubit.state.agreeingPrice, isFalse);
      await cubit.close();
    });

    test('a WS verification error drops the pending message and asks the '
        'app to show the verify prompt, without re-sending', () async {
      when(
        () => chats.getChatByMatch('match-1'),
      ).thenAnswer((_) async => _chat());
      final cubit = build();
      await cubit.open();
      var prompts = 0;
      final sub = AppSession.onVerificationRequired.listen((_) => prompts++);

      cubit.send('hello');
      expect(cubit.state.messages.single.pending, isTrue);

      socket.onUserError!(
        'Account verification is required to send a chat message.',
      );
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.messages, isEmpty);
      expect(cubit.state.error, isNull);
      expect(prompts, 1);
      expect(socket.sent, ['hello']);
      await sub.cancel();
      await cubit.close();
    });

    test('any other WS error is shown inline and does not prompt', () async {
      when(
        () => chats.getChatByMatch('match-1'),
      ).thenAnswer((_) async => _chat());
      final cubit = build();
      await cubit.open();
      var prompts = 0;
      final sub = AppSession.onVerificationRequired.listen((_) => prompts++);

      cubit.send('hello');
      socket.onUserError!('Chat is closed.');
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.messages, isEmpty);
      expect(cubit.state.error, 'Chat is closed.');
      expect(prompts, 0);
      await sub.cancel();
      await cubit.close();
    });
  });

  group('CurrentUserCubit.savePhoneNumber', () {
    late CurrentUserCubit profile;
    late _MockUserRepository users;

    setUpAll(() {
      registerFallbackValue(
        const UpdateUserProfileRequest(
          firstName: '',
          lastName: '',
          city: '',
          country: '',
          dob: '',
        ),
      );
    });

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      profile = CurrentUserCubit(SettingsRepository(prefs));
      users = _MockUserRepository();
    });

    test('sends the saved profile fields with the new number', () async {
      profile.updateProfile(
        const ProfileSnapshot(
          email: 'a@example.com',
          firstName: 'Selam',
          lastName: 'Abebe',
          dob: '1995-04-12',
          country: 'Ethiopia',
          city: 'Addis Ababa',
        ),
      );
      when(() => users.updateUserProfile(any())).thenAnswer(
        (_) async => const UserProfileDetail(phoneNumber: '+251912345678'),
      );

      await profile.savePhoneNumber(users, '+251912345678');

      final sent =
          verify(() => users.updateUserProfile(captureAny())).captured.single
              as UpdateUserProfileRequest;
      expect(sent.toJson()['phoneNumber'], '+251912345678');
      expect(sent.toJson()['firstName'], 'Selam');
      expect(sent.toJson()['dob'], '1995-04-12');
      expect(profile.state?.phoneNumber, '+251912345678');
    });

    test('refuses when basic profile fields are missing', () async {
      profile.updateProfile(const ProfileSnapshot(email: 'a@example.com'));

      expect(
        () => profile.savePhoneNumber(users, '+251912345678'),
        throwsA(isA<ProfileIncompleteException>()),
      );
      verifyNever(() => users.updateUserProfile(any()));
    });
  });
}
