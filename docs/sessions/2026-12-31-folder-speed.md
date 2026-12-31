# 2026-12-31 - folder question, padding, faster downloads

Michael uses 1.0.0 and asked: choose the folder at every download and remember it; room under the bottom Download button; faster.

## Changed
- `features/settings/save_folder.dart`: asks at Download and at "Download again"; closing the window downloads nothing; the answer is the
  start for the next time. Switch in Settings. Each row keeps its own folder (`saveIn`), also after closing the app.
- Main page: 24 px under the button.
- `core/download/pieces.dart`: YouTube files over 2 MB in pieces, four at once. Refused addresses: read again, the same pieces go on.
  Downloads started by an older app go on in one go.

## Measured (Michael's line, two of their downloads running, 3 alternating rounds, KB/s)
| now | 4 pieces | 8 pieces |
|---|---|---|
| 146, 324, 415 (295) | 772, 338, 763 (624) | 414, 303, 992 (570) |

The Wi-Fi was strong (94%), but 2 of 8 pings were lost.

## Tested
- 151 tests, analyze. Real 1080p video, paused and continued: the picture is byte for byte the same as a normal download, and decodes.

## Later: "do the subtitles really work?"
- YouTube refused the subtitles of both test videos (429, this internet address); the videos were saved. It worked on 2026-12-30.
- TED: written subtitles are inside the file and right. That showed another fault: no sound on TED videos. Fixed, with a test.
- The row now says when a site refused the subtitles, and that History can try again.
- To check again on another day: YouTube subtitles, written and automatic.

## Where we stopped
- Ready installer in `../apps/MICBOL Downloader/`; `tool/build_installer.sh` puts it there (CLAUDE.md rule 11).
- Not tried by Claude: the folder question in the real window and installing the newest file (Michael's app was open).
- Cleaned up 4.6 GB: Claude's test files, `build/`, `.dart_tool/flutter_build`, `windows/flutter/ephemeral`.
- Told Michael: one or two friends may try it; wide sharing after a test on another PC.
