import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/services/supabase_providers.dart';
import '../../../../shared/widgets/mhu_button.dart';
import '../../../../shared/widgets/mhu_text_field.dart';
import '../../../../shared/utils/error_display.dart';

/// What "Edit Profile" on the profile screen now actually opens (it used
/// to be a no-op -- onTap: () {}). Saves straight to the real `users` row
/// via SupabaseService.updateUser, then invalidates userDataProvider so
/// every screen reading it (home greeting, profile header, receive-money
/// screen, etc.) picks up the change immediately.
///
/// Email is shown read-only: it's the Supabase Auth sign-in identifier,
/// and changing it requires Supabase's own "confirm new email" flow (a
/// verification email to both the old and new address) rather than a
/// plain table update -- out of scope here, so this only edits the two
/// plain profile fields (name, phone) that are safe to update directly.
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  String _email = '';
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = ref.read(supabaseServiceProvider);
    final user = await service.getUser();
    if (mounted) {
      setState(() {
        _nameController.text = (user?['display_name'] as String?) ?? '';
        // 'pending-<uuid>' is an internal placeholder (see profile_screen.
        // dart) -- never pre-fill it into the field, or a user who doesn't
        // change it could accidentally save that literal string as their
        // phone number.
        final phone = (user?['phone_number'] as String?) ?? '';
        _phoneController.text = phone.startsWith('pending-') ? '' : phone;
        _email = (user?['email'] as String?) ?? '';
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final service = ref.read(supabaseServiceProvider);
      await service.updateUser({
        'display_name': _nameController.text.trim(),
        'phone_number': _phoneController.text.trim(),
      });
      ref.invalidate(userDataProvider);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      setState(() {
        _error = describeError(e);
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text('Edit Profile', style: AppTextStyles.h3),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primaryBlue))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(AppSizes.pagePadding),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MhuTextField(
                      label: 'Full Name',
                      hint: 'Your full name',
                      controller: _nameController,
                      prefixIcon: Icons.person_outline_rounded,
                      textInputAction: TextInputAction.next,
                      validator: (value) =>
                          (value == null || value.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: AppSizes.md),
                    MhuTextField(
                      label: 'Phone Number',
                      hint: '080XXXXXXXX',
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      prefixIcon: Icons.phone_outlined,
                      textInputAction: TextInputAction.done,
                      validator: (value) =>
                          (value == null || value.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: AppSizes.md),
                    Text('Email', style: AppTextStyles.labelMedium),
                    const SizedBox(height: AppSizes.xs),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: AppSizes.md),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.email_outlined, color: AppColors.greyText, size: 18),
                          const SizedBox(width: AppSizes.sm),
                          Expanded(
                            child: Text(
                              _email.isEmpty ? '—' : _email,
                              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Email can\'t be changed here — contact support if it\'s wrong.',
                      style: AppTextStyles.caption,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: AppSizes.md),
                      Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
                    ],
                    const SizedBox(height: AppSizes.xl),
                    MhuButton(
                      label: 'Save Changes',
                      onPressed: _saving ? null : _save,
                      isLoading: _saving,
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
