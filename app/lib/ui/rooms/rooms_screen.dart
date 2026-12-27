import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'booking_dialog.dart';
import 'event_colors.dart';

/// The bookings to come of the unit's rooms, by day, those that wait for the member's approval first.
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

  Future<void> _book() async {
    final booked = await showDialog<bool>(
      context: context,
      builder: (_) => BookingDialog(page: _page!, roomId: _roomId),
    );
    if (booked == true) await _load();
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

  Widget _card(Booking b, RoomsPage page) {
    final theme = Theme.of(context);
    final room = page.rooms.firstWhere((r) => r.id == b.roomId);
    final status = switch (b.status) {
      BookingStatus.pending =>
        page.decides ? null : 'À approuver par le staff d’unité',
      BookingStatus.refused => 'Refusée par le staff d’unité',
      BookingStatus.confirmed => null,
    };
    return Card.outlined(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ColorDot(room.color),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${room.name} · ${b.title}',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        DateUtils.isSameDay(b.startsAt, b.endsAt)
                            ? '${frTime(b.startsAt)} – ${frTime(b.endsAt)}'
                            : '${frTime(b.startsAt)} – ${frDate(b.endsAt)} ${frTime(b.endsAt)}',
                      ),
                      Text(
                        '${b.section}${b.bookedBy == null ? '' : ' · ${b.bookedBy}'}',
                        style: theme.textTheme.bodySmall,
                      ),
                      if (b.inCalendar case final sent?) _sync(sent),
                      if (status != null)
                        Text(
                          status,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: b.status == BookingStatus.refused
                                ? theme.colorScheme.error
                                : theme.colorScheme.secondary,
                          ),
                        ),
                    ],
                  ),
                ),
                if (b.status == BookingStatus.refused)
                  IconButton(
                    tooltip: 'Retirer de la liste',
                    icon: const Icon(LineIcons.x),
                    onPressed: () =>
                        _change(() => context.readApp.cancelBooking(b.id)),
                  )
                else if (b.canCancel)
                  IconButton(
                    tooltip: 'Annuler la réservation',
                    icon: const DuoIcon(DuoIcons.trash),
                    onPressed: () => _cancel(b, room.name),
                  ),
              ],
            ),
            if (page.decides && b.status == BookingStatus.pending)
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () => _change(
                        () => context.readApp.decideBooking(b.id, accept: true),
                      ),
                      child: const Text('Accepter'),
                    ),
                    OutlinedButton(
                      onPressed: () => _refuse(b, room.name),
                      child: const Text('Refuser'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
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

  List<Widget> _byDay(List<Booking> bookings, RoomsPage page) => [
    for (final (i, b) in bookings.indexed) ...[
      if (i == 0 || !DateUtils.isSameDay(bookings[i - 1].startsAt, b.startsAt))
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(
            frDayDate(b.startsAt),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
      _card(b, page),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final page = _page;
    if (page == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    final theme = Theme.of(context);
    final tasks = OutlinedButton.icon(
      onPressed: () => context.push('/rooms/tasks'),
      icon: const DuoIcon(DuoIcons.calendarCheck),
      label: const Text('Tâches des locaux'),
    );
    final shown = [
      for (final b in page.bookings)
        if (_roomId == null || b.roomId == _roomId) b,
    ];
    final toDecide = [
      if (page.decides)
        for (final b in shown)
          if (b.status == BookingStatus.pending) b,
    ];
    final others = [
      for (final b in shown)
        if (!toDecide.contains(b)) b,
    ];
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (!page.reads)
            Text(
              page.linked
                  ? 'Les locaux se réservent par les animateurs, pour leur section, et par le staff d’unité.'
                  : 'Votre compte n’est relié à aucun membre de l’unité, les Locaux ne savent donc pas encore quelle section est la vôtre. Un administrateur le relie à votre fiche dans le mode admin, onglet « Utilisateurs ».',
            )
          else if (page.rooms.isEmpty) ...[
            Align(alignment: Alignment.centerLeft, child: tasks),
            const SizedBox(height: 16),
            const Text(
              'Aucun local pour l’instant : un administrateur les ajoute dans le mode admin, sous « Locaux ».',
            ),
            if (context.app.user!.isAdmin) ...[
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  icon: const Icon(LineIcons.plus),
                  label: const Text('Ajouter les locaux'),
                  onPressed: () => context.go('/admin/rooms'),
                ),
              ),
            ],
          ] else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (page.sections.isNotEmpty)
                  FilledButton.icon(
                    onPressed: _book,
                    icon: const Icon(LineIcons.plus),
                    label: const Text('Réserver un local'),
                  ),
                tasks,
              ],
            ),
            if (page.rooms.length > 1) ...[
              const SizedBox(height: 12),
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
            ],
            if (page.decides && !page.calendarLinked) ...[
              const SizedBox(height: 12),
              Text(
                'Aucun Google Agenda n’est relié : les réservations ne sont pas synchronisées.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (toDecide.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text('À approuver', style: theme.textTheme.titleLarge),
              ..._byDay(toDecide, page),
              const SizedBox(height: 24),
              Text('Réservations', style: theme.textTheme.titleLarge),
            ],
            if (others.isEmpty) ...[
              const SizedBox(height: 16),
              const Text('Aucune réservation à venir.'),
            ] else
              ..._byDay(others, page),
          ],
        ],
      ),
    );
  }
}
