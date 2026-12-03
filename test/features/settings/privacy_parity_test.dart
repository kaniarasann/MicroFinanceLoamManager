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
}
