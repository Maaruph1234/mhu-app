import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/services/dispatch_service.dart';
import '../../../../shared/widgets/mhu_button.dart';
import '../../../../shared/widgets/mhu_text_field.dart';
import '../../../../shared/utils/error_display.dart';

/// The application form itself -- vehicle + ID details, submitted via
/// DispatchService.applyToBeRider (apply_to_be_rider RPC), which always
/// lands the applicant in 'pending' for manual review. Pops with `true` on
/// successful submission so RiderEntryScreen knows to refresh.
class RiderApplicationScreen extends StatefulWidget {
  const RiderApplicationScreen({super.key});

  @override
  State<RiderApplicationScreen> createState() => _RiderApplicationScreenState();
}

class _RiderApplicationScreenState extends State<RiderApplicationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _plateController = TextEditingController();
  final _idNumberController = TextEditingController();
  String _vehicleType = 'Motorcycle';
  String _idType = "National ID (NIN)";
  bool _submitting = false;
  String? _error;

  final _vehicleTypes = const ['Motorcycle', 'Car', 'Van', 'Bicycle'];
  final _idTypes = const ["National ID (NIN)", "Driver's License", "Voter's Card", 'International Passport'];

  @override
  void dispose() {
    _plateController.dispose();
    _idNumberController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await DispatchService.applyToBeRider(
        vehicleType: _vehicleType,
        plateNumber: _plateController.text.trim(),
        idType: _idType,
        idNumber: _idNumberController.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      setState(() {
        _error = describeError(e);
        _submitting = false;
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
        title: Text('Rider Application', style: AppTextStyles.h3),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSizes.pagePadding),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tell us about your vehicle and ID. We\'ll review this and let you know once you\'re approved.',
                style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText),
              ),
              const SizedBox(height: AppSizes.xl),
              Text('Vehicle Type', style: AppTextStyles.labelMedium),
              const SizedBox(height: AppSizes.xs),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSizes.md),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _vehicleType,
                    isExpanded: true,
                    items: _vehicleTypes
                        .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                        .toList(),
                    onChanged: (v) => setState(() => _vehicleType = v ?? _vehicleType),
                  ),
                ),
              ),
              const SizedBox(height: AppSizes.md),
              MhuTextField(
                label: 'Plate Number',
                hint: 'e.g. ABC-123XY',
                controller: _plateController,
                prefixIcon: Icons.pin_outlined,
                textInputAction: TextInputAction.next,
                validator: (value) =>
                    (value == null || value.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: AppSizes.md),
              Text('ID Type', style: AppTextStyles.labelMedium),
              const SizedBox(height: AppSizes.xs),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSizes.md),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.border),
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _idType,
                    isExpanded: true,
                    items: _idTypes
                        .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                        .toList(),
                    onChanged: (v) => setState(() => _idType = v ?? _idType),
                  ),
                ),
              ),
              const SizedBox(height: AppSizes.md),
              MhuTextField(
                label: 'ID Number',
                hint: 'ID number as shown on the document',
                controller: _idNumberController,
                prefixIcon: Icons.badge_outlined,
                textInputAction: TextInputAction.done,
                validator: (value) =>
                    (value == null || value.trim().isEmpty) ? 'Required' : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSizes.md),
                Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
              ],
              const SizedBox(height: AppSizes.xl),
              MhuButton(
                label: 'Submit Application',
                onPressed: _submitting ? null : _submit,
                isLoading: _submitting,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
