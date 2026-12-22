import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Turns any caught error into a short, plain-English message that's safe
/// to show a user -- never the raw
/// "PostgrestException(message: infinite recursion detected in policy for
/// relation "dispatches", code: 42P17, details: Internal Server Error,
/// hint: null)" style dump Dart's default toString() produces, which is
/// what most catch blocks in this app used to show directly. The original
/// error is always still printed to the console via debugPrint, so it's
/// still fully diagnosable -- the user just never has to read it.
///
/// Used in place of the old `e.toString().replaceAll('Exception: ', '')`
/// pattern that was copy-pasted across nearly every screen's catch blocks.
String describeError(Object error, {String fallback = 'Something went wrong. Please try again.'}) {
  debugPrint('describeError: $error');

  // Thrown by Supabase Edge Function calls (functions.invoke) on any
  // non-2xx response -- the real message is nested in `details`, not in
  // toString().
  if (error is FunctionException) {
    final details = error.details;
    if (details is Map) {
      final reason = details['error'] ?? details['reason'] ?? details['message'];
      if (reason != null) return _clean(reason.toString(), fallback);
    }
    return _clean(error.reasonPhrase, fallback);
  }

  // Thrown by direct table queries/RPCs (supabase.from(...), .rpc(...)).
  if (error is PostgrestException) {
    return _describePostgrest(error, fallback);
  }

  // Thrown by auth calls (signIn, signUp, updateUser, etc.) -- gotrue's own
  // .message is documented as already being human-readable, so this mostly
  // just passes it through.
  if (error is AuthException) {
    return _clean(error.message, fallback);
  }

  // Thrown by Storage calls (avatar upload, etc.).
  if (error is StorageException) {
    return _clean(error.message, fallback);
  }

  // Anything thrown as `Exception('...')` or `Exception(someString)`
  // elsewhere in this app's own code -- strip Dart's automatic "Exception: "
  // prefix so it reads like a sentence.
  final message = error.toString().replaceFirst('Exception: ', '');
  return _clean(message, fallback);
}

/// Postgres/PostgREST error codes mapped to something a user can actually
/// act on, instead of a raw SQLSTATE + constraint-name dump.
String _describePostgrest(PostgrestException error, String fallback) {
  switch (error.code) {
    case '42P17':
      // Infinite recursion in an RLS policy -- a real backend bug (see
      // dispatch_schema.sql's Section 5 comments for the specific one this
      // app hit), never something the user did wrong.
      return "We're having trouble loading this right now. Please try again shortly.";
    case 'PGRST116':
      return "We couldn't find that.";
    case '23505':
      return 'That already exists.';
    case '23503':
      return "That's linked to something else and can't be changed right now.";
    case '23502':
      return 'Please fill in all required fields.';
    case '42501':
      return "You don't have permission to do that.";
    case 'PGRST301':
    case 'PGRST302':
      return 'Your session has expired. Please log in again.';
  }
  return _clean(error.message, fallback);
}

/// Falls back to a generic message for anything that still looks like raw
/// implementation detail (SQLSTATE jargon, exception class names, etc.)
/// rather than a message actually written for a user to read.
String _clean(String? message, String fallback) {
  if (message == null || message.trim().isEmpty) return fallback;
  final lower = message.toLowerCase();
  const jargonMarkers = [
    'postgrestexception',
    'functionexception',
    'authexception',
    'storageexception',
    'infinite recursion',
    'violates row-level security',
    'permission denied for',
    'relation "',
    'syntax error at or near',
    'null value in column',
    'duplicate key value violates',
    'jwt expired',
    'jwt malformed',
    'invalid input syntax',
    'socketexception',
    'clientexception',
  ];
  if (jargonMarkers.any(lower.contains)) return fallback;
  return message;
}
