import 'package:flutter_test/flutter_test.dart';
import 'package:micbol_downloader/core/tools/open_with_windows.dart';

void main() {
  test('Explorer always gets the name in quotes, also without a space in it', () {
    expect(selectInExplorer(r'C:\Videos\a,b.mp4'), r'/select,"C:\Videos\a,b.mp4"');
    expect(openWithExplorer(r'C:\Videos\a,b.mp4'), r'"C:\Videos\a,b.mp4"');
  });
}
