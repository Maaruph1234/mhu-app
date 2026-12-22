import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/data_plan_rules.dart';

/// Client-side wrapper around the shared `vtpass-purchase` Supabase Edge
/// Function -- the SAME function the sibling React web app uses (same
/// Supabase project), so purchases behave identically on both apps. See
/// src/lib/vtpass.ts in the web project for the payload shapes this
/// mirrors; do not invent new fields here without updating both.
class VtpassPurchaseResult {
  final bool success;
  final String reference;
  final String message;
  VtpassPurchaseResult({
    required this.success,
    required this.reference,
    required this.message,
  });

  factory VtpassPurchaseResult.fromMap(Map<String, dynamic> map) {
    return VtpassPurchaseResult(
      success: map['success'] == true,
      reference: map['reference'] as String? ?? '',
      message: map['message'] as String? ?? '',
    );
  }
}

class VtpassVariation {
  final String code;
  final String name;
  final double price;
  VtpassVariation({required this.code, required this.name, required this.price});

  factory VtpassVariation.fromMap(Map<String, dynamic> map) {
    return VtpassVariation(
      code: map['code'] as String? ?? '',
      name: map['name'] as String? ?? '',
      price: (map['price'] as num?)?.toDouble() ?? 0,
    );
  }
}

class VtpassService {
  static final _client = Supabase.instance.client;

  static Future<VtpassPurchaseResult> purchase({
    required String service, // airtime | data | tv-subscription | electricity | exam-pin
    required String serviceId,
    String? variationCode,
    double? amount,
    String? phone,
    String? smartcardNumber,
    String? meterNumber,
    String? meterType, // prepaid | postpaid
    int? quantity,
  }) async {
    final res = await _client.functions.invoke(
      'vtpass-purchase',
      body: {
        'action': 'pay',
        'service': service,
        'serviceId': serviceId,
        if (variationCode != null) 'variationCode': variationCode,
        if (amount != null) 'amount': amount,
        if (phone != null) 'phone': phone,
        if (smartcardNumber != null) 'smartcardNumber': smartcardNumber,
        if (meterNumber != null) 'meterNumber': meterNumber,
        if (meterType != null) 'meterType': meterType,
        if (quantity != null) 'quantity': quantity,
      },
    );
    final data = res.data as Map<String, dynamic>? ?? {};
    return VtpassPurchaseResult.fromMap(data);
  }

  static Future<Map<String, dynamic>> verifyMeter({
    required String disco,
    required String meterNumber,
    required String meterType,
  }) async {
    final res = await _client.functions.invoke(
      'vtpass-purchase',
      body: {
        'action': 'verify',
        'service': 'electricity',
        'serviceId': disco,
        'meterNumber': meterNumber,
        'meterType': meterType,
      },
    );
    return res.data as Map<String, dynamic>? ?? {};
  }

  static Future<Map<String, dynamic>> verifySmartcard({
    required String provider,
    required String smartcardNumber,
  }) async {
    final res = await _client.functions.invoke(
      'vtpass-purchase',
      body: {
        'action': 'verify',
        'service': 'tv-subscription',
        'serviceId': provider,
        'smartcardNumber': smartcardNumber,
      },
    );
    return res.data as Map<String, dynamic>? ?? {};
  }

  /// Real, live variation codes/prices from VTpass (bouquets / data plans)
  /// -- never hardcode these, VTpass rejects made-up codes.
  static Future<List<VtpassVariation>> getVariations({
    required String service, // data | tv-subscription
    required String serviceId,
  }) async {
    final res = await _client.functions.invoke(
      'vtpass-purchase',
      body: {'action': 'variations', 'service': service, 'serviceId': serviceId},
    );
    final data = res.data as Map<String, dynamic>? ?? {};
    final list = (data['variations'] as List? ?? []).cast<Map<String, dynamic>>();
    final variations = list.map(VtpassVariation.fromMap).toList();
    if (service != 'data') return variations;
    // Per-plan margins (same table as the web app's dataPlanMarkups.ts).
    return variations
        .map((v) => VtpassVariation(
              code: v.code,
              name: v.name,
              price: applyDataPlanMarkup(v.code, v.price),
            ))
        .toList();
  }
}
