import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:micbol_downloader/core/download/download_choice.dart';
import 'package:micbol_downloader/core/download/media_info.dart';
import 'package:micbol_downloader/core/download/progress.dart';
import 'package:micbol_downloader/core/download/wish.dart';

final info = MediaInfo.fromJson({
  'title': 'T',
  'duration': 100,
  'formats': [
    {'format_id': '140', 'vcodec': 'none', 'acodec': 'mp4a', 'protocol': 'https', 'filesize': 1000},
    {'format_id': 'a', 'height': 720, 'vcodec': 'avc1', 'acodec': 'none', 'protocol': 'https', 'filesize': 9000},
    {'format_id': 'b', 'height': 360, 'vcodec': 'avc1', 'acodec': 'none', 'protocol': 'https', 'filesize': 3000},
  ],
  'subtitles': {
    'en-GB': [
      {'name': 'English (UK)'},
    ],
    'live_chat': [
      {'name': 'x'},
    ],
  },
  'automatic_captions': {
    'en': [
      {'name': 'English'},
    ],
    'fr': [
      {'ext': 'vtt'},
    ],
  },
});

void main() {
  test('takes the wished size or the next smaller one', () {
    expect(optionFor(const Wish(kind: SaveKind.video, size: 1080), info)!.formats, 'a+140');
    expect(optionFor(const Wish(kind: SaveKind.video, size: 480), info)!.formats, 'b+140');
    expect(optionFor(const Wish(kind: SaveKind.video, size: 144), info)!.formats, 'b+140');
    expect(optionFor(const Wish(kind: SaveKind.audio, audioFormat: AudioFormat.mp3), info)!.label, contains('MP3'));
  });

  test('a part: its share of the size, its length, its name', () {
    const wish = Wish(kind: SaveKind.video, size: 720, from: Duration(seconds: 10), to: Duration(seconds: 60));
    final o = optionFor(wish, info)!;
    expect(o.downloadBytes, 5000);
    expect(o.partSeconds, 50);
    expect(o.choice.from, const Duration(seconds: 10));
    expect(wish.nameEnd, ' (0.10-1.00)');
    expect(wish.summary, '720p · 0:10–1:00');
    expect(const Wish(kind: SaveKind.video, from: Duration(seconds: 90)).nameEnd, ' (1.30-end)');
  });

  test('subtitles: written ones first, one exact language', () {
    expect(info.subtitles.keys, ['en-GB']);
    expect(info.autoSubtitles, {'en': 'English', 'fr': 'fr'});
    expect(subtitleCode(info, 'en'), 'en-GB');
    expect(subtitleCode(info, 'fr'), 'fr');
    expect(subtitleCode(info, 'yo'), isNull);
    expect(optionFor(const Wish(kind: SaveKind.video, subtitles: 'yo'), info)!.choice.subtitles, Subtitles.off);
    expect(optionFor(const Wish(kind: SaveKind.video, subtitles: 'fr'), info)!.choice.subtitleLangs, 'fr');
  });

  test('kept on disk and read back', () {
    const wish = Wish(
      kind: SaveKind.audio,
      size: 720,
      audioFormat: AudioFormat.mp3,
      playsEverywhere: true,
      from: Duration(seconds: 5),
      subtitles: 'en',
    );
    final back = Wish.fromJson((jsonDecode(jsonEncode(wish.toJson())) as Map).cast());
    expect(back.toJson(), wish.toJson());
  });

  test('picking playlist items', () {
    expect(pickedItems('1-3, 8, 10-', 12), {1, 2, 3, 8, 10, 11, 12});
    expect(pickedItems('-2', 5), {4, 5});
    expect(pickedItems('4-99', 5), {4, 5});
    expect(pickedItems('', 5), isEmpty);
    expect(itemsText({1, 2, 3, 8, 10, 11}), '1-3, 8, 10-11');
    expect(itemsText({}), '');
  });

  test('a channel: the videos inside its tabs', () {
    final channel = MediaInfo.fromJson({
      '_type': 'playlist',
      'title': 'C',
      'entries': [
        {
          'title': 'Videos',
          'entries': [
            {'id': 'a', 'title': 'A'},
            {'id': 'b', 'title': 'B'},
          ],
        },
        {'id': 'c', 'title': 'C'},
      ],
    });
    expect(channel.entries.map((e) => e.id), ['a', 'b', 'c']);
  });

  test('progress of a part comes from ffmpeg', () {
    final r = ProgressReader(expectedBytes: 1000, partSeconds: 30);
    final now = r.read('frame=  41 fps= 41 size=  0KiB time=00:00:15.00 bitrate= 0.7kbits/s')!;
    expect(now.fraction, 0.5);
    expect(now.bytes, 500);
    expect(ProgressReader().read('time=00:00:15.00'), isNull);
  });
}
