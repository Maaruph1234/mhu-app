import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/services/tier3_service.dart';
import '../../../../shared/services/xpress_wallet_service.dart';
import '../../../../shared/utils/error_display.dart';
import '../../../../shared/widgets/mhu_button.dart';

/// Mirrors the website's src/components/dashboard/TierCard.tsx exactly --
/// see supabase/schema.sql's "KYC tier system" block for the full design.
/// Shows the account's current KYC tier, its limits, and (for Tier 2 users)
/// a Tier 3 document-submission form. Tier 3 is manual-review-only -- no
/// automated document-verification provider anymore -- so this just records
/// the submission; an admin approves/rejects it by hand later.
class TierCard extends StatefulWidget {
  final int kycTier;
  // Called after a successful Tier 2 upgrade so the parent can reload the
  // profile (and with it kyc_tier).
  final VoidCallback? onUpgraded;

  const TierCard({super.key, required this.kycTier, this.onUpgraded});

  @override
  State<TierCard> createState() => _TierCardState();
}

// Mirrors kyc_tier_limits() in supabase/schema.sql exactly -- display only,
// the real enforcement happens server-side.
// Real limits from the signed Providus/Xpress Wallet SLA (Schedule 1);
// maxBalance -1 = no cap (Tier 3).
const Map<int, ({int maxBalance, int dailyLimit})> _tierLimits = {
  1: (maxBalance: 300000, dailyLimit: 50000),
  2: (maxBalance: 500000, dailyLimit: 200000),
  3: (maxBalance: -1, dailyLimit: 5000000),
};

String _formatNaira(int n) {
  if (n < 0) return 'No limit';
  final s = n.toString();
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return '₦$buf';
}

class _TierCardState extends State<TierCard> {
  List<Tier3Verification> _submissions = [];
  bool _loadingSubmissions = false;
  String _documentType = 'utility_bill';
  File? _file;
  bool _submitting = false;
  String? _error;
  bool _upgrading = false;
  String? _upgradeMessage;

  final _ninController = TextEditingController();
  File? _passport;

  @override
  void dispose() {
    _ninController.dispose();
    super.dispose();
  }

