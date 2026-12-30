import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart';

import '../../core/holidays.dart';
import '../../core/models.dart';
import '../crest_pdf.dart';
import '../messages.dart';

// The colours of the Calendrier's crest (assets/modules/schedule.svg): its ground and its rim, its
// stitches, then what its picture and its calendar are drawn in.
const _ground = PdfColor.fromInt(0xff2f3d8c);
const _rim = PdfColor.fromInt(0xff1b2559);
const _thread = PdfColor.fromInt(0xfffff6e2);
const _green = PdfColor.fromInt(0xff46a356);
const _fir = PdfColor.fromInt(0xff1f5a34);
const _sky = PdfColor.fromInt(0xff8fd3f4);
const _sun = PdfColor.fromInt(0xffffc94f);
const _orange = PdfColor.fromInt(0xffff7a4d);
const _day = PdfColor.fromInt(0xffdfe5ee);

// The crest has no red: the CU's (assets/modules/cu.svg), deepened to be read as text on white.
const _red = PdfColor.fromInt(0xffc4353a);

/// How the calendar draws what is of a kind, under its [name].
typedef _Look = ({String name, PdfColor ground, PdfColor ink});

// Lightened where the crest's own would leave its text hard to read.
final _looks = <ActivityKind, _Look>{
  ActivityKind.meeting: (name: 'Réunion', ground: wash(_green, .62), ink: _rim),
  ActivityKind.souper: (name: 'Souper', ground: _sun, ink: _rim),
  ActivityKind.christmas: (name: 'Veillée de Noël', ground: _fir, ink: _thread),
  ActivityKind.weekend: (name: 'Weekend', ground: _sky, ink: _rim),
  ActivityKind.camp: (
    name: 'Grand camp',
    ground: wash(_orange, .78),
    ink: _rim,
  ),
  ActivityKind.other: (
    name: 'Autre activité',
    ground: wash(_ground, .32),
    ink: _rim,
  ),
};
const _Look _council = (name: 'CU', ground: _ground, ink: _thread);

/// An activity or a council, as the calendar draws it from [fromDay] to [toDay].
typedef _Planned = ({
  DateTime fromDay,
  DateTime toDay,
  String? startsAt,
  String text,
  _Look look,
  bool draft,
});

/// What a month's column draws of [planned]: the days of the month it is on, [first] to [last], in
/// the [lane] it has among the [lanes] of what shares days with it; [starts] and [ends] are false
/// for what does so in another month.
typedef _Block = ({
  _Planned planned,
  int first,
  int last,
  int lane,
  int lanes,
  bool starts,
  bool ends,
});

/// The sizes a text is written in, the largest first.
const _sizes = [7.0, 6.5, 6.0, 5.5, 5.0, 4.5];
const _leading = 1.08;

// Barlow's capitals are .7 em tall.
const _capHeight = .7;

/// The scout year [page] shows on one A4 sheet laid flat, as it was on [asOf], in the colours of the
/// Calendrier's crest: a column a month from September to August, a line a day, the weekends and
/// the public holidays set apart, each activity and each council of the CU on its days, in the
/// colour of what it is.
Future<Uint8List> schedulePdf(
  SchedulePage page, {
  required DateTime asOf,
}) async {
  final regular = await appFont('Barlow-Regular');
  final bold = await appFont('Barlow-SemiBold');
  final titles = await appFont('BarlowSemiCondensed-SemiBold');
  final logo = MemoryImage(
    (await rootBundle.load(Branch.staff.logo)).buffer.asUint8List(),
  );
  final crest = await rootBundle.loadString(
    'assets/modules/schedule.svg',
    // Kept by the bundle, it never comes to the second test that asks for it.
    cache: false,
  );
  final year = scoutYearLabel(page.year);
  final first = DateTime(page.year, 9);
  final last = DateTime(page.year + 1, 8, 31);
  final planned =
      <_Planned>[
            for (final a in [...page.activities, ...page.beside.activities])
              (
                fromDay: a.fromDay,
                toDay: a.toDay,
                startsAt: a.startsAt,
                text: a.title,
                look: _looks[a.kind]!,
                draft: a.draft,
              ),
            for (final c in [...page.councils, ...page.beside.councils])
              (
                fromDay: c.day,
                toDay: c.day,
                startsAt: c.startsAt,
                text: _council.name,
                look: _council,
                draft: false,
              ),
          ]
          .where((p) => !p.toDay.isBefore(first) && !p.fromDay.isAfter(last))
          .toList()
        ..sort((a, b) {
          final days = a.fromDay.compareTo(b.fromDay);
          if (days != 0) return days;
          // The longest takes the first lane, for a day in it to stand beside it.
          final length = b.toDay.compareTo(a.toDay);
          return length != 0
              ? length
              : (a.startsAt ?? '').compareTo(b.startsAt ?? '');
        });
  final pdf = Document(
    title: 'Calendrier $year',
    theme: ThemeData.withFont(base: regular, bold: bold),
  );
  pdf.addPage(
    Page(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const EdgeInsets.all(20),
      build: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          banner(
            title: 'Calendrier de l’unité',
            subtitle:
                'Année scoute $year · situation au ${frDate(asOf)}${page.drafts ? ' · brouillon' : ''}',
            titles: titles,
            logo: logo,
            crest: crest,
            ground: _ground,
            rim: _rim,
            thread: _thread,
            height: 28,
          ),
          SizedBox(height: 5),
          Expanded(
            child: CustomPaint(
              size: const PdfPoint(double.infinity, double.infinity),
              painter: (canvas, size) => _Grid(
                canvas,
                size,
                regular: regular.getFont(context),
                bold: bold.getFont(context),
                titles: titles.getFont(context),
              ).draw(page.year, planned),
            ),
          ),
          SizedBox(height: 5),
          _legend(planned),
        ],
      ),
    ),
  );
  return pdf.save();
}

