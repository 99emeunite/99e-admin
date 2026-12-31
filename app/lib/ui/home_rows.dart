import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'home_dress.dart';

/// A row of crests as its decor sees it: the crests are [pitch] apart from the left of the row,
/// their middle [crestY] under its top, and the page goes on [before] and [after] its two ends.
typedef RowFrame = ({
  int index,
  bool last,
  int columns,
  int crests,
  double before,
  double after,
});

const pitch = 112.0;
const crestY = 44.0;
const _crest = 36.0;

/// Half of what parts two rows.
const _between = 8.0;

double _crestX(int column) => column * pitch + 48;

/// What a dress runs behind a row of crests ([over]: in front of it).
class RowDecorPainter extends CustomPainter {
  const RowDecorPainter(
    this.decor,
    this.frame,
    this.toScene, {
    this.over = false,
  }) : super(repaint: toScene);

  final RowDecor decor;
  final RowFrame frame;

  /// How far under the last row the scene stands, as the page is laid out.
  final ValueListenable<double> toScene;
  final bool over;

  @override
  void paint(Canvas canvas, Size size) {
    switch (decor) {
      case RowDecor.trail when !over:
        _dashed(
          canvas,
          _serpentine(size, frame),
          Paint()
            ..color = const Color(0xFF46A356)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round,
          7,
          6,
        );
      case RowDecor.tracks when !over:
        _tracks(canvas, _serpentine(size, frame));
      case RowDecor.garland when !over:
        _garland(canvas, size);
      case RowDecor.strings when !over:
        _strings(canvas, size);
      case RowDecor.bowTies when over:
        for (var c = 0; c < frame.crests; c++) {
          _bowTie(canvas, Offset(_crestX(c), crestY + _crest + 1));
        }
      case RowDecor.crepes when !over:
        for (var c = 0; c < frame.crests; c++) {
          _crepe(canvas, Offset(_crestX(c), crestY), frame.index * 3.0 + c);
        }
      case RowDecor.digits when !over:
        _digits(canvas, size);
      case RowDecor.planets:
        for (var c = 0; c < frame.crests; c++) {
          final at = Offset(_crestX(c), crestY);
          switch ((frame.index * frame.columns + c) % 3) {
            case 0:
              _ring(canvas, at);
            case 1:
              _moons(canvas, at);
            default:
              _belt(canvas, at);
          }
        }
      case RowDecor.hearts when !over:
        for (var c = 0; c < frame.crests; c++) {
          _heart(canvas, Offset(_crestX(c), crestY));
        }
      case RowDecor.sprouts when over:
        for (var c = 0; c < frame.crests; c++) {
          _sprout(canvas, Offset(_crestX(c), crestY - _crest));
        }
      case RowDecor.meteors when !over:
        for (var c = 0; c < frame.crests; c++) {
          _meteorTail(canvas, Offset(_crestX(c), crestY));
        }
      case RowDecor.stems when over:
        for (var c = 0; c < frame.crests; c++) {
          _stem(canvas, Offset(_crestX(c), crestY - _crest));
        }
      case RowDecor.stitches when over:
        for (var c = 0; c < frame.crests; c++) {
          _stitches(canvas, Offset(_crestX(c), crestY));
        }
      case RowDecor.rails when !over:
        _rails(canvas, _serpentine(size, frame));
      case RowDecor.footprints when !over:
        _footprints(canvas, _serpentine(size, frame));
      case RowDecor.soles when !over:
        _soles(canvas, _serpentine(size, frame));
      case RowDecor.poppies when over:
        for (var c = 0; c < frame.crests; c++) {
          _poppy(canvas, Offset(_crestX(c) + 26, crestY + 26));
        }
      case RowDecor.crowns when over:
        for (var c = 0; c < frame.crests; c++) {
          _crown(
            canvas,
            Offset(_crestX(c), crestY - _crest),
            c.isEven ? -1 : 1,
          );
        }
      default:
    }
  }

