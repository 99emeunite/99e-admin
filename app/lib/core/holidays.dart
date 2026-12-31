/// Easter Sunday of [year].
DateTime easterOf(int year) {
  // The anonymous Gregorian computus.
  final a = year % 19;
  final b = year ~/ 100;
  final c = year % 100;
  final h = (19 * a + b - b ~/ 4 - (b - (b + 8) ~/ 25 + 1) ~/ 3 + 15) % 30;
  final l = (32 + 2 * (b % 4) + 2 * (c ~/ 4) - h - c % 4) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  return DateTime(
    year,
    (h + l - 7 * m + 114) ~/ 31,
    (h + l - 7 * m + 114) % 31 + 1,
  );
}

/// The public holidays of Belgium in [year], Easter and Pentecost among them, by their names.
Map<DateTime, String> holidaysOf(int year) {
  final easter = easterOf(year);
  DateTime after(int days) =>
      DateTime(easter.year, easter.month, easter.day + days);
  return {
    DateTime(year): 'Jour de l’an',
    easter: 'Pâques',
    after(1): 'Lundi de Pâques',
    DateTime(year, 5): 'Fête du travail',
    after(39): 'Ascension',
    after(49): 'Pentecôte',
    after(50): 'Lundi de Pentecôte',
    DateTime(year, 7, 21): 'Fête nationale',
    DateTime(year, 8, 15): 'Assomption',
    DateTime(year, 11): 'Toussaint',
    DateTime(year, 11, 11): 'Armistice',
    DateTime(year, 12, 25): 'Noël',
  };
}
