import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/services/supabase_providers.dart';
import '../../../../shared/data/data_plan_rules.dart';
import '../../../../shared/services/vtpass_service.dart';
import '../../../../shared/utils/network_detector.dart';
import '../../../../shared/widgets/mhu_button.dart';
import '../../../../shared/utils/error_display.dart';
import '../../../../shared/utils/pin_flow.dart';

/// Airtime / Data / Electricity / Cable TV purchase screen. As of Oct 2026,
/// all four go through the shared `vtpass-purchase` Edge Function (see
/// src/lib/vtpass.ts / src/pages/dashboard/{Airtime,Data,Electricity,
/// Tv}.tsx in the web project) -- reverted back from a brief switch of
/// Airtime/Data to Hadjibs Data, now retired. Network/disco/provider ids
/// match src/data/reference.ts exactly so both apps hit the same serviceIDs.
class BuyAirtimeScreen extends ConsumerStatefulWidget {
  final String serviceType; // 'Airtime', 'Data', 'Electricity', 'Cable TV'

  const BuyAirtimeScreen({super.key, this.serviceType = 'Airtime'});

  @override
  ConsumerState<BuyAirtimeScreen> createState() => _BuyAirtimeScreenState();
}

class _Network {
  final String id;
  final String label;
  // Only populated for actual mobile networks (not Cable TV providers,
  // which reuse this same class/chip widget but have no logo assets yet).
  final String? logo;
  const _Network(this.id, this.label, {this.logo});
}

const _networks = [
  _Network('mtn', 'MTN', logo: 'assets/networks/mtn.png'),
  _Network('airtel', 'Airtel', logo: 'assets/networks/airtel.png'),
  _Network('glo', 'Glo', logo: 'assets/networks/glo.png'),
  _Network('9mobile', '9mobile', logo: 'assets/networks/9mobile.png'),
];

class _Disco {
  final String id;
  final String label;
  const _Disco(this.id, this.label);
}

const _discos = [
  _Disco('ikeja', 'IKEDC – Ikeja Electric'),
  _Disco('eko', 'EKEDC – Eko Electric'),
  _Disco('abuja', 'AEDC – Abuja Electric'),
  _Disco('kano', 'KEDCO – Kano Electric'),
  _Disco('ph', 'PHED – Port Harcourt Electric'),
  _Disco('ibadan', 'IBEDC – Ibadan Electric'),
  _Disco('aba', 'APLE – Aba Electric'),
  _Disco('benin', 'BEDC – Benin Electric'),
  _Disco('enugu', 'EEDC – Enugu Electric'),
  _Disco('jos', 'JED – Jos Electric'),
  _Disco('kaduna', 'KAEDCO – Kaduna Electric'),
  _Disco('yola', 'YEDC – Yola Electric'),
];

const _tvProviders = [
  _Network('dstv', 'DStv', logo: 'assets/tv/dstv.png'),
  _Network('gotv', 'GOtv', logo: 'assets/tv/gotv.png'),
  _Network('startimes', 'StarTimes', logo: 'assets/tv/startimes.png'),
];

const _quickAmounts = ['100', '200', '500', '1000', '2000', '5000'];

// Data/TV bundles previously rendered as one long flat scrolling list, then
// (an earlier pass) sorted into just Daily/Weekly/Monthly/Yearly billing
// cycles. Extended here to match VTpass's own real MTN data catalog more
// closely (cross-checked live against vtpass.com/mtn-data) -- their plan
// names carry enough signal to also split out combo/YouTube bundles
// ("Social"), router/5G bundles ("Broadband"), and MTN's "Xtra" bundles
// ("XtraValue") ahead of the plain duration buckets, since those three are
// what a user is actually browsing for as their own category rather than
// "just another monthly plan". Checked in priority order below: a plan
// matching an earlier category is never re-bucketed by a later, more
// generic one (e.g. a 5G router plan billed monthly lands in Broadband,
// not Monthly).
//
// NOTE: VTpass's variation list has no explicit category field, only a
// plain-text name -- "Best Offers"/"Hot Offers" are curated cross-cutting
// highlight lists (VTpass's own site doesn't expose a "featured" flag
// either) rather than something derivable from a plan's name, hand-picked
// and matched via _highlightPatterns below rather than guessed.
const _categoryOrder = [
  'Best Offers',
  'Hot Offers',
  'Daily',
  'Weekly',
  'Monthly',
  'Yearly',
  'Social',
  'Broadband',
  'XtraValue',
  'Other',
];

