import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/widgets/mhu_button.dart';
import '../../../../shared/widgets/mhu_text_field.dart';
import '../../../../shared/utils/error_display.dart';

/// Abuja <-> Kano parcel delivery: MHU picks up from the sender's home and
/// delivers to the recipient's home on the other end. Unlike local
/// same-city dispatch (book_dispatch_screen.dart), this is a request form,
/// not an instant-price + auto-matched-rider booking -- an interstate run
/// is arranged by MHU staff, who follow up by phone after this is
/// submitted (see supabase/interstate_delivery_schema.sql for why: no
/// nearby-rider match makes sense for a ~450km trip).
class InterstateDeliveryScreen extends StatefulWidget {
  final String fromCity; // 'Abuja' or 'Kano'

  const InterstateDeliveryScreen({super.key, required this.fromCity});

  @override
  State<InterstateDeliveryScreen> createState() => _InterstateDeliveryScreenState();
}

class _InterstateDeliveryScreenState extends State<InterstateDeliveryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _pickupAddressController = TextEditingController();
  final _pickupNameController = TextEditingController();
  final _pickupPhoneController = TextEditingController();
  final _dropoffAddressController = TextEditingController();
  final _dropoffNameController = TextEditingController();
  final _dropoffPhoneController = TextEditingController();
  final _descriptionController = TextEditingController();

  String _packageSize = 'Medium';
  bool _isLoading = false;
  bool _submitted = false;
  String? _error;

  String get _toCity => widget.fromCity == 'Abuja' ? 'Kano' : 'Abuja';

  @override
  void dispose() {
    _pickupAddressController.dispose();
    _pickupNameController.dispose();
    _pickupPhoneController.dispose();
    _dropoffAddressController.dispose();
    _dropoffNameController.dispose();
    _dropoffPhoneController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.from('interstate_delivery_requests').insert({
        'user_id': user.id,
        'from_city': widget.fromCity,
        'to_city': _toCity,
        'pickup_address': _pickupAddressController.text.trim(),
        'pickup_contact_name': _pickupNameController.text.trim(),
        'pickup_contact_phone': _pickupPhoneController.text.trim(),
        'dropoff_address': _dropoffAddressController.text.trim(),
        'dropoff_contact_name': _dropoffNameController.text.trim(),
        'dropoff_contact_phone': _dropoffPhoneController.text.trim(),
        'package_description': _descriptionController.text.trim(),
        'package_size': _packageSize,
      });
      if (mounted) setState(() => _submitted = true);
    } catch (e) {
      if (mounted) {
        setState(() => _error = describeError(e));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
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
          onPressed: () => context.pop(),
        ),
        title: Text('${widget.fromCity} to $_toCity', style: AppTextStyles.h3),
        bottom: PreferredSize(
          preferredSize: const Size(double.infinity, 1),
          child: Container(color: AppColors.border, height: 1),
        ),
      ),
      body: _submitted ? _buildSuccess() : _buildForm(),
    );
  }

  Widget _buildSuccess() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.pagePadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(color: AppColors.lightBlue, shape: BoxShape.circle),
              child: const Icon(Icons.check_rounded, color: AppColors.primaryBlue, size: 36),
            ),
            const SizedBox(height: AppSizes.lg),
            Text('Request received', style: AppTextStyles.h2, textAlign: TextAlign.center),
            const SizedBox(height: AppSizes.sm),
            Text(
              'Our team will call ${_pickupPhoneController.text.trim()} shortly to confirm pickup time and cost.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText),
            ),
            const SizedBox(height: AppSizes.xl),
            MhuButton(label: 'Done', onPressed: () => context.pop()),
          ],
        ),
      ),
    );
  }

  Widget _buildForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSizes.pagePadding),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSizes.md),
              decoration: BoxDecoration(
                color: AppColors.lightBlue,
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              ),
              child: Text(
                "We'll pick up your parcel from the pickup address below and deliver it to the drop-off address in $_toCity. Our team will call you to confirm the cost and pickup time.",
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.primaryBlue),
              ),
            ),
            const SizedBox(height: AppSizes.lg),

            Text('Pickup in ${widget.fromCity}', style: AppTextStyles.h3),
            const SizedBox(height: AppSizes.md),
            MhuTextField(
              label: 'Pickup address',
              hint: 'House/street address in ${widget.fromCity}',
              controller: _pickupAddressController,
              prefixIcon: Icons.location_on_outlined,
              maxLines: 2,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: AppSizes.md),
            MhuTextField(
              label: 'Sender name',
              hint: 'Who should we contact for pickup?',
              controller: _pickupNameController,
              prefixIcon: Icons.person_outline_rounded,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: AppSizes.md),
            MhuTextField(
              label: 'Sender phone',
              hint: '080XXXXXXXX',
              controller: _pickupPhoneController,
              isPhone: true,
              prefixIcon: Icons.phone_outlined,
              validator: (v) => (v == null || v.trim().length < 10) ? 'Enter a valid phone number' : null,
            ),

            const SizedBox(height: AppSizes.xl),
            Text('Drop-off in $_toCity', style: AppTextStyles.h3),
            const SizedBox(height: AppSizes.md),
            MhuTextField(
              label: 'Drop-off address',
              hint: 'House/street address in $_toCity',
              controller: _dropoffAddressController,
              prefixIcon: Icons.location_on_outlined,
              maxLines: 2,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: AppSizes.md),
            MhuTextField(
              label: 'Recipient name',
              hint: 'Who will receive the parcel?',
              controller: _dropoffNameController,
              prefixIcon: Icons.person_outline_rounded,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: AppSizes.md),
            MhuTextField(
              label: 'Recipient phone',
              hint: '080XXXXXXXX',
              controller: _dropoffPhoneController,
              isPhone: true,
              prefixIcon: Icons.phone_outlined,
              validator: (v) => (v == null || v.trim().length < 10) ? 'Enter a valid phone number' : null,
            ),

            const SizedBox(height: AppSizes.xl),
            Text('Package', style: AppTextStyles.h3),
            const SizedBox(height: AppSizes.md),
            Row(
              children: ['Small', 'Medium', 'Large'].map((size) {
                final isSelected = _packageSize == size;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _packageSize = size),
                    child: Container(
                      margin: const EdgeInsets.only(right: AppSizes.xs),
                      padding: const EdgeInsets.symmetric(vertical: AppSizes.sm),
                      decoration: BoxDecoration(
                        color: isSelected ? AppColors.primaryBlue : AppColors.white,
                        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                        border: Border.all(color: isSelected ? AppColors.primaryBlue : AppColors.border),
                      ),
                      child: Text(
                        size,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.labelMedium.copyWith(
                          color: isSelected ? AppColors.white : AppColors.darkText,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: AppSizes.md),
            MhuTextField(
              label: 'What are you sending?',
              hint: 'e.g. Documents, clothes, electronics',
              controller: _descriptionController,
              prefixIcon: Icons.inventory_2_outlined,
              maxLines: 2,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),

            const SizedBox(height: AppSizes.xl),
            if (_error != null) ...[
              Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
              const SizedBox(height: AppSizes.md),
            ],
            MhuButton(
              label: 'Submit Request',
              onPressed: _isLoading ? null : _submit,
              isLoading: _isLoading,
            ),
            const SizedBox(height: AppSizes.xl),
          ],
        ),
      ),
    );
  }
}
