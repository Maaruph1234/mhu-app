import 'package:flutter/material.dart';
import '../../../../shared/services/supabase_providers.dart' show formatCurrency;
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/services/flight_service.dart';
import '../../../../shared/widgets/mhu_button.dart';
import '../../../../shared/widgets/mhu_text_field.dart';
import '../../../../shared/utils/error_display.dart';
import '../../../../shared/utils/pin_flow.dart';

/// Flight search + booking via Payvessel's VaaS Flight API. Mirrors
/// src/pages/dashboard/FlightBooking.tsx in the sibling React web app --
/// supports one-way, round-trip, and multi-city itineraries, cabin class,
/// and multiple adult/child/infant passengers each with their own details
/// form. See that file and the shared payvessel-flight edge function for
/// the full design reasoning (it already forwarded all of this to
/// Payvessel untouched -- only this screen was scoped down before).
class FlightBookingScreen extends StatefulWidget {
  const FlightBookingScreen({super.key});

  @override
  State<FlightBookingScreen> createState() => _FlightBookingScreenState();
}

enum _Step { search, results, quote, done }

const _cabinLabels = {
  'economy': 'Economy',
  'premium_economy': 'Premium Economy',
  'business': 'Business',
  'first': 'First Class',
};

class _Leg {
  String? from;
  String? to;
  DateTime? date;
}

class _PassengerForm {
  final String type; // Adult | Child | Infant
  final String label;
  final firstName = TextEditingController();
  final lastName = TextEditingController();
  DateTime? dob;

  _PassengerForm(this.type, this.label);

  void dispose() {
    firstName.dispose();
    lastName.dispose();
  }
}

class _FlightBookingScreenState extends State<FlightBookingScreen> {
  List<FlightAirport> _airports = [];
  bool _loadingAirports = true;
  String? _airportsError;
  _Step _step = _Step.search;
  String _tripType = 'oneway'; // oneway | return | multidestination
  List<_Leg> _legs = [_Leg()];
  String _cabinClass = 'economy';
  int _adults = 1;
  int _children = 0;
  int _infants = 0;
  List<FlightSearchOption> _options = [];
  FlightQuote? _quote;
  List<_PassengerForm> _passengers = [];
  List<FlightOrder> _orders = [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAirports();
    FlightService.listOrders().then((o) => setState(() => _orders = o));
  }

  // Previously had no error handling at all -- if this call failed (network
  // blip, Payvessel's flight API down, etc.) the airport list just silently
  // stayed empty forever with nothing telling the user why the From/To
  // pickers had nothing in them. Now surfaces the real error and offers a
  // retry instead of a dead end.
  Future<void> _loadAirports() async {
    setState(() {
      _loadingAirports = true;
      _airportsError = null;
    });
    try {
      final airports = await FlightService.listAirports();
      if (mounted) setState(() => _airports = airports);
    } catch (e) {
      if (mounted) setState(() => _airportsError = describeError(e));
    } finally {
      if (mounted) setState(() => _loadingAirports = false);
    }
  }

  @override
  void dispose() {
    for (final p in _passengers) {
      p.dispose();
    }
    super.dispose();
  }

  String _fmtDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _fmtDateTime(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final d = DateTime.tryParse(iso);
    if (d == null) return '';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '${months[d.month - 1]} ${d.day}, $hh:$mm';
  }

  void _setTripType(String t) {
    setState(() {
      _tripType = t;
      if (t == 'oneway') {
        _legs = [_legs.isNotEmpty ? _legs[0] : _Leg()];
      } else if (t == 'return') {
        _legs = [_legs.isNotEmpty ? _legs[0] : _Leg(), _legs.length > 1 ? _legs[1] : _Leg()];
      } else if (_legs.length < 2) {
        _legs = [..._legs, _Leg()];
      }
    });
  }

