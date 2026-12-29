import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' as m;
import 'package:pdf/pdf.dart';
// How package:pdf keeps what a page draws, which it has no public way to draw again on a sheet.
// ignore: implementation_imports
import 'package:pdf/src/pdf/obj/object_stream.dart';
import 'package:pdf/widgets.dart';

import '../../core/models.dart';
import '../messages.dart';
import 'category_breakdown.dart';
import 'entries.dart';

/// [books] to print, as they were on [asOf], in the colours of the Compta's crest: the section's
/// logo, the year's figures, the balance of each activity, how the year splits among the categories,
/// then each activity with its expenses and income, the earliest first: the incomes charged at once
/// to members on one line, as on the activity's page, or each on its own when [detailed]. Two pages
/// side by side on each A4 sheet.
Future<Uint8List> booksPdf(
  SectionBooks books, {
  required DateTime asOf,
  required bool detailed,
}) async {
  Future<Font> font(String name) async =>
      Font.ttf(await rootBundle.load('assets/fonts/$name.ttf'));
  final regular = await font('Barlow-Regular');
  final bold = await font('Barlow-SemiBold');
  final titles = await font('BarlowSemiCondensed-SemiBold');
  final logo = MemoryImage(
    (await rootBundle.load(books.section.branch.logo)).buffer.asUint8List(),
  );
  final crest = await rootBundle.loadString(
    'assets/modules/compta.svg',
    // Kept by the bundle, it never comes to the second test that asks for it.
    cache: false,
  );
  final title = '${books.section.name} · ${books.year.label}';
  final (:income, :expenses) = balanceOf(books.entries);
  final pdf = Document(
    title: 'Comptabilité $title',
    theme: ThemeData.withFont(base: regular, bold: bold).copyWith(
      defaultTextStyle: _text.copyWith(font: regular, fontBold: bold),
    ),
  );
  pdf.addPage(
    _TwoUp(
      footer: (context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          children: [
            _seam(_wash(_ground, .45)),
            SizedBox(height: 5),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('$title · situation au ${frDate(asOf)}', style: _small),
                Text(
                  'Page ${context.pageNumber} / ${context.pagesCount}',
                  style: _small,
                ),
              ],
            ),
          ],
        ),
      ),
      build: (_) => [
        _banner(books, asOf, titles: titles, logo: logo, crest: crest),
        SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _figure('Dépenses', expenses, _orange)),
            SizedBox(width: 8),
            Expanded(child: _figure('Recettes', income, _mint)),
            SizedBox(width: 8),
            Expanded(child: _figure('Bénéfice', income - expenses, _gold)),
          ],
        ),
        _heading('Récapitulatif des activités', titles),
        _summary(books),
        ..._outstanding(books.entries),
        if (books.entries.isNotEmpty) ...[
          _heading('Répartition par catégorie', titles),
          _categories(books, books.entries),
        ],
        if (books.activities.isNotEmpty) ...[
          // This heading's own 41 points and the room its first activity asks for.
          NewPage(freeSpace: 200),
          _heading('Détail des activités', titles),
          for (final a in books.activities)
            ..._activity(books, a, titles: titles, detailed: detailed),
        ],
      ],
    ),
  );
  return pdf.save();
}

/// Pages drawn two by two, side by side on A4 sheets laid flat.
class _TwoUp extends MultiPage {
  _TwoUp({required super.footer, required super.build})
    : super(
        pageFormat: PdfPageFormat(
          _sheet.width / 2 / _scale,
          _sheet.height / _scale,
        ),
        margin: const EdgeInsets.all(32),
      );

  static final _sheet = PdfPageFormat.a4.landscape;

  // An A4 page halved, at .71, would print the smallest text under 6 points.
  static const _scale = .77;

