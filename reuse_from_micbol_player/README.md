# Copied from MICBOL Player (commit 35e736b, 2026-12-29)

Pure-Dart downloader logic from `micbol-player/lib/features/downloader/logic/` and its test
`test/features/downloader/downloader_logic_test.dart`. No Flutter imports, no Android code.

Stage D0: move `lib/*.dart` to `lib/core/download/`, the test to `test/core/download/`, change the test's imports from
`package:micbol_player/features/downloader/logic/...` to this app's package, run it green, then delete this folder.
The phone app keeps its own copy; changes here do not flow back automatically.
