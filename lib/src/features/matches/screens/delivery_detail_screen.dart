import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_refresh_bus.dart';
import '../models/delivery_track_models.dart';
import '../models/match_models.dart';
import '../repository/match_repository.dart';
import '../widgets/proof_photo_sheet.dart';

/// Opens the delivery detail where a carrier progresses a match through pickup →
/// in-transit → delivered. The sender sees the same view, read-only.
Future<void> openDeliveryDetail(
  BuildContext context,
  MatchResponse match, {
  required bool viewerIsCarrier,
}) {
  final repo = context.read<MatchRepository>();
  return Navigator.of(context).push(
    MaterialPageRoute(
      settings: const RouteSettings(name: 'delivery_detail'),
      builder: (_) => DeliveryDetailScreen(
        match: match,
        viewerIsCarrier: viewerIsCarrier,
        repository: repo,
      ),
    ),
  );
}

class DeliveryDetailScreen extends StatefulWidget {
  final MatchResponse match;
  final bool viewerIsCarrier;
  final MatchRepository repository;

  const DeliveryDetailScreen({
    super.key,
    required this.match,
    required this.viewerIsCarrier,
    required this.repository,
  });

  @override
  State<DeliveryDetailScreen> createState() => _DeliveryDetailScreenState();
}

class _DeliveryDetailScreenState extends State<DeliveryDetailScreen> {
  final _picker = ImagePicker();
  late MatchResponse _match = widget.match;
  bool _busy = false;
  bool _loadingId = false;
  bool _loadingDeliveryPhoto = false;

  // 0=awaiting pickup, 1=picked up, 2=in transit, 3=carrier delivered
  // (awaiting sender confirmation), 4=confirmed/complete.
  int get _stage =>
      deliveryStageForStatus(_match.status, _match.hasPickupPhoto);

  String? get _routeLabel {
    final from = _match.pickupArea?.trim();
    final to = _match.deliveryArea?.trim();
    if (from != null && from.isNotEmpty && to != null && to.isNotEmpty) {
      return '$from  →  $to';
    }
    return from?.isNotEmpty == true ? from : to;
  }

  /// Runs [action] and adopts the returned match. True when it succeeded.
  Future<bool> _runAction(Future<MatchResponse> Function() action) async {
    setState(() => _busy = true);
    try {
      final updated = await action();
      if (!mounted) return false;
      setState(() {
        _match = updated;
        _busy = false;
      });
      // Keep the delivery list's chip + progress bar in sync.
      AppRefreshBus.instance.emit(RefreshTopic.deliveries);
      return true;
    } catch (e) {
      if (!mounted) return false;
      setState(() => _busy = false);
      _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
      return false;
    }
  }

  Future<void> _confirmPickup() async {
    final source = await _chooseSource();
    if (source == null || !mounted) return;
    final file = await _picker.pickImage(source: source, imageQuality: 85);
    if (file == null || !mounted) return;
    final ok = await _runAction(
      () => widget.repository.uploadPickupPhoto(_match.id, File(file.path)),
    );
    if (ok && mounted) _snack('Pickup confirmed');
  }

  Future<void> _startDelivery() async {
    final ok = await _runAction(() => widget.repository.startMatch(_match.id));
    if (ok && mounted) _snack('Delivery started');
  }

  // Proof of delivery: the carrier photographs the drop-off while in transit.
  // Uploading only attaches the photo; "Mark as delivered" then completes.
  Future<void> _addDeliveryPhoto() async {
    final path = await ProofPhotoSheet.show(
      context,
      title: 'Proof of delivery',
      description:
          'Photograph the items at drop-off. You can mark the delivery as '
          'done once the photo is uploaded.',
      actionLabel: 'Upload photo',
    );
    if (path == null || !mounted) return;
    final uploaded = await _runAction(
      () => widget.repository.uploadDeliveryPhoto(_match.id, File(path)),
    );
    if (uploaded && mounted) _snack('Delivery photo added');
  }

