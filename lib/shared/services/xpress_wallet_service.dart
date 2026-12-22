import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/error_display.dart';

/// Client-side wrapper around Xpress Wallet (Providus Bank) -- mirrors
/// src/lib/xpressWallet.ts in the sibling React web app exactly, since both
/// apps share the same Supabase project and the same xpresswallet-* Edge
/// Functions. Xpress Wallet replaces Payvessel as the shared wallet-funding
/// and bank-payout provider for both apps (Sept 2026) -- see
/// xpresswallet-create-wallet, xpresswallet-transfer, and
/// xpresswallet-webhook in supabase/functions/ (in the web app's repo; both
/// apps' Supabase project is the same one).
///
/// Unlike Payvessel before it, the account this creates is a REAL Providus
/// Bank account with its own live balance on Xpress Wallet's side, not a
/// pass-through virtual account -- but this app still treats the `users`
/// table's `wallet_balance` column as the single source of truth for
/// spending everywhere else, same as before. Xpress Wallet is the funding
/// rail (deposits, via the dedicated account below) and the withdrawal
/// rail (Send to Bank), kept in sync with that column by the edge
/// functions, not read directly.
class XpressWalletAccount {
  final String accountNumber;
  final String accountName;
  final String bankName;

  XpressWalletAccount({
    required this.accountNumber,
    required this.accountName,
    required this.bankName,
  });

  factory XpressWalletAccount.fromMap(Map<String, dynamic> map) {
    return XpressWalletAccount(
      accountNumber: map['account_number'] as String? ?? '',
      accountName: map['account_name'] as String? ?? '',
      bankName: map['bank_name'] as String? ?? '',
    );
  }
}

class XpressWalletService {
  static final _client = Supabase.instance.client;

  static Future<XpressWalletAccount?> getMyAccount() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    final data = await _client
        .from('xpresswallet_accounts')
        .select()
        .eq('user_id', user.id)
        .maybeSingle();
    if (data == null) return null;
    return XpressWalletAccount.fromMap(data);
  }

  /// Upgrades the signed-in user's Xpress Wallet customer to Tier 2 using the
  /// NIN verified at signup (xpresswallet-upgrade-tier). Returns the
  /// confirmed message; throws with the server's reason if it didn't upgrade.
  static Future<String> upgradeTier({String? nin, File? passport}) async {
    try {
      String? passportPath;
      if (passport != null) {
        final uid = _client.auth.currentUser?.id;
        if (uid == null) throw Exception('Not authenticated');
        final name = passport.path.split('/').last.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
        passportPath = '$uid/${DateTime.now().millisecondsSinceEpoch}-passport-$name';
        await _client.storage
            .from('tier3-documents')
            .uploadBinary(passportPath, await passport.readAsBytes());
      }
      final res = await _client.functions.invoke(
        'xpresswallet-upgrade-tier',
        body: {'nin': nin, 'passportPath': passportPath},
      );
      final data = res.data as Map<String, dynamic>?;
      if (data == null || data['error'] != null) {
        throw Exception(data?['error'] as String? ?? 'Could not upgrade your tier');
      }
      return data['message'] as String? ?? 'Upgraded.';
    } on FunctionException catch (e) {
      throw Exception(describeError(e));
    }
  }

  /// MHU-to-MHU transfer: moves the real money between the two users'
  /// Xpress Wallet sub-wallets (xpresswallet-peer-transfer), then mirrors it
  /// on the app balances. Returns the transfer reference.
  static Future<String> peerTransfer({
    required String identifier,
    required double amount,
    String? note,
  }) async {
    try {
      final res = await _client.functions.invoke(
        'xpresswallet-peer-transfer',
        body: {'identifier': identifier, 'amount': amount, 'note': note},
      );
      final data = res.data as Map<String, dynamic>?;
      if (data == null || data['error'] != null) {
        throw Exception(data?['error'] as String? ?? 'Transfer failed');
      }
      return data['reference'] as String? ?? '';
    } on FunctionException catch (e) {
      throw Exception(describeError(e));
    }
  }

  /// Xpress Wallet requires BVN, date of birth, and address to create a
  /// wallet (no NIN, unlike Payvessel before it) -- see
  /// xpresswallet-create-wallet's header comment for the real API shape
  /// this is built against.
  static Future<XpressWalletAccount> createAccount({
    required String bvn,
    required String dateOfBirth, // YYYY-MM-DD
    required String address,
  }) async {
    try {
      final res = await _client.functions.invoke(
        'xpresswallet-create-wallet',
        body: {'bvn': bvn, 'dateOfBirth': dateOfBirth, 'address': address},
      );
      final data = res.data as Map<String, dynamic>?;
      if (data == null || data['error'] != null) {
        throw Exception(data?['error'] as String? ?? 'Could not create funding account');
      }
      return XpressWalletAccount.fromMap(data);
    } on FunctionException catch (e) {
      // invoke() throws this directly on any non-2xx response instead of
      // returning it as data -- extract the real message the edge function
      // sent instead of leaking e.toString()'s raw "FunctionException(...)"
      // dump to the UI.
      throw Exception(describeError(e));
    }
  }
}
