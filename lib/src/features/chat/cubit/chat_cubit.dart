import 'dart:io';

import '../../../core/utils/app_logger.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';
import '../../../core/session/app_session.dart';
import '../../../core/storage/token_storage.dart';
import '../../../core/utils/app_refresh_bus.dart';
import '../../matches/repository/match_repository.dart';
import '../../matches/models/match_models.dart';
import '../models/chat.dart';
import '../models/chat_message.dart';
import '../repository/chat_repository.dart';
import '../service/chat_socket.dart';
import 'chat_state.dart';
import '../../../core/analytics/app_analytics.dart';

class ChatCubit extends Cubit<ChatState> {
  final ChatRepository _repo;
  final ChatSocket _socket;
  final MatchRepository _matches;
  final TokenStorage _tokenStorage;
  final String matchId;
  final String? welcomeMessage;
  final MatchResponse? initialMatch;
  final _uuid = const Uuid();
  // Contact reveal runs once per screen, whichever signal arrives first.
  bool _revealRequested = false;

  ChatCubit({
    required ChatRepository repo,
    required ChatSocket socket,
    required MatchRepository matches,
    required TokenStorage tokenStorage,
    required this.matchId,
    this.welcomeMessage,
    this.initialMatch,
  })  : _repo = repo,
        _socket = socket,
        _matches = matches,
        _tokenStorage = tokenStorage,
        super(ChatState(match: initialMatch));

  // Steps 1-4 of the backend guide.
  Future<void> open() async {
    emit(state.copyWith(status: ChatStatus.loading, clearError: true));
    try {
      final userId = await _tokenStorage.getUserId() ?? '';
      final usedCachedMatch = initialMatch?.hasAvailableChat == true;
      final match =
          usedCachedMatch ? initialMatch! : await _matches.getMatch(matchId);
      if (!match.hasAvailableChat) {
        // A freshly-created match is PENDING until the carrier accepts it — the
        // chat room doesn't exist yet, so there's nothing to connect to. Show a
        // friendly "waiting for the carrier" state instead of a connection error.
        if (match.status.toUpperCase() == 'PENDING') {
          emit(state.copyWith(
            status: ChatStatus.pending,
            match: match,
            currentUserId: userId,
            isCarrier: match.carrierId == userId,
            clearError: true,
          ));
          return;
        }
        // A cancelled match keeps its chat room — let the user view the history
        // read-only rather than erroring. Anything else (e.g. REJECTED) has no
        // chat to show.
        final cancelledWithChat = match.status.toUpperCase() == 'CANCELLED' &&
            (match.chatId?.trim().isNotEmpty ?? false);
        if (!cancelledWithChat) {
          throw Exception('Chat is not available for this match.');
        }
      }
      final chat = await _repo.getChatByMatch(matchId);
      appLogger.d(
          '[Chat] history loaded: chatId=${chat.chatId}, messages=${chat.messages.length}, userId=$userId');
      emit(state.copyWith(
        status: ChatStatus.ready,
        chatId: chat.chatId,
        currentUserId: userId,
        messages: chat.messages,
        context: _enrichedContext(
          chat.contextForUser(userId),
          match,
        ),
        isCarrier: chat.carrier != null && chat.carrier!.id == userId,
        match: match,
        clearError: true,
      ));
      // 2. mark read (best-effort)
      if (chat.chatId.isNotEmpty) {
        _repo.markRead(chat.chatId).catchError((_) {});
      }
      // Refresh details when navigation supplied a cached match snapshot.
      if (usedCachedMatch) _loadMatch();
      // 3 + 4. connect + subscribe
      await _socket.connect(
        matchId: matchId,
        onMessage: _onIncoming,
        onState: _onConnState,
        onPriceEvent: _onPriceEvent,
        onUserError: _onUserError,
      );
      await _sendWelcomeIfNeeded();
    } catch (e) {
      emit(state.copyWith(
          status: ChatStatus.error,
          error: e.toString().replaceFirst('Exception: ', '')));
    }
  }

