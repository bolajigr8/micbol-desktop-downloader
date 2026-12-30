/// Asks GitHub which version is the newest. No account, no personal data. No Flutter imports.
library;

import 'dart:async';
import 'dart:io';

const String ytDlpReleases = 'https://github.com/yt-dlp/yt-dlp/releases';
const String appReleases = 'https://github.com/bolajigr8/micbol-desktop-downloader/releases';

/// The version of the newest release, or null when there is none yet. [releases]/latest only answers with the address
/// of the newest version's page, so this costs almost no data. Throws an [IOException] without internet.
Future<String?> latestVersion(String releases) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final request = await client.getUrl(Uri.parse('$releases/latest'));
    request.followRedirects = false;
    final answer = await request.close().timeout(const Duration(seconds: 30));
    final to = answer.headers.value(HttpHeaders.locationHeader) ?? '';
    return RegExp(r'/releases/tag/v?(\d+(?:\.\d+)+)$').firstMatch(to)?.group(1);
  } on TimeoutException {
    throw const SocketException('no answer');
  } finally {
    client.close(force: true);
  }
}

/// Is version [a] newer than [b]? ("2026.12.12" and "0.10.0" are compared number by number.)
bool isNewer(String a, String b) {
  List<int> parts(String v) => [for (final n in v.split('.')) int.tryParse(n) ?? 0];
  final x = parts(a);
  final y = parts(b);
  for (var i = 0; i < x.length || i < y.length; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d > 0;
  }
  return false;
}
