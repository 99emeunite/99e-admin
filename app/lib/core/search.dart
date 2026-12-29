/// Whether [text] holds every word of [query], in any order, whatever their case or their accents.
bool matches(String text, String query) =>
    plain(query).split(RegExp(r'\s+')).every(plain(text).contains);

/// Without capitals nor accents, for two spellings of a name to be the same, and for names to sort.
String plain(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[àâä]'), 'a')
    .replaceAll(RegExp('[éèêë]'), 'e')
    .replaceAll(RegExp('[îï]'), 'i')
    .replaceAll(RegExp('[ôö]'), 'o')
    .replaceAll(RegExp('[ùûü]'), 'u')
    .replaceAll('ç', 'c');
