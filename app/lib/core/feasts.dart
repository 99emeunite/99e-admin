import 'holidays.dart';

/// What the home page is dressed in on a day: a feast, or a scenery in a season.
sealed class DayTheme {}

/// A day the home page dresses for.
enum Feast implements DayTheme {
  nouvelAn,
  epiphanie,
  nouvelAnChinois,
  chandeleur,
  valentin,
  carnaval,
  scoutisme,
  femmes,
  pi,
  patrick,
  eau,
  poissonAvril,
  paques,
  terre,
  georges,
  premierMai,
  quatreMai,
  rail,
  dixSeptMai,
  feteMeres,
  dinosaures,
  fetePeres,
  waterloo,
  printemps,
  ete,
  feteNationale,
  potter,
  perseides,
  paix,
  automne,
  halloween,
  muertos,
  armistice,
  enfance,
  handicap,
  nicolas,
  pullNoel,
  hiver,
  noel,
  sylvestre,
  vendredi13,
  camp,
  passages,
  arcEnCiel,
  anniversaire,
}

/// The day (MM-DD) the Chinese year starts in each year, as its calendar sets it: that of a new
/// moon in Beijing, which no rule of ours would tell apart in the years two of them fit.
const _chineseNewYears = {
  2026: '02-17',
  2027: '02-06',
  2028: '01-26',
  2029: '02-13',
  2030: '02-03',
  2031: '01-23',
  2032: '02-11',
  2033: '01-31',
  2034: '02-19',
  2035: '02-08',
  2036: '01-28',
  2037: '02-15',
  2038: '02-04',
  2039: '01-24',
  2040: '02-12',
  2041: '02-01',
  2042: '01-22',
  2043: '02-10',
  2044: '01-30',
  2045: '02-17',
  2046: '02-06',
  2047: '01-26',
  2048: '02-14',
  2049: '02-02',
  2050: '01-23',
};

/// Whose year the Chinese year that starts in [year] is, as « l’année … » goes on.
String chineseYearOf(int year) => const [
  'du Rat',
  'du Bœuf',
  'du Tigre',
  'du Lapin',
  'du Dragon',
  'du Serpent',
  'du Cheval',
  'de la Chèvre',
  'du Singe',
  'du Coq',
  'du Chien',
  'du Cochon',
][(year - 4) % 12];

const _seasons = [Feast.printemps, Feast.ete, Feast.automne, Feast.hiver];

enum Season { printemps, ete, automne, hiver }

/// What the home page shows of the life of the unit on a day without a feast.
enum Scenery {
  prairie,
  rando,
  feu,
  riviere,
  ronde,
  foret,
  jeu,
  woodcraft,
  orientation,
}

final class DayScenery implements DayTheme {
  const DayScenery(this.scenery, this.season);

  final Scenery scenery;
  final Season season;

  @override
  bool operator ==(Object other) =>
      other is DayScenery && other.scenery == scenery && other.season == season;

  @override
  int get hashCode => Object.hash(scenery, season);
}

/// The season [day] of the device's calendar is in.
Season seasonOn(DateTime day) {
  var season = Season.hiver;
  for (final next in Season.values) {
    if (!day.isBefore(_seasonStart(day.year, next.index))) season = next;
  }
  return season;
}

