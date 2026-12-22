import 'package:supabase_flutter/supabase_flutter.dart';

/// Mirrors the web app's `loadOrCreateProfile` safety net (see
/// src/context/AuthContext.tsx in the sibling React project): the real row
/// creation happens via a Postgres trigger on `auth.users` insert (which
/// sets defaults for wallet_balance/user_type/account_number), so this only
/// ever needs to top up the identity fields we know for certain -- id,
/// email, display_name, phone_number -- exactly like the web app does.
/// Deliberately does NOT touch wallet_balance/user_type/account_number/bvn
/// so it never clobbers whatever the trigger already set.
Future<void> ensureUserProfile({
  required String userId,
  required String email,
  required String displayName,
  required String phoneNumber,
}) async {
  try {
    await Supabase.instance.client.from('users').upsert(
      {
        'id': userId,
        'email': email,
        'display_name': displayName,
        'phone_number': phoneNumber,
      },
      onConflict: 'id',
    );
  } catch (_) {
    // Non-fatal: if this fails, the trigger-created row (or a later retry)
    // still covers the essentials. Never block navigation on this.
  }
}