  @override
  void postProcess(Document document) {
    super.postProcess(document);
    final pdf = document.document;
    final pages = [...pdf.pdfPageList.pages];
    pdf.pdfPageList.pages.clear();
    late PdfPage sheet;
    late PdfGraphics graphics;
    for (final (i, page) in pages.indexed) {
      if (i.isEven) {
        sheet = PdfPage(pdf, pageFormat: _sheet)..altered = true;
        graphics = sheet.getGraphics();
      }
      final content = page.contents.single as PdfObjectStream;
      graphics
        ..saveContext()
        ..setTransform(
          m.Matrix4.translationValues(i % 2 * _sheet.width / 2, 0, 0)
            ..scaleByDouble(_scale, _scale, 1, 1),
        );
      (sheet.contents.single as PdfObjectStream).buf.putBytes(
        content.buf.output(),
      );
      graphics.restoreContext();
      page.fonts.values.forEach(sheet.addFont);
      page.xObjects.values.forEach(sheet.addXObject);
      page.inUse = content.inUse = false;
    }
  }
}

// The colours of the Compta's crest (assets/modules/compta.svg): its ground and its rim, its
// stitches, the slot and the coin.
const _ground = PdfColor.fromInt(0xff5a57b4);
const _rim = PdfColor.fromInt(0xff423f92);
const _thread = PdfColor.fromInt(0xfffff6e2);
const _ink = PdfColor.fromInt(0xff1f2260);
const _gold = PdfColor.fromInt(0xffffc94f);
const _orange = PdfColor.fromInt(0xffe8925a);

// The crest has no green: the mint of the notes in the wallet it showed before the piggy bank.
const _mint = PdfColor.fromInt(0xff5fb59a);

// The crest has no red: the CU's (assets/modules/cu.svg), deepened to be read as text on white.
const _loss = PdfColor.fromInt(0xffc4353a);

/// [color] on white at [strength] of 1.
PdfColor _wash(PdfColor color, double strength) => PdfColor(
  1 - (1 - color.red) * strength,
  1 - (1 - color.green) * strength,
  1 - (1 - color.blue) * strength,
);

const _text = TextStyle(fontSize: 9.5, color: _ink);
final _strong = _text.copyWith(fontWeight: FontWeight.bold);
final _small = _text.copyWith(fontSize: 8, color: _wash(_ink, .72));

const _stitch = BorderStyle(pattern: [3.2, 2.1]);

Widget _seam(PdfColor color) =>
    Divider(height: 1, thickness: .8, color: color, borderStyle: _stitch);

/// [child] on a [ground] sewn all around in [thread], as a crest.
Widget _patch({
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
      border: Border.all(color: thread, width: .8, style: _stitch),
      borderRadius: BorderRadius.circular(6.5),
    ),
    child: child,
  ),
);

Widget _banner(
  SectionBooks books,
  DateTime asOf, {
  required Font titles,
  required ImageProvider logo,
  required String crest,
}) => Container(
  // The darker edge under a crest.
  padding: const EdgeInsets.only(bottom: 1.5),
  decoration: BoxDecoration(
    color: _rim,
    borderRadius: BorderRadius.circular(9),
  ),
  child: _patch(
    ground: _ground,
    thread: _thread,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    child: Row(
      children: [
        // Cut as [BranchLogo] cuts it: the unit's is a square to its corners.
        SizedBox.square(
          dimension: 48,
          child: ClipRRect(
            horizontalRadius: 8,
            verticalRadius: 8,
            child: Image(logo),
          ),
        ),
        SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Comptabilité ${books.section.name}',
                style: TextStyle(font: titles, fontSize: 22, color: _thread),
              ),
              Text(
                'Année scoute ${books.year.label} · situation au ${frDate(asOf)}',
                style: _small.copyWith(color: _thread),
              ),
            ],
          ),
        ),
        SizedBox(width: 10),
        SvgImage(svg: crest, width: 46, height: 46),
      ],
    ),
  ),
);

Widget _figure(String label, int cents, PdfColor color) => _patch(
  ground: _wash(color, .22),
  thread: color,
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: _small),
      Text(
        euros(cents),
        style: _strong.copyWith(fontSize: 15, color: cents < 0 ? _loss : null),
      ),
    ],
  ),
);

