import 'package:flutter/material.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_colors.dart';
import '../profile/widgets/profile_sub_screen_app_bar.dart';

/// The GuzoMy Terms of Service, bundled in the app so they read offline and
/// don't depend on an external document staying shared.
class TermsOfServiceScreen extends StatelessWidget {
  const TermsOfServiceScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute(
          settings: const RouteSettings(name: 'terms_of_service'),
          builder: (_) => const TermsOfServiceScreen(),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.darkBackground : AppColors.background;
    final textPrimary =
        isDark ? AppColors.darkTextPrimary : AppColors.textPrimary;
    final textSecondary =
        isDark ? AppColors.darkTextSecondary : AppColors.textSecondary;
    final border = isDark ? AppColors.darkBorder : AppColors.border;

    final body = TextStyle(
      fontFamily: 'Manrope',
      fontSize: 14,
      height: 1.6,
      color: textSecondary,
    );

    return Scaffold(
      backgroundColor: bg,
      appBar: ProfileSubScreenAppBar(title: l10n(context).termsOfService),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Text(
              'GuzoMy – Terms of Service',
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: textPrimary,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Last updated: $_lastUpdated',
              style: body.copyWith(fontSize: 12),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.2),
                ),
              ),
              child: Text(
                _preamble,
                style: body.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: textPrimary,
                ),
              ),
            ),
            for (final section in _sections) ...[
              const SizedBox(height: 20),
              Divider(color: border, height: 1),
              const SizedBox(height: 20),
              Text(
                section.title,
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 8),
              for (final block in section.blocks)
                switch (block) {
                  _Paragraph(:final text) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(text, style: body),
                    ),
                  _Subheading(:final text) => Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 4),
                      child: Text(
                        text,
                        style: body.copyWith(
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                    ),
                  _Bullets(:final items) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final item in items)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(
                                        top: 9, right: 10, left: 4),
                                    child: Container(
                                      width: 5,
                                      height: 5,
                                      decoration: const BoxDecoration(
                                        color: AppColors.primary,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                                  Expanded(child: Text(item, style: body)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                },
            ],
          ],
        ),
      ),
    );
  }
}

// ── Content ───────────────────────────────────────────────────────────────────

sealed class _Block {
  const _Block();
}

class _Paragraph extends _Block {
  final String text;
  const _Paragraph(this.text);
}

class _Subheading extends _Block {
  final String text;
  const _Subheading(this.text);
}

class _Bullets extends _Block {
  final List<String> items;
  const _Bullets(this.items);
}

class _Section {
  final String title;
  final List<_Block> blocks;
  const _Section(this.title, this.blocks);
}

const _lastUpdated = 'September 1, 2025';

const _preamble =
    'PLEASE READ THESE TERMS OF SERVICE ("TERMS") CAREFULLY. THEY CONTAIN '
    'IMPORTANT INFORMATION ABOUT YOUR LEGAL RIGHTS, INCLUDING DISCLAIMERS, '
    'LIMITATIONS OF LIABILITY, AND DISPUTE RESOLUTION.';

