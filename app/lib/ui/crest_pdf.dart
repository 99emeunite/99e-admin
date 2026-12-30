import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart';

/// A font of the app, by the name of its file.
Future<Font> appFont(String name) async =>
    Font.ttf(await rootBundle.load('assets/fonts/$name.ttf'));

/// [color] on white at [strength] of 1.
PdfColor wash(PdfColor color, double strength) => PdfColor(
  1 - (1 - color.red) * strength,
  1 - (1 - color.green) * strength,
  1 - (1 - color.blue) * strength,
);

const stitch = BorderStyle(pattern: [3.2, 2.1]);

/// [child] on a [ground] sewn all around in [thread], as a crest.
Widget patch({
  required PdfColor ground,
  required PdfColor thread,
  required EdgeInsets padding,
  required Widget child,
}) => Container(
  padding: const EdgeInsets.all(3),
  decoration: BoxDecoration(
    color: ground,
    borderRadius: BorderRadius.circular(9),
  ),
  child: Container(
    padding: padding,
    decoration: BoxDecoration(
      border: Border.all(color: thread, width: .8, style: stitch),
      borderRadius: BorderRadius.circular(6.5),
    ),
    child: child,
  ),
);

/// The first lines of a PDF, as a crest [height] tall: its [title] over its [subtitle], between the
/// [logo] of whom it is of and the [crest] of its module, in the crest's colours.
Widget banner({
  required String title,
  required String subtitle,
  required Font titles,
  required ImageProvider logo,
  required String crest,
  required PdfColor ground,
  required PdfColor rim,
  required PdfColor thread,
  double height = 48,
}) => Container(
  // The darker edge under a crest.
  padding: const EdgeInsets.only(bottom: 1.5),
  decoration: BoxDecoration(color: rim, borderRadius: BorderRadius.circular(9)),
  child: patch(
    ground: ground,
    thread: thread,
    padding: EdgeInsets.symmetric(horizontal: 10, vertical: height / 6),
    child: Row(
      children: [
        // Cut as [BranchLogo] cuts it: the unit's is a square to its corners.
        SizedBox.square(
          dimension: height,
          child: ClipRRect(
            horizontalRadius: height / 6,
            verticalRadius: height / 6,
            child: Image(logo),
          ),
        ),
        SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  font: titles,
                  fontSize: height * 11 / 24,
                  color: thread,
                ),
              ),
              Text(subtitle, style: TextStyle(fontSize: 8, color: thread)),
            ],
          ),
        ),
        SizedBox(width: 10),
        SvgImage(svg: crest, width: height - 2, height: height - 2),
      ],
    ),
  ),
);
