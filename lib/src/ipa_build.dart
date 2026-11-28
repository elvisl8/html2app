import 'package:flutter/foundation.dart';

import 'apk/app_spec.dart';
import 'ipa/ipa_builder.dart';

/// Everything the build isolate needs, sent through [compute] as one message.
class _BuildJob {
  const _BuildJob(this.template, this.spec);
  final Uint8List template;
  final AppSpec spec;
}

Uint8List _buildInIsolate(_BuildJob job) =>
    buildUnsignedIpa(template: job.template, spec: job.spec);

/// Builds the unsigned IPA for [spec] without blocking the UI for long.
///
/// Native platforms build in a background isolate. The web has none
/// ([compute] runs inline), so there the patching runs inline. An IPA is
/// never signed here: the ZIP patching is cheap either way.
Future<Uint8List> buildIpa({
  required Uint8List template,
  required AppSpec spec,
}) async {
  if (!kIsWeb) return compute(_buildInIsolate, _BuildJob(template, spec));
  return buildUnsignedIpa(template: template, spec: spec);
}
