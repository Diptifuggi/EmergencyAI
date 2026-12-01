import 'package:flutter/material.dart';

class TermsPrivacyScreen extends StatelessWidget {
  const TermsPrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Terms & Privacy')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: const [
          Text(
            'DRAFT NOTICE — review and replace with approved legal text before release.',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 16),
          Text('Terms of service'),
          Text(
            'This draft describes EmergencyIQ account access and emergency-response features. '
            'Final terms, eligibility, limitations, and contact details require review.',
          ),
          SizedBox(height: 20),
          Text('Privacy notice'),
          Text(
            'EmergencyIQ processes account and profile information to provide its services. '
            'Medical sharing and location sharing are separate choices. Device operating-system '
            'permissions do not constitute consent to store or share location data.',
          ),
          SizedBox(height: 20),
          Text('Version: 2026-12-v1'),
        ],
      ),
    );
  }
}
