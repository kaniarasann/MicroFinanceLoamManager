import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/features/settings/presentation/screens/legal_screen.dart';

/// The in-app privacy policy and the hosted page must stay in step: same
/// section headings in the same order, and the same "last updated" date.
void main() {
  final html = File(
    'firebase/hosting/public/privacy/index.html',
  ).readAsStringSync();

  String unescape(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&#39;', "'")
      .replaceAll('&rsquo;', "'")
      .replaceAll('&quot;', '"')
      .trim();

  test('privacySections headings equal the hosted page <h2> headings', () {
    final h2 = RegExp(r'<h2[^>]*>(.*?)</h2>', dotAll: true)
        .allMatches(html)
        .map((m) => unescape(m.group(1)!))
        .toList();
    expect(h2, isNotEmpty);
    expect(privacySections.map((s) => s.heading).toList(), h2);
  });

  test('both copies show the same last-updated date', () {
    expect(html, contains('Last updated: $privacyLastUpdated'));
  });

  test('both copies name the storage regions and the picker behaviour', () {
    final inApp = privacySections.map((s) => s.body).join(' ');
    for (final fact in <String>[
      'asia-south1',
      'us-east1',
      'Cloud Storage',
      'Use my current location',
      'does not read your contact book',
      'masked Aadhaar',
    ]) {
      expect(inApp, contains(fact), reason: 'in-app policy: $fact');
      expect(html, contains(fact), reason: 'hosted policy: $fact');
    }
  });

  test('both copies describe the activity log and report exports', () {
    final inApp = privacySections.map((s) => s.body).join(' ');
    for (final fact in <String>[
      'Recent activity',
      'Collectors cannot read it',
      'before → after',
      'cancellation or reversal',
      'never edited or deleted',
      'PDF or Excel',
      'share sheet',
      'Nothing is uploaded by the app when you export',
      'activity log entries also stay with the company',
      'attributed by your name',
    ]) {
      expect(inApp, contains(fact), reason: 'in-app policy: $fact');
      expect(html, contains(fact), reason: 'hosted policy: $fact');
    }
  });

  test('the delete-account page keeps activity entries by name', () {
    final page = File(
      'firebase/hosting/public/delete-account/index.html',
    ).readAsStringSync();
    expect(page, contains('Activity log entries'));
    expect(page, contains('attributed by your name'));
  });

  test('neither copy contains the known Stitch mock-error copy', () {
    final inApp = privacySections
        .map((s) => '${s.heading} ${s.body}')
        .join(' ')
        .toLowerCase();
    final hosted = html.toLowerCase();
    for (final banned in <String>[
      'daily interest accrual',
      'sqlite',
      'credit score',
      'upi verified',
      'utr verif',
      'auto-mandate',
      'crypto',
      'blockchain',
    ]) {
      expect(inApp, isNot(contains(banned)), reason: 'in-app: $banned');
      expect(hosted, isNot(contains(banned)), reason: 'hosted: $banned');
    }
  });
}
