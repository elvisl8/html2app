import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../apk_actions.dart';
import '../l10n.dart';
import 'snack.dart';

class ResultPage extends StatelessWidget {
  const ResultPage({
    super.key,
    required this.apk,
    required this.fileName,
    required this.actions,
    this.isIpa = false,
    this.note,
  });

  final Uint8List apk;
  final String fileName;
  final ApkActions actions;

  /// True when the payload is an unsigned IPA instead of an APK: no
  /// Install button, and Save stores it as a generic file.
  final bool isIpa;

  /// Optional note shown under the file name (e.g. the IPA sideload hint).
  final String? note;

  Future<void> _run(BuildContext context, Future<void> Function() body) async {
    try {
      await body();
    } catch (e) {
      if (context.mounted) {
        showSnack(
          context,
          L10n.read(context).t('failed', {'error': '$e'}),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = L10n.of(context);
    final kb = (apk.length / 1024).round();
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.t(isIpa ? 'ipaReady' : 'apkReady')),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.check_circle, size: 64, color: Colors.green),
                const SizedBox(height: 12),
                Text(
                  fileName,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (note != null && note!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(note!, textAlign: TextAlign.center),
                ],
                Text('$kb KB', textAlign: TextAlign.center),
                const SizedBox(height: 24),
                if (actions.canInstall && !isIpa) ...[
                  FilledButton.icon(
                    icon: const Icon(Icons.install_mobile),
                    label: Text(strings.t('install')),
                    onPressed: () => _run(context, () async {
                      final r = await actions.install(apk, fileName);
                      if (r == InstallResult.needsPermission &&
                          context.mounted) {
                        showSnack(context, strings.t('allowInstalls'));
                      }
                    }),
                  ),
                  const SizedBox(height: 8),
                ],
                OutlinedButton.icon(
                  icon: const Icon(Icons.save_alt),
                  label: Text(strings.t('save')),
                  onPressed: () => _run(context, () async {
                    final ok = isIpa
                        ? await actions.saveFile(
                            apk,
                            fileName,
                            mimeType: 'application/octet-stream',
                          )
                        : await actions.save(apk, fileName);
                    if (ok && context.mounted) {
                      showSnack(context, strings.t('saved'));
                    }
                  }),
                ),
                if (actions.canShare) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.share),
                    label: Text(strings.t('share')),
                    onPressed: () =>
                        _run(context, () => actions.share(apk, fileName)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
