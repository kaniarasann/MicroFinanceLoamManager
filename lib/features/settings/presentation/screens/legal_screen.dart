import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// The two in-app legal documents. They ship with the app, so they open
/// offline and before sign-in.
enum LegalDocument { privacy, terms }

/// One section of a legal document.
typedef LegalSection = ({String heading, String body});

/// When the privacy policy last changed. Shown at the top of the in-app
/// policy; the hosted page (`firebase/hosting/public/privacy/index.html`)
/// shows the same date.
const String privacyLastUpdated = '3 December 2026';

/// Privacy policy text. The headings must equal the hosted page's `<h2>`
/// headings, in order (`test/features/settings/privacy_parity_test.dart`).
const List<LegalSection> privacySections = <LegalSection>[
  (
    heading: 'What Nordic Ledger is',
    body:
        'Nordic Ledger is a bookkeeping app for lenders. It records the loans '
        'your company gives, the schedule and the payments you collect. It '
        'does not lend money, check credit or move money.',
  ),
  (
    heading: 'What we collect',
    body:
        'Your Google account name, email and photo link; the display name and '
        'mobile number you enter; the companies you belong to and your role; '
        'and the ledger your company enters: borrowers (name, phone, '
        'locality, notes and, if saved, location), loans, schedules, payments '
        'and the photos and PDFs members attach. Every entry records who made '
        'it and when, and an activity log records the actions members take '
        'in the app (who, their role, when and what changed). We do not read your contact book, and we collect no '
        'messages, browsing history, analytics, advertising IDs or credit '
        'information. The app never tracks your location in the background.',
  ),
  (
    heading: 'Attachments (photos and documents)',
    body:
        'Members can attach photos (camera or gallery) and PDFs to payments, '
        'loans and borrowers. Photos are re-encoded on the phone before '
        'upload, which removes embedded information, including the photo\'s '
        'GPS location. Files are stored in Firebase Cloud Storage and are '
        'visible to all members of the company. Owners can remove an '
        'attachment from the app; the file itself is kept with the '
        'company\'s records. A file attached offline stays on the phone until '
        'it is uploaded. For Aadhaar, upload only the masked Aadhaar (first 8 '
        'digits hidden).',
  ),
  (
    heading: 'Borrower location',
    body:
        'A borrower\'s location is captured only when a member taps "Use my '
        'current location", with permission while the app is in use; never '
        'in the background. It is stored with the borrower (coordinates, '
        'accuracy, time and who captured it), is visible to the company\'s '
        'members, and is used only to open directions in your maps app.',
  ),
  (
    heading: 'Contacts',
    body:
        'The app does not read your contact book. When you pick a number from '
        'your contacts, Android\'s own picker shares only the one contact you '
        'pick (its name and number). Only the number is saved, and the name '
        'too if the name field was empty.',
  ),
  (
    heading: 'Activity log and reports',
    body:
        'Each action a member takes, such as recording a payment, creating a '
        'loan or editing a borrower, adds one entry to the company\'s '
        'activity log: who did it and when, the before → after values for '
        'edits, and the reason given for a cancellation or reversal. Owners '
        'can see the log of every member\'s actions in their company under '
        '"Recent activity". Collectors cannot read it; this is enforced by '
        'the server\'s security rules. The activity log is kept like the '
        'company\'s other records: entries are only ever added, never edited '
        'or deleted. Owners can export reports as PDF or Excel files. A '
        'report is created on the phone and shared only where you choose in '
        'Android\'s share sheet. Nothing is uploaded by the app when you '
        'export.',
  ),
  (
    heading: 'What stays on your phone',
    body:
        'Your MPIN is stored only as a salted hash in the phone\'s secure '
        'storage and never leaves the device. Fingerprint unlock uses the '
        'phone\'s own biometric system; we never see your fingerprint. '
        'Collection reminders are notifications scheduled on this phone for '
        'you.',
  ),
  (
    heading: 'Why we collect it',
    body:
        'To sign you in and keep your account secure; to let a company\'s '
        'members keep one shared ledger of loans and collections, with '
        'receipts and documents attached; and to show dashboards, calendars, '
        'overdue lists, reports, reminders and directions to a borrower. We '
        'do not use your data for advertising or profiling.',
  ),
  (
    heading: "Borrowers' information",
    body:
        'Borrower details, documents and locations are entered by the lending '
        'company, which is responsible for having a valid reason to keep them '
        'and for informing its borrowers. Borrowers are never messaged '
        'automatically: calls, SMS and WhatsApp messages open only when you '
        'tap them. Borrowers who want their information corrected or removed '
        'should contact the company that recorded it.',
  ),
  (
    heading: 'Where it is stored',
    body:
        'App data, including the details of each attachment, is stored in '
        'Google Cloud Firestore in India (asia-south1, Mumbai). Attachment '
        'files are stored in Firebase Cloud Storage in the United States '
        '(us-east1). An offline copy is kept on your phone so the app works '
        'without internet. Only members of a company can read that '
        'company\'s data and files; this is enforced by the server, not only '
        'by the app.',
  ),
  (
    heading: 'Security',
    body:
        'Data and files are encrypted in transit (TLS) and at rest by Google. '
        'Access is protected by Google sign-in and your MPIN, with optional '
        'fingerprint unlock.',
  ),
  (
    heading: 'Sharing',
    body:
        'We do not sell your data or show ads. Your data is shared only with '
        'the members of your company and with Google as our hosting '
        'provider.',
  ),
  (
    heading: 'Retention',
    body:
        'Your profile, settings and memberships are kept until you delete '
        'your account. Loan and payment records are the company\'s financial '
        'records and are permanent; corrections are recorded as reversals. '
        'The activity log, attachments and borrower locations are kept like '
        'the company\'s other records: the activity log is never deleted, '
        'and removing an attachment hides it, but the file is not deleted.',
  ),
  (
    heading: 'Your rights and choices',
    body:
        'You can view and edit your profile in the app. Settings → Delete '
        'account removes your sign-in, profile, settings and memberships. '
        'Loan and payment records you entered and files you attached stay '
        'with your company, because they are its records; they keep your '
        'name as the person who recorded or added them. Your past activity '
        'log entries also stay with the company, attributed by your name. '
        'If you are the only '
        'member of a company, the company is closed and can no longer be '
        'opened. You can refuse location or notification permission and the '
        'rest of the app keeps working. Questions: kaniarasan.n@gmail.com.',
  ),
  (
    heading: 'Children',
    body:
        'The app is meant for adults running a business and is not directed '
        'at anyone under 18.',
  ),
  (
    heading: 'Changes to this policy',
    body:
        'If we change this policy, we update it here and on our website, '
        'with a new "last updated" date.',
  ),
];