  Future<void> _pickPassport() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 1600);
    if (picked != null) setState(() => _passport = File(picked.path));
  }

  Future<void> _upgrade() async {
    final nin = _ninController.text.trim();
    if (!RegExp(r'^\d{11}$').hasMatch(nin)) {
      setState(() => _upgradeMessage = 'Enter your 11-digit NIN.');
      return;
    }
    if (_passport == null) {
      setState(() => _upgradeMessage = 'Upload a passport photograph.');
      return;
    }
    setState(() {
      _upgrading = true;
      _upgradeMessage = null;
    });
    try {
      final msg = await XpressWalletService.upgradeTier(nin: nin, passport: _passport);
      if (mounted) setState(() => _upgradeMessage = msg);
      widget.onUpgraded?.call();
    } catch (e) {
      if (mounted) setState(() => _upgradeMessage = describeError(e));
    } finally {
      if (mounted) setState(() => _upgrading = false);
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.kycTier == 2) _loadSubmissions();
  }

  Future<void> _loadSubmissions() async {
    setState(() => _loadingSubmissions = true);
    try {
      final subs = await Tier3Service.getMySubmissions();
      if (mounted) setState(() => _submissions = subs);
    } catch (_) {
      // Best-effort -- the form still works even if the history fails to load.
    } finally {
      if (mounted) setState(() => _loadingSubmissions = false);
    }
  }

  Future<void> _pickFile() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 1600);
    if (picked != null) setState(() => _file = File(picked.path));
  }

  Future<void> _submit() async {
    if (_file == null) {
      setState(() => _error = 'Choose a document to upload');
      return;
    }
    setState(() {
      _error = null;
      _submitting = true;
    });
    try {
      final result = await Tier3Service.submitVerification(documentType: _documentType, file: _file!);
      if (mounted) {
        setState(() {
          _submissions = [result, ..._submissions];
          _file = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final limits = _tierLimits[widget.kycTier] ?? _tierLimits[1]!;
    final latest = _submissions.isNotEmpty ? _submissions.first : null;
    final hasPending = latest?.status == 'pending';

    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusLg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Verification tier', style: AppTextStyles.h3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.lightBlue,
                  borderRadius: BorderRadius.circular(AppSizes.radiusRound),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.shield_outlined, size: 14, color: AppColors.primaryBlue),
                    const SizedBox(width: 4),
                    Text(
                      'Tier ${widget.kycTier}',
                      style: AppTextStyles.labelMedium.copyWith(color: AppColors.primaryBlue, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSizes.md),
          Container(
            padding: const EdgeInsets.all(AppSizes.md),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Balance limit', style: AppTextStyles.caption),
                      const SizedBox(height: 2),
                      Text(_formatNaira(limits.maxBalance), style: AppTextStyles.labelMedium),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Daily transfer limit', style: AppTextStyles.caption),
                      const SizedBox(height: 2),
                      Text(_formatNaira(limits.dailyLimit), style: AppTextStyles.labelMedium),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (widget.kycTier == 1) ...[
            const SizedBox(height: AppSizes.md),
            Text(
              'Set up a funding account with your BVN, then upgrade to Tier 2 with your NIN and a passport photograph for higher limits and so other banks accept transfers to your account.',
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText),
            ),
            const SizedBox(height: AppSizes.sm),
            TextField(
              controller: _ninController,
              keyboardType: TextInputType.number,
              maxLength: 11,
              decoration: InputDecoration(
                labelText: 'NIN (11 digits)',
                counterText: '',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
              ),
            ),
            const SizedBox(height: AppSizes.sm),
            GestureDetector(
              onTap: _pickPassport,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSizes.md),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.upload_outlined, size: 18, color: AppColors.primaryBlue),
                    const SizedBox(width: AppSizes.sm),
                    Expanded(
                      child: Text(
                        _passport == null ? 'Choose passport photograph' : _passport!.path.split('/').last,
                        style: AppTextStyles.bodyMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSizes.sm),
            MhuButton(
              label: 'Upgrade to Tier 2',
              onPressed: _upgrading ? null : _upgrade,
              isLoading: _upgrading,
            ),
            if (_upgradeMessage != null) ...[
              const SizedBox(height: AppSizes.xs),
              Text(_upgradeMessage!, style: AppTextStyles.bodySmall),
            ],
          ],
          if (widget.kycTier == 2) ...[
            const SizedBox(height: AppSizes.md),
            if (_loadingSubmissions)
              const Center(child: CircularProgressIndicator())
            else if (hasPending)
              Container(
                padding: const EdgeInsets.all(AppSizes.md),
                decoration: BoxDecoration(
                  color: AppColors.warningLight,
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                ),
                child: Text(
                  '${tier3DocumentLabels[latest!.documentType] ?? 'Document'} submission is under review. This is reviewed by hand, so it may take a little while.',
                  style: AppTextStyles.bodySmall,
                ),
              )
            else ...[
              if (latest?.status == 'rejected')
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSizes.sm),
                  child: Container(
                    padding: const EdgeInsets.all(AppSizes.md),
                    decoration: BoxDecoration(
                      color: AppColors.errorLight,
                      borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                    ),
                    child: Text(
                      'Your last submission wasn\'t approved${latest!.reviewerNotes != null ? ": ${latest.reviewerNotes}" : "."} You can submit again below.',
                      style: AppTextStyles.bodySmall,
                    ),
                  ),
                ),
              Text(
                'Want a higher limit? Submit a document for enhanced verification (Tier 3) -- reviewed by our team, not an automated check.',
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText),
              ),
              const SizedBox(height: AppSizes.sm),
              DropdownButtonFormField<String>(
                value: _documentType,
                decoration: InputDecoration(
                  labelText: 'Document type',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
                ),
                items: tier3DocumentLabels.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => setState(() => _documentType = v ?? _documentType),
              ),
              const SizedBox(height: AppSizes.sm),
              GestureDetector(
                onTap: _pickFile,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSizes.md),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.border, style: BorderStyle.solid),
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.upload_outlined, size: 18, color: AppColors.primaryBlue),
                      const SizedBox(width: AppSizes.sm),
                      Expanded(
                        child: Text(
                          _file == null ? 'Choose document photo' : _file!.path.split('/').last,
                          style: AppTextStyles.bodyMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSizes.xs),
                Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
              ],
              const SizedBox(height: AppSizes.md),
              MhuButton(
                label: 'Submit for review',
                onPressed: _submitting ? null : _submit,
                isLoading: _submitting,
                leadingIcon: Icons.upload_outlined,
              ),
            ],
          ],
          if (widget.kycTier == 3) ...[
            const SizedBox(height: AppSizes.md),
            Text(
              'You\'re fully verified -- highest limits unlocked.',
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText),
            ),
          ],
        ],
      ),
    );
  }
}
