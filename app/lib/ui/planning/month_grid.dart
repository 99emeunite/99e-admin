import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dashed_border.dart';
import '../messages.dart';
import '../rooms/event_colors.dart';
import 'meeting_texts.dart';

/// What the grid shows on each of its [days].
class MonthMark {
  const MonthMark({
    required this.days,
    this.unbroken = false,
    required this.colors,
    this.leading,
    required this.text,
    required this.said,
  });

  /// The first one first.
  final List<DateTime> days;

  /// Whether it goes on from its first day to its last: on several, it is one band over them.
  final bool unbroken;
  final EventColors colors;

  /// What a chip has before its text, for the size of an icon.
  final Widget Function(double size)? leading;
  final String text;

  /// What a screen reader says of it.
  final String said;

  bool get _band => unbroken && days.length > 1;
}

MonthMark _meetingMark(Meeting meeting, ColorScheme scheme) {
  final text = [meetingLabel(meeting), ?meetingHours(meeting)].join(' ');
  return MonthMark(
    days: daysBetween(meeting.fromDay, meeting.toDay, null),
    unbroken: true,
    colors: meetingColors(
      scheme,
      souper: meeting.souperOf != null,
      forLeaders: meeting.forLeaders,
    ),
    leading: switch (meeting.souperOf) {
      null => null,
      final section => (size) => Image.asset(
        section.branch.logo,
        width: size + 1,
        height: size + 1,
      ),
    },
    text: text,
    said: '$text${meeting.forLeaders ? ', pour les animateurs' : ''}',
  );
}

Border? _outline(EventColors colors) => switch (colors.outline) {
  null => null,
  final outline => Border.all(color: outline),
};

/// How the planning of a task draws a day: [kept] among the task's days, [removed] from them,
/// [ringed] as one the unit meets on, [faint] outside the task's period. [checked] is what a
/// screen reader says of it: null for a day that is neither on nor off.
class DayLook {
  const DayLook({
    this.kept = false,
    this.removed = false,
    this.ringed = false,
    this.faint = false,
    this.checked,
  });

  final bool kept;
  final bool removed;
  final bool ringed;
  final bool faint;
  final bool? checked;
}

/// What a day of the grid is drawn with, by the width it has: a phone's, or a wider screen's.
class _Sizes {
  _Sizes(this.cell);

  final double cell;

  bool get wide => cell >= 80;
  double get font => wide ? 13 : 11;
  double get icon => wide ? 14 : 10;
  double get number => wide ? 24 : 20;
  double get band => wide ? 20 : 16;
  double get inset => wide ? 5 : 2;

  /// What a chip has for its text: the cell less the chips' margin and their own padding.
  double get text => cell - 2 * _margin - 2 * inset;
}

const _family = 'BarlowSemiCondensed';

/// From the edge of a day to its chips: every pixel of a phone's day goes to the names.
const _margin = 3.0;

/// A month a week a line, from its Monday: on each day, the unit's meetings, then the [marks].
class MonthGrid extends StatelessWidget {
  const MonthGrid({
    super.key,
    required this.month,
    required this.today,
    required this.marks,
    required this.meetings,
    required this.onDay,
    this.look,
  });

  /// Its first day.
  final DateTime month;
  final DateTime today;
  final List<MonthMark> marks;
  final List<Meeting> meetings;

  /// What a tap on a day does; null for a day it does nothing on.
  final VoidCallback? Function(DateTime day) onDay;

  /// For the planning of a task; null where the days are only read.
  final DayLook Function(DateTime day)? look;

  /// The bands among [marks] that cross [week], on as few lines as hold them: each with the first
  /// and the last of the week's days it covers.
  static List<List<(MonthMark, int, int)>> _lanes(
    List<MonthMark> marks,
    List<DateTime?> week,
  ) {
    final days = week.nonNulls;
    final lanes = <List<(MonthMark, int, int)>>[];
    for (final m in marks.where((m) => m._band)) {
      final (first, last) = (m.days.first, m.days.last);
      if (first.isAfter(days.last) || last.isBefore(days.first)) continue;
      final from = week.indexOf(
        first.isBefore(days.first) ? days.first : first,
      );
      final to = week.indexOf(last.isAfter(days.last) ? days.last : last);
      final free = lanes.where((lane) => lane.last.$3 < from).firstOrNull;
      (free ?? (lanes..add([])).last).add((m, from, to));
    }
    return lanes;
  }

