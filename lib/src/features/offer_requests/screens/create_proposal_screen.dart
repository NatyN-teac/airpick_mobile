import 'package:flutter/material.dart';
import '../../../core/utils/app_logger.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/app_colors.dart';
import '../../airports/models/airport.dart';
import '../../airports/repository/airport_repository.dart';
import '../../offers/models/offer_models.dart';
import '../../offers/widgets/form_widgets.dart';
import '../../offers/widgets/meetup_places_field.dart';
import '../../../core/utils/verification_gate.dart';
import '../../../core/utils/form_validation.dart';
import '../cubit/create_proposal_cubit.dart';
import '../cubit/create_proposal_state.dart';
import '../models/offer_request_models.dart';
import '../repository/offer_request_repository.dart';

// Opens the proposal flow. A flight is created first, then the proposal.
// [onSent] fires after a successful submission (e.g. to drop the now-non-open
// request from the browse list).
Future<void> openCreateProposal(
  BuildContext context,
  OfferRequestResponse request, {
  VoidCallback? onSent,
}) async {
  if (!await requireVerified(
        context,
        action: l10n(context).verifyActionSendProposal,
      ) ||
      !context.mounted) {
    return;
  }

  Navigator.of(context).push(
    MaterialPageRoute(
      settings: const RouteSettings(name: 'create_proposal'),
      builder: (_) => BlocProvider(
        create: (ctx) => CreateProposalCubit(
          airports: ctx.read<AirportRepository>(),
          offerRequests: ctx.read<OfferRequestRepository>(),
          request: request,
        )..loadAirports(),
        child: CreateProposalScreen(onSent: onSent),
      ),
    ),
  );
}

class CreateProposalScreen extends StatelessWidget {
  final VoidCallback? onSent;
  const CreateProposalScreen({super.key, this.onSent});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.darkBackground : AppColors.background;
    final l = l10n(context);
    final textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.textPrimary;

