import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../planning/month_bar.dart';
import '../planning/month_list.dart';
import '../planning/month_loader.dart';
import '../planning/month_planning.dart';
import '../planning/month_swipe.dart';
import '../scope.dart';
import '../shell.dart';
import 'booking_bar.dart';
import 'booking_dialog.dart';
import 'event_colors.dart';

/// The planning of the unit's rooms, a month at a time: the unit's meetings and the bookings, on a
/// grid then in a list, those that wait for the member's approval first.
class RoomsScreen extends StatefulWidget {
  const RoomsScreen({super.key});

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> with ReloadsWhenBack {
  RoomsPage? _page;
  Object? _error;

  /// The only room shown; every one when null.
  int? _roomId;

  /// The month shown, by its first day: today's until the member turns to another.
  DateTime? _month;

  /// The month as a grid above its list.
  var _grid = true;

  /// The booking whose bar is open on what the member does with it.
  int? _open;

  /// Asks again while the calendar has yet to receive a booking: it does so seconds after it is made.
  Timer? _again;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    _again?.cancel();
    try {
      final page = await context.readApp.rooms();
      if (!mounted) return;
      setState(() {
        _page = page;
        if (!page.rooms.any((r) => r.id == _roomId)) _roomId = null;
        _month ??= DateTime(page.today.year, page.today.month);
        _error = null;
      });
      if (page.bookings.any((b) => b.inCalendar == false)) {
        _again?.cancel();
        _again = Timer(const Duration(seconds: 5), _load);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _show(DateTime month) => setState(() => _month = month);

  Future<void> _openList() async {
    await context.push('/rooms/list');
    await _load();
  }

  Future<void> _book() async {
    final startsAt = await showDialog<DateTime>(
      context: context,
      builder: (_) => BookingDialog(page: _page!, roomId: _roomId),
    );
    if (startsAt == null || !mounted) return;
    setState(() => _month = DateTime(startsAt.year, startsAt.month));
    await _load();
  }

  Future<void> _change(Future<void> Function() change) async {
    try {
      await change();
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) await _load();
  }

  Future<void> _cancel(Booking b, String room) async {
    if (!await confirm(
      context,
      title: 'Annuler cette réservation ?',
      message:
          '$room, ${periodText(b.startsAt, b.endsAt)}, pour ${b.section} : le local redevient libre.',
      action: 'Annuler la réservation',
    )) {
      return;
    }
    if (mounted) await _change(() => context.readApp.cancelBooking(b.id));
  }

  Future<void> _refuse(Booking b, String room) async {
    if (!await confirm(
      context,
      title: 'Refuser cette réservation ?',
      message:
          '$room, ${periodText(b.startsAt, b.endsAt)}, pour ${b.section} : le local redevient libre.',
      action: 'Refuser',
    )) {
      return;
    }
    if (mounted) {
      await _change(() => context.readApp.decideBooking(b.id, accept: false));
    }
  }

  /// What an open booking says and offers: when it is, who made it, and the member's buttons.
  Widget _details(Booking b, Room room, RoomsPage page) {
    final theme = Theme.of(context);
    final decides = page.decides && b.status == BookingStatus.pending;
    final buttons = [
      if (decides) ...[
        FilledButton(
          onPressed: () =>
              _change(() => context.readApp.decideBooking(b.id, accept: true)),
          child: const Text('Accepter'),
        ),
        OutlinedButton(
          onPressed: () => _refuse(b, room.name),
          child: const Text('Refuser'),
        ),
      ],
      if (b.status == BookingStatus.refused)
        OutlinedButton(
          onPressed: () => _change(() => context.readApp.cancelBooking(b.id)),
          child: const Text('Retirer de la liste'),
        )
      else if (b.canCancel && !decides)
        OutlinedButton(
          onPressed: () => _cancel(b, room.name),
          child: const Text('Annuler la réservation'),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          DateUtils.isSameDay(b.startsAt, b.endsAt)
              ? '${frDayDate(b.startsAt)}, de ${frTime(b.startsAt)} à ${frTime(b.endsAt)}'
              : 'Du ${frDate(b.startsAt)} ${frTime(b.startsAt)} au ${frDate(b.endsAt)} ${frTime(b.endsAt)}',
        ),
        if (b.bookedBy case final name?)
          Text('Réservation de $name', style: theme.textTheme.bodySmall),
        if (b.inCalendar case final sent?) _sync(sent),
        if (b.status == BookingStatus.pending && !page.decides)
          Text(
            'À approuver par le staff d’unité',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.secondary,
            ),
          ),
        if (buttons.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 8, runSpacing: 4, children: buttons),
          ),
      ],
    );
  }

