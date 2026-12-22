import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/services/dispatch_service.dart';
import '../../../../shared/utils/error_display.dart';

/// Live list of unclaimed delivery requests (formerly a single hardcoded
/// request with a fake 15s countdown). Riders browse pending dispatches in
/// realtime and race to accept -- accept_dispatch() in
/// supabase/dispatch_schema.sql makes the actual claim atomic, so if two
/// riders tap Accept on the same request only one wins; the loser gets a
/// friendly "no longer available" message and the item disappears from
/// their list once its status flips away from pending.
class DeliveryRequestScreen extends StatefulWidget {
  const DeliveryRequestScreen({super.key});

  @override
  State<DeliveryRequestScreen> createState() => _DeliveryRequestScreenState();
}

class _DeliveryRequestScreenState extends State<DeliveryRequestScreen> {
  final Set<String> _dismissed = {};
  final Set<String> _accepting = {};
  String? _error;

  Future<void> _accept(Dispatch d) async {
    setState(() {
      _error = null;
      _accepting.add(d.id);
    });
    try {
      await DispatchService.acceptDispatch(d.id);
      if (!mounted) return;
      context.push(AppRoutes.liveTracking, extra: {'dispatchId': d.id});
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _accepting.remove(d.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        title: Text('Delivery Requests', style: AppTextStyles.h3),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: AppColors.border, height: 1),
        ),
      ),
      body: StreamBuilder<List<Dispatch>>(
        stream: DispatchService.pendingDispatchesStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSizes.pagePadding),
                child: Text(
                  'Could not load requests: ${snapshot.error}',
                  style: AppTextStyles.bodyMedium.copyWith(color: AppColors.error),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final requests = (snapshot.data ?? []).where((d) => !_dismissed.contains(d.id)).toList();

          return ListView(
            padding: const EdgeInsets.all(AppSizes.pagePadding),
            children: [
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: AppColors.errorLight, borderRadius: BorderRadius.circular(AppSizes.radiusSm)),
                  child: Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
                ),
                const SizedBox(height: AppSizes.sm),
              ],
              if (requests.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSizes.xxl),
                  child: Column(
                    children: [
                      const Icon(Icons.inbox_outlined, size: 48, color: AppColors.lightText),
                      const SizedBox(height: AppSizes.sm),
                      Text('No pending requests right now', style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText)),
                    ],
                  ),
                )
              else
                ...requests.map((d) => _RequestCard(
                      dispatch: d,
                      isAccepting: _accepting.contains(d.id),
                      onAccept: () => _accept(d),
                      onReject: () => setState(() => _dismissed.add(d.id)),
                    )),
            ],
          );
        },
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  final Dispatch dispatch;
  final bool isAccepting;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  const _RequestCard({
    required this.dispatch,
    required this.isAccepting,
    required this.onAccept,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppSizes.md),
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppSizes.radiusLg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _RequestDetailRow(
            icon: Icons.location_on_outlined,
            label: 'Pickup',
            value: dispatch.pickup,
            iconColor: AppColors.primaryBlue,
          ),
          const Divider(height: AppSizes.lg),
          _RequestDetailRow(
            icon: Icons.location_on_rounded,
            label: 'Drop-off',
            value: dispatch.dropoff,
            iconColor: AppColors.error,
          ),
          const Divider(height: AppSizes.lg),
          Row(
            children: [
              Expanded(
                child: _RequestDetailRow(
                  icon: Icons.inventory_2_outlined,
                  label: 'Package',
                  value: dispatch.packageType,
                  iconColor: AppColors.greyText,
                ),
              ),
              Expanded(
                child: _RequestDetailRow(
                  icon: Icons.payments_outlined,
                  label: 'Amount',
                  value: '₦${dispatch.amount.toStringAsFixed(0)}',
                  iconColor: AppColors.success,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSizes.md),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: isAccepting ? null : onReject,
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.error),
                    foregroundColor: AppColors.error,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
                  ),
                  child: Text('Reject', style: AppTextStyles.labelLarge.copyWith(color: AppColors.error)),
                ),
              ),
              const SizedBox(width: AppSizes.md),
              Expanded(
                child: ElevatedButton(
                  onPressed: isAccepting ? null : onAccept,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.success,
                    minimumSize: const Size(0, 48),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
                  ),
                  child: isAccepting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation(Colors.white)),
                        )
                      : Text('Accept', style: AppTextStyles.labelLarge.copyWith(color: AppColors.white)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RequestDetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color iconColor;

  const _RequestDetailRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: iconColor, size: 22),
        const SizedBox(width: AppSizes.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppTextStyles.caption),
              Text(value, style: AppTextStyles.labelMedium, overflow: TextOverflow.ellipsis, maxLines: 2),
            ],
          ),
        ),
      ],
    );
  }
}