  void _onConnState(ChatConnState s) {
    if (isClosed) return;
    final wasReconnecting = state.connState == ChatConnState.reconnecting;
    emit(state.copyWith(connState: s));
    // Price events sent while the socket was down are lost — re-read the
    // match so the agreement card doesn't stay stale.
    if (wasReconnecting && s == ChatConnState.connected && !state.priceAgreed) {
      _loadMatch();
    }
  }

  Future<void> _loadMatch() async {
    try {
      final match = await _matches.getMatch(matchId);
      if (isClosed) return;
      final newlyAgreed = match.priceAgreed && !state.priceAgreed;
      emit(state.copyWith(
        match: match,
        context: _enrichedContext(state.context, match),
      ));
      // Agreed while we weren't listening (cached snapshot or a dropped
      // socket): fetch the numbers, but skip the live "just agreed" notice.
      if (newlyAgreed) _revealContact(withNotice: false);
    } catch (e, st) {
      appLogger.e('[Chat] could not load match', e, st);
      if (!isClosed && state.match == null) {
        emit(state.copyWith(
          error: 'Could not load match items. Pull to retry from chat list.',
        ));
      }
    }
  }

  MatchContext? _enrichedContext(MatchContext? ctx, MatchResponse? match) {
    if (ctx == null || match == null) return ctx;
    return ctx.copyWith(
      status: match.status.isNotEmpty ? match.status : ctx.status,
      itemCount: match.matchedItems.length,
      fromLabel: match.pickupArea?.trim().isNotEmpty == true
          ? match.pickupArea
          : ctx.fromLabel,
      toLabel: match.deliveryArea?.trim().isNotEmpty == true
          ? match.deliveryArea
          : ctx.toLabel,
    );
  }

  // PRICE_AGREEMENT_UPDATED (one side agreed) or PRICE_AGREED (both did).
  void _onPriceEvent(Map<String, dynamic> data) {
    if (isClosed) return;
    final current = state.match;
    if (current == null) return;
    final eventMatch = data['matchId']?.toString();
    if (eventMatch != null && eventMatch.isNotEmpty && eventMatch != matchId) {
      return;
    }
    final both = data['type'] == 'PRICE_AGREED';
    final updated = current.withPriceAgreement(
      shipperAgreed: both || data['shipperAgreedPrice'] == true,
      carrierAgreed: both || data['carrierAgreedPrice'] == true,
      agreedAt: data['priceAgreedAt']?.toString(),
    );
    emit(state.copyWith(match: updated));
    if (updated.priceAgreed) _revealContact();
  }

  /// Both sides agreed: re-read the chat room, which now carries the phone
  /// numbers, and add the local "price agreed" notice to the thread.
  Future<void> _revealContact({bool withNotice = true}) async {
    if (_revealRequested) return;
    _revealRequested = true;
    if (withNotice &&
        !state.messages.any((m) => m.id == ChatMessage.priceAgreedNoticeId)) {
      emit(state.copyWith(
        messages: [...state.messages, ChatMessage.priceAgreedNotice()],
      ));
    }
    try {
      final chat = await _repo.getChatByMatch(matchId);
      if (isClosed) return;
      emit(state.copyWith(
        context: _enrichedContext(
          chat.contextForUser(state.currentUserId),
          state.match,
        ),
      ));
    } catch (e, st) {
      appLogger.e('[Chat] could not refresh chat after price agreement', e, st);
      _revealRequested = false; // a later event or reconnect can retry
    }
  }

  /// The panel shows "loading number…" when the reveal fetch failed; tapping
  /// it tries again.
  Future<void> retryContactReveal() async {
    if (!state.priceAgreed || state.otherPartyPhone != null) return;
    _revealRequested = false;
    await _revealContact(withNotice: false);
  }