/// What the home page dresses for on [day] of the device's calendar: the birthday ([birthday], as
/// MM-DD) of the member the account is linked to, else the day one of their sections leaves for camp
/// ([campDays], as YYYY-MM-DD), else the day of the unit's passages ([passageDays], as they are),
/// else a day of the Opération Arc-en-Ciel ([arcEnCielDays], as they are), else the feast of the day,
/// else the season that began within the week.
Feast? feastOn(
  DateTime day, {
  String? birthday,
  List<String> campDays = const [],
  List<String> passageDays = const [],
  List<String> arcEnCielDays = const [],
}) {
  String two(int n) => n.toString().padLeft(2, '0');
  final monthDay = '${two(day.month)}-${two(day.day)}';
  // Born on 29 February: the 28th of a year without one.
  final leap = DateTime(day.year, 2, 29).month == 2;
  if (birthday == monthDay ||
      birthday == '02-29' && monthDay == '02-28' && !leap) {
    return Feast.anniversaire;
  }
  final iso = '${day.year}-$monthDay';
  if (campDays.contains(iso)) return Feast.camp;
  if (passageDays.contains(iso)) return Feast.passages;
  if (arcEnCielDays.contains(iso)) return Feast.arcEnCiel;
  final easter = easterOf(day.year);
  bool fromEaster(int days) {
    final date = DateTime(easter.year, easter.month, easter.day + days);
    return day.month == date.month && day.day == date.day;
  }

  // Some years on the day of an April feast, which it comes before.
  if (fromEaster(0)) return Feast.paques;
  final feast = switch (monthDay) {
    '01-01' => Feast.nouvelAn,
    '01-06' => Feast.epiphanie,
    '02-02' => Feast.chandeleur,
    '02-14' => Feast.valentin,
    '02-22' => Feast.scoutisme,
    '03-08' => Feast.femmes,
    '03-14' => Feast.pi,
    '03-17' => Feast.patrick,
    '03-22' => Feast.eau,
    '04-01' => Feast.poissonAvril,
    '04-22' => Feast.terre,
    '04-23' => Feast.georges,
    '05-01' => Feast.premierMai,
    '05-04' => Feast.quatreMai,
    '05-05' => Feast.rail,
    '05-17' => Feast.dixSeptMai,
    '06-01' => Feast.dinosaures,
    '06-18' => Feast.waterloo,
    '07-21' => Feast.feteNationale,
    '07-31' => Feast.potter,
    '08-12' => Feast.perseides,
    '09-21' => Feast.paix,
    '10-31' => Feast.halloween,
    '11-01' || '11-02' => Feast.muertos,
    '11-11' => Feast.armistice,
    '11-20' => Feast.enfance,
    '12-03' => Feast.handicap,
    '12-06' => Feast.nicolas,
    '12-25' => Feast.noel,
    '12-31' => Feast.sylvestre,
    _ => null,
  };
  if (feast != null) return feast;
  // Shrove Tuesday, the eve of the forty days of Lent and its six Sundays.
  if (fromEaster(-47)) return Feast.carnaval;
  if (_chineseNewYears[day.year] == monthDay) return Feast.nouvelAnChinois;
  if (day.weekday == DateTime.friday) {
    if (day.day == 13) return Feast.vendredi13;
    // Christmas Jumper Day, the third Friday of December.
    final third = day.day >= 15 && day.day <= 21;
    if (day.month == 12 && third) return Feast.pullNoel;
  }
  // Mother's Day and Father's Day in Belgium, the second Sunday of May and of June.
  if (day.weekday == DateTime.sunday && day.day >= 8 && day.day <= 14) {
    if (day.month == 5) return Feast.feteMeres;
    if (day.month == 6) return Feast.fetePeres;
  }
  final date = DateTime.utc(day.year, day.month, day.day);
  for (final (i, season) in _seasons.indexed) {
    final began = _seasonStart(day.year, i);
    final since = date
        .difference(DateTime.utc(began.year, began.month, began.day))
        .inDays;
    if (since >= 0 && since < 7) return season;
  }
  return null;
}

/// When the March equinox, the June solstice, the September equinox or the December solstice
/// ([index] 0 to 3) of [year] falls on the device's clock.
DateTime _seasonStart(int year, int index) {
  // Meeus, Astronomical Algorithms, table 27.B: the mean instant in Julian days, within a quarter
  // of an hour of the true one from the year 1000 to 3000.
  const mean = [
    [2451623.80984, 365242.37404, 0.05169, -0.00411, -0.00057],
    [2451716.56767, 365241.62603, 0.00325, 0.00888, -0.00030],
    [2451810.21715, 365242.01767, -0.11575, 0.00337, 0.00078],
    [2451900.05952, 365242.74049, -0.06223, -0.00823, 0.00032],
  ];
  final y = (year - 2000) / 1000;
  final [a, b, c, d, e] = mean[index];
  final julian = a + y * (b + y * (c + y * (d + y * e)));
  // 2440587.5: the Julian day of 1 January 1970 at 0:00 UTC.
  return DateTime.fromMillisecondsSinceEpoch(
    ((julian - 2440587.5) * 86400000).round(),
    isUtc: true,
  ).toLocal();
}
