import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind, kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localtube_flutter/app/bootstrap/bootstrap_providers.dart';
import 'package:localtube_flutter/app/router/auth_notifier.dart';
import 'package:localtube_flutter/core/config/app_config.dart';
import 'package:localtube_flutter/core/db/app_database.dart';
import 'package:localtube_flutter/core/errors/failure.dart';
import 'package:localtube_flutter/core/network/network_status.dart';
import 'package:localtube_flutter/features/bookmarks/domain/bookmark_models.dart';
import 'package:localtube_flutter/features/app_updates/apk_update_controller.dart';
import 'package:localtube_flutter/features/cast/data/cast_playback_binding.dart';
import 'package:localtube_flutter/features/cast/domain/cast_device_labels.dart';
import 'package:localtube_flutter/features/cast/domain/cast_session_models.dart';
import 'package:localtube_flutter/features/cast/presentation/cast_controller.dart';
import 'package:localtube_flutter/features/cast/presentation/cast_entry_point.dart';
import 'package:localtube_flutter/features/cast/presentation/remote_control_mode_view.dart';
import 'package:localtube_flutter/features/catalog/data/catalog_repository.dart';
import 'package:localtube_flutter/features/catalog/data/local_video_metadata_repository.dart';
import 'package:localtube_flutter/features/catalog/domain/catalog_models.dart';
import 'package:localtube_flutter/features/downloads/data/local_downloads_repository.dart';
import 'package:localtube_flutter/features/downloads/domain/download_models.dart';
import 'package:localtube_flutter/features/notes/data/notes_api.dart';
import 'package:localtube_flutter/features/notes/data/notes_local_store.dart';
import 'package:localtube_flutter/features/notes/data/notes_repository.dart';
import 'package:localtube_flutter/features/notes/domain/notes_models.dart';
import 'package:localtube_flutter/features/notes/presentation/rating_dialog.dart';
import 'package:localtube_flutter/features/player/domain/player_models.dart';
import 'package:localtube_flutter/features/player/domain/usecases/extract_timestamps_use_case.dart';
import 'package:localtube_flutter/features/player/domain/usecases/jump_to_nearest_timestamp_use_case.dart';
import 'package:localtube_flutter/features/player/presentation/player_page.dart';
import 'package:localtube_flutter/features/player/presentation/player_controller.dart';
import 'package:localtube_flutter/features/player/presentation/player_navigation_result.dart';
import 'package:localtube_flutter/features/player/presentation/player_volume_control.dart';
import 'package:localtube_flutter/features/player/presentation/player_window_fullscreen.dart';
import 'package:localtube_flutter/features/sync/domain/sync_models.dart';
import 'package:mocktail/mocktail.dart';
import 'package:video_player/video_player.dart';

class MockPlayerController extends StateNotifier<PlayerUiState>
    implements PlayerController {
  MockPlayerController(super.state);
  Duration? lastSeekPosition;
  bool? lastSeekTrackNavigation;
  int? lastSeekToNavigationOriginId;
  double? lastPlayerVolume;
  int pauseCallCount = 0;
  int togglePlaybackCallCount = 0;
  int finishViewingCallCount = 0;
  @override
  bool get hasSubtitleTracks => true;
  @override
  void toggleSubtitles() {
    state = state.copyWith(subtitlesEnabled: !state.subtitlesEnabled);
  }

  /// The video this player shows, when a test needs one on screen.
  VideoPlayerController? fakeVideoController;

  void updatePosition(Duration position) {
    state = state.copyWith(position: position);
  }

  @override
  VideoPlayerController? get videoController => fakeVideoController;

  @override
  Future<void> togglePlayback() async {
    togglePlaybackCallCount += 1;
  }

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {
    pauseCallCount += 1;
  }

  @override
  Future<void> seek(Duration position, {bool trackNavigation = true}) async {
    lastSeekPosition = position;
    lastSeekTrackNavigation = trackNavigation;
  }

  @override
  Future<void> seekRelative(Duration offset) async {}

  @override
  Future<bool> finishViewing() async {
    finishViewingCallCount += 1;
    return true;
  }

  @override
  Future<void> setPlayerVolume(double volume) async {
    lastPlayerVolume = volume;
  }

  @override
  Future<void> addManualBookmark() async {}

  @override
  Future<bool> addTextBookmark(double positionSeconds, String caption) async =>
      true;

  @override
  Future<void> setPreferredTitle(String? title) async {}

  @override
  Future<void> deleteBookmark(int id) async {}

  @override
  Future<void> updateBookmarkCaption(int bookmarkId, String caption) async {}

  @override
  Future<void> seekToNavigationOrigin(int id) async {
    lastSeekToNavigationOriginId = id;
  }

  @override
  Future<void> onLifecycleStateChanged(AppLifecycleState state) async {}

  @override
  Future<void> applyExternalStartPosition(Duration position) async {}
}

class MockCastController extends StateNotifier<CastUiState>
    implements CastController {
  MockCastController(super.state);

  /// Every absolute position the Receiver was told to go to, oldest first.
  final List<Duration> seeks = <Duration>[];

  /// Every playing state the Receiver was told to reach, oldest first.
  final List<bool> playingCommands = <bool>[];

  /// Every volume the Receiver's player was told to take, oldest first.
  final List<double> volumes = <double>[];

  int returnedHandoffs = 0;

  /// Pushes the Cast Session on, exactly as the real controller does when the API says something.
  void emit(CastUiState next) {
    state = next;
  }

  @override
  Future<void> get initialized async {}

  @override
  Future<void> setReceiverMode(bool isReceiverMode) async {}

  @override
  Future<void> renameDevice(String name) async {}

  @override
  Future<void> selectReceiver(String? deviceId) async {}

  @override
  Future<void> startCast({required int videoId}) async {}

  @override
  Future<void> cancelCast() async {}

  @override
  Future<void> returnHandoff() async {
    returnedHandoffs++;
  }

  @override
  Future<void> setReceiverPlaying(bool isPlaying) async {
    playingCommands.add(isPlaying);
  }

  @override
  Future<void> seekReceiver(Duration position) async {
    seeks.add(position);
  }

  @override
  Future<void> setReceiverVolume(double volume) async {
    volumes.add(volume);
  }
}

class MockExtractTimestampsUseCase extends Fake
    implements ExtractTimestampsUseCase {
  @override
  List<VideoTimestamp> call(String description) => [];
}

class MockJumpToNearestTimestampUseCase extends Fake
    implements JumpToNearestTimestampUseCase {}

class MockAuthNotifier extends Mock implements AuthNotifier {
  @override
  bool get isOfflineFallback => false;
}

class MockAppConfig extends Fake implements AppConfig {
  @override
  String get apiBaseUrl =>
      'https://api.example.invalid:9999';

  @override
  int get connectTimeoutMs => 15000;

  @override
  int get receiveTimeoutMs => 30000;

  @override
  int get sendTimeoutMs => 15000;

  @override
  String get crashReportUrl => '';
}

class MockLocalVideoMetadataRepository implements LocalVideoMetadataRepository {
  @override
  Future<void> upsertRouteMetadata({
    required int videoId,
    String? title,
    String? description,
  }) async {}

  @override
  Future<void> upsertCatalogItem(CatalogItem item) async {}

  Future<LocalVideoMetadata?> findById(int videoId) async => null;

  Future<void> delete(int videoId) async {}

  @override
  Future<LocalVideoMetadata?> findByVideoId(int videoId) async => null;

  @override
  Future<void> updateThumbnail({
    required int videoId,
    required String thumbnailLocalPath,
    DateTime? updatedAt,
  }) async {}

  @override
  Future<void> upsertCatalogItems(List<CatalogItem> items) async {}

  @override
  Future<Map<int, String>> listThumbnailPaths() async {
    return const <int, String>{};
  }
}

