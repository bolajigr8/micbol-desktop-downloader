# Test on a clean Windows (before every release)
**Turn on Windows Sandbox (once):** Start -> "Turn Windows features on or off" -> tick **Windows Sandbox** -> OK -> restart.
It is a throwaway Windows: everything in it is gone when you close it.

1. `bash tool/build_installer.sh`, then double-click `dist/Clean-PC-test.wsb`. A second Windows opens with the files on its desktop.
2. Open the Setup file. Is there a warning? (Files from the internet get the blue one; here maybe not.)
3. Open the app from the last page of the installer. Paste a link, save a video and an MP3, press Play and Open folder.
4. Settings -> "Check now"; About -> "All licences".
5. Close the app; Windows Settings -> Apps -> uninstall it. The saved video must still be there.
6. Unpack the portable zip and open `micbol_downloader.exe` in it.