const _sections = <_Section>[
  _Section('1. Acceptance of Terms', [
    _Paragraph(
      'These Terms of Service ("Terms") constitute a legally binding agreement '
      'between you ("you," "User") and GuzoMy ("GuzoMy," "we," "us," or "our") '
      'governing your access to and use of the GuzoMy mobile application, '
      'website, APIs, and related services (collectively, the "Services").',
    ),
    _Paragraph(
      'By creating an account, accessing, or using the Services, you '
      'acknowledge that you have read, understood, and agree to be bound by '
      'these Terms. If you do not agree, you must not use the Services.',
    ),
  ]),
  _Section('2. Description of the Services', [
    _Paragraph('GuzoMy is a digital platform that facilitates connections between:'),
    _Bullets([
      'Senders who wish to request the personal hand-carry of permitted items, and',
      'Travelers who are already planning to fly and may voluntarily agree to '
          'carry such items to a destination.',
    ]),
    _Paragraph('The Services may include:'),
    _Bullets([
      'User profiles and identity verification',
      'Matching and request features',
      'In-app chat and communication tools',
      'Airport and travel-related coordination features, including live '
          'location matching within airports',
    ]),
    _Paragraph(
      'GuzoMy does not transport items, act as a carrier, freight forwarder, '
      'customs broker, or logistics provider. GuzoMy does not take possession, '
      'custody, or control of any item at any time.',
    ),
  ]),
  _Section('3. No Agency, Partnership, or Employment', [
    _Paragraph('You acknowledge and agree that:'),
    _Bullets([
      'GuzoMy is not a party to any agreement between Senders and Travelers',
      'No agency, partnership, joint venture, employment, or fiduciary '
          'relationship is created',
      'Users act independently and at their own risk',
    ]),
  ]),
  _Section('4. Eligibility and Account Registration', [
    _Paragraph('To use the Services, you must:'),
    _Bullets([
      'Be at least 18 years old (or the age of legal majority in your jurisdiction)',
      'Have the legal capacity to enter into binding contracts',
      'Complete identity verification using a valid passport or '
          'government-issued ID',
    ]),
    _Paragraph(
      'You agree to provide accurate, current, and complete information and to '
      'keep your account information updated.',
    ),
  ]),
  _Section('5. Identity Verification and User Responsibility', [
    _Paragraph(
      'GuzoMy may require identity verification to enhance trust and safety. '
      'However:',
    ),
    _Bullets([
      'Verification does not guarantee the legality, reliability, or conduct '
          'of any user',
      'You remain solely responsible for verifying the identity, '
          'trustworthiness, and suitability of other users',
    ]),
  ]),
  _Section('6. Permitted and Prohibited Items', [
    _Paragraph('Only items expressly permitted by:'),
    _Bullets([
      'Airline policies',
      'Airport security rules',
      'Customs and border control regulations',
      'Local, national, and international laws',
    ]),
    _Paragraph('may be requested or carried.'),
    _Subheading('Prohibited Items Include (Non-Exhaustive):'),
    _Bullets([
      'Illegal drugs or controlled substances',
      'Weapons, explosives, or ammunition',
      'Hazardous or flammable materials',
      'Counterfeit goods',
      'Cash or negotiable instruments above legal limits',
      'Any item prohibited by airline, airport, or customs authorities',
    ]),
    _Paragraph(
      'GuzoMy maintains a permitted items list for guidance only. You are '
      'solely responsible for confirming legality and compliance.',
    ),
  ]),
  _Section('7. Compliance with Aviation, Customs, and International Laws', [
    _Paragraph('You agree to comply with all applicable:'),
    _Bullets([
      'Aviation and airline rules',
      'Airport security requirements',
      'Customs declarations and inspections',
      'Import/export laws and international treaties',
    ]),
    _Paragraph(
      'GuzoMy does not provide legal, customs, or regulatory advice. '
      'Regulations change frequently, and compliance is your sole '
      'responsibility.',
    ),
  ]),
  _Section('8. Assumption of Risk', [
    _Paragraph(
      'You understand and agree that using the Services involves inherent '
      'risks, including but not limited to:',
    ),
    _Bullets([
      'Confiscation or seizure of items',
      'Delays, fines, penalties, or denial of boarding',
      'Civil or criminal liability',
    ]),
    _Paragraph('You voluntarily assume all such risks.'),
  ]),
  _Section('9. Fees, Payments, and Compensation', [
    _Paragraph('GuzoMy does not process payments unless expressly stated otherwise.'),
    _Bullets([
      'Any compensation or reimbursement is strictly between Users',
      'GuzoMy is not responsible for disputes, non-payment, or chargebacks',
    ]),
  ]),
  _Section('10. User Conduct', [
    _Paragraph('You agree not to:'),
    _Bullets([
      'Use the Services for unlawful purposes',
      'Misrepresent items or travel details',
      'Harass, threaten, or exploit other users',
      'Circumvent security or verification measures',
      'Upload malware or attempt unauthorized access',
    ]),
  ]),
  _Section('11. Communications and Chat', [
    _Paragraph('The in-app chat is provided for convenience only.'),
    _Bullets([
      'GuzoMy does not monitor all communications',
      'You consent to communications necessary to operate the Services',
    ]),
  ]),
  _Section('12. Content and Licenses', [
    _Subheading('User Content'),
    _Paragraph(
      'You retain ownership of content you submit. You grant GuzoMy a '
      'worldwide, non-exclusive, royalty-free license to use such content '
      'solely to operate and improve the Services.',
    ),
    _Subheading('Prohibited Content'),
    _Paragraph(
      'GuzoMy may remove content that violates these Terms or applicable law.',
    ),
  ]),
  _Section('13. Intellectual Property', [
    _Paragraph(
      'All intellectual property in the Services is owned by GuzoMy or its '
      'licensors. Unauthorized use is prohibited.',
    ),
  ]),
  _Section('14. Suspension and Termination', [
    _Paragraph(
      'GuzoMy may suspend or terminate your account at any time for violations '
      'of these Terms or to protect users, the platform, or third parties.',
    ),
  ]),
  _Section('15. Disclaimers', [
    _Paragraph(
      'THE SERVICES ARE PROVIDED "AS IS" AND "AS AVAILABLE" WITHOUT WARRANTIES '
      'OF ANY KIND.',
    ),
  ]),
  _Section('16. Limitation of Liability', [
    _Paragraph(
      'TO THE MAXIMUM EXTENT PERMITTED BY LAW, GUZOMY SHALL NOT BE LIABLE FOR '
      'INDIRECT, INCIDENTAL, CONSEQUENTIAL, OR PUNITIVE DAMAGES.',
    ),
  ]),
  _Section('17. Indemnification', [
    _Paragraph(
      'You agree to indemnify and hold harmless GuzoMy from claims arising from '
      'your use of the Services.',
    ),
  ]),
  _Section('18. Dispute Resolution and Arbitration', [
    _Paragraph(
      'Disputes shall first be addressed informally. If unresolved, disputes '
      'may be subject to binding arbitration on an individual basis.',
    ),
  ]),
  _Section('19. Governing Law', [
    _Paragraph(
      'These Terms are governed by the laws of the applicable jurisdiction '
      'where GuzoMy is established, without regard to conflict-of-law rules.',
    ),
  ]),
  _Section('20. Contact Information', [
    _Paragraph('Email: nate.legese@gmail.com'),
  ]),
];
