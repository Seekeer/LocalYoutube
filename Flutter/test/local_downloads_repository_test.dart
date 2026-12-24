import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localtube_flutter/core/db/app_database.dart';
import 'package:localtube_flutter/core/db/daos/downloads_dao.dart';
import 'package:localtube_flutter/features/downloads/data/local_downloads_repository.dart';
import 'package:localtube_flutter/features/downloads/domain/download_models.dart';

void main() {
  late AppDatabase database;
  late LocalDownloadsRepository repository;

  setUp(() {
    database = AppDatabase(executor: NativeDatabase.memory());
    repository = LocalDownloadsRepository(DownloadsDao(database));
    addTearDown(database.close);
  });

  test('a known file size survives putting the video in the queue again',
      () async {
    await database.initialize();
    await repository.save(DownloadItem(
      videoId: 1,
      status: DownloadStatus.failed,
      progress: 0.4,
      remoteUrl: '/api/files/getFileById?fileId=1',
      totalBytes: 5 * 1000 * 1000 * 1000,
      queuedAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    ));

    await repository.queueDownload(
      videoId: 1,
      remoteUrl: '/api/files/getFileById?fileId=1',
    );

    final DownloadItem? item = await repository.findByVideoId(1);
    expect(item!.status, DownloadStatus.queued);
    expect(item.progress, 0);
    expect(item.totalBytes, 5 * 1000 * 1000 * 1000);
  });

  test('downloads saved before sizes were kept still open', () async {
    await database.execute('''
      CREATE TABLE downloads (
        video_id INTEGER PRIMARY KEY,
        status TEXT NOT NULL,
        progress REAL NOT NULL DEFAULT 0,
        title TEXT,
        task_id TEXT,
        local_path TEXT,
        remote_url TEXT,
        queued_at TEXT,
        speed_mbps REAL,
        eta_seconds INTEGER,
        updated_at TEXT NOT NULL
      )
    ''');
    await database.execute('''
      INSERT INTO downloads(video_id, status, progress, remote_url, updated_at)
      VALUES (1, 'paused', 0.4, '/video', '2026-01-01T00:00:00Z')
    ''');

    await database.initialize();

    final DownloadItem item = (await repository.listAll()).single;
    expect(item.progress, 0.4);
    expect(item.totalBytes, isNull);
  });
}
