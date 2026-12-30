import 'dart:io';

import 'package:path/path.dart' as p;

/// Shows the file in its folder.
Future<void> openFolder(File file) => _explorer(['/select,', file.path]);

/// Opens the file in the person's usual player.
Future<void> playFile(File file) => _explorer([file.path]);

/// Opens a page in the usual browser. Only for the app's own fixed addresses.
Future<void> openPage(String address) => _explorer([address]);

Future<void> _explorer(List<String> args) async {
  final windows = Platform.environment['SystemRoot'] ?? r'C:\Windows';
  try {
    await Process.start(p.join(windows, 'explorer.exe'), args, mode: ProcessStartMode.detached);
  } on ProcessException {
    // Explorer didn't open: the file's name is on the screen.
  }
}
