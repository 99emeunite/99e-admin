import 'package:flutter/material.dart' as m;
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../theme.dart';
import 'category_breakdown.dart';
import 'entries.dart';

/// [books] to print, as they were on [asOf]: the balance of each activity and the year's, how the
/// year splits among the categories, then each activity with its expenses and income, the earliest
/// first.
Future<Uint8List> booksPdf(SectionBooks books, {required DateTime asOf}) async {
  Future<Font> font(String name) async =>
      Font.ttf(await rootBundle.load('assets/fonts/$name.ttf'));
  final regular = await font('Barlow-Regular');
  final bold = await font('Barlow-SemiBold');
  final title = '${books.section.name} · ${books.year.label}';
  final pdf = Document(
    title: 'Comptabilité $title',
    theme: ThemeData.withFont(base: regular, bold: bold).copyWith(
      defaultTextStyle: _text.copyWith(font: regular, fontBold: bold),
    ),
  );
  pdf.addPage(
    MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const EdgeInsets.all(40),
      footer: (context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('$title · situation au ${frDate(asOf)}', style: _small),
            Text(
              'Page ${context.pageNumber} / ${context.pagesCount}',
              style: _small,
            ),
          ],
        ),
      ),
      build: (_) => [
        Text(
          'Comptabilité ${books.section.name}',
          style: _strong.copyWith(fontSize: 20),
        ),
        Text(
          'Année scoute ${books.year.label} · situation au ${frDate(asOf)}',
          style: _small,
        ),
        _heading('Récapitulatif des activités'),
        _summary(books),
        ..._outstanding(books.entries),
        if (books.entries.isNotEmpty) ...[
          _heading('Répartition par catégorie'),
          _categories(books, books.entries),
        ],
        if (books.activities.isNotEmpty) ...[
          NewPage(),
          _heading('Détail des activités'),
          for (final a in books.activities) ..._activity(books, a),
        ],
      ],
    ),
  );
  return pdf.save();
}

final _colors = buildTheme(m.Brightness.light).colorScheme;

PdfColor _pdf(m.Color color) => PdfColor.fromInt(color.toARGB32());

final _text = TextStyle(fontSize: 9.5, color: _pdf(_colors.onSurface));
final _strong = _text.copyWith(fontWeight: FontWeight.bold);
final _small = _text.copyWith(
  fontSize: 8,
  color: _pdf(_colors.onSurfaceVariant),
);

Widget _heading(String text) => Padding(
  padding: const EdgeInsets.only(top: 18, bottom: 6),
  child: Text(
    text,
    style: _strong.copyWith(fontSize: 13, color: _pdf(_colors.secondary)),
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

Widget _amount(int cents, {TextStyle? style}) => _cell(
  Text(
    euros(cents),
    style: (style ?? _text).copyWith(
      color: cents < 0 ? _pdf(_colors.error) : null,
    ),
  ),
  end: true,
);

/// [rows] under [header], again at the top of each page they go on to; [amounts] are the columns set
/// to the right.
Table _table({
  required List<String> header,
  required Set<int> amounts,
  required Map<int, TableColumnWidth> widths,
  required List<TableRow> rows,
}) => Table(
  columnWidths: widths,
  border: TableBorder(
    horizontalInside: BorderSide(
      color: _pdf(_colors.surfaceContainerHighest),
      width: .5,
    ),
  ),
  children: [
    TableRow(
      repeat: true,
      decoration: BoxDecoration(color: _pdf(_colors.primaryContainer)),
      children: [
        for (final (i, text) in header.indexed)
          _cell(Text(text, style: _strong), end: amounts.contains(i)),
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
          ? BoxDecoration(color: _pdf(_colors.surfaceContainer))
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

/// The expenses beside the income.
Widget _categories(SectionBooks books, Iterable<Entry> entries) {
  Table kind(CategoryKind kind, String title) => _table(
    header: [title, 'Montant', 'Part'],
    amounts: const {1, 2},
    widths: const {
      0: FlexColumnWidth(),
      1: FixedColumnWidth(70),
      2: FixedColumnWidth(38),
    },
    rows: [
      for (final s in categoryShares(books, entries, kind))
        TableRow(
          children: [
            _cell(Text(s.name)),
            _amount(s.amount),
            _cell(Text(percentText(s)), end: true),
          ],
        ),
    ],
  );
  return Partitions(
    children: [
      Partition(child: kind(CategoryKind.expense, 'Dépenses')),
      Partition(width: 16, child: Table()),
      Partition(child: kind(CategoryKind.income, 'Recettes')),
    ],
  );
}

List<Widget> _activity(SectionBooks books, Activity activity) {
  final entries = _entriesOf(books, activity);
  final (:income, :expenses) = balanceOf(entries);
  return [
    // Room for its name, its figures and its first lines, which would otherwise end a page alone.
    NewPage(freeSpace: 150),
    Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 2),
      child: Text(activity.name, style: _strong.copyWith(fontSize: 12)),
    ),
    Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        [
          _state(books, activity),
          if (activity.common) 'Activité commune',
          'Dépenses ${euros(expenses)}',
          'Recettes ${euros(income)}',
          'Bénéfice ${euros(income - expenses)}',
        ].join(' · '),
      ),
    ),
    if (entries.isEmpty)
      Text('Aucune dépense ni recette.', style: _small)
    else ...[
      _categories(books, entries),
      SizedBox(height: 8),
      _operations(books, entries),
      ..._outstanding(entries),
    ],
  ];
}

Table _operations(SectionBooks books, List<Entry> entries) => _table(
  header: const ['Date', 'Opération', 'Dépense', 'Recette'],
  amounts: const {2, 3},
  widths: const {
    0: FixedColumnWidth(62),
    1: FlexColumnWidth(),
    2: FixedColumnWidth(75),
    3: FixedColumnWidth(75),
  },
  rows: [
    for (final e in entries.reversed)
      TableRow(
        children: [
          _cell(Text(frDate(e.fields.date))),
          _cell(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.fields.description),
                Text(
                  [
                    categoriesText(books, e.fields.categories),
                    howPaid(books, e),
                    if (e.waiting) 'En attente d’envoi',
                  ].join(' · '),
                  style: _small,
                ),
              ],
            ),
          ),
          for (final kind in CategoryKind.values)
            e.kind == kind ? _amount(e.fields.amount) : SizedBox(),
        ],
      ),
  ],
);
