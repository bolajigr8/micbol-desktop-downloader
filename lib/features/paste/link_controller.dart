import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/download/advice.dart';
import '../../core/download/download_choice.dart';
import '../../core/download/download_engine.dart';
import '../../core/download/failure.dart';
import '../../core/download/media_info.dart';
import '../../core/download/save_options.dart';
import '../../core/download/sites.dart';
import '../../core/download/wish.dart';
import '../../core/tools/disk_space.dart';
import '../../core/tools/tools_runner.dart';
import '../downloads/downloads_controller.dart';
import '../settings/settings.dart';
import '../updates/updates.dart';

enum Stage { empty, reading, choosing, failed }

/// Sizes offered for a whole playlist (each video takes this size or the next smaller one).
const List<int> listSizes = [1080, 720, 480, 360];

class LinkState {
  const LinkState({
    this.stage = Stage.empty,
    this.link,
    this.info,
    this.playsEverywhere = false,
    this.options = const [],
    this.selected,
    this.recommended,
    this.reasons = const [],
    this.failure,
    this.ticked = const {},
    this.items = '',
    this.from = '',
    this.to = '',
    this.subtitles,
  });

  final Stage stage;
  final FoundLink? link;
  final MediaInfo? info;

  /// false = Fast (the normal choice, P-9).
  final bool playsEverywhere;
  final List<SaveOption> options;

  /// Labels, so the choice stays when switching Fast / Plays everywhere.
  final String? selected;
  final String? recommended;
  final List<AdviceReason> reasons;
  final FailureKind? failure;

  /// Playlist: the chosen items (1 = first), and the same as text.
  final Set<int> ticked;
  final String items;

  /// Part of the video, as typed.
  final String from;
  final String to;

  /// Language code; null = no subtitles.
  final String? subtitles;

  bool get isList => info?.isList ?? false;
  SaveOption? get option => options.where((o) => o.label == selected).firstOrNull;

  /// What is wrong with the from–to times, in plain words; null when fine.
  String? get partProblem {
    final a = parseClock(from);
    final b = parseClock(to);
    final length = info?.duration;
    if ((from.trim().isNotEmpty && a == null) || (to.trim().isNotEmpty && b == null)) {
      return 'Write times like 1:05 or 1:05:09';
    }
    if (length != null && ((a?.inSeconds ?? 0) >= length || (b?.inSeconds ?? 0) > length.ceil())) {
      return 'The video is only ${clockOf(Duration(seconds: length.round()))} long';
    }
    if (b != null && b <= (a ?? Duration.zero)) return 'The end must be after the start';
    return null;
  }

  bool get canDownload =>
      stage == Stage.choosing && option != null && (isList ? ticked.isNotEmpty : partProblem == null);

  LinkState copyWith({
    Stage? stage,
    MediaInfo? info,
    bool? playsEverywhere,
    List<SaveOption>? options,
    String? selected,
    String? recommended,
    List<AdviceReason>? reasons,
    FailureKind? failure,
    Set<int>? ticked,
    String? items,
    String? from,
    String? to,
    String? Function()? subtitles,
  }) => LinkState(
    stage: stage ?? this.stage,
    link: link,
    info: info ?? this.info,
    playsEverywhere: playsEverywhere ?? this.playsEverywhere,
    options: options ?? this.options,
    selected: selected ?? this.selected,
    recommended: recommended ?? this.recommended,
    reasons: reasons ?? this.reasons,
    failure: failure,
    ticked: ticked ?? this.ticked,
    items: items ?? this.items,
    from: from ?? this.from,
    to: to ?? this.to,
    subtitles: subtitles == null ? this.subtitles : subtitles(),
  );
}

final linkProvider = NotifierProvider<LinkController, LinkState>(LinkController.new);

class LinkController extends Notifier<LinkState> {
  CancelToken? _cancel;
  Reading? _reading;

