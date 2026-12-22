import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/services/dispatch_service.dart';
import '../../../../shared/widgets/mhu_button.dart';
import '../../../../shared/utils/error_display.dart';
import '../../../../shared/utils/pin_flow.dart';

class PriceCalculatorScreen extends StatefulWidget {
  final String pickup;
  final String dropoff;
  final String package;
  final String delivery;
  final double? distanceKm;
  final double? durationMinutes;
  final double? pickupLat;
  final double? pickupLng;
  final double? dropoffLat;
  final double? dropoffLng;

  const PriceCalculatorScreen({
    super.key,
    required this.pickup,
    required this.dropoff,
    required this.package,
    required this.delivery,
    this.distanceKm,
    this.durationMinutes,
    this.pickupLat,
    this.pickupLng,
    this.dropoffLat,
    this.dropoffLng,
  });

  @override
  State<PriceCalculatorScreen> createState() =>
      _PriceCalculatorScreenState();
}

class _PriceCalculatorScreenState extends State<PriceCalculatorScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeIn;
  bool _isBooking = false;

  static const double _baseFare = 800.0;
  static const double _perKmRate = 100.0;

  double get _distanceKm => widget.distanceKm ?? 5.0;

  double get _packageMultiplier {
    switch (widget.package) {
      case 'Small':
        return 1.0;
      case 'Large':
        return 1.6;
      default:
        return 1.3;
    }
  }

  double get _rawPrice {
    double price = _baseFare + (_distanceKm * _perKmRate * _packageMultiplier);
    if (widget.delivery == 'Express') price *= 1.5;
    return price;
  }

  String get _estimatedPrice {
    final price = _rawPrice.round();
    return '₦${price.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')}';
  }

  String get _estimatedTime {
    if (widget.durationMinutes != null) {
      final baseMinutes = widget.durationMinutes!;
      final adjustedMinutes =
          widget.delivery == 'Express' ? baseMinutes : baseMinutes * 1.8;
      final lower = adjustedMinutes.round();
      final upper = (adjustedMinutes * 1.4).round();
      if (upper < 60) return '$lower - $upper mins';
      return '${(lower / 60).toStringAsFixed(1)} - ${(upper / 60).toStringAsFixed(1)} hours';
    }
    if (widget.delivery == 'Express') return '1 - 2 hours';
    return widget.package == 'Large' ? '3 - 5 hours' : '2 - 3 hours';
  }

  String get _distanceText {
    return '${_distanceKm.toStringAsFixed(1)} km';
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeIn = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeIn),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _proceedToBook() async {
    final pinOk = await requireTransactionPin(context);
    if (!mounted) return;
    if (!pinOk) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Booking cancelled — a transaction PIN is required to pay.')),
      );
      return;
    }

    setState(() => _isBooking = true);

    try {
      final amount = _rawPrice.roundToDouble();

      // Creates a pending dispatch only -- no more "grab the first online
      // rider automatically". Online riders now see this in their live
      // pending list (delivery_request_screen.dart) and race to accept it;
      // accept_dispatch() in the database makes the claim atomic. Real
      // pickup/dropoff coordinates are persisted so live tracking can route
      // to the actual destination instead of a hardcoded one.
      final dispatchId = await DispatchService.createDispatch(
        pickup: widget.pickup,
        dropoff: widget.dropoff,
        pickupLat: widget.pickupLat,
        pickupLng: widget.pickupLng,
        dropoffLat: widget.dropoffLat,
        dropoffLng: widget.dropoffLng,
        packageType: widget.package,
        deliveryType: widget.delivery,
        amount: amount,
      );

      if (mounted) {
        setState(() => _isBooking = false);
        context.push(
          AppRoutes.liveTracking,
          extra: {'dispatchId': dispatchId},
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isBooking = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Booking failed: ${describeError(e)}'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
        title: Text('Delivery Price', style: AppTextStyles.h3),
        bottom: PreferredSize(
          preferredSize: const Size(double.infinity, 1),
          child: Container(color: AppColors.border, height: 1),
        ),
      ),
      body: FadeTransition(
        opacity: _fadeIn,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSizes.pagePadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppSizes.md),
              _RouteCard(pickup: widget.pickup, dropoff: widget.dropoff),
              const SizedBox(height: AppSizes.lg),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSizes.lg),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(AppSizes.radiusLg),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    _PriceRow(label: 'Distance', value: _distanceText),
                    const Divider(height: AppSizes.lg),
                    _PriceRow(label: 'Package Type', value: widget.package),
                    const Divider(height: AppSizes.lg),
                    _PriceRow(label: 'Delivery Type', value: widget.delivery),
                    const Divider(height: AppSizes.lg),
                    _PriceRow(
                      label: 'Estimated Price',
                      value: _estimatedPrice,
                      isHighlight: true,
                    ),
                    const Divider(height: AppSizes.lg),
                    _PriceRow(label: 'Estimated Time', value: _estimatedTime),
                  ],
                ),
              ),
              const SizedBox(height: AppSizes.lg),
              Container(
                padding: const EdgeInsets.all(AppSizes.md),
                decoration: BoxDecoration(
                  color: AppColors.lightBlue,
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: AppColors.primaryBlue,
                      size: 20,
                    ),
                    const SizedBox(width: AppSizes.sm),
                    Expanded(
                      child: Text(
                        'Price is calculated based on real distance between locations.',
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.primaryBlue,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSizes.xxl),
              MhuButton(
                label: 'Proceed to Book',
                onPressed: _proceedToBook,
                isLoading: _isBooking,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RouteCard extends StatelessWidget {
  final String pickup;
  final String dropoff;

  const _RouteCard({required this.pickup, required this.dropoff});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusLg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: AppColors.primaryBlue,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: AppSizes.md),
              Expanded(child: Text(pickup, style: AppTextStyles.bodyMedium)),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Container(width: 2, height: 24, color: AppColors.border),
          ),
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: AppColors.error,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: AppSizes.md),
              Expanded(child: Text(dropoff, style: AppTextStyles.bodyMedium)),
            ],
          ),
        ],
      ),
    );
  }
}

class _PriceRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isHighlight;

  const _PriceRow({
    required this.label,
    required this.value,
    this.isHighlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText),
        ),
        Text(
          value,
          style: isHighlight
              ? AppTextStyles.h2.copyWith(color: AppColors.primaryBlue)
              : AppTextStyles.labelMedium,
        ),
      ],
    );
  }
}