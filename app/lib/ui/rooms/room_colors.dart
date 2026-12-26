import 'package:material_ui/material_ui.dart';

/// The colours of the rooms, by Google Calendar's number for them, under the names it gives them:
/// a booking has the same here and there. In the order new rooms take them.
const roomColors = <int, ({String name, Color color})>{
  11: (name: 'Tomate', color: Color(0xffd50000)),
  2: (name: 'Sauge', color: Color(0xff33b679)),
  5: (name: 'Banane', color: Color(0xfff6bf26)),
  3: (name: 'Raisin', color: Color(0xff8e24aa)),
  1: (name: 'Lavande', color: Color(0xff7986cb)),
  8: (name: 'Graphite', color: Color(0xff616161)),
  6: (name: 'Mandarine', color: Color(0xfff4511e)),
};

class RoomDot extends StatelessWidget {
  const RoomDot(this.color, {super.key, this.size = 12});

  final int color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: roomColors[color]!.color,
    ),
  );
}