/// Terms of service text.
const List<LegalSection> termsSections = <LegalSection>[
  (
    heading: 'Using the app',
    body:
        'Nordic Ledger helps you keep your own lending records. You are '
        'responsible for the accuracy of what you enter and for following '
        'the laws that apply to your lending business.',
  ),
  (
    heading: 'Companies and roles',
    body:
        'Owners manage borrowers, loans, rollovers, members and invites. '
        'Collectors can view their company\'s ledger, record payments and '
        'reschedule installments. Invite only people you trust.',
  ),
  (
    heading: 'Records are permanent',
    body:
        'Payments are never edited or deleted; a mistake is corrected with a '
        'reversal, so the history always adds up.',
  ),
  (
    heading: 'Offline use',
    body:
        'Changes made offline are saved on your phone and sync when you are '
        'back online. Joining a company and deleting your account need a '
        'connection.',
  ),
  (
    heading: 'No warranty',
    body:
        'The app is provided as is. Reminders are local notifications that '
        'your phone may delay or block; always check the app for what is '
        'due.',
  ),
];

/// Privacy policy / terms page.
class LegalScreen extends StatelessWidget {
  const LegalScreen({required this.document, super.key});

  final LegalDocument document;

  @override
  Widget build(BuildContext context) {
    final (String title, List<LegalSection> sections, String? updated) =
        switch (document) {
          LegalDocument.privacy => (
            'Privacy policy',
            privacySections,
            privacyLastUpdated,
          ),
          LegalDocument.terms => ('Terms of service', termsSections, null),
        };
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: SingleChildScrollView(
          key: ValueKey<String>('legal_${document.name}'),
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSizes.formMaxWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (updated != null) ...<Widget>[
                    Text(
                      'Last updated $updated',
                      key: const ValueKey<String>('legal_last_updated'),
                      style: AppTextStyles.bodyMdTabular.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  for (final s in sections) ...<Widget>[
                    Semantics(
                      header: true,
                      child: Text(s.heading, style: AppTextStyles.headlineSm),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(s.body, style: AppTextStyles.bodyLg),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
