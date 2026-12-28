import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';

/// The colours of what the Google Calendar shows, by its number for them, under the names it gives
/// them: a booking has the same here and there. In the order new rooms take them.
const eventColors = <int, ({String name, Color color})>{
  11: (name: 'Tomate', color: Color(0xffd50000)),
  2: (name: 'Sauge', color: Color(0xff33b679)),
  5: (name: 'Banane', color: Color(0xfff6bf26)),
  3: (name: 'Raisin', color: Color(0xff8e24aa)),
  1: (name: 'Lavande', color: Color(0xff7986cb)),
  8: (name: 'Graphite', color: Color(0xff616161)),
  6: (name: 'Mandarine', color: Color(0xfff4511e)),
};

/// How a calendar draws what it shows; [outline] is null for what has none.
typedef EventColors = ({Color ground, Color ink, Color? outline});

/// How a meeting is drawn: the animateurs' own stand apart from the animés', and a section's
/// souper is outlined.
EventColors meetingColors(Meeting meeting, ColorScheme scheme) =>
    meeting.souperOf != null
    ? (ground: scheme.surface, ink: scheme.onSurface, outline: scheme.onSurface)
    : meeting.forLeaders
    ? (
        ground: scheme.primaryContainer,
        ink: scheme.onPrimaryContainer,
        outline: null,
      )
    : (ground: scheme.primary, ink: scheme.onPrimary, outline: null);

/// White or black, whichever reads better on [ground].
Color inkOn(Color ground) =>
    ThemeData.estimateBrightnessForColor(ground) == Brightness.dark
    ? Colors.white
    : Colors.black;

class ColorDot extends StatelessWidget {
  const ColorDot(this.color, {super.key, this.size = 12});

  final int color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: eventColors[color]!.color,
    ),
  );
}

/// Picks one of the [eventColors], naming what else has it ([takenBy]).
class ColorPicker extends StatelessWidget {
  const ColorPicker({
    super.key,
    required this.color,
    required this.takenBy,
    required this.onPicked,
  });

  final int color;
  final String? Function(int color) takenBy;
  final ValueChanged<int> onPicked;

  /// The first colour nothing has yet, for something new.
  static int free(String? Function(int color) takenBy) =>
      eventColors.keys.firstWhere(
        (c) => takenBy(c) == null,
        orElse: () => eventColors.keys.first,
      );

  String _name(int color) => switch (takenBy(color)) {
    null => eventColors[color]!.name,
    final other => '${eventColors[color]!.name}, déjà celle de $other',
  };

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Couleur : ${_name(color)}'),
      const SizedBox(height: 8),
      Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final c in eventColors.keys)
            Semantics(
              button: true,
              selected: c == color,
              child: Tooltip(
                message: _name(c),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => onPicked(c),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        width: 2,
                        color: c == color
                            ? Theme.of(context).colorScheme.onSurface
                            : Colors.transparent,
                      ),
                    ),
                    child: ColorDot(c, size: 28),
                  ),
                ),
              ),
            ),
        ],
      ),
    ],
  );
}