  Widget _sync(bool sent) {
    final theme = Theme.of(context);
    final color = sent
        ? theme.colorScheme.onSurfaceVariant
        : theme.colorScheme.secondary;
    return Row(
      children: [
        Icon(
          sent ? LineIcons.check : LineIcons.arrowsClockwise,
          size: 14,
          color: color,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            sent
                ? 'Synchronisée avec Google Agenda'
                : 'Pas encore synchronisée avec Google Agenda',
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }

  /// The month shown; what the staff has yet to approve and what it refused the member's sections
  /// stand apart, whatever their month.
  Widget _monthPart(RoomsPage page, MonthData<List<Booking>> data) {
    final theme = Theme.of(context);
    final rooms = {for (final r in page.rooms) r.id: r};
    bool shows(Booking b) => _roomId == null || b.roomId == _roomId;
    // The month is read after the page: a room may be gone, or new, meanwhile.
    final bookings = [
      for (final b in data.planned ?? const <Booking>[])
        if (rooms[b.roomId] case final room? when shows(b)) (b, room),
    ];
    List<Widget> apart(String title, BookingStatus status, {Color? color}) {
      final listed = page.bookings.where((b) => b.status == status && shows(b));
      return [
        if (listed.isNotEmpty) ...[
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(color: color),
          ),
          const SizedBox(height: 4),
          for (final b in listed)
            DayRow(
              day: b.fromDay,
              until: b.toDay.isAfter(b.fromDay) ? b.toDay : null,
              inMonth: DateUtils.isSameMonth(b.fromDay, _month),
              color: color,
              children: [
                BookingBar(
                  booking: b,
                  room: rooms[b.roomId]!,
                  details: _details(b, rooms[b.roomId]!, page),
                ),
              ],
            ),
        ],
      ];
    }

    return MonthPlanning(
      month: _month!,
      today: page.today,
      grid: _grid,
      data: data,
      marks: [
        for (final (b, room) in bookings)
          bookingMark(b, room, theme.colorScheme),
      ],
      bars: [
        for (final (b, room) in bookings)
          (
            fromDay: b.fromDay,
            toDay: b.toDay,
            bar: BookingBar(
              booking: b,
              room: room,
              onTap: () => setState(() => _open = _open == b.id ? null : b.id),
              details: _open == b.id ? _details(b, room, page) : null,
            ),
          ),
      ],
      apart: [
        if (page.decides) ...apart('À approuver', BookingStatus.pending),
        ...apart(
          'Refusées par le staff d’unité',
          BookingStatus.refused,
          color: theme.colorScheme.error,
        ),
      ],
      empty: 'Rien de prévu ce mois-ci.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    if (page == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    if (!page.reads || page.rooms.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: PageBody(
          children: [
            if (!page.reads)
              Text(
                page.linked
                    ? 'Les locaux se réservent par les animateurs, pour leur section, et par le staff d’unité.'
                    : 'Ton compte n’est relié à aucun membre de l’unité, les Locaux ne savent donc pas encore quelle section est la tienne. Un administrateur le relie à ta fiche dans le mode admin, onglet « Utilisateurs ».',
              )
            else ...[
              Text(
                page.decides
                    ? 'Aucun local pour l’instant.'
                    : 'Aucun local pour l’instant : le staff d’unité les ajoute ici.',
              ),
              if (page.decides) ...[
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    icon: const Icon(LineIcons.plus),
                    label: const Text('Ajouter les locaux'),
                    onPressed: _openList,
                  ),
                ),
              ],
            ],
          ],
        ),
      );
    }
    Widget padded(Widget child, {double side = 16}) => Padding(
      padding: EdgeInsets.symmetric(horizontal: side),
      child: child,
    );
    return MonthSwipe(
      month: _month!,
      onShow: _show,
      builder: (context, slide) => PlanningPage(
        onRefresh: _load,
        children: [
          padded(
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: page.sections.isEmpty
                        ? null
                        : FilledButton.icon(
                            onPressed: _book,
                            icon: const Icon(LineIcons.plus),
                            label: const Text('Réserver un local'),
                          ),
                  ),
                ),
                MonthViewButtons(
                  grid: _grid,
                  onChanged: (grid) => setState(() => _grid = grid),
                ),
              ],
            ),
          ),
          if (page.rooms.length > 1) ...[
            const SizedBox(height: 12),
            padded(
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  ChoiceChip(
                    label: const Text('Tous'),
                    selected: _roomId == null,
                    onSelected: (_) => setState(() => _roomId = null),
                  ),
                  for (final r in page.rooms)
                    ChoiceChip(
                      avatar: ColorDot(r.color),
                      showCheckmark: false,
                      label: Text(r.name),
                      selected: _roomId == r.id,
                      onSelected: (_) => setState(() => _roomId = r.id),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          padded(
            MonthBar(month: _month!, today: page.today, onShow: _show),
            side: 8,
          ),
          slide(
            MonthLoader(
              month: _month!,
              read: context.readApp.bookingsBetween,
              meetings: page.meetingsLinked,
              stamp: page,
              builder: (_, data) => _monthPart(page, data),
            ),
          ),
          if (page.decides && !page.calendarLinked)
            padded(
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'Aucun Google Agenda n’est relié : les réservations ne sont pas synchronisées.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          if (page.decides)
            padded(
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const AppIcon(AppIcons.listBullets),
                  title: const Text('Liste des locaux'),
                  subtitle: const Text(
                    'Leur nom, leur couleur, et ceux dont les réservations sont à approuver',
                  ),
                  trailing: const Icon(LineIcons.caretRight),
                  onTap: _openList,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
