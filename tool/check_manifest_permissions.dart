// Audits the merged Android manifest for permissions the app must never ship
// (Sprint 10: attachments, contact picker and borrower location).
//
//   flutter build apk --release
//   dart run tool/check_manifest_permissions.dart [path/to/AndroidManifest.xml]
//
// Exits 0 when the manifest is clean, 1 on a violation, 2 when no merged
// manifest can be found or parsed. A forbidden permission merged in by a
// plugin is removed with `tools:node="remove"` in
// android/app/src/main/AndroidManifest.xml.
import 'dart:io';

import 'package:xml/xml.dart';

/// The merged release manifest AGP writes for this project (AGP 8.x).
const defaultManifestPath =
    'build/app/intermediates/merged_manifests/release/processReleaseManifest/AndroidManifest.xml';

/// Other merged-manifest locations, tried in order when the default is absent
/// (different AGP versions and tasks use different directories).
const fallbackManifestPaths = [
  'build/app/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml',
  'build/app/intermediates/merged_manifests/release/AndroidManifest.xml',
  'build/app/intermediates/packaged_manifests/release/processReleaseManifestForPackage/AndroidManifest.xml',
];

/// Must not be in the merged manifest: the features use system pickers and
/// intents (no contacts, camera or storage access) and foreground location.
const forbiddenPermissions = {
  'android.permission.READ_CONTACTS',
  'android.permission.CAMERA',
  'android.permission.READ_EXTERNAL_STORAGE',
  'android.permission.WRITE_EXTERNAL_STORAGE',
  'android.permission.READ_MEDIA_IMAGES',
  'android.permission.READ_MEDIA_VIDEO',
  'android.permission.READ_MEDIA_AUDIO',
  'android.permission.READ_MEDIA_VISUAL_USER_SELECTED',
  'android.permission.ACCESS_BACKGROUND_LOCATION',
  'android.permission.REQUEST_INSTALL_PACKAGES',
};

/// Must be in the merged manifest (borrower location capture).
const requiredPermissions = {
  'android.permission.ACCESS_FINE_LOCATION',
  'android.permission.ACCESS_COARSE_LOCATION',
};

/// Result of [auditManifest].
class ManifestAudit {
  const ManifestAudit({
    required this.permissions,
    required this.forbiddenFound,
    required this.requiredMissing,
  });

  /// Every permission requested, sorted.
  final List<String> permissions;
  final List<String> forbiddenFound;
  final List<String> requiredMissing;

  bool get passed => forbiddenFound.isEmpty && requiredMissing.isEmpty;
}

/// Permission names requested by `<uses-permission>` and
/// `<uses-permission-sdk-23>` elements. Throws [XmlException] on bad XML.
Set<String> requestedPermissions(String manifestXml) {
  final doc = XmlDocument.parse(manifestXml);
  return {
    for (final el in doc.descendantElements)
      if (el.localName == 'uses-permission' ||
          el.localName == 'uses-permission-sdk-23')
        ?_androidName(el),
  };
}

String? _androidName(XmlElement el) {
  for (final attr in el.attributes) {
    if (attr.name.local == 'name' &&
        (attr.name.prefix == 'android' ||
            attr.name.namespaceUri ==
                'http://schemas.android.com/apk/res/android')) {
      return attr.value;
    }
  }
  return null;
}

/// Audits [manifestXml] against [forbiddenPermissions] and
/// [requiredPermissions].
ManifestAudit auditManifest(String manifestXml) {
  final requested = requestedPermissions(manifestXml);
  return ManifestAudit(
    permissions: requested.toList()..sort(),
    forbiddenFound: forbiddenPermissions.where(requested.contains).toList()
      ..sort(),
    requiredMissing:
        requiredPermissions.where((p) => !requested.contains(p)).toList()
          ..sort(),
  );
}

/// The manifest to audit: [explicitPath] when given, else the default path,
/// else the first existing fallback. Null when none exists.
String? resolveManifestPath(
  String? explicitPath, {
  bool Function(String path) exists = _fileExists,
}) {
  if (explicitPath != null) return exists(explicitPath) ? explicitPath : null;
  for (final path in [defaultManifestPath, ...fallbackManifestPaths]) {
    if (exists(path)) return path;
  }
  return null;
}

bool _fileExists(String path) => File(path).existsSync();

void main(List<String> args) {
  final explicit = args.isEmpty ? null : args.first;
  final path = resolveManifestPath(explicit);
  if (path == null) {
    stderr.writeln(
      'No merged manifest found${explicit == null ? '' : ' at $explicit'}. '
      'Run `flutter build apk --release` first.',
    );
    exitCode = 2;
    return;
  }

  final ManifestAudit audit;
  try {
    audit = auditManifest(File(path).readAsStringSync());
  } on XmlException catch (e) {
    stderr.writeln('Could not parse $path: $e');
    exitCode = 2;
    return;
  }

  stdout
    ..writeln('Manifest: $path')
    ..writeln('Permissions (${audit.permissions.length}):');
  for (final p in audit.permissions) {
    stdout.writeln('  $p');
  }
  for (final p in audit.forbiddenFound) {
    stderr.writeln(
      'FORBIDDEN: $p (add tools:node="remove" in the app manifest)',
    );
  }
  for (final p in audit.requiredMissing) {
    stderr.writeln('MISSING: $p');
  }
  if (audit.passed) {
    stdout.writeln(
      'OK: no forbidden permissions; location permissions present.',
    );
  } else {
    exitCode = 1;
  }
}
