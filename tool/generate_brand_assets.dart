// Generates the launcher-icon and native-splash source PNGs in
// `assets/launcher/` from the BrandMark geometry
// (lib/core/widgets/brand_mark.dart): a navy rounded tile, three white bars
// of decreasing width and a sage dot beside the top bar.
//
// Run after changing the mark, then regenerate the Android resources:
//   dart run tool/generate_brand_assets.dart
//   dart run flutter_launcher_icons
//   dart run flutter_native_splash:create
//
// `assets/launcher/` is NOT a Flutter asset folder, so these PNGs are not
// bundled into the app; only the generated Android resources ship.
import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

// Brand colours (AppColors.primary / onPrimary / collected).
final img.Color _navy = img.ColorRgba8(0x1E, 0x3A, 0x5F, 0xFF);
final img.Color _white = img.ColorRgba8(0xFF, 0xFF, 0xFF, 0xFF);
final img.Color _sage = img.ColorRgba8(0x2E, 0x7D, 0x5B, 0xFF);

// Glyph geometry as fractions of the tile side (same as _LedgerGlyphPainter).
const double _left = 0.24;
const double _barHeight = 0.08;
const double _gap = 0.12;
const List<double> _widths = <double>[0.52, 0.40, 0.28];
const double _dotRadius = 0.06;

/// Supersampling factor; the result is downscaled for anti-aliasing.
const int _ss = 4;

void main() {
  final out = Directory('assets/launcher')..createSync(recursive: true);

  void save(String name, img.Image image) {
    File('${out.path}/$name').writeAsBytesSync(img.encodePng(image));
    stdout.writeln('wrote ${out.path}/$name');
  }

  // Legacy launcher icon (pre-Android 8): the full tile.
  save('icon.png', _render(1024, tile: 1.0, radius: 0.25));

  // Adaptive icon foreground (108dp canvas). Navy comes from
  // adaptive_icon_background. flutter_launcher_icons insets the image by
  // 16%, which keeps the glyph (dot included) inside the 66dp safe zone.
  save('icon_foreground.png', _render(1024, tile: 0.96, drawTile: false));

  // Android 13+ themed (monochrome) icon: the glyph only, single colour.
  save(
    'icon_monochrome.png',
    _render(1024, tile: 0.96, drawTile: false, monochrome: true),
  );

  // Pre-Android 12 splash: the 96dp tile (xxxhdpi = 4x -> 384px), the same
  // size and radius as the in-app SplashScreen, so the hand-off is seamless.
  save('splash_logo.png', _render(384, tile: 1.0, radius: 0.25));

  // Android 12+ splash icon: 288dp canvas (1152px), shown through a 192dp
  // circle mask, so the tile is kept inside the inner two thirds.
  save('splash_android12.png', _render(1152, tile: 0.5, radius: 0.25));
}

/// Renders [size]x[size] px with a tile of `tile * size` centred on it.
img.Image _render(
  int size, {
  required double tile,
  double radius = 0.25,
  bool drawTile = true,
  bool monochrome = false,
}) {
  final big = size * _ss;
  final canvas = img.Image(width: big, height: big, numChannels: 4)
    ..clear(img.ColorRgba8(0, 0, 0, 0));
  final t = big * tile;
  final ox = (big - t) / 2;
  final oy = (big - t) / 2;

  if (drawTile) {
    img.fillRect(
      canvas,
      x1: ox.round(),
      y1: oy.round(),
      x2: (ox + t).round() - 1,
      y2: (oy + t).round() - 1,
      color: _navy,
      radius: t * radius,
    );
  }

  final barH = t * _barHeight;
  final totalH = barH * _widths.length + t * _gap * (_widths.length - 1);
  var top = oy + (t - totalH) / 2;
  double? firstRight;
  double? firstCy;
  for (final w in _widths) {
    final x1 = ox + t * _left;
    final x2 = x1 + t * w;
    firstRight ??= x2;
    firstCy ??= top + barH / 2;
    img.fillRect(
      canvas,
      x1: x1.round(),
      y1: top.round(),
      x2: x2.round() - 1,
      y2: (top + barH).round() - 1,
      color: _white,
      radius: barH / 2,
    );
    top += barH + t * _gap;
  }
  img.fillCircle(
    canvas,
    x: (firstRight! + t * _dotRadius * 2).round(),
    y: firstCy!.round(),
    radius: math.max(1, (t * _dotRadius).round()),
    color: monochrome ? _white : _sage,
    antialias: true,
  );

  return img.copyResize(
    canvas,
    width: size,
    height: size,
    interpolation: img.Interpolation.average,
  );
}
