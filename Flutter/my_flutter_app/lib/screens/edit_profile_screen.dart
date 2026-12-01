import 'dart:convert';
import 'package:flutter/material.dart';

import '../core/network/auth_http_client.dart';
import '../core/validation/profile_validators.dart';
import '../services/auth_storage_service.dart';

class EditProfileScreen extends StatefulWidget {
  final bool isCompletionPrompt;

  const EditProfileScreen({super.key, this.isCompletionPrompt = false});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _altPhoneController = TextEditingController();
  final _guardianPhoneController = TextEditingController();
  final _guardianRelationController = TextEditingController();
  final _addressController = TextEditingController();
  final _ageController = TextEditingController();
  final _allergiesController = TextEditingController();
  final _historyController = TextEditingController();

  String _bloodGroup = 'unknown';
  bool? _hasAllergies;
  bool? _hasMedicalHistory;
  bool _medicalConsent = false;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _statusMessage;
  bool _isError = false;
  final Map<String, String> _fieldErrors = {};

  @override
  void initState() {
    super.initState();
    for (final c in [
      _nameController,
      _phoneController,
      _altPhoneController,
      _guardianPhoneController,
      _guardianRelationController,
      _addressController,
      _ageController,
      _allergiesController,
      _historyController,
    ]) {
      c.addListener(_onFieldChanged);
    }
    _fetchProfile();
  }

