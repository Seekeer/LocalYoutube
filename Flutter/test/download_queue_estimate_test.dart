import 'package:flutter_test/flutter_test.dart';
import 'package:localtube_flutter/features/downloads/domain/download_models.dart';
import 'package:localtube_flutter/features/downloads/domain/download_queue_estimate.dart';
import 'package:localtube_flutter/features/downloads/presentation/downloads_page.dart';

DownloadItem _item(
  int id,
  DownloadStatus status, {
  double progress = 0,
  double? speed,
  Duration? eta,
  int? sizeMb,
}) {
  final DateTime now = DateTime.utc(2026, 11, 20);
  return DownloadItem(
    videoId: id,
    status: status,
    progress: progress,
    remoteUrl: '/api/files/getFileById?fileId=$id',
    queuedAt: now,
    updatedAt: now,
    speedMbps: speed,
    eta: eta,
    totalBytes: sizeMb == null ? null : sizeMb * 1000 * 1000,
  );
}

void main() {
  test('nothing running at a known speed gives no estimate', () {
    expect(DownloadQueueEstimate.of(<DownloadItem>[]), isNull);
    expect(
      DownloadQueueEstimate.of(<DownloadItem>[
        _item(1, DownloadStatus.queued, sizeMb: 100),
        _item(2, DownloadStatus.paused, progress: 0.5, sizeMb: 100),
      ]),
      isNull,
    );
  });

  test('time is everything left divided by the total speed', () {
    // 100 MB and 150 MB left: 250 MB at 2 + 3 MB/s.
    final DownloadQueueEstimate? estimate =
        DownloadQueueEstimate.of(<DownloadItem>[
      _item(1, DownloadStatus.downloading,
          progress: 0.5, speed: 2, sizeMb: 200),
      _item(2, DownloadStatus.downloading,
          progress: 0.25, speed: 3, sizeMb: 200),
    ]);
    expect(estimate!.speedMbps, 5);
    expect(estimate.remaining, const Duration(seconds: 50));
  });

  test('a slow video does not stretch the queue to its own time left', () {
    // 90 MB and 900 MB left at 9 + 1 MB/s: 99 s, though the second video
    // alone would need 900 s at its present speed.
    final DownloadQueueEstimate? estimate =
        DownloadQueueEstimate.of(<DownloadItem>[
      _item(1, DownloadStatus.downloading,
          progress: 0.1,
          speed: 9,
          eta: const Duration(seconds: 10),
          sizeMb: 100),
      _item(2, DownloadStatus.downloading,
          progress: 0.1,
          speed: 1,
          eta: const Duration(seconds: 900),
          sizeMb: 1000),
    ]);
    expect(estimate!.remaining, const Duration(seconds: 99));
  });

  test('a waiting video of known size counts in full, a paused one not', () {
    // 100 MB left and 500 MB waiting at 2 MB/s.
    final DownloadQueueEstimate? estimate =
        DownloadQueueEstimate.of(<DownloadItem>[
      _item(1, DownloadStatus.downloading,
          progress: 0.5, speed: 2, sizeMb: 200),
      _item(2, DownloadStatus.queued, sizeMb: 500),
      _item(3, DownloadStatus.paused, progress: 0.1, sizeMb: 900),
    ]);
    expect(estimate!.speedMbps, 2);
    expect(estimate.remaining, const Duration(seconds: 300));
  });

  test('a waiting video of unknown size is taken as the average one', () {
    // 100 MB and 300 MB left, the waiting one is taken as 300 MB:
    // 700 MB at 2 MB/s.
    final DownloadQueueEstimate? estimate =
        DownloadQueueEstimate.of(<DownloadItem>[
      _item(1, DownloadStatus.downloading,
          progress: 0.5, speed: 1, sizeMb: 200),
      _item(2, DownloadStatus.downloading,
          progress: 0.25, speed: 1, sizeMb: 400),
      _item(3, DownloadStatus.queued),
    ]);
    expect(estimate!.remaining, const Duration(seconds: 350));
  });

  test('no size to go by yet: speed only', () {
    final DownloadQueueEstimate? estimate =
        DownloadQueueEstimate.of(<DownloadItem>[
      _item(1, DownloadStatus.downloading, progress: 0.3, speed: 1.5),
      _item(2, DownloadStatus.queued),
    ]);
    expect(estimate!.speedMbps, 1.5);
    expect(estimate.remaining, isNull);
  });

  test('the label gives speed, time left and the clock it ends at', () {
    final DateTime now = DateTime(2026, 11, 20, 14, 10);
    expect(
      queueEstimateLabel(
        const DownloadQueueEstimate(
          speedMbps: 4.2,
          remaining: Duration(minutes: 25),
        ),
        now: now,
      ),
      '4,2 МБ/с · ≈25 мин, к 14:35',
    );
    expect(
      queueEstimateLabel(const DownloadQueueEstimate(speedMbps: 0.5), now: now),
      '500 КБ/с',
    );
    expect(
      queueEstimateLabel(
        const DownloadQueueEstimate(speedMbps: 1, remaining: Duration(hours: 30)),
        now: now,
      ),
      '1,0 МБ/с · ≈30 ч',
    );
  });
}
