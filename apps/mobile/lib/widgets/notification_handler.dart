import 'package:flutter/material.dart';
import '../../theme/pikup_colors.dart';
import 'package:provider/provider.dart';
import '../models/ride.dart';
import '../providers/auth_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/ride_provider.dart';
import '../widgets/ride_request_dialog.dart';

/// Manages displaying ride request notifications and dialogs
/// Should be placed near the top of the app widget tree
class NotificationHandler extends StatefulWidget {
  final Widget child;

  const NotificationHandler({
    super.key,
    required this.child,
  });

  @override
  State<NotificationHandler> createState() => _NotificationHandlerState();
}

class _NotificationHandlerState extends State<NotificationHandler> {
  int? _currentRideDialogId;

  @override
  Widget build(BuildContext context) {
    return Consumer<RideNotificationProvider>(
      builder: (context, rideNotifProvider, child) {
        // Check if we need to show a new ride request dialog
        // Show the most recent ride request
        if (rideNotifProvider.pendingRides.isNotEmpty &&
            _currentRideDialogId == null &&
            !_isDialogAlreadyOpen(context)) {
          // Get the newest pending ride
          final newestRide = rideNotifProvider.pendingRides.first;
          
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _currentRideDialogId == null) {
              _showRideRequestDialog(context, newestRide, rideNotifProvider);
            }
          });
        }

        return PopScope(
          canPop: true,
          onPopInvokedWithResult: (didPop, result) {
            // Clear any pending dialogs when navigating back
            _currentRideDialogId = null;
          },
          child: widget.child,
        );
      },
    );
  }

  void _showRideRequestDialog(
    BuildContext context,
    dynamic rideRequest,
    RideNotificationProvider provider,
  ) {
    _currentRideDialogId = rideRequest.rideId;

    showDialog(
      context: context,
      barrierDismissible: false, // Don't allow dismissing by tapping outside
      builder: (BuildContext dialogContext) {
        return RideRequestDialog(
          rideRequest: rideRequest,
          onAccept: () async {
            _currentRideDialogId = null;
            provider.acceptRide(rideRequest.rideId);
            final auth = context.read<AuthProvider>();
            final rides = context.read<RideProvider>();
            if (auth.user != null) {
              Ride? sourceRide;
              for (final pending in rides.pendingRides) {
                if (pending.id == rideRequest.rideId) {
                  sourceRide = pending;
                  break;
                }
              }
              final ok = await rides.acceptRide(
                rideRequest.rideId,
                auth.user!.id!,
                sourceRide: sourceRide,
              );
              if (ok) {
                rides.startBroadcastingLocation(rideRequest.rideId);
              }
            }
          },
          onReject: () {
            _currentRideDialogId = null;
            provider.rejectRide(rideRequest.rideId);
          },
        );
      },
    ).then((_) {
      // Reset when dialog is closed
      if (_currentRideDialogId == rideRequest.rideId) {
        _currentRideDialogId = null;
      }
    });
  }

  /// Check if a dialog is already open
  bool _isDialogAlreadyOpen(BuildContext context) {
    return ModalRoute.of(context)?.isCurrent == false;
  }
}

/// Mini notification banner that appears at the top for quick reference
/// Shows when new notifications arrive
class NotificationBanner extends StatefulWidget {
  final String title;
  final String message;
  final Duration duration;
  final Color backgroundColor;
  final VoidCallback? onTap;

  const NotificationBanner({
    super.key,
    required this.title,
    required this.message,
    this.duration = const Duration(seconds: 4),
    this.backgroundColor = Colors.black87,
    this.onTap,
  });

  @override
  State<NotificationBanner> createState() => _NotificationBannerState();
}

class _NotificationBannerState extends State<NotificationBanner>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

    _controller.forward();

    Future.delayed(widget.duration, _dismiss);
  }

  // Track whether the banner has been removed to avoid double-removal
  bool _dismissed = false;

  void _dismiss() {
    if (mounted && !_dismissed) {
      _dismissed = true;
      _controller.reverse().then((_) {
        if (mounted) {
          // Use rootNavigator: false to only pop the banner overlay, not the route
          Navigator.of(context, rootNavigator: false).pop();
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _slideAnimation,
      child: GestureDetector(
        onTap: widget.onTap ?? _dismiss,
        child: Container(
          color: widget.backgroundColor,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.message,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Overlay notification that appears in the bottom right corner
class OverlayNotification {
  static Future<void> show(
    BuildContext context, {
    required String title,
    required String message,
    Duration duration = const Duration(seconds: 3),
    Color? backgroundColor,
    IconData icon = Icons.notifications,
  }) async {
    final bg = backgroundColor ?? context.pikup.accent;
    final overlay = Overlay.of(context);
    
    OverlayEntry? entry;
    
    entry = OverlayEntry(
      builder: (context) => Positioned(
        bottom: 20,
        right: 20,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 300),
          builder: (context, value, child) {
            return Transform.translate(
              offset: Offset(300 * (1 - value), 0),
              child: Opacity(
                opacity: value,
                child: child,
              ),
            );
          },
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            constraints: const BoxConstraints(maxWidth: 300),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  color: Colors.white,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        message,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    overlay.insert(entry);

    await Future.delayed(duration);

    // Safely remove — entry may already be removed if widget was disposed
    try {
      entry.remove();
    } catch (_) {}
  }
}
