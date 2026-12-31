import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:micbol_downloader/core/download/command_builder.dart';
import 'package:micbol_downloader/core/download/download_choice.dart';
import 'package:micbol_downloader/core/download/failure.dart';
import 'package:micbol_downloader/core/download/media_info.dart';
import 'package:micbol_downloader/core/download/save_options.dart';
import 'package:micbol_downloader/core/download/sites.dart';

Map<String, Object?> video(String id, int w, int h, String codec, int mb, {String protocol = 'https', Object? tbr}) => {
  'format_id': id,
  'width': w,
  'height': h,
  'vcodec': codec,
  'acodec': 'none',
  'protocol': protocol,
  'filesize': mb * 1000000,
  'tbr': tbr ?? mb * 10,
};

Map<String, Object?> sound(String id, String codec, int mb, {int channels = 2, int language = -1}) => {
  'format_id': id,
  'vcodec': 'none',
  'acodec': codec,
  'protocol': 'https',
  'filesize': mb * 1000000,
  'abr': mb * 13,
  'audio_channels': channels,
  'language_preference': language,
};

MediaInfo info(List<Map<String, Object?>> formats) =>
    MediaInfo.fromJson({'title': 'T', 'duration': 600, 'formats': formats});

/// Like the real YouTube test video.
final youtube = info([
  sound('140-drc', 'mp4a.40.2', 10),
  sound('140', 'mp4a.40.2', 10),
  sound('251', 'opus', 10),
  sound('258', 'mp4a.40.2', 30, channels: 6),
  video('160', 256, 144, 'avc1.4D400C', 4),
  video('134', 640, 360, 'avc1.4D401E', 19),
  video('396', 640, 360, 'av01.0.01M.08', 15),
  video('299', 1920, 1080, 'avc1.64002A', 282),
  video('303', 1920, 1080, 'vp9', 260),
  video('399', 1920, 1080, 'av01.0.09M.08', 135),
  video('312', 1920, 1080, 'avc1.64002A', 1, protocol: 'm3u8_native', tbr: 9999),
  video('401', 3840, 2160, 'av01.0.13M.08', 701),
]);

