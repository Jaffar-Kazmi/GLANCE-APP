import 'dart:async';

import 'package:flutter/material.dart';
import 'package:glance_app/core/demo/demo_store.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/features/assessment/data/datasources/remote/assessment_remote_datasource.dart';
import 'package:glance_app/features/capture/domain/entities/body_surface.dart';
import 'package:glance_app/features/capture/presentation/pages/surface_overview_page.dart';
import 'package:glance_app/features/patient/data/datasources/remote/patient_remote_datasource.dart';
import 'package:glance_app/features/patient/data/models/patient_model.dart';
import 'package:glance_app/shared/widgets/app_snackbar.dart';
import 'package:glance_app/shared/widgets/app_text_field.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// Patient details + consent. Talks to:
///   POST/PATCH/GET /v1/patients   and   POST /v1/assessments
class PatientFormPage extends StatefulWidget {
  const PatientFormPage({super.key, this.surface});

  /// The one surface this screening is for (Eye, Oral Cavity or Nail).
  final BodySurface? surface;

  @override
  State<PatientFormPage> createState() => _PatientFormPageState();
}

class _PatientFormPageState extends State<PatientFormPage> {
  static const _sexes = ['Male', 'Female', 'Other'];

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _age = TextEditingController();
  final _patients = PatientRemoteDataSource();
  final _assessments = AssessmentRemoteDataSource();

  String _sex = 'Male';
  bool _consent = false;
  bool _saving = false;

