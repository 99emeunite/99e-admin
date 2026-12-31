import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/feasts.dart';
import '../core/models.dart';
import 'home_dress.dart';
import 'home_rows.dart';
import 'modules.dart';
import 'scope.dart';
import 'shell.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final AppLifecycleListener _lifecycle;

  /// How far under the modules the scene stands, as the page is laid out.
  final _toScene = ValueNotifier(0.0);

  /// Where a backdrop starts: under a greeting and a wish of one line each.
  static const _underGreeting = 96.0;

  @override
  void initState() {
    super.initState();
    // Left open in the morning, the app may come back to the front in the evening.
    _lifecycle = AppLifecycleListener(onResume: () => setState(() {}));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _toScene.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final user = app.user!;
    final now = app.now();
    final greeting = now.hour >= 5 && now.hour < 18 ? 'Bonjour' : 'Bonsoir';
    final dress = HomeDress.today(app);
    final name = user.totem ?? user.name;
    return LayoutBuilder(
      builder: (_, box) {
        final margin = pageMargin(box.maxWidth);
        return SingleChildScrollView(
          child: Stack(
            children: [
              if (dress.backdrop)
                Positioned.fill(
                  top: _underGreeting,
                  child: SvgPicture.asset(
                    dress.asset('backdrop'),
                    alignment: Alignment.bottomCenter,
                    excludeFromSemantics: true,
                  ),
                ),
              _Fitted(
                screen: box.maxHeight,
                strip: dress.strip?.height ?? 0,
                scene: dress.sceneHeightOn(box.maxWidth),
                toScene: _toScene,
                children: [
                  dress.strip == null
                      ? const SizedBox.shrink()
                      : HomeStrip(dress: dress),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      margin,
                      dress.strip == null ? 16 : 4,
                      margin,
                      0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Greeting(
                          title: switch (dress.hello) {
                            null => '$greeting $name',
                            final hello => '$hello, $name !',
                          },
                          wish: dress.wish
                              ?.replaceAll('{year}', '${now.year}')
                              .replaceAll('{animal}', chineseYearOf(now.year)),
                          dress: dress,
                        ),
                        const SizedBox(height: 24),
                        _ModuleGrid(
                          user: user,
                          dress: dress,
                          margin: margin,
                          toScene: _toScene,
                        ),
                      ],
                    ),
                  ),
                  HomeScene(dress: dress, year: now.year),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The page down the [screen]: a dress's strip, the greeting and the modules, then its scene at the
/// foot of the screen. Where the modules leave the [strip] and the [scene] less room than they are
/// high, both stand smaller by as much, for the whole dress to show without scrolling. It tells
/// [toScene] how far under the modules it puts the scene.
class _Fitted extends MultiChildRenderObjectWidget {
  const _Fitted({
    required this.screen,
    required this.strip,
    required this.scene,
    required this.toScene,
    required super.children,
  });

  final double screen;
  final double strip;
  final double scene;
  final ValueNotifier<double> toScene;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFitted(screen, strip, scene, toScene);

  @override
  void updateRenderObject(BuildContext context, _RenderFitted renderObject) =>
      renderObject
        ..toScene = toScene
        ..fit(screen, strip, scene);
}

class _Part extends ContainerBoxParentData<RenderBox> {}

class _RenderFitted extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _Part>,
        RenderBoxContainerDefaultsMixin<RenderBox, _Part> {
  _RenderFitted(this._screen, this._strip, this._scene, this.toScene);

  double _screen;
  double _strip;
  double _scene;
  ValueNotifier<double> toScene;

  /// With less room than this, the modules fill the screen or run past it: the dress is as drawn,
  /// its scene scrolled to.
  static const _least = 16.0;

  void fit(double screen, double strip, double scene) {
    if (screen == _screen && strip == _strip && scene == _scene) return;
    _screen = screen;
    _strip = strip;
    _scene = scene;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _Part) child.parentData = _Part();
  }

  @override
  void performLayout() {
    final strip = firstChild!;
    final words = childAfter(strip)!;
    final scene = childAfter(words)!;
    final width = constraints.maxWidth;
    words.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
    final drawn = _strip + _scene;
    final room = _screen - words.size.height;
    final scale = room >= drawn || room < _least ? 1.0 : room / drawn;
    strip.layout(BoxConstraints.tight(Size(width, _strip * scale)));
    scene.layout(BoxConstraints.tight(Size(width, _scene * scale)));
    final height = max(_screen, words.size.height + drawn * scale);
    (words.parentData! as _Part).offset = Offset(0, _strip * scale);
    (scene.parentData! as _Part).offset = Offset(0, height - _scene * scale);
    toScene.value = height - drawn * scale - words.size.height;
    size = Size(width, height);
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// The greeting, a feast's [wish] under it and, where both leave it room on their lines, the
/// ornament of the [dress] beside them.
class _Greeting extends StatelessWidget {
  const _Greeting({required this.title, this.wish, required this.dress});

  final String title;
  final String? wish;
  final HomeDress dress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final soft = theme.textTheme.bodyLarge!.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.headlineSmall),
        if (wish != null) ...[
          const SizedBox(height: 4),
          Text(wish!, style: soft),
        ],
      ],
    );
    final header = dress.header;
    if (header == null) return words;
    return LayoutBuilder(
      builder: (context, box) {
        double width(String text, TextStyle style) => (TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout()).width;
        final widest = max(
          width(title, theme.textTheme.headlineSmall!),
          width(wish!, soft),
        );
        if (widest + 12 + header.width > box.maxWidth) return words;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: words),
            SvgPicture.asset(
              dress.asset('header'),
              width: header.width,
              height: header.height,
              excludeFromSemantics: true,
            ),
          ],
        );
      },
    );
  }
}