void main() {
  test('Fast takes the smallest good file; the size is picture + sound', () {
    final options = saveOptions(youtube, playsEverywhere: false);
    expect(options.map((o) => o.label), ['4K', '1080p', '360p', 'Sound only (M4A)', 'Sound only (MP3)']);
    expect(options[1].formats, '399+140');
    expect(options[1].fileBytes, 145000000);
    expect(options[3].formats, '140');
    expect(options[3].fileBytes, 10000000);
    expect(options[4].fileBytes, 14400000);
    expect(options[4].downloadBytes, 10000000);
  });

  test('VP9 with AAC goes into an MP4; unknown kinds are left to yt-dlp', () {
    final aac = sound('140', 'mp4a.40.2', 10);
    expect(saveOptions(info([aac, video('v', 640, 360, 'vp9', 5)]), playsEverywhere: false).first.mp4, isTrue);
    expect(saveOptions(info([aac, video('v', 640, 360, 'vp8', 5)]), playsEverywhere: false).first.mp4, isFalse);
    expect(
      saveOptions(info([sound('251', 'opus', 9), video('v', 640, 360, 'vp9', 5)]), playsEverywhere: false).first.mp4,
      isFalse,
    );
  });

  test('a real YouTube answer (light route, 2026-12-30)', () {
    final real = MediaInfo.tryParse(File('test/fixtures/youtube_light_route.json').readAsStringSync())!;
    List<String?> ids(bool everywhere) => [for (final o in saveOptions(real, playsEverywhere: everywhere)) o.formats];
    expect(ids(false), ['401+140', '400+140', '399+140', '398+140', '397+140', '396+140', '395+140', '140', '140']);
    expect(ids(true), ['299+140', '298+140', '135+140', '134+140', '133+140', '140', '140']);
    expect(saveOptions(real, playsEverywhere: false).every((o) => o.fileBytes != null), isTrue);
  });

  test('Plays everywhere is H.264 only; sizes without it are not offered', () {
    final options = saveOptions(youtube, playsEverywhere: true).where((o) => !o.isAudio).toList();
    expect(options.map((o) => o.formats), ['299+140', '134+140']);
    expect(options.first.choice.phoneFriendly, isTrue);
  });

  test('the original language wins over a dubbed sound track', () {
    final i = info([sound('140-0', 'mp4a.40.2', 12), sound('140-1', 'mp4a.40.2', 10, language: 10)]);
    expect(bestSound(i.formats)!.id, '140-1');
  });

  test('little information (YouTube streams without rates): the later, better sound', () {
    Map<String, Object?> stream(String id) => {'format_id': id, 'vcodec': 'none', 'protocol': 'm3u8_native'};
    expect(bestSound(info([stream('233'), stream('234')]).formats)!.id, '234');
  });

  test('a poor copy of the same kind is not taken just because it is small', () {
    final i = info([video('low', 1080, 1920, 'avc1', 2), video('good', 1080, 1920, 'avc1', 9)]);
    final o = saveOptions(i, playsEverywhere: false);
    expect(o.first.formats, 'good');
    expect(o.first.label, '1080p');
  });

  test('HEVC (paid add-on on Windows) only when there is nothing else', () {
    final both = info([video('a', 1280, 720, 'avc1', 20), video('b', 1280, 720, 'hvc1', 9)]);
    expect(saveOptions(both, playsEverywhere: false).first.formats, 'a');
    expect(saveOptions(info([video('b', 1280, 720, 'hvc1', 9)]), playsEverywhere: false).first.formats, 'b');
  });

  test('sites with little information still get choices', () {
    final options = saveOptions(info([]), playsEverywhere: false);
    expect(options.map((o) => o.label), ['Video', 'Sound only (M4A)', 'Sound only (MP3)']);
    expect(options.first.formats, isNull);
    // A site with ready-made videos only: the sound comes from the smallest one.
    final ready = info([
      {...video('sd', 640, 360, '', 5), 'acodec': null},
      {...video('hd', 1280, 720, '', 20), 'acodec': null},
    ]);
    final o = saveOptions(ready, playsEverywhere: true);
    expect(o.map((x) => x.formats), ['hd', 'sd', 'sd', 'sd']);
  });

  test('a file the site says nothing about is never taken for the sound (TED)', () {
    Map<String, Object?> plain(String id, String protocol, {String ext = 'mp4', String? codec}) => {
      'format_id': id,
      'protocol': protocol,
      'ext': ext,
      'vcodec': codec,
      'tbr': 1200,
    };
    final ted = info([
      plain('sound', 'm3u8_native', codec: 'none'),
      plain('ready', 'https'),
      video('v360', 640, 360, 'avc1', 20, protocol: 'm3u8_native'),
    ]);
    final options = saveOptions(ted, playsEverywhere: false);
    expect(options.map((o) => o.formats), ['v360+sound', 'sound', 'sound']);
    expect(options.first.mp4, isTrue);
    // Only such a file: a video, not only sound.
    expect(saveOptions(info([plain('ready', 'https')]), playsEverywhere: false).first.label, 'Video');
    expect(saveOptions(info([plain('song', 'https', ext: 'mp3')]), playsEverywhere: false).first.isAudio, isTrue);
  });

  test('odd ids are never put into the yt-dlp rule', () {
    expect(saveOptions(info([video('a/b[x]', 640, 360, 'avc1', 5)]), playsEverywhere: false).first.formats, isNull);
  });

  test('picture sizes', () {
    expect(pictureSize(1920, 1080), 1080);
    expect(pictureSize(1080, 1920), 1080);
    expect(pictureSize(1920, 804), 1080);
    expect(pictureSize(640, 480), 480);
    expect(pictureSize(null, 720), 720);
    expect(pictureSize(null, null), 0);
  });

  test('recommended option', () {
    final options = saveOptions(youtube, playsEverywhere: false);
    expect(recommendedOption(options, sound: false, size: 1080)!.label, '1080p');
    expect(recommendedOption(options, sound: false, size: 720)!.label, '360p');
    expect(recommendedOption(options, sound: true)!.label, 'Sound only (M4A)');
    expect(recommendedOption([], sound: true), isNull);
  });

  test('the exact files come first; a retry with simpler files leaves them out', () {
    final link = readLink('https://youtu.be/a')!;
    String rule(List<String> a) => a[a.indexOf('-f') + 1];
    expect(rule(downloadArgs(link, const DownloadChoice(), formats: '399+140')), '399+140/bv*+ba/b');
    expect(rule(downloadArgs(link, const DownloadChoice(kind: SaveKind.audio), formats: '140')), startsWith('140/ba'));
    expect(
      rule(downloadArgs(link, const DownloadChoice(), formats: '399+140', attempt: const Attempt(simpleFormat: true))),
      isNot(contains('399')),
    );
  });
}