Widget _heading(String text, Font titles) => Padding(
  padding: const EdgeInsets.only(top: 18, bottom: 6),
  child: Row(
    children: [
      Text(
        text,
        style: TextStyle(font: titles, fontSize: 14, color: _rim),
      ),
      SizedBox(width: 8),
      Expanded(child: _seam(_wash(_ground, .45))),
    ],
  ),
);

String _state(SectionBooks books, Activity activity) =>
    activity.closedIn(books.section.id) ? 'Clôturée' : 'Ouverte';

List<Entry> _entriesOf(SectionBooks books, Activity activity) => [
  for (final e in books.entries)
    if (e.fields.activityId == activity.id) e,
];

Widget _cell(Widget child, {bool end = false}) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
  alignment: end ? Alignment.topRight : Alignment.topLeft,
  child: child,
);

Widget _amount(int cents, {TextStyle style = _text}) => _cell(
  Text(euros(cents), style: style.copyWith(color: cents < 0 ? _loss : null)),
  end: true,
);

/// [rows] under [header], on [ground] and again at the top of each page they go on to; [amounts] are
/// the columns set to the right.
Table _table({
  required List<String> header,
  required Set<int> amounts,
  required Map<int, TableColumnWidth> widths,
  required List<TableRow> rows,
  PdfColor ground = _ground,
  PdfColor color = _thread,
}) => Table(
  columnWidths: widths,
  border: TableBorder(
    horizontalInside: BorderSide(color: _wash(_ground, .25), width: .5),
  ),
  children: [
    TableRow(
      repeat: true,
      decoration: BoxDecoration(
        color: ground,
        borderRadius: BorderRadius.circular(4),
      ),
      children: [
        for (final (i, text) in header.indexed)
          _cell(
            Text(text, style: _strong.copyWith(color: color)),
            end: amounts.contains(i),
          ),
      ],
    ),
    ...rows,
  ],
);

Table _summary(SectionBooks books) {
  TableRow row(
    String name,
    Iterable<Entry> entries, {
    String state = '',
    bool total = false,
  }) {
    final (:income, :expenses) = balanceOf(entries);
    final style = total ? _strong : _text;
    return TableRow(
      decoration: total
          ? BoxDecoration(
              color: _thread,
              borderRadius: BorderRadius.circular(4),
            )
          : null,
      children: [
        _cell(Text(name, style: style)),
        _cell(Text(state, style: style)),
        _amount(expenses, style: style),
        _amount(income, style: style),
        _amount(income - expenses, style: style),
      ],
    );
  }

  return _table(
    header: const ['Activité', 'État', 'Dépenses', 'Recettes', 'Bénéfice'],
    amounts: const {2, 3, 4},
    widths: const {
      0: FlexColumnWidth(),
      1: FixedColumnWidth(60),
      2: FixedColumnWidth(80),
      3: FixedColumnWidth(80),
      4: FixedColumnWidth(80),
    },
    rows: [
      for (final a in books.activities)
        row(a.name, _entriesOf(books, a), state: _state(books, a)),
      row('Total ${books.year.label}', books.entries, total: true),
    ],
  );
}

/// What the figures of [entries] count though it is not received or paid yet.
List<Widget> _outstanding(Iterable<Entry> entries) {
  final (:due, :toRepay) = outstandingOf(entries);
  return [
    if (due != 0 || toRepay != 0)
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          'Dont ${[if (due != 0) '${euros(due)} de recettes encore à recevoir', if (toRepay != 0) '${euros(toRepay)} de dépenses pas encore payées ou remboursées'].join(' et ')}.',
          style: _small,
        ),
      ),
  ];
}