/// What the colours of the [planned] stand for, and those of the days.
Widget _legend(List<_Planned> planned) {
  final style = TextStyle(fontSize: 7, color: _rim);
  Widget key(Widget mark, String name) => Padding(
    padding: const EdgeInsets.only(right: 10),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        SizedBox(width: 3),
        Text(name, style: style),
      ],
    ),
  );
  Widget swatch(PdfColor? ground, {PdfColor? outline}) => Container(
    width: 9,
    height: 7,
    decoration: BoxDecoration(
      color: ground,
      border: outline == null
          ? null
          : Border.all(
              color: outline,
              width: .7,
              style: const BorderStyle(pattern: _dashes),
            ),
      borderRadius: BorderRadius.circular(1.8),
    ),
  );
  return Row(
    children: [
      for (final look in [..._looks.values, _council])
        if (planned.any((p) => p.look == look))
          key(swatch(look.ground), look.name),
      if (planned.any((p) => p.draft))
        key(swatch(null, outline: _rim), 'Brouillon'),
      Spacer(),
      key(swatch(_saturday), 'Samedi'),
      key(swatch(_sunday), 'Dimanche'),
      Text('Jour férié', style: style.copyWith(color: _red)),
    ],
  );
}

final _saturday = wash(_day, .55);
const _sunday = _day;
final _holiday = wash(_red, .13);
final _line = wash(_ground, .28);
const _dashes = [2, 1.3];

/// The blocks of [month], given by its first day, among [planned], the earliest first.
List<_Block> _blocks(List<_Planned> planned, DateTime month) {
  final lastDay = DateTime(month.year, month.month + 1, 0);
  final blocks = <_Block>[];
  var together = <({_Planned planned, int first, int last, int lane})>[];
  // The last day taken in each lane of those drawn together.
  final taken = <int>[];
  void close() {
    blocks.addAll([
      for (final b in together)
        (
          planned: b.planned,
          first: b.first,
          last: b.last,
          lane: b.lane,
          lanes: taken.length,
          starts: !b.planned.fromDay.isBefore(month),
          ends: !b.planned.toDay.isAfter(lastDay),
        ),
    ]);
    together = [];
    taken.clear();
  }

  for (final p in planned) {
    if (p.toDay.isBefore(month) || p.fromDay.isAfter(lastDay)) continue;
    final first = p.fromDay.isBefore(month) ? 1 : p.fromDay.day;
    final last = p.toDay.isAfter(lastDay) ? lastDay.day : p.toDay.day;
    if (taken.every((day) => day < first)) close();
    var lane = taken.indexWhere((day) => day < first);
    if (lane < 0) {
      lane = taken.length;
      taken.add(last);
    } else {
      taken[lane] = last;
    }
    together.add((planned: p, first: first, last: last, lane: lane));
  }
  close();
  return blocks;
}

