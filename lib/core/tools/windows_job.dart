import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

@Native<IntPtr Function(Pointer<Void>, Pointer<Void>)>(symbol: 'CreateJobObjectW')
external int _createJobObject(Pointer<Void> security, Pointer<Void> name);

@Native<Int32 Function(IntPtr, Int32, Pointer<Uint8>, Uint32)>(symbol: 'SetInformationJobObject', isLeaf: true)
external int _setInformationJobObject(int job, int kind, Pointer<Uint8> info, int length);

@Native<IntPtr Function(Uint32, Int32, Uint32)>(symbol: 'OpenProcess')
external int _openProcess(int access, int inherit, int pid);

@Native<Int32 Function(IntPtr, IntPtr)>(symbol: 'AssignProcessToJobObject')
external int _assignProcessToJobObject(int job, int process);

@Native<Int32 Function(IntPtr)>(symbol: 'CloseHandle')
external int _closeHandle(int handle);

/// A Windows "job" that ends its programs when this app ends, even after a crash. Without it a yt-dlp left behind could
/// write into the same unfinished file as the next start of the app.
final int _job = _makeJob();

int _makeJob() {
  final job = _createJobObject(nullptr, nullptr);
  if (job == 0) return 0;
  // JOBOBJECT_EXTENDED_LIMIT_INFORMATION (144 bytes, 64-bit); LimitFlags at 16 = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE.
  final info = Uint8List(144);
  ByteData.sublistView(info).setUint32(16, 0x2000, Endian.little);
  return _setInformationJobObject(job, 9, info.address, info.length) == 0 ? 0 : job;
}

/// Ties [pid] (and what it starts) to this app. False when Windows refused; the download still works.
bool endWithApp(int pid) {
  if (!Platform.isWindows) return false;
  final job = _job;
  if (job == 0) return false;
  final process = _openProcess(0x0100 | 0x0001, 0, pid); // PROCESS_SET_QUOTA | PROCESS_TERMINATE
  if (process == 0) return false;
  final done = _assignProcessToJobObject(job, process) != 0;
  _closeHandle(process);
  return done;
}
