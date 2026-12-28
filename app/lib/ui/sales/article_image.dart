import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../data/api.dart';
import '../icons.dart';
import '../offline.dart';
import '../scope.dart';

/// The image [imageId] of an article beside its name, in a square of [size]; a tag for an article
/// without one, and until it comes.
class ArticleImage extends StatefulWidget {
  const ArticleImage(this.imageId, {super.key, this.size = 48});

  final int? imageId;
  final double size;

  @override
  State<ArticleImage> createState() => _ArticleImageState();
}

class _ArticleImageState extends State<ArticleImage> with ReloadsWhenBack {
  Uint8List? _image;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ArticleImage old) {
    super.didUpdateWidget(old);
    if (widget.imageId == old.imageId) return;
    _image = null;
    _load();
  }

  @override
  void reload() {
    if (_image == null) _load();
  }

  Future<void> _load() async {
    final id = widget.imageId;
    if (id == null) return;
    try {
      final image = await context.readApp.articleImage(id);
      if (mounted && widget.imageId == id) setState(() => _image = image);
    } on ApiException {
      // The tag stays: an article is sold without its image too.
    }
  }

  @override
  Widget build(BuildContext context) => ArticlePicture(_image, widget.size);
}

/// [image] in a square of [size], or a tag without one.
class ArticlePicture extends StatelessWidget {
  const ArticlePicture(this.image, this.size, {super.key});

  final Uint8List? image;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: switch (image) {
      null => const AppIcon(AppIcons.tag),
      final image => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(
          image,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
        ),
      ),
    },
  );
}
