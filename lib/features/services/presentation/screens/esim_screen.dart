import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/services/esim_service.dart';
import '../../../../shared/utils/error_display.dart';
import '../../../../shared/utils/pin_flow.dart';

/// eSIM data packages for international travel, via Payvessel's VaaS eSIM
/// API. Mirrors src/pages/dashboard/Esim.tsx in the sibling React web app
/// (same shared backend).
class EsimScreen extends StatefulWidget {
  const EsimScreen({super.key});

  @override
  State<EsimScreen> createState() => _EsimScreenState();
}

class _EsimScreenState extends State<EsimScreen> {
  List<EsimRegion> _regions = [];
  String? _locationCode;
  List<EsimPackage> _packages = [];
  List<EsimOrder> _orders = [];
  bool _loadingPackages = true;
  String? _buying;
  String? _error;
  String? _success;

  @override
  void initState() {
    super.initState();
    // Payvessel's /esim/packages endpoint has no "list everything" mode --
    // it 422s with "At least one filter is required" if location_code/
    // package_code/slug are all omitted (confirmed against
    // docs.payvessel.com/api-reference/esim/list-packages). The old code
    // called _loadPackages() here immediately with _locationCode still
    // null, guaranteeing that first call always failed -- and the
    // resulting error was never cleared afterwards (see _loadPackages),
    // so it stuck around on screen even once a real destination was
    // picked. Now: wait for regions to load, default to the first one,
    // and only load packages once there's an actual code to filter by.
    EsimService.listRegions().then((r) {
      final flat = _flatten(r);
      setState(() {
        _regions = flat;
        if (flat.isNotEmpty) _locationCode = flat.first.code;
      });
      if (flat.isNotEmpty) _loadPackages();
    });
    EsimService.listOrders().then((o) => setState(() => _orders = o));
  }

  List<EsimRegion> _flatten(List<EsimRegion> regions) {
    final out = <EsimRegion>[];
    for (final r in regions) {
      out.add(r);
      out.addAll(_flatten(r.subLocations));
    }
    return out;
  }

  Future<void> _loadPackages() async {
    setState(() {
      _loadingPackages = true;
      // A stale error/success from a previous attempt must not survive
      // into this one -- this was the reason the "at least one filter is
      // required" message stayed on screen even after picking Spain.
      _error = null;
      _success = null;
    });
    try {
      _packages = await EsimService.listPackages(locationCode: _locationCode);
    } catch (e) {
      _error = describeError(e);
    } finally {
      if (mounted) setState(() => _loadingPackages = false);
    }
  }

