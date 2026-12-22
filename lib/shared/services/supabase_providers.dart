import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'supabase_service.dart';

// Keep old name for backward compatibility
final firestoreServiceProvider = Provider<SupabaseService>((ref) {
  return SupabaseService();
});

// Also export as supabaseServiceProvider
final supabaseServiceProvider = firestoreServiceProvider;

final walletBalanceProvider = StreamProvider<double>((ref) {
  final service = ref.watch(firestoreServiceProvider);
  return service.walletBalanceStream();
});

final userDataProvider =
    StreamProvider<Map<String, dynamic>?>((ref) async* {
  final service = ref.watch(firestoreServiceProvider);
  yield await service.getUser();
});

final transactionsProvider =
    StreamProvider<List<Map<String, dynamic>>>((ref) {
  final service = ref.watch(firestoreServiceProvider);
  return service.transactionsStream();
});

String formatCurrency(double amount, {bool decimals = true}) {
  final formatter = NumberFormat(decimals ? '#,##0.00' : '#,##0', 'en_NG');
  return '₦${formatter.format(amount)}';
}
