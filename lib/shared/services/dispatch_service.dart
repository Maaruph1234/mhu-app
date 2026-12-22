import 'package:supabase_flutter/supabase_flutter.dart';

/// Real dispatch pipeline: customer books -> online riders see it in a
/// live pending list -> first to accept wins (atomic, enforced in
/// Postgres) -> rider updates status as they go -> both sides watch the
/// same row over realtime. Replaces the previous "grab the first online
/// rider automatically" placeholder in price_calculator_screen.dart and
/// the fully faked movement/ETA simulation in live_tracking_screen.dart.
///
/// See supabase/dispatch_schema.sql for the schema/RPCs this wraps, and
/// its header comment for exactly which columns already existed in
/// production vs. were added for this feature.
class Rider {
  final String id;
  final String userId;
  final bool isOnline;
  final double? currentLat;
  final double? currentLng;
  final double? rating;
  final String? plateNumber;
  final String? displayName;
  final String? phoneNumber;
  // 'pending' | 'approved' | 'rejected' -- see supabase/rider_application_schema.sql.
  // Defaults to 'approved' for rows created before that migration existed
  // (the column itself defaults to 'approved' server-side for the same
  // backward-compatibility reason), so this never wrongly locks out an
  // already-active rider.
  final String applicationStatus;
  final String? vehicleType;
  final String? idType;
  final String? idNumber;

  Rider({
    required this.id,
    required this.userId,
    required this.isOnline,
    this.currentLat,
    this.currentLng,
    this.rating,
    this.plateNumber,
    this.displayName,
    this.phoneNumber,
    this.applicationStatus = 'approved',
    this.vehicleType,
    this.idType,
    this.idNumber,
  });

  bool get isApproved => applicationStatus == 'approved';
  bool get isPending => applicationStatus == 'pending';
  bool get isRejected => applicationStatus == 'rejected';

  factory Rider.fromMap(Map<String, dynamic> map) {
    final userMap = map['users'] as Map<String, dynamic>?;
    return Rider(
      id: map['id'] as String? ?? '',
      userId: map['user_id'] as String? ?? '',
      isOnline: map['is_online'] as bool? ?? false,
      currentLat: (map['current_lat'] as num?)?.toDouble(),
      currentLng: (map['current_lng'] as num?)?.toDouble(),
      rating: (map['rating'] as num?)?.toDouble(),
      plateNumber: map['plate_number'] as String?,
      displayName: userMap?['display_name'] as String?,
      phoneNumber: userMap?['phone_number'] as String?,
      applicationStatus: map['application_status'] as String? ?? 'approved',
      vehicleType: map['vehicle_type'] as String?,
      idType: map['id_type'] as String?,
      idNumber: map['id_number'] as String?,
    );
  }
}

class Dispatch {
  final String id;
  final String userId;
  final String pickup;
  final String dropoff;
  final double? pickupLat;
  final double? pickupLng;
  final double? dropoffLat;
  final double? dropoffLng;
  final String packageType;
  final String deliveryType;
  final double amount;
  final String status;
  final String? riderId;
  final Rider? rider;
  final DateTime? createdAt;

  Dispatch({
    required this.id,
    required this.userId,
    required this.pickup,
    required this.dropoff,
    this.pickupLat,
    this.pickupLng,
    this.dropoffLat,
    this.dropoffLng,
    required this.packageType,
    required this.deliveryType,
    required this.amount,
    required this.status,
    this.riderId,
    this.rider,
    this.createdAt,
  });

  factory Dispatch.fromMap(Map<String, dynamic> map) {
    final riderMap = map['riders'] as Map<String, dynamic>?;
    return Dispatch(
      id: map['id'] as String? ?? '',
      userId: map['user_id'] as String? ?? '',
      pickup: map['pickup'] as String? ?? '',
      dropoff: map['dropoff'] as String? ?? '',
      pickupLat: (map['pickup_lat'] as num?)?.toDouble(),
      pickupLng: (map['pickup_lng'] as num?)?.toDouble(),
      dropoffLat: (map['dropoff_lat'] as num?)?.toDouble(),
      dropoffLng: (map['dropoff_lng'] as num?)?.toDouble(),
      packageType: map['package_type'] as String? ?? '',
      deliveryType: map['delivery_type'] as String? ?? '',
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      status: map['status'] as String? ?? 'pending',
      riderId: map['rider_id'] as String?,
      rider: riderMap != null ? Rider.fromMap(riderMap) : null,
      createdAt: map['created_at'] != null ? DateTime.tryParse(map['created_at'] as String) : null,
    );
  }
}

class DispatchService {
  static final _client = Supabase.instance.client;