  Future<void> _buy(EsimPackage pkg) async {
    final pinOk = await requireTransactionPin(context);
    if (!mounted) return;
    if (!pinOk) {
      setState(() => _error = 'Purchase cancelled — a transaction PIN is required to pay.');
      return;
    }

    setState(() {
      _error = null;
      _success = null;
      _buying = pkg.packageCode;
    });
    try {
      final order = await EsimService.createOrder(pkg.packageCode);
      setState(() {
        _orders = [order, ..._orders];
        _success = '${pkg.name} purchased. Check "My eSIMs" below for your QR code once ready.';
      });
    } catch (e) {
      setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _buying = null);
    }
  }

  String _formatVolume(int bytes) {
    final gb = bytes / (1024 * 1024 * 1024);
    if (gb >= 1) return '${gb.toStringAsFixed(gb % 1 == 0 ? 0 : 1)} GB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20), onPressed: () => context.pop()),
        title: Text('eSIM Data Packages', style: AppTextStyles.h3),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSizes.pagePadding),
        children: [
          Container(
            padding: const EdgeInsets.all(AppSizes.md),
            decoration: BoxDecoration(color: AppColors.lightBlue, borderRadius: BorderRadius.circular(AppSizes.radiusLg)),
            child: Row(
              children: [
                const Icon(Icons.public_rounded, color: AppColors.primaryBlue, size: AppSizes.iconMd),
                const SizedBox(width: AppSizes.sm),
                Expanded(
                  child: Text('Stay connected abroad with an instant eSIM data plan.',
                      style: AppTextStyles.bodyMedium.copyWith(color: AppColors.darkText)),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSizes.md),
          Text('Destination', style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText)),
          const SizedBox(height: 4),
          DropdownButtonFormField<String?>(
            value: _locationCode,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              hintText: _regions.isEmpty ? 'Loading destinations…' : null,
            ),
            // No "All destinations" option -- Payvessel's packages endpoint
            // requires a location_code/package_code/slug filter on every
            // request, there's no unfiltered "show everything" mode.
            items: _regions.map((r) => DropdownMenuItem(value: r.code, child: Text(r.name))).toList(),
            onChanged: (v) {
              if (v == null) return;
              setState(() => _locationCode = v);
              _loadPackages();
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSizes.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: AppColors.errorLight, borderRadius: BorderRadius.circular(AppSizes.radiusSm)),
              child: Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
            ),
          ],
          if (_success != null) ...[
            const SizedBox(height: AppSizes.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: AppColors.successLight, borderRadius: BorderRadius.circular(AppSizes.radiusSm)),
              child: Text(_success!, style: const TextStyle(color: AppColors.success, fontSize: 13)),
            ),
          ],
          const SizedBox(height: AppSizes.md),
          if (_loadingPackages)
            const Center(child: CircularProgressIndicator())
          else if (_packages.isEmpty)
            Text('No packages found for this destination.', style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText))
          else
            ..._packages.map((pkg) => Container(
                  margin: const EdgeInsets.only(bottom: AppSizes.sm),
                  padding: const EdgeInsets.all(AppSizes.md),
                  decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
                  child: Stack(
                    children: [
                      if (pkg.favorite)
                        Positioned(
                          top: -AppSizes.md,
                          right: -AppSizes.md,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: const BoxDecoration(
                              color: AppColors.warningLight,
                              borderRadius: BorderRadius.only(topRight: Radius.circular(AppSizes.radiusMd), bottomLeft: Radius.circular(AppSizes.radiusMd)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.star_rounded, color: AppColors.warning, size: 12),
                                const SizedBox(width: 2),
                                Text('Popular', style: AppTextStyles.caption.copyWith(color: AppColors.warning, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(color: AppColors.lightBlue, borderRadius: BorderRadius.circular(AppSizes.radiusRound)),
                                  child: const Icon(Icons.wifi_rounded, color: AppColors.primaryBlue, size: 20),
                                ),
                                const SizedBox(width: AppSizes.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(pkg.name, style: AppTextStyles.labelMedium),
                                      Text(
                                        '${pkg.location} · ${_formatVolume(pkg.volumeBytes)} · ${pkg.duration} ${pkg.durationUnit}',
                                        style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText),
                                      ),
                                      if (pkg.speed != null)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Row(
                                            children: [
                                              const Icon(Icons.speed_rounded, size: 11, color: AppColors.lightText),
                                              const SizedBox(width: 2),
                                              Text(pkg.speed!, style: AppTextStyles.caption.copyWith(color: AppColors.lightText)),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                pkg.priceNaira != null ? '₦${pkg.priceNaira!.round()}' : '\$${pkg.priceUsd}',
                                style: AppTextStyles.labelMedium,
                              ),
                              const SizedBox(height: 4),
                              SizedBox(
                                height: 32,
                                child: ElevatedButton(
                                  onPressed: _buying == pkg.packageCode ? null : () => _buy(pkg),
                                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.primaryBlue, padding: const EdgeInsets.symmetric(horizontal: 16)),
                                  child: _buying == pkg.packageCode
                                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation(Colors.white)))
                                      : const Text('Buy', style: TextStyle(color: Colors.white, fontSize: 13)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                )),
          const SizedBox(height: AppSizes.lg),
          Text('My eSIMs', style: AppTextStyles.labelLarge),
          const SizedBox(height: AppSizes.sm),
          if (_orders.isEmpty)
            Text('No eSIM purchases yet.', style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText))
          else
            ..._orders.map((o) => Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(AppSizes.sm),
                  decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(o.packageName, style: AppTextStyles.labelMedium),
                            Text('${o.location} · ${o.status}', style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText)),
                          ],
                        ),
                      ),
                      if (o.qrCodeUrl != null)
                        const Icon(Icons.qr_code_rounded, color: AppColors.primaryBlue)
                      else
                        Text('Provisioning…', style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText)),
                    ],
                  ),
                )),
        ],
      ),
    );
  }
}