// Hand-picked highlights, matched here against real VTpass variation names
// (MTN data plans cross-checked against vtpass.com/mtn-data; DStv bouquet
// names confirmed live against vtpass.com's own DSTV Subscription API docs,
// e.g. "DStv Padi N1,850" / "DStv Yanga N2,565" / "Dstv Confam N4,615" /
// "DStv  Compact N7900" / "DStv Compact Plus N12,400"). A plan pinned here
// STILL also shows up under its normal category tab too -- this is an
// additional cross-cutting highlight, not an exclusive bucket. Add a
// network/provider id -> pattern list (+ label) entry here to pin plans for
// another network/provider.
//
// The DStv patterns use a negative lookahead to exclude ExtraView/Showmax/
// streaming/multi-bouquet add-on variations (e.g. "DStv Padi + ExtraView"),
// which all contain "+" -- only the five plain base bouquets the user
// hand-picked (Padi, Yanga, Confam, Compact, Compact Plus) should match.
final Map<String, String> _highlightLabel = {
  'mtn': 'Best Offers',
  'dstv': 'Hot Offers',
  'gotv': 'Hot Offers',
  'startimes': 'Hot Offers',
};

// The user sent real DStv promo images for these five bouquets and asked
// for them to be used on the Hot Offers cards themselves (not just as a
// categorization signal) -- pattern + matching asset path, so
// _buildVariationList can render an image-banner card instead of the plain
// _DataBundleCard whenever a Hot Offers plan has one (see
// _hotOfferImage below).
final List<({RegExp pattern, String image})> _dstvHotOffers = [
  (pattern: RegExp(r'^(?!.*(\+|extra|showmax|stream)).*\bpadi\b', caseSensitive: false), image: 'assets/tv/hot-offers/dstv-padi.png'),
  (pattern: RegExp(r'^(?!.*(\+|extra|showmax|stream)).*\byanga\b', caseSensitive: false), image: 'assets/tv/hot-offers/dstv-yanga.png'),
  (pattern: RegExp(r'^(?!.*(\+|extra|showmax|stream)).*\bconfam\b', caseSensitive: false), image: 'assets/tv/hot-offers/dstv-confam.png'),
  (pattern: RegExp(r'^(?!.*(\+|extra|showmax|stream|plus)).*\bcompact\b', caseSensitive: false), image: 'assets/tv/hot-offers/dstv-compact.png'),
  (pattern: RegExp(r'^(?!.*(\+|extra|showmax|stream)).*\bcompact\s*plus\b', caseSensitive: false), image: 'assets/tv/hot-offers/dstv-compact-plus.png'),
];

// Real GOtv promo images for the five paid bouquets (Smallie -- the
// cheapest tier -- has no promo image, so it just falls back to the plain
// price row like before). Variation names confirmed against VTpass's own
// GOTV Subscription API docs, e.g. "GOtv Supa - monthly N11,400" / "GOtv
// Supa Plus - monthly N15,700" -- same "Plus" disambiguation trick as
// DStv's Compact/Compact Plus above, since "Supa" alone would otherwise
// also match "Supa Plus".
final List<({RegExp pattern, String image})> _gotvHotOffers = [
  (pattern: RegExp(r'^(?!.*plus).*\bsupa\b', caseSensitive: false), image: 'assets/tv/hot-offers/gotv-supa.png'),
  (pattern: RegExp(r'.*\bsupa\s*plus\b', caseSensitive: false), image: 'assets/tv/hot-offers/gotv-supa-plus.png'),
  (pattern: RegExp(r'\bjolli\b', caseSensitive: false), image: 'assets/tv/hot-offers/gotv-jolli.png'),
  (pattern: RegExp(r'\bjinja\b', caseSensitive: false), image: 'assets/tv/hot-offers/gotv-jinja.png'),
  (pattern: RegExp(r'\bmax\b', caseSensitive: false), image: 'assets/tv/hot-offers/gotv-max.png'),
];

// Real StarTimes promo images for three of its bouquets (Smart/Super have
// no promo image yet, so they fall back to the plain price row). VTpass's
// own variation names are just the bare package name ("Classic", "Nova",
// "Basic" -- e.g. "Nova - 900 Naira - 1 Month", confirmed against
// vtpass.com/documentation/startimes-subscription-api), with no "DTT"/"DTH"
// prefix -- that split is StarTimes' own marketing label for which
// receiver a bouquet needs, not part of the variation name VTpass returns.
// Nova/Basic each also have a "-weekly" variant with the same bouquet name,
// which intentionally still matches here too (same tier, shorter duration).
final List<({RegExp pattern, String image})> _startimesHotOffers = [
  (pattern: RegExp(r'\bclassic\b', caseSensitive: false), image: 'assets/tv/hot-offers/startimes-classic.png'),
  (pattern: RegExp(r'\bnova\b', caseSensitive: false), image: 'assets/tv/hot-offers/startimes-nova.png'),
  (pattern: RegExp(r'\bbasic\b', caseSensitive: false), image: 'assets/tv/hot-offers/startimes-basic.png'),
];

final Map<String, List<RegExp>> _highlightPatterns = {
  'mtn': [
    RegExp(r'110\s*mb.*1\s*day', caseSensitive: false),
    RegExp(r'1\s*gb\s*\+\s*1\.5\s*mins', caseSensitive: false),
    RegExp(r'\b2gb\b.*\(?\s*2\s*days?\)?', caseSensitive: false),
    RegExp(r'\b3\.2\s*gb\b.*2\s*days?', caseSensitive: false),
    RegExp(r'\b20\s*gb\b.*weekly', caseSensitive: false),
    RegExp(r'\b120\s*gb\b.*30\s*-?\s*days?', caseSensitive: false),
  ],
  'dstv': [for (final o in _dstvHotOffers) o.pattern],
  'gotv': [for (final o in _gotvHotOffers) o.pattern],
  'startimes': [for (final o in _startimesHotOffers) o.pattern],
};