/// Notes that remember what the Rating dialog saved, without a server.
class RecordingNotesRepository extends NotesRepository {
  RecordingNotesRepository({this.current, this.postViewing = false})
      : super(
          api: NotesApi(Dio()),
          store: NotesLocalStore(AppDatabase(executor: NativeDatabase.memory())),
        );

  VideoNotes? current;

  /// Whether the video is one that gets «Заметки» after a viewing.
  final bool postViewing;
  final List<int?> savedRatings = <int?>[];
  final List<String> savedReviews = <String>[];

  /// Saves and deletes in the order they happened, shared with [RecordingCatalogRepository].
  final List<String> events = <String>[];

  @override
  void prefetchPostViewing(int videoId) {}

  @override
  Future<bool> isPostViewingVideo(
    int videoId, {
    Duration timeout = const Duration(seconds: 3),
  }) async =>
      postViewing;

  @override
  Future<List<NoteTopic>> vocabulary() async => const <NoteTopic>[];

  @override
  Future<NotesSnapshot> load(int videoId) async => NotesSnapshot(
        notes: current ?? VideoNotes(videoId: videoId),
        drafts: const <NoteDraft>[],
        offline: false,
      );

  @override
  Future<void> saveRating(int videoId, int? rating) async {
    savedRatings.add(rating);
    events.add('save rating $rating');
  }

  @override
  Future<bool> confirmReview(
    int videoId,
    String text, {
    int? draftId,
    String title = '',
  }) async {
    savedReviews.add(text);
    events.add('save review $text');
    return true;
  }
}

/// No video of the tests is downloaded, so the delete dialog offers the server only.
class NothingDownloaded extends Fake implements LocalDownloadsRepository {
  @override
  Future<DownloadItem?> findByVideoId(int videoId) async => null;
}

/// Every video is downloaded to the device, so deleting the copy is offered.
class EverythingDownloaded extends Fake implements LocalDownloadsRepository {
  @override
  Future<DownloadItem?> findByVideoId(int videoId) async => DownloadItem(
        videoId: videoId,
        status: DownloadStatus.completed,
        progress: 1,
        remoteUrl: '/api/files/getFileById?fileId=$videoId',
        queuedAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
}

/// Deletes that only write down what was asked, into [events].
class RecordingCatalogRepository extends Fake implements CatalogRepository {
  RecordingCatalogRepository(this.events, {this.serverFailure});

  final List<String> events;

  /// What deleting from the server answers with; null deletes it.
  Failure? serverFailure;

  @override
  Future<Failure?> deleteLocal(int videoId) async {
    events.add('delete local $videoId');
    return null;
  }

  @override
  Future<Failure?> deleteServer(int videoId) async {
    events.add('delete server $videoId');
    return serverFailure;
  }
}

Widget buildPlayerPage({
  required String videoId,
  required MockPlayerController controller,
  ExtractTimestampsUseCase? extractTimestampsUseCase,
  JumpToNearestTimestampUseCase? jumpToNearestTimestampUseCase,
  CastUiState? castState,
  MockCastController? castController,
  List<Override> extraOverrides = const <Override>[],
  bool openedFromHome = false,
  ValueChanged<Object?>? onPlayerClosed,
}) {
  final int parsedVideoId = int.parse(videoId);
  const String description = '00:10 Intro\n00:40 Chapter 2';

  return ProviderScope(
    overrides: <Override>[
      appConfigProvider.overrideWith((ref) => MockAppConfig()),
      playerControllerProvider(parsedVideoId).overrideWith((ref) => controller),
      localVideoMetadataRepositoryProvider.overrideWith(
        (ref) => MockLocalVideoMetadataRepository(),
      ),
      extractTimestampsUseCaseProvider.overrideWith(
        (ref) => extractTimestampsUseCase ?? MockExtractTimestampsUseCase(),
      ),
      jumpToNearestTimestampUseCaseProvider.overrideWith(
        (ref) =>
            jumpToNearestTimestampUseCase ??
            MockJumpToNearestTimestampUseCase(),
      ),
      castControllerProvider.overrideWith(
        (ref) =>
            castController ??
            MockCastController(castState ?? CastUiState.initial),
      ),
      networkStatusProvider.overrideWith(
        (ref) => const Stream<NetworkStatus>.empty(),
      ),
      authNotifierProvider.overrideWith((ref) => MockAuthNotifier()),
      ...extraOverrides,
    ],
    child: MaterialApp(
      home: openedFromHome
          ? Builder(
              builder: (BuildContext context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () async {
                      final Object? result =
                          await Navigator.of(context).push<Object?>(
                        MaterialPageRoute<Object?>(
                          builder: (_) => PlayerPage(
                            videoId: videoId,
                            videoTitle: 'Лекция',
                            videoDescription: description,
                          ),
                        ),
                      );
                      onPlayerClosed?.call(result);
                    },
                    child: const Text('Open player'),
                  ),
                ),
              ),
            )
          : PlayerPage(
              videoId: videoId,
              videoDescription: description,
            ),
    ),
  );
}

/// A player page opened from a home screen, so finishing can close it.
///
/// [downloaded] puts the video on the device; deletes go to [catalog], or to one that records into
/// the notes' events; what the player closed with goes to [onPlayerClosed].
Future<RecordingNotesRepository> openPlayerFromHome(
  WidgetTester tester,
  MockPlayerController controller, {
  VideoNotes? currentNotes,
  bool downloaded = false,
  bool postViewing = false,
  RecordingCatalogRepository? catalog,
  ValueChanged<Object?>? onPlayerClosed,
}) async {
  final RecordingNotesRepository notes =
      RecordingNotesRepository(current: currentNotes, postViewing: postViewing);
  await tester.pumpWidget(
    buildPlayerPage(
      videoId: '42',
      controller: controller,
      openedFromHome: true,
      onPlayerClosed: onPlayerClosed,
      extraOverrides: <Override>[
        notesRepositoryProvider.overrideWithValue(notes),
        localDownloadsRepositoryProvider.overrideWithValue(
          downloaded
              ? EverythingDownloaded()
              : NothingDownloaded() as LocalDownloadsRepository,
        ),
        catalogRepositoryProvider.overrideWithValue(
          catalog ?? RecordingCatalogRepository(notes.events),
        ),
      ],
    ),
  );
  await tester.tap(find.text('Open player'));
  await tester.pumpAndSettle();
  return notes;
}

/// A phone in Remote Control Mode: the Cast Session reached the Receiver, so playback lives
/// there and this device owns no player.
CastUiState remoteControlState({
  CastPlaybackState? confirmedState,
  SyncConnectionState connectionState = SyncConnectionState.connected,
  bool isSessionReconnecting = false,
}) {
  return CastUiState(
    isReceiverMode: false,
    deviceName: 'Pixel 8',
    deviceModel: 'Pixel 8',
    receivers: const <CastDeviceLabel>[],
    selectedReceiverDeviceId: null,
    connectionState: connectionState,
    phase: CastPhase.remoteControl,
    sessionId: 'session-1',
    castVideoId: 42,
    castReceiverName: 'Living room',
    confirmedState: confirmedState,
    isSessionReconnecting: isSessionReconnecting,
  );
}

/// The page's own player, playing an ordinary video. Nothing in Remote Control Mode may read it,
/// which is exactly what the tests that use it assert.
MockPlayerController buildLocalPlayer() {
  return MockPlayerController(
    const PlayerUiState(
      videoId: 42,
      isLoading: false,
      isPlaying: true,
      isBuffering: false,
      isRecovering: false,
      position: Duration(seconds: 30),
      duration: Duration(minutes: 10),
      sourceKind: null,
      bookmarks: <BookmarkItem>[],
      navigationEntries: <PlayerNavigationEntry>[],
    ),
  );
}

