@TestOn('vm')
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:html2app/src/apk/app_options.dart';
import 'package:html2app/src/apk/app_spec.dart';
import 'package:html2app/src/apk/zip.dart';
import 'package:html2app/src/ipa/ipa_builder.dart';
import 'package:html2app/src/ipa/template_contract.dart';
import 'package:html2app/src/ipa_build.dart';

import '../fixtures/mini_template_ipa.dart';

const _appDir = 'Payload/Template.app/';
const _plistPath = '${_appDir}Info.plist';
const _configPath = '$_appDir$kIpaConfigRelativePath';

void main() {
  late Uint8List template;
  late Uint8List redPng;

  setUpAll(() {
    template = buildMiniTemplateIpa();
    final src = img.Image(width: 512, height: 512, numChannels: 3);
    img.fill(src, color: img.ColorRgb8(255, 0, 0));
    redPng = Uint8List.fromList(img.encodePng(src));
  });

  AppSpec spec({Uint8List? icon, String name = 'Café 🚀', String? pkg}) =>
      AppSpec(
        name: name,
        url: 'https://example.org',
        color: 0xFFFFEB3B,
        fullscreen: true,
        packageId: pkg ?? 'org.example.html2app',
        icon: icon,
      );

  Map<String, ZipEntry> entries(Uint8List ipa) => {
    for (final e in readZip(ipa)) e.name: e,
  };

  String plistValue(Uint8List ipa, String key) {
    final plist = utf8.decode(entries(ipa)[_plistPath]!.data);
    final m = RegExp(
      '<key>${RegExp.escape(key)}</key>\\s*<string>([^<]*)</string>',
    ).firstMatch(plist);
    return m!.group(1)!;
  }

  test('config.json holds the spec config', () {
    final s = spec();
    final ipa = buildUnsignedIpa(template: template, spec: s);
    final e = entries(ipa)[_configPath]!;
    expect(utf8.decode(e.data), s.configJson());
    expect(e.method, 8);
  });

  test('bundle id, display name and version are rewritten', () {
    final ipa = buildUnsignedIpa(
      template: template,
      spec: AppSpec(
        name: 'V',
        url: 'https://example.org',
        color: 0xFF000000,
        fullscreen: false,
        packageId: 'org.example.html2app',
        options: const AppOptions(versionName: ' 2.5 '),
      ),
    );
    expect(plistValue(ipa, 'CFBundleIdentifier'), 'org.example.html2app');
    expect(plistValue(ipa, 'CFBundleDisplayName'), 'V');
    expect(plistValue(ipa, 'CFBundleName'), 'V');
    expect(plistValue(ipa, 'CFBundleShortVersionString'), '2.5');
  });

  test('underscores in the package id become dashes on iOS', () {
    // Apple rejects underscores in bundle ids; Sideloadly/AltStore fail
    // for ids like my_site.html2app. Android keeps the underscores.
    final ipa = buildUnsignedIpa(
      template: template,
      spec: spec(pkg: 'my_site.html2app'),
    );
    expect(plistValue(ipa, 'CFBundleIdentifier'), 'my-site.html2app');
  });

  test('non-numeric version names fall back to 1.0', () {
    for (final bad in ['beta 3', '2.5-beta', 'v1.2', '1.2.3.4']) {
      final ipa = buildUnsignedIpa(
        template: template,
        spec: AppSpec(
          name: 'V',
          url: 'https://example.org',
          color: 0xFF000000,
          fullscreen: false,
          packageId: 'org.example.html2app',
          options: AppOptions(versionName: bad),
        ),
      );
      expect(
        plistValue(ipa, 'CFBundleShortVersionString'),
        '1.0',
        reason: bad,
      );
    }
    final good = buildUnsignedIpa(
      template: template,
      spec: AppSpec(
        name: 'V',
        url: 'https://example.org',
        color: 0xFF000000,
        fullscreen: false,
        packageId: 'org.example.html2app',
        options: const AppOptions(versionName: '1.0.0'),
      ),
    );
    expect(plistValue(good, 'CFBundleShortVersionString'), '1.0.0');
  });

  test('empty version keeps the template version', () {
    final ipa = buildUnsignedIpa(template: template, spec: spec());
    expect(plistValue(ipa, 'CFBundleShortVersionString'), '1.0');
    expect(plistValue(ipa, 'CFBundleIdentifier'), 'org.example.html2app');
    expect(plistValue(ipa, 'CFBundleDisplayName'), 'Café 🚀');
  });

  test('plist values are XML-escaped', () {
    final ipa = buildUnsignedIpa(
      template: template,
      spec: spec(name: 'Tom & Jerry <3'),
    );
    expect(plistValue(ipa, 'CFBundleDisplayName'), 'Tom &amp; Jerry &lt;3');
  });

  test('local site files are bundled under site/ and old ones are cleared', () {
    final site = {
      'index.html': Uint8List.fromList(utf8.encode('<h1>hi</h1>')),
      'css/style.css': Uint8List.fromList(utf8.encode('h1{}')),
    };
    final ipa = buildUnsignedIpa(
      template: template,
      spec: AppSpec(
        name: 'Local',
        url: '',
        source: AppSource.folder,
        siteFiles: site,
        entry: 'index.html',
        color: 0xFF000000,
        fullscreen: false,
        packageId: 'local.html2app',
      ),
    );
    final m = entries(ipa);
    expect(m['${_appDir}site/index.html']!.data, site['index.html']);
    expect(m['${_appDir}site/css/style.css']!.data, site['css/style.css']);
    expect(m, isNot(contains('${_appDir}site/old.txt')));
    expect(jsonDecode(utf8.decode(m[_configPath]!.data))['mode'], 'local');
  });

  test('icons replaced at the contract sizes with a red centre pixel', () {
    final ipa = buildUnsignedIpa(
      template: template,
      spec: spec(icon: redPng),
    );
    final icons = entries(
      ipa,
    ).entries.where((e) => kIpaIconPath.hasMatch(e.key)).toList();
    expect(icons.map((e) => e.key).toSet(), kIpaIconSizes.keys.map(
      (n) => '$_appDir$n',
    ).toSet());
    for (final e in icons) {
      final fileName = kIpaIconPath.firstMatch(e.key)!.group(1)!;
      final size = kIpaIconSizes[fileName]!;
      final d = img.decodePng(e.value.data)!;
      expect([d.width, d.height], [size, size]);
      final p = d.getPixel(size ~/ 2, size ~/ 2);
      expect([p.r, p.g, p.b], [255, 0, 0]);
      expect(e.value.method, 0);
    }
  });

  test('no icon keeps template icons', () {
    final ipa = buildUnsignedIpa(template: template, spec: spec());
    final before = entries(template);
    final after = entries(ipa);
    for (final n in before.keys.where(kIpaIconPath.hasMatch)) {
      expect(after[n]!.data, before[n]!.data);
    }
  });

  test('signature residue is removed and unrelated entries are preserved', () {
    final signedTemplate = writeZip([
      ...readZip(template),
      ZipEntry.stored(
        '${_appDir}_CodeSignature/CodeResources',
        Uint8List.fromList([1]),
      ),
      ZipEntry.stored(
        '${_appDir}embedded.mobileprovision',
        Uint8List.fromList([2]),
      ),
    ]);
    final ipa = buildUnsignedIpa(template: signedTemplate, spec: spec());
    final m = entries(ipa);
    expect(m, isNot(contains('${_appDir}_CodeSignature/CodeResources')));
    expect(m, isNot(contains('${_appDir}embedded.mobileprovision')));
    expect(m['${_appDir}other.txt']!.data, [7, 8, 9]);
    expect(m['${_appDir}other.txt']!.method, 0);
  });

  test('template without a .app throws FormatException', () {
    expect(
      () => buildUnsignedIpa(
        template: writeZip([
          ZipEntry.stored('other.txt', Uint8List.fromList([1])),
        ]),
        spec: spec(),
      ),
      throwsFormatException,
    );
  });

  test('Info.plist missing a patched key throws FormatException', () {
    final broken = writeZip([
      for (final e in readZip(template))
        if (e.name == _plistPath)
          ZipEntry.deflated(
            e.name,
            Uint8List.fromList(
              utf8.encode(
                '<?xml version="1.0"?><plist><dict>'
                '<key>CFBundleDisplayName</key><string>T</string>'
                '</dict></plist>',
              ),
            ),
          )
        else
          e,
    ]);
    expect(
      () => buildUnsignedIpa(template: broken, spec: spec()),
      throwsFormatException,
    );
  });

  test('binary Info.plist throws a clear FormatException', () {
    // xcodebuild writes Info.plist as a binary plist; the patcher only
    // handles XML. The error must say so instead of failing in utf8.decode
    // with "Missing extension byte".
    const binaryPlistBase64 =
        'YnBsaXN0MDDUAQIDBAUGBQdfEBNDRkJ1bmRsZURpc3BsYXlOYW1lXxASQ0ZCdW5kbGVJZGVudGlmaWVyXENGQnVuZGxlTmFtZV8QGkNGQnVuZGxlU2hvcnRWZXJzaW9uU3RyaW5nWFRlbXBsYXRlXxAdZGUuZGV2aWxhcGkuaHRtbDJhcHAudGVtcGxhdGVTMS4wCBEnPElmb48AAAAAAAABAQAAAAAAAAAIAAAAAAAAAAAAAAAAAAAAkw==';
    final binary = writeZip([
      for (final e in readZip(template))
        if (e.name == _plistPath)
          ZipEntry.deflated(e.name, base64.decode(binaryPlistBase64))
        else
          e,
    ]);
    expect(
      () => buildUnsignedIpa(template: binary, spec: spec()),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('binary plist'),
        ),
      ),
    );
  });

  test('local spec without an entry page throws ArgumentError', () {
    expect(
      () => buildUnsignedIpa(
        template: template,
        spec: AppSpec(
          name: 'Local',
          url: '',
          source: AppSource.folder,
          siteFiles: {'style.css': Uint8List(0)},
          color: 0xFF000000,
          fullscreen: false,
          packageId: 'local.html2app',
        ),
      ),
      throwsArgumentError,
    );
  });

  test('empty name / bad package id throw ArgumentError', () {
    expect(
      () => buildUnsignedIpa(template: template, spec: spec(name: '  ')),
      throwsArgumentError,
    );
    expect(
      () => buildUnsignedIpa(template: template, spec: spec(pkg: '1bad')),
      throwsArgumentError,
    );
  });

  test('output reads back with readZip', () {
    final ipa = buildUnsignedIpa(template: template, spec: spec());
    final m = entries(ipa);
    expect(m, contains(_plistPath));
    expect(m, contains(_configPath));
    expect(m['${_appDir}other.txt']!.data, [7, 8, 9]);
  });

  test('buildIpa matches buildUnsignedIpa', () async {
    final s = spec(icon: redPng);
    expect(
      await buildIpa(template: template, spec: s),
      buildUnsignedIpa(template: template, spec: s),
    );
  });
}
