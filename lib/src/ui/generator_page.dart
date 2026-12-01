import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../apk/app_options.dart';
import '../apk/app_spec.dart';
import '../apk/signing_key.dart';
import '../apk_actions.dart';
import '../apk_build.dart';
import '../icon_loader.dart';
import '../ipa_build.dart';
import '../l10n.dart';
import '../saved_apps.dart';
import '../site_files.dart';
import '../site_picker.dart';
import 'advanced_settings_page.dart';
import 'app_preview.dart';
import 'dialogs.dart';
import 'key_page.dart';
import 'my_apps_page.dart';
import 'result_page.dart';
import 'snack.dart';

const _credit = 'Made by elvisl8 with <3';
// Release version shown in the About dialog; keep in sync with pubspec.yaml
// and bump it when Elvis releases a new version.
const _appVersion = '1.0.2';
const _repoUrl = 'https://github.com/elvisl8/html2app';
const _defaultColor = Color(0xFF2196F3);

/// An image file picked by the user.
typedef PickedImage = ({Uint8List bytes, String name});

Future<Uint8List> _loadTemplate() async =>
    (await rootBundle.load('assets/template.apk')).buffer.asUint8List();

Future<Uint8List> _loadTemplateIpa() async =>
    (await rootBundle.load('assets/template.ipa')).buffer.asUint8List();

Future<PickedImage?> _pickImageFile() async {
  final file = await FilePicker.pickFile(type: FileType.image);
  if (file == null) return null;
  return (bytes: await file.readAsBytes(), name: file.name);
}

/// App name with characters outside `[A-Za-z0-9 _-]` removed, plus `.apk`.
String apkFileName(String name) {
  final clean = name.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim();
  return '${clean.isEmpty ? 'app' : clean}.apk';
}

/// App name with characters outside `[A-Za-z0-9 _-]` removed, plus `.ipa`.
String ipaFileName(String name) {
  final clean = name.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim();
  return '${clean.isEmpty ? 'app' : clean}.ipa';
}

class GeneratorPage extends StatefulWidget {
  const GeneratorPage({
    super.key,
    required this.actions,
    required this.loadKey,
    required this.replaceKey,
    required this.savedApps,
    this.initial,
    this.loadTemplate = _loadTemplate,
    this.loadTemplateIpa = _loadTemplateIpa,
    this.pickIcon = _pickImageFile,
    this.pickFolder = pickSiteFolder,
    this.pickHtmlFile = pickSingleHtmlFile,
    this.showWebKeyNotice = kIsWeb,
  });

  final ApkActions actions;
  final Future<SigningKey> Function() loadKey;
  final Future<void> Function(SigningKey) replaceKey;
  final SavedAppsStore savedApps;

  /// A remembered app to prefill the form with.
  final SavedApp? initial;
  final Future<Uint8List> Function() loadTemplate;

  /// The unsigned iOS template, patched by [buildIpa].
  final Future<Uint8List> Function() loadTemplateIpa;

  /// Lets the user choose an icon image; null if cancelled.
  final Future<PickedImage?> Function() pickIcon;

  /// Lets the user choose a site folder; null if cancelled.
  final Future<PickedSite?> Function() pickFolder;

  /// Lets the user choose a single HTML file; null if cancelled.
  final Future<PickedSite?> Function() pickHtmlFile;

  /// Whether to warn that the signing key lives in browser storage.
  final bool showWebKeyNotice;

  @override
  State<GeneratorPage> createState() => _GeneratorPageState();
}