  /// A line that comes along the top of [row] from over one of its sides and goes down the other,
  /// the left and the right in turn, to the top of the next row; from under the last one, back to
  /// the middle and down to the scene.
  Path _serpentine(Size size, RowFrame row) {
    const turn = 14.0;
    final left = -min(row.before - 6, 18.0);
    final right = size.width + min(row.after - 6, 18.0);
    const top = -_between;
    final bottom = size.height + _between;
    final leftward = row.index.isEven;
    final (from, side, into) = leftward
        ? (right, left, turn)
        : (left, right, -turn);
    final path = Path()
      ..moveTo(row.index == 0 ? from : from - into, top)
      ..lineTo(side + into, top)
      ..quadraticBezierTo(side, top, side, top + turn)
      ..lineTo(side, bottom - turn)
      ..quadraticBezierTo(side, bottom, side + into, bottom);
    if (row.last) {
      final middle = size.width / 2;
      path
        ..lineTo(middle - into, bottom)
        ..quadraticBezierTo(middle, bottom, middle, bottom + turn)
        ..lineTo(middle, max(bottom + 30, size.height + toScene.value));
    }
    return path;
  }

  void _dashed(Canvas canvas, Path path, Paint paint, double on, double off) {
    for (final metric in path.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += on + off) {
        canvas.drawPath(metric.extractPath(at, at + on), paint);
      }
    }
  }

  /// A [mark] at every step along [line], [stride] apart from the [first]: the canvas at the step
  /// and turned the way of the walk, to the left and to the right of the line in turn.
  void _walk(
    Canvas canvas,
    Path line, {
    required double first,
    required double stride,
    required VoidCallback mark,
  }) {
    var step = 0;
    for (final metric in line.computeMetrics()) {
      for (var at = first; at < metric.length; at += stride) {
        final tangent = metric.getTangentForOffset(at)!;
        canvas
          ..save()
          ..translate(tangent.position.dx, tangent.position.dy)
          ..rotate(-tangent.angle + pi / 2)
          ..translate(step.isEven ? -5 : 5, 0);
        mark();
        canvas.restore();
        step++;
      }
    }
  }

  void _tracks(Canvas canvas, Path path) {
    final paint = Paint()..color = const Color(0xFFB3A8DC);
    _walk(
      canvas,
      path,
      first: 4,
      stride: 15,
      mark: () {
        canvas.drawOval(
          Rect.fromCenter(center: const Offset(0, 2), width: 6, height: 5.4),
          paint,
        );
        for (final (x, y) in [
          (-3.4, -2.6),
          (-1.2, -4.6),
          (1.2, -4.6),
          (3.4, -2.6),
        ]) {
          canvas.drawOval(
            Rect.fromCenter(center: Offset(x, y), width: 2.8, height: 3.6),
            paint,
          );
        }
      },
    );
  }

  void _garland(Canvas canvas, Size size) {
    const high = -20.0;
    const low = 2.0;
    final swags = Path();
    final knots = <double>[];
    var x = -8 - (frame.before / pitch).ceil() * pitch;
    swags.moveTo(x, high);
    while (x < size.width + frame.after) {
      swags.quadraticBezierTo(x + pitch / 2, low, x + pitch, high);
      x += pitch;
      knots.add(x);
    }
    final branch = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF2C7A3A);
    canvas.drawPath(swags, branch);
    _dashed(
      canvas,
      swags,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..color = const Color(0xFF46A356),
      5,
      6,
    );
    _dashed(
      canvas,
      swags,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF8FCF7A),
      3,
      5,
    );
    final red = Paint()..color = const Color(0xFFE8443A);
    final darkRed = Paint()..color = const Color(0xFFC4352C);
    for (final knot in knots) {
      final at = Offset(knot, high + 1);
      for (final way in [-1.0, 1.0]) {
        canvas
          ..drawPath(
            Path()
              ..moveTo(at.dx, at.dy)
              ..relativeLineTo(way * 9, -6)
              ..relativeLineTo(0, 12)
              ..close(),
            red,
          )
          ..drawPath(
            Path()
              ..moveTo(at.dx + way, at.dy + 1)
              ..relativeLineTo(way * 4, 10)
              ..relativeLineTo(-way * 4, -2)
              ..close(),
            darkRed,
          );
      }
      canvas.drawCircle(at, 2.8, darkRed);
    }
    final gold = Paint()..color = const Color(0xFFFFC94F);
    final thread = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = const Color(0xFFD19A1F);
    final top = crestY - _crest;
    for (var c = 0; c < frame.crests; c++) {
      final x = _crestX(c);
      canvas
        ..drawLine(Offset(x, low - 8), Offset(x, top - 7), thread)
        ..drawCircle(Offset(x, top - 8), 3, thread)
        ..drawRRect(
          RRect.fromLTRBR(
            x - 6,
            top - 6,
            x + 6,
            top + 2,
            const Radius.circular(2),
          ),
          gold,
        );
    }
  }

  void _strings(Canvas canvas, Size size) {
    final knot = Paint()..color = const Color(0xFF8A97AB);
    final string = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF9FB4CC);
    final under = crestY + _crest;
    for (var c = 0; c < frame.crests; c++) {
      final x = _crestX(c);
      final wave = Path()..moveTo(x, under + 4);
      for (var y = under + 4; y < size.height + _between; y += 18) {
        wave.relativeQuadraticBezierTo(6, 9, 0, 18);
      }
      canvas
        ..drawPath(wave, string)
        ..drawPath(
          Path()
            ..moveTo(x - 4.6, under + 7)
            ..lineTo(x, under - 2)
            ..lineTo(x + 4.6, under + 7)
            ..close(),
          knot,
        );
    }
  }

  void _bowTie(Canvas canvas, Offset at) {
    final white = Paint()..color = Colors.white;
    final black = Paint()..color = const Color(0xFF080B18);
    final sheen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF4A5870);
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(1.2);
    for (final way in [-1.0, 1.0]) {
      canvas
        ..save()
        ..scale(way, 1)
        ..drawPath(
          Path()
            ..moveTo(12, -8)
            ..lineTo(0, 1)
            ..lineTo(17, 5)
            ..close(),
          white,
        )
        ..drawPath(
          Path()
            ..moveTo(1.6, 0)
            ..cubicTo(5, -5.4, 11, -7.4, 12.4, -5.4)
            ..lineTo(12.4, 5.4)
            ..cubicTo(11, 7.4, 5, 5.4, 1.6, 0)
            ..close(),
          black,
        )
        ..drawPath(
          Path()
            ..moveTo(10.4, -3.4)
            ..quadraticBezierTo(7, -2, 4.6, -1.4),
          sheen,
        )
        ..restore();
    }
    canvas
      ..drawRRect(
        RRect.fromLTRBR(-2.6, -3, 2.6, 3, const Radius.circular(1.6)),
        black,
      )
      ..restore();
  }

  /// The crêpe a crest lies on, at [at]: its edge waves from [turn], for no two to be the same.
  void _crepe(Canvas canvas, Offset at, double turn) {
    Path edge(double radius) {
      final path = Path();
      for (var i = 0; i < 48; i++) {
        final angle = i / 48 * 2 * pi;
        final point =
            at +
            Offset(cos(angle), sin(angle)) *
                (radius + 1.6 * sin(7 * angle + turn));
        i == 0
            ? path.moveTo(point.dx, point.dy)
            : path.lineTo(point.dx, point.dy);
      }
      return path..close();
    }

    canvas
      ..drawPath(edge(44), Paint()..color = const Color(0xFFF4CC7F))
      ..drawPath(
        edge(41.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFFE2A955),
      );
  }

  static const _pi =
      '3,141592653589793238462643383279502884197169399375105820974944592307816406286208'
      '99862803482534211706798214808651328230664709384460955058223172535940812848111745'
      '02841027019385211055596446229489549303819644288109756659334461284756482337867831'
      '65271201909145648566923460348610454326648213393607260249141273724587006606315588'
      '17488152092096282925409171536436789259036001133053054882046652138414695194151160'
      '9';

  /// The decimals of π in chalk along the line of the rows, each row from where the one above
  /// stops: the line is mirrored, for the first row to read from the left of the page.
  void _digits(Canvas canvas, Size size) {
    const apart = 10.5;
    Iterable<Offset> places(int index, {required bool last}) sync* {
      final line = _serpentine(size, (
        index: index,
        last: last,
        columns: frame.columns,
        crests: frame.crests,
        before: frame.after,
        after: frame.before,
      ));
      for (final metric in line.computeMetrics()) {
        for (var at = apart / 2; at < metric.length; at += apart) {
          final along = metric.getTangentForOffset(at)!.position;
          yield Offset(size.width - along.dx, along.dy);
        }
      }
    }

    // The rows above are as high as this one.
    var nth = 0;
    for (var above = 0; above < frame.index; above++) {
      nth += places(above, last: false).length;
    }
    for (final place in places(frame.index, last: frame.last)) {
      if (nth == _pi.length) return;
      final digit = TextPainter(
        text: TextSpan(
          text: _pi[nth++],
          style: const TextStyle(
            fontFamily: 'BarlowSemiCondensed',
            fontWeight: FontWeight.w600,
            fontSize: 13,
            height: 1,
            color: Color(0xD9F4F1E8),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      digit.paint(canvas, place - digit.size.center(Offset.zero));
    }
  }

  /// The ring of the planet the crest at [at] is: behind it, and its near half in front.
  void _ring(Canvas canvas, Offset at) {
    final oval = Rect.fromCenter(center: Offset.zero, width: 94, height: 24);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFFFE9A8);
    final shade = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = const Color(0xFFD9B45C);
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(-0.3);
    if (over) {
      canvas
        ..drawArc(oval, 0.12, pi - 0.24, false, ring)
        ..drawArc(oval, 0.12, pi - 0.24, false, shade);
    } else {
      canvas
        ..drawOval(oval, ring)
        ..drawOval(oval, shade);
    }
    canvas.restore();
  }

  /// Two moons around the crest at [at], the far one behind it on their orbit, the near one in
  /// front.
  void _moons(Canvas canvas, Offset at) {
    final moon = Paint()..color = const Color(0xFFDCE3EE);
    final crater = Paint()..color = const Color(0xFFAAB8C6);
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(0.35);
    if (over) {
      canvas
        ..drawCircle(const Offset(-40, 9), 6.4, moon)
        ..drawCircle(const Offset(-42, 7.6), 1.6, crater)
        ..drawCircle(const Offset(-38, 11), 1.2, crater);
    } else {
      _dashed(
        canvas,
        Path()..addOval(
          Rect.fromCenter(center: Offset.zero, width: 100, height: 30),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round
          ..color = const Color(0x99DCE3EE),
        2,
        5,
      );
      canvas.drawCircle(const Offset(34, -11), 3.6, moon);
    }
    canvas.restore();
  }

  /// A belt of rocks around the crest at [at]: those of its far half behind it.
  void _belt(Canvas canvas, Offset at) {
    const sizes = [1.8, 2.6, 1.3, 2.1];
    final rocks = [
      Paint()..color = const Color(0xFFB8A58A),
      Paint()..color = const Color(0xFF8F7F6A),
    ];
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(-0.22);
    for (var i = 0; i < 22; i++) {
      final angle = i * 2 * pi / 22 + 0.1;
      if ((sin(angle) > 0) != over) continue;
      canvas.drawCircle(
        Offset(cos(angle) * (50 + i % 3), sin(angle) * (12 + i % 2)),
        sizes[i % sizes.length],
        rocks[i % rocks.length],
      );
    }
    canvas.restore();
  }

  /// The heart the crest at [at] lies in.
  void _heart(Canvas canvas, Offset at) {
    canvas
      ..save()
      ..translate(at.dx, at.dy + 8)
      ..scale(5.3)
      ..drawPath(
        Path()
          ..moveTo(0, 9)
          ..cubicTo(-14, -1, -9, -11, -3.6, -9.4)
          ..quadraticBezierTo(-1, -8.6, 0, -5.6)
          ..quadraticBezierTo(1, -8.6, 3.6, -9.4)
          ..cubicTo(9, -11, 14, -1, 0, 9)
          ..close(),
        Paint()..color = const Color(0xFFF7B3C4),
      )
      ..restore();
  }

  /// A seedling on the top of a crest, at [at].
  void _sprout(Canvas canvas, Offset at) {
    canvas
      ..drawLine(
        at + const Offset(0, 3),
        at + const Offset(0, -9),
        Paint()
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF2C7A3A),
      )
      ..drawPath(
        Path()
          ..moveTo(at.dx, at.dy - 9)
          ..relativeQuadraticBezierTo(-12, -2, -12, -11)
          ..relativeQuadraticBezierTo(10, 0, 12, 11)
          ..close(),
        Paint()..color = const Color(0xFF46A356),
      )
      ..drawPath(
        Path()
          ..moveTo(at.dx, at.dy - 7)
          ..relativeQuadraticBezierTo(11, -1, 12, -10)
          ..relativeQuadraticBezierTo(-10, 0, -12, 10)
          ..close(),
        Paint()..color = const Color(0xFF8FCF7A),
      );
  }

  /// The trail of the shooting star the crest at [at] is, falling to the lower left.
  void _meteorTail(Canvas canvas, Offset at) {
    for (final (width, length, opacity) in [
      (52.0, 54.0, 0.10),
      (36.0, 50.0, 0.16),
      (18.0, 46.0, 0.30),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(at.dx - width * 0.42, at.dy - width * 0.42)
          ..lineTo(at.dx + length, at.dy - length)
          ..lineTo(at.dx + width * 0.42, at.dy + width * 0.42)
          ..close(),
        Paint()..color = const Color(0xFFFFE9A8).withValues(alpha: opacity),
      );
    }
  }

  /// The stalk and the leaf of the pumpkin a crest is, on its top at [at].
  void _stem(Canvas canvas, Offset at) {
    canvas
      ..drawPath(
        Path()
          ..moveTo(at.dx - 2, at.dy + 4)
          ..quadraticBezierTo(at.dx - 4, at.dy - 8, at.dx + 5, at.dy - 11),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF3F7A2C),
      )
      ..drawPath(
        Path()
          ..moveTo(at.dx + 2, at.dy)
          ..quadraticBezierTo(at.dx + 10, at.dy - 12, at.dx + 22, at.dy - 5)
          ..quadraticBezierTo(at.dx + 12, at.dy + 4, at.dx + 2, at.dy)
          ..close(),
        Paint()..color = const Color(0xFF5A9A3A),
      );
  }

  /// The thread that sews the crest at [at] on the jumper.
  void _stitches(Canvas canvas, Offset at) => _dashed(
    canvas,
    Path()..addOval(Rect.fromCircle(center: at, radius: _crest + 5)),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = Colors.white,
    6,
    5.5,
  );

  /// A railway along [line]: its two rails over their sleepers.
  void _rails(Canvas canvas, Path line) {
    Paint stroke(double width, Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color;
    _dashed(canvas, line, stroke(11, const Color(0xFF8A4F33)), 2.6, 6.4);
    for (final side in [-3.0, 3.0]) {
      for (final metric in line.computeMetrics()) {
        final rail = Path();
        for (var at = 0.0; at <= metric.length; at += 3) {
          final tangent = metric.getTangentForOffset(at)!;
          final point =
              tangent.position +
              Offset(-tangent.vector.dy, tangent.vector.dx) * side;
          at == 0
              ? rail.moveTo(point.dx, point.dy)
              : rail.lineTo(point.dx, point.dy);
        }
        canvas.drawPath(rail, stroke(1.6, const Color(0xFF6D7C8C)));
      }
    }
  }

  /// The three-toed footprints of a dinosaur along [line], left and right in turn.
  void _footprints(Canvas canvas, Path line) {
    final paint = Paint()..color = const Color(0xFFC9B48A);
    _walk(
      canvas,
      line,
      first: 10,
      stride: 42,
      mark: () {
        canvas
          ..scale(0.7)
          ..drawOval(
            Rect.fromCenter(center: const Offset(0, 5), width: 10, height: 8.8),
            paint,
          )
          ..drawOval(
            Rect.fromCenter(
              center: const Offset(0, -5),
              width: 5.6,
              height: 12,
            ),
            paint,
          );
        for (final side in [-1.0, 1.0]) {
          canvas
            ..save()
            ..translate(side * 6, -2)
            ..rotate(side * 0.56)
            ..drawOval(
              Rect.fromCenter(center: Offset.zero, width: 5.2, height: 10.8),
              paint,
            )
            ..restore();
        }
      },
    );
  }

  /// The prints of a pair of shoes along [line], as the map shows who walks where.
  void _soles(Canvas canvas, Path line) {
    final paint = Paint()..color = const Color(0xFFA98A5C);
    _walk(
      canvas,
      line,
      first: 10,
      stride: 21,
      mark: () => canvas
        ..scale(0.8)
        ..drawOval(
          Rect.fromCenter(center: Offset.zero, width: 6, height: 9.2),
          paint,
        )
        ..drawOval(
          Rect.fromCenter(center: const Offset(0, 7), width: 4.8, height: 4.4),
          paint,
        ),
    );
  }

  /// The poppy of remembrance pinned at [at].
  void _poppy(Canvas canvas, Offset at) {
    final dark = Paint()..color = const Color(0xFFB3262B);
    final red = Paint()..color = const Color(0xFFD9342B);
    Rect petal(double x, double y, double width, double height) =>
        Rect.fromCenter(
          center: at + Offset(x, y),
          width: width,
          height: height,
        );
    canvas
      ..drawOval(petal(-5.3, -1.2, 13.4, 15.4), dark)
      ..drawOval(petal(5.3, -1.2, 13.4, 15.4), dark)
      ..drawOval(petal(0, -6, 14.4, 13), red)
      ..drawOval(petal(0, 3.6, 14.4, 12.4), red)
      ..drawCircle(at, 3.1, Paint()..color = const Color(0xFF1B1B2A));
  }

  /// A paper crown worn askew on the top of a crest at [at], leaning to the [side] it is on.
  void _crown(Canvas canvas, Offset at, double side) {
    canvas
      ..save()
      ..translate(at.dx + side * 13, at.dy + 4)
      ..rotate(side * 0.38)
      ..scale(0.8)
      ..drawPath(
        Path()
          ..moveTo(-22, 10)
          ..lineTo(-22, -8)
          ..lineTo(-11, 2)
          ..lineTo(0, -14)
          ..lineTo(11, 2)
          ..lineTo(22, -8)
          ..lineTo(22, 10)
          ..quadraticBezierTo(0, 16, -22, 10)
          ..close(),
        Paint()..color = const Color(0xFFFFD257),
      )
      ..drawPath(
        Path()
          ..moveTo(-22, 3.4)
          ..quadraticBezierTo(0, 9.4, 22, 3.4)
          ..lineTo(22, 10)
          ..quadraticBezierTo(0, 16, -22, 10)
          ..close(),
        Paint()..color = const Color(0xFFF0B429),
      );
    final tip = Paint()..color = const Color(0xFFFFE9A8);
    for (final (x, y) in [(-22.0, -8.6), (0.0, -14.6), (22.0, -8.6)]) {
      canvas.drawCircle(Offset(x, y), 2.6, tip);
    }
    final blue = Paint()..color = const Color(0xFF3B7DD8);
    canvas
      ..drawCircle(const Offset(-12, 8.2), 2, blue)
      ..drawCircle(
        const Offset(0, 9.6),
        2.3,
        Paint()..color = const Color(0xFFE8443A),
      )
      ..drawCircle(const Offset(12, 8.2), 2, blue)
      ..restore();
  }

  @override
  bool shouldRepaint(RowDecorPainter old) =>
      old.decor != decor ||
      old.frame != frame ||
      old.toScene != toScene ||
      old.over != over;
}