  /// One-way, per side: there's no way to take an agreement back.
  Future<void> agreeToPrice() async {
    if (state.iAgreedOnPrice || state.agreeingPrice) return;
    emit(state.copyWith(agreeingPrice: true, clearError: true));
    try {
      final updated = await _matches.agreePrice(matchId);
      if (isClosed) return;
      // The response can lag a PRICE_AGREED event that already arrived, so
      // keep any flags we've already seen.
      final merged = updated.withPriceAgreement(
        shipperAgreed: state.match?.shipperAgreedPrice,
        carrierAgreed: state.match?.carrierAgreedPrice,
        agreedAt: state.match?.priceAgreedAt,
      );
      emit(state.copyWith(
        match: merged,
        context: _enrichedContext(state.context, merged),
        agreeingPrice: false,
      ));
      if (merged.priceAgreed) _revealContact();
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(
        agreeingPrice: false,
        error: e.toString().replaceFirst('Exception: ', ''),
      ));
    }
  }

  // Carrier confirms pickup with a photo — once per match.
  Future<void> startPickup({required String photoPath}) async {
    if (!state.canPickUp || state.pickingUp) return;
    emit(state.copyWith(pickingUp: true, clearError: true));
    try {
      final updated =
          await _matches.uploadPickupPhoto(matchId, File(photoPath));
      emit(state.copyWith(
        pickingUp: false,
        match: updated,
        context: _enrichedContext(state.context, updated),
      ));
      // The delivery list's pickup stage is now stale — tell it to re-fetch.
      AppRefreshBus.instance.emit(RefreshTopic.deliveries);
    } catch (e) {
      emit(state.copyWith(
          pickingUp: false,
          error: e.toString().replaceFirst('Exception: ', '')));
    }
  }

  void _onIncoming(ChatMessage msg) {
    // Ignore exact duplicates (already have this id).
    if (state.messages.any((m) => m.id == msg.id && !m.pending)) return;

    // Reconcile an optimistic message of mine with the server echo.
    final idx = state.messages.indexWhere((m) =>
        m.pending && m.senderId == msg.senderId && m.content == msg.content);
    final updated = [...state.messages];
    if (idx != -1) {
      updated[idx] = msg;
    } else {
      updated.add(msg);
    }
    updated.sort((a, b) => a.sentAt.compareTo(b.sentAt));
    emit(state.copyWith(messages: updated));
  }

  // The WS error queue carries plain text, not an error code, so this one
  // case is matched on the message the backend sends for BIZ_021.
  static const _verificationRequiredText = 'account verification is required';

  /// A message sent over the socket was refused (see `/user/queue/errors`).
  /// The refused message never comes back as an echo, so drop the pending
  /// bubbles instead of leaving them spinning. Nothing is re-sent.
  void _onUserError(String error) {
    if (isClosed) return;
    final kept = state.messages.where((m) => !m.pending).toList();
    if (error.toLowerCase().contains(_verificationRequiredText)) {
      emit(state.copyWith(messages: kept, clearError: true));
      // Marks the user unverified (swapping the composer for the verify
      // bar) and shows the verification prompt.
      AppSession.notifyVerificationRequired();
      return;
    }
    emit(state.copyWith(messages: kept, error: error));
  }

  Future<void> _sendWelcomeIfNeeded() async {
    final text = welcomeMessage?.trim();
    if (text == null || text.isEmpty) return;
    if (state.messages.isNotEmpty) return;
    await Future.delayed(const Duration(milliseconds: 350));
    if (isClosed) return;
    send(text);
  }

  // Step 5 — optimistic append, server echo reconciles.
  void send(String content) {
    if (state.isReadOnly) return; // delivered/cancelled — view-only
    final text = content.trim();
    if (text.isEmpty) return;
    if (state.connState != ChatConnState.connected) {
      emit(state.copyWith(
        error: 'Still connecting to chat. Wait a moment and try again.',
      ));
      return;
    }

    // The user's first message in this conversation.
    if (!state.messages.any((m) => state.isMine(m) && !m.isSystemNotice)) {
      AppAnalytics.chatStarted();
    }

    final optimistic = ChatMessage(
      id: 'tmp_${_uuid.v4()}',
      content: text,
      senderId: state.currentUserId,
      sentAt: DateTime.now(),
      pending: true,
    );
    emit(state.copyWith(
      messages: [...state.messages, optimistic],
      clearError: true,
    ));
    try {
      _socket.send(text);
    } catch (e) {
      final withoutPending =
          state.messages.where((m) => m.id != optimistic.id).toList();
      emit(state.copyWith(
        messages: withoutPending,
        error: e.toString().replaceFirst('Exception: ', ''),
      ));
    }
  }

  Future<void> retry() => open();

  @override
  Future<void> close() async {
    await _socket.disconnect(); // step 7
    return super.close();
  }
}
