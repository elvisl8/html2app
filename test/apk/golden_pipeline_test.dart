import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:html2app/src/apk/apk_builder.dart';
import 'package:html2app/src/apk/app_spec.dart';
import 'package:html2app/src/apk/signing_key.dart';

import '../fixtures/golden_key.dart';
import '../fixtures/mini_template.dart';

/// SHA-256 of the APK produced on the Dart VM; Chrome (dart2js) must match.
/// The template manifest was renamed from html2apk to html2app, so the
/// golden moved from 724d4206… to 4cacf165… (verified stable across runs).
/// It moved again when the AppOptions defaults changed (dark mode always,
/// hide system bars on), which changes the embedded config.json.
const _goldenSha256 =
    'bb12adf6eea292625feb449034a06ba2e87861f5e79e3490bdcf5839d350140b';

void main() {
  test('buildApk on mini template is byte-identical across platforms', () {
    final src = img.Image(width: 64, height: 64, numChannels: 3);
    img.fill(src, color: img.ColorRgb8(0, 0, 255));
    final apk = buildApk(
      template: buildMiniTemplate(),
      spec: AppSpec(
        name: 'Golden ✓',
        url: 'https://example.org',
        color: 0xFF4CAF50,
        fullscreen: true,
        packageId: 'org.example.html2app',
        icon: Uint8List.fromList(img.encodePng(src)),
      ),
      key: SigningKey.fromJson(goldenKeyJson),
    );
    expect(sha256.convert(apk).toString(), _goldenSha256);
  });
}
