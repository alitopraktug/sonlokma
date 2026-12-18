import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../navigation/business_destination.dart';
import '../../presentation/widgets/business_section.dart';
import '../domain/package_form_validation.dart';
import 'package_form_controller.dart';
import 'package_preview_screen.dart';
import 'widgets/package_form_fields.dart';
import 'widgets/package_form_steps.dart';

class PackageFormScreen extends StatefulWidget {
  const PackageFormScreen({super.key});

  @override
  State<PackageFormScreen> createState() => _PackageFormScreenState();
}

class _PackageFormScreenState extends State<PackageFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _form = PackageFormController();

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  void _showStep(PackageFormStep step) {
    FocusScope.of(context).unfocus();
    _form.goTo(step);
  }

  bool _validateStep() {
    FocusScope.of(context).unfocus();
    final invalidFields = _formKey.currentState!.validateGranularly();
    if (invalidFields.isEmpty) return true;
    final firstInvalid = invalidFields.first;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (firstInvalid.mounted) {
        Scrollable.ensureVisible(firstInvalid.context);
      }
    });
    return false;
  }

  Future<void> _openPreview() async {
    if (!_validateStep()) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PackagePreviewScreen(
          title: _form.title.text.trim(),
          category: _form.category!,
          description: _form.description.text.trim(),
          contentHints: _form.hintLines,
          allergens: _form.sortedAllergens,
          photoUrl: _form.photoUrl.text.trim(),
          originalPrice: PackageFormValidation.parseKurus(_form.originalPrice.text)!,
          price: PackageFormValidation.parseKurus(_form.salePrice.text)!,
          quantity: PackageFormValidation.parseQuantity(_form.quantity.text)!,
          pickupDate: _form.pickupDate!,
          pickupStart: _form.pickupStart!,
          pickupEnd: _form.pickupEnd!,
          suspendable: _form.suspendable,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _formKey,
    child: ListenableBuilder(
      listenable: _form,
      builder: (context, _) => BusinessSection(
        key: ValueKey(_form.step),
        title: _form.step.title,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StepIndicator(
                current: _form.step.index,
                total: PackageFormStep.values.length,
              ),
              const SizedBox(height: AppSizes.space3),
              switch (_form.step) {
                PackageFormStep.content => PackageContentStep(
                  form: _form,
                  onNext: () {
                    if (_validateStep()) _showStep(PackageFormStep.allergens);
                  },
                  onBack: () => context.go(BusinessDestination.packages.path),
                ),
                PackageFormStep.allergens => PackageAllergensStep(
                  form: _form,
                  onNext: () => _showStep(PackageFormStep.pricing),
                  onBack: () => _showStep(PackageFormStep.content),
                ),
                PackageFormStep.pricing => PackagePricingStep(
                  form: _form,
                  onNext: _openPreview,
                  onBack: () => _showStep(PackageFormStep.allergens),
                ),
              },
            ],
          ),
        ],
      ),
    ),
  );
}
