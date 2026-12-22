import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/services/firestore_providers.dart';
import '../../../../shared/widgets/mhu_top_glow.dart';
import '../widgets/tier_card.dart';
import 'edit_profile_screen.dart';
import 'pin_settings_screen.dart';
import '../../../../shared/utils/error_display.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userData = ref.watch(userDataProvider);

    final displayName = userData.maybeWhen(
      data: (data) => data?['display_name'] as String? ?? 'MHU User',
      orElse: () => 'MHU User',
    );

    // phone_number can be a 'pending-<uuid>' placeholder -- written by the
    // database trigger that creates this profile row when there's no real
    // phone on file yet (e.g. it was already claimed by another account,
    // or missing entirely). That's an internal bookkeeping value, never
    // meant to be shown -- treat it the same as no phone number at all.
    final rawPhone = userData.maybeWhen(
      data: (data) => data?['phone_number'] as String? ?? '',
      orElse: () => '',
    );
    final hasRealPhone = rawPhone.isNotEmpty && !rawPhone.startsWith('pending-');
    final phoneNumber = hasRealPhone ? rawPhone : '';

    final avatarUrl = userData.maybeWhen(
      data: (data) => data?['avatar_url'] as String?,
      orElse: () => null,
    );

    // KYC tier (Sept 2026, see supabase/schema.sql's "KYC tier system"
    // block): defaults to 1 in the DB, so this is realistically always a
    // real number once userData has loaded.
    final kycTier = userData.maybeWhen(
      data: (data) => (data?['kyc_tier'] as num?)?.toInt() ?? 1,
      orElse: () => 1,
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        // See wallet_screen.dart's flexibleSpace comment -- same MHU-brand
        // glow behind the status bar/app bar.
        flexibleSpace: const ClipRect(child: MhuTopGlow(height: 140)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
        title: Text('My Account', style: AppTextStyles.h3),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: AppColors.border, height: 1),
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // ── Profile header ───────────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSizes.xl),
              color: AppColors.white,
              child: Column(
                children: [
                  _AvatarPicker(
                    avatarUrl: avatarUrl,
                    onUploaded: () => ref.invalidate(userDataProvider),
                  ),
                  const SizedBox(height: AppSizes.md),
                  Text(displayName, style: AppTextStyles.h2),
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: hasRealPhone
                        ? null
                        : () async {
                            final saved = await Navigator.of(context).push<bool>(
                              MaterialPageRoute(builder: (_) => const EditProfileScreen()),
                            );
                            if (saved == true) ref.invalidate(userDataProvider);
                          },
                    child: Text(
                      hasRealPhone ? phoneNumber : 'Add phone number',
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: hasRealPhone ? AppColors.greyText : AppColors.primaryBlue,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSizes.md),
                  // Tier 2+ means a real, BVN-verified Xpress Wallet account
                  // (see TierCard below) -- only show the "Verified" pill
                  // once that's actually true, so it doesn't contradict the
                  // tier card just underneath it.
                  if (kycTier >= 2)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSizes.md,
                        vertical: AppSizes.xs,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.successLight,
                        borderRadius:
                            BorderRadius.circular(AppSizes.radiusRound),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.verified_rounded,
                            color: AppColors.success,
                            size: 16,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Verified Account',
                            style: AppTextStyles.labelMedium.copyWith(
                              color: AppColors.success,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: AppSizes.sm),

            // ── Verification tier ─────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSizes.pagePadding,
              ),
              child: TierCard(
                kycTier: kycTier,
                onUpgraded: () => ref.invalidate(userDataProvider),
              ),
            ),

            const SizedBox(height: AppSizes.sm),

            // ── Account settings ─────────────────────────────────
            _SectionHeader(title: 'Account'),
            _ProfileMenuItem(
              icon: Icons.person_outline_rounded,
              label: 'Edit Profile',
              onTap: () async {
                final saved = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(builder: (_) => const EditProfileScreen()),
                );
                if (saved == true) ref.invalidate(userDataProvider);
              },
            ),
            _ProfileMenuItem(
              icon: Icons.lock_outline_rounded,
              label: 'Change PIN',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PinSettingsScreen()),
              ),
            ),
            _ProfileMenuItem(
              icon: Icons.fingerprint_rounded,
              label: 'Biometrics',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PinSettingsScreen(biometricsOnly: true)),
              ),
            ),
            _ProfileMenuItem(
              icon: Icons.notifications_outlined,
              label: 'Notifications',
              onTap: () => context.push(AppRoutes.notifications),
            ),

            const SizedBox(height: AppSizes.sm),

            // ── Support section ──────────────────────────────────
            _SectionHeader(title: 'Support'),
            _ProfileMenuItem(
              icon: Icons.help_outline_rounded,
              label: 'Help & Support',
              onTap: () => launchUrl(
                Uri.parse('mailto:support@mhuglobal.com?subject=MHU%20Global%20support'),
                mode: LaunchMode.externalApplication,
              ),
            ),
            _ProfileMenuItem(
              icon: Icons.privacy_tip_outlined,
              label: 'Privacy Policy',
              onTap: () => launchUrl(Uri.parse('https://mhuglobal.com/privacy'), mode: LaunchMode.externalApplication),
            ),
            _ProfileMenuItem(
              icon: Icons.description_outlined,
              label: 'Terms of Service',
              onTap: () {},
            ),
            _ProfileMenuItem(
              icon: Icons.star_outline_rounded,
              label: 'Rate the App',
              onTap: () {},
            ),
            _ProfileMenuItem(
              icon: Icons.delete_outline_rounded,
              label: 'Delete account',
              onTap: () => _showDeleteAccountDialog(context),
            ),

            const SizedBox(height: AppSizes.sm),

            // ── Logout ───────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.all(AppSizes.pagePadding),
              child: GestureDetector(
                onTap: () => _showLogoutDialog(context),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSizes.md),
                  decoration: BoxDecoration(
                    color: AppColors.errorLight,
                    borderRadius:
                        BorderRadius.circular(AppSizes.radiusMd),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.logout_rounded,
                        color: AppColors.error,
                        size: 20,
                      ),
                      const SizedBox(width: AppSizes.sm),
                      Text(
                        'Log Out',
                        style: AppTextStyles.labelLarge.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: AppSizes.xxl),
          ],
        ),
      ),
    );
  }

  // Closes the account (delete-account edge function): needs the password,
  // an empty wallet and no pending transactions. Personal data is removed;
  // financial records are kept as required by law.
  void _showDeleteAccountDialog(BuildContext context) {
    final passwordController = TextEditingController();
    String? error;
    bool busy = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setLocal) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSizes.radiusLg)),
          title: Text('Delete account', style: AppTextStyles.h2),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This deactivates your account and you won\'t be able to sign in again. '
                'Your wallet must be empty. Your verification details and transaction records are kept securely, '
                'as required by law, and may be shared with authorities if legally required.',
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText),
              ),
              const SizedBox(height: AppSizes.md),
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Enter your password to confirm'),
              ),
              if (error != null) ...[
                const SizedBox(height: AppSizes.sm),
                Text(error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (passwordController.text.isEmpty) {
                        setLocal(() => error = 'Enter your password.');
                        return;
                      }
                      setLocal(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        final res = await Supabase.instance.client.functions.invoke(
                          'delete-account',
                          body: {'password': passwordController.text},
                        );
                        final data = res.data as Map<String, dynamic>? ?? {};
                        if (data['success'] != true) {
                          throw Exception(data['error'] ?? 'Could not delete your account.');
                        }
                        await Supabase.instance.client.auth.signOut();
                        if (dialogContext.mounted) Navigator.pop(dialogContext);
                        if (context.mounted) context.go(AppRoutes.login);
                      } on FunctionException catch (e) {
                        final d = e.details;
                        setLocal(() {
                          busy = false;
                          error = d is Map && d['error'] != null ? d['error'].toString() : describeError(e);
                        });
                      } catch (e) {
                        setLocal(() {
                          busy = false;
                          error = e.toString().replaceFirst('Exception: ', '');
                        });
                      }
                    },
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, elevation: 0),
              child: Text(busy ? 'Deleting…' : 'Delete', style: AppTextStyles.labelMedium.copyWith(color: AppColors.white)),
            ),
          ],
        ),
      ),
    );
  }

  void _showLogoutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSizes.radiusLg),
        ),
        title: Text('Log Out', style: AppTextStyles.h2),
        content: Text(
          'Are you sure you want to log out?',
          style: AppTextStyles.bodyMedium.copyWith(
            color: AppColors.greyText,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: AppTextStyles.labelMedium.copyWith(
                color: AppColors.greyText,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              context.go(AppRoutes.login);
            },
            style: ElevatedButton.styleFrom(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              ),
            ),
            child: Text(
              'Log Out',
              style: AppTextStyles.labelMedium.copyWith(
                color: AppColors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Profile photo, tap-to-change. Uploads to the 'avatars' Storage bucket at
/// '<user id>/avatar.jpg' (see supabase/profile_avatar_schema.sql for the
/// bucket + RLS policies) and saves the resulting public URL onto
/// users.avatar_url. Previously the camera badge was purely decorative --
/// nothing was wired to it at all.
class _AvatarPicker extends StatefulWidget {
  final String? avatarUrl;
  final VoidCallback onUploaded;

  const _AvatarPicker({required this.avatarUrl, required this.onUploaded});

  @override
  State<_AvatarPicker> createState() => _AvatarPickerState();
}

class _AvatarPickerState extends State<_AvatarPicker> {
  bool _uploading = false;

  Future<void> _pickAndUpload() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80, maxWidth: 800);
    if (picked == null) return;

    setState(() => _uploading = true);
    try {
      final bytes = await File(picked.path).readAsBytes();
      final path = '$userId/avatar.jpg';
      await Supabase.instance.client.storage.from('avatars').uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
          );
      // Cache-bust: the object path never changes on re-upload, so without
      // a query param the CDN/CachedNetworkImage would keep showing the old
      // photo after a change.
      final url = '${Supabase.instance.client.storage.from('avatars').getPublicUrl(path)}?v=${DateTime.now().millisecondsSinceEpoch}';
      await Supabase.instance.client.from('users').update({'avatar_url': url}).eq('id', userId);
      widget.onUploaded();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not upload photo: ${describeError(e)}'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _uploading ? null : _pickAndUpload,
      child: Stack(
        children: [
          Container(
            width: 90,
            height: 90,
            decoration: const BoxDecoration(
              gradient: AppColors.primaryGradient,
              shape: BoxShape.circle,
            ),
            clipBehavior: Clip.antiAlias,
            child: widget.avatarUrl != null
                ? CachedNetworkImage(
                    imageUrl: widget.avatarUrl!,
                    fit: BoxFit.cover,
                    width: 90,
                    height: 90,
                    errorWidget: (_, __, ___) => const Icon(Icons.person_rounded, color: AppColors.white, size: 48),
                  )
                : const Icon(Icons.person_rounded, color: AppColors.white, size: 48),
          ),
          if (_uploading)
            Container(
              width: 90,
              height: 90,
              decoration: const BoxDecoration(color: Colors.black38, shape: BoxShape.circle),
              child: const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation(Colors.white)),
                ),
              ),
            ),
          Positioned(
            bottom: 0,
            right: 0,
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: AppColors.primaryBlue,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.white, width: 2),
              ),
              child: const Icon(Icons.camera_alt_rounded, color: AppColors.white, size: 14),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSizes.pagePadding,
        AppSizes.md,
        AppSizes.pagePadding,
        AppSizes.sm,
      ),
      child: Text(
        title.toUpperCase(),
        style: AppTextStyles.bodySmall.copyWith(
          fontWeight: FontWeight.w600,
          color: AppColors.greyText,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _ProfileMenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback onTap;

  const _ProfileMenuItem({
    required this.icon,
    required this.label,
    this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        color: AppColors.white,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSizes.pagePadding,
          vertical: AppSizes.md,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.lightBlue,
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              ),
              child: Icon(
                icon,
                color: AppColors.primaryBlue,
                size: 20,
              ),
            ),
            const SizedBox(width: AppSizes.md),
            Expanded(
              child: Text(label, style: AppTextStyles.labelMedium),
            ),
            if (value != null)
              Text(
                value!,
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.greyText,
                ),
              ),
            const SizedBox(width: AppSizes.sm),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              size: 14,
              color: AppColors.greyText,
            ),
          ],
        ),
      ),
    );
  }
}
