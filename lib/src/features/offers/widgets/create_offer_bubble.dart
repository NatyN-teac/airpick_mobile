import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/app_colors.dart';
import '../../airports/repository/airport_repository.dart';
import '../../flights/repository/flight_repository.dart';
import '../../items/repository/item_repository.dart';
import '../cubit/create_offer_cubit.dart';
import '../cubit/create_offer_state.dart';
import '../models/offer_response.dart';
import '../repository/offer_repository.dart';
import 'airpick_bubble_shell.dart';
import 'flight_form_step.dart';
import 'offer_form_step.dart';

// ── Entry point ───────────────────────────────────────────────────────────────

Future<void> showCreateOfferBubble(
  BuildContext context, {
  required AirportRepository airports,
  required FlightRepository flights,
  required OfferRepository offers,
  required ItemRepository items,
  ValueChanged<OfferResponse>? onCreated,
}) async {
  await showAirpickSheet(
    context,
    name: 'create_offer',
    contentBuilder: (dismiss) => BlocProvider(
      create: (_) => CreateOfferCubit(
        airports: airports,
        flights: flights,
        offers: offers,
        items: items,
      )
        ..loadAirports()
        ..loadItems(),
      child: _BubbleContent(onDismiss: dismiss, onCreated: onCreated),
    ),
  );
}

// ── Content ───────────────────────────────────────────────────────────────────

class _BubbleContent extends StatelessWidget {
  final VoidCallback onDismiss;
  final ValueChanged<OfferResponse>? onCreated;
  const _BubbleContent({required this.onDismiss, this.onCreated});

  @override
  Widget build(BuildContext context) {
    final l = l10n(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.darkSurface : Colors.white;
    final textPrimary =
        isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final textSecondary =
        isDark ? AppColors.darkTextSecondary : AppColors.textSecondary;

    return BlocConsumer<CreateOfferCubit, CreateOfferState>(
      listenWhen: (p, c) => c.offerCreated && !p.offerCreated,
      listener: (_, state) {
        if (state.createdOffer != null) onCreated?.call(state.createdOffer!);
      },
      builder: (context, state) {
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: state.offerCreated
              ? BubbleSuccessScreen(
                  key: const ValueKey('success'),
                  isDark: isDark,
                  onDismiss: onDismiss,
                  title: 'Offer Created!',
                  subtitle: 'Your offer is live and visible to senders.',
                )
              : Column(
                  key: const ValueKey('form'),
                  children: [
                    // Header
                    Container(
                      padding: const EdgeInsets.fromLTRB(18, 14, 14, 12),
                      decoration: BoxDecoration(
                        color: bg,
                        border: Border(
                          bottom: BorderSide(
                            color: isDark
                                ? AppColors.darkBorder
                                : const Color(0xFFF1F5F9),
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          if (state.step == CreateOfferStep.offer) ...[
                            GestureDetector(
                              onTap: () =>
                                  context.read<CreateOfferCubit>().goToFlightStep(),
                              behavior: HitTestBehavior.opaque,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 10),
                                child: Icon(
                                  Icons.arrow_back_rounded,
                                  size: 20,
                                  color: textPrimary,
                                ),
                              ),
                            ),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l.createOffer,
                                  style: TextStyle(
                                    fontFamily: 'Manrope',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: textPrimary,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  state.step == CreateOfferStep.flight
                                      ? '${l.step1of2}  ·  ${l.stepFlightDetails}'
                                      : '${l.step2of2}  ·  ${l.stepOfferDetails}',
                                  style: TextStyle(
                                    fontFamily: 'Manrope',
                                    fontSize: 11,
                                    color: textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              _StepDot(
                                  active:
                                      state.step == CreateOfferStep.flight),
                              const SizedBox(width: 4),
                              _StepDot(
                                  active:
                                      state.step == CreateOfferStep.offer),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: state.step == CreateOfferStep.flight
                          ? FlightFormStep(isDark: isDark)
                          : OfferFormStep(isDark: isDark),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _StepDot extends StatelessWidget {
  final bool active;
  const _StepDot({required this.active});

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: active ? 16 : 6,
        height: 6,
        decoration: BoxDecoration(
          color: active ? AppColors.primary : AppColors.textDisabled,
          borderRadius: BorderRadius.circular(3),
        ),
      );
}