/// [text] as [font] writes it in [width] by [height]: on the fewest lines, at the largest of
/// [_sizes] it is whole at, no word cut; at the smallest, cut where the room ends, when it is whole
/// at none.
({double size, List<String> lines, bool whole}) _fit(
  PdfFont font,
  String text,
  double width,
  double height,
) {
  double wide(String s) => font.stringMetrics(s).advanceWidth;
  final words = [
    for (final word in text.split(RegExp(r'\s+')))
      // What the font has no glyph for, as an emoji, would be drawn as an empty box.
      String.fromCharCodes(word.runes.where(font.isRuneSupported)),
  ].where((word) => word.isNotEmpty);

  /// The lines at a size [room] ems hold; [cut] is whether a word wider than a line was.
  ({List<String> lines, bool cut}) wrap(double room) {
    final lines = <String>[];
    var cut = false;
    var line = '';
    for (var word in words) {
      final longer = line.isEmpty ? word : '$line $word';
      if (wide(longer) <= room) {
        line = longer;
        continue;
      }
      if (line.isNotEmpty) lines.add(line);
      while (wide(word) > room && word.length > 1) {
        cut = true;
        var end = word.length - 1;
        while (end > 1 && wide(word.substring(0, end)) > room) {
          end--;
        }
        lines.add(word.substring(0, end));
        word = word.substring(end);
      }
      line = word;
    }
    if (line.isNotEmpty) lines.add(line);
    return (lines: lines, cut: cut);
  }

  for (final size in _sizes) {
    final (:lines, :cut) = wrap(width / size);
    if (!cut && lines.length * size * _leading <= height) {
      return (size: size, lines: lines, whole: true);
    }
  }
  final size = _sizes.last;
  final room = width / size;
  final lines = wrap(room).lines;
  final held = math.max(1, height ~/ (size * _leading));
  if (lines.length <= held) return (size: size, lines: lines, whole: false);
  var end = lines[held - 1];
  while (end.isNotEmpty && wide('$end…') > room) {
    end = end.substring(0, end.length - 1);
  }
  return (size: size, lines: [...lines.take(held - 1), '$end…'], whole: false);
}

/// The twelve months of a scout year, drawn on [canvas] from its top left corner.
class _Grid {
  _Grid(
    this.canvas,
    this.size, {
    required this.regular,
    required this.bold,
    required this.titles,
  });

  final PdfGraphics canvas;
  final PdfPoint size;
  final PdfFont regular;
  final PdfFont bold;
  final PdfFont titles;

  static const _yearHeight = 12.0;
  static const _monthHeight = 14.0;

  /// The room of a day's number and of its weekday.
  static const _labelWidth = 22.5;

  double get _column => size.x / 12;
  double get _row => (size.y - _yearHeight - _monthHeight) / 31;

  /// The box of the days [first] to [last] of the [month]th column, from [left] of it, [width]
  /// wide.
  PdfRect _days(int month, int first, int last, double left, double width) =>
      PdfRect(
        month * _column + left,
        _row * (31 - last),
        width,
        _row * (last - first + 1),
      );

  void _fill(PdfRect box, PdfColor color) => canvas
    ..setFillColor(color)
    ..drawBox(box)
    ..fillPath();

  /// [lines] in the middle of [box].
  void _write(
    PdfFont font,
    double fontSize,
    List<String> lines,
    PdfColor color,
    PdfRect box,
  ) {
    canvas.setFillColor(color);
    final line = fontSize * _leading;
    final top = box.verticalCenter + lines.length * line / 2;
    for (final (i, text) in lines.indexed) {
      canvas.drawString(
        font,
        fontSize,
        text,
        box.horizontalCenter -
            font.stringMetrics(text).advanceWidth * fontSize / 2,
        top - (i + .5) * line - _capHeight * fontSize / 2,
      );
    }
  }

  /// [text] as large as [box] holds it, along its height if it is larger so.
  void _fitted(PdfFont font, String text, PdfColor color, PdfRect box) {
    final flat = _fit(font, text, box.width, box.height);
    final turned = _fit(font, text, box.height, box.width);
    if (flat.whole ? flat.size >= turned.size : !turned.whole) {
      _write(font, flat.size, flat.lines, color, box);
      return;
    }
    canvas
      ..saveContext()
      ..setTransform(
        Matrix4.translationValues(box.right, box.bottom, 0)
          ..rotateZ(math.pi / 2),
      );
    _write(
      font,
      turned.size,
      turned.lines,
      color,
      PdfRect(0, 0, box.height, box.width),
    );
    canvas.restoreContext();
  }

  void _header(int startYear) {
    final top = size.y - _yearHeight;
    for (final (year, from, months) in [
      (startYear, 0, 4),
      (startYear + 1, 4, 8),
    ]) {
      final box = PdfRect(from * _column, top, months * _column, _yearHeight);
      _fill(box, _rim);
      _write(titles, 9, ['$year'], _thread, box);
    }
    for (var m = 0; m < 12; m++) {
      final name = frMonth((m + 8) % 12 + 1);
      final box = PdfRect(
        m * _column,
        top - _monthHeight,
        _column,
        _monthHeight,
      );
      _fill(box, _ground);
      _write(
        titles,
        9.5,
        ['${name[0].toUpperCase()}${name.substring(1)}'],
        _thread,
        box,
      );
    }
    canvas
      ..setStrokeColor(_thread)
      ..setLineWidth(.6)
      ..drawLine(4 * _column, size.y, 4 * _column, top)
      ..strokePath();
  }

