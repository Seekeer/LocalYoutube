import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localtube_flutter/features/notes/domain/notes_models.dart';
import 'package:localtube_flutter/features/notes/presentation/rating_dialog.dart';

Future<void> _open(
  WidgetTester tester, {
  required Future<void> Function(RatingDialogResult result) onSave,
  Future<VideoNotes?>? current,
  Future<void> Function()? onDeleteDownload,
  Future<void> Function()? onDeleteFromServer,
  bool isDownloaded = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => RatingDialog(
                title: 'Лекция',
                current: current,
                onSave: onSave,
                onDeleteDownload: onDeleteDownload,
                onDeleteFromServer: onDeleteFromServer,
                isDownloaded: isDownloaded,
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('offers ten scores and saves the picked one with the Review',
      (WidgetTester tester) async {
    RatingDialogResult? saved;
    await _open(tester, onSave: (RatingDialogResult result) async => saved = result);

    for (int score = 1; score <= 10; score++) {
      expect(find.byKey(RatingDialog.scoreKey(score)), findsOneWidget);
    }
    expect(
      tester.widget<FilledButton>(find.byKey(RatingDialog.saveKey)).onPressed,
      isNull,
    );

    await tester.tap(find.byKey(RatingDialog.scoreKey(3)));
    await tester.enterText(find.byKey(RatingDialog.reviewFieldKey), '  Скучно  ');
    await tester.pump();
    await tester.tap(find.byKey(RatingDialog.saveKey));
    await tester.pumpAndSettle();

    expect(saved?.rating, 3);
    expect(saved?.review, 'Скучно');
    expect(find.byType(RatingDialog), findsNothing);
  });

  testWidgets('a failed save stays open with the reason and keeps what was typed',
      (WidgetTester tester) async {
    int attempts = 0;
    await _open(
      tester,
      onSave: (RatingDialogResult result) async {
        attempts++;
        if (attempts == 1) {
          throw const NotesFailure('Нет связи с сервером.', offline: true);
        }
      },
    );

    await tester.tap(find.byKey(RatingDialog.scoreKey(9)));
    await tester.enterText(find.byKey(RatingDialog.reviewFieldKey), 'Отлично');
    await tester.pump();
    await tester.tap(find.byKey(RatingDialog.saveKey));
    await tester.pumpAndSettle();

    expect(find.byType(RatingDialog), findsOneWidget);
    expect(find.text('Нет связи с сервером.'), findsOneWidget);
    expect(find.text('Отлично'), findsOneWidget);
    expect(
      tester.widget<ChoiceChip>(find.byKey(RatingDialog.scoreKey(9))).selected,
      isTrue,
    );

    await tester.tap(find.byKey(RatingDialog.saveKey));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.byType(RatingDialog), findsNothing);
  });

  testWidgets('what arrives late does not overwrite what the person started',
      (WidgetTester tester) async {
    final Future<VideoNotes?> arrivingLate = Future<VideoNotes?>.delayed(
      const Duration(seconds: 1),
      () => const VideoNotes(videoId: 1, rating: 2, review: 'Старое'),
    );
    await _open(tester, onSave: (_) async {}, current: arrivingLate);

    await tester.tap(find.byKey(RatingDialog.scoreKey(7)));
    await tester.pump(const Duration(seconds: 2));

    expect(
      tester.widget<ChoiceChip>(find.byKey(RatingDialog.scoreKey(7))).selected,
      isTrue,
    );
    expect(find.text('Старое'), findsNothing);
  });

  testWidgets('✕ closes with nothing saved, even after a change',
      (WidgetTester tester) async {
    int saves = 0;
    await _open(tester, onSave: (_) async => saves++);

    // Without delete callbacks, the title holds ✕ only; «Пропустить» is gone.
    expect(find.byKey(RatingDialog.deleteDownloadKey), findsNothing);
    expect(find.byKey(RatingDialog.deleteFromServerKey), findsNothing);
    expect(find.text('Пропустить'), findsNothing);
    expect(find.byTooltip('Закрыть'), findsOneWidget);

    await tester.tap(find.byKey(RatingDialog.scoreKey(4)));
    await tester.pump();
    await tester.tap(find.byKey(RatingDialog.closeKey));
    await tester.pumpAndSettle();

    expect(saves, 0);
    expect(find.byType(RatingDialog), findsNothing);
  });

  testWidgets('«Удалить скачанное» saves the change first, then deletes and closes',
      (WidgetTester tester) async {
    final List<String> calls = <String>[];
    await _open(
      tester,
      onSave: (RatingDialogResult result) async =>
          calls.add('save ${result.rating}'),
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

    expect(calls, <String>['save 7', 'delete download']);
    expect(find.byType(RatingDialog), findsNothing);
  });

  testWidgets('an unchanged Rating is not saved before a delete',
      (WidgetTester tester) async {
    final List<String> calls = <String>[];
    await _open(
      tester,
      onSave: (_) async => calls.add('save'),
      onDeleteDownload: () async => calls.add('delete download'),
    );

    await tester.tap(find.byKey(RatingDialog.deleteDownloadKey));
    await tester.pumpAndSettle();

    expect(calls, <String>['delete download']);
  });

  testWidgets('«Удалить с сервера» asks first; cancelling keeps the Rating dialog',
      (WidgetTester tester) async {
    final List<String> calls = <String>[];
    await _open(
      tester,
      onSave: (RatingDialogResult result) async =>
          calls.add('save ${result.review}'),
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

    expect(calls, <String>['save Хорошо', 'delete server']);
    expect(find.byType(RatingDialog), findsNothing);
  });

  testWidgets('the server delete warns that the downloaded copy goes too',
      (WidgetTester tester) async {
    await _open(
      tester,
      onSave: (_) async {},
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
    int saves = 0;
    int deletes = 0;
    await _open(
      tester,
      onSave: (_) async => saves++,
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
    expect(saves, 1);

    await tester.tap(find.byKey(RatingDialog.deleteDownloadKey));
    await tester.pumpAndSettle();
    expect(saves, 1);
    expect(deletes, 2);
    expect(find.byType(RatingDialog), findsNothing);
  });

  testWidgets('a failed save before a delete deletes nothing',
      (WidgetTester tester) async {
    int deletes = 0;
    await _open(
      tester,
      onSave: (_) async =>
          throw const NotesFailure('Нет связи с сервером.', offline: true),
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
