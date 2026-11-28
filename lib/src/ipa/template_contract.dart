/// Constants shared between the template IPA and the patcher.
const kIpaTemplateBundleId = 'de.devilapi.html2app.template';

/// Path of `config.json` relative to the `.app` directory.
const kIpaConfigRelativePath = 'config.json';

/// Prefix, relative to the `.app` directory, under which a local site's
/// files are stored in the IPA.
const kIpaSiteRelativePrefix = 'site/';

/// Matches an app icon inside the `.app` directory; group 1 is the file name.
final kIpaIconPath = RegExp(
  r'^Payload/[^/]+\.app/(AppIcon(?:60x60@2x|60x60@3x|76x76@2x~ipad|83\.5x83\.5@2x~ipad|1024x1024)\.png)$',
);

/// Icon file name -> pixel size.
const kIpaIconSizes = {
  'AppIcon60x60@2x.png': 120,
  'AppIcon60x60@3x.png': 180,
  'AppIcon76x76@2x~ipad.png': 152,
  'AppIcon83.5x83.5@2x~ipad.png': 167,
  'AppIcon1024x1024.png': 1024,
};
