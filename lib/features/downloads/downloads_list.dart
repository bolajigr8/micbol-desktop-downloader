import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_spacing.dart';
import '../../core/download/failure.dart';
import '../../core/download/media_info.dart';
import '../../core/tools/open_with_windows.dart';
import 'downloads_controller.dart';
import 'job.dart';
import 'words.dart';

/// The title and the buttons for all downloads.
class DownloadsHeader extends ConsumerWidget {
  const DownloadsHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobs = ref.watch(downloadsProvider);
    final controller = ref.read(downloadsProvider.notifier);
    final paused = jobs.where((j) => j.status == JobStatus.paused).length;
    final active = jobs.where((j) => j.active).length;
    final done = jobs.where((j) => j.status == JobStatus.done).length;
    return Wrap(
      spacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Downloads', style: Theme.of(context).textTheme.titleLarge),
        if (paused > 0)
          FilledButton.tonalIcon(
            onPressed: controller.resumeAll,
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(paused == 1 ? 'Continue' : 'Continue all ($paused)'),
          ),
        if (active > 1)
          TextButton.icon(
            onPressed: controller.pauseAll,
            icon: const Icon(Icons.pause_rounded),
            label: const Text('Pause all'),
          ),
        if (done > 0) TextButton(onPressed: controller.clearDone, child: const Text('Clear finished')),
      ],
    );
  }
}

class JobTile extends ConsumerWidget {
  const JobTile(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final job = ref.watch(downloadsProvider.select((jobs) => jobs.where((j) => j.id == id).firstOrNull));
    if (job == null) return const SizedBox.shrink();
    final controller = ref.read(downloadsProvider.notifier);
    final colors = Theme.of(context).colorScheme;
    final muted = TextStyle(color: colors.onSurfaceVariant);
    final (icon, color) = switch (job.status) {
      JobStatus.done => (Icons.check_circle_rounded, colors.primary),
      JobStatus.failed => (Icons.error_outline_rounded, colors.error),
      JobStatus.paused => (Icons.pause_circle_outline_rounded, colors.onSurfaceVariant),
      JobStatus.waitingInternet => (Icons.wifi_off_rounded, colors.onSurfaceVariant),
      JobStatus.waitingSite || JobStatus.queued => (Icons.schedule_rounded, colors.onSurfaceVariant),
      JobStatus.running => (Icons.downloading_rounded, colors.primary),
    };
    final showBar = job.running || (job.status == JobStatus.paused && job.progress?.fraction != null);
    // Standing still while waiting: a moving bar would look like it is downloading.
    final value = job.status == JobStatus.running ? job.progress?.fraction : job.progress?.fraction ?? 0;
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${job.number == null ? '' : '${job.number}  '}${job.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (showBar)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                      child: LinearProgressIndicator(
                        value: value,
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  Text(jobText(job, controller.restsUntil(job)), style: muted),
                  if (job.note != null) Text(job.note!, style: muted),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            if (job.status == JobStatus.done) ...[
              IconButton(
                tooltip: 'Play',
                onPressed: () => playFile(job.file!),
                icon: const Icon(Icons.play_arrow_rounded),
              ),
              IconButton(
                tooltip: 'Open folder',
                onPressed: () => openFolder(job.file!),
                icon: const Icon(Icons.folder_open_rounded),
              ),
            ] else ...[
              if (job.active)
                IconButton(
                  tooltip: 'Pause',
                  onPressed: () => controller.pause(id),
                  icon: const Icon(Icons.pause_rounded),
                )
              else
                IconButton(
                  tooltip: job.status == JobStatus.failed ? 'Try again' : 'Continue',
                  onPressed: () => controller.resume(id),
                  icon: Icon(job.status == JobStatus.failed ? Icons.refresh_rounded : Icons.play_arrow_rounded),
                ),
              IconButton(
                tooltip: 'Cancel',
                onPressed: () => controller.cancel(id),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The line under the title.
String jobText(DownloadJob job, DateTime? restsUntil) {
  final now = job.progress;
  final percent = now?.fraction == null ? null : '${(now!.fraction! * 100).floor()}%';
  switch (job.status) {
    case JobStatus.queued:
      return '${job.wish.summary}  ·  Waiting for its turn';
    case JobStatus.waitingInternet:
      return ['Waiting for the internet. It goes on by itself.', ?percent].join('  ·  ');
    case JobStatus.waitingSite:
      final at = restsUntil == null
          ? ''
          : ' at ${'${restsUntil.hour}'.padLeft(2, '0')}:${'${restsUntil.minute}'.padLeft(2, '0')}';
      return '${job.link.site.name} asked for a break. It goes on by itself$at.';
    case JobStatus.paused:
      return [job.wish.summary, 'Paused', ?percent].join('  ·  ');
    case JobStatus.failed:
      return failureText(job.failure ?? FailureKind.unknown);
    case JobStatus.done:
      return '${job.wish.summary}  ·  Saved';
    case JobStatus.running:
      if (now == null) return '${job.wish.summary}  ·  Starting…';
      if (now.finishing) return '${job.wish.summary}  ·  Almost done: getting the file ready…';
      return [
        job.wish.summary,
        ?percent,
        if (now.totalBytes != null)
          '${sizeLabel(now.bytes)} of ${sizeLabel(now.totalBytes!)}'
        else if (now.bytes > 0)
          sizeLabel(now.bytes),
        if (now.speed != null) '${sizeLabel(now.speed!.round())}/s',
        if (now.left != null) leftText(now.left!),
      ].join('  ·  ');
  }
}
