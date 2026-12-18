import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wheres_my_money/category_form.dart';

class _VideoPicker extends FilePicker {
  FileType? requested;
  List<String>? extensions;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    requested = type;
    extensions = allowedExtensions;
    return FilePickerResult([PlatformFile(name: 'movie.MOV', size: 10)]);
  }
}

void main() {
  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.windows,
  ]) {
    testWidgets('Custom images reject video on $platform', (tester) async {
      final picker = _VideoPicker();
      FilePicker.platform = picker;
      debugDefaultTargetPlatformOverride = platform;
      try {
        for (final person in [true, false]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: CategoryForm(
                  key: ValueKey(person),
                  forPerson: person,
                  validate: (_) => null,
                ),
              ),
            ),
          );
          await tester.tap(find.text('Upload image'));
          await tester.pumpAndSettle();
          if (platform == TargetPlatform.windows) {
            expect(picker.requested, FileType.custom);
            expect(picker.extensions, containsAll(['jpg', 'png', 'webp']));
            expect(picker.extensions, isNot(contains('mov')));
          } else {
            expect(picker.requested, FileType.image);
          }
          expect(find.textContaining('Choose a photo'), findsOneWidget);
          expect(find.text('Change image'), findsNothing);
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }
}
