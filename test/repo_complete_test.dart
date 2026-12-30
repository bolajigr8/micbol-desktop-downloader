import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Once .gitignore hid lib/core/tools/, so the code on GitHub could not be built (2026-12-30).
void main() {
  test('git ignores none of our own code', () async {
    final result = await Process.run('git', [
      'ls-files',
      '--others',
      '--ignored',
      '--exclude-standard',
      'lib',
      'test',
      'integration_test',
      'tool/*.dart',
      'tool/*.sh',
    ]);
    expect(result.exitCode, 0);
    expect('${result.stdout}'.trim(), isEmpty);
  });
}