  @override
  LinkState build() {
    // A new usual choice counts from the next link on.
    ref.listen(settingsProvider.select((s) => s.playsEverywhere), (_, value) {
      if (state.stage == Stage.empty) state = LinkState(playsEverywhere: value);
    });
    return LinkState(playsEverywhere: _settings.playsEverywhere);
  }

  AppSettings get _settings => ref.read(settingsProvider);

  DownloadEngine get _engine => ref.read(engineProvider);

  /// Text was pasted or typed: starts reading at once when it holds a (new) link.
  void setText(String text) {
    final link = firstLink(text);
    if (link == null) {
      if (state.stage != Stage.empty) _reset(LinkState(playsEverywhere: state.playsEverywhere));
      return;
    }
    if (link.url == state.link?.url && state.stage != Stage.failed) return;
    _start(link);
  }

  void _start(FoundLink link, {bool? wholeList}) {
    _reset(LinkState(stage: Stage.reading, link: link, playsEverywhere: state.playsEverywhere));
    final list = wholeList ?? (link.kind == LinkKind.playlist || link.kind == LinkKind.channel);
    unawaited(_read(link, list, _cancel = CancelToken()));
  }

  void _reset(LinkState next, {bool forget = true}) {
    _cancel?.cancel();
    _cancel = null;
    final old = _reading;
    _reading = null;
    if (old != null && forget) unawaited(_engine.forget(old));
    state = next;
  }

  Future<void> _read(FoundLink link, bool wholeList, CancelToken cancel, {bool updated = false}) async {
    try {
      final reading = await _engine.read(link, cancel: cancel, wholeList: wholeList);
      if (!ref.mounted || cancel.cancelled) return unawaited(_engine.forget(reading));
      if (reading.info.live == LiveState.live) throw const DownloadFailure(FailureKind.live);
      if (reading.info.live == LiveState.upcoming) throw const DownloadFailure(FailureKind.upcoming);
      if (reading.info.isList && reading.info.entries.isEmpty) throw const DownloadFailure(FailureKind.unsupported);
      _reading = reading;
      reading.info.isList ? _showList(reading.info) : _showOptions(reading);
      final usual = _settings.usual.of(state.options);
      final language = _settings.subtitles;
      state = state.copyWith(
        selected: usual?.label,
        subtitles: () => reading.info.isList ? language : subtitleCode(reading.info, language),
      );
    } on DownloadFailure catch (e) {
      if (e.kind == FailureKind.outdated && !updated && !cancel.cancelled) {
        final helps = await ref.read(updatesProvider.notifier).helpsAfterFailure();
        if (helps && ref.mounted && !cancel.cancelled) return _read(link, wholeList, cancel, updated: true);
      }
      if (ref.mounted && !cancel.cancelled) state = state.copyWith(stage: Stage.failed, failure: e.kind);
    } on Object {
      if (ref.mounted && !cancel.cancelled) state = state.copyWith(stage: Stage.failed, failure: FailureKind.unknown);
    }
  }

  /// "This video" ↔ "Whole list" for a link that holds both.
  void setWholeList(bool whole) {
    final link = state.link;
    if (link != null && state.stage == Stage.choosing && whole != state.isList) _start(link, wholeList: whole);
  }

  void _showList(MediaInfo info) {
    final options = [
      for (final size in listSizes) SaveOption(label: sizeName(size), size: size, choice: const DownloadChoice()),
      for (final f in const [AudioFormat.m4a, AudioFormat.mp3])
        SaveOption(
          label: 'Sound only (${f.label})',
          choice: DownloadChoice(kind: SaveKind.audio, audioFormat: f),
        ),
    ];
    final all = {
      for (var i = 1; i <= info.entries.length; i++)
        if (_canSave(info.entries[i - 1])) i,
    };
    state = state.copyWith(
      stage: Stage.choosing,
      info: info,
      options: options,
      selected: state.link!.site.soundSite ? options[listSizes.length].label : sizeName(720),
      ticked: all,
      items: itemsText(all),
    );
  }

  bool _canSave(EntryInfo e) => !e.unavailable && readLink(e.url ?? '') != null;

