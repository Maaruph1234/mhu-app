import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class SupabaseService {
  static SupabaseClient get client => Supabase.instance.client;

  static Future<void> initialize() async {
    await Supabase.initialize(
      url: dotenv.env['SUPABASE_URL'] ?? '',
      anonKey: dotenv.env['SUPABASE_ANON_KEY'] ?? '',
    );
  }

  User? get currentUser => client.auth.currentUser;

  Stream<AuthState> get authStateChanges => client.auth.onAuthStateChange;

  Future<void> signOut() async {
    await client.auth.signOut();
  }

  // ── Users ─────────────────────────────────────────────────────
  Future<Map<String, dynamic>?> getUser() async {
    final user = currentUser;
    if (user == null) return null;

    final response = await client
        .from('users')
        .select()
        .eq('id', user.id)
        .maybeSingle();

    return response;
  }

  Future<void> saveUser(Map<String, dynamic> data) async {
    final user = currentUser;
    if (user == null) return;

    await client.from('users').upsert({
      'id': user.id,
      ...data,
    });
  }

  Future<void> updateUser(Map<String, dynamic> fields) async {
    final user = currentUser;
    if (user == null) return;

    await client
        .from('users')
        .update(fields)
        .eq('id', user.id);
  }

  // ── Wallet ────────────────────────────────────────────────────
  // Builds a stream that never "errors out" the screen:
  //  1. emits the last value cached on the phone instantly,
  //  2. fetches a fresh value over plain REST,
  //  3. follows realtime updates, re-subscribing 5s after any drop,
  //  4. re-fetches over REST every 20s as a safety net in case realtime is
  //     silent (this is why the history list used to need a manual refresh
  //     and sometimes showed "Could not load transactions").
  Stream<T> _resilient<T>({
    required String cacheKey,
    required Future<T?> Function() fetch,
    required Stream<T> Function() realtime,
    required String Function(T) encode,
    required T Function(String) decode,
  }) {
    late StreamController<T> c;
    StreamSubscription<T>? rt;
    Timer? poll;
    var closed = false;
    SharedPreferences? prefs;

    void emit(T v) {
      if (closed) return;
      c.add(v);
      prefs?.setString(cacheKey, encode(v));
    }

    Future<void> refresh() async {
      try {
        final v = await fetch();
        if (v != null) emit(v);
      } catch (_) {}
    }

    void subscribe() {
      if (closed) return;
      rt?.cancel();
      rt = realtime().listen(
        emit,
        onError: (_) => Future.delayed(const Duration(seconds: 5), subscribe),
        cancelOnError: true,
      );
    }

    c = StreamController<T>(
      onListen: () async {
        prefs = await SharedPreferences.getInstance();
        final cached = prefs!.getString(cacheKey);
        if (cached != null) {
          try {
            c.add(decode(cached));
          } catch (_) {}
        }
        await refresh();
        subscribe();
        poll = Timer.periodic(const Duration(seconds: 20), (_) => refresh());
      },
      onCancel: () {
        closed = true;
        rt?.cancel();
        poll?.cancel();
      },
    );
    return c.stream;
  }

  Stream<double> walletBalanceStream() {
    final user = currentUser;
    if (user == null) return Stream.value(0.0);
    return _resilient<double>(
      cacheKey: 'cached_balance_${user.id}',
      fetch: () async {
        final row = await client.from('users').select('wallet_balance').eq('id', user.id).maybeSingle();
        return (row?['wallet_balance'] as num?)?.toDouble();
      },
      realtime: () => client
          .from('users')
          .stream(primaryKey: ['id'])
          .eq('id', user.id)
          .where((rows) => rows.isNotEmpty)
          .map((rows) => (rows.first['wallet_balance'] as num?)?.toDouble() ?? 0.0),
      encode: (v) => v.toString(),
      decode: double.parse,
    );
  }

  Future<bool> deductFromWallet(double amount) async {
    final user = await getUser();
    if (user == null) return false;

    final currentBalance =
        (user['wallet_balance'] as num?)?.toDouble() ?? 0.0;
    if (currentBalance < amount) return false;

    await client
        .from('users')
        .update({'wallet_balance': currentBalance - amount})
        .eq('id', currentUser!.id);

    return true;
  }

  Future<void> addToWallet(double amount) async {
    final user = await getUser();
    if (user == null) return;

    final currentBalance =
        (user['wallet_balance'] as num?)?.toDouble() ?? 0.0;

    await client
        .from('users')
        .update({'wallet_balance': currentBalance + amount})
        .eq('id', currentUser!.id);
  }

  // ── Transactions ──────────────────────────────────────────────
  Future<void> saveTransaction(Map<String, dynamic> data) async {
    final user = currentUser;
    if (user == null) return;

    await client.from('transactions').insert({
      'user_id': user.id,
      ...data,
    });
  }

  Stream<List<Map<String, dynamic>>> transactionsStream() {
    final user = currentUser;
    if (user == null) return Stream.value([]);
    return _resilient<List<Map<String, dynamic>>>(
      cacheKey: 'cached_txns_${user.id}',
      fetch: () async {
        final rows = await client
            .from('transactions')
            .select()
            .eq('user_id', user.id)
            .order('created_at', ascending: false)
            .limit(20);
        return (rows as List).cast<Map<String, dynamic>>();
      },
      realtime: () => client
          .from('transactions')
          .stream(primaryKey: ['id'])
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(20)
          .map((rows) => rows.cast<Map<String, dynamic>>()),
      encode: (v) => jsonEncode(v),
      decode: (s) => (jsonDecode(s) as List).cast<Map<String, dynamic>>(),
    );
  }

  // ── Dispatch (superseded) ────────────────────────────────────
  // Not called anywhere anymore -- the real dispatch pipeline (create ->
  // live pending list -> atomic accept -> status updates -> realtime
  // tracking) is in shared/services/dispatch_service.dart. Left here only
  // because this tool can't delete methods any more cleanly than it can
  // delete files; safe to remove by hand.
  Future<String> saveDispatch(Map<String, dynamic> data) async {
    final user = currentUser;
    if (user == null) return '';

    final response = await client
        .from('dispatches')
        .insert({'user_id': user.id, ...data})
        .select()
        .single();

    return response['id'] as String;
  }

  /// Assign an available rider to a dispatch order
  Future<Map<String, dynamic>?> assignRiderToDispatch(
    String dispatchId,
  ) async {
    final riders = await client
        .from('riders')
        .select('*, users!inner(display_name, phone_number)')
        .eq('is_online', true)
        .limit(1);

    if (riders.isEmpty) return null;

    final rider = riders.first;

    await client.from('dispatches').update({
      'rider_id': rider['id'],
      'status': 'assigned',
    }).eq('id', dispatchId);

    return rider;
  }

  /// Get dispatch with rider info
  Future<Map<String, dynamic>?> getDispatchWithRider(
    String dispatchId,
  ) async {
    final response = await client
        .from('dispatches')
        .select('*, riders(*, users!inner(display_name, phone_number))')
        .eq('id', dispatchId)
        .maybeSingle();

    return response;
  }

  // ── Chat ──────────────────────────────────────────────────────
  Future<void> sendChatMessage({
    required String dispatchId,
    required String message,
    required String senderType,
  }) async {
    final user = currentUser;
    if (user == null) return;

    await client.from('chat_messages').insert({
      'dispatch_id': dispatchId,
      'sender_id': user.id,
      'sender_type': senderType,
      'message': message,
    });
  }

  Stream<List<Map<String, dynamic>>> chatMessagesStream(
    String dispatchId,
  ) {
    return client
        .from('chat_messages')
        .stream(primaryKey: ['id'])
        .eq('dispatch_id', dispatchId)
        .order('created_at', ascending: true)
        .map((rows) => rows.cast<Map<String, dynamic>>());
  }
}