  void _block(int month, _Block b) {
    final (:text, :look, :draft, fromDay: _, toDay: _, startsAt: _) = b.planned;
    final room = _column - _labelWidth - 1;
    final lane = room / b.lanes;
    final whole = _days(
      month,
      b.first,
      b.last,
      _labelWidth + b.lane * lane,
      lane,
    );
    // Between two months it goes on to the edge of the days.
    final box = PdfRect.fromLBRT(
      whole.left + .4,
      whole.bottom + (b.ends ? .7 : 0),
      whole.right - .4,
      whole.top - (b.starts ? .7 : 0),
    );
    const radius = 2.2;
    canvas.drawRRect(
      box.left,
      box.bottom,
      box.width,
      box.height,
      radius,
      radius,
    );
    if (draft) {
      canvas
        ..setFillColor(PdfColors.white)
        ..setStrokeColor(look.ground)
        ..setLineWidth(.9)
        ..setLineDashPattern(_dashes)
        ..fillAndStrokePath()
        ..setLineDashPattern();
    } else {
      // The corners of an edge it goes on from are square.
      if (!b.starts) {
        canvas.drawRect(box.left, box.top - radius, box.width, radius);
      }
      if (!b.ends) {
        canvas.drawRect(box.left, box.bottom, box.width, radius);
      }
      canvas
        ..setFillColor(look.ground)
        ..fillPath();
    }
    _fitted(
      titles,
      text,
      draft ? _rim : look.ink,
      PdfRect.fromLBRT(
        box.left + 1,
        box.bottom + .4,
        box.right - 1,
        box.top - .4,
      ),
    );
  }

  void draw(int startYear, List<_Planned> planned) {
    _header(startYear);
    final holidays = {...holidaysOf(startYear), ...holidaysOf(startYear + 1)};
    final months = [for (var m = 0; m < 12; m++) DateTime(startYear, 9 + m)];
    int daysIn(DateTime month) => DateTime(month.year, month.month + 1, 0).day;
    for (final (m, month) in months.indexed) {
      for (var d = 1; d <= daysIn(month); d++) {
        final day = DateTime(month.year, month.month, d);
        if (holidays.containsKey(day)) {
          _fill(_days(m, d, d, 0, _column), _holiday);
        } else if (day.weekday >= DateTime.saturday) {
          _fill(
            _days(m, d, d, 0, _column),
            day.weekday == DateTime.saturday ? _saturday : _sunday,
          );
        }
      }
    }
    canvas
      ..setStrokeColor(_line)
      ..setLineWidth(.35);
    for (var d = 1; d < 31; d++) {
      canvas.drawLine(0, _row * d, size.x, _row * d);
    }
    canvas.strokePath();
    for (final (m, month) in months.indexed) {
      // A month's column ends with its last day.
      if (daysIn(month) < 31) {
        _fill(_days(m, daysIn(month) + 1, 31, 0, _column), PdfColors.white);
      }
      final blocks = _blocks(planned, month);
      for (var d = 1; d <= daysIn(month); d++) {
        final day = DateTime(month.year, month.month, d);
        final holiday = holidays[day];
        final font = holiday != null || day.weekday >= DateTime.saturday
            ? bold
            : regular;
        final number = '$d';
        final weekday = frWeekday(day.weekday);
        final label = _days(m, d, d, 0, _labelWidth);
        final baseline = label.verticalCenter - _capHeight * 7 / 2;
        canvas
          ..setFillColor(holiday == null ? _rim : _red)
          ..drawString(
            font,
            7,
            number,
            label.left + 10 - font.stringMetrics(number).advanceWidth * 7,
            baseline,
          )
          ..drawString(
            font,
            7,
            // « Lu » to « Di ».
            '${weekday[0].toUpperCase()}${weekday[1]}',
            label.left + 12.2,
            baseline,
          );
        if (holiday != null &&
            !blocks.any((b) => b.first <= d && d <= b.last)) {
          _fitted(
            regular,
            holiday,
            _red,
            _days(m, d, d, _labelWidth + 1, _column - _labelWidth - 3),
          );
        }
        for (final b in blocks) {
          if (b.first == d) _block(m, b);
        }
      }
    }
    canvas
      ..setStrokeColor(_ground)
      ..setLineWidth(.6);
    for (var m = 1; m < 12; m++) {
      canvas.drawLine(m * _column, 0, m * _column, _row * 31);
    }
    canvas
      ..strokePath()
      ..setLineWidth(.9)
      ..drawRect(0, 0, size.x, size.y)
      ..strokePath();
  }
}
