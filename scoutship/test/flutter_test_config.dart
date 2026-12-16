import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the app's real fonts for every test.
///
/// By default Flutter's test environment renders text with the "Ahem" font,
/// which draws every character as a filled square. That is deterministic,
/// but it is a bad stand-in for the real typography: Ahem is far wider than
/// Figtree and Bricolage Grotesque, so golden images would show boxes and
/// the layout measurements would be wrong.
///
/// Loading the bundled font files here means the golden images show the
/// same glyphs a person sees in the app, on every platform, with no
/// machine-specific fonts involved.
///
/// Two SDK fonts are loaded as well: Material Icons, so icons are glyphs
/// rather than boxes, and Roboto under the name `monospace`, because the app
/// asks the platform for a monospace face for reference ids and the test
/// environment has none. Roboto is not monospace; it is a stand-in that
/// renders real digits, which is what a golden needs to show.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUpAll(() async {
    await _loadAssets('BricolageGrotesque', const [
      'assets/fonts/BricolageGrotesque-SemiBold.ttf',
      'assets/fonts/BricolageGrotesque-Bold.ttf',
    ]);

    await _loadAssets('Figtree', const [
      'assets/fonts/Figtree-Regular.ttf',
      'assets/fonts/Figtree-Medium.ttf',
      'assets/fonts/Figtree-SemiBold.ttf',
      'assets/fonts/Figtree-Bold.ttf',
    ]);

    await _loadSdkFont('MaterialIcons', 'materialicons-regular.otf');
    await _loadSdkFont('monospace', 'roboto-regular.ttf');
  });

  await testMain();
}

/// Loads every asset in [paths] as one family.
Future<void> _loadAssets(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    loader.addFont(rootBundle.load(path));
  }
  await loader.load();
}

/// Loads one font file from the Flutter SDK's font cache.
///
/// A missing SDK font is not a test failure: the suite still runs, the
/// affected glyphs just render as boxes. Failing here would break every
/// test on a machine whose SDK layout differs from the one this was written
/// on.
Future<void> _loadSdkFont(String family, String fileName) async {
  final file = _findSdkFont(fileName);
  if (file == null) {
    // ignore: avoid_print
    print(
      'Flutter SDK font $fileName not found; '
      'some glyphs will render as boxes in golden images.',
    );
    return;
  }

  final bytes = await file.readAsBytes();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

/// The SDK font file [fileName], or null when it cannot be located.
File? _findSdkFont(String fileName) {
  for (final root in _flutterRootCandidates()) {
    final file = File(
      [
        root,
        'bin',
        'cache',
        'artifacts',
        'material_fonts',
        fileName,
      ].join(Platform.pathSeparator),
    );
    if (file.existsSync()) return file;
  }
  return null;
}

/// Where the Flutter SDK might be, most reliable first.
Iterable<String> _flutterRootCandidates() sync* {
  final fromEnvironment = Platform.environment['FLUTTER_ROOT'];
  if (fromEnvironment != null && fromEnvironment.isNotEmpty) {
    yield fromEnvironment;
  }

  // The test runner is <root>/bin/cache/artifacts/engine/<platform>/
  // flutter_tester[.exe], so the root is five directories up.
  var directory = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 5 && directory.parent.path != directory.path; i++) {
    directory = directory.parent;
  }
  yield directory.path;
}
