import 'dart:convert';
import 'dart:typed_data';

import '../apk/app_spec.dart';
import '../apk/icons.dart';
import '../apk/zip.dart';
import '../site_files.dart';
import 'template_contract.dart';

/// Matches the `.app` directory inside `Payload/`; group 0 is the directory
/// prefix, e.g. `Payload/TemplateApp.app/`.
final _appDir = RegExp(r'^Payload/[^/]+\.app/');

/// iOS bundle ids reject `_`: Sideloadly/AltStore fail for ids like
/// `my_site.html2app`. Convert underscores to dashes for iOS only; the
/// Android package id keeps its underscores.
String bundleIdFromPackageId(String packageId) =>
    packageId.replaceAll('_', '-');

/// `CFBundleShortVersionString` must be a dotted number (`1.2.3`); anything
/// else (e.g. `beta 3`) makes installers reject the IPA. Fall back to `1.0`.
String bundleVersionFromVersionName(String versionName) {
  final version = versionName.trim();
  if (version.isEmpty) return '1.0';
  return RegExp(r'^\d+(\.\d+){0,2}$').hasMatch(version) ? version : '1.0';
}

/// Patches [template] for [spec] and returns an unsigned IPA.
///
/// No signing is done here: the output is the patched, unsigned ZIP.
///
/// Throws [ArgumentError] for an empty name, an invalid package id, or a
/// non-URL source without an entry page, and [FormatException] if the
/// template has no `.app`, no `Info.plist`, a `Info.plist` key that is
/// being patched is missing, or `Info.plist` is a binary plist (the
/// template build converts it to XML; see `scripts/build_template_ipa.sh`).
Uint8List buildUnsignedIpa({
  required Uint8List template,
  required AppSpec spec,
}) {
  final name = spec.name.trim();
  if (name.isEmpty) throw ArgumentError.value(spec.name, 'name', 'is empty');
  if (!isValidPackageId(spec.packageId)) {
    throw ArgumentError.value(spec.packageId, 'packageId', 'invalid');
  }
  if (spec.source != AppSource.url) {
    final site = spec.siteFiles;
    if (site == null || site.isEmpty || siteEntry(site) != spec.entry) {
      throw ArgumentError.value(
        spec.siteFiles,
        'siteFiles',
        'has no entry page',
      );
    }
  }

  final entries = readZip(template);
  final appDirMatch = entries
      .map((e) => _appDir.firstMatch(e.name))
      .firstWhere((m) => m != null, orElse: () => null);
  if (appDirMatch == null) {
    throw const FormatException('Template has no .app');
  }
  final appDir = appDirMatch.group(0)!;

  // Defensive: drop any signature residue. The template should be
  // unsigned, so this is normally a no-op.
  entries.removeWhere(
    (e) =>
        e.name.startsWith('${appDir}_CodeSignature/') ||
        e.name == '${appDir}embedded.mobileprovision',
  );

  int indexOf(String n) => entries.indexWhere((e) => e.name == n);

  final plistPath = '${appDir}Info.plist';
  final pi = indexOf(plistPath);
  if (pi < 0) throw const FormatException('Template has no Info.plist');
  final plist = entries[pi];
  final plistBytes = plist.data;
  if (_isBinaryPlist(plistBytes)) {
    throw const FormatException(
      'Info.plist is a binary plist; rebuild the template with '
      'plutil -convert xml1 (see scripts/build_template_ipa.sh)',
    );
  }
  final version = spec.options.versionName.trim();
  final patched = _replacePlistStrings(utf8.decode(plistBytes), {
    'CFBundleIdentifier': bundleIdFromPackageId(spec.packageId),
    'CFBundleDisplayName': name,
    'CFBundleName': name,
    if (version.isNotEmpty)
      'CFBundleShortVersionString': bundleVersionFromVersionName(version),
  });
  entries[pi] = plist.method == 0
      ? ZipEntry.stored(plist.name, patched)
      : ZipEntry.deflated(plist.name, patched);

  final configPath = appDir + kIpaConfigRelativePath;
  final config = ZipEntry.deflated(
    configPath,
    Uint8List.fromList(utf8.encode(spec.configJson())),
  );
  final ci = indexOf(configPath);
  ci < 0 ? entries.add(config) : entries[ci] = config;

  final site = spec.siteFiles;
  if (site != null && site.isNotEmpty) {
    final sitePrefix = appDir + kIpaSiteRelativePrefix;
    entries.removeWhere((e) => e.name.startsWith(sitePrefix));
    for (final MapEntry(key: path, value: bytes) in site.entries) {
      entries.add(ZipEntry.deflated(sitePrefix + path, bytes));
    }
  }

  final icon = spec.icon;
  if (icon != null) {
    final paths = entries.map((e) => e.name).where(kIpaIconPath.hasMatch).toList();
    for (final p in paths) {
      final fileName = kIpaIconPath.firstMatch(p)!.group(1)!;
      entries[indexOf(p)] = ZipEntry.stored(
        p,
        squarePng(icon, kIpaIconSizes[fileName]!),
      );
    }
  }

  return writeZip(entries);
}

/// `bplist00` magic at the start of a binary property list.
bool _isBinaryPlist(Uint8List bytes) =>
    bytes.length >= 8 &&
    bytes[0] == 0x62 && // b
    bytes[1] == 0x70 && // p
    bytes[2] == 0x6c && // l
    bytes[3] == 0x69 && // i
    bytes[4] == 0x73 && // s
    bytes[5] == 0x74 && // t
    bytes[6] == 0x30 && // 0
    bytes[7] == 0x30; // 0

/// Replaces the `<string>` value following each `<key>` in [plist].
/// Throws [FormatException] if a key is missing.
Uint8List _replacePlistStrings(String plist, Map<String, String> values) {
  var out = plist;
  for (final MapEntry(key: key, value: value) in values.entries) {
    final pattern = RegExp(
      '(<key>${RegExp.escape(key)}</key>\\s*<string>)[^<]*(</string>)',
    );
    if (!pattern.hasMatch(out)) {
      throw FormatException('Info.plist has no $key');
    }
    out = out.replaceFirstMapped(
      pattern,
      (m) => '${m.group(1)}${_xmlEscape(value)}${m.group(2)}',
    );
  }
  return Uint8List.fromList(utf8.encode(out));
}

String _xmlEscape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');