  Future<void> _markDelivered() async {
    setState(() => _busy = true);
    try {
      final updated = await widget.repository.completeMatch(_match.id);
      if (!mounted) return;
      setState(() {
        _match = updated;
        _busy = false;
      });
      AppRefreshBus.instance.emit(RefreshTopic.deliveries);
      _snack('Marked as delivered — awaiting confirmation');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (e.errorCode == 'DELIVERY_PHOTO_REQUIRED' ||
          e.errorCode == 'BIZ_019') {
        // The server has no photo for this match — take the carrier back to
        // the photo step instead of a generic failure.
        _snack('Add a delivery photo first', isError: true);
        await _addDeliveryPhoto();
        return;
      }
      _snack(e.message, isError: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  // Fresh signed URL each time — they expire.
  Future<void> _viewDeliveryPhoto() async {
    setState(() => _loadingDeliveryPhoto = true);
    try {
      final url = await widget.repository.getDeliveryPhotoUrl(_match.id);
      if (!mounted) return;
      setState(() => _loadingDeliveryPhoto = false);
      await showSignedPhotoViewer(context, url, title: 'Delivery photo');
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingDeliveryPhoto = false);
      _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  // Sender confirms the carrier's delivery, completing the match.
  Future<void> _confirmDelivery() async {
    final ok = await _runAction(
      () => widget.repository.confirmDelivery(_match.id),
    );
    if (ok && mounted) _snack('Delivery confirmed');
  }

  // Fetch a fresh short-lived signed URL for the receiver's ID and open it
  // full-screen so the carrier can compare it against the person in front of them.
  Future<void> _viewReceiverId() async {
    setState(() => _loadingId = true);
    try {
      final url = await widget.repository.getReceiverIdPhotoUrl(_match.id);
      if (!mounted) return;
      setState(() => _loadingId = false);
      await showReceiverIdViewer(context, url, receiver: _match.receiver);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingId = false);
      _snack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  Future<ImageSource?> _chooseSource() {
    return showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final bg = isDark ? AppColors.darkSurface : Colors.white;
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: const Text(
                    'Photo library',
                    style: TextStyle(fontFamily: 'Manrope'),
                  ),
                  onTap: () => Navigator.pop(ctx, ImageSource.gallery),
                ),
                ListTile(
                  leading: const Icon(Icons.camera_alt_outlined),
                  title: const Text(
                    'Camera',
                    style: TextStyle(fontFamily: 'Manrope'),
                  ),
                  onTap: () => Navigator.pop(ctx, ImageSource.camera),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _snack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontFamily: 'Manrope')),
        backgroundColor: isError ? AppColors.error : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.darkBackground : AppColors.background;
    final textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.textPrimary;
    final textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;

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
          'Delivery',
          style: TextStyle(
            fontFamily: 'Manrope',
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: textPrimary,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          if (_routeLabel != null) ...[
            Text(
              _routeLabel!,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 16),
          ],
          _StageTracker(stage: _stage, isDark: isDark),
          const SizedBox(height: 20),
          _SectionLabel('Items', textSecondary: textSecondary),
          const SizedBox(height: 8),
          ..._match.matchedItems.map(
            (it) => _ItemRow(
              name: it.itemName,
              trailing:
                  '${_fmtQty(it.quantity)} × \$${it.pricePerItem.toStringAsFixed(2)}',
              isDark: isDark,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Total',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: textSecondary,
                ),
              ),
              Text(
                '\$${_match.totalPrice.toStringAsFixed(2)}',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: textPrimary,
                ),
              ),
            ],
          ),
          // Receiver ID check — only for the carrier, only while delivering
          // (in transit), and only when a third-party receiver was designated.
          if (widget.viewerIsCarrier &&
              _match.receiverNeeded &&
              _stage == 2) ...[
            const SizedBox(height: 24),
            _ReceiverVerifyCard(
              receiver: _match.receiver,
              loading: _loadingId,
              isDark: isDark,
              onView: _viewReceiverId,
            ),
          ],
          if (_match.hasDeliveryPhoto) ...[
            const SizedBox(height: 24),
            _ViewPhotoButton(
              label: 'View delivery photo',
              loading: _loadingDeliveryPhoto,
              onPressed: _viewDeliveryPhoto,
            ),
          ],
          const SizedBox(height: 24),
          _buildAction(isDark, textSecondary),
        ],
      ),
    );
  }

  // Carrier: one action per stage (through "mark delivered"). Sender: a confirm
  // action once the carrier has delivered, otherwise a read-only note.
  Widget _buildAction(bool isDark, Color textSecondary) {
    if (!widget.viewerIsCarrier) {
      if (_stage == 3) {
        return _ActionButton(
          label: 'Confirm delivery',
          busy: _busy,
          onPressed: _confirmDelivery,
        );
      }
      return _ReadOnlyNote(stage: _stage, isDark: isDark);
    }
    return switch (_stage) {
      0 => _ActionButton(
        label: 'Confirm pickup',
        busy: _busy,
        onPressed: _confirmPickup,
      ),
      1 => _ActionButton(
        label: 'Start delivery',
        busy: _busy,
        onPressed: _startDelivery,
      ),
      2 when !_match.hasDeliveryPhoto => _ActionButton(
        label: 'Add delivery photo',
        busy: _busy,
        onPressed: _addDeliveryPhoto,
      ),
      2 => Column(
        children: [
          _ActionButton(
            label: 'Mark as delivered',
            busy: _busy,
            onPressed: _markDelivered,
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: _busy ? null : _addDeliveryPhoto,
            child: Text(
              'Retake photo',
              style: TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w700,
                color: context.primaryFg,
              ),
            ),
          ),
        ],
      ),
      _ => _ReadOnlyNote(stage: _stage, isDark: isDark),
    };
  }

  String _fmtQty(double q) => q % 1 == 0 ? q.toStringAsFixed(0) : q.toString();
}

