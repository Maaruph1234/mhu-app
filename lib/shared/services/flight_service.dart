import 'package:supabase_flutter/supabase_flutter.dart';

/// Client-side wrapper around the payvessel-flight Supabase Edge Function.
/// Mirrors src/lib/flights.ts in the sibling React web app exactly (same
/// shared Supabase project, same edge function). See that edge function's
/// header comment for why quotes are persisted server-side before booking.
///
/// Extended to carry cabin class, multi-city itineraries, and
/// children/infants counts through to the edge function -- it already
/// forwarded these fields to Payvessel untouched, only this Dart wrapper
/// was scoped down to economy/adults-only. Kept in sync with the website's
/// FlightSearchOption/FlightQuote/FlightPassengerInput types.
class FlightAirport {
  final String code;
  final String name;
  final String city;

  FlightAirport({required this.code, required this.name, required this.city});

  factory FlightAirport.fromMap(Map<String, dynamic> map) {
    return FlightAirport(
      code: map['airport_code'] as String? ?? '',
      name: map['airport_name'] as String? ?? '',
      city: map['city'] as String? ?? '',
    );
  }
}

class FlightJourney {
  final String? departureCode;
  final String? departureAirportName;
  final String? arrivalCode;
  final String? arrivalAirportName;
  final String? departureDatetime;
  final String? arrivalDatetime;
  final String? tripDuration;
  final int? stopCount;

  FlightJourney({
    this.departureCode,
    this.departureAirportName,
    this.arrivalCode,
    this.arrivalAirportName,
    this.departureDatetime,
    this.arrivalDatetime,
    this.tripDuration,
    this.stopCount,
  });

  factory FlightJourney.fromMap(Map<String, dynamic> map) {
    return FlightJourney(
      departureCode: map['departure_airport_code'] as String?,
      departureAirportName: map['departure_airport_name'] as String?,
      arrivalCode: map['arrival_airport_code'] as String?,
      arrivalAirportName: map['arrival_airport_name'] as String?,
      departureDatetime: map['departure_datetime'] as String?,
      arrivalDatetime: map['arrival_datetime'] as String?,
      tripDuration: map['trip_duration'] as String?,
      stopCount: (map['stop_count'] as num?)?.toInt(),
    );
  }
}

class FlightSearchOption {
  final String selectionToken;
  final String? airlineName;
  final String? airlineLogoUrl;
  final bool? isRefundable;
  final String currencyCode;
  final double totalAmount;
  final List<FlightJourney> journeys;

  FlightSearchOption({
    required this.selectionToken,
    required this.airlineName,
    required this.airlineLogoUrl,
    required this.isRefundable,
    required this.currencyCode,
    required this.totalAmount,
    required this.journeys,
  });

  factory FlightSearchOption.fromMap(Map<String, dynamic> map) {
    final pricing = map['pricing'] as Map<String, dynamic>? ?? {};
    return FlightSearchOption(
      selectionToken: map['selection_token'] as String? ?? '',
      airlineName: map['airline_name'] as String?,
      airlineLogoUrl: map['airline_logo_url'] as String?,
      isRefundable: map['is_refundable'] as bool?,
      currencyCode: pricing['currency_code'] as String? ?? 'USD',
      totalAmount: double.tryParse('${pricing['total_amount'] ?? 0}') ?? 0,
      journeys: ((map['journeys'] as List?) ?? []).cast<Map<String, dynamic>>().map(FlightJourney.fromMap).toList(),
    );
  }
}

class FlightQuote {
  final String id;
  final String? airlineName;
  final String? airlineLogoUrl;
  final double amountNgn;
  final String expiresAt;
  final List<FlightJourney> journeys;

  FlightQuote({
    required this.id,
    required this.airlineName,
    required this.airlineLogoUrl,
    required this.amountNgn,
    required this.expiresAt,
    required this.journeys,
  });

  factory FlightQuote.fromMap(Map<String, dynamic> map) {
    return FlightQuote(
      id: map['id'] as String? ?? '',
      airlineName: map['airlineName'] as String?,
      airlineLogoUrl: map['airlineLogoUrl'] as String?,
      amountNgn: double.tryParse('${map['amountNgn'] ?? 0}') ?? 0,
      expiresAt: map['expiresAt'] as String? ?? '',
      journeys: ((map['journeys'] as List?) ?? []).cast<Map<String, dynamic>>().map(FlightJourney.fromMap).toList(),
    );
  }
}