  /// [starts], [ends]: on its first and on its last day, not those of a week it crosses.
  Widget _band(
    _Sizes sizes,
    MonthMark mark, {
    required bool starts,
    required bool ends,
  }) {
    final round = Radius.circular(sizes.band / 2);
    return Container(
      height: sizes.band,
      margin: EdgeInsets.only(
        left: starts ? 4 : 1,
        right: ends ? 4 : 1,
        bottom: 2,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: mark.colors.ground,
        borderRadius: BorderRadius.horizontal(
          left: starts ? round : Radius.zero,
          right: ends ? round : Radius.zero,
        ),
        border: _outline(mark.colors),
      ),
      child: Text(
        mark.text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontFamily: _family,
          fontWeight: FontWeight.w600,
          fontSize: sizes.font + 1,
          height: 1.1,
          letterSpacing: 0,
          color: mark.colors.ink,
        ),
      ),
    );
  }

  Widget _cell(BuildContext context, _Sizes sizes, DateTime day, String said) {
    final scheme = Theme.of(context).colorScheme;
    final look = this.look?.call(day) ?? const DayLook();
    final onTap = onDay(day);
    const corners = BorderRadius.all(Radius.circular(4));
    final number = Text(
      '${day.day}',
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontSize: sizes.wide ? 14 : 12,
        height: 1.3,
        fontWeight: look.kept || DateUtils.isSameDay(day, today)
            ? FontWeight.w600
            : null,
        color: look.kept
            ? scheme.onPrimary
            : look.faint
            ? scheme.outlineVariant
            : look.removed
            ? scheme.onSurfaceVariant
            : DateUtils.isSameDay(day, today)
            ? scheme.secondary
            : scheme.onSurface,
        decoration: look.removed ? TextDecoration.lineThrough : null,
      ),
    );
    return Semantics(
      label: said,
      button: onTap != null && look.checked == null ? true : null,
      checked: onTap == null ? null : look.checked,
      excludeSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(0.5),
        child: Material(
          color: scheme.surface,
          shape: look.ringed
              ? RoundedRectangleBorder(
                  borderRadius: corners,
                  side: BorderSide(color: scheme.secondary, width: 3),
                )
              : look.kept
              ? RoundedRectangleBorder(
                  borderRadius: corners,
                  side: BorderSide(color: scheme.primary, width: 1.5),
                )
              : look.removed
              ? DashedBorder(
                  side: BorderSide(color: scheme.outlineVariant),
                  radius: 4,
                )
              : RoundedRectangleBorder(
                  borderRadius: corners,
                  side: BorderSide(color: scheme.surfaceContainerHighest),
                ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 3, 4, 0),
                child: look.kept
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: corners,
                        ),
                        child: number,
                      )
                    : number,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      final sizes = _Sizes(box.maxWidth / 7);
      final length = DateUtils.getDaysInMonth(month.year, month.month);
      final shown = [
        for (final m in meetings) _meetingMark(m, scheme),
        ...marks,
      ];
      final byDay = <DateTime, List<MonthMark>>{};
      for (final mark in shown) {
        for (final day in mark.days) {
          (byDay[day] ??= []).add(mark);
        }
      }
      String said(DateTime day) {
        final look = this.look?.call(day);
        return [
          '${frDayDate(day)}${look != null && look.ringed ? ', réunion choisie' : ''}',
          for (final mark in byDay[day] ?? const <MonthMark>[]) mark.said,
        ].join(' ; ');
      }

      List<Widget> chips(DateTime day) => [
        for (final mark in byDay[day] ?? const <MonthMark>[])
          if (!mark._band) _Chip(sizes: sizes, mark: mark),
      ];

      Widget week(List<DateTime?> days) => Stack(
        children: [
          Positioned.fill(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final day in days)
                  Expanded(
                    child: day == null
                        ? const SizedBox()
                        : _cell(context, sizes, day, said(day)),
                  ),
              ],
            ),
          ),
          // The days under it take the taps.
          IgnorePointer(
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: sizes.number),
                  for (final lane in _lanes(shown, days))
                    Row(
                      children: [
                        for (final (i, band) in lane.indexed) ...[
                          if (band.$2 - (i == 0 ? 0 : lane[i - 1].$3 + 1) > 0)
                            Spacer(
                              flex: band.$2 - (i == 0 ? 0 : lane[i - 1].$3 + 1),
                            ),
                          Expanded(
                            flex: band.$3 - band.$2 + 1,
                            child: _band(
                              sizes,
                              band.$1,
                              starts: days[band.$2] == band.$1.days.first,
                              ends: days[band.$3] == band.$1.days.last,
                            ),
                          ),
                        ],
                        if (lane.last.$3 < 6) Spacer(flex: 6 - lane.last.$3),
                      ],
                    ),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: sizes.wide ? 56 : 40,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final day in days)
                          Expanded(
                            child: day == null
                                ? const SizedBox()
                                : Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      _margin,
                                      0,
                                      _margin,
                                      2,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: chips(day),
                                    ),
                                  ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (var d = 1; d <= 7; d++)
                Expanded(
                  child: Text(
                    frWeekday(d)[0].toUpperCase(),
                    textAlign: TextAlign.center,
                    semanticsLabel: frWeekday(d),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ],
          ),
          for (var monday = 2 - month.weekday; monday <= length; monday += 7)
            week([
              for (var d = monday; d < monday + 7; d++)
                d < 1 || d > length
                    ? null
                    : DateTime(month.year, month.month, d),
            ]),
        ],
      );
    },
  );
}