String? _highlightBucket(String name, String network) {
  final patterns = _highlightPatterns[network];
  if (patterns == null) return null;
  if (!patterns.any((p) => p.hasMatch(name))) return null;
  return _highlightLabel[network];
}

String? _hotOfferImage(String name, String network) {
  final offers = network == 'dstv'
      ? _dstvHotOffers
      : network == 'gotv'
          ? _gotvHotOffers
          : network == 'startimes'
              ? _startimesHotOffers
              : null;
  if (offers == null) return null;
  for (final o in offers) {
    if (o.pattern.hasMatch(name)) return o.image;
  }
  return null;
}

final _monthCountRegex = RegExp(r'\b\d+[\s-]*months?\b');
final _dayCountRegex = RegExp(r'\b(\d+)\s*days?\b');

String _categorizeVariation(String name) {
  final lower = name.toLowerCase();

  if (RegExp(r'broadband|router|\b5g\b').hasMatch(lower)) return 'Broadband';
  if (RegExp(r'\bxtra\b').hasMatch(lower)) return 'XtraValue';
  // "Social" is only for combo plans with no billing period in the name. A plan
  // that says "Weekly Plan (7 Days) + Youtube & Social" (e.g. Airtel) belongs
  // in Weekly, not Social.
  final hasPeriodWord = RegExp(r'\b(daily|weekly|monthly|yearly|annual)\b').hasMatch(lower);
  if (!hasPeriodWord && RegExp(r'youtube|\bmusic\b|streaming|\bsms\b').hasMatch(lower)) return 'Social';

  if (RegExp(r'\byearly\b|\bannual\b|\b365\s*days?\b').hasMatch(lower)) return 'Yearly';
  if (_monthCountRegex.hasMatch(lower) ||
      lower.contains('monthly') ||
      RegExp(r'\b30\s*days?\b').hasMatch(lower)) {
    return 'Monthly';
  }

  final dayMatch = _dayCountRegex.firstMatch(lower);
  if (dayMatch != null) {
    final days = int.tryParse(dayMatch.group(1)!) ?? 0;
    if (days <= 6) return 'Daily';
    if (days <= 29) return 'Weekly';
    return 'Monthly';
  }
  if (lower.contains('daily')) return 'Daily';
  if (lower.contains('weekly')) return 'Weekly';

  return 'Other';
}

Map<String, List<VtpassVariation>> _groupByCategory(List<VtpassVariation> variations, String network) {
  final grouped = <String, List<VtpassVariation>>{};
  for (final v in variations) {
    grouped.putIfAbsent(_categorizeVariation(v.name), () => []).add(v);
    final highlight = _highlightBucket(v.name, network);
    if (highlight != null) {
      grouped.putIfAbsent(highlight, () => []).add(v);
    }
  }
  return grouped;
}

// Best-effort split of a VTpass variation name into a headline data size
// ("1.5GB") and a duration ("7 DAYS"), for the compact grid cards -- falls
// back to showing the full name untouched if the pattern isn't found
// rather than showing something wrong or crashing.
final _sizeRegex = RegExp(r'^([\d.]+\s?(?:MB|GB|TB))', caseSensitive: false);
final _durationRegex = RegExp(r'(\d+)\s*(day|days|week|weeks|month|months)', caseSensitive: false);

({String size, String? duration})? _parseBundleName(String name) {
  final sizeMatch = _sizeRegex.firstMatch(name);
  if (sizeMatch == null) return null;
  final durationMatch = _durationRegex.firstMatch(name);
  String? duration;
  if (durationMatch != null) {
    final n = durationMatch.group(1);
    var unit = durationMatch.group(2)!.toUpperCase();
    if (!unit.endsWith('S') && n != '1') unit = '${unit}S';
    duration = '$n $unit';
  }
  return (size: sizeMatch.group(1)!.toUpperCase(), duration: duration);
}

