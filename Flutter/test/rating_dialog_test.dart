import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localtube_flutter/core/db/app_database.dart';
import 'package:localtube_flutter/core/network/network_status.dart';
import 'package:localtube_flutter/features/notes/data/notes_api.dart';
import 'package:localtube_flutter/features/notes/data/notes_local_store.dart';
import 'package:localtube_flutter/features/notes/data/notes_repository.dart';
import 'package:localtube_flutter/features/notes/data/voice_recorder.dart';
import 'package:localtube_flutter/features/notes/domain/notes_models.dart';
import 'package:localtube_flutter/features/notes/presentation/notes_section.dart';
import 'package:localtube_flutter/features/notes/presentation/rating_dialog.dart';

class _Notes extends NotesRepository {
  _Notes({this.current, this.offline = false, this.drafts_ = const <NoteDraft>[]})
      : super(
          api: NotesApi(Dio()),
          store: NotesLocalStore(AppDatabase(executor: NativeDatabase.memory())),
        );

  final Future<VideoNotes>? current;
  final bool offline;
  final List<NoteDraft> drafts_;
  final List<String> calls = <String>[];

  /// Thrown by the next save of a Rating.
  NotesFailure? ratingFailure;

  @override
  Future<NotesSnapshot> load(int videoId) async => NotesSnapshot(
        notes: await (current ?? Future<VideoNotes>.value(VideoNotes(videoId: videoId))),
        drafts: drafts_,
        offline: offline,
      );

  @override
  Future<List<NoteTopic>> vocabulary() async =>
      const <NoteTopic>[NoteTopic(id: 1, name: 'История')];

  @override
  Future<void> saveRating(int videoId, int? rating) async {
    final NotesFailure? failure = ratingFailure;
    if (failure != null) {
      ratingFailure = null;
      throw failure;
    }
    calls.add('rating $rating');
  }

  @override
  Future<bool> confirmReview(int videoId, String text,
      {int? draftId, String title = ''}) async {
    calls.add(draftId == null ? 'review $text' : 'review $text from $draftId');
    return !offline;
  }

  @override
  Future<void> saveDraftText(int videoId, NoteDraftKind kind, String text,
      {int? draftId, String title = ''}) async {
    calls.add('draft ${kind.name} $text');
  }

  @override
  Future<bool> saveTopics(int videoId,
      {required List<String> topics,
      required bool noTopics,
      String title = ''}) async {
    calls.add('topics ${topics.join(',')} $noTopics');
    return !offline;
  }
}

class _NoMicrophone implements VoiceRecorder {
  @override
  Future<bool> isSupported() async => false;

  @override
  Future<bool> start() async => false;

  @override
  Future<String?> stop() async => null;

  @override
  Future<void> cancel() async {}

  @override
  Stream<void> get interruptions => const Stream<void>.empty();
}