  void tick(int item, bool on) {
    final next = {...state.ticked};
    on ? next.add(item) : next.remove(item);
    state = state.copyWith(ticked: next, items: itemsText(next));
  }

  void tickAll(bool on) => setItems(on ? '1-' : '');

  /// "1-5, 8" typed. Wrong text leaves nothing chosen, so the button is off.
  void setItems(String text) {
    final entries = state.info?.entries ?? const [];
    final fine = itemsProblem(text) == null;
    state = state.copyWith(
      items: text,
      ticked: {
        if (fine)
          for (final i in pickedItems(text, entries.length))
            if (_canSave(entries[i - 1])) i,
      },
    );
  }

  void _showOptions(Reading reading) {
    final advice = recommend(
      reading.info,
      reading.link.site,
      network: Network.wifi,
      freeBytes: freeDiskBytes(Directory.systemTemp.path) ?? 1 << 50,
      base: DownloadChoice(phoneFriendly: state.playsEverywhere),
    );
    final options = saveOptions(reading.info, playsEverywhere: state.playsEverywhere);
    final best = recommendedOption(
      options,
      sound: advice.choice.kind == SaveKind.audio,
      size: advice.choice.quality.height,
    );
    state = state.copyWith(
      stage: Stage.choosing,
      info: reading.info,
      options: options,
      selected: best?.label,
      recommended: best?.label,
      reasons: advice.reasons,
    );
  }

  void select(SaveOption option) => state = state.copyWith(selected: option.label);
  void setFrom(String text) => state = state.copyWith(from: text);
  void setTo(String text) => state = state.copyWith(to: text);
  void setSubtitles(String? code) => state = state.copyWith(subtitles: () => code);

  void setPlaysEverywhere(bool value) {
    final reading = _reading;
    if (state.stage != Stage.choosing || reading == null) return;
    final wanted = state.selected;
    state = state.copyWith(playsEverywhere: value);
    if (state.isList) return;
    _showOptions(reading);
    if (state.options.any((o) => o.label == wanted)) state = state.copyWith(selected: wanted);
  }

  /// Puts the choice in the download list; the screen is ready for the next link.
  void download({String? saveIn}) {
    final reading = _reading;
    final option = state.option;
    final info = state.info;
    if (!state.canDownload || reading == null || option == null || info == null) return;
    final wish = Wish(
      kind: option.choice.kind,
      size: option.size,
      audioFormat: option.choice.audioFormat,
      playsEverywhere: state.playsEverywhere,
      from: state.isList ? null : _started(parseClock(state.from)),
      to: state.isList ? null : parseClock(state.to),
      subtitles: option.isAudio ? null : state.subtitles,
    );
    final jobs = <NewJob>[];
    if (state.isList) {
      final digits = '${info.entries.length}'.length.clamp(2, 4);
      for (final i in state.ticked.toList()..sort()) {
        final e = info.entries[i - 1];
        jobs.add(
          NewJob(
            link: readLink(e.url!)!,
            title: e.title.isEmpty ? 'Video $i' : e.title,
            wish: wish,
            saveIn: saveIn,
            folder: info.title,
            number: '$i'.padLeft(digits, '0'),
          ),
        );
      }
    } else {
      jobs.add(
        NewJob(
          link: reading.link,
          title: info.title,
          wish: wish,
          saveIn: saveIn,
          thumbnail: info.thumbnail,
          reading: reading,
        ),
      );
    }
    // The answer of a single video now belongs to its row.
    _reset(LinkState(playsEverywhere: state.playsEverywhere), forget: state.isList);
    ref.read(downloadsProvider.notifier).add(jobs);
  }

  Duration? _started(Duration? from) => from == Duration.zero ? null : from;

  void retry() {
    final link = state.link;
    if (link != null) _start(link);
  }

  /// The window is closing.
  Future<void> stopForExit() async {
    _cancel?.cancel();
    final reading = _reading;
    if (reading != null) await _engine.forget(reading);
  }
}
