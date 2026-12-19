import 'package:flutter/material.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/core/utils/validators.dart';
import 'package:glance_app/features/profile/data/datasources/remote/profile_remote_datasource.dart';
import 'package:glance_app/shared/widgets/app_snackbar.dart';
import 'package:glance_app/shared/widgets/app_text_field.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// UC 17: update full name and contact details.
class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key, this.api});

  /// Injected in tests; defaults to the real API (PATCH /me).
  final ProfileRemoteDataSource? api;

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  late final TextEditingController _designation;
  late final TextEditingController _institution;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = DemoStore.I;
    _name = TextEditingController(text: s.userName);
    _email = TextEditingController(text: s.userEmail);
    _phone = TextEditingController(text: s.phone);
    _designation = TextEditingController(text: s.designation);
    _institution = TextEditingController(text: s.institution);
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _designation.dispose();
    _institution.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final me = await (widget.api ?? ProfileRemoteDataSource()).updateProfile(
        fullName: _name.text.trim(),
        phone: _phone.text.trim(),
        designation: _designation.text.trim(),
        institution: _institution.text.trim(),
      );
      DemoStore.I.applyServerProfile(me);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnackbar.show(context, e.message);
      return;
    }
    if (!mounted) return;
    AppSnackbar.show(context, 'Profile updated');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile'), backgroundColor: Colors.transparent),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              AppTextField(
                label: 'Full name',
                hint: 'Your full name',
                icon: Icons.person_outline,
                controller: _name,
                validator: Validators.fullName,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),
              AppTextField(
                label: 'Email',
                hint: 'Email address',
                icon: Icons.mail_outline_rounded,
                controller: _email,
                enabled: false,
              ),
              const Padding(
                padding: EdgeInsets.only(top: 6, left: 4),
                child: Text(
                  'Email is your login and cannot be changed here.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ),
              const SizedBox(height: 16),
              AppTextField(
                label: 'Phone (optional)',
                hint: '+92 300 1234567',
                icon: Icons.phone_outlined,
                controller: _phone,
                validator: Validators.optionalPhone,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),
              AppTextField(
                label: 'Designation',
                hint: 'e.g. General Physician',
                icon: Icons.medical_services_outlined,
                controller: _designation,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),
              AppTextField(
                label: 'Hospital / clinic',
                hint: 'Where you practise',
                icon: Icons.local_hospital_outlined,
                controller: _institution,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 28),
              PrimaryButton(label: 'Save changes', onPressed: _save, isLoading: _saving),
            ],
          ),
        ),
      ),
    );
  }
}