Future<void> _open(
  WidgetTester tester,
  _Notes notes, {
  bool withNotes = false,
  Future<void> Function()? onDeleteDownload,
  Future<void> Function()? onDeleteFromServer,
  bool isDownloaded = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        notesRepositoryProvider.overrideWithValue(notes),
        voiceRecorderProvider.overrideWithValue(_NoMicrophone()),
        networkStatusProvider.overrideWith(
          (Ref ref) => Stream<NetworkStatus>.value(NetworkStatus.online),
        ),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: TextButton(
              onPressed: () => showRatingDialog(
                context: context,
                videoId: 7,
                title: 'Лекция',
                withNotes: withNotes,
                onDeleteDownload: onDeleteDownload,
                onDeleteFromServer: onDeleteFromServer,
                isDownloaded: isDownloaded,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

bool _canSave(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(RatingDialog.saveKey)).onPressed !=
    null;

bool _picked(WidgetTester tester, int score) =>
    tester.widget<ChoiceChip>(find.byKey(RatingDialog.scoreKey(score))).selected;

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

const NotesFailure _noConnection =
    NotesFailure('Нет связи с сервером.', offline: true);

void main() {
  testWidgets('offers ten scores and saves the picked one with the Review',
      (WidgetTester tester) async {
    final _Notes notes = _Notes();
    await _open(tester, notes);

    for (int score = 1; score <= 10; score++) {
      expect(find.byKey(RatingDialog.scoreKey(score)), findsOneWidget);
    }
    expect(_canSave(tester), isFalse);
    // Not a video with «Заметки»: only the Rating and the Review.
    expect(find.text('Темы'), findsNothing);
    expect(find.text('Действие в Telegram'), findsNothing);

    await _tap(tester, RatingDialog.scoreKey(3));
    await tester.enterText(find.byKey(RatingDialog.reviewFieldKey), '  Скучно  ');
    await tester.pump();
    await _tap(tester, RatingDialog.saveKey);

    expect(notes.calls, <String>['review Скучно', 'rating 3']);
    expect(find.byType(RatingDialog), findsNothing);
  });

  testWidgets('with notes, one «Сохранить» saves the Topics too',
      (WidgetTester tester) async {
    final _Notes notes = _Notes(
      current: Future<VideoNotes>.value(const VideoNotes(
        videoId: 7,
        telegramLinked: true,
        aiAvailable: true,
      )),
    );
    await _open(tester, notes, withNotes: true);

    expect(find.text('Темы'), findsOneWidget);
    expect(find.text('Действие в Telegram'), findsOneWidget);
    expect(find.text('Спросить про видео'), findsOneWidget);
    // Both start folded.
    expect(find.text('Сформулировать'), findsNothing);
    expect(find.text('Отправить'), findsNothing);
    expect(find.text('Сохранить темы'), findsNothing);
    expect(find.text('Сохранить отзыв'), findsNothing);
    expect(find.text('Сохранить'), findsOneWidget);

    await tester.ensureVisible(find.text('Без тем'));
    await tester.tap(find.text('Без тем'));
    await tester.pump();
    await _tap(tester, RatingDialog.saveKey);

    expect(notes.calls, <String>['topics  true']);
    expect(find.byType(RatingDialog), findsNothing);
  });

  testWidgets('a typed but unsent Action and question are kept as Drafts',
      (WidgetTester tester) async {
    final _Notes notes = _Notes(
      current: Future<VideoNotes>.value(const VideoNotes(
        videoId: 7,
        telegramLinked: true,
        aiAvailable: true,
      )),
    );
    await _open(tester, notes, withNotes: true);

    await _tap(tester, RatingDialog.scoreKey(8));
    for (final Key fold in <Key>[
      NotesContent.actionFoldKey,
      NotesContent.askFoldKey,
    ]) {
      await tester.ensureVisible(find.byKey(fold));
      await tester.pumpAndSettle();
      await _tap(tester, fold);
    }
    await tester.enterText(
        find.widgetWithText(TextField, 'Что сделать по итогам видео'), 'Купить');
    await tester.enterText(
        find.widgetWithText(TextField, 'Вопрос по содержанию видео'), 'Кто?');
    await tester.pump();
    await _tap(tester, RatingDialog.saveKey);

    expect(notes.calls,
        <String>['rating 8', 'draft action Купить', 'draft query Кто?']);
    expect(find.byType(RatingDialog), findsNothing);
    expect(find.text('Неотправленное сохранено в черновиках.'), findsOneWidget);
  });

  testWidgets('the title buttons and «Сохранить» stay put while notes scroll',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _open(
      tester,
      _Notes(),
      withNotes: true,
      onDeleteDownload: () async {},
      onDeleteFromServer: () async {},
      isDownloaded: true,
    );

    final List<Key> pinned = <Key>[
      RatingDialog.deleteDownloadKey,
      RatingDialog.deleteFromServerKey,
      RatingDialog.closeKey,
      RatingDialog.saveKey,
    ];
    final List<Offset> before = <Offset>[
      for (final Key key in pinned) tester.getCenter(find.byKey(key)),
    ];
    final Offset score = tester.getCenter(find.byKey(RatingDialog.scoreKey(1)));
    await tester.dragFrom(
        tester.getCenter(find.text('Лекция')), const Offset(0, -300));
    await tester.pumpAndSettle();

    expect(tester.getCenter(find.byKey(RatingDialog.scoreKey(1))),
        isNot(score));
    for (int i = 0; i < pinned.length; i++) {
      expect(tester.getCenter(find.byKey(pinned[i])), before[i]);
      expect(find.byKey(pinned[i]).hitTestable(), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a Review Draft is used and confirmed as that Draft',
      (WidgetTester tester) async {
    final _Notes notes = _Notes(
      drafts_: <NoteDraft>[
        NoteDraft(
          id: 5,
          videoId: 7,
          kind: NoteDraftKind.review,
          status: NoteDraftStatus.ready,
          text: 'Из черновика',
          createdAt: DateTime(2026),
        ),
      ],
    );
    await _open(tester, notes);

    await tester.tap(find.text('Использовать'));
    await tester.pumpAndSettle();
    await _tap(tester, RatingDialog.saveKey);
    expect(notes.calls, <String>['review Из черновика from 5']);
  });

  testWidgets('using a question Draft opens its folded section',
      (WidgetTester tester) async {
    await _open(
      tester,
      _Notes(
        current: Future<VideoNotes>.value(const VideoNotes(
          videoId: 7,
          telegramLinked: true,
          aiAvailable: true,
        )),
        drafts_: <NoteDraft>[
          NoteDraft(
            id: 6,
            videoId: 7,
            kind: NoteDraftKind.query,
            status: NoteDraftStatus.ready,
            text: 'Кто автор?',
            createdAt: DateTime(2026),
          ),
        ],
      ),
      withNotes: true,
    );
    expect(find.text('Отправить'), findsNothing);

    await tester.tap(find.text('Использовать'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, 'Кто автор?'), findsOneWidget);
    expect(find.text('Отправить'), findsOneWidget);
  });

  testWidgets('offline, the Review is kept as a Draft and the person is told',
      (WidgetTester tester) async {
    final _Notes notes = _Notes(offline: true);
    await _open(tester, notes);

    await tester.enterText(find.byKey(RatingDialog.reviewFieldKey), 'Потом');
    await tester.pump();
    await _tap(tester, RatingDialog.saveKey);

    expect(notes.calls, <String>['review Потом']);
    expect(find.byType(RatingDialog), findsNothing);
    expect(find.text('Нет связи с сервером. Сохранено как черновик.'),
        findsOneWidget);
  });

  testWidgets('a failed save stays open and sends again only what was not saved',
      (WidgetTester tester) async {
    final _Notes notes = _Notes()..ratingFailure = _noConnection;
    await _open(tester, notes);

    await _tap(tester, RatingDialog.scoreKey(9));
    await tester.enterText(find.byKey(RatingDialog.reviewFieldKey), 'Отлично');
    await tester.pump();
    await _tap(tester, RatingDialog.saveKey);

    expect(find.byType(RatingDialog), findsOneWidget);
    expect(find.text('Нет связи с сервером.'), findsOneWidget);
    expect(find.text('Отлично'), findsOneWidget);
    expect(_picked(tester, 9), isTrue);

    await _tap(tester, RatingDialog.saveKey);
    expect(notes.calls, <String>['review Отлично', 'rating 9']);
    expect(find.byType(RatingDialog), findsNothing);
  });

  testWidgets('what arrives late does not overwrite what the person started',
      (WidgetTester tester) async {
    final Completer<VideoNotes> late = Completer<VideoNotes>();
    final _Notes notes = _Notes(current: late.future);
    await _open(tester, notes, withNotes: true);

    // Topics replace the saved ones, so they wait for those to be known.
    expect(find.text('Темы'), findsNothing);
    await tester.tap(find.byKey(RatingDialog.scoreKey(7)));
    await tester.enterText(find.byKey(RatingDialog.reviewFieldKey), 'Новое');
    late.complete(const VideoNotes(
      videoId: 7,
      rating: 2,
      review: 'Старое',
      topics: <NoteTopic>[NoteTopic(id: 1, name: 'История')],
    ));
    await tester.pumpAndSettle();

    expect(_picked(tester, 7), isTrue);
    expect(find.text('Новое'), findsOneWidget);
    expect(find.text('История'), findsOneWidget);
    await _tap(tester, RatingDialog.saveKey);
    expect(notes.calls, <String>['review Новое', 'rating 7']);
  });

  testWidgets('✕ closes with nothing saved, even after a change',
      (WidgetTester tester) async {
    final _Notes notes = _Notes();
    await _open(tester, notes);

    expect(find.byKey(RatingDialog.deleteDownloadKey), findsNothing);
    expect(find.byKey(RatingDialog.deleteFromServerKey), findsNothing);
    expect(find.byTooltip('Закрыть'), findsOneWidget);

    await _tap(tester, RatingDialog.scoreKey(4));
    await _tap(tester, RatingDialog.closeKey);

    expect(notes.calls, isEmpty);
    expect(find.byType(RatingDialog), findsNothing);
  });

  testWidgets('«Удалить скачанное» saves the change first, then deletes and closes',
      (WidgetTester tester) async {
    final _Notes notes = _Notes();
    final List<String> calls = notes.calls;
    await _open(
      tester,
      notes,
      onDeleteDownload: () async => calls.add('delete download'),
      onDeleteFromServer: () async => calls.add('delete server'),
      isDownloaded: true,
    );

    expect(find.byTooltip('Удалить скачанное'), findsOneWidget);
    expect(find.byTooltip('Удалить с сервера'), findsOneWidget);
    final ThemeData theme =
        Theme.of(tester.element(find.byType(RatingDialog)));
    expect(
      tester.widget<IconButton>(find.byKey(RatingDialog.deleteDownloadKey)).color,
      theme.colorScheme.error,
    );

    await tester.tap(find.byKey(RatingDialog.scoreKey(7)));
    await tester.pump();
    await tester.tap(find.byKey(RatingDialog.deleteDownloadKey));
    await tester.pumpAndSettle();

    expect(calls, <String>['rating 7', 'delete download']);
    expect(find.byType(RatingDialog), findsNothing);
  });

  testWidgets('an unchanged Rating is not saved before a delete',
      (WidgetTester tester) async {
    final _Notes notes = _Notes();
    final List<String> calls = notes.calls;
    await _open(
      tester,
      notes,
      onDeleteDownload: () async => calls.add('delete download'),
    );

    await tester.tap(find.byKey(RatingDialog.deleteDownloadKey));
    await tester.pumpAndSettle();

    expect(calls, <String>['delete download']);
  });

  testWidgets('«Удалить с сервера» asks first; cancelling keeps the Rating dialog',
      (WidgetTester tester) async {
    final _Notes notes = _Notes();
    final List<String> calls = notes.calls;
    await _open(
      tester,
      notes,
      onDeleteFromServer: () async => calls.add('delete server'),
    );

    // Not downloaded: only the server delete is offered.
    expect(find.byKey(RatingDialog.deleteDownloadKey), findsNothing);

    await tester.enterText(find.byKey(RatingDialog.reviewFieldKey), 'Хорошо');
    await tester.pump();
    await tester.tap(find.byKey(RatingDialog.deleteFromServerKey));
    await tester.pumpAndSettle();

    expect(find.text('Удалить видео с сервера?'), findsOneWidget);
    expect(
      find.text('Видео исчезнет из библиотеки на всех устройствах.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(find.byType(RatingDialog), findsOneWidget);
    expect(find.text('Хорошо'), findsOneWidget);

    await tester.tap(find.byKey(RatingDialog.deleteFromServerKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(RatingDialog.deleteFromServerConfirmKey));
    await tester.pumpAndSettle();

    expect(calls, <String>['review Хорошо', 'delete server']);
    expect(find.byType(RatingDialog), findsNothing);
  });

  testWidgets('the server delete warns that the downloaded copy goes too',
      (WidgetTester tester) async {
    await _open(
      tester,
      _Notes(),
      onDeleteDownload: () async {},
      onDeleteFromServer: () async {},
      isDownloaded: true,
    );

    await tester.tap(find.byKey(RatingDialog.deleteFromServerKey));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Видео исчезнет из библиотеки на всех устройствах. '
        'Скачанная копия тоже будет удалена.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a failed delete stays open with the reason and does not save twice',
      (WidgetTester tester) async {
    final _Notes notes = _Notes();
    int deletes = 0;
    await _open(
      tester,
      notes,
      onDeleteDownload: () async {
        deletes++;
        if (deletes == 1) {
          throw const RatingDialogDeleteFailure('Файл занят.');
        }
      },
    );

    await tester.tap(find.byKey(RatingDialog.scoreKey(5)));
    await tester.pump();
    await tester.tap(find.byKey(RatingDialog.deleteDownloadKey));
    await tester.pumpAndSettle();

    expect(find.byType(RatingDialog), findsOneWidget);
    expect(find.text('Файл занят.'), findsOneWidget);
    expect(notes.calls, <String>['rating 5']);

    await tester.tap(find.byKey(RatingDialog.deleteDownloadKey));
    await tester.pumpAndSettle();
    expect(notes.calls, <String>['rating 5']);
    expect(deletes, 2);
    expect(find.byType(RatingDialog), findsNothing);
  });

  testWidgets('a failed save before a delete deletes nothing',
      (WidgetTester tester) async {
    int deletes = 0;
    await _open(
      tester,
      _Notes()..ratingFailure = _noConnection,
      onDeleteDownload: () async => deletes++,
    );

    await tester.tap(find.byKey(RatingDialog.scoreKey(2)));
    await tester.pump();
    await tester.tap(find.byKey(RatingDialog.deleteDownloadKey));
    await tester.pumpAndSettle();

    expect(deletes, 0);
    expect(find.byType(RatingDialog), findsOneWidget);
    expect(find.text('Нет связи с сервером.'), findsOneWidget);
  });

  test('a Rating is read from the server only inside the scale', () {
    expect(VideoNotes.fromJson(<String, dynamic>{'videoId': 1, 'rating': 8}).rating, 8);
    expect(VideoNotes.fromJson(<String, dynamic>{'videoId': 1, 'rating': null}).rating, isNull);
    expect(VideoNotes.fromJson(<String, dynamic>{'videoId': 1, 'rating': 0}).rating, isNull);
    expect(VideoNotes.fromJson(<String, dynamic>{'videoId': 1, 'rating': 11}).rating, isNull);
    expect(
      VideoNotes.fromJson(
        const VideoNotes(videoId: 1, rating: 5).toJson(),
      ).rating,
      5,
    );
  });
}
