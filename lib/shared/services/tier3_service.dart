import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Tier 3 (enhanced KYC) document submission -- see the website's
/// src/lib/tier3.ts and supabase/schema.sql's "KYC tier system" block for
/// the full design. There's no automated document-verification provider
/// anymore (that was Payvessel's job, removed Sept 2026), so this is
/// manual-review-only: upload a document, an admin approves or rejects it
/// by hand in the Supabase table editor, and a database trigger bumps
/// kyc_tier to 3 the moment a row is approved.
class Tier3Verification {
  final String id;
  final String userId;
  final String documentType;
  final String documentUrl;
  final String status;
  final String? reviewerNotes;
  final DateTime submittedAt;
  final DateTime? reviewedAt;

  Tier3Verification({
    required this.id,
    required this.userId,
    required this.documentType,
    required this.documentUrl,
    required this.status,
    required this.reviewerNotes,
    required this.submittedAt,
    required this.reviewedAt,
  });

  factory Tier3Verification.fromMap(Map<String, dynamic> map) {
    return Tier3Verification(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      documentType: map['document_type'] as String,
      documentUrl: map['document_url'] as String,
      status: map['status'] as String,
      reviewerNotes: map['reviewer_notes'] as String?,
      submittedAt: DateTime.parse(map['submitted_at'] as String),
      reviewedAt: map['reviewed_at'] != null ? DateTime.parse(map['reviewed_at'] as String) : null,
    );
  }
}

const Map<String, String> tier3DocumentLabels = {
  'utility_bill': 'Utility bill',
  'drivers_license': "Driver's license",
  'voters_card': "Voter's card",
  'passport': 'International passport',
  'nin_slip': 'NIN slip',
};

class Tier3Service {
  static Future<List<Tier3Verification>> getMySubmissions() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return [];
    final rows = await Supabase.instance.client
        .from('tier3_verifications')
        .select()
        .eq('user_id', userId)
        .eq('purpose', 'tier3')
        .order('submitted_at', ascending: false);
    return (rows as List).map((r) => Tier3Verification.fromMap(r as Map<String, dynamic>)).toList();
  }

  /// Uploads the file directly to the private `tier3-documents` Storage
  /// bucket (under the user's own id, so Storage's own RLS policy allows
  /// the write), then records the submission via the
  /// tier3-submit-verification edge function.
  static Future<Tier3Verification> submitVerification({
    required String documentType,
    required File file,
  }) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) throw Exception('Not authenticated');

    final safeName = file.path.split('/').last.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final documentPath = '$userId/${DateTime.now().millisecondsSinceEpoch}-$safeName';

    final bytes = await file.readAsBytes();
    await Supabase.instance.client.storage.from('tier3-documents').uploadBinary(
          documentPath,
          bytes,
          fileOptions: const FileOptions(upsert: false),
        );

    final res = await Supabase.instance.client.functions.invoke(
      'tier3-submit-verification',
      body: {'documentType': documentType, 'documentPath': documentPath},
    );
    final data = res.data as Map<String, dynamic>? ?? {};
    if (data['error'] != null) {
      throw Exception(data['error'] as String);
    }
    return Tier3Verification.fromMap(data);
  }
}