/// The expenses beside the income, each category over a bar as long as its share, as on the
/// « Catégories » tab.
Widget _categories(SectionBooks books, Iterable<Entry> entries) {
  Table kind(CategoryKind kind, String title, PdfColor color) => _table(
    header: [title, 'Montant', 'Part'],
    amounts: const {1, 2},
    widths: const {
      0: FlexColumnWidth(),
      1: FixedColumnWidth(70),
      2: FixedColumnWidth(38),
    },
    ground: _wash(color, .45),
    color: _ink,
    rows: [
      for (final s in categoryShares(books, entries, kind))
        TableRow(
          children: [
            _cell(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.name),
                  SizedBox(height: 2),
                  Row(
                    children: [
                      for (final (part, ground) in [
                        (s.amount, color),
                        (s.total - s.amount, _wash(color, .22)),
                      ])
                        Expanded(
                          flex: part,
                          child: Container(height: 2.5, color: ground),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            _amount(s.amount),
            _cell(Text(percentText(s)), end: true),
          ],
        ),
    ],
  );
  return Partitions(
    children: [
      Partition(child: kind(CategoryKind.expense, 'Dépenses', _orange)),
      Partition(width: 16, child: Table()),
      Partition(child: kind(CategoryKind.income, 'Recettes', _mint)),
    ],
  );
}

Widget _tag(String text, {required bool filled}) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
  decoration: BoxDecoration(
    color: filled ? _ground : null,
    border: Border.all(color: _ground, width: .6),
    borderRadius: BorderRadius.circular(6),
  ),
  child: Text(
    text,
    style: _small.copyWith(fontSize: 7, color: filled ? _thread : _rim),
  ),
);

List<Widget> _activity(
  SectionBooks books,
  Activity activity, {
  required Font titles,
  required bool detailed,
}) {
  final entries = _entriesOf(books, activity);
  final (:income, :expenses) = balanceOf(entries);
  return [
    // Room for its name, its figures and its first lines, which would otherwise end a page alone.
    NewPage(freeSpace: 160),
    Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 6),
      child: _patch(
        ground: _thread,
        thread: _ground,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    activity.name,
                    style: TextStyle(font: titles, fontSize: 13, color: _ink),
                  ),
                  SizedBox(height: 2),
                  Row(
                    children: [
                      _tag(
                        _state(books, activity),
                        filled: activity.closedIn(books.section.id),
                      ),
                      if (activity.common) ...[
                        SizedBox(width: 4),
                        _tag('Activité commune', filled: false),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            for (final (label, cents) in [
              ('Dépenses', expenses),
              ('Recettes', income),
              ('Bénéfice', income - expenses),
            ])
              SizedBox(
                width: 72,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(label, style: _small),
                    Text(
                      euros(cents),
                      style: _strong.copyWith(color: cents < 0 ? _loss : null),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
    if (entries.isEmpty)
      Text('Aucune dépense ni recette.', style: _small)
    else ...[
      _categories(books, entries),
      SizedBox(height: 8),
      _operations(books, entries, detailed: detailed),
      ..._outstanding(entries),
    ],
  ];
}

Table _operations(
  SectionBooks books,
  List<Entry> entries, {
  required bool detailed,
}) {
  TableRow row(
    Entry first,
    String description,
    List<String> details,
    int amount,
  ) => TableRow(
    children: [
      _cell(Text(frDate(first.fields.date))),
      _cell(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(description),
            Text(
              [
                categoriesText(books, first.fields.categories),
                ...details,
              ].join(' · '),
              style: _small,
            ),
          ],
        ),
      ),
      for (final kind in CategoryKind.values)
        first.kind == kind ? _amount(amount) : SizedBox(),
    ],
  );
  return _table(
    header: const ['Date', 'Opération', 'Dépense', 'Recette'],
    amounts: const {2, 3},
    widths: const {
      0: FixedColumnWidth(58),
      1: FlexColumnWidth(),
      2: FixedColumnWidth(70),
      3: FixedColumnWidth(70),
    },
    rows: [
      for (final group
          in detailed
              ? entries.reversed.map((e) => [e])
              : batchesOf(entries.reversed))
        if (group case [final e])
          row(e, e.fields.description, [
            howPaid(books, e),
            if (e.waiting) 'En attente d’envoi',
          ], e.fields.amount)
        else
          row(group.first, sharedDescription(group), [
            batchText(group),
          ], group.fold(0, (sum, e) => sum + e.fields.amount)),
    ],
  );
}
