import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'ledger.dart';

const photoExtensions = [
  'jpg',
  'jpeg',
  'png',
  'webp',
  'heic',
  'heif',
  'avif',
  'bmp',
  'gif',
];

class CategoryForm extends StatefulWidget {
  const CategoryForm({
    super.key,
    required this.validate,
    this.forPerson = false,
  });
  final String? Function(String) validate;
  final bool forPerson;

  @override
  State<CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends State<CategoryForm> {
  static const _iconColumns = 5;
  final form = GlobalKey<FormState>();
  String name = '';
  late CategorySymbol symbol = widget.forPerson
      ? CategorySymbol.person
      : CategorySymbol.label;
  String? image, imageError;
  bool loading = false, showAllIcons = false;

  void save() {
    if (!loading && form.currentState!.validate()) {
      Navigator.pop(
        context,
        Category.custom(name, symbol: symbol, image: image),
      );
    }
  }

  Future<void> upload() async {
    FocusScope.of(context).unfocus();
    setState(() {
      loading = true;
      imageError = null;
    });
    try {
      // Keep the photo-library picker on phones. File dialogs get an explicit
      // list instead of the broad image wildcard.
      final gallery =
          !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.iOS ||
              defaultTargetPlatform == TargetPlatform.android);
      final selection = await FilePicker.platform.pickFiles(
        type: gallery ? FileType.image : FileType.custom,
        allowedExtensions: gallery ? null : photoExtensions,
        withData: true,
      );
      if (selection == null) return;
      final file = selection.files.single;
      if (!photoExtensions.contains(file.extension?.toLowerCase())) {
        throw const FormatException('Choose a photo, not a video or document.');
      }
      final bytes = file.bytes;
      if (bytes == null || bytes.length > 10 * 1024 * 1024) {
        throw const FormatException('Choose an image smaller than 10 MB.');
      }
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      // This API reads intrinsic dimensions on both web and native platforms
      // and takes ownership of the buffer.
      final codec = await ui.instantiateImageCodecWithSize(
        buffer,
        getTargetSize: (width, height) {
          final scale = math.min(1.0, 128 / math.max(width, height));
          return ui.TargetImageSize(
            width: math.max(1, (width * scale).round()),
            height: math.max(1, (height * scale).round()),
          );
        },
      );
      try {
        if (codec.frameCount != 1) {
          throw const FormatException('Choose a still photo.');
        }
        final frame = await codec.getNextFrame();
        try {
          final png = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (png == null) {
            throw const FormatException('Choose another image.');
          }
          if (mounted) {
            setState(
              () => image = base64Encode(
                png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
              ),
            );
          }
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => imageError = error is FormatException
              ? error.message
              : 'Couldn’t read this image. Try a PNG, JPG, or WebP image.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget _iconGrid(Iterable<CategorySymbol> options) {
    final icons = options.toList(growable: false);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var start = 0; start < icons.length; start += _iconColumns)
          SizedBox(
            height: 48,
            child: Row(
              children: [
                for (var column = 0; column < _iconColumns; column++)
                  Expanded(
                    child: start + column < icons.length
                        ? _iconButton(icons[start + column])
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _iconButton(CategorySymbol option) {
    final selected = image == null && symbol == option;
    final appearance = categorySymbols[option]!;
    return Semantics(
      selected: selected,
      child: IconButton(
        tooltip: appearance.label,
        style: IconButton.styleFrom(
          backgroundColor: selected
              ? Theme.of(context).colorScheme.primaryContainer
              : null,
        ),
        onPressed: loading
            ? null
            : () => setState(() {
                symbol = option;
                imageError = null;
                image = null;
              }),
        icon: Icon(appearance.icon),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);
    return AlertDialog(
      title: Text(widget.forPerson ? 'Add account' : 'Custom category'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 8),
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  autofocus: true,
                  maxLength: 40,
                  decoration: InputDecoration(
                    labelText: widget.forPerson ? 'Name' : 'Category name',
                    hintText: widget.forPerson ? 'e.g. Alex' : 'e.g. Health',
                  ),
                  onChanged: (text) => name = text,
                  validator: (text) => widget.validate(text ?? ''),
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => FocusScope.of(context).unfocus(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    CategoryIcon(
                      Category.custom('Preview', symbol: symbol, image: image),
                      size: 52,
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: OutlinedButton.icon(
                        onPressed: loading ? null : upload,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: Text(
                          loading
                              ? 'Loading image…'
                              : image == null
                              ? 'Upload image'
                              : 'Change image',
                        ),
                      ),
                    ),
                  ],
                ),
                if (image != null)
                  TextButton(
                    onPressed: loading
                        ? null
                        : () => setState(() => image = null),
                    child: const Text('Remove image'),
                  ),
                if (imageError != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      imageError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                const Text('Choose an icon'),
                const SizedBox(height: 8),
                _iconGrid(categorySymbols.keys.take(_iconColumns)),
                AnimatedSwitcher(
                  duration: duration,
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      for (final child in previous)
                        ExcludeFocus(
                          child: ExcludeSemantics(
                            child: IgnorePointer(child: child),
                          ),
                        ),
                      ?current,
                    ],
                  ),
                  transitionBuilder: (child, animation) => SizeTransition(
                    sizeFactor: animation,
                    alignment: Alignment.topCenter,
                    child: FadeTransition(opacity: animation, child: child),
                  ),
                  child: showAllIcons
                      ? _iconGrid(categorySymbols.keys.skip(_iconColumns))
                      : const SizedBox.shrink(),
                ),
                SizedBox(
                  width: double.infinity,
                  child: IconButton(
                    tooltip: showAllIcons
                        ? 'Show fewer icons'
                        : 'Show more icons',
                    onPressed: () =>
                        setState(() => showAllIcons = !showAllIcons),
                    icon: AnimatedRotation(
                      turns: showAllIcons ? .5 : 0,
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      child: const Icon(Icons.keyboard_arrow_down_rounded),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: loading ? null : save,
          child: Text(widget.forPerson ? 'Save account' : 'Save category'),
        ),
      ],
    );
  }
}