class _StageTracker extends StatelessWidget {
  final int stage; // 0..4
  final bool isDark;
  const _StageTracker({required this.stage, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final track = isDark ? AppColors.darkBorder : const Color(0xFFEEF0F3);
    final textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: List.generate(deliveryStageLabels.length, (i) {
            final isActive = i <= stage;
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : 4),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: 5,
                  decoration: BoxDecoration(
                    color: isActive ? AppColors.primary : track,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 8),
        Row(
          children: List.generate(deliveryStageLabels.length, (i) {
            final isActive = i <= stage;
            return Expanded(
              child: Text(
                deliveryStageLabels[i],
                textAlign: i == 0
                    ? TextAlign.left
                    : (i == deliveryStageLabels.length - 1
                          ? TextAlign.right
                          : TextAlign.center),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 9,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                  color: isActive ? context.primaryFg : textSecondary,
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final bool busy;
  final VoidCallback onPressed;
  const _ActionButton({
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: busy ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.onPrimary,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: busy
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.onPrimary,
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Manrope',
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
    );
  }
}

class _ViewPhotoButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback onPressed;
  const _ViewPhotoButton({
    required this.label,
    required this.loading,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: OutlinedButton.icon(
        onPressed: loading ? null : onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: context.primaryFg,
          side: BorderSide(color: AppColors.primary.withValues(alpha: 0.5)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        icon: loading
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.primary,
                ),
              )
            : const Icon(Icons.photo_outlined, size: 18),
        label: Text(
          label,
          style: const TextStyle(
            fontFamily: 'Manrope',
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _ReadOnlyNote extends StatelessWidget {
  final int stage;
  final bool isDark;
  const _ReadOnlyNote({required this.stage, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;
    final msg = switch (stage) {
      0 => 'Waiting for the carrier to confirm pickup.',
      1 => 'The carrier has picked up your items.',
      2 => 'Your items are on the way.',
      3 => 'Delivered — waiting for the sender to confirm.',
      _ => 'This delivery is complete.',
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        msg,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'Manrope',
          fontSize: 12.5,
          height: 1.4,
          color: textSecondary,
        ),
      ),
    );
  }
}

/// Prompts the carrier to check the receiver's ID before marking delivered.
class _ReceiverVerifyCard extends StatelessWidget {
  final MatchReceiverInfo? receiver;
  final bool loading;
  final bool isDark;
  final VoidCallback onView;

  const _ReceiverVerifyCard({
    required this.receiver,
    required this.loading,
    required this.isDark,
    required this.onView,
  });

  @override
  Widget build(BuildContext context) {
    final textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.textPrimary;
    final textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;
    final name = receiver?.fullName ?? '';
    final phone = receiver?.phone ?? '';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.badge_outlined,
                size: 18,
                color: AppColors.warning,
              ),
              const SizedBox(width: 8),
              Text(
                'Verify receiver',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Check this ID against the person receiving the items before you '
            'mark the delivery as done.',
            style: TextStyle(
              fontFamily: 'Manrope',
              fontSize: 12,
              height: 1.4,
              color: textSecondary,
            ),
          ),
          if (name.isNotEmpty || phone.isNotEmpty) ...[
            const SizedBox(height: 12),
            if (name.isNotEmpty)
              _kv(
                Icons.person_outline_rounded,
                name,
                textPrimary,
                textSecondary,
              ),
            if (phone.isNotEmpty)
              _kv(Icons.phone_outlined, phone, textPrimary, textSecondary),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              onPressed: loading ? null : onView,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.warning,
                side: BorderSide(
                  color: AppColors.warning.withValues(alpha: 0.6),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.warning,
                      ),
                    )
                  : const Icon(Icons.image_outlined, size: 18),
              label: const Text(
                'View ID photo',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kv(IconData icon, String value, Color primary, Color secondary) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(icon, size: 15, color: secondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen, zoomable viewer for the receiver's ID photo (signed URL).
Future<void> showReceiverIdViewer(
  BuildContext context,
  String url, {
  MatchReceiverInfo? receiver,
}) {
  final title = receiver?.fullName.isNotEmpty == true
      ? receiver!.fullName
      : 'Receiver ID';
  return showSignedPhotoViewer(
    context,
    url,
    title: title,
    errorText:
        'Could not load the ID photo. The link may have expired — '
        'close and try again.',
  );
}

/// Full-screen, zoomable viewer for a private photo behind a signed URL.
Future<void> showSignedPhotoViewer(
  BuildContext context,
  String url, {
  required String title,
  String errorText =
      'Could not load the photo. The link may have expired — '
      'close and try again.',
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      settings: const RouteSettings(name: 'proof_photo_viewer'),
      fullscreenDialog: true,
      builder: (viewerContext) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          // The global AppBarTheme sets iconTheme, which takes precedence over
          // foregroundColor — without this override the close button renders in
          // near-black on the black bar and looks like there's no way out.
          iconTheme: const IconThemeData(color: Colors.white),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.close_rounded, color: Colors.white),
            tooltip: MaterialLocalizations.of(viewerContext).closeButtonTooltip,
            onPressed: () => Navigator.of(viewerContext).pop(),
          ),
          title: Text(
            title,
            style: const TextStyle(
              fontFamily: 'Manrope',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        body: Center(
          child: InteractiveViewer(
            minScale: 0.8,
            maxScale: 4,
            child: Image.network(
              url,
              fit: BoxFit.contain,
              loadingBuilder: (ctx, child, progress) {
                if (progress == null) return child;
                return const CircularProgressIndicator(color: Colors.white);
              },
              errorBuilder: (ctx, error, stack) => Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  errorText,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Manrope',
                    color: Colors.white70,
                    height: 1.4,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _SectionLabel extends StatelessWidget {
  final String text;
  final Color textSecondary;
  const _SectionLabel(this.text, {required this.textSecondary});

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TextStyle(
      fontFamily: 'Manrope',
      fontSize: 11,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.6,
      color: textSecondary,
    ),
  );
}

class _ItemRow extends StatelessWidget {
  final String name;
  final String trailing;
  final bool isDark;
  const _ItemRow({
    required this.name,
    required this.trailing,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.textPrimary;
    final textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.textSecondary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                name,
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
            ),
            Text(
              trailing,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 11,
                color: textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