  /// Creates a pending dispatch. Coordinates are persisted (unlike the old
  /// code, which silently dropped dropoff coordinates and mis-used
  /// rider_lat/rider_lng for the pickup point) so live tracking can route
  /// to the real destination.
  static Future<String> createDispatch({
    required String pickup,
    required String dropoff,
    double? pickupLat,
    double? pickupLng,
    double? dropoffLat,
    double? dropoffLng,
    required String packageType,
    required String deliveryType,
    required double amount,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('Not authenticated');

    final row = await _client
        .from('dispatches')
        .insert({
          'user_id': user.id,
          'pickup': pickup,
          'dropoff': dropoff,
          'pickup_lat': pickupLat,
          'pickup_lng': pickupLng,
          'dropoff_lat': dropoffLat,
          'dropoff_lng': dropoffLng,
          'package_type': packageType,
          'delivery_type': deliveryType,
          'amount': amount,
          'status': 'pending',
        })
        .select()
        .single();

    return row['id'] as String;
  }

  /// Atomic accept -- throws if another rider already took it.
  static Future<Dispatch> acceptDispatch(String dispatchId) async {
    final row = await _client.rpc('accept_dispatch', params: {'p_dispatch_id': dispatchId});
    return Dispatch.fromMap(row as Map<String, dynamic>);
  }

  static Future<void> updateStatus(String dispatchId, String status) async {
    await _client.rpc('update_dispatch_status', params: {'p_dispatch_id': dispatchId, 'p_status': status});
  }

  static Future<void> cancelDispatch(String dispatchId) async {
    await updateStatus(dispatchId, 'cancelled');
  }

  static Future<void> setOnline(bool isOnline) async {
    await _client.rpc('set_rider_online', params: {'p_is_online': isOnline});
  }

  /// Submits a rider application -- distinct from setOnline, which is only
  /// for an ALREADY-approved rider toggling their status. Always lands in
  /// 'pending' (see apply_to_be_rider in rider_application_schema.sql) so
  /// it needs manual review before the rider dashboard becomes reachable.
  static Future<Rider> applyToBeRider({
    required String vehicleType,
    required String plateNumber,
    required String idType,
    required String idNumber,
  }) async {
    final row = await _client.rpc('apply_to_be_rider', params: {
      'p_vehicle_type': vehicleType,
      'p_plate_number': plateNumber,
      'p_id_type': idType,
      'p_id_number': idNumber,
    });
    return Rider.fromMap(row as Map<String, dynamic>);
  }

  static Future<void> updateMyLocation(double lat, double lng) async {
    await _client.rpc('update_rider_location', params: {'p_lat': lat, 'p_lng': lng});
  }

  /// The current user's own riders row, if any (null if they've never
  /// toggled online before).
  static Future<Rider?> getMyRiderRow() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    final row = await _client.from('riders').select().eq('user_id', user.id).maybeSingle();
    return row == null ? null : Rider.fromMap(row);
  }

  /// One-time fetch with the assigned rider's basic profile embedded.
  static Future<Dispatch?> getDispatchWithRider(String dispatchId) async {
    final row = await _client
        .from('dispatches')
        .select('*, riders(*, users!inner(display_name, phone_number))')
        .eq('id', dispatchId)
        .maybeSingle();
    return row == null ? null : Dispatch.fromMap(row);
  }

  /// Live list of unclaimed requests, oldest first, for riders to browse.
  static Stream<List<Dispatch>> pendingDispatchesStream() {
    return _client
        .from('dispatches')
        .stream(primaryKey: ['id'])
        .eq('status', 'pending')
        .order('created_at', ascending: true)
        .map((rows) => rows.map(Dispatch.fromMap).toList());
  }

  /// Live status/rider_id updates for one dispatch (no embedded rider --
  /// realtime streams can't join; fetch the rider separately once
  /// rider_id is known via [riderStream]).
  static Stream<Dispatch?> dispatchStream(String dispatchId) {
    return _client
        .from('dispatches')
        .stream(primaryKey: ['id'])
        .eq('id', dispatchId)
        .map((rows) => rows.isEmpty ? null : Dispatch.fromMap(rows.first));
  }

  /// Live position/status updates for one rider.
  static Stream<Rider?> riderStream(String riderId) {
    return _client
        .from('riders')
        .stream(primaryKey: ['id'])
        .eq('id', riderId)
        .map((rows) => rows.isEmpty ? null : Rider.fromMap(rows.first));
  }

  /// A rider's own accepted/in-progress deliveries (for a "my active
  /// delivery" banner, etc.).
  static Stream<List<Dispatch>> myActiveDeliveriesStream(String riderId) {
    return _client
        .from('dispatches')
        .stream(primaryKey: ['id'])
        .eq('rider_id', riderId)
        .order('created_at', ascending: false)
        .map((rows) => rows.map(Dispatch.fromMap).toList().where((d) => d.status == 'assigned' || d.status == 'in_transit').toList());
  }

  /// A rider's own completed deliveries -- what earnings_screen.dart sums
  /// into today/this-week/this-month totals and lists individually.
  /// Replaces what used to be entirely hardcoded numbers
  /// (₦8,450/₦45,600/₦120,000 and five fake "Delivery #100x" rows).
  static Stream<List<Dispatch>> myDeliveredDispatchesStream(String riderId) {
    return _client
        .from('dispatches')
        .stream(primaryKey: ['id'])
        .eq('rider_id', riderId)
        .order('created_at', ascending: false)
        .map((rows) => rows.map(Dispatch.fromMap).toList().where((d) => d.status == 'delivered').toList());
  }
}
