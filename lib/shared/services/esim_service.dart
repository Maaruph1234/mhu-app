import 'package:supabase_flutter/supabase_flutter.dart';

/// Client-side wrapper around the payvessel-esim Supabase Edge Function.
/// Mirrors src/lib/esim.ts in the sibling React web app exactly (same
/// shared Supabase project, same edge function).
class EsimRegion {
  final String code;
  final String name;
  final List<EsimRegion> subLocations;

  EsimRegion({required this.code, required this.name, required this.subLocations});

  factory EsimRegion.fromMap(Map<String, dynamic> map) {
    return EsimRegion(
      code: map['code'] as String? ?? '',
      name: map['name'] as String? ?? '',
      subLocations: ((map['sub_locations'] as List?) ?? [])
          .cast<Map<String, dynamic>>()
          .map(EsimRegion.fromMap)
          .toList(),
    );
  }
}

class EsimPackage {
  final String packageCode;
  final String name;
  final double? priceNaira;
  final double priceUsd;
  final int volumeBytes;
  final int duration;
  final String durationUnit;
  final String location;
  final bool favorite;
  final String? speed;

  EsimPackage({
    required this.packageCode,
    required this.name,
    required this.priceNaira,
    required this.priceUsd,
    required this.volumeBytes,
    required this.duration,
    required this.durationUnit,
    required this.location,
    this.favorite = false,
    this.speed,
  });

  factory EsimPackage.fromMap(Map<String, dynamic> map) {
    return EsimPackage(
      packageCode: map['package_code'] as String? ?? '',
      name: map['name'] as String? ?? '',
      priceNaira: map['price_naira'] == null ? null : double.tryParse('${map['price_naira']}'),
      priceUsd: double.tryParse('${map['price_usd'] ?? 0}') ?? 0,
      volumeBytes: (map['volume_bytes'] as num?)?.toInt() ?? 0,
      duration: (map['duration'] as num?)?.toInt() ?? 0,
      durationUnit: map['duration_unit'] as String? ?? '',
      location: map['location'] as String? ?? '',
      favorite: map['favorite'] as bool? ?? false,
      speed: map['speed'] as String?,
    );
  }
}

class EsimOrder {
  final String id;
  final String payvesselOrderId;
  final String packageName;
  final String location;
  final double amountNgn;
  final String status;
  final String? qrCodeUrl;

  EsimOrder({
    required this.id,
    required this.payvesselOrderId,
    required this.packageName,
    required this.location,
    required this.amountNgn,
    required this.status,
    required this.qrCodeUrl,
  });

  factory EsimOrder.fromMap(Map<String, dynamic> map) {
    return EsimOrder(
      id: map['id'] as String? ?? '',
      payvesselOrderId: map['payvessel_order_id'] as String? ?? '',
      packageName: map['package_name'] as String? ?? '',
      location: map['location'] as String? ?? '',
      amountNgn: double.tryParse('${map['amount_ngn'] ?? 0}') ?? 0,
      status: map['status'] as String? ?? 'pending',
      qrCodeUrl: map['qr_code_url'] as String?,
    );
  }
}

class EsimService {
  static final _client = Supabase.instance.client;

  static Future<Map<String, dynamic>> _invoke(Map<String, dynamic> payload) async {
    final res = await _client.functions.invoke('payvessel-esim', body: payload);
    final data = res.data as Map<String, dynamic>? ?? {};
    if (data['error'] != null) throw Exception(data['error'] as String);
    return data;
  }

  static Future<List<EsimRegion>> listRegions() async {
    final data = await _invoke({'action': 'regions'});
    return ((data['regions'] as List?) ?? []).cast<Map<String, dynamic>>().map(EsimRegion.fromMap).toList();
  }

  static Future<List<EsimPackage>> listPackages({String? locationCode}) async {
    final data = await _invoke({'action': 'packages', if (locationCode != null) 'locationCode': locationCode});
    return ((data['packages'] as List?) ?? []).cast<Map<String, dynamic>>().map(EsimPackage.fromMap).toList();
  }

  static Future<EsimOrder> createOrder(String packageCode) async {
    final data = await _invoke({'action': 'create', 'packageCode': packageCode});
    return EsimOrder.fromMap(data['order'] as Map<String, dynamic>);
  }

  static Future<List<EsimOrder>> listOrders() async {
    final data = await _invoke({'action': 'list'});
    return ((data['orders'] as List?) ?? []).cast<Map<String, dynamic>>().map(EsimOrder.fromMap).toList();
  }
}