class _GeneratorPageState extends State<GeneratorPage> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  Color _color = _defaultColor;
  bool _fullscreen = false;
  AppOptions _options = const AppOptions();
  AppSource _source = AppSource.url;

  /// The picked local site (folder or single file), if any.
  PickedSite? _site;

  /// l10n key of the current site problem, if any.
  String? _siteError;

  /// The icon source: a square PNG from [loadIcon], or null for the default.
  Uint8List? _icon;
  String? _iconName;

  /// Whether [_icon] came from a saved app rather than a picked file, so the
  /// subtitle can show a localised "saved icon" label instead of a file name.
  bool _savedIcon = false;
  String? _iconError;
  String? _manualPackage;
  String? _progress;

  /// True while an IPA (rather than an APK) build is running, so the
  /// progress label lands on the right button.
  bool _buildingIpa = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null) _fill(initial);
  }

  /// Fills the form from [app]; its package id is kept even if the source
  /// changes. Local files are not stored with a saved app; pick them again.
  void _fill(SavedApp app) {
    _name.text = app.name;
    _url.text = app.url;
    _source = app.source;
    _site = null;
    _siteError = null;
    _color = Color(app.color);
    _fullscreen = app.fullscreen;
    _options = app.options;
    _icon = app.icon;
    _iconName = null;
    _savedIcon = app.icon != null;
    _iconError = null;
    _manualPackage = app.packageId;
  }

  /// Back to an empty form with the package derived from the source again.
  void _reset() {
    _name.clear();
    _url.clear();
    _source = AppSource.url;
    _site = null;
    _siteError = null;
    _color = _defaultColor;
    _fullscreen = false;
    _options = const AppOptions();
    _icon = null;
    _iconName = null;
    _savedIcon = false;
    _iconError = null;
    _manualPackage = null;
  }

  Future<void> _openMyApps() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => MyAppsPage(
          store: widget.savedApps,
          onOpen: (app) {
            Navigator.of(ctx).pop();
            setState(() => _fill(app));
          },
        ),
      ),
    );
  }

  Future<void> _openAdvanced() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => AdvancedSettingsPage(
        initial: _options,
        fullscreen: _fullscreen,
        onChanged: (options) => setState(() => _options = options),
      ),
    ),
  );

  Future<void> _openKeyPage() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => KeyPage(
        loadKey: widget.loadKey,
        replaceKey: widget.replaceKey,
        actions: widget.actions,
      ),
    ),
  );

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    super.dispose();
  }

  String? get _normalizedUrl {
    try {
      return normalizeUrl(_url.text);
    } on FormatException {
      return null;
    }
  }

  String? get _urlError {
    if (_url.text.trim().isEmpty) return null;
    try {
      normalizeUrl(_url.text);
      return null;
    } on FormatException catch (e) {
      return L10n.read(context).urlError(e.message);
    }
  }

  String? get _packageId {
    if (_manualPackage != null) return _manualPackage;
    if (_source == AppSource.url) {
      final u = _normalizedUrl;
      return u == null ? null : packageIdFromUrl(u);
    }
    final name = _name.text.trim();
    return name.isEmpty ? null : packageIdFromName(name);
  }

  bool get _valid {
    if (_name.text.trim().isEmpty) return false;
    if (_packageId == null || !isValidPackageId(_packageId!)) return false;
    if (_source == AppSource.url) return _normalizedUrl != null;
    return _site != null && siteEntry(_site!.files) != null;
  }

  Future<void> _pickColor() async {
    final picked = await showDialog<Color>(
      context: context,
      builder: (_) => ColorDialog(initial: _color),
    );
    if (picked != null) setState(() => _color = picked);
  }

  Future<void> _pickIcon() async {
    try {
      final picked = await widget.pickIcon();
      if (picked == null) return;
      final icon = await loadIcon(picked.bytes);
      if (!mounted) return;
      setState(() {
        _icon = icon;
        _iconName = picked.name;
        _savedIcon = false;
        _iconError = null;
      });
    } on FormatException catch (e) {
      if (mounted) {
        setState(() => _iconError = L10n.read(context).imageError(e.message));
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _iconError = L10n.read(
            context,
          ).t('couldNotOpenImage', {'error': '$e'}),
        );
      }
    }
  }

  Future<void> _pickFolder() async {
    final picked = await widget.pickFolder();
    if (picked == null || !mounted) return;
    setState(() {
      _site = picked;
      _siteError = siteEntry(picked.files) == null ? 'noIndexHtml' : null;
    });
  }

  Future<void> _pickHtmlFile() async {
    final picked = await widget.pickHtmlFile();
    if (picked == null || !mounted) return;
    setState(() {
      _site = picked;
      _siteError = null;
    });
  }

  /// Subtitle of the folder/single-file tile.
  String _siteSubtitle(AppStrings strings) {
    if (_siteError != null) return strings.t(_siteError!);
    final site = _site;
    if (site == null) {
      return strings.t(
        _source == AppSource.folder ? 'folderHint' : 'singleFileHint',
      );
    }
    return strings.t('siteSummary', {
      'label': site.label,
      'count': '${site.files.length}',
      'size': formatBytes(siteTotalSize(site.files)),
    });
  }

  Future<void> _editPackage() async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => PackageDialog(initial: _packageId ?? ''),
    );
    if (result != null) setState(() => _manualPackage = result);
  }

  void _showError(String message) {
    if (mounted) showSnack(context, message);
  }

  /// The [AppSpec] for the current form. Only call when [_valid].
  AppSpec _buildSpec(String name) => AppSpec(
    name: name,
    url: _source == AppSource.url ? _normalizedUrl! : '',
    source: _source,
    siteFiles: _source == AppSource.url ? null : _site!.files,
    entry: _source == AppSource.url ? 'index.html' : siteEntry(_site!.files)!,
    color: _color.toARGB32(),
    fullscreen: _fullscreen,
    packageId: _packageId!,
    icon: _icon,
    options: _options,
  );

  /// Remembers the generated app in My apps. A failed save must not keep
  /// the built file from the user.
  Future<void> _saveApp(AppStrings strings, AppSpec spec) async {
    try {
      // _icon is already the 192 px square the saved app keeps.
      await widget.savedApps.upsert(SavedApp.fromSpec(spec, icon192: _icon));
    } catch (e) {
      _showError(strings.t('couldNotSaveApp', {'error': '$e'}));
    }
  }

  Future<void> _generateApk() async {
    // Taken before any await: BuildContext must not be used across async
    // gaps (use_build_context_synchronously), so all strings below reuse
    // this snapshot. The language button is disabled while generating, so
    // the language cannot change mid-build.
    final strings = L10n.read(context);
    final name = _name.text.trim();
    final spec = _buildSpec(name);
    try {
      setState(() {
        _progress = strings.t('preparing');
        _buildingIpa = false;
      });
      final key = await widget.loadKey();
      final template = await widget.loadTemplate();
      if (mounted) {
        setState(() => _progress = strings.t('buildingApk'));
      }
      final apk = await buildSignedApk(
        template: template,
        spec: spec,
        key: key,
      );
      await _saveApp(strings, spec);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ResultPage(
            apk: apk,
            fileName: apkFileName(name),
            actions: widget.actions,
          ),
        ),
      );
    } catch (e) {
      _showError(strings.t('couldNotBuildApk', {'error': '$e'}));
    } finally {
      if (mounted) {
        setState(() {
          _progress = null;
          _buildingIpa = false;
        });
      }
    }
  }

  /// Like [_generateApk] but patches the iOS template into an unsigned IPA.
  /// No signing key is involved: iOS cannot self-sign in the browser the
  /// way Android can, so the IPA must be sideloaded with the user's own
  /// Apple ID (see [ResultPage]).
  Future<void> _generateIpa() async {
    final strings = L10n.read(context);
    final name = _name.text.trim();
    final spec = _buildSpec(name);
    try {
      setState(() {
        _progress = strings.t('preparing');
        _buildingIpa = true;
      });
      final template = await widget.loadTemplateIpa();
      if (mounted) {
        setState(() => _progress = strings.t('buildingIpa'));
      }
      final ipa = await buildIpa(template: template, spec: spec);
      await _saveApp(strings, spec);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ResultPage(
            apk: ipa,
            fileName: ipaFileName(name),
            actions: widget.actions,
            isIpa: true,
            note: strings.t('ipaUnsignedNote'),
          ),
        ),
      );
    } catch (e) {
      _showError(strings.t('couldNotBuildIpa', {'error': '$e'}));
    } finally {
      if (mounted) {
        setState(() {
          _progress = null;
          _buildingIpa = false;
        });
      }
    }
  }

  /// Label of a generate button, or the progress row while that build runs.
  Widget _generateChild(String label, {required bool showProgress}) {
    if (!showProgress) return Text(label);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 12),
        Flexible(child: Text(_progress!)),
      ],
    );
  }

  void _about() {
    final strings = L10n.read(context);
    showAboutDialog(
      context: context,
      applicationName: 'html2app',
      applicationVersion: _appVersion,
      applicationLegalese: '$_credit\n$_repoUrl',
      children: [
        const SizedBox(height: 16),
        OutlinedButton.icon(
          key: const Key('open-github'),
          icon: const Icon(Icons.open_in_new),
          label: Text(strings.t('openOnGitHub')),
          onPressed: _openRepo,
        ),
      ],
    );
  }

  Future<void> _openRepo() async {
    final strings = L10n.read(context);
    try {
      final ok = await launchUrl(
        Uri.parse(_repoUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!ok) _showError(strings.t('couldNotOpenUrl', {'url': _repoUrl}));
    } catch (e) {
      _showError(
        strings.t('couldNotOpenUrlError', {'url': _repoUrl, 'error': '$e'}),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = L10n.of(context);
    final busy = _progress != null;
    final pkg = _packageId;
    return Scaffold(
      appBar: AppBar(
        title: const Text('html2app'),
        actions: [
          PopupMenuButton<AppLanguage>(
            tooltip: strings.t('switchLanguage'),
            enabled: !busy,
            onSelected: (language) => L10n.setLanguage(context, language),
            itemBuilder: (context) => [
              for (final language in AppLanguage.values)
                CheckedPopupMenuItem<AppLanguage>(
                  value: language,
                  checked: language == strings.language,
                  child: Text(language.nativeName),
                ),
            ],
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.language),
                const SizedBox(width: 4),
                Text(strings.language.nativeName),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: strings.t('newApp'),
            onPressed: busy ? null : () => setState(_reset),
          ),
          IconButton(
            icon: const Icon(Icons.apps),
            tooltip: strings.t('myApps'),
            onPressed: busy ? null : _openMyApps,
          ),
          IconButton(
            icon: const Icon(Icons.key),
            tooltip: strings.t('signingKey'),
            onPressed: busy ? null : _openKeyPage,
          ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: strings.t('about'),
            onPressed: _about,
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 760;
          final preview = AppPreview(
            name: _name.text,
            url: _normalizedUrl,
            color: _color,
            fullscreen: _fullscreen,
            icon: _icon,
            options: _options,
            label: _source == AppSource.url ? null : _site?.label,
          );
          final form = ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.showWebKeyNotice) ...[
                Card(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(strings.t('webKeyNotice')),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              TextField(
                key: const Key('name-field'),
                controller: _name,
                maxLength: 50,
                enabled: !busy,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: strings.t('appName')),
              ),
              Text(
                strings.t('source'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              SegmentedButton<AppSource>(
                key: const Key('source-switch'),
                segments: [
                  ButtonSegment(
                    value: AppSource.url,
                    label: Text(strings.t('sourceUrl')),
                  ),
                  ButtonSegment(
                    value: AppSource.folder,
                    label: Text(strings.t('sourceFolder')),
                  ),
                  ButtonSegment(
                    value: AppSource.singleFile,
                    label: Text(strings.t('sourceSingleFile')),
                  ),
                ],
                selected: {_source},
                onSelectionChanged: busy
                    ? null
                    : (selected) => setState(() => _source = selected.first),
              ),
              const SizedBox(height: 8),
              if (_source == AppSource.url)
                TextField(
                  key: const Key('url-field'),
                  controller: _url,
                  enabled: !busy,
                  keyboardType: TextInputType.url,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: strings.t('websiteUrl'),
                    errorText: _urlError,
                  ),
                )
              else
                ListTile(
                  key: Key(
                    _source == AppSource.folder
                        ? 'pick-folder'
                        : 'pick-html-file',
                  ),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    strings.t(
                      _source == AppSource.folder
                          ? 'sourceFolder'
                          : 'sourceSingleFile',
                    ),
                  ),
                  subtitle: Text(
                    _siteSubtitle(strings),
                    style: _siteError != null
                        ? TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          )
                        : null,
                  ),
                  trailing: Icon(
                    _source == AppSource.folder
                        ? Icons.folder_open
                        : Icons.description_outlined,
                  ),
                  enabled: !busy,
                  onTap: _source == AppSource.folder
                      ? _pickFolder
                      : _pickHtmlFile,
                ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(strings.t('color')),
                trailing: CircleAvatar(backgroundColor: _color, radius: 14),
                enabled: !busy,
                onTap: _pickColor,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(strings.t('icon')),
                subtitle: Text(
                  _iconError ??
                      _iconName ??
                      (_savedIcon
                          ? strings.t('savedIcon')
                          : strings.t('defaultIcon')),
                ),
                trailing: _icon == null
                    ? const Icon(Icons.image_outlined)
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.memory(
                          _icon!,
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                        ),
                      ),
                enabled: !busy,
                onTap: _pickIcon,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(strings.t('fullscreen')),
                subtitle: Text(strings.t('hideTitleBar')),
                value: _fullscreen,
                onChanged: busy ? null : (v) => setState(() => _fullscreen = v),
              ),
              ListTile(
                key: const Key('package-tile'),
                contentPadding: EdgeInsets.zero,
                title: Text(
                  strings.t('packageTapToChange', {'package': pkg ?? '—'}),
                ),
                enabled: !busy,
                onTap: _editPackage,
              ),
              ListTile(
                key: const Key('advanced-settings'),
                contentPadding: EdgeInsets.zero,
                title: Text(strings.t('advancedSettings')),
                subtitle: Text(strings.t('advancedSettingsSubtitle')),
                trailing: const Icon(Icons.chevron_right),
                enabled: !busy,
                onTap: _openAdvanced,
              ),
              const SizedBox(height: 24),
              FilledButton(
                key: const Key('generate'),
                onPressed: _valid && !busy ? _generateApk : null,
                child: _generateChild(
                  strings.t('generateApk'),
                  showProgress: busy && !_buildingIpa,
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                key: const Key('generate-ipa'),
                onPressed: _valid && !busy ? _generateIpa : null,
                child: _generateChild(
                  strings.t('generateIpa'),
                  showProgress: busy && _buildingIpa,
                ),
              ),
              if (!wide) ...[
                const SizedBox(height: 24),
                Text(
                  strings.t('preview'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 12),
                preview,
              ],
            ],
          );
          if (!wide) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: form,
              ),
            );
          }
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: form,
                ),
              ),
              const SizedBox(width: 8),
              SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: preview,
              ),
            ],
          );
        },
      ),
    );
  }
}
