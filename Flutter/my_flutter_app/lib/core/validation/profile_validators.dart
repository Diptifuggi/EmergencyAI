import 'package:flutter/services.dart';

/// Shared validation & phone normalization rules matching the backend schema.
class ProfileValidators {
  static final RegExp _indianPhoneRegex = RegExp(r'^(\+91|91|0)?([6-9]\d{9})$');
  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static const List<String> bloodGroups = [
    'unknown',
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];

  static String? normalizeIndianPhone(String? value) {
    if (value == null) return null;
    final clean = value.trim().replaceAll(RegExp(r'[\s-]'), '');
    if (clean.isEmpty) return null;
    final match = _indianPhoneRegex.firstMatch(clean);
    if (match == null) return null;
    return '+91${match.group(2)}';
  }

  static String phoneInputValue(String? value) =>
      normalizeIndianPhone(value)?.substring(3) ?? '';

  static List<TextInputFormatter> get phoneInputFormatters => [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(10),
      ];

  static String? validateFullName(String? value) {
    final clean = value?.trim() ?? '';
    if (clean.isEmpty) return 'Full name is required';
    if (clean.length < 2 || clean.length > 80) {
      return 'Full name must be 2 to 80 characters';
    }
    return null;
  }

  static String? validateIndianPhone(
    String? value, {
    String label = 'Phone number',
    List<String?> otherPhones = const [],
  }) {
    final clean = value?.trim() ?? '';
    if (clean.isEmpty) return '$label is required';
    final normalized = normalizeIndianPhone(clean);
    if (normalized == null) {
      return 'Enter a valid 10-digit Indian mobile number (+91)';
    }
    for (final other in otherPhones) {
      final otherNorm = normalizeIndianPhone(other);
      if (otherNorm != null && otherNorm == normalized) {
        return '$label must be different from other phone numbers';
      }
    }
    return null;
  }

  static String? validateOptionalIndianPhone(
    String? value, {
    String label = 'Alternate phone',
    List<String?> otherPhones = const [],
  }) {
    if (value == null || value.trim().isEmpty) return null;
    return validateIndianPhone(
      value,
      label: label,
      otherPhones: otherPhones,
    );
  }

  static String? validateGuardianRelation(String? value) {
    final clean = value?.trim() ?? '';
    if (clean.isEmpty) return 'Guardian relation is required';
    if (clean.length < 2) return 'Enter a valid relation (e.g. Parent, Spouse)';
    return null;
  }

  static String? validateAddress(String? value) {
    final clean = value?.trim() ?? '';
    if (clean.isEmpty) return 'Home address is required';
    if (clean.length < 10) return 'Address must be at least 10 characters';
    return null;
  }

  static String? validateEmail(String? value) {
    final clean = value?.trim() ?? '';
    if (clean.isEmpty) return 'Email address is required';
    if (!_emailRegex.hasMatch(clean)) return 'Enter a valid email address';
    return null;
  }

  static String? validateAge(String? value) {
    final clean = value?.trim() ?? '';
    if (clean.isEmpty) return 'Age is required';
    final parsed = int.tryParse(clean);
    if (parsed == null || parsed < 1 || parsed > 120) {
      return 'Age must be between 1 and 120';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    final pw = value ?? '';
    if (pw.length < 8) return 'Password must be at least 8 characters';
    if (!RegExp(r'[A-Z]').hasMatch(pw)) {
      return 'Password must contain an uppercase letter';
    }
    if (!RegExp(r'[a-z]').hasMatch(pw)) {
      return 'Password must contain a lowercase letter';
    }
    if (!RegExp(r'[0-9]').hasMatch(pw)) {
      return 'Password must contain a digit';
    }
    return null;
  }

  static String? validateConfirmPassword(String? value, String password) {
    if (value == null || value.isEmpty) return 'Confirm password is required';
    if (value != password) return 'Passwords do not match';
    return null;
  }

  static String? validateMedicalDetails(
    bool hasCondition,
    String? details,
    String fieldLabel,
  ) {
    if (!hasCondition) return null;
    if (details == null || details.trim().isEmpty) {
      return 'Please enter $fieldLabel details';
    }
    return null;
  }
}
