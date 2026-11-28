import 'dart:convert';
import 'dart:typed_data';

import 'package:html2app/src/ipa/template_contract.dart';
import 'package:html2app/src/apk/zip.dart';

const _appDir = 'Payload/Template.app/';

const _plist = '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleIdentifier</key>
	<string>de.devilapi.html2app.template</string>
	<key>CFBundleDisplayName</key>
	<string>Template</string>
	<key>CFBundleName</key>
	<string>Template</string>
	<key>CFBundleShortVersionString</key>
	<string>1.0</string>
</dict>
</plist>
''';

// 8x8 black PNG, embedded so the template bytes do not depend on the
// platform's PNG encoder (package:image's zlib differs VM vs web).
const _iconPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAD0lEQVR4nGNhwAFYhpYEAA7YACES0d1fAAAAAElFTkSuQmCC';

/// Builds a minimal, realistic template IPA in memory (pure Dart, no dart:io).
Uint8List buildMiniTemplateIpa() {
  final icon = base64.decode(_iconPngBase64);
  return writeZip([
    ZipEntry.deflated('${_appDir}Info.plist', Uint8List.fromList(utf8.encode(_plist))),
    ZipEntry.deflated(
      _appDir + kIpaConfigRelativePath,
      Uint8List.fromList(
        utf8.encode(
          '{"url":"","title":"","color":"#000000","fullscreen":false}',
        ),
      ),
    ),
    for (final name in kIpaIconSizes.keys)
      ZipEntry.stored('$_appDir$name', icon),
    ZipEntry.deflated(
      '$_appDir${kIpaSiteRelativePrefix}index.html',
      Uint8List.fromList(utf8.encode('<h1>old</h1>')),
    ),
    // A stale site file, so tests can check old site entries are cleared.
    ZipEntry.deflated(
      '$_appDir${kIpaSiteRelativePrefix}old.txt',
      Uint8List.fromList(utf8.encode('old')),
    ),
    ZipEntry.stored('${_appDir}other.txt', Uint8List.fromList([7, 8, 9])),
  ]);
}
