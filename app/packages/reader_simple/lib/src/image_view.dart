import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'reader_style.dart';

/// Loads the bytes of an image by its path inside the book.
typedef ResourceLoader = Future<Uint8List> Function(String href);

/// The image of an `ImageBlock`, or its caption when it cannot be loaded.
class ImageView extends StatefulWidget {
  /// Creates the view of the image at [src] with the caption [alt].
  const new({
    required this.src,
    required this.alt,
    required this.style,
    required this.loadResource,
    super.key,
  });

  /// Path of the image inside the book.
  final String src;

  /// Caption and accessibility label; may be absent.
  final String? alt;

  /// Colours and sizes.
  final ReaderStyle style;

  /// Source of image bytes.
  final ResourceLoader loadResource;

  @override
  State<ImageView> createState() => _ImageViewState();
}

class _ImageViewState extends State<ImageView> {
  Future<Uint8List>? _bytes;

  @override
  void initState() {
    super.initState();
    _bytes = widget.loadResource(widget.src);
  }

  @override
  void didUpdateWidget(ImageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.src != widget.src) {
      _bytes = widget.loadResource(widget.src);
    }
  }

  @override
  Widget build(BuildContext context) {
    final caption = Text(
      widget.alt ?? '',
      style: widget.style.body.copyWith(color: widget.style.muted),
    );
    return FutureBuilder<Uint8List>(
      future: _bytes,
      builder: (context, snapshot) {
        if (snapshot.hasError) return caption;
        final bytes = snapshot.data;
        if (bytes == null) return const SizedBox(height: 120);
        return Image.memory(
          bytes,
          semanticLabel: widget.alt,
          errorBuilder: (context, error, stack) => caption,
        );
      },
    );
  }
}