  Future<void> _pickLegDate(_Leg leg) async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null) setState(() => leg.date = picked);
  }

  Future<void> _search() async {
    setState(() => _error = null);
    if (_legs.any((l) => l.from == null || l.to == null || l.date == null)) {
      setState(() => _error = 'Fill in every flight leg');
      return;
    }
    setState(() => _loading = true);
    try {
      final itineraries = _legs
          .map((l) => FlightItineraryLeg(
                departureAirportCode: l.from!,
                arrivalAirportCode: l.to!,
                departureDate: _fmtDate(l.date!),
              ))
          .toList();
      _options = await FlightService.search(
        searchType: _tripType,
        cabinClass: _cabinClass,
        adults: _adults,
        children: _children,
        infants: _infants,
        itineraries: itineraries,
      );
      setState(() => _step = _Step.results);
    } catch (e) {
      setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<_PassengerForm> _buildPassengerForms() {
    final list = <_PassengerForm>[];
    for (var i = 0; i < _adults; i++) {
      list.add(_PassengerForm('Adult', 'Adult ${i + 1}'));
    }
    for (var i = 0; i < _children; i++) {
      list.add(_PassengerForm('Child', 'Child ${i + 1}'));
    }
    for (var i = 0; i < _infants; i++) {
      list.add(_PassengerForm('Infant', 'Infant ${i + 1}'));
    }
    return list;
  }

  Future<void> _select(FlightSearchOption option) async {
    setState(() {
      _error = null;
      _loading = true;
    });
    try {
      _quote = await FlightService.createQuote(option.selectionToken);
      for (final p in _passengers) {
        p.dispose();
      }
      _passengers = _buildPassengerForms();
      final user = Supabase.instance.client.auth.currentUser;
      final name = user?.userMetadata?['full_name'] as String?;
      if (_passengers.isNotEmpty && _passengers.first.type == 'Adult' && name != null && name.trim().isNotEmpty) {
        final parts = name.trim().split(' ');
        _passengers.first.firstName.text = parts.first;
        _passengers.first.lastName.text = parts.length > 1 ? parts.sublist(1).join(' ') : '';
      }
      setState(() => _step = _Step.quote);
    } catch (e) {
      setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _book() async {
    if (_quote == null) return;
    setState(() => _error = null);
    final missing = _passengers.any((p) => p.firstName.text.trim().isEmpty || p.lastName.text.trim().isEmpty);
    if (missing) {
      setState(() => _error = "Enter every passenger's full name");
      return;
    }

    final pinOk = await requireTransactionPin(context);
    if (!mounted) return;
    if (!pinOk) {
      setState(() => _error = 'Booking cancelled — a transaction PIN is required to pay.');
      return;
    }

    setState(() => _loading = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      final inputs = <FlightPassengerInput>[];
      for (var i = 0; i < _passengers.length; i++) {
        final p = _passengers[i];
        inputs.add(FlightPassengerInput(
          passengerType: p.type,
          firstName: p.firstName.text.trim(),
          lastName: p.lastName.text.trim(),
          dateOfBirth: p.dob != null ? _fmtDate(p.dob!) : null,
          email: i == 0 ? user?.email : null,
        ));
      }
      final order = await FlightService.createOrder(_quote!.id, inputs);
      setState(() {
        _orders = [order, ..._orders];
        _step = _Step.done;
      });
    } catch (e) {
      setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _resetSearch() {
    setState(() {
      _step = _Step.search;
      _options = [];
      _quote = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20), onPressed: () => context.pop()),
        title: Text('Book a Flight', style: AppTextStyles.h3),
      ),
      body: ListView(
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
          if (_step == _Step.search) _buildSearchForm(),
          if (_step == _Step.results) _buildResults(),
          if (_step == _Step.quote && _quote != null) _buildQuote(),
          if (_step == _Step.done) _buildDone(),
          const SizedBox(height: AppSizes.lg),
          Text('My bookings', style: AppTextStyles.labelLarge),
          const SizedBox(height: AppSizes.sm),
          if (_orders.isEmpty)
            Text('No flight bookings yet.', style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText))
          else
            ..._orders.map((o) => Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(AppSizes.sm),
                  decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(o.routeSummary, style: AppTextStyles.labelMedium),
                      Text('${formatCurrency(o.amountNgn)} · ${o.status}', style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText)),
                    ],
                  ),
                )),
        ],
      ),
    );
  }

  Widget _buildSearchForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
          child: Row(
            children: [
              _tripTypeSegment('oneway', 'One way'),
              _tripTypeSegment('return', 'Round trip'),
              _tripTypeSegment('multidestination', 'Multi-city'),
            ],
          ),
        ),
        const SizedBox(height: AppSizes.md),
        if (_loadingAirports)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSizes.sm),
            child: Text('Loading airports…', style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText)),
          ),
        if (_airportsError != null && !_loadingAirports)
          Container(
            margin: const EdgeInsets.only(bottom: AppSizes.sm),
            padding: const EdgeInsets.all(AppSizes.sm),
            decoration: BoxDecoration(color: AppColors.errorLight, borderRadius: BorderRadius.circular(AppSizes.radiusSm)),
            child: Row(
              children: [
                Expanded(
                  child: Text("Couldn't load airports: $_airportsError", style: const TextStyle(color: AppColors.error, fontSize: 13)),
                ),
                TextButton(onPressed: _loadAirports, child: const Text('Retry')),
              ],
            ),
          ),
        ...List.generate(_legs.length, (i) => _buildLeg(i)),
        if (_tripType == 'multidestination' && _legs.length < 5)
          TextButton.icon(
            onPressed: () => setState(() => _legs = [..._legs, _Leg()]),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Add another flight'),
          ),
        const SizedBox(height: AppSizes.sm),
        Text('Cabin class', style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText)),
        const SizedBox(height: 4),
        DropdownButtonFormField<String>(
          value: _cabinClass,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          items: _cabinLabels.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
          onChanged: (v) => setState(() => _cabinClass = v ?? 'economy'),
        ),
        const SizedBox(height: AppSizes.sm),
        Row(
          children: [
            Expanded(child: _counterField('Adults', _adults, 1, (v) => setState(() => _adults = v))),
            const SizedBox(width: AppSizes.sm),
            Expanded(child: _counterField('Children', _children, 0, (v) => setState(() => _children = v))),
            const SizedBox(width: AppSizes.sm),
            Expanded(child: _counterField('Infants', _infants, 0, (v) => setState(() => _infants = v))),
          ],
        ),
        const SizedBox(height: AppSizes.md),
        MhuButton(label: 'Search flights', onPressed: _loading ? null : _search, isLoading: _loading),
      ],
    );
  }

  Widget _tripTypeSegment(String value, String label) {
    final selected = _tripType == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => _setTripType(value),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppColors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(AppSizes.radiusSm),
            boxShadow: selected ? [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 4)] : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: AppTextStyles.bodySmall.copyWith(
              color: selected ? AppColors.darkText : AppColors.greyText,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLeg(int i) {
    final leg = _legs[i];
    return Container(
      margin: const EdgeInsets.only(bottom: AppSizes.sm),
      padding: const EdgeInsets.all(AppSizes.sm),
      decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_tripType == 'multidestination')
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('FLIGHT ${i + 1}', style: AppTextStyles.caption.copyWith(fontWeight: FontWeight.w600)),
                if (_legs.length > 2)
                  GestureDetector(
                    onTap: () => setState(() => _legs = List.of(_legs)..removeAt(i)),
                    child: const Icon(Icons.delete_outline, size: 16, color: AppColors.greyText),
                  ),
              ],
            ),
          Row(
            children: [
              Expanded(child: _airportDropdown('From', leg.from, (v) => setState(() => leg.from = v))),
              const SizedBox(width: AppSizes.sm),
              Expanded(child: _airportDropdown('To', leg.to, (v) => setState(() => leg.to = v))),
            ],
          ),
          const SizedBox(height: AppSizes.sm),
          GestureDetector(
            onTap: () => _pickLegDate(leg),
            child: AbsorbPointer(
              child: MhuTextField(
                label: 'Departure date',
                hint: 'Select date',
                controller: TextEditingController(text: leg.date != null ? _fmtDate(leg.date!) : ''),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _counterField(String label, int value, int min, void Function(int) onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText)),
        const SizedBox(height: 4),
        Row(
          children: [
            _stepperButton(Icons.remove, () => onChanged(value > min ? value - 1 : min)),
            Expanded(child: Text('$value', textAlign: TextAlign.center, style: AppTextStyles.labelMedium)),
            _stepperButton(Icons.add, () => onChanged(value + 1)),
          ],
        ),
      ],
    );
  }

  Widget _stepperButton(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(AppSizes.radiusSm)),
        child: Icon(icon, size: 14, color: AppColors.darkText),
      ),
    );
  }

  // A plain dropdown doesn't scale to a worldwide airport list (hundreds of
  // entries) -- opens a searchable bottom sheet instead, same pattern as
  // send_money_screen.dart's bank picker.
  Widget _airportDropdown(String label, String? value, void Function(String?) onChanged) {
    FlightAirport? selected;
    if (value != null) {
      for (final a in _airports) {
        if (a.code == value) {
          selected = a;
          break;
        }
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText)),
        const SizedBox(height: 4),
        GestureDetector(
          onTap: _airports.isEmpty
              ? null
              : () async {
                  final picked = await showModalBottomSheet<String>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: AppColors.white,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(AppSizes.radiusLg)),
                    ),
                    builder: (_) => _AirportPickerSheet(airports: _airports),
                  );
                  if (picked != null) onChanged(picked);
                },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(4)),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    selected != null ? '${selected.city} (${selected.code})' : (_airports.isEmpty ? 'Unavailable' : 'Select'),
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyMedium.copyWith(color: selected != null ? AppColors.darkText : AppColors.greyText),
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.greyText, size: 20),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResults() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton(onPressed: _resetSearch, child: const Text('← New search')),
        if (_options.isEmpty)
          Text('No flights found for that route/date.', style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText)),
        ..._options.map((o) => Container(
              margin: const EdgeInsets.only(bottom: AppSizes.sm),
              padding: const EdgeInsets.all(AppSizes.md),
              decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          if (o.airlineLogoUrl != null) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: Image.network(o.airlineLogoUrl!, width: 22, height: 22, errorBuilder: (_, __, ___) => const SizedBox()),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Text(o.airlineName ?? 'Airline', style: AppTextStyles.labelMedium),
                          if (o.isRefundable == true) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: AppColors.successLight, borderRadius: BorderRadius.circular(20)),
                              child: Text('Refundable', style: AppTextStyles.caption.copyWith(color: AppColors.success)),
                            ),
                          ],
                        ],
                      ),
                      Text('${o.currencyCode} ${o.totalAmount.toStringAsFixed(0)}', style: AppTextStyles.labelLarge),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...o.journeys.map((j) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          children: [
                            Text('${j.departureCode ?? ''} → ${j.arrivalCode ?? ''}', style: AppTextStyles.bodySmall),
                            const SizedBox(width: 6),
                            Text('·', style: AppTextStyles.bodySmall.copyWith(color: AppColors.lightText)),
                            const SizedBox(width: 6),
                            Text(j.tripDuration ?? '', style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText)),
                            const SizedBox(width: 6),
                            Text('·', style: AppTextStyles.bodySmall.copyWith(color: AppColors.lightText)),
                            const SizedBox(width: 6),
                            Text(j.stopCount != null && j.stopCount! > 0 ? '${j.stopCount} stop(s)' : 'Nonstop',
                                style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText)),
                            const Spacer(),
                            Text(_fmtDateTime(j.departureDatetime), style: AppTextStyles.caption.copyWith(color: AppColors.lightText)),
                          ],
                        ),
                      )),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: MhuButton(label: 'Select', isLoading: _loading, onPressed: _loading ? null : () => _select(o)),
                  ),
                ],
              ),
            )),
      ],
    );
  }

  Widget _buildQuote() {
    final q = _quote!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Confirm your booking', style: AppTextStyles.labelLarge),
        const SizedBox(height: AppSizes.sm),
        Container(
          padding: const EdgeInsets.all(AppSizes.md),
          decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                if (q.airlineLogoUrl != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Image.network(q.airlineLogoUrl!, width: 20, height: 20, errorBuilder: (_, __, ___) => const SizedBox()),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(q.airlineName ?? '', style: AppTextStyles.labelMedium),
              ]),
              ...q.journeys.map((j) => Text(
                    '${j.departureCode ?? ''} → ${j.arrivalCode ?? ''}${j.departureDatetime != null ? ' · ${_fmtDateTime(j.departureDatetime)}' : ''}',
                    style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText),
                  )),
              const SizedBox(height: 8),
              Text(formatCurrency(q.amountNgn), style: AppTextStyles.h3),
            ],
          ),
        ),
        const SizedBox(height: AppSizes.md),
        ..._passengers.map((p) => Padding(
              padding: const EdgeInsets.only(bottom: AppSizes.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.label, style: AppTextStyles.labelMedium),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(child: MhuTextField(label: 'First name', controller: p.firstName)),
                    const SizedBox(width: AppSizes.sm),
                    Expanded(child: MhuTextField(label: 'Last name', controller: p.lastName)),
                  ]),
                  const SizedBox(height: AppSizes.sm),
                  GestureDetector(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        firstDate: DateTime(1920),
                        lastDate: DateTime.now(),
                        initialDate: DateTime.now().subtract(const Duration(days: 365 * 20)),
                      );
                      if (picked != null) setState(() => p.dob = picked);
                    },
                    child: AbsorbPointer(
                      child: MhuTextField(
                        label: p.type == 'Adult' ? 'Date of birth (optional)' : 'Date of birth',
                        hint: 'Select date',
                        controller: TextEditingController(text: p.dob != null ? _fmtDate(p.dob!) : ''),
                      ),
                    ),
                  ),
                ],
              ),
            )),
        MhuButton(label: 'Confirm & book', onPressed: _loading ? null : _book, isLoading: _loading),
      ],
    );
  }

  Widget _buildDone() {
    return Column(
      children: [
        const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 48),
        const SizedBox(height: AppSizes.sm),
        Text('Booking submitted', style: AppTextStyles.h3),
        const SizedBox(height: 4),
        Text('Track its status below under "My bookings".', style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText)),
        const SizedBox(height: AppSizes.md),
        MhuButton(label: 'Book another flight', isFullWidth: false, onPressed: _resetSearch),
      ],
    );
  }
}