class FlightOrder {
  final String id;
  final String routeSummary;
  final double amountNgn;
  final String status;

  FlightOrder({required this.id, required this.routeSummary, required this.amountNgn, required this.status});

  factory FlightOrder.fromMap(Map<String, dynamic> map) {
    return FlightOrder(
      id: map['id'] as String? ?? '',
      routeSummary: map['route_summary'] as String? ?? '',
      amountNgn: double.tryParse('${map['amount_ngn'] ?? 0}') ?? 0,
      status: map['status'] as String? ?? 'pending',
    );
  }
}

/// One leg of an itinerary for search -- departure/arrival airport codes
/// plus a departure date (YYYY-MM-DD).
class FlightItineraryLeg {
  final String departureAirportCode;
  final String arrivalAirportCode;
  final String departureDate;

  FlightItineraryLeg({
    required this.departureAirportCode,
    required this.arrivalAirportCode,
    required this.departureDate,
  });

  Map<String, String> toMap() => {
        'departure_airport_code': departureAirportCode,
        'arrival_airport_code': arrivalAirportCode,
        'departure_date': departureDate,
      };
}

/// One passenger's details for order creation. passengerType must be one
/// of Adult/Child/Infant to match Payvessel's schema.
class FlightPassengerInput {
  final String passengerType;
  final String firstName;
  final String lastName;
  final String? dateOfBirth;
  final String? email;
  final String? phoneNumber;

  FlightPassengerInput({
    required this.passengerType,
    required this.firstName,
    required this.lastName,
    this.dateOfBirth,
    this.email,
    this.phoneNumber,
  });

  Map<String, dynamic> toMap() => {
        'passenger_type': passengerType,
        'first_name': firstName,
        'last_name': lastName,
        if (dateOfBirth != null && dateOfBirth!.isNotEmpty) 'date_of_birth': dateOfBirth,
        if (email != null) 'email': email,
        if (phoneNumber != null) 'phone_number': phoneNumber,
      };
}

class FlightService {
  static final _client = Supabase.instance.client;

  static Future<Map<String, dynamic>> _invoke(Map<String, dynamic> payload) async {
    final res = await _client.functions.invoke('payvessel-flight', body: payload);
    final data = res.data as Map<String, dynamic>? ?? {};
    if (data['error'] != null) throw Exception(data['error'] as String);
    return data;
  }

  static Future<List<FlightAirport>> listAirports() async {
    final data = await _invoke({'action': 'airports'});
    return ((data['airports'] as List?) ?? []).cast<Map<String, dynamic>>().map(FlightAirport.fromMap).toList();
  }

  /// searchType: 'oneway' | 'return' | 'multidestination'
  /// cabinClass: 'economy' | 'premium_economy' | 'business' | 'first'
  static Future<List<FlightSearchOption>> search({
    required String searchType,
    required String cabinClass,
    required int adults,
    int children = 0,
    int infants = 0,
    required List<FlightItineraryLeg> itineraries,
  }) async {
    final data = await _invoke({
      'action': 'search',
      'searchType': searchType,
      'cabinClass': cabinClass,
      'adults': adults,
      'children': children,
      'infants': infants,
      'itineraries': itineraries.map((l) => l.toMap()).toList(),
    });
    return ((data['options'] as List?) ?? []).cast<Map<String, dynamic>>().map(FlightSearchOption.fromMap).toList();
  }

  static Future<FlightQuote> createQuote(String selectionToken) async {
    final data = await _invoke({'action': 'quote', 'selectionToken': selectionToken});
    return FlightQuote.fromMap(data['quote'] as Map<String, dynamic>);
  }

  static Future<FlightOrder> createOrder(String quoteId, List<FlightPassengerInput> passengers) async {
    final data = await _invoke({
      'action': 'createOrder',
      'quoteId': quoteId,
      'passengers': passengers.map((p) => p.toMap()).toList(),
    });
    return FlightOrder.fromMap(data['order'] as Map<String, dynamic>);
  }

  static Future<List<FlightOrder>> listOrders() async {
    final data = await _invoke({'action': 'list'});
    return ((data['orders'] as List?) ?? []).cast<Map<String, dynamic>>().map(FlightOrder.fromMap).toList();
  }
}
