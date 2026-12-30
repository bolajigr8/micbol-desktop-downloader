import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

@Native<Int32 Function(Pointer<Uint16>, Pointer<Uint64>, Pointer<Void>, Pointer<Void>)>(
  symbol: 'GetDiskFreeSpaceExW',
  isLeaf: true,
)
external int _getDiskFreeSpaceEx(Pointer<Uint16> folder, Pointer<Uint64> free, Pointer<Void> a, Pointer<Void> b);

/// Free bytes for this person on the drive of [folder] (which must exist); null when Windows doesn't say.
int? freeDiskBytes(String folder) {
  if (!Platform.isWindows) return null;
  final path = Uint16List.fromList([...folder.codeUnits, 0]);
  final free = Uint64List(1);
  try {
    return _getDiskFreeSpaceEx(path.address, free.address, nullptr, nullptr) == 0 ? null : free[0];
  } on ArgumentError {
    return null;
  }
}