void main() {
  setUpAll(() {
    registerFallbackValue(const Duration(seconds: 1));
    registerFallbackValue(AppLifecycleState.resumed);
    registerFallbackValue(MockAppConfig());
  });

  testWidgets('subtitle button switches native subtitle state both ways', (tester) async {
    final controller = MockPlayerController(PlayerUiState.initial(1).copyWith(
      isLoading: false, isBuffering: false,
    ));
    await tester.pumpWidget(buildPlayerPage(videoId: '1', controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.closed_caption_off));
    await tester.pump();
    expect(controller.state.subtitlesEnabled, isTrue);
    expect(find.byIcon(Icons.closed_caption), findsOneWidget);
    await tester.tap(find.byIcon(Icons.closed_caption));
    await tester.pump();
    expect(controller.state.subtitlesEnabled, isFalse);
  });

  testWidgets('paused viewing owns the update installation guard until the page closes', (tester) async {
    final controller = MockPlayerController(const PlayerUiState(
      videoId: 42, isLoading: false, isPlaying: false, isBuffering: false,
      isRecovering: false, position: Duration(seconds: 30),
      duration: Duration(minutes: 10), sourceKind: null,
      bookmarks: <BookmarkItem>[], navigationEntries: <PlayerNavigationEntry>[],
    ));
    await tester.pumpWidget(buildPlayerPage(videoId: '42', controller: controller));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(PlayerPage)));
    final surfaces = container.read(openUpdatePlaybackSurfacesProvider);
    expect(surfaces.count, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(surfaces.count, 0);
  });

  testWidgets('shows invalid id message when videoId is not numeric', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: PlayerPage(videoId: 'not-a-number'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Плеер'), findsOneWidget);
    expect(find.text('Неверный номер видео'), findsOneWidget);
  });

  testWidgets('shows offline playback error without a loading indicator', (
    WidgetTester tester,
  ) async {
    const String message = 'This video is not available offline.';
    final MockPlayerController controller = MockPlayerController(
      const PlayerUiState(
        videoId: 42,
        isLoading: false,
        isPlaying: false,
        isBuffering: false,
        isRecovering: false,
        position: Duration.zero,
        duration: Duration.zero,
        sourceKind: null,
        bookmarks: <BookmarkItem>[],
        navigationEntries: <PlayerNavigationEntry>[],
        errorMessage: message,
      ),
    );

    await tester.pumpWidget(
      buildPlayerPage(videoId: '42', controller: controller),
    );
    await tester.pumpAndSettle();

    expect(find.text(message), findsOneWidget);
    expect(find.text('Видео не открылось'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets(
      'Remote Control Mode names the Receiver, shows the connection and owns '
      'no local video player', (WidgetTester tester) async {
    final MockPlayerController controller = buildLocalPlayer();

    await tester.pumpWidget(
      buildPlayerPage(
        videoId: '42',
        controller: controller,
        castState: remoteControlState(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(RemoteControlModeView.title), findsOneWidget);
    expect(find.text('Living room'), findsOneWidget);
    expect(find.byKey(RemoteControlModeView.connectionStatusKey), findsOneWidget);
    expect(find.text('На связи'), findsOneWidget);

    // No local video player, and none of the surface that would drive one. The sliders that are
    // here drive the Receiver instead, which is what the mode is for.
    expect(find.byType(VideoPlayer), findsNothing);
    expect(find.byType(CastEntryPoint), findsNothing);
    expect(find.byIcon(Icons.fullscreen), findsNothing);
    expect(find.byKey(RemoteControlModeView.seekSliderKey), findsOneWidget);
    expect(find.byKey(RemoteControlModeView.volumeSliderKey), findsOneWidget);
  });

  testWidgets(
      'Remote Control Mode renders the position, length and status the '
      'Receiver confirmed', (WidgetTester tester) async {
    await tester.pumpWidget(
      buildPlayerPage(
        videoId: '42',
        controller: buildLocalPlayer(),
        castState: remoteControlState(
          confirmedState: const CastPlaybackState(
            videoId: 42,
            position: Duration(minutes: 3, seconds: 20),
            isPlaying: true,
            duration: Duration(minutes: 45),
            isBuffering: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(RemoteControlModeView.positionKey)).data,
      '03:20',
    );
    expect(
      tester.widget<Text>(find.byKey(RemoteControlModeView.durationKey)).data,
      '45:00',
    );
    expect(
      tester
          .widget<Text>(find.byKey(RemoteControlModeView.playbackStatusKey))
          .data,
      RemoteControlModeView.bufferingLabel,
    );
  });

  testWidgets('Remote Control Mode plays, pauses and seeks the Receiver',
      (WidgetTester tester) async {
    final MockCastController castController = MockCastController(
      remoteControlState(
        confirmedState: const CastPlaybackState(
          videoId: 42,
          position: Duration(seconds: 30),
          isPlaying: true,
          duration: Duration(minutes: 10),
        ),
      ),
    );

    await tester.pumpWidget(
      buildPlayerPage(
        videoId: '42',
        controller: buildLocalPlayer(),
        castController: castController,
      ),
    );
    await tester.pumpAndSettle();

    // A playing Receiver is asked to pause, which is a state rather than a toggle.
    await tester.tap(find.byKey(RemoteControlModeView.playPauseButtonKey));
    await tester.pump();
    expect(castController.playingCommands, <bool>[false]);

    // Every seek is absolute, including the one behind a relative-looking button.
    tester
        .widget<IconButton>(
          find.ancestor(
            of: find.byTooltip('Назад на 10 с'),
            matching: find.byType(IconButton),
          ),
        )
        .onPressed!();
    await tester.pump();
    expect(castController.seeks, <Duration>[const Duration(seconds: 20)]);
  });

  // The two below drag and tap the sliders themselves rather than calling the callbacks behind
  // them, because the property they are about is what the viewer sees after letting go: the bar
  // moves under a finger and then hands the value straight back to the Receiver. A callback
  // invoked directly never touches the widget and so never shows whether it did.

  testWidgets(
      'the seek bar sends an absolute position and does not move the phone '
      'until the Receiver confirms it', (WidgetTester tester) async {
    final MockCastController castController = MockCastController(
      remoteControlState(
        confirmedState: const CastPlaybackState(
          videoId: 42,
          position: Duration(seconds: 30),
          isPlaying: true,
          duration: Duration(minutes: 10),
        ),
      ),
    );

    await tester.pumpWidget(
      buildPlayerPage(
        videoId: '42',
        controller: buildLocalPlayer(),
        castController: castController,
      ),
    );
    await tester.pumpAndSettle();

    final Finder seekSlider = find.byKey(RemoteControlModeView.seekSliderKey);
    expect(tester.widget<Slider>(seekSlider).value, 30.0);

    await tester.drag(seekSlider, const Offset(160, 0));
    await tester.pumpAndSettle();

    // A seek went out, and it is an absolute position somewhere further into the video.
    expect(castController.seeks, hasLength(1));
    expect(castController.seeks.single.inSeconds, greaterThan(30));

    // The bar is back where the Receiver last said it was, and so is the time under it. There is
    // no optimistic seek: a command the Receiver never applied must not show as having happened.
    expect(tester.widget<Slider>(seekSlider).value, 30.0);
    expect(
      tester.widget<Text>(find.byKey(RemoteControlModeView.positionKey)).data,
      '00:30',
    );

    // It moves when the Receiver says it has, and not before.
    castController.emit(
      remoteControlState(
        confirmedState: const CastPlaybackState(
          videoId: 42,
          position: Duration(minutes: 5),
          isPlaying: true,
          duration: Duration(minutes: 10),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.widget<Slider>(seekSlider).value, 300.0);
    expect(
      tester.widget<Text>(find.byKey(RemoteControlModeView.positionKey)).data,
      '05:00',
    );
  });

  testWidgets(
      'the volume bar sets the Receiver player volume and does not move the '
      'phone until the Receiver confirms it', (WidgetTester tester) async {
    final MockCastController castController = MockCastController(
      remoteControlState(
        confirmedState: const CastPlaybackState(
          videoId: 42,
          position: Duration(seconds: 30),
          isPlaying: true,
          duration: Duration(minutes: 10),
        ),
      ),
    );

    await tester.pumpWidget(
      buildPlayerPage(
        videoId: '42',
        controller: buildLocalPlayer(),
        castController: castController,
      ),
    );
    await tester.pumpAndSettle();

    // The Receiver last reported itself at its loudest, which is where the bar stands.
    final Finder volumeSlider = find.byKey(
      RemoteControlModeView.volumeSliderKey,
    );
    expect(tester.widget<Slider>(volumeSlider).value, 1.0);

    // Tapped halfway along a bar that runs from silent to loudest.
    await tester.tap(volumeSlider);
    await tester.pumpAndSettle();

    expect(castController.volumes, hasLength(1));
    expect(castController.volumes.single, lessThan(1.0));
    expect(castController.volumes.single, greaterThan(0.0));

    // The Receiver's player volume is the Receiver's to report, so the bar is back at the last
    // volume it confirmed rather than at the one that was just asked for.
    expect(tester.widget<Slider>(volumeSlider).value, 1.0);

    castController.emit(
      remoteControlState(
        confirmedState: const CastPlaybackState(
          videoId: 42,
          position: Duration(seconds: 30),
          isPlaying: true,
          duration: Duration(minutes: 10),
          volume: 0.25,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.widget<Slider>(volumeSlider).value, 0.25);
  });

  testWidgets(
      'selecting a timestamp seeks the Receiver to that absolute position',
      (WidgetTester tester) async {
    final MockCastController castController = MockCastController(
      remoteControlState(
        confirmedState: const CastPlaybackState(
          videoId: 42,
          position: Duration(seconds: 5),
          isPlaying: true,
          duration: Duration(minutes: 10),
        ),
      ),
    );

    await tester.pumpWidget(
      buildPlayerPage(
        videoId: '42',
        controller: buildLocalPlayer(),
        extractTimestampsUseCase: ExtractTimestampsUseCase(),
        castController: castController,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Intro'), findsOneWidget);
    expect(find.text('Chapter 2'), findsOneWidget);

    tester
        .widget<ListTile>(
          find.byKey(
            RemoteControlModeView.timestampKey(const Duration(seconds: 40)),
          ),
        )
        .onTap!();
    await tester.pump();

    expect(castController.seeks, <Duration>[const Duration(seconds: 40)]);
  });

  testWidgets(
      'Remote Control Mode makes bookmarks, downloads, deletion and the '
      'navigation history unreachable', (WidgetTester tester) async {
    final MockPlayerController controller = MockPlayerController(
      PlayerUiState(
        videoId: 42,
        isLoading: false,
        isPlaying: true,
        isBuffering: false,
        isRecovering: false,
        position: const Duration(seconds: 30),
        duration: const Duration(minutes: 10),
        sourceKind: null,
        bookmarks: <BookmarkItem>[
          BookmarkItem(
            id: 3,
            videoId: 42,
            positionSeconds: 12,
            caption: 'A bookmark',
            updatedAt: DateTime.utc(2026, 4, 24),
          ),
        ],
        navigationEntries: <PlayerNavigationEntry>[
          PlayerNavigationEntry(
            id: 7,
            fromPosition: const Duration(seconds: 5),
            toPosition: const Duration(seconds: 15),
            createdAtUtc: DateTime.utc(2026, 4, 24),
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      buildPlayerPage(
        videoId: '42',
        controller: controller,
        castState: remoteControlState(
          confirmedState: const CastPlaybackState(
            videoId: 42,
            position: Duration(seconds: 30),
            isPlaying: true,
            duration: Duration(minutes: 10),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // None of these belongs to a video playing on somebody else's screen, so none of them is built
    // at all while playback lives on the Receiver.
    expect(find.byTooltip('Закладка'), findsNothing);
    expect(find.byIcon(Icons.download_outlined), findsNothing);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
    expect(find.text('Bookmarks'), findsNothing);
    expect(find.text('A bookmark'), findsNothing);
    expect(find.text('Navigation'), findsNothing);
    expect(find.text('Back to 00:05'), findsNothing);
  });

  testWidgets('Return Handoff is offered and asks for playback back',
      (WidgetTester tester) async {
    final MockCastController castController = MockCastController(
      remoteControlState(
        confirmedState: const CastPlaybackState(
          videoId: 42,
          position: Duration(minutes: 4),
          isPlaying: true,
          duration: Duration(minutes: 10),
        ),
      ),
    );

    await tester.pumpWidget(
      buildPlayerPage(
        videoId: '42',
        controller: buildLocalPlayer(),
        castController: castController,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(RemoteControlModeView.returnHandoffLabel), findsOneWidget);
    await tester.tap(find.byKey(RemoteControlModeView.returnHandoffButtonKey));
    await tester.pump();

    expect(castController.returnedHandoffs, 1);
  });

  testWidgets(
      'Remote Control Mode says the television is reconnecting and lets the '
      'viewer stop waiting', (WidgetTester tester) async {
    final MockCastController castController = MockCastController(
      remoteControlState(
        confirmedState: const CastPlaybackState(
          videoId: 42,
          position: Duration(minutes: 4),
          isPlaying: true,
          duration: Duration(minutes: 10),
        ),
      ),
    );

    await tester.pumpWidget(
      buildPlayerPage(
        videoId: '42',
        controller: buildLocalPlayer(),
        castController: castController,
      ),
    );
    await tester.pumpAndSettle();

    // An ordinary Cast Session says nothing about reconnecting.
    expect(find.byKey(RemoteControlModeView.reconnectingKey), findsNothing);

    castController.emit(
      remoteControlState(
        isSessionReconnecting: true,
        confirmedState: const CastPlaybackState(
          videoId: 42,
          position: Duration(minutes: 4),
          isPlaying: true,
          duration: Duration(minutes: 10),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(RemoteControlModeView.reconnectingKey), findsOneWidget);
    expect(find.text(RemoteControlModeView.reconnectingLabel), findsOneWidget);

    // Remote Control Mode is still what the phone is, and still shows what the Receiver last
    // confirmed rather than going blank while it waits.
    expect(find.text(RemoteControlModeView.title), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(RemoteControlModeView.positionKey)).data,
      '04:00',
    );

    // And the viewer does not have to wait the minute out.
    await tester.tap(find.byKey(RemoteControlModeView.returnHandoffButtonKey));
    await tester.pump();
    expect(castController.returnedHandoffs, 1);
  });

  testWidgets('leaving Remote Control Mode restores the ordinary local player '
      'surface', (WidgetTester tester) async {
    final MockCastController castController = MockCastController(
      remoteControlState(
        confirmedState: const CastPlaybackState(
          videoId: 42,
          position: Duration(minutes: 4),
          isPlaying: true,
          duration: Duration(minutes: 10),
        ),
      ),
    );

    await tester.pumpWidget(
      buildPlayerPage(
        videoId: '42',
        controller: buildLocalPlayer(),
        castController: castController,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(RemoteControlModeView.title), findsOneWidget);

    // The Cast Session is over, whichever way it ended.
    castController.emit(CastUiState.initial);
    await tester.pumpAndSettle();

    expect(find.text(RemoteControlModeView.title), findsNothing);
    expect(find.byKey(RemoteControlModeView.seekSliderKey), findsNothing);
    expect(find.byTooltip('Закладка'), findsOneWidget);
    expect(find.byTooltip('Скопировать ссылку'), findsOneWidget);
    expect(find.byIcon(Icons.fullscreen), findsOneWidget);
    expect(find.byType(CastEntryPoint), findsOneWidget);
  });

  testWidgets(
      'entering Remote Control Mode closes fullscreen and takes its local '
      'affordances with it', (WidgetTester tester) async {
    final MockCastController castController =
        MockCastController(CastUiState.initial);

    await tester.pumpWidget(
      buildPlayerPage(
        videoId: '42',
        controller: buildLocalPlayer(),
        castController: castController,
      ),
    );
    await tester.pumpAndSettle();

    // Fullscreen is opened while the Handoff is still being prepared, which is exactly when local
    // playback is still this device's: the viewer goes on watching here until the Receiver says
    // what it reached.
    await tester.tap(find.byTooltip('На весь экран'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final Finder fullscreen = find.byKey(
      const Key('fullscreen-player-gesture-area'),
    );
    expect(fullscreen, findsOneWidget);

    // Its controls, with the local-only affordances a Cast Session has to take away.
    final Offset playerCenter = tester.getCenter(fullscreen);
    await tester.tapAt(playerCenter);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(playerCenter);
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byTooltip('Выйти из полноэкранного режима'), findsOneWidget);
    expect(find.byTooltip('Закладка'), findsWidgets);

    // The Receiver confirms the state it reached, so playback lives there now.
    castController.emit(
      remoteControlState(
        confirmedState: const CastPlaybackState(
          videoId: 42,
          position: Duration(seconds: 30),
          isPlaying: true,
          duration: Duration(minutes: 10),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Fullscreen is gone rather than left holding a player this device has given up, and every
    // local-only affordance it carried went with it.
    expect(fullscreen, findsNothing);
    expect(find.byType(VideoPlayer), findsNothing);
    expect(find.byTooltip('Закладка'), findsNothing);
    expect(find.byTooltip('Выйти из полноэкранного режима'), findsNothing);
    expect(find.byIcon(Icons.undo), findsNothing);

    // And the viewer lands on the remote itself rather than on a blank screen.
    expect(find.text(RemoteControlModeView.title), findsOneWidget);
    expect(find.byKey(RemoteControlModeView.seekSliderKey), findsOneWidget);
  });

  testWidgets(
      'a page opened in Remote Control Mode offers the Cast Session no local '
      'player', (WidgetTester tester) async {
    final MockCastController castController = MockCastController(
      remoteControlState(
        confirmedState: const CastPlaybackState(
          videoId: 42,
          position: Duration(seconds: 30),
          isPlaying: true,
          duration: Duration(minutes: 10),
        ),
      ),
    );

    await tester.pumpWidget(
      buildPlayerPage(
        videoId: '42',
        controller: buildLocalPlayer(),
        castController: castController,
      ),
    );
    await tester.pumpAndSettle();

    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(PlayerPage)),
    );
    final CastPlaybackBinding binding =
        container.read(castPlaybackBindingProvider);

    // This page owns no player in Remote Control Mode, so it offers none: a Cast Session that read
    // playback through one, or resumed through one, would build the very player the mode has given
    // up.
    expect(binding.currentPlayer, isNull);
    expect(binding.readPlayback(), isNull);

    // It is offered again the moment the Cast Session ends and the ordinary surface is back.
    castController.emit(CastUiState.initial);
    await tester.pumpAndSettle();

    expect(binding.currentPlayer, isNotNull);
    expect(binding.readPlayback()?.videoId, 42);
  });

  testWidgets('shows share button in player controls',
      (WidgetTester tester) async {
    const String videoIdStr = '1';
    final int videoId = int.parse(videoIdStr);

    final PlayerUiState initialState = PlayerUiState(
      videoId: videoId,
      isLoading: false,
      isPlaying: false,
      isBuffering: false,
      isRecovering: false,
      position: Duration.zero,
      duration: const Duration(minutes: 10),
      sourceKind: null,
      bookmarks: const [],
      navigationEntries: const [],
    );

    final mockController = MockPlayerController(initialState);

    await tester.pumpWidget(
      buildPlayerPage(
        videoId: videoIdStr,
        controller: mockController,
      ),
    );
    await tester.pumpAndSettle();

    // Copy link and delete sit in the action row with the others.
    final shareButton = find.byIcon(Icons.link_rounded);
    expect(shareButton, findsOneWidget);
    expect(find.byTooltip('Скопировать ссылку'), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    expect(find.byKey(const Key('player-more-actions')), findsNothing);
  });

  testWidgets(
    'fullscreen controls replace delete with next section and back actions',
    (WidgetTester tester) async {
      final List<String> appControlCalls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('org.localtube.app/app_control'),
        (MethodCall methodCall) async {
          appControlCalls.add(methodCall.method);
          return null;
        },
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('org.localtube.app/app_control'),
          null,
        );
      });

      const String videoIdStr = '1';
      final int videoId = int.parse(videoIdStr);
      final mockController = MockPlayerController(
        PlayerUiState(
          videoId: videoId,
          isLoading: false,
          isPlaying: false,
          isBuffering: false,
          isRecovering: false,
          position: const Duration(seconds: 15),
          duration: const Duration(minutes: 10),
          sourceKind: null,
          bookmarks: const [],
          navigationEntries: <PlayerNavigationEntry>[
            PlayerNavigationEntry(
              id: 7,
              fromPosition: const Duration(seconds: 5),
              toPosition: const Duration(seconds: 15),
              createdAtUtc: DateTime.utc(2026, 4, 24),
            ),
          ],
        ),
      );

      await tester.pumpWidget(
        buildPlayerPage(
          videoId: videoIdStr,
          controller: mockController,
          extractTimestampsUseCase: ExtractTimestampsUseCase(),
          jumpToNearestTimestampUseCase: JumpToNearestTimestampUseCase(),
        ),
      );
      await tester.pump();

      await tester.tap(find.byTooltip('На весь экран'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final Offset playerCenter =
          tester.getCenter(find.byType(GestureDetector).last);
      await tester.tapAt(playerCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(playerCenter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byTooltip('Следующая глава'), findsOneWidget);
      expect(find.byTooltip('Вернуться назад'), findsOneWidget);
      expect(find.byTooltip('Пауза и свернуть'), findsOneWidget);
      expect(find.byTooltip('Свернуть'), findsOneWidget);

      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byTooltip('Следующая глава'),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed!();
      await tester.pump();
      expect(mockController.lastSeekPosition, const Duration(seconds: 40));
      expect(mockController.lastSeekTrackNavigation, true);

      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byTooltip('Вернуться назад'),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed!();
      await tester.pump();
      expect(mockController.lastSeekToNavigationOriginId, 7);

      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byTooltip('Пауза и свернуть'),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed!();
      await tester.pump();
      expect(mockController.pauseCallCount, 1);
      expect(appControlCalls, <String>['moveToBackground']);

      tester
          .widget<IconButton>(
            find.ancestor(
              of: find.byTooltip('Свернуть'),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed!();
      await tester.pump();
      expect(mockController.pauseCallCount, 1);
      expect(
        appControlCalls,
        <String>['moveToBackground', 'moveToBackground'],
      );
    },
  );

  testWidgets(
    'locked fullscreen shows a live read-only timeline and hides it with the lock button',
    (WidgetTester tester) async {
      const String videoIdStr = '1';
      final MockPlayerController mockController = MockPlayerController(
        const PlayerUiState(
          videoId: 1,
          isLoading: false,
          isPlaying: true,
          isBuffering: false,
          isRecovering: false,
          position: Duration(seconds: 15),
          duration: Duration(minutes: 10),
          sourceKind: null,
          bookmarks: <BookmarkItem>[],
          navigationEntries: <PlayerNavigationEntry>[],
        ),
      );

      await tester.pumpWidget(
        buildPlayerPage(videoId: videoIdStr, controller: mockController),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('На весь экран'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final Finder fullscreenGestureDetector = find.byKey(
        const Key('fullscreen-player-gesture-area'),
      );
      final Offset playerCenter = tester.getCenter(fullscreenGestureDetector);
      await tester.tapAt(playerCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(playerCenter);
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byTooltip('Заблокировать экран'), findsOneWidget);
      await tester.tap(find.byTooltip('Заблокировать экран'));
      await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));

      expect(find.byTooltip('Разблокировать экран'), findsOneWidget);
      expect(find.byTooltip('Пауза'), findsNothing);
      expect(find.byTooltip('Следующая глава'), findsNothing);
      expect(find.byTooltip('Выйти из полноэкранного режима'), findsNothing);
      expect(find.byType(Slider), findsOneWidget);
      expect(tester.widget<Slider>(find.byType(Slider)).value, 15);
      expect(tester.widget<Slider>(find.byType(Slider)).max, 600);
      expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
      expect(tester.widget<Slider>(find.byType(Slider)).onChangeEnd, isNull);
      expect(find.text('00:15'), findsOneWidget);
      expect(find.text('10:00'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      expect(find.byTooltip('Разблокировать экран'), findsNothing);
      expect(find.byType(Slider), findsNothing);
      expect(find.text('00:15'), findsNothing);
      expect(find.text('10:00'), findsNothing);

      mockController.updatePosition(const Duration(seconds: 30));
      await tester.pump();
      await tester.tapAt(playerCenter);
      await tester.pump();
      expect(mockController.togglePlaybackCallCount, 0);
      expect(find.byTooltip('Разблокировать экран'), findsOneWidget);
      expect(tester.widget<Slider>(find.byType(Slider)).value, 30);
      expect(find.text('00:30'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 4999));
      expect(find.byTooltip('Разблокировать экран'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.byTooltip('Разблокировать экран'), findsNothing);
      expect(find.byType(Slider), findsNothing);

      await tester.tapAt(playerCenter);
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      await tester.tapAt(playerCenter);
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(find.byTooltip('Разблокировать экран'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      expect(mockController.togglePlaybackCallCount, 0);

      mockController.updatePosition(const Duration(seconds: 45));
      await tester.pump();
      expect(tester.widget<Slider>(find.byType(Slider)).value, 45);
      expect(find.text('00:45'), findsOneWidget);
      expect(find.text('00:30'), findsNothing);

      final Offset timelineCenter = tester.getCenter(find.byType(Slider));
      await tester.tapAt(timelineCenter + const Offset(100, 0));
      await tester.pump();
      await tester.dragFrom(timelineCenter, const Offset(200, 0));
      await tester.pump();
      await tester.tapAt(playerCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(playerCenter);
      await tester.pump();
      expect(mockController.lastSeekPosition, isNull);
      expect(mockController.togglePlaybackCallCount, 0);
      expect(tester.widget<Slider>(find.byType(Slider)).value, 45);
      expect(find.byTooltip('Разблокировать экран'), findsOneWidget);
      expect(find.byTooltip('Пауза'), findsNothing);

      await tester.tap(find.byTooltip('Разблокировать экран'));
      await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));

      expect(find.byTooltip('Заблокировать экран'), findsOneWidget);
      expect(find.byTooltip('Пауза'), findsOneWidget);
      expect(find.byTooltip('Выйти из полноэкранного режима'), findsOneWidget);
      // Unlocked, the volume is back beside the timeline.
      expect(find.byKey(PlayerVolumeControl.sliderKey), findsOneWidget);
      final Finder timeline = find.byWidgetPredicate(
        (Widget widget) =>
            widget is Slider && widget.key != PlayerVolumeControl.sliderKey,
      );
      expect(tester.widget<Slider>(timeline).onChanged, isNotNull);
      expect(tester.widget<Slider>(timeline).onChangeEnd, isNotNull);

      await tester.drag(timeline, const Offset(200, 0));
      await tester.pump();
      expect(mockController.lastSeekPosition, isNotNull);
      expect(mockController.lastSeekPosition!.inSeconds, greaterThan(45));

      await tester.tapAt(playerCenter);
      await tester.pump(const Duration(milliseconds: 350));
      expect(mockController.togglePlaybackCallCount, 1);
    },
  );

  /// A 1920x1080 video that is ready to play. It never reaches a platform player: the page only
  /// reads its size, and an uninitialized player id renders nothing.
  VideoPlayerController initializedVideo() {
    final VideoPlayerController video = VideoPlayerController.networkUrl(
      Uri.parse('https://example.invalid/video.mp4'),
    );
    video.value = const VideoPlayerValue(
      duration: Duration(minutes: 10),
      size: Size(1920, 1080),
      isInitialized: true,
    );
    return video;
  }

  void setWindowSize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
  }

  /// Records what the player asks of the Windows window.
  List<MethodCall> recordWindowCalls() {
    final List<MethodCall> calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlayerWindowFullscreen.channel,
            (MethodCall call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(PlayerWindowFullscreen.channel, null);
    });
    return calls;
  }

  /// Lets a route transition finish. Fullscreen without a video shows an endless spinner, so it
  /// never settles on its own.
  Future<void> finishTransition(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> pressCtrlF(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await finishTransition(tester);
  }

  testWidgets(
    'the video and its controls fit the window without scrolling and follow its size',
    (WidgetTester tester) async {
      addTearDown(tester.view.reset);
      setWindowSize(tester, const Size(1280, 720));
      final MockPlayerController controller = buildLocalPlayer()
        ..fakeVideoController = initializedVideo();

      await tester.pumpWidget(
        buildPlayerPage(videoId: '42', controller: controller),
      );
      await tester.pumpAndSettle();

      void expectFitsWindow(double windowHeight) {
        final Rect video = tester.getRect(find.byKey(playerVideoSurfaceKey));
        expect(video.top, greaterThanOrEqualTo(0));
        expect(video.width / video.height, closeTo(16 / 9, 0.01));
        for (final String tooltip in <String>[
          'Назад на 10 с',
          'Вперёд на 10 с',
          'Закладка',
          'На весь экран',
          'Скопировать ссылку',
          'Удалить',
        ]) {
          expect(
            tester.getRect(find.byTooltip(tooltip)).bottom,
            lessThanOrEqualTo(windowHeight),
            reason: '$tooltip is below the window',
          );
        }
        expect(
          tester.getRect(find.byTooltip('Пауза')).bottom,
          lessThanOrEqualTo(windowHeight),
        );
      }

      expectFitsWindow(720);
      final double heightAt720 =
          tester.getSize(find.byKey(playerVideoSurfaceKey)).height;
      // The full width would make the video 711px tall and push the controls off the window.
      expect(heightAt720, lessThan(500));

      setWindowSize(tester, const Size(1600, 1000));
      await tester.pumpAndSettle();
      expectFitsWindow(1000);
      expect(
        tester.getSize(find.byKey(playerVideoSurfaceKey)).height,
        greaterThan(heightAt720),
      );
    },
  );

  testWidgets(
    'Ctrl+F puts the Windows window in fullscreen and takes it back out',
    (WidgetTester tester) async {
      final List<MethodCall> windowCalls = recordWindowCalls();
      await tester.pumpWidget(
        buildPlayerPage(videoId: '42', controller: buildLocalPlayer()),
      );
      await tester.pumpAndSettle();
      final Finder fullscreen = find.byKey(
        const Key('fullscreen-player-gesture-area'),
      );

      await pressCtrlF(tester);
      expect(fullscreen, findsOneWidget);
      expect(
        windowCalls.map((MethodCall call) => call.method).toList(),
        <String>['setFullScreen'],
      );
      expect(windowCalls.single.arguments, isTrue);

      await pressCtrlF(tester);
      expect(fullscreen, findsNothing);
      expect(
        windowCalls.map((MethodCall call) => call.arguments).toList(),
        <Object?>[true, false],
      );

      // The page has the keyboard back: Ctrl+F opens fullscreen again, and Escape leaves it.
      await pressCtrlF(tester);
      expect(fullscreen, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransition(tester);
      expect(fullscreen, findsNothing);
      expect(
        windowCalls.map((MethodCall call) => call.arguments).toList(),
        <Object?>[true, false, true, false],
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'other platforms leave the window alone in fullscreen',
    (WidgetTester tester) async {
      final List<MethodCall> windowCalls = recordWindowCalls();
      await tester.pumpWidget(
        buildPlayerPage(videoId: '42', controller: buildLocalPlayer()),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('На весь экран'));
      await finishTransition(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransition(tester);

      expect(find.byKey(const Key('fullscreen-player-gesture-area')), findsNothing);
      expect(windowCalls, isEmpty);
    },
  );

  testWidgets('Space plays or pauses on the page and in fullscreen',
      (WidgetTester tester) async {
    final MockPlayerController controller = buildLocalPlayer();
    await tester.pumpWidget(
      buildPlayerPage(videoId: '42', controller: controller),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(controller.togglePlaybackCallCount, 1);

    await tester.tap(find.byTooltip('На весь экран'));
    await finishTransition(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(controller.togglePlaybackCallCount, 2);
  });

  testWidgets(
    'a mouse brings the fullscreen controls up and they go once it rests',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        buildPlayerPage(videoId: '42', controller: buildLocalPlayer()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('На весь экран'));
      await finishTransition(tester);
      expect(find.byTooltip('Выйти из полноэкранного режима'), findsNothing);

      final TestGesture mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
      );
      await mouse.addPointer(location: const Offset(400, 40));
      addTearDown(mouse.removePointer);
      await mouse.moveTo(const Offset(420, 50));
      await tester.pump();
      expect(find.byTooltip('Выйти из полноэкранного режима'), findsOneWidget);

      await tester.pump(const Duration(seconds: 4));
      expect(find.byTooltip('Выйти из полноэкранного режима'), findsNothing);
    },
  );

  testWidgets(
      'Завершить просмотр marks the video, asks for a Rating, '
      'then closes the player without asking about deleting',
      (WidgetTester tester) async {
    final MockPlayerController controller = buildLocalPlayer();
    final RecordingNotesRepository notes =
        await openPlayerFromHome(tester, controller);

    await tester.ensureVisible(find.byKey(finishViewingButtonKey));
    await tester.tap(find.byKey(finishViewingButtonKey));
    await tester.pumpAndSettle();

    expect(controller.finishViewingCallCount, 1);
    expect(find.text('Оцените видео'), findsOneWidget);
    expect(find.text('Лекция'), findsWidgets);

    await tester.tap(find.byKey(RatingDialog.scoreKey(8)));
    await tester.enterText(find.byKey(RatingDialog.reviewFieldKey), 'Про реакторы');
    await tester.pump();
    await tester.tap(find.byKey(RatingDialog.saveKey));
    await tester.pumpAndSettle();

    expect(notes.savedRatings, <int?>[8]);
    expect(notes.savedReviews, <String>['Про реакторы']);
    // Deleting is offered in the Rating dialog itself, so no second dialog follows.
    expect(find.text('Удалить файл?'), findsNothing);
    expect(find.byType(PlayerPage), findsNothing);
    expect(find.text('Open player'), findsOneWidget);
  });

  testWidgets('✕ closes the Rating unsaved and the player with it',
      (WidgetTester tester) async {
    final MockPlayerController controller = buildLocalPlayer();
    final RecordingNotesRepository notes = await openPlayerFromHome(
      tester,
      controller,
      currentNotes: const VideoNotes(videoId: 42, rating: 6, review: 'Было'),
    );

    await tester.ensureVisible(find.byKey(finishViewingButtonKey));
    await tester.tap(find.byKey(finishViewingButtonKey));
    await tester.pumpAndSettle();

    // What was given before is shown to start with.
    expect(
      tester.widget<ChoiceChip>(find.byKey(RatingDialog.scoreKey(6))).selected,
      isTrue,
    );
    expect(find.text('Было'), findsOneWidget);

    // A change that is not saved is lost on ✕.
    await tester.tap(find.byKey(RatingDialog.scoreKey(9)));
    await tester.pump();
    await tester.tap(find.byKey(RatingDialog.closeKey));
    await tester.pumpAndSettle();
    expect(notes.savedRatings, isEmpty);
    expect(notes.savedReviews, isEmpty);
    expect(notes.events, isEmpty);
    expect(find.text('Удалить файл?'), findsNothing);
    expect(find.byType(PlayerPage), findsNothing);
  });

  testWidgets('taking back a Rating and erasing the Review saves them as cleared',
      (WidgetTester tester) async {
    final MockPlayerController controller = buildLocalPlayer();
    final RecordingNotesRepository notes = await openPlayerFromHome(
      tester,
      controller,
      currentNotes: const VideoNotes(videoId: 42, rating: 6, review: 'Было'),
    );
    await tester.ensureVisible(find.byKey(finishViewingButtonKey));
    await tester.tap(find.byKey(finishViewingButtonKey));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(RatingDialog.scoreKey(6)));
    await tester.enterText(find.byKey(RatingDialog.reviewFieldKey), '');
    await tester.pump();
    await tester.tap(find.byKey(RatingDialog.saveKey));
    await tester.pumpAndSettle();

    expect(notes.savedRatings, <int?>[null]);
    expect(notes.savedReviews, <String>['']);
  });

  testWidgets(
      'a video not on the device offers only the server delete, asks first, '
      'saves the Rating and closes the player', (WidgetTester tester) async {
    final MockPlayerController controller = buildLocalPlayer();
    Object? closedWith;
    final RecordingNotesRepository notes = await openPlayerFromHome(
      tester,
      controller,
      onPlayerClosed: (Object? result) => closedWith = result,
    );
    await tester.ensureVisible(find.byKey(finishViewingButtonKey));
    await tester.tap(find.byKey(finishViewingButtonKey));
    await tester.pumpAndSettle();

    expect(find.byKey(RatingDialog.deleteDownloadKey), findsNothing);
    expect(find.byTooltip('Удалить с сервера'), findsOneWidget);

    await tester.tap(find.byKey(RatingDialog.scoreKey(4)));
    await tester.pump();
    await tester.tap(find.byKey(RatingDialog.deleteFromServerKey));
    await tester.pumpAndSettle();
    expect(find.text('Удалить видео с сервера?'), findsOneWidget);
    expect(
      find.text('Видео исчезнет из библиотеки на всех устройствах.'),
      findsOneWidget,
    );

    // Cancelling keeps the Rating dialog and deletes nothing.
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(find.text('Оцените видео'), findsOneWidget);
    expect(notes.events, isEmpty);

    await tester.tap(find.byKey(RatingDialog.deleteFromServerKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(RatingDialog.deleteFromServerConfirmKey));
    await tester.pumpAndSettle();

    expect(notes.events, <String>['save rating 4', 'delete server 42']);
    expect(find.text('Удалить файл?'), findsNothing);
    expect(find.byType(PlayerPage), findsNothing);
    expect(closedWith, PlayerNavigationResult.deletedServer);
  });

  testWidgets('a downloaded video can drop its copy from the Rating dialog',
      (WidgetTester tester) async {
    final MockPlayerController controller = buildLocalPlayer();
    Object? closedWith;
    final RecordingNotesRepository notes = await openPlayerFromHome(
      tester,
      controller,
      downloaded: true,
      onPlayerClosed: (Object? result) => closedWith = result,
    );
    await tester.ensureVisible(find.byKey(finishViewingButtonKey));
    await tester.tap(find.byKey(finishViewingButtonKey));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Удалить скачанное'), findsOneWidget);

    await tester.enterText(find.byKey(RatingDialog.reviewFieldKey), 'Пересмотрю');
    await tester.pump();
    await tester.tap(find.byKey(RatingDialog.deleteDownloadKey));
    await tester.pumpAndSettle();

    expect(notes.events, <String>['save review Пересмотрю', 'delete local 42']);
    expect(find.text('Удалить файл?'), findsNothing);
    expect(find.byType(PlayerPage), findsNothing);
    expect(closedWith, PlayerNavigationResult.deletedLocal);
  });

  testWidgets(
      'the server delete of a downloaded video warns about the copy and deletes both',
      (WidgetTester tester) async {
    final MockPlayerController controller = buildLocalPlayer();
    Object? closedWith;
    final RecordingNotesRepository notes = await openPlayerFromHome(
      tester,
      controller,
      downloaded: true,
      onPlayerClosed: (Object? result) => closedWith = result,
    );
    await tester.ensureVisible(find.byKey(finishViewingButtonKey));
    await tester.tap(find.byKey(finishViewingButtonKey));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(RatingDialog.deleteFromServerKey));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Видео исчезнет из библиотеки на всех устройствах. '
        'Скачанная копия тоже будет удалена.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(RatingDialog.deleteFromServerConfirmKey));
    await tester.pumpAndSettle();

    // Nothing was changed, so nothing is saved before the delete.
    expect(notes.events, <String>['delete server 42', 'delete local 42']);
    expect(find.byType(PlayerPage), findsNothing);
    expect(closedWith, PlayerNavigationResult.deletedEverywhere);
  });

  testWidgets('a failed delete keeps the Rating dialog open with the reason',
      (WidgetTester tester) async {
    final MockPlayerController controller = buildLocalPlayer();
    final List<String> events = <String>[];
    final RecordingCatalogRepository catalog = RecordingCatalogRepository(
      events,
      serverFailure: const NetworkFailure('Сервер недоступен'),
    );
    await openPlayerFromHome(tester, controller, catalog: catalog);
    await tester.ensureVisible(find.byKey(finishViewingButtonKey));
    await tester.tap(find.byKey(finishViewingButtonKey));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(RatingDialog.deleteFromServerKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(RatingDialog.deleteFromServerConfirmKey));
    await tester.pumpAndSettle();

    expect(events, <String>['delete server 42']);
    expect(find.text('Оцените видео'), findsOneWidget);
    expect(find.text('Сервер недоступен'), findsOneWidget);
    expect(find.byType(PlayerPage), findsOneWidget);

    // Closing after the failure still ends the viewing.
    await tester.tap(find.byKey(RatingDialog.closeKey));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerPage), findsNothing);
  });

  testWidgets('Завершить просмотр in fullscreen leaves it and finishes on the page',
      (WidgetTester tester) async {
    final MockPlayerController controller = buildLocalPlayer();
    final RecordingNotesRepository notes =
        await openPlayerFromHome(tester, controller);

    await tester.ensureVisible(find.byTooltip('На весь экран'));
    await tester.tap(find.byTooltip('На весь экран'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final Offset center =
        tester.getCenter(find.byKey(const Key('fullscreen-player-gesture-area')));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 350));

    await tester.tap(find.byKey(finishViewingButtonKey));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('fullscreen-player-gesture-area')), findsNothing);
    expect(controller.finishViewingCallCount, 1);
    expect(find.text('Оцените видео'), findsOneWidget);

    await tester.tap(find.byKey(RatingDialog.scoreKey(10)));
    await tester.pump();
    await tester.tap(find.byKey(RatingDialog.saveKey));
    await tester.pumpAndSettle();
    expect(notes.savedRatings, <int?>[10]);
    expect(notes.savedReviews, isEmpty);
    expect(find.text('Удалить файл?'), findsNothing);
    expect(find.byType(PlayerPage), findsNothing);
  });

  testWidgets(
      'a video with notes that played to its end gets the same Rating dialog; '
      '✕ leaves the player open and a delete closes it',
      (WidgetTester tester) async {
    final MockPlayerController controller = buildLocalPlayer();
    Object? closedWith;
    final RecordingNotesRepository notes = await openPlayerFromHome(
      tester,
      controller,
      downloaded: true,
      postViewing: true,
      onPlayerClosed: (Object? result) => closedWith = result,
    );

    final Duration end = controller.state.duration;
    controller.updatePosition(end);
    await tester.pumpAndSettle();
    expect(find.byType(RatingDialog), findsOneWidget);
    expect(find.text('Темы'), findsOneWidget);
    expect(find.text('Удалить файл?'), findsNothing);

    await tester.tap(find.byKey(RatingDialog.closeKey));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerPage), findsOneWidget);
    expect(notes.events, isEmpty);

    controller.updatePosition(Duration.zero);
    await tester.pump();
    controller.updatePosition(end);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(RatingDialog.scoreKey(5)));
    await tester.pump();
    await tester.tap(find.byKey(RatingDialog.deleteDownloadKey));
    await tester.pumpAndSettle();
    expect(notes.events, <String>['save rating 5', 'delete local 42']);
    expect(find.byType(PlayerPage), findsNothing);
    expect(closedWith, PlayerNavigationResult.deletedLocal);
  });

  testWidgets('a video with notes that ended in fullscreen is rated and deleted there',
      (WidgetTester tester) async {
    final MockPlayerController controller = buildLocalPlayer();
    Object? closedWith;
    final RecordingNotesRepository notes = await openPlayerFromHome(
      tester,
      controller,
      postViewing: true,
      onPlayerClosed: (Object? result) => closedWith = result,
    );
    await tester.ensureVisible(find.byTooltip('На весь экран'));
    await tester.tap(find.byTooltip('На весь экран'));
    await finishTransition(tester);

    controller.updatePosition(controller.state.duration);
    await finishTransition(tester);
    await finishTransition(tester);
    expect(find.byType(RatingDialog), findsOneWidget);
    expect(find.text('Темы'), findsOneWidget);

    await tester.tap(find.byKey(RatingDialog.deleteFromServerKey));
    await finishTransition(tester);
    await tester.tap(find.byKey(RatingDialog.deleteFromServerConfirmKey));
    await finishTransition(tester);
    await tester.pumpAndSettle();
    expect(notes.events, <String>['delete server 42']);
    expect(find.byType(PlayerPage), findsNothing);
    expect(closedWith, PlayerNavigationResult.deletedServer);
  });

  testWidgets('a video with notes that ended under the screen lock is rated on unlock',
      (WidgetTester tester) async {
    final MockPlayerController controller = buildLocalPlayer();
    await openPlayerFromHome(tester, controller, postViewing: true);
    await tester.ensureVisible(find.byTooltip('На весь экран'));
    await tester.tap(find.byTooltip('На весь экран'));
    await finishTransition(tester);
    final Offset center =
        tester.getCenter(find.byKey(const Key('fullscreen-player-gesture-area')));
    // A double tap brings the controls up.
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.byTooltip('Заблокировать экран'));
    await finishTransition(tester);
    controller.updatePosition(controller.state.duration);
    await finishTransition(tester);
    expect(find.byType(RatingDialog), findsNothing);

    await tester.tap(find.byTooltip('Разблокировать экран'));
    await finishTransition(tester);
    await finishTransition(tester);
    expect(find.byType(RatingDialog), findsOneWidget);
    expect(find.text('Удалить файл?'), findsNothing);
  });

  testWidgets('other videos keep the usual choices at their end',
      (WidgetTester tester) async {
    final MockPlayerController controller = buildLocalPlayer();
    await openPlayerFromHome(tester, controller);
    controller.updatePosition(controller.state.duration);
    await tester.pumpAndSettle();
    expect(find.text('Удалить файл?'), findsOneWidget);
    expect(find.byType(RatingDialog), findsNothing);
  });

  testWidgets('the volume control is on the page and in fullscreen',
      (WidgetTester tester) async {
    final MockPlayerController controller = buildLocalPlayer();
    await openPlayerFromHome(tester, controller);
    expect(find.byKey(PlayerVolumeControl.sliderKey), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('На весь экран'));
    await tester.tap(find.byTooltip('На весь экран'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final Offset center =
        tester.getCenter(find.byKey(const Key('fullscreen-player-gesture-area')));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 350));

    expect(
      find.descendant(
        of: find.byKey(const Key('fullscreen-player-gesture-area')),
        matching: find.byKey(PlayerVolumeControl.sliderKey),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(PlayerVolumeControl.muteButtonKey));
    // Fullscreen waits out a double tap before a single one counts.
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));
    expect(find.byTooltip('Включить звук'), findsOneWidget);
  });
}
