import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'ledger.dart';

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
      final selection = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (selection == null) return;
      final bytes = selection.files.single.bytes;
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

  @override
  Widget build(BuildContext context) {
    final suggested = [
      if (widget.forPerson) CategorySymbol.person else CategorySymbol.label,
      CategorySymbol.heart,
      CategorySymbol.health,
      CategorySymbol.home,
    ];
    if (!suggested.contains(symbol)) suggested[3] = symbol;
    final icons = showAllIcons ? categorySymbols.keys : suggested;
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
                LayoutBuilder(
                  builder: (context, bounds) => Wrap(
                    children: [
                      for (final option in icons)
                        SizedBox(
                          width: bounds.maxWidth / (showAllIcons ? 5 : 4),
                          height: 48,
                          child: Semantics(
                            selected: image == null && symbol == option,
                            child: IconButton(
                              tooltip: categorySymbols[option]!.label,
                              style: IconButton.styleFrom(
                                backgroundColor:
                                    image == null && symbol == option
                                    ? Theme.of(context)
                                          .colorScheme
                                          .primaryContainer
                                    : null,
                              ),
                              onPressed: loading
                                  ? null
                                  : () => setState(() {
                                      symbol = option;
                                      imageError = null;
                                      image = null;
                                    }),
                              icon: Icon(categorySymbols[option]!.icon),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: IconButton(
                    tooltip: showAllIcons
                        ? 'Show fewer icons'
                        : 'Show more icons',
                    onPressed: () =>
                        setState(() => showAllIcons = !showAllIcons),
                    icon: Icon(
                      showAllIcons
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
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
