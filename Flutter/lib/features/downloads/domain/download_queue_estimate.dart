import 'download_models.dart';

/// The whole queue at a glance: how fast it downloads now and roughly how
/// long until everything that is running or waiting is on the phone.
class DownloadQueueEstimate {
  const DownloadQueueEstimate({required this.speedMbps, this.remaining});

  static const double _bytesPerMb = 1000 * 1000;

  /// Megabytes per second, summed over the downloads running now.
  final double speedMbps;

  /// Megabytes left in all running and waiting videos divided by [speedMbps];
  /// null while no video in the queue has a known size.
  final Duration? remaining;

  /// Null when nothing is downloading at a known speed.
  static DownloadQueueEstimate? of(Iterable<DownloadItem> items) {
    double speed = 0;
    double remainingMb = 0;
    double knownSizesMb = 0;
    int knownSizes = 0;
    double unknownLeftFraction = 0;

    for (final DownloadItem item in items) {
      if (!item.status.isActive) {
        continue; // Paused, finished and failed videos do not finish by waiting.
      }
      final double? itemSpeed = item.speedMbps;
      if (item.status == DownloadStatus.downloading &&
          itemSpeed != null &&
          itemSpeed > 0) {
        speed += itemSpeed;
      }
      final double leftFraction = 1 - item.progress.clamp(0, 1).toDouble();
      final int? totalBytes = item.totalBytes;
      if (totalBytes == null) {
        unknownLeftFraction += leftFraction;
        continue;
      }
      final double sizeMb = totalBytes / _bytesPerMb;
      knownSizesMb += sizeMb;
      knownSizes++;
      remainingMb += sizeMb * leftFraction;
    }

    if (speed <= 0) {
      return null;
    }
    if (unknownLeftFraction > 0) {
      if (knownSizes == 0) {
        return DownloadQueueEstimate(speedMbps: speed);
      }
      // The server reports a size only once a video starts downloading; until
      // then a video is taken as the average of the known ones.
      remainingMb += knownSizesMb / knownSizes * unknownLeftFraction;
    }
    if (remainingMb <= 0) {
      return DownloadQueueEstimate(speedMbps: speed);
    }
    return DownloadQueueEstimate(
      speedMbps: speed,
      remaining: Duration(seconds: (remainingMb / speed).round()),
    );
  }
}
