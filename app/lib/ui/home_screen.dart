import 'dart:math';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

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

  @override
  void initState() {
    super.initState();
    // Left open in the morning, the app may come back to the front in the evening.
    _lifecycle = AppLifecycleListener(onResume: () => setState(() {}));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final user = app.user!;
    final now = app.now();
    final greeting = now.hour >= 5 && now.hour < 18 ? 'Bonjour' : 'Bonsoir';
    final dress = switch (app.feast) {
      null => null,
      final feast => HomeDress.of(feast),
    };
    final name = user.totem ?? user.name;
    return LayoutBuilder(
      builder: (_, box) {
        final margin = pageMargin(box.maxWidth);
        return CustomScrollView(
          slivers: [
            if (dress?.strip != null)
              SliverToBoxAdapter(child: HomeStrip(dress: dress!)),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                margin,
                dress?.strip == null ? 16 : 4,
                margin,
                16,
              ),
              sliver: SliverList.list(
                children: [
                  _Greeting(
                    title: dress == null
                        ? '$greeting $name'
                        : '${dress.hello}, $name !',
                    wish: dress?.wish.replaceAll('{year}', '${now.year}'),
                    dress: dress,
                  ),
                  if (user.isAdmin) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Invite les autres utilisateurs depuis le mode admin, par le bouton en haut à droite.',
                    ),
                  ],
                  const SizedBox(height: 24),
                  _ModuleGrid(user: user, dress: dress, margin: margin),
                ],
              ),
            ),
            if (dress != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: HomeScene(
                    dress: dress,
                    width: box.maxWidth,
                    year: now.year,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The greeting, a feast's [wish] under it and, where both leave it room on their lines, the
/// ornament of the [dress] beside them.
class _Greeting extends StatelessWidget {
  const _Greeting({required this.title, this.wish, this.dress});

  final String title;
  final String? wish;
  final HomeDress? dress;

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
    final header = dress?.header;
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
              dress!.asset('header'),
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
/// its left on a wider screen. A [dress] hangs its decor on each row.
class _ModuleGrid extends StatelessWidget {
  const _ModuleGrid({required this.user, this.dress, required this.margin});

  final User user;
  final HomeDress? dress;

  /// What the page leaves at each side of the grid's own room.
  final double margin;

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
  const _ModuleRow({required this.modules, this.dress, required this.frame});

  final List<Module> modules;
  final HomeDress? dress;
  final RowFrame frame;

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
          _ModuleTile(module: m),
        ],
      ],
    );
    final dress = this.dress;
    if (dress == null) return row;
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
      painter: RowDecorPainter(dress.rows, frame),
      foregroundPainter: RowDecorPainter(dress.rows, frame, over: true),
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
  const _ModuleTile({required this.module});

  final Module module;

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
              SvgPicture.asset(
                module.crest,
                width: 72,
                height: 72,
                excludeFromSemantics: true,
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
