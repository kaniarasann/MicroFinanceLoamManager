import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../../tool/check_manifest_permissions.dart';

String _manifest(List<String> permissions, {bool sdk23 = false}) {
  final tag = sdk23 ? 'uses-permission-sdk-23' : 'uses-permission';
  return '''
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="com.nordicledger.app">
${permissions.map((p) => '    <$tag android:name="$p" />').join('\n')}
    <application android:label="Nordic Ledger">
        <activity android:name=".MainActivity" />
    </application>
</manifest>
''';
}

const _location = [
  'android.permission.ACCESS_FINE_LOCATION',
  'android.permission.ACCESS_COARSE_LOCATION',
];

void main() {
  group('auditManifest', () {
    test('passes with location and only allowed permissions', () {
      final audit = auditManifest(
        _manifest(['android.permission.INTERNET', ..._location]),
      );
      expect(audit.passed, isTrue);
      expect(audit.forbiddenFound, isEmpty);
      expect(audit.requiredMissing, isEmpty);
      expect(audit.permissions, [
        'android.permission.ACCESS_COARSE_LOCATION',
        'android.permission.ACCESS_FINE_LOCATION',
        'android.permission.INTERNET',
      ]);
    });

    for (final forbidden in forbiddenPermissions) {
      test('fails on $forbidden', () {
        final audit = auditManifest(_manifest([..._location, forbidden]));
        expect(audit.passed, isFalse);
        expect(audit.forbiddenFound, [forbidden]);
      });
    }

    test('fails on forbidden permissions in uses-permission-sdk-23', () {
      final audit = auditManifest(
        _manifest(['android.permission.CAMERA'], sdk23: true),
      );
      expect(audit.forbiddenFound, ['android.permission.CAMERA']);
    });

    test('fails when a location permission is missing', () {
      final noFine = auditManifest(
        _manifest(['android.permission.ACCESS_COARSE_LOCATION']),
      );
      expect(noFine.passed, isFalse);
      expect(noFine.requiredMissing, [
        'android.permission.ACCESS_FINE_LOCATION',
      ]);

      final none = auditManifest(_manifest(['android.permission.INTERNET']));
      expect(none.requiredMissing, [
        'android.permission.ACCESS_COARSE_LOCATION',
        'android.permission.ACCESS_FINE_LOCATION',
      ]);
    });

    test('a forbidden name in a comment or other element is ignored', () {
      const xml = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  <!-- android.permission.CAMERA -->
  <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
  <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
  <permission android:name="android.permission.READ_CONTACTS"/>
  <uses-feature android:name="android.hardware.camera" android:required="false"/>
</manifest>''';
      expect(auditManifest(xml).passed, isTrue);
    });

    test('a similarly named custom permission is not a match', () {
      final audit = auditManifest(
        _manifest([..._location, 'com.example.permission.CAMERA']),
      );
      expect(audit.passed, isTrue);
    });

    test('ignores uses-permission without android:name', () {
      const xml = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  <uses-permission name="android.permission.CAMERA"/>
  <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
  <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
</manifest>''';
      expect(auditManifest(xml).passed, isTrue);
    });

    test('throws on malformed XML', () {
      expect(() => auditManifest('<manifest'), throwsA(isA<XmlException>()));
    });
  });

  group('resolveManifestPath', () {
    test('uses the explicit path only when it exists', () {
      expect(
        resolveManifestPath('a.xml', exists: (p) => p == 'a.xml'),
        'a.xml',
      );
      expect(resolveManifestPath('a.xml', exists: (_) => false), isNull);
    });

    test('prefers the default path', () {
      expect(
        resolveManifestPath(null, exists: (_) => true),
        defaultManifestPath,
      );
    });

    test('falls back to the first existing alternative', () {
      final second = fallbackManifestPaths[1];
      expect(resolveManifestPath(null, exists: (p) => p == second), second);
      expect(resolveManifestPath(null, exists: (_) => false), isNull);
    });
  });
}