/// The smallest a chip's text is drawn, of its usual size.
const _smallest = 0.75;

/// How much smaller [text] is drawn for its longest word to hold in [width]: a name goes to the
/// next line between its words, not inside one.
double _fit(String text, TextStyle style, double width) {
  final painter = TextPainter(textDirection: TextDirection.ltr);
  var widest = 0.0;
  for (final word in text.split(' ')) {
    painter
      ..text = TextSpan(text: word, style: style)
      ..layout();
    widest = max(widest, painter.width);
  }
  painter.dispose();
  return (width / widest).clamp(_smallest, 1);
}

/// A mark in a day of the grid.
class _Chip extends StatelessWidget {
  const _Chip({required this.sizes, required this.mark});

  final _Sizes sizes;
  final MonthMark mark;

  @override
  Widget build(BuildContext context) {
    final MonthMark(:colors, :text) = mark;
    final leading = mark.leading?.call(sizes.icon);
    final style = TextStyle(
      fontFamily: _family,
      fontWeight: FontWeight.w600,
      fontSize: sizes.font,
      height: 1.2,
      // The page's own would widen each word past what was measured for it.
      letterSpacing: 0,
      color: colors.ink,
    );
    // A pixel less: a word as wide as its line, to the rounding, would break.
    final room =
        sizes.text -
        1 -
        (leading == null ? 0 : sizes.icon + 3) -
        (colors.outline == null ? 0 : 2);
    final label = Text(
      text,
      // A section's name on a phone takes three, before the hours of its booking.
      maxLines: 4,
      overflow: TextOverflow.clip,
      textScaler: TextScaler.linear(_fit(text, style, room)),
      style: style,
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 2),
      padding: EdgeInsets.symmetric(horizontal: sizes.inset, vertical: 1),
      decoration: BoxDecoration(
        color: colors.ground,
        borderRadius: BorderRadius.circular(3),
        border: _outline(colors),
      ),
      child: leading == null
          ? label
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1, right: 2),
                  child: leading,
                ),
                Expanded(child: label),
              ],
            ),
    );
  }
}