/// Bottom sheet with a search field over the full airport list -- same
/// pattern as send_money_screen.dart's _BankPickerSheet, needed because a
/// worldwide airport list is far too long for a plain dropdown to be
/// usable.
class _AirportPickerSheet extends StatefulWidget {
  final List<FlightAirport> airports;
  const _AirportPickerSheet({required this.airports});

  @override
  State<_AirportPickerSheet> createState() => _AirportPickerSheetState();
}

class _AirportPickerSheetState extends State<_AirportPickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final filtered = query.isEmpty
        ? widget.airports
        : widget.airports
            .where((a) =>
                a.city.toLowerCase().contains(query) ||
                a.name.toLowerCase().contains(query) ||
                a.code.toLowerCase().contains(query))
            .toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            const SizedBox(height: AppSizes.sm),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2))),
            Padding(
              padding: const EdgeInsets.all(AppSizes.pagePadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Select airport', style: AppTextStyles.h3),
                  const SizedBox(height: AppSizes.md),
                  TextField(
                    controller: _searchController,
                    autofocus: true,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: 'Search city, airport, or code',
                      prefixIcon: const Icon(Icons.search_rounded),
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
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text('No airports match "$_query"', style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText)),
                    )
                  : ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, i) {
                        final a = filtered[i];
                        return ListTile(
                          title: Text('${a.city} (${a.code})', style: AppTextStyles.bodyMedium),
                          subtitle: Text(a.name, style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText)),
                          onTap: () => Navigator.of(context).pop(a.code),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