  /// Existing patient (picked from the list, or created on a failed attempt
  /// so a retry does not create a duplicate).
  PatientModel? _patient;

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    super.dispose();
  }

  void _fillFrom(PatientModel p) {
    _name.text = p.fullName;
    _age.text = '${p.age}';
    _sex = _sexes.firstWhere((s) => s.toLowerCase() == p.sex.toLowerCase(), orElse: () => 'Other');
  }

  Future<void> _pickExisting() async {
    final p = await showModalBottomSheet<PatientModel>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _PatientPicker(),
    );
    if (p == null || !mounted) return;
    setState(() {
      _patient = p;
      _fillFrom(p);
    });
  }

  void _clearSelection() {
    setState(() {
      _patient = null;
      _name.clear();
      _age.clear();
      _sex = 'Male';
    });
  }

  Future<void> _proceed() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final name = _name.text.trim();
      final age = int.parse(_age.text.trim());

      // 1) patient: create, update (only changed fields) or reuse
      final PatientModel patient;
      final existing = _patient;
      if (existing == null) {
        patient = await _patients.create(fullName: name, age: age, sex: _sex);
      } else if (existing.fullName != name || existing.age != age || existing.sex != _sex) {
        patient = await _patients.update(
          existing.patientId,
          fullName: existing.fullName != name ? name : null,
          age: existing.age != age ? age : null,
          sex: existing.sex != _sex ? _sex : null,
        );
      } else {
        patient = existing;
      }
      _patient = patient;

      // 2) screening session. Server refuses it without consent.
      final assessment = await _assessments.create(
        patientId: patient.patientId,
        consentGiven: _consent,
      );

      final session = ScreeningSession(
        id: patient.patientCode,
        name: patient.fullName,
        age: patient.age,
        sex: patient.sex,
        patientId: patient.patientId,
        assessmentId: assessment.assessmentId,
        sessionCode: assessment.sessionCode,
        surface: widget.surface,
      );
      if (!mounted) return;
      // FR-1.52.1: tell the clinician the screening session now exists.
      // The messenger sits above the navigator, so the alert stays visible
      // on the capture screen we open next.
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => SurfaceOverviewPage(session: session)),
      );
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(
            assessment.sessionCode.isEmpty
                ? 'Session created'
                : 'Session created · ${assessment.sessionCode}',
          ),
        ));
    } on ApiException catch (e) {
      if (mounted) AppSnackbar.show(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _patient;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.surface == null ? 'Patient details' : '${widget.surface!.label} screening · patient'),
        backgroundColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(color: AppColors.primary.withAlpha(20), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  const Icon(Icons.badge_outlined, color: AppColors.primary),
                  const SizedBox(width: 10),
                  const Text('Patient ID', style: TextStyle(color: AppColors.textSecondary)),
                  const Spacer(),
                  Text(p?.patientCode ?? 'Assigned when saved',
                      style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primaryDeep)),
                ]),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: p == null
                    ? TextButton.icon(
                        onPressed: _saving ? null : _pickExisting,
                        icon: const Icon(Icons.search_rounded),
                        label: const Text('Find existing patient'),
                      )
                    : TextButton.icon(
                        onPressed: _saving ? null : _clearSelection,
                        icon: const Icon(Icons.person_add_alt_1_outlined),
                        label: const Text('Register a new patient instead'),
                      ),
              ),
              const SizedBox(height: 8),
              AppTextField(
                label: 'Full name',
                hint: 'Patient name',
                icon: Icons.person_outline,
                controller: _name,
                textInputAction: TextInputAction.next,
                validator: (v) => (v == null || v.trim().length < 2) ? 'Enter patient name' : null,
              ),
              const SizedBox(height: 16),
              AppTextField(
                label: 'Age',
                hint: 'e.g. 28',
                icon: Icons.cake_outlined,
                controller: _age,
                keyboardType: TextInputType.number,
                validator: (v) {
                  final n = int.tryParse(v?.trim() ?? '');
                  return (n == null || n < 1 || n > 120) ? 'Enter a valid age' : null;
                },
              ),
              const SizedBox(height: 16),
              // FR-1.47.5: biological sex is a dropdown (Male, Female, Other).
              const Text('Sex',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                // Keyed by the value so picking an existing patient refreshes it.
                key: ValueKey('patient-sex-$_sex'),
                initialValue: _sex,
                isExpanded: true,
                items: [
                  for (final s in _sexes) DropdownMenuItem<String>(value: s, child: Text(s)),
                ],
                onChanged: _saving ? null : (v) => setState(() => _sex = v ?? _sex),
                style: const TextStyle(fontSize: 15.5, color: AppColors.textPrimary),
                borderRadius: BorderRadius.circular(14),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.wc_outlined, size: 21, color: AppColors.textSecondary),
                  filled: true,
                  fillColor: AppColors.fieldFill,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.primary, width: 1.8),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              CheckboxListTile(
                value: _consent,
                onChanged: (v) => setState(() => _consent = v ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                activeColor: AppColors.primary,
                title: const Text(
                  'The patient has given consent for images to be captured and analysed for screening.',
                  style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary, height: 1.35),
                ),
              ),
              const SizedBox(height: 18),
              PrimaryButton(
                label: 'Proceed to Capture',
                isLoading: _saving,
                onPressed: _consent ? _proceed : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet: search this clinician's patients by code or name.
class _PatientPicker extends StatefulWidget {
  const _PatientPicker();

  @override
  State<_PatientPicker> createState() => _PatientPickerState();
}

class _PatientPickerState extends State<_PatientPicker> {
  final _api = PatientRemoteDataSource();
  final _query = TextEditingController();
  Timer? _debounce;
  List<PatientModel> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _load);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _api.search(_query.text);
      if (!mounted) return;
      setState(() => _items = list);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottom + 16),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(
          children: [
            TextField(
              controller: _query,
              onChanged: _onChanged,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Search by patient ID or name',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(child: Text(_error!, textAlign: TextAlign.center))
                      : _items.isEmpty
                          ? const Center(child: Text('No patients found'))
                          : ListView.separated(
                              itemCount: _items.length,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (_, i) {
                                final p = _items[i];
                                return ListTile(
                                  leading: const CircleAvatar(
                                    backgroundColor: AppColors.mist,
                                    child: Icon(Icons.person_outline, color: AppColors.primary),
                                  ),
                                  title: Text(p.fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  subtitle: Text('${p.patientCode} · ${p.age}y · ${p.sex}'),
                                  onTap: () => Navigator.of(context).pop(p),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