/// The modules of [user] in rows of as many as the page is wide: in its middle on a phone, from
/// its left on a wider screen. The [dress] hangs its decor on each row.
class _ModuleGrid extends StatelessWidget {
  const _ModuleGrid({
    required this.user,
    required this.dress,
    required this.margin,
    required this.toScene,
  });

  final User user;
  final HomeDress dress;

  /// What the page leaves at each side of the grid's own room.
  final double margin;
  final ValueListenable<double> toScene;

  static const _tile = 96.0;
  static const _between = 16.0;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return LayoutBuilder(
      builder: (_, box) {
        final shown = modulesOf(user).toList();
        final columns = ((box.maxWidth + _between) ~/ (_tile + _between)).clamp(
          1,
          shown.length,
        );
        final spare = box.maxWidth - columns * (_tile + _between) + _between;
        final before = margin + (narrow ? spare / 2 : 0);
        return Align(
          alignment: narrow ? Alignment.topCenter : Alignment.topLeft,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var from = 0; from < shown.length; from += columns) ...[
                if (from > 0) const SizedBox(height: _between),
                _ModuleRow(
                  modules: shown.skip(from).take(columns).toList(),
                  dress: dress,
                  frame: (
                    index: from ~/ columns,
                    last: from + columns >= shown.length,
                    columns: columns,
                    crests: min(columns, shown.length - from),
                    before: before,
                    after: margin + spare - (before - margin),
                  ),
                  toScene: toScene,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ModuleRow extends StatelessWidget {
  const _ModuleRow({
    required this.modules,
    required this.dress,
    required this.frame,
    required this.toScene,
  });

  final List<Module> modules;
  final HomeDress dress;
  final RowFrame frame;
  final ValueListenable<double> toScene;

  /// How far from the middle of the crests a scattered thing stands, in turn.
  static const _shifts = [-10.0, 18.0, 4.0, -16.0, 12.0, -4.0];

  @override
  Widget build(BuildContext context) {
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, m) in modules.indexed) ...[
          if (i > 0) const SizedBox(width: 16),
          _ModuleTile(module: m, upsideDown: dress.upsideDown),
        ],
      ],
    );
    final Size(:width, :height) = dress.scatterSize;
    Widget scattered(int nth, double middle) => Positioned(
      left: middle - width / 2,
      top: crestY + _shifts[nth % _shifts.length] - height / 2,
      child: SvgPicture.asset(
        dress.asset('${nth % dress.scattered + 1}'),
        width: width,
        height: height,
        excludeFromSemantics: true,
      ),
    );
    final across = frame.columns * pitch - 16;
    final nth = frame.index * (frame.columns + 2);
    return CustomPaint(
      painter: RowDecorPainter(dress.rows, frame, toScene),
      foregroundPainter: RowDecorPainter(
        dress.rows,
        frame,
        toScene,
        over: true,
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (dress.scatter != Scatter.sides)
            for (var c = 1; c < frame.columns; c++)
              scattered(nth + c, c * pitch - 8),
          if (dress.scatter != Scatter.between) ...[
            if (frame.before >= width + 2)
              scattered(nth, -min(frame.before, 56) / 2),
            if (frame.after >= width + 2)
              scattered(nth + frame.columns, across + min(frame.after, 56) / 2),
          ],
          row,
        ],
      ),
    );
  }
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({required this.module, required this.upsideDown});

  final Module module;
  final bool upsideDown;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => context.go(module.path),
      child: SizedBox(
        width: 96,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              RotatedBox(
                quarterTurns: upsideDown ? 2 : 0,
                child: SvgPicture.asset(
                  module.crest,
                  width: 72,
                  height: 72,
                  excludeFromSemantics: true,
                ),
              ),
              const SizedBox(height: 8),
              Text(module.name, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