  void _onFieldChanged() {
    if (mounted) {
      setState(_fieldErrors.clear);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _altPhoneController.dispose();
    _guardianPhoneController.dispose();
    _guardianRelationController.dispose();
    _addressController.dispose();
    _ageController.dispose();
    _allergiesController.dispose();
    _historyController.dispose();
    super.dispose();
  }

  bool get _isFormValid {
    if (ProfileValidators.validateFullName(_nameController.text) != null)
      return false;
    if (ProfileValidators.validateIndianPhone(
          _phoneController.text,
          otherPhones: [
            _altPhoneController.text,
            _guardianPhoneController.text
          ],
        ) !=
        null) {
      return false;
    }
    if (ProfileValidators.validateOptionalIndianPhone(
          _altPhoneController.text,
          label: 'Alternate phone',
          otherPhones: [_phoneController.text, _guardianPhoneController.text],
        ) !=
        null) {
      return false;
    }
    if (ProfileValidators.validateIndianPhone(
          _guardianPhoneController.text,
          otherPhones: [_phoneController.text, _altPhoneController.text],
        ) !=
        null) {
      return false;
    }
    if (ProfileValidators.validateGuardianRelation(
            _guardianRelationController.text) !=
        null) {
      return false;
    }
    if (ProfileValidators.validateAddress(_addressController.text) != null)
      return false;
    if (ProfileValidators.validateAge(_ageController.text) != null)
      return false;
    if (_hasAllergies == null) return false;
    if (ProfileValidators.validateMedicalDetails(
          _hasAllergies!,
          _allergiesController.text,
          'allergies',
        ) !=
        null) {
      return false;
    }
    if (_hasMedicalHistory == null) return false;
    if (ProfileValidators.validateMedicalDetails(
          _hasMedicalHistory!,
          _historyController.text,
          'medical history',
        ) !=
        null) {
      return false;
    }
    if (!_medicalConsent) return false;
    return true;
  }

  Future<void> _fetchProfile() async {
    setState(() => _isLoading = true);
    try {
      final res = await AuthHttpClient.get(
        '/api/v1/users/me/profile',
        timeout: const Duration(seconds: 10),
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        _nameController.text = data['full_name'] ?? '';
        _phoneController.text =
            ProfileValidators.phoneInputValue(data['phone']?.toString());
        _altPhoneController.text = ProfileValidators.phoneInputValue(
            data['alternate_phone']?.toString());
        _guardianPhoneController.text = ProfileValidators.phoneInputValue(
            data['guardian_phone']?.toString());
        _guardianRelationController.text = data['guardian_relation'] ?? '';
        _addressController.text = data['address'] ?? '';
        _ageController.text = data['age'] != null ? data['age'].toString() : '';
        final bg = (data['blood_group'] as String?) ?? 'unknown';
        _bloodGroup =
            ProfileValidators.bloodGroups.contains(bg) ? bg : 'unknown';

        final rawAllergies = (data['allergies'] as String?)?.trim() ?? '';
        if (rawAllergies.isEmpty) {
          _hasAllergies = null;
        } else if (rawAllergies.toLowerCase() == 'none') {
          _hasAllergies = false;
        } else {
          _hasAllergies = true;
          _allergiesController.text = rawAllergies;
        }

        final rawHistory = (data['medical_history'] as String?)?.trim() ?? '';
        if (rawHistory.isEmpty) {
          _hasMedicalHistory = null;
        } else if (rawHistory.toLowerCase() == 'none') {
          _hasMedicalHistory = false;
        } else {
          _hasMedicalHistory = true;
          _historyController.text = rawHistory;
        }

        _medicalConsent = data['medical_consent'] ?? false;
      }
    } catch (e) {
      debugPrint('[EditProfile] Failed to load: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate() || !_isFormValid) return;

    setState(() {
      _isSaving = true;
      _statusMessage = null;
    });

    try {
      final body = {
        'full_name': _nameController.text.trim(),
        'phone': ProfileValidators.normalizeIndianPhone(_phoneController.text),
        'alternate_phone':
            ProfileValidators.normalizeIndianPhone(_altPhoneController.text),
        'guardian_phone': ProfileValidators.normalizeIndianPhone(
            _guardianPhoneController.text),
        'guardian_relation': _guardianRelationController.text.trim(),
        'address': _addressController.text.trim(),
        'age': int.parse(_ageController.text.trim()),
        'blood_group': _bloodGroup,
        'allergies':
            _hasAllergies == true ? _allergiesController.text.trim() : 'None',
        'medical_history': _hasMedicalHistory == true
            ? _historyController.text.trim()
            : 'None',
        'medical_consent': _medicalConsent,
      };

      final res = await AuthHttpClient.put(
        '/api/v1/users/me/profile',
        body: jsonEncode(body),
        timeout: const Duration(seconds: 15),
      );

      if (res.statusCode == 200) {
        await AuthStorageService.saveUserProfile(jsonDecode(res.body));
        if (!mounted) return;
        if (widget.isCompletionPrompt) {
          Navigator.of(context).pop(true);
          return;
        }
        setState(() {
          _statusMessage = 'Profile updated successfully!';
          _isError = false;
        });
      } else {
        final decoded = jsonDecode(res.body);
        final fieldErrors = <String, String>{};
        String? message;
        if (decoded is Map<String, dynamic>) {
          message = decoded['message']?.toString();
          final fields = decoded['fields'];
          if (fields is List) {
            for (final item in fields) {
              if (item is Map &&
                  item['field'] != null &&
                  item['message'] != null) {
                fieldErrors[item['field'].toString()] =
                    item['message'].toString();
              }
            }
          }
          final detail = decoded['detail'];
          if (detail is List) {
            for (final item in detail) {
              if (item is Map && item['loc'] is List && item['msg'] != null) {
                final location = item['loc'] as List;
                final field =
                    location.isNotEmpty ? location.last.toString() : '';
                if (field.isNotEmpty) {
                  fieldErrors[field] = item['msg']
                      .toString()
                      .replaceFirst(RegExp(r'^Value error,\s*'), '');
                }
              }
            }
          } else if (message == null) {
            message = detail?.toString();
          }
        }
        setState(() {
          _fieldErrors
            ..clear()
            ..addAll(fieldErrors);
          _statusMessage = res.statusCode == 401
              ? 'Please sign in again'
              : fieldErrors.isNotEmpty
                  ? 'Please correct the highlighted fields.'
                  : message ?? 'Failed to update profile.';
          _isError = true;
        });
      }
    } catch (_) {
      setState(() {
        _statusMessage = 'Connection error: failed to save profile.';
        _isError = true;
      });
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _buildMedicalChoice({
    required String label,
    required bool? hasCondition,
    required ValueChanged<bool> onChoiceChanged,
    required TextEditingController controller,
    required String hint,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label *',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        const SizedBox(height: 8),
        Row(
          children: [
            ChoiceChip(
              label: const Text('None'),
              selected: hasCondition == false,
              onSelected: (_) => onChoiceChanged(false),
            ),
            const SizedBox(width: 10),
            ChoiceChip(
              label: const Text('Yes, details'),
              selected: hasCondition == true,
              onSelected: (_) => onChoiceChanged(true),
            ),
          ],
        ),
        if (hasCondition == null)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('Please select None or Yes, details',
                style: TextStyle(color: Colors.red, fontSize: 12)),
          ),
        if (hasCondition == true) ...[
          const SizedBox(height: 8),
          TextFormField(
            controller: controller,
            decoration:
                InputDecoration(labelText: '$label Details *', hintText: hint),
            maxLines: 2,
            validator: (v) =>
                ProfileValidators.validateMedicalDetails(true, v, label),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isCompletionPrompt
            ? 'Complete Your Profile'
            : 'Edit Emergency Profile'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              controller: _scrollController,
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.isCompletionPrompt)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.amber.shade300),
                        ),
                        child: const Text(
                          'Please complete your missing emergency profile details so responders have accurate contact and medical info. SOS remains available at all times.',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    if (_statusMessage != null)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: _isError
                              ? Colors.red.shade50
                              : Colors.green.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _isError
                                ? Colors.red.shade200
                                : Colors.green.shade200,
                          ),
                        ),
                        child: Text(
                          _statusMessage!,
                          style: TextStyle(
                            color: _isError
                                ? Colors.red.shade800
                                : Colors.green.shade800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Full Name *',
                        prefixIcon: Icon(Icons.person),
                      ),
                      validator: ProfileValidators.validateFullName,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _phoneController,
                      decoration: const InputDecoration(
                        labelText: 'Phone Number *',
                        prefixIcon: Icon(Icons.phone),
                        prefixText: '+91 ',
                      ).copyWith(errorText: _fieldErrors['phone']),
                      keyboardType: TextInputType.phone,
                      inputFormatters: ProfileValidators.phoneInputFormatters,
                      validator: (v) => ProfileValidators.validateIndianPhone(
                        v,
                        label: 'Phone number',
                        otherPhones: [
                          _altPhoneController.text,
                          _guardianPhoneController.text
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _altPhoneController,
                      decoration: const InputDecoration(
                        labelText: 'Alternate Phone (optional)',
                        prefixIcon: Icon(Icons.phone_android),
                        prefixText: '+91 ',
                        helperText: 'Optional',
                      ).copyWith(errorText: _fieldErrors['alternate_phone']),
                      keyboardType: TextInputType.phone,
                      inputFormatters: ProfileValidators.phoneInputFormatters,
                      validator: (v) =>
                          ProfileValidators.validateOptionalIndianPhone(
                        v,
                        otherPhones: [
                          _phoneController.text,
                          _guardianPhoneController.text,
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            controller: _guardianPhoneController,
                            decoration: const InputDecoration(
                              labelText: 'Guardian Phone *',
                              prefixIcon: Icon(Icons.emergency),
                              prefixText: '+91 ',
                            ).copyWith(
                                errorText: _fieldErrors['guardian_phone']),
                            keyboardType: TextInputType.phone,
                            inputFormatters:
                                ProfileValidators.phoneInputFormatters,
                            validator: (v) =>
                                ProfileValidators.validateIndianPhone(
                              v,
                              label: 'Guardian phone',
                              otherPhones: [
                                _phoneController.text,
                                _altPhoneController.text
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 1,
                          child: TextFormField(
                            controller: _guardianRelationController,
                            decoration:
                                const InputDecoration(labelText: 'Relation *'),
                            validator:
                                ProfileValidators.validateGuardianRelation,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _addressController,
                      decoration: const InputDecoration(
                        labelText: 'Address *',
                        prefixIcon: Icon(Icons.home),
                      ),
                      maxLines: 2,
                      validator: ProfileValidators.validateAddress,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _ageController,
                            decoration: const InputDecoration(
                              labelText: 'Age (1-120) *',
                              prefixIcon: Icon(Icons.cake),
                            ),
                            keyboardType: TextInputType.number,
                            validator: ProfileValidators.validateAge,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: _bloodGroup,
                            decoration: const InputDecoration(
                                labelText: 'Blood Group *'),
                            items: ProfileValidators.bloodGroups
                                .map((bg) => DropdownMenuItem(
                                      value: bg,
                                      child: Text(
                                          bg == 'unknown' ? 'Unknown' : bg),
                                    ))
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _bloodGroup = v ?? 'unknown'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildMedicalChoice(
                      label: 'Allergies',
                      hasCondition: _hasAllergies,
                      onChoiceChanged: (val) => setState(() {
                        _hasAllergies = val;
                        if (!val) _allergiesController.clear();
                      }),
                      controller: _allergiesController,
                      hint: 'e.g. Penicillin, Peanuts',
                    ),
                    const SizedBox(height: 16),
                    _buildMedicalChoice(
                      label: 'Medical History',
                      hasCondition: _hasMedicalHistory,
                      onChoiceChanged: (val) => setState(() {
                        _hasMedicalHistory = val;
                        if (!val) _historyController.clear();
                      }),
                      controller: _historyController,
                      hint: 'e.g. Asthma, Diabetes',
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _medicalConsent
                              ? Colors.blue.shade200
                              : Colors.red.shade200,
                        ),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'I consent to sharing my medical details with emergency operators during an SOS. *',
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w500),
                          ),
                          value: _medicalConsent,
                          onChanged: (v) =>
                              setState(() => _medicalConsent = v ?? false),
                          controlAffinity: ListTileControlAffinity.leading,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        backgroundColor: Colors.blue.shade700,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed:
                          (_isSaving || !_isFormValid) ? null : _saveProfile,
                      child: _isSaving
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2),
                            )
                          : const Text(
                              'Save Profile Changes',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                    ),
                    if (widget.isCompletionPrompt) ...[
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('Skip for now (SOS stays enabled)'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}