    return BlocConsumer<CreateProposalCubit, CreateProposalState>(
      listenWhen: (p, c) => c.created && !p.created,
      listener: (context, state) {
        onSent?.call();
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l.createProposalSent,
              style: const TextStyle(fontFamily: 'Manrope'),
            ),
            backgroundColor: AppColors.success,
          ),
        );
      },
      builder: (context, state) {
        final cubit = context.read<CreateProposalCubit>();
        return Scaffold(
          backgroundColor: bg,
          appBar: AppBar(
            backgroundColor: bg,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: IconButton(
              icon: Icon(Icons.arrow_back_rounded, color: textPrimary),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: Text(
              l.sendProposal,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: textPrimary,
                letterSpacing: -0.3,
              ),
            ),
          ),
          body: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              18,
              8,
              18,
              MediaQuery.of(context).padding.bottom +
                  MediaQuery.of(context).viewInsets.bottom +
                  48,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Your flight ─────────────────────────────────────
                _SectionTitle(l.yourFlight, isDark: isDark),
                const SizedBox(height: 8),
                if (state.airportsLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primary,
                      ),
                    ),
                  )
                else ...[
                  // Constrain airports to the request's countries so the carrier
                  // can only pick a flight matching the requested route.
                  FormLabel(
                    'From  ·  ${cubit.request.sourceCountry}',
                    isDark: isDark,
                  ),
                  const SizedBox(height: 6),
                  AirportPicker(
                    isDark: isDark,
                    airports: _airportsIn(
                      state.airports,
                      cubit.request.sourceCountry,
                    ),
                    selected: state.fromAirport,
                    hint: l.airportInCountry(cubit.request.sourceCountry),
                    onSelected: cubit.setFromAirport,
                  ),
                  const SizedBox(height: 10),
                  FormLabel(
                    'To  ·  ${cubit.request.destinationCountry}',
                    isDark: isDark,
                  ),
                  const SizedBox(height: 6),
                  AirportPicker(
                    isDark: isDark,
                    airports: _airportsIn(
                      state.airports,
                      cubit.request.destinationCountry,
                    ),
                    selected: state.toAirport,
                    hint: l.airportInCountry(cubit.request.destinationCountry),
                    onSelected: cubit.setToAirport,
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DateTimeTile(
                        isDark: isDark,
                        label: l.departureDate,
                        value: state.departureDate,
                        onTap: () async {
                          final d = await _pickDate(
                            context,
                            state.departureDate,
                          );
                          if (d != null) cubit.setDepartureDate(d);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DateTimeTile(
                        isDark: isDark,
                        label: l.departureTime,
                        isTime: true,
                        timeValue: state.departureTime,
                        onTap: () async {
                          final t = await showTimePicker(
                            context: context,
                            initialTime: state.departureTime ?? TimeOfDay.now(),
                          );
                          if (t != null) cubit.setDepartureTime(t);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DateTimeTile(
                        isDark: isDark,
                        label: l.arrivalDate,
                        value: state.arrivalDate,
                        onTap: () async {
                          final d = await _pickDate(
                            context,
                            state.arrivalDate,
                            first: state.departureDate,
                          );
                          if (d != null) cubit.setArrivalDate(d);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DateTimeTile(
                        isDark: isDark,
                        label: l.arrivalTime,
                        isTime: true,
                        timeValue: state.arrivalTime,
                        onTap: () async {
                          final t = await showTimePicker(
                            context: context,
                            initialTime: state.arrivalTime ?? TimeOfDay.now(),
                          );
                          if (t != null) cubit.setArrivalTime(t);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // ── Pickup / delivery ───────────────────────────────
                _SectionTitle(l.pickupDelivery, isDark: isDark),
                const SizedBox(height: 8),
                FormLabel(l.pickupArea, isDark: isDark),
                const SizedBox(height: 4),
                _FieldHint(l.pickupAreaHelp, isDark: isDark),
                const SizedBox(height: 6),
                FormTextField(
                  isDark: isDark,
                  hint: l.offerDeliveryHint,
                  onChanged: cubit.setPickupArea,
                  errorText: state.pickupError,
                ),
                const SizedBox(height: 10),
                FormLabel(l.deliveryArea, isDark: isDark),
                const SizedBox(height: 6),
                FormTextField(
                  isDark: isDark,
                  hint: l.offerPickupHint,
                  onChanged: cubit.setDeliveryArea,
                  errorText: state.deliveryError,
                ),
                const SizedBox(height: 20),

                // ── Meetup places ─────────────────────────────────────
                _SectionTitle(l.meetupPlaces, isDark: isDark),
                const SizedBox(height: 4),
                _FieldHint(l.meetupHelp, isDark: isDark),
                const SizedBox(height: 8),
                MeetupPlacesField(
                  isDark: isDark,
                  places: state.meetupPlaces,
                  onAdd: cubit.addMeetupPlace,
                  onRemove: cubit.removeMeetupPlace,
                ),
                const SizedBox(height: 20),

                // ── Payment methods ─────────────────────────────────
                _SectionTitle(l.paymentMethods, isDark: isDark),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: PaymentMethod.values.map((m) {
                      final active = state.paymentMethods.contains(m);
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onTap: () => cubit.togglePaymentMethod(m),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? AppColors.primary.withValues(alpha: 0.12)
                                  : (isDark
                                        ? AppColors.darkSurface
                                        : AppColors.surface),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: active
                                    ? AppColors.primary
                                    : (isDark
                                          ? AppColors.darkBorder
                                          : AppColors.border),
                              ),
                            ),
                            child: Text(
                              m.label,
                              style: TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: active
                                    ? context.primaryFg
                                    : (isDark
                                          ? AppColors.darkTextSecondary
                                          : AppColors.textSecondary),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 20),

                // ── Currency ────────────────────────────────────────
                _SectionTitle(l.offerCurrency, isDark: isDark),
                const SizedBox(height: 8),
                FormLabel(l.proposalCurrency, isDark: isDark),
                const SizedBox(height: 6),
                FormDropdown<Currency>(
                  isDark: isDark,
                  value: state.currency,
                  options: Currency.values,
                  label: (c) => c.label,
                  onChanged: cubit.setCurrency,
                ),
                const SizedBox(height: 20),

                // ── Items + prices ──────────────────────────────────
                Row(
                  children: [
                    _SectionTitle(l.priceTheItems, isDark: isDark),
                    const Spacer(),
                    if (state.partialAllowed)
                      Text(
                        l.partialAllowed,
                        style: const TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 11,
                          color: AppColors.info,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                // Scrollable when there are many items so the form stays compact
                if (state.items.length <= 3)
                  ...state.items.map(
                    (d) => _ItemPriceRow(
                      draft: d,
                      isDark: isDark,
                      currencySymbol: state.currency.symbol,
                      canDeselect: state.partialAllowed,
                      onToggle: () => cubit.toggleItem(d.item.id),
                      onPrice: (v) => cubit.setItemPrice(d.item.id, v),
                    ),
                  )
                else
                  SizedBox(
                    height: 260,
                    child: ListView.builder(
                      padding: EdgeInsets.zero,
                      itemCount: state.items.length,
                      itemBuilder: (_, i) {
                        final d = state.items[i];
                        return _ItemPriceRow(
                          draft: d,
                          isDark: isDark,
                          currencySymbol: state.currency.symbol,
                          canDeselect: state.partialAllowed,
                          onToggle: () => cubit.toggleItem(d.item.id),
                          onPrice: (v) => cubit.setItemPrice(d.item.id, v),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 12),

                // ── Note ────────────────────────────────────────────
                FormLabel(l.offerNoteOptional, isDark: isDark),
                const SizedBox(height: 6),
                FormTextField(
                  isDark: isDark,
                  hint: l.proposalNoteHint,
                  maxLines: 2,
                  onChanged: cubit.setNote,
                ),
                const SizedBox(height: 24),

                if (state.error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      state.error!,
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 12,
                        color: AppColors.error,
                      ),
                    ),
                  ),

                // ── Submit ──────────────────────────────────────────
                Row(
                  children: [
                    Text(
                      '${l.totalLabel}  ${state.currency.symbol}${state.total.toStringAsFixed(2)} ${state.currency.apiValue}',
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                    if (state.isPartial) ...[
                      const SizedBox(width: 8),
                      const Text(
                        '· Partial',
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 11,
                          color: AppColors.info,
                        ),
                      ),
                    ],
                    const Spacer(),
                    GestureDetector(
                      onTap: state.submitting
                          ? null
                          : () {
                              if (state.isValid) {
                                cubit.submit();
                              } else {
                                appLogger.w(
                                  "What is the error: ${cubit.markErrors()}",
                                );
                                showMissingFields(context, cubit.markErrors());
                              }
                            },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 28,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          gradient: state.isValid
                              ? AppColors.primaryGradient
                              : null,
                          color: state.isValid
                              ? null
                              : (isDark
                                    ? AppColors.darkBorder
                                    : const Color(0xFFE2E8F0)),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: state.submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.onPrimary,
                                ),
                              )
                            : Text(
                                l.submit,
                                style: TextStyle(
                                  fontFamily: 'Manrope',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: state.isValid
                                      ? AppColors.onPrimary
                                      : AppColors.textDisabled,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Airports whose country matches the request's country (case-insensitive).
  List<Airport> _airportsIn(List<Airport> all, String country) {
    final c = country.trim().toLowerCase();
    return all.where((a) => a.country.trim().toLowerCase() == c).toList();
  }

  Future<DateTime?> _pickDate(
    BuildContext context,
    DateTime? initial, {
    DateTime? first,
  }) {
    final firstDate = first ?? DateTime.now();
    final init = (initial != null && !initial.isBefore(firstDate))
        ? initial
        : firstDate;
    return showDatePicker(
      context: context,
      initialDate: init,
      firstDate: firstDate,
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  final bool isDark;
  const _SectionTitle(this.text, {required this.isDark});

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontFamily: 'Manrope',
      fontSize: 15,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.2,
      color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
    ),
  );
}

class _FieldHint extends StatelessWidget {
  final String text;
  final bool isDark;
  const _FieldHint(this.text, {required this.isDark});

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontFamily: 'Manrope',
      fontSize: 11,
      height: 1.35,
      color: isDark ? AppColors.darkTextTertiary : AppColors.textTertiary,
    ),
  );
}

class _ItemPriceRow extends StatelessWidget {
  final ProposalItemDraft draft;
  final bool isDark;
  final String currencySymbol;
  final bool canDeselect;
  final VoidCallback onToggle;
  final ValueChanged<double> onPrice;

  const _ItemPriceRow({
    required this.draft,
    required this.isDark,
    required this.currencySymbol,
    required this.canDeselect,
    required this.onToggle,
    required this.onPrice,
  });

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? AppColors.darkSurface : AppColors.surface;
    final border = isDark ? AppColors.darkBorder : AppColors.border;
    final textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.textPrimary;
    final textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: draft.selected ? AppColors.primary : border,
          width: draft.selected ? 1.3 : 1,
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: canDeselect ? onToggle : null,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: draft.selected ? AppColors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: draft.selected ? AppColors.primary : border,
                ),
              ),
              child: draft.selected
                  ? const Icon(
                      Icons.check_rounded,
                      size: 13,
                      color: AppColors.onPrimary,
                    )
                  : null,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  draft.item.name,
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: textPrimary,
                  ),
                ),
                Text(
                  '× ${draft.item.quantity}',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 10,
                    color: textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 96,
            child: TextField(
              enabled: draft.selected,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (v) => onPrice(double.tryParse(v) ?? 0),
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 13,
                color: textPrimary,
              ),
              decoration: InputDecoration(
                prefixText: '$currencySymbol ',
                prefixStyle: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 13,
                  color: textPrimary,
                ),
                hintText: l10n(context).priceLabel,
                hintStyle: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 12,
                  color: isDark
                      ? AppColors.darkTextTertiary
                      : AppColors.textTertiary,
                ),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
                filled: true,
                fillColor: isDark ? AppColors.darkBackground : Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(
                    color: AppColors.primary,
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