class _BuyAirtimeScreenState extends ConsumerState<BuyAirtimeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _amountController = TextEditingController();
  final _meterController = TextEditingController();
  final _smartcardController = TextEditingController();

  String _network = _networks.first.id;
  String _disco = _discos.first.id;
  String _tvProvider = _tvProviders.first.id;
  String _meterType = 'prepaid';

  List<VtpassVariation> _variations = [];
  bool _loadingVariations = false;
  String? _variationsError;
  String? _selectedVariationCode;
  String? _selectedCategory;

  String? _customerName;
  bool _verifying = false;

  bool _isLoading = false;
  String? _error;

  // 'Voice Minutes' reuses the whole Data flow (same VTpass data service IDs,
  // same purchase call); it just shows only the voice bundles (MTN Xtratalk,
  // Airtel Voice Bundle) while 'Data' hides them. Only MTN and Airtel have
  // voice products at all.
  bool get _isVoice => widget.serviceType == 'Voice Minutes';
  bool get _isDataLike => widget.serviceType == 'Data' || _isVoice;
  List<_Network> get _dataNetworks =>
      _isVoice ? _networks.where((n) => n.id == 'mtn' || n.id == 'airtel').toList() : _networks;

  bool get _needsVariations => _isDataLike || widget.serviceType == 'Cable TV';

  @override
  void initState() {
    super.initState();
    if (_needsVariations) _loadVariations();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _amountController.dispose();
    _meterController.dispose();
    _smartcardController.dispose();
    super.dispose();
  }

  Future<void> _loadVariations() async {
    setState(() {
      _loadingVariations = true;
      _variationsError = null;
      _selectedVariationCode = null;
    });
    try {
      // Both Data and Cable TV plans come live from VTpass's own
      // GET /service-variations endpoint -- always reflects their current
      // real catalog and pricing, no static list to keep in sync by hand.
      var list = _isDataLike
          ? await VtpassService.getVariations(service: 'data', serviceId: _network)
          : await VtpassService.getVariations(
              service: 'tv-subscription',
              serviceId: _tvProvider,
            );
      if (_isDataLike) {
        // Data hides voice bundles; Voice Minutes shows only those.
        list = list.where((p) => isVoicePlan(p.name) == _isVoice).toList();
      }
      if (mounted) {
        setState(() {
          _variations = list;
          final grouped = _groupByCategory(list, _isDataLike ? _network : _tvProvider);
          _selectedCategory = _categoryOrder.firstWhere(
            grouped.containsKey,
            orElse: () => grouped.keys.isNotEmpty ? grouped.keys.first : 'Other',
          );
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _variationsError = describeError(e),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingVariations = false);
    }
  }

  Future<void> _verifyMeter() async {
    setState(() {
      _verifying = true;
      _customerName = null;
      _error = null;
    });
    try {
      final res = await VtpassService.verifyMeter(
        disco: _disco,
        meterNumber: _meterController.text.trim(),
        meterType: _meterType,
      );
      if (mounted) {
        setState(
          () => _customerName = res['customerName'] as String? ?? 'Unknown',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = describeError(e));
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _verifySmartcard() async {
    setState(() {
      _verifying = true;
      _customerName = null;
      _error = null;
    });
    try {
      final res = await VtpassService.verifySmartcard(
        provider: _tvProvider,
        smartcardNumber: _smartcardController.text.trim(),
      );
      if (mounted) {
        setState(
          () => _customerName = res['customerName'] as String? ?? 'Unknown',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = describeError(e));
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  void _pay() async {
    if (!_formKey.currentState!.validate()) return;

    // Transaction PIN/biometric gate: money doesn't move until this returns
    // true. Airtime, Data, Electricity, and Cable TV all share this one
    // screen/handler (see widget.serviceType switch below), so gating here
    // covers all four purchase types in one place -- same pattern as
    // send_money_screen.dart's Transfer to bank/MHU user.
    final pinOk = await requireTransactionPin(context);
    if (!mounted) return;
    if (!pinOk) {
      setState(() => _error = 'Purchase cancelled — a transaction PIN is required to pay.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      bool success;
      String reference;
      String message;
      String recipientLabel;
      double amount;

      switch (widget.serviceType) {
        case 'Airtime':
          amount = double.tryParse(_amountController.text) ?? 0;
          final result = await VtpassService.purchase(
            service: 'airtime',
            serviceId: _network,
            phone: _phoneController.text.trim(),
            amount: amount,
          );
          success = result.success;
          reference = result.reference;
          message = result.message;
          recipientLabel = _phoneController.text.trim();
          break;
        case 'Data':
        case 'Voice Minutes':
          final plan = _variations.firstWhere(
            (v) => v.code == _selectedVariationCode,
            orElse: () => throw Exception(_isVoice ? 'Select a voice bundle' : 'Select a data plan'),
          );
          amount = plan.price;
          final result = await VtpassService.purchase(
            service: 'data',
            serviceId: _network,
            variationCode: plan.code,
            phone: _phoneController.text.trim(),
            amount: amount,
          );
          success = result.success;
          reference = result.reference;
          message = result.message;
          recipientLabel = _phoneController.text.trim();
          break;
        case 'Electricity':
          amount = double.tryParse(_amountController.text) ?? 0;
          final result = await VtpassService.purchase(
            service: 'electricity',
            serviceId: _disco,
            meterNumber: _meterController.text.trim(),
            meterType: _meterType,
            phone: _phoneController.text.trim(),
            amount: amount,
          );
          success = result.success;
          reference = result.reference;
          message = result.message;
          recipientLabel = 'Meter ${_meterController.text.trim()}';
          break;
        case 'Cable TV':
        default:
          final plan = _variations.firstWhere(
            (v) => v.code == _selectedVariationCode,
            orElse: () => throw Exception('Select a bouquet'),
          );
          amount = plan.price;
          final result = await VtpassService.purchase(
            service: 'tv-subscription',
            serviceId: _tvProvider,
            variationCode: plan.code,
            smartcardNumber: _smartcardController.text.trim(),
            phone: _phoneController.text.trim(),
            amount: amount,
          );
          success = result.success;
          reference = result.reference;
          message = result.message;
          recipientLabel = 'Smartcard ${_smartcardController.text.trim()}';
          break;
      }

      if (!success) throw Exception(message);

      ref.refresh(walletBalanceProvider);
      if (!mounted) return;
      setState(() => _isLoading = false);
      context.push(
        AppRoutes.transactionSuccess,
        extra: {
          'amount': amount.toStringAsFixed(0),
          'recipient': recipientLabel,
          'reference': reference,
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = describeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final walletBalance = ref.watch(walletBalanceProvider);
    // See home_screen.dart's balanceText comment -- .value keeps the last
    // known balance visible through loading/reconnect blips instead of
    // flashing to ₦0.00.
    final balanceText = walletBalance.value != null
        ? formatCurrency(walletBalance.value!)
        : '₦0.00';

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
        title: Text('Buy ${widget.serviceType}', style: AppTextStyles.h3),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: AppColors.border, height: 1),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSizes.pagePadding),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppSizes.md),
              Container(
                padding: const EdgeInsets.all(AppSizes.md),
                decoration: BoxDecoration(
                  color: AppColors.lightBlue,
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Wallet Balance',
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    Text(
                      balanceText,
                      style: AppTextStyles.labelLarge.copyWith(
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSizes.lg),

              if (widget.serviceType == 'Airtime') ...[
                _buildChipSelector(
                  label: 'Select Network',
                  options: _networks,
                  value: _network,
                  onChanged: (v) => setState(() => _network = v),
                ),
                const SizedBox(height: AppSizes.md),
                _buildPhoneField(),
                const SizedBox(height: AppSizes.md),
                _buildQuickAmounts(),
                const SizedBox(height: AppSizes.md),
                _buildAmountField(hint: 'Enter amount e.g 500', min: 50),
              ],

              if (_isDataLike) ...[
                _buildChipSelector(
                  label: 'Select Network',
                  options: _dataNetworks,
                  value: _network,
                  onChanged: (v) {
                    setState(() => _network = v);
                    _loadVariations();
                  },
                ),
                const SizedBox(height: AppSizes.md),
                _buildPhoneField(),
                const SizedBox(height: AppSizes.md),
                _buildVariationList(),
              ],

              if (widget.serviceType == 'Electricity') ...[
                _buildDropdownSelector(
                  label: 'Distribution Company',
                  options: _discos,
                  value: _disco,
                  onChanged: (v) => setState(() {
                    _disco = v;
                    _customerName = null;
                  }),
                ),
                const SizedBox(height: AppSizes.md),
                _buildMeterTypeToggle(),
                const SizedBox(height: AppSizes.md),
                _buildMeterField(),
                if (_customerName != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSizes.xs),
                    child: Text(
                      'Customer: $_customerName',
                      style: const TextStyle(
                        color: AppColors.success,
                        fontSize: 13,
                      ),
                    ),
                  ),
                const SizedBox(height: AppSizes.md),
                _buildPhoneField(),
                const SizedBox(height: AppSizes.md),
                _buildAmountField(hint: 'Enter amount e.g 2000', min: 500),
              ],

              if (widget.serviceType == 'Cable TV') ...[
                _buildProviderPicker(),
                const SizedBox(height: AppSizes.md),
                _buildSmartCardField(),
                if (_customerName != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSizes.xs),
                    child: Text(
                      'Customer: $_customerName',
                      style: const TextStyle(
                        color: AppColors.success,
                        fontSize: 13,
                      ),
                    ),
                  ),
                const SizedBox(height: AppSizes.md),
                _buildPhoneField(),
                const SizedBox(height: AppSizes.md),
                _buildVariationList(),
              ],

              const SizedBox(height: AppSizes.lg),
              if (_error != null) ...[
                Text(
                  _error!,
                  style: const TextStyle(color: AppColors.error, fontSize: 13),
                ),
                const SizedBox(height: AppSizes.md),
              ],

              MhuButton(
                label: 'Pay Now',
                onPressed: _isLoading ? null : _pay,
                isLoading: _isLoading,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Cable TV's provider list is only 3 items, but each has a real brand
  // logo and (unlike networks, always shown as a compact chip row) reads
  // better as a tap-to-open field + a full "Select Biller"-style sheet --
  // matches the reference screenshot's picker (logo, name, tap to choose)
  // rather than trying to cram logos into the same small chip row used for
  // networks.
  Widget _buildProviderPicker() {
    final selected = _tvProviders.firstWhere((p) => p.id == _tvProvider, orElse: () => _tvProviders.first);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Select Provider', style: AppTextStyles.labelLarge),
        const SizedBox(height: AppSizes.sm),
        GestureDetector(
          onTap: _pickTvProvider,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: AppSizes.sm),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                if (selected.logo != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.asset(selected.logo!, height: 32, width: 32, fit: BoxFit.cover),
                  ),
                const SizedBox(width: AppSizes.sm),
                Expanded(
                  child: Text(selected.label, style: AppTextStyles.bodyLarge),
                ),
                const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.greyText),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _pickTvProvider() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppSizes.radiusLg)),
      ),
      builder: (_) => _ProviderPickerSheet(providers: _tvProviders, selectedId: _tvProvider),
    );
    if (picked != null && picked != _tvProvider) {
      setState(() {
        _tvProvider = picked;
        _customerName = null;
      });
      _loadVariations();
    }
  }

  Widget _buildChipSelector({
    required String label,
    required List<_Network> options,
    required String value,
    required ValueChanged<String> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.labelLarge),
        const SizedBox(height: AppSizes.sm),
        Row(
          children: options.map((o) {
            final isSelected = value == o.id;
            return Expanded(
              child: GestureDetector(
                onTap: () => onChanged(o.id),
                child: Container(
                  margin: const EdgeInsets.only(right: AppSizes.xs),
                  padding: const EdgeInsets.symmetric(vertical: AppSizes.sm),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primaryBlue : AppColors.background,
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                    border: Border.all(
                      color: isSelected ? AppColors.primaryBlue : AppColors.border,
                    ),
                  ),
                  child: o.logo != null
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: Image.asset(
                                o.logo!,
                                height: 22,
                                width: 22,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              o.label,
                              style: AppTextStyles.labelMedium.copyWith(
                                color: isSelected ? AppColors.white : AppColors.darkText,
                                fontSize: 11,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        )
                      : Text(
                          o.label,
                          style: AppTextStyles.labelMedium.copyWith(
                            color: isSelected ? AppColors.white : AppColors.darkText,
                            fontSize: 12,
                          ),
                          textAlign: TextAlign.center,
                        ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildDropdownSelector({
    required String label,
    required List<_Disco> options,
    required String value,
    required ValueChanged<String> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.labelLarge),
        const SizedBox(height: AppSizes.sm),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSizes.md),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(AppSizes.radiusMd),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              items: options
                  .map(
                    (o) => DropdownMenuItem(value: o.id, child: Text(o.label)),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) onChanged(v);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMeterTypeToggle() {
    return Row(
      children: ['prepaid', 'postpaid'].map((t) {
        final isSelected = _meterType == t;
        return Expanded(
          child: GestureDetector(
            onTap: () => setState(() {
              _meterType = t;
              _customerName = null;
            }),
            child: Container(
              margin: const EdgeInsets.only(right: AppSizes.xs),
              padding: const EdgeInsets.symmetric(vertical: AppSizes.sm),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.primaryBlue : AppColors.background,
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                border: Border.all(
                  color: isSelected ? AppColors.primaryBlue : AppColors.border,
                ),
              ),
              child: Text(
                t[0].toUpperCase() + t.substring(1),
                style: AppTextStyles.labelMedium.copyWith(
                  color: isSelected ? AppColors.white : AppColors.darkText,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  // Only meaningful for Airtime/Data, which have a network selector at all
  // (Electricity uses a disco, Cable TV a provider -- neither is
  // phone-number-based).
  bool get _autoDetectsNetwork => widget.serviceType == 'Airtime' || _isDataLike;

  void _onPhoneChanged(String value) {
    if (!_autoDetectsNetwork) return;
    final detected = detectNetwork(value);
    // Voice Minutes only exists on MTN/Airtel -- don't switch to a network
    // that has no voice bundles.
    if (_isVoice && !_dataNetworks.any((n) => n.id == detected)) return;
    if (detected != null && detected != _network) {
      setState(() => _network = detected);
      // Data's bundle list depends on which network is selected -- reload
      // it the same way a manual chip tap would, so auto-detection doesn't
      // leave stale bundles from the previous network on screen.
      if (_isDataLike) _loadVariations();
    }
  }

  Widget _buildPhoneField() {
    final detectedLabel = _autoDetectsNetwork ? detectNetwork(_phoneController.text) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Phone Number', style: AppTextStyles.labelLarge),
        const SizedBox(height: AppSizes.sm),
        TextFormField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: _onPhoneChanged,
          decoration: _fieldDecoration(
            hint: 'Enter phone number',
            icon: Icons.phone_outlined,
          ),
          validator: (value) {
            if (value == null || value.isEmpty) return 'Please enter phone number';
            if (value.length < 10) return 'Enter a valid phone number';
            return null;
          },
        ),
        // Auto-detected network shown here, matching whichever chip above
        // just got highlighted -- lets the user notice a wrong guess and
        // tap a different network chip to override it.
        if (detectedLabel != null) ...[
          const SizedBox(height: AppSizes.xs),
          Text(
            'Detected: ${_networks.firstWhere((n) => n.id == detectedLabel, orElse: () => _networks.first).label}',
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.success),
          ),
        ],
      ],
    );
  }

  Widget _buildMeterField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Meter Number', style: AppTextStyles.labelLarge),
        const SizedBox(height: AppSizes.sm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                controller: _meterController,
                keyboardType: TextInputType.number,
                decoration: _fieldDecoration(
                  hint: 'Enter meter number',
                  icon: Icons.electric_meter_outlined,
                ),
                validator: (value) =>
                    (value == null || value.isEmpty) ? 'Please enter meter number' : null,
              ),
            ),
            const SizedBox(width: AppSizes.sm),
            SizedBox(
              width: 96,
              height: 60,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(96, 60)),
                onPressed: _meterController.text.isEmpty || _verifying
                    ? null
                    : _verifyMeter,
                child: _verifying
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Verify'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSmartCardField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Smart Card / IUC Number', style: AppTextStyles.labelLarge),
        const SizedBox(height: AppSizes.sm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                controller: _smartcardController,
                keyboardType: TextInputType.number,
                decoration: _fieldDecoration(
                  hint: 'Enter smart card number',
                  icon: Icons.credit_card_rounded,
                ),
                validator: (value) =>
                    (value == null || value.isEmpty) ? 'Please enter smart card number' : null,
              ),
            ),
            const SizedBox(width: AppSizes.sm),
            SizedBox(
              width: 96,
              height: 60,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(96, 60)),
                onPressed: _smartcardController.text.isEmpty || _verifying
                    ? null
                    : _verifySmartcard,
                child: _verifying
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Verify'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAmountField({required String hint, required int min}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Amount (₦)', style: AppTextStyles.labelLarge),
        const SizedBox(height: AppSizes.sm),
        TextFormField(
          controller: _amountController,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: _fieldDecoration(hint: hint, icon: Icons.payments_outlined),
          validator: (value) {
            if (value == null || value.isEmpty) return 'Please enter amount';
            if ((int.tryParse(value) ?? 0) < min) return 'Minimum amount is ₦$min';
            return null;
          },
        ),
      ],
    );
  }

  Widget _buildQuickAmounts() {
    // Big, spacious 3-column tiles (like OPay/PalmPay top-up grids).
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.35,
      children: _quickAmounts.map((amount) {
        final isSelected = _amountController.text == amount;
        return GestureDetector(
          onTap: () => setState(() => _amountController.text = amount),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isSelected ? AppColors.lightBlue : AppColors.background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected ? AppColors.primaryBlue : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: Text(
              formatCurrency(double.tryParse(amount) ?? 0, decimals: false),
              style: AppTextStyles.h3.copyWith(
                color: isSelected ? AppColors.primaryBlue : AppColors.darkText,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildVariationList() {
    final grouped = _groupByCategory(_variations, _isDataLike ? _network : _tvProvider);
    final categories = _categoryOrder.where(grouped.containsKey).toList();
    final itemsForCategory = grouped[_selectedCategory] ?? const <VtpassVariation>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _isVoice ? 'Select Voice Bundle' : (_isDataLike ? 'Select Bundle' : 'Select Bouquet'),
          style: AppTextStyles.labelLarge,
        ),
        const SizedBox(height: AppSizes.sm),
        if (_loadingVariations)
          Text('Loading options…', style: AppTextStyles.bodySmall),
        if (_variationsError != null && !_loadingVariations)
          Text(
            "Couldn't load options: $_variationsError",
            style: const TextStyle(color: AppColors.error, fontSize: 13),
          ),
        if (!_loadingVariations && _variationsError == null) ...[
          // Category picker -- shows one billing-cycle bucket at a time
          // instead of every plan from every cycle scrolling past at once.
          if (categories.length > 1) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: categories.map((c) {
                  final isSelected = _selectedCategory == c;
                  return Padding(
                    padding: const EdgeInsets.only(right: AppSizes.xs),
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedCategory = c),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: AppSizes.sm),
                        decoration: BoxDecoration(
                          color: isSelected ? AppColors.primaryBlue : AppColors.background,
                          borderRadius: BorderRadius.circular(AppSizes.radiusRound),
                          border: Border.all(color: isSelected ? AppColors.primaryBlue : AppColors.border),
                        ),
                        child: Text(
                          c,
                          style: AppTextStyles.labelMedium.copyWith(
                            color: isSelected ? AppColors.white : AppColors.darkText,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: AppSizes.md),
          ],
          if (_isDataLike || widget.serviceType == 'Cable TV')
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.3,
              ),
              itemCount: itemsForCategory.length,
              itemBuilder: (context, i) {
                final v = itemsForCategory[i];
                final hotOfferImage = (widget.serviceType == 'Cable TV' && _selectedCategory == 'Hot Offers')
                    ? _hotOfferImage(v.name, _tvProvider)
                    : null;
                if (hotOfferImage != null) {
                  return _HotOfferImageCard(
                    variation: v,
                    image: hotOfferImage,
                    isSelected: _selectedVariationCode == v.code,
                    onTap: () => setState(() => _selectedVariationCode = v.code),
                  );
                }
                return _DataBundleCard(
                  variation: v,
                  isSelected: _selectedVariationCode == v.code,
                  onTap: () => setState(() => _selectedVariationCode = v.code),
                );
              },
            )
          else
            ...itemsForCategory.map((v) {
              final isSelected = _selectedVariationCode == v.code;
              return GestureDetector(
                onTap: () => setState(() => _selectedVariationCode = v.code),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: 20),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.lightBlue : AppColors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected ? AppColors.primaryBlue : AppColors.border,
                      width: isSelected ? 1.5 : 0.5,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(v.name, style: AppTextStyles.labelMedium),
                      ),
                      Text(
                        formatCurrency(v.price),
                        style: AppTextStyles.labelLarge.copyWith(
                          color: isSelected ? AppColors.primaryBlue : AppColors.darkText,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ],
    );
  }

  InputDecoration _fieldDecoration({required String hint, required IconData icon}) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        borderSide: const BorderSide(color: AppColors.primaryBlue, width: 1.5),
      ),
    );
  }
}

/// Compact 2-column bundle card for Data plans, replacing the previous
/// full-width row -- shows just the data size and duration prominently
/// (falls back to the raw plan name if that can't be parsed out of it)
/// plus price, no fake "was" price since VTpass doesn't give us one to
/// show honestly.
/// "Select Biller"-style bottom sheet: logo + name per provider, tap to
/// choose. Matches the reference design's picker for Cable TV -- no
/// cashback/discount badges shown, since this app doesn't have a real
/// cashback program backing that claim.
class _ProviderPickerSheet extends StatelessWidget {
  final List<_Network> providers;
  final String selectedId;

  const _ProviderPickerSheet({required this.providers, required this.selectedId});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: AppSizes.sm),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSizes.pagePadding, AppSizes.md, AppSizes.pagePadding, AppSizes.sm),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Select Provider', style: AppTextStyles.h3),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ...providers.map((p) {
            final isSelected = p.id == selectedId;
            return ListTile(
              onTap: () => Navigator.of(context).pop(p.id),
              leading: p.logo != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(p.logo!, height: 40, width: 40, fit: BoxFit.cover),
                    )
                  : null,
              title: Text(p.label, style: AppTextStyles.bodyLarge),
              trailing: isSelected ? const Icon(Icons.check_circle_rounded, color: AppColors.primaryBlue) : null,
            );
          }),
          const SizedBox(height: AppSizes.md),
        ],
      ),
    );
  }
}

class _DataBundleCard extends StatelessWidget {
  final VtpassVariation variation;
  final bool isSelected;
  final VoidCallback onTap;

  const _DataBundleCard({required this.variation, required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final parsed = _parseBundleName(variation.name);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppSizes.md),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.lightBlue : AppColors.white,
          borderRadius: BorderRadius.circular(AppSizes.radiusMd),
          border: Border.all(
            color: isSelected ? AppColors.primaryBlue : AppColors.border,
            width: isSelected ? 1.5 : 0.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            if (parsed != null) ...[
              Text(
                parsed.size,
                style: AppTextStyles.labelLarge.copyWith(
                  fontSize: 17,
                  color: isSelected ? AppColors.primaryBlue : AppColors.darkText,
                ),
              ),
              if (parsed.duration != null)
                Text(
                  parsed.duration!,
                  style: AppTextStyles.caption.copyWith(color: AppColors.greyText, letterSpacing: 0.5),
                ),
            ] else
              Text(
                variation.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.labelMedium,
              ),
            Text(
              formatCurrency(variation.price),
              style: AppTextStyles.labelLarge.copyWith(
                color: isSelected ? AppColors.primaryBlue : AppColors.darkText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Renders the user's own DStv promo image as a full-bleed banner card for
// Hot Offers bouquets, with the bouquet name + price overlaid at the
// bottom -- matches the promo-image style the user sent rather than the
// plain text/price row _DataBundleCard uses for everything else.
class _HotOfferImageCard extends StatelessWidget {
  final VtpassVariation variation;
  final String image;
  final bool isSelected;
  final VoidCallback onTap;

  const _HotOfferImageCard({
    required this.variation,
    required this.image,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppSizes.radiusMd),
          border: Border.all(
            color: isSelected ? AppColors.primaryBlue : AppColors.border,
            width: isSelected ? 2 : 0.5,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(image, fit: BoxFit.cover, cacheWidth: 800),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black.withValues(alpha: 0.75), Colors.transparent],
                ),
              ),
            ),
            Positioned(
              left: AppSizes.sm,
              right: AppSizes.sm,
              bottom: AppSizes.sm,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      variation.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.labelMedium.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.only(left: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(AppSizes.radiusRound),
                    ),
                    child: Text(
                      formatCurrency(variation.price),
                      style: AppTextStyles.caption.copyWith(color: AppColors.darkText, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              const Positioned(
                top: 6,
                right: 6,
                child: Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              ),
          ],
        ),
      ),
    );
  }
}
