import 'dart:ffi';
import 'dart:io';

/// Shows the file in its folder.
void openFolder(File file) => _explorer(selectInExplorer(file.path));

/// Opens the file in the person's usual player.
void playFile(File file) => _explorer(openWithExplorer(file.path));

/// Opens a page in the usual browser. Only for the app's own fixed addresses.
void openPage(String address) => _explorer(openWithExplorer(address));

/// What Explorer is told. The quotes must always be there: Explorer cuts a name at a comma without them, and
/// `Process.start` only adds them when there is a space (`C:\Videos\a,b.mp4` opened the wrong folder).
String selectInExplorer(String path) => '/select,"$path"';
String openWithExplorer(String what) => '"$what"';

final DynamicLibrary _shell = DynamicLibrary.open('shell32.dll');

final int Function(int, Pointer<Uint16>, Pointer<Uint16>, Pointer<Uint16>, Pointer<Uint16>, int) _shellExecute = _shell
    .lookupFunction<
      IntPtr Function(IntPtr, Pointer<Uint16>, Pointer<Uint16>, Pointer<Uint16>, Pointer<Uint16>, Int32),
      int Function(int, Pointer<Uint16>, Pointer<Uint16>, Pointer<Uint16>, Pointer<Uint16>, int)
    >('ShellExecuteW');

@Native<Pointer<Uint16> Function(Uint32, IntPtr)>(symbol: 'LocalAlloc')
external Pointer<Uint16> _localAlloc(int flags, int bytes);

@Native<Pointer<Void> Function(Pointer<Uint16>)>(symbol: 'LocalFree')
external Pointer<Void> _localFree(Pointer<Uint16> memory);

/// When Explorer doesn't open nothing happens: the file's name is on the screen.
void _explorer(String arguments) {
  if (!Platform.isWindows) return;
  final program = _text('${Platform.environment['SystemRoot'] ?? r'C:\Windows'}\\explorer.exe');
  final args = _text(arguments);
  if (program != nullptr && args != nullptr) _shellExecute(0, nullptr, program, args, nullptr, 1); // SW_SHOWNORMAL
  _localFree(program);
  _localFree(args);
}

/// A copy of [s] that Windows can read; zeroed memory (0x40), so it ends with a 0.
Pointer<Uint16> _text(String s) {
  final units = s.codeUnits;
  final memory = _localAlloc(0x40, (units.length + 1) * 2);
  if (memory != nullptr) memory.asTypedList(units.length).setAll(0, units);
  return memory;
}
