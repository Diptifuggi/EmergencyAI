import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../core/network/api_client.dart';
import '../core/navigation/app_routes.dart';
import '../core/validation/profile_validators.dart';
import '../services/auth_storage_service.dart';
import '../services/device_metadata_service.dart';
import 'login_screen.dart';

class RegisterScreen extends StatefulWidget {
  final http.Client? httpClient;

  const RegisterScreen({super.key, this.httpClient});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen>
    with AutomaticKeepAliveClientMixin {
  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();

  // Field keys for scrolling to first invalid field
  final _nameKey = GlobalKey();
  final _phoneKey = GlobalKey();
  final _altPhoneKey = GlobalKey();
  final _guardianPhoneKey = GlobalKey();
  final _guardianRelationKey = GlobalKey();
  final _addressKey = GlobalKey();
  final _ageKey = GlobalKey();
  final _allergiesKey = GlobalKey();
  final _historyKey = GlobalKey();
  final _emailKey = GlobalKey();
  final _passwordKey = GlobalKey();
  final _confirmPasswordKey = GlobalKey();
  final _consentKey = GlobalKey();
  final _termsKey = GlobalKey();

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _altPhoneController = TextEditingController();
  final _guardianPhoneController = TextEditingController();
  final _guardianRelationController = TextEditingController();
  final _addressController = TextEditingController();
  final _ageController = TextEditingController();
  final _allergiesController = TextEditingController();
  final _historyController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  String _bloodGroup = 'unknown';
  bool?
      _hasAllergies; // null = not yet chosen, false = None, true = Yes, details
  bool? _hasMedicalHistory;
  bool _medicalConsent = false;
  bool _locationConsent = false;
  bool _termsAccepted = false;
  bool _isLoading = false;
  String? _errorMessage;
  final Map<String, String> _fieldErrors = {};

  @override
  bool get wantKeepAlive => true;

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
      _emailController,
      _passwordController,
      _confirmPasswordController,
    ]) {
      c.addListener(_onFieldChanged);
    }
  }

  void _onFieldChanged() {
    if (mounted) {
      setState(() {
        _fieldErrors.clear();
        _errorMessage = null;
      });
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
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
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
    if (_altPhoneController.text.trim().isNotEmpty &&
        ProfileValidators.validateIndianPhone(
              _altPhoneController.text,
              otherPhones: [
                _phoneController.text,
                _guardianPhoneController.text
              ],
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
    if (ProfileValidators.validateEmail(_emailController.text) != null)
      return false;
    if (ProfileValidators.validatePassword(_passwordController.text) != null)
      return false;
    if (ProfileValidators.validateConfirmPassword(
          _confirmPasswordController.text,
          _passwordController.text,
        ) !=
        null) {
      return false;
    }
    if (!_termsAccepted) return false;
    return true;
  }

  void _scrollToFirstInvalid() {
    final checks = <MapEntry<GlobalKey, bool>>[
      MapEntry(_nameKey,
          ProfileValidators.validateFullName(_nameController.text) != null),
      MapEntry(
        _phoneKey,
        ProfileValidators.validateIndianPhone(
              _phoneController.text,
              otherPhones: [
                _altPhoneController.text,
                _guardianPhoneController.text
              ],
            ) !=
            null,
      ),
      MapEntry(
        _altPhoneKey,
        _altPhoneController.text.trim().isNotEmpty &&
            ProfileValidators.validateIndianPhone(
                  _altPhoneController.text,
                  otherPhones: [
                    _phoneController.text,
                    _guardianPhoneController.text
                  ],
                ) !=
                null,
      ),
      MapEntry(
        _guardianPhoneKey,
        ProfileValidators.validateIndianPhone(
              _guardianPhoneController.text,
              otherPhones: [_phoneController.text, _altPhoneController.text],
            ) !=
            null,
      ),
      MapEntry(
        _guardianRelationKey,
        ProfileValidators.validateGuardianRelation(
                _guardianRelationController.text) !=
            null,
      ),
      MapEntry(_addressKey,
          ProfileValidators.validateAddress(_addressController.text) != null),
      MapEntry(
          _ageKey, ProfileValidators.validateAge(_ageController.text) != null),
      MapEntry(
        _allergiesKey,
        _hasAllergies == null ||
            ProfileValidators.validateMedicalDetails(
                  _hasAllergies!,
                  _allergiesController.text,
                  'allergies',
                ) !=
                null,
      ),
      MapEntry(
        _historyKey,
        _hasMedicalHistory == null ||
            ProfileValidators.validateMedicalDetails(
                  _hasMedicalHistory!,
                  _historyController.text,
                  'medical history',
                ) !=
                null,
      ),
      MapEntry(_emailKey,
          ProfileValidators.validateEmail(_emailController.text) != null),
      MapEntry(_passwordKey,
          ProfileValidators.validatePassword(_passwordController.text) != null),
      MapEntry(
        _confirmPasswordKey,
        ProfileValidators.validateConfirmPassword(
              _confirmPasswordController.text,
              _passwordController.text,
            ) !=
            null,
      ),
      MapEntry(_termsKey, !_termsAccepted),
    ];

    for (final entry in checks) {
      if (entry.value && entry.key.currentContext != null) {
        Scrollable.ensureVisible(
          entry.key.currentContext!,
          duration: const Duration(milliseconds: 250),
          alignment: 0.2,
        );
        break;
      }
    }
  }

  String? _serverField(String field) => _fieldErrors[field];

  String? _registrationField(String field) {
    switch (field) {
      case 'username':
        return 'full_name';
      case 'allergies_details':
        return 'allergies';
      case 'medical_history_details':
        return 'medical_history';
      default:
        return field;
    }
  }

  void _showRegistrationError(int statusCode, String body) {
    final errors = <String, String>{};
    String? message;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final detail = decoded['detail'];
        final payload = detail is Map<String, dynamic> ? detail : decoded;
        message = payload['message']?.toString();
        final fields = payload['fields'];
        if (fields is List) {
          for (final item in fields.whereType<Map>()) {
            final field = _registrationField(item['field']?.toString() ?? '');
            final fieldMessage = item['message']?.toString();
            if (field != null &&
                fieldMessage != null &&
                fieldMessage.isNotEmpty &&
                field != 'request') {
              errors[field] = fieldMessage.replaceFirst(
                RegExp(r'^Value error,\s*'),
                '',
              );
            } else if (fieldMessage != null && message == null) {
              message = fieldMessage;
            }
          }
        } else if (detail is List) {
          for (final item in detail.whereType<Map>()) {
            final loc = item['loc'];
            final field = _registrationField(
              loc is List && loc.isNotEmpty ? loc.last.toString() : 'request',
            );
            final fieldMessage = item['msg']?.toString();
            if (fieldMessage != null && field != null && field != 'request') {
              errors[field] =
                  fieldMessage.replaceFirst(RegExp(r'^Value error,\s*'), '');
            }
          }
        } else if (detail is String) {
          message = detail;
        }
        if (errors.isEmpty && message == null) {
          message = decoded['detail']?.toString();
        }
      }
    } catch (_) {
      message = null;
    }

    if (errors.isEmpty && statusCode == 409) {
      final lower = (message ?? body).toLowerCase();
      if (lower.contains('email')) {
        errors['email'] = 'This email is already registered';
      } else if (lower.contains('phone')) {
        errors['phone'] = 'This phone number is already registered';
      }
    }

    String? banner;
    if (errors.isEmpty) {
      if (statusCode == 429) {
        banner = 'Too many registration attempts. Please try again later.';
      } else if (statusCode >= 500) {
        banner = 'Registration is temporarily unavailable. Please try again.';
      } else {
        banner = message ??
            'Unable to register. Please review the response and try again.';
      }
      if (statusCode == 409 && banner.toLowerCase().contains('email')) {
        errors['email'] = 'This email is already registered';
        banner = null;
      }
    }

    setState(() {
      _fieldErrors
        ..clear()
        ..addAll(errors);
      _errorMessage = banner;
    });
    _formKey.currentState?.validate();
  }

  Future<void> _handleRegister() async {
    if (!_formKey.currentState!.validate() || !_isFormValid) {
      _scrollToFirstInvalid();
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _fieldErrors.clear();
    });

    try {
      final baseUrl = await ApiClient.getBaseUrl();
      final uri = Uri.parse('$baseUrl/api/v1/auth/register');

      final deviceMetadata = await DeviceMetadataService.collect();
      final body = {
        'username':
            _nameController.text.trim().replaceAll(' ', '_').toLowerCase(),
        'email': _emailController.text.trim(),
        'password': _passwordController.text,
        'confirm_password': _confirmPasswordController.text,
        'full_name': _nameController.text.trim(),
        'phone': ProfileValidators.normalizeIndianPhone(_phoneController.text)!,
        'alternate_phone':
            ProfileValidators.normalizeIndianPhone(_altPhoneController.text),
        'guardian_phone': ProfileValidators.normalizeIndianPhone(
            _guardianPhoneController.text)!,
        'guardian_relation': _guardianRelationController.text.trim(),
        'address': _addressController.text.trim(),
        'age': int.parse(_ageController.text.trim()),
        'blood_group': _bloodGroup,
        'allergies': !_medicalConsent
            ? null
            : _hasAllergies == true
                ? _allergiesController.text.trim()
                : 'None',
        'medical_history': !_medicalConsent
            ? null
            : _hasMedicalHistory == true
                ? _historyController.text.trim()
                : 'None',
        'medical_consent': _medicalConsent,
        'location_consent': _locationConsent,
        'terms_accepted': _termsAccepted,
        'terms_version': '2026-12-v1',
      };
      if (deviceMetadata != null) {
        body['device_metadata'] = deviceMetadata;
      }

      final client = widget.httpClient;
      final Future<http.Response> reqFuture = client != null
          ? client.post(uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(body))
          : http.post(uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(body));
      final response = await reqFuture.timeout(const Duration(seconds: 15));

      if (response.statusCode == 201) {
        await _autoLogin(
            _emailController.text.trim(), _passwordController.text);
      } else {
        _showRegistrationError(response.statusCode, response.body);
      }
    } catch (_) {
      setState(() {
        _errorMessage =
            'Could not connect to the registration service. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _autoLogin(String email, String password) async {
    try {
      final baseUrl = await ApiClient.getBaseUrl();
      final uri = Uri.parse('$baseUrl/api/v1/auth/login');
      final client = widget.httpClient;
      final Future<http.Response> reqFuture = client != null
          ? client.post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'email': email, 'password': password}),
            )
          : http.post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'email': email, 'password': password}),
            );
      final res = await reqFuture.timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        await AuthStorageService.saveTokens(
          accessToken: data['access_token'],
          refreshToken: data['refresh_token'],
        );
        if (mounted) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
        return;
      }
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        settings: const RouteSettings(name: AppRoutes.login),
        builder: (_) => const LoginScreen(
            initialMessage: 'Account created! Please sign in.'),
      ),
      (_) => false,
    );
  }

  Widget _buildMedicalChoice({
    required Key fieldKey,
    required String label,
    required bool? hasCondition,
    required ValueChanged<bool> onChoiceChanged,
    required TextEditingController controller,
    required String hint,
    required String serverField,
  }) {
    final detailError = hasCondition == true
        ? ProfileValidators.validateMedicalDetails(true, controller.text, label)
        : null;
    return Column(
      key: fieldKey,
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
            decoration: InputDecoration(
              labelText: '$label Details *',
              hintText: hint,
              errorText: detailError,
            ),
            maxLines: 2,
            validator: (v) =>
                ProfileValidators.validateMedicalDetails(true, v, label),
          ),
        ],
        if (_serverField(serverField) != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              _serverField(serverField)!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: SingleChildScrollView(
        controller: _scrollController,
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_errorMessage != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(color: Colors.red.shade800, fontSize: 13),
                  ),
                ),
              const Text('1. Personal Information',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 12),
              TextFormField(
                key: _nameKey,
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Full Name *',
                  prefixIcon: Icon(Icons.person),
                ).copyWith(errorText: _serverField('full_name')),
                validator: ProfileValidators.validateFullName,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: _addressKey,
                controller: _addressController,
                decoration: const InputDecoration(
                  labelText: 'Home Address *',
                  prefixIcon: Icon(Icons.home),
                ).copyWith(errorText: _serverField('address')),
                maxLines: 2,
                validator: ProfileValidators.validateAddress,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: _ageKey,
                      controller: _ageController,
                      decoration: const InputDecoration(
                        labelText: 'Age (1-120) *',
                        prefixIcon: Icon(Icons.cake),
                      ).copyWith(errorText: _serverField('age')),
                      keyboardType: TextInputType.number,
                      validator: ProfileValidators.validateAge,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _bloodGroup,
                      decoration:
                          const InputDecoration(labelText: 'Blood Group *')
                              .copyWith(errorText: _serverField('blood_group')),
                      items: ProfileValidators.bloodGroups
                          .map((bg) => DropdownMenuItem(
                                value: bg,
                                child: Text(bg == 'unknown' ? 'Unknown' : bg),
                              ))
                          .toList(),
                      onChanged: (v) => setState(() {
                        _bloodGroup = v ?? 'unknown';
                        _fieldErrors.remove('blood_group');
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Text('2. Contacts',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 12),
              TextFormField(
                key: _phoneKey,
                controller: _phoneController,
                decoration: const InputDecoration(
                  labelText: 'Phone Number *',
                  prefixIcon: Icon(Icons.phone),
                  prefixText: '+91 ',
                ).copyWith(errorText: _serverField('phone')),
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
                key: _altPhoneKey,
                controller: _altPhoneController,
                decoration: const InputDecoration(
                  labelText: 'Alternate Phone (optional)',
                  prefixIcon: Icon(Icons.phone_android),
                  prefixText: '+91 ',
                  helperText: 'Optional',
                ).copyWith(errorText: _serverField('alternate_phone')),
                keyboardType: TextInputType.phone,
                inputFormatters: ProfileValidators.phoneInputFormatters,
                validator: (v) => v == null || v.trim().isEmpty
                    ? null
                    : ProfileValidators.validateIndianPhone(
                        v,
                        label: 'Alternate phone',
                        otherPhones: [
                          _phoneController.text,
                          _guardianPhoneController.text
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
                      key: _guardianPhoneKey,
                      controller: _guardianPhoneController,
                      decoration: const InputDecoration(
                        labelText: 'Guardian Phone *',
                        prefixIcon: Icon(Icons.emergency),
                        prefixText: '+91 ',
                      ).copyWith(errorText: _serverField('guardian_phone')),
                      keyboardType: TextInputType.phone,
                      inputFormatters: ProfileValidators.phoneInputFormatters,
                      validator: (v) => ProfileValidators.validateIndianPhone(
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
                      key: _guardianRelationKey,
                      controller: _guardianRelationController,
                      decoration: const InputDecoration(labelText: 'Relation *')
                          .copyWith(
                              errorText: _serverField('guardian_relation')),
                      validator: ProfileValidators.validateGuardianRelation,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Text('3. Medical Details',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 12),
              _buildMedicalChoice(
                fieldKey: _allergiesKey,
                label: 'Allergies',
                hasCondition: _hasAllergies,
                onChoiceChanged: (val) => setState(() {
                  _hasAllergies = val;
                  _fieldErrors.remove('allergies');
                  if (!val) _allergiesController.clear();
                }),
                controller: _allergiesController,
                hint: 'e.g. Penicillin, Peanuts',
                serverField: 'allergies',
              ),
              const SizedBox(height: 16),
              _buildMedicalChoice(
                fieldKey: _historyKey,
                label: 'Medical History',
                hasCondition: _hasMedicalHistory,
                onChoiceChanged: (val) => setState(() {
                  _hasMedicalHistory = val;
                  _fieldErrors.remove('medical_history');
                  if (!val) _historyController.clear();
                }),
                controller: _historyController,
                hint: 'e.g. Asthma, Diabetes',
                serverField: 'medical_history',
              ),
              const SizedBox(height: 20),
              const Text('4. Account & Consent',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 12),
              TextFormField(
                key: _emailKey,
                controller: _emailController,
                decoration: const InputDecoration(
                  labelText: 'Email Address *',
                  prefixIcon: Icon(Icons.email),
                ).copyWith(errorText: _serverField('email')),
                keyboardType: TextInputType.emailAddress,
                validator: ProfileValidators.validateEmail,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: _passwordKey,
                controller: _passwordController,
                decoration: const InputDecoration(
                  labelText: 'Password (min 8, upper, lower, digit) *',
                  prefixIcon: Icon(Icons.lock),
                ).copyWith(errorText: _serverField('password')),
                obscureText: true,
                validator: ProfileValidators.validatePassword,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: _confirmPasswordKey,
                controller: _confirmPasswordController,
                decoration: const InputDecoration(
                  labelText: 'Confirm Password *',
                  prefixIcon: Icon(Icons.lock_outline),
                ).copyWith(errorText: _serverField('confirm_password')),
                obscureText: true,
                validator: (v) => ProfileValidators.validateConfirmPassword(
                  v,
                  _passwordController.text,
                ),
              ),
              const SizedBox(height: 16),
              Builder(
                builder: (context) {
                  final colors = Theme.of(context).colorScheme;
                  return Material(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () =>
                          setState(() => _medicalConsent = !_medicalConsent),
                      child: Container(
                        key: _consentKey,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color:
                                _medicalConsent ? colors.outline : colors.error,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                IgnorePointer(
                                  child: Checkbox(
                                    value: _medicalConsent,
                                    onChanged: (_) {},
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    'I consent to sharing my medical details with emergency responders and operators when an SOS is triggered. This is optional; details are not saved without consent.',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: colors.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_serverField('medical_consent') != null)
                              Padding(
                                padding: const EdgeInsets.only(left: 12),
                                child: Text(
                                  _serverField('medical_consent')!,
                                  style: TextStyle(
                                      color: colors.error, fontSize: 12),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _locationConsent,
                onChanged: (value) => setState(
                  () => _locationConsent = value ?? false,
                ),
                title: const Text(
                  'I consent to ongoing location updates during an active SOS and TrackMe (optional).',
                ),
                subtitle: const Text(
                  'This is separate from your device permission and a one-time location sent with an SOS.',
                ),
                controlAffinity: ListTileControlAffinity.leading,
              ),
              Container(
                key: _termsKey,
                child: CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _termsAccepted,
                  onChanged: (value) => setState(
                    () => _termsAccepted = value ?? false,
                  ),
                  title: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('I accept the Terms and Privacy Notice. '),
                      TextButton(
                        onPressed: () => Navigator.of(context)
                            .pushNamed(AppRoutes.termsPrivacy),
                        child: const Text('Read draft'),
                      ),
                      const Text('*'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  backgroundColor: Colors.red.shade700,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed:
                    (_isLoading || !_isFormValid) ? null : _handleRegister,
                child: _isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2),
                      )
                    : const Text(
                        'Create Account',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
