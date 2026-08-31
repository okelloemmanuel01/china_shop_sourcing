import 'dart:async';
import 'package:flutter/material.dart';
import '../models/notification_model.dart';
import '../theme/pikup_colors.dart';

/// Classic ride-request popup for drivers.
class RideRequestDialog extends StatefulWidget {
  final PendingRideRequest rideRequest;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const RideRequestDialog({
    super.key,
    required this.rideRequest,
    required this.onAccept,
    required this.onReject,
  });

  @override
  State<RideRequestDialog> createState() => _RideRequestDialogState();
}

class _RideRequestDialogState extends State<RideRequestDialog> {

  late int _secondsRemaining;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _secondsRemaining = widget.rideRequest.secondsRemaining;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _updateCountdown();
    });
  }

  void _close({required VoidCallback action}) {
    _countdownTimer?.cancel();
    if (!mounted) return;
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) => action());
  }

  void _updateCountdown() {
    if (!mounted) return;
    setState(() => _secondsRemaining--);
    if (_secondsRemaining <= 0) {
      _close(action: widget.onReject);
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? PikUpPalette.blackCard : Colors.white;
    final textPrimary = isDark ? context.pikup.accentLight : Colors.black87;
    final textMuted = isDark ? context.pikup.textSecondary : Colors.grey.shade600;
    final progress = (_secondsRemaining / 60).clamp(0.0, 1.0);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: ColoredBox(
          color: surface,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Classic header bar ─────────────────────────────────────
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [context.pikup.accent, context.pikup.heroEnd],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.local_taxi_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'New Ride Request',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'A customer needs a pickup',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 52,
                      height: 52,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CircularProgressIndicator(
                            value: progress,
                            strokeWidth: 3,
                            backgroundColor: Colors.white24,
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Colors.white,
                            ),
                          ),
                          Text(
                            '$_secondsRemaining',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Route card ───────────────────────────────────────
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark
                            ? PikUpPalette.blackElevated
                            : context.pikup.surfaceMuted,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark
                              ? PikUpPalette.blackBorder
                              : Colors.grey.shade200,
                        ),
                      ),
                      child: Column(
                        children: [
                          _RouteStop(
                            dotColor: Colors.green,
                            label: 'Pickup',
                            address: widget.rideRequest.pickupAddress,
                            textColor: textPrimary,
                            mutedColor: textMuted,
                          ),
                          Padding(
                            padding: const EdgeInsets.only(left: 11),
                            child: Row(
                              children: [
                                Container(
                                  width: 2,
                                  height: 28,
                                  color: Colors.grey.shade300,
                                ),
                                const SizedBox(width: 12),
                                Icon(
                                  Icons.swap_vert,
                                  size: 16,
                                  color: textMuted,
                                ),
                              ],
                            ),
                          ),
                          _RouteStop(
                            dotColor: Colors.red.shade600,
                            label: 'Drop-off',
                            address: widget.rideRequest.destinationAddress,
                            textColor: textPrimary,
                            mutedColor: textMuted,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ── Stats row ────────────────────────────────────────
                    Row(
                      children: [
                        Expanded(
                          child: _StatTile(
                            label: 'Distance',
                            value:
                                '${widget.rideRequest.distance.toStringAsFixed(1)} km',
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatTile(
                            label: 'Fare',
                            value:
                                'UGX ${widget.rideRequest.tripCost.toStringAsFixed(0)}',
                            isDark: isDark,
                            highlight: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // ── Customer ───────────────────────────────────────────
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark
                              ? PikUpPalette.blackBorder
                              : Colors.grey.shade200,
                        ),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: context.pikup.accent.withValues(alpha: 0.12),
                            child: Text(
                              widget.rideRequest.clientName.isNotEmpty
                                  ? widget.rideRequest.clientName[0]
                                      .toUpperCase()
                                  : '?',
                              style: TextStyle(
                                color: context.pikup.accent,
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.rideRequest.clientName,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                    color: textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.rideRequest.clientPhone,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.person_outline, color: textMuted),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ── Accept (primary) ─────────────────────────────────
                    SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        onPressed: () => _close(action: widget.onAccept),
                        icon: const Icon(Icons.check_circle_outline),
                        label: const Text(
                          'Accept Ride',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: context.pikup.accent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // ── Reject (secondary) ─────────────────────────────────
                    SizedBox(
                      height: 46,
                      child: OutlinedButton(
                        onPressed: () => _close(action: widget.onReject),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red.shade700,
                          side: BorderSide(color: Colors.red.shade300),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Decline',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RouteStop extends StatelessWidget {
  final Color dotColor;
  final String label;
  final String address;
  final Color textColor;
  final Color mutedColor;

  const _RouteStop({
    required this.dotColor,
    required this.label,
    required this.address,
    required this.textColor,
    required this.mutedColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 10,
          height: 10,
          margin: const EdgeInsets.only(top: 5),
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: mutedColor,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                address,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final bool isDark;
  final bool highlight;

  const _StatTile({
    required this.label,
    required this.value,
    required this.isDark,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: highlight
            ? context.pikup.accent.withValues(alpha: isDark ? 0.35 : 0.08)
            : (isDark ? PikUpPalette.blackElevated : Colors.white),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlight
              ? context.pikup.accent.withValues(alpha: 0.25)
              : (isDark ? PikUpPalette.blackBorder : Colors.grey.shade200),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: isDark ? context.pikup.textSecondary : Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: highlight ? 17 : 15,
              fontWeight: FontWeight.bold,
              color: highlight
                  ? context.pikup.accent
                  : (isDark ? context.pikup.accentLight : Colors.black87),
            ),
          ),
        ],
      ),
    );
  }
}
