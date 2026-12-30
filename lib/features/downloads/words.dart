import '../../core/download/advice.dart';
import '../../core/download/failure.dart';

/// Kind, plain words for why something didn't work.
String failureText(FailureKind kind) => switch (kind) {
  FailureKind.network => "Can't reach the internet or the site. Check your connection and try again.",
  FailureKind.tooManyRequests =>
    'The site is busy with requests from your connection. Wait a few minutes and try again.',
  FailureKind.botCheck => 'The site is checking for robots right now. Wait a while and try again.',
  FailureKind.forbidden => 'The site refused this download. Try again later.',
  FailureKind.formatMissing => "This choice isn't available any more. Pick another one.",
  FailureKind.mergeFailed => "The picture and sound couldn't be put together. Try another choice.",
  FailureKind.subtitles || FailureKind.thumbnail => "The extras couldn't be saved. Try again.",
  FailureKind.outdated => 'The site has changed. A newer version of the app may be needed.',
  FailureKind.unsupported => 'There is no video the app can save at this link.',
  FailureKind.private => 'This video is private.',
  FailureKind.loginNeeded ||
  FailureKind.clientNeedsLogin => 'The site only shows this to people who are logged in, so the app can\'t save it.',
  FailureKind.ageLimit => "This video has an age limit, so the app can't save it.",
  FailureKind.geoBlocked => "This video isn't available in your country.",
  FailureKind.removed => 'This video was removed or the link is wrong.',
  FailureKind.live => 'This is live now. Try again when it has ended.',
  FailureKind.upcoming => "This video hasn't started yet. Try again later.",
  FailureKind.membersOnly => 'This video is only for members of the channel.',
  FailureKind.paid => 'This video has to be paid for on the site.',
  FailureKind.drm => "This video is protected, so the app can't save it.",
  FailureKind.storageFull =>
    'There is not enough free space on this computer. Pick a smaller choice or free some space.',
  FailureKind.folderMissing =>
    "The save folder can't be used. Is its drive plugged in? You can choose another folder in Settings.",
  FailureKind.cancelled => 'Stopped.',
  FailureKind.nothing => 'Nothing was saved. Try another choice.',
  FailureKind.notReady => 'Part of the app is missing or was blocked, perhaps by an antivirus. Install the app again.',
  FailureKind.unknown => "Couldn't save this video. Try again later.",
};

/// Why a choice is recommended (null: nothing worth saying on a computer).
String? reasonText(AdviceReason reason) => switch (reason) {
  AdviceReason.longTalkSound => 'It is long: sound only is much smaller and quicker.',
  AdviceReason.soundSite => 'This site is for sound.',
  AdviceReason.shortClip => 'It is short, so a sharp picture costs little.',
  AdviceReason.lowSpace => 'Little free space will be left on this computer.',
  AdviceReason.noSpace => 'There is not enough free space for this.',
  AdviceReason.loginOften => 'This site often asks for a login. Public posts work best.',
  _ => null,
};

/// "3 min 20 s left".
String leftText(Duration left) {
  if (left.inHours > 0) return '${left.inHours} h ${left.inMinutes.remainder(60)} min left';
  if (left.inMinutes > 0) return '${left.inMinutes} min ${left.inSeconds.remainder(60)} s left';
  return '${left.inSeconds} s left';
}
