import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../planning/meeting_texts.dart';
import '../planning/month_grid.dart';
import '../planning/month_list.dart';
import 'event_colors.dart';

/// In the colour of its [room]: full once confirmed, an outline while it waits.
EventColors _colors(Booking booking, Room room, ColorScheme scheme) {
  final color = eventColors[room.color]!.color;
  EventColors outlined(Color outline) =>
      (ground: scheme.surface, ink: scheme.onSurface, outline: outline);
  return switch (booking.status) {
    BookingStatus.confirmed => (
      ground: color,
      ink: inkOn(color),
      outline: null,
    ),
    BookingStatus.pending => outlined(color),
    BookingStatus.refused => outlined(scheme.error),
  };
}

/// « 14-17 »; null for a booking of several days.
String? _hours(Booking booking) => booking.fromDay == booking.toDay
    ? shortHours(frTime(booking.startsAt), frTime(booking.endsAt))
    : null;

String? _waits(Booking booking) =>
    booking.status == BookingStatus.pending ? 'à approuver' : null;

/// A booking on the grid: its section and its hours, a band over its days when it has several.
MonthMark bookingMark(Booking booking, Room room, ColorScheme scheme) {
  final text = [booking.section, ?_hours(booking)].join(' ');
  return MonthMark(
    days: daysBetween(booking.fromDay, booking.toDay, null),
    unbroken: true,
    colors: _colors(booking, room, scheme),
    text: text,
    said: [room.name, text, ?_waits(booking)].join(', '),
  );
}

/// A booking in the list: its section, then its room, what it is for and when. A tap opens it on
/// its [details], given while it is open.
class BookingBar extends StatelessWidget {
  const BookingBar({
    super.key,
    required this.booking,
    required this.room,
    this.onTap,
    this.details,
  });

  final Booking booking;
  final Room room;
  final VoidCallback? onTap;
  final Widget? details;

  @override
  Widget build(BuildContext context) => EventBar(
    colors: _colors(booking, room, Theme.of(context).colorScheme),
    title: booking.section,
    detail: [
      room.name,
      booking.title,
      ?_hours(booking),
      ?_waits(booking),
    ].join(' · '),
    onTap: onTap,
    details: details,
  );
}
