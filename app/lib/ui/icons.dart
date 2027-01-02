import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// The icons the application draws, in colour, each in a square of 96: kept in the code, not in
/// files, so that one not shown yet is there without a connection too.
enum AppIcons {
  arrowLeft(
    '<path d="M84 48L14 48M32.5 66.3L14 48L32.5 29.7" fill="none" stroke="#6b68d6" stroke-width="11" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  arrowsLeftRight(
    '<path d="M12 32L84 32M71.2 19.3L84 32L71.2 44.7" fill="none" stroke="#25c1c4" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/><path d="M84 64L12 64M24.8 76.7L12 64L24.8 51.3" fill="none" stroke="#ff7a4d" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  axe(
    '<g transform="rotate(35 48 48)"><rect x="42" y="6" width="11" height="84" rx="5.5" fill="#b9774a"/><path d="M53 12H68C82 20 82 42 68 50H53Z" fill="#aab4c4"/><path d="M68 12C82 20 82 42 68 50L65 44C73 38 73 24 65 18Z" fill="#7d8798"/></g>',
  ),
  bank(
    '<path d="M48 8L90 34H6Z" fill="#6b68d6"/><rect x="10" y="34" width="76" height="8" rx="0" fill="#4b4994"/><rect x="20" y="42" width="10" height="32" rx="0" fill="#b9b7f5"/><rect x="43" y="42" width="10" height="32" rx="0" fill="#b9b7f5"/><rect x="66" y="42" width="10" height="32" rx="0" fill="#b9b7f5"/><rect x="8" y="74" width="80" height="12" rx="4" fill="#4b4994"/>',
  ),
  beerBottle(
    '<rect x="38" y="4" width="20" height="10" rx="3" fill="#ffc94f"/><path d="M40 12H56V28C56 36 66 40 66 52V82A7 7 0 0 1 59 89H37A7 7 0 0 1 30 82V52C30 40 40 36 40 28Z" fill="#b9774a"/><path d="M48 12H56V28C56 36 66 40 66 52V82A7 7 0 0 1 59 89H48Z" fill="#8a4a2f"/><rect x="30" y="54" width="36" height="20" rx="0" fill="#fff6e2"/>',
  ),
  bell(
    '<circle cx="48" cy="80" r="11" fill="#ff7a4d"/><circle cx="48" cy="13" r="7" fill="#e8925a"/><path d="M48 13C66 13 75 26 75 42C75 56 79 62 86 69A4.5 4.5 0 0 1 83 77H13A4.5 4.5 0 0 1 10 69C17 62 21 56 21 42C21 26 30 13 48 13Z" fill="#ffc94f"/><path d="M58 15C69 19 75 30 75 42C75 56 79 62 86 69A4.5 4.5 0 0 1 83 77H60C66 60 66 34 58 15Z" fill="#e8925a"/><path d="M33 43Q33 30 42 26" fill="none" stroke="#fff6e2" stroke-width="5.5" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  broom(
    '<path d="M74 8L46 50" fill="none" stroke="#b9774a" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/><path d="M32 42L62 60L48 90L10 68Z" fill="#ffc94f"/><path d="M47 51L62 60L48 90L29 79Z" fill="#e8925a"/><path d="M31 42L62 60" fill="none" stroke="#ff7a4d" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  cake(
    '<rect x="44" y="22" width="8" height="26" rx="3" fill="#ffc94f"/><path d="M48 6C53 12 53 17 48 20C43 17 43 12 48 6Z" fill="#ff7a4d"/><rect x="12" y="44" width="72" height="40" rx="9" fill="#e0709c"/><path d="M12 58V53A9 9 0 0 1 21 44H75A9 9 0 0 1 84 53V58Q78 66 72 58Q66 66 60 58Q54 66 48 58Q42 66 36 58Q30 66 24 58Q18 66 12 58Z" fill="#f8c9da"/><rect x="6" y="80" width="84" height="8" rx="4" fill="#b84a78"/>',
  ),
  calendarBlank(
    '<rect x="12" y="18" width="72" height="68" rx="10" fill="#dde1fa"/><path d="M12 40V28A10 10 0 0 1 22 18H74A10 10 0 0 1 84 28V40Z" fill="#ff7a4d"/><rect x="27" y="9" width="8" height="18" rx="4" fill="#7d8798"/><rect x="61" y="9" width="8" height="18" rx="4" fill="#7d8798"/>',
  ),
  calendarCheck(
    '<rect x="12" y="18" width="72" height="68" rx="10" fill="#dde1fa"/><path d="M12 40V28A10 10 0 0 1 22 18H74A10 10 0 0 1 84 28V40Z" fill="#ff7a4d"/><rect x="27" y="9" width="8" height="18" rx="4" fill="#7d8798"/><rect x="61" y="9" width="8" height="18" rx="4" fill="#7d8798"/><path d="M32 61L44 73L65 50" fill="none" stroke="#3a9a5c" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  calendarDots(
    '<rect x="12" y="18" width="72" height="68" rx="10" fill="#dde1fa"/><path d="M12 40V28A10 10 0 0 1 22 18H74A10 10 0 0 1 84 28V40Z" fill="#ff7a4d"/><rect x="27" y="9" width="8" height="18" rx="4" fill="#7d8798"/><rect x="61" y="9" width="8" height="18" rx="4" fill="#7d8798"/><circle cx="32" cy="54" r="5" fill="#6b68d6"/><circle cx="32" cy="71" r="5" fill="#6b68d6"/><circle cx="48" cy="54" r="5" fill="#6b68d6"/><circle cx="48" cy="71" r="5" fill="#6b68d6"/><circle cx="64" cy="54" r="5" fill="#6b68d6"/><circle cx="64" cy="71" r="5" fill="#ff7a4d"/>',
  ),
  camera(
    '<path d="M30 26L37 12H59L66 26Z" fill="#4b4994"/><rect x="6" y="24" width="84" height="60" rx="11" fill="#6b68d6"/><circle cx="48" cy="54" r="19" fill="#fff6e2"/><circle cx="48" cy="54" r="12" fill="#2f8fc0"/><circle cx="73" cy="37" r="4.5" fill="#ffc94f"/>',
  ),
  campfire(
    '<path d="M14 74L82 90M82 74L14 90" fill="none" stroke="#b9774a" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/><path d="M48 4C64 24 74 36 74 52A26 26 0 0 1 22 52C22 40 30 32 35 22C39 30 44 28 48 4Z" fill="#ff7a4d"/><path d="M48 36C57 46 61 51 61 59A13 13 0 0 1 35 59C35 51 41 46 48 36Z" fill="#ffc94f"/>',
  ),
  certificate(
    '<rect x="6" y="14" width="84" height="56" rx="8" fill="#dde1fa"/><path d="M20 30H62M20 44H48" fill="none" stroke="#6b68d6" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/><path d="M56 62L52 92L66 84L80 92L76 62Z" fill="#ff7a4d"/><circle cx="66" cy="58" r="15" fill="#ffc94f"/><circle cx="66" cy="58" r="7" fill="#e8925a"/>',
  ),
  christmasTree(
    '<rect x="41" y="76" width="14" height="14" rx="3" fill="#b9774a"/><path d="M48 14L70 42H60L80 64H66L84 80H12L30 64H16L36 42H26Z" fill="#5dbb7a"/><path d="M48 14L70 42H60L80 64H66L84 80H48Z" fill="#3a9a5c"/><path d="M48 3L51 10.5L59 11L53 16L55 24L48 19.5L41 24L43 16L37 11L45 10.5Z" fill="#ffc94f"/><circle cx="42" cy="38" r="4.5" fill="#ff7a4d"/><circle cx="58" cy="54" r="4.5" fill="#ffc94f"/><circle cx="36" cy="59" r="4.5" fill="#6b68d6"/><circle cx="62" cy="71" r="4.5" fill="#ff7a4d"/>',
  ),
  circlesThree(
    '<circle cx="48" cy="28" r="20" fill="#ff7a4d"/><circle cx="25" cy="66" r="20" fill="#25c1c4"/><circle cx="71" cy="66" r="20" fill="#ffc94f"/>',
  ),
  clockClockwise(
    '<path d="M77.9 52.6A30 30 0 1 1 59.2 22.2" fill="none" stroke="#6b68d6" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/><path d="M71.3 27.1L54.4 34.2L64.1 10.1Z" fill="#6b68d6" stroke="#6b68d6" stroke-width="3" stroke-linejoin="round"/><path d="M48 34V51L59 57" fill="none" stroke="#ff7a4d" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  coach(
    '<rect x="6" y="18" width="84" height="58" rx="10" fill="#ff7a4d"/><path d="M6 58H90V66A10 10 0 0 1 80 76H16A10 10 0 0 1 6 66Z" fill="#d9552b"/><rect x="15" y="28" width="17" height="20" rx="4" fill="#dde1fa"/><rect x="38" y="28" width="17" height="20" rx="4" fill="#dde1fa"/><rect x="61" y="28" width="20" height="20" rx="4" fill="#dde1fa"/><circle cx="27" cy="76" r="11" fill="#4b4994"/><circle cx="69" cy="76" r="11" fill="#4b4994"/><circle cx="27" cy="76" r="4" fill="#dde1fa"/><circle cx="69" cy="76" r="4" fill="#dde1fa"/>',
  ),
  cookingPot(
    '<rect x="38" y="14" width="20" height="14" rx="6" fill="#d9552b"/><rect x="2" y="44" width="92" height="10" rx="5" fill="#d9552b"/><rect x="8" y="26" width="80" height="12" rx="6" fill="#d9552b"/><path d="M14 40H82V70A14 14 0 0 1 68 84H28A14 14 0 0 1 14 70Z" fill="#ff7a4d"/><path d="M26 52V68" fill="none" stroke="#fff6e2" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  copy(
    '<rect x="30" y="8" width="52" height="60" rx="9" fill="#b9b7f5"/><rect x="14" y="28" width="52" height="60" rx="9" fill="#6b68d6"/><path d="M26 48H54M26 64H46" fill="none" stroke="#fff6e2" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  deviceMobile(
    '<rect x="24" y="6" width="48" height="84" rx="11" fill="#6b68d6"/><rect x="31" y="16" width="34" height="56" rx="3" fill="#a8dcf2"/><circle cx="48" cy="81" r="4" fill="#fff6e2"/>',
  ),
  door(
    '<rect x="8" y="84" width="80" height="7" rx="3.5" fill="#7d8798"/><rect x="20" y="6" width="56" height="80" rx="5" fill="#b9774a"/><path d="M48 6H71A5 5 0 0 1 76 11V86H48Z" fill="#8a4a2f"/><rect x="28" y="16" width="40" height="28" rx="3" fill="#d9a070"/><circle cx="64" cy="56" r="4.5" fill="#ffc94f"/>',
  ),
  drop(
    '<path d="M48 6C66 30 78 44 78 60A30 30 0 0 1 18 60C18 44 30 30 48 6Z" fill="#2f8fc0"/><path d="M48 6C66 30 78 44 78 60A30 30 0 0 1 48 90Z" fill="#1f6e9c"/><path d="M32 60A16 16 0 0 0 44 75" fill="none" stroke="#a8dcf2" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  envelopeSimple(
    '<rect x="8" y="20" width="80" height="58" rx="10" fill="#2f8fc0"/><path d="M14 28L48 54L82 28" fill="none" stroke="#fff6e2" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  eye(
    '<path d="M5 48C17 28 31 19 48 19C65 19 79 28 91 48C79 68 65 77 48 77C31 77 17 68 5 48Z" fill="#fff6e2" stroke="#6b68d6" stroke-width="8" stroke-linejoin="round"/><circle cx="48" cy="48" r="17" fill="#2f8fc0"/><circle cx="48" cy="48" r="8" fill="#4b4994"/><circle cx="42" cy="42" r="4" fill="#fff6e2"/>',
  ),
  eyeSlash(
    '<path d="M5 48C17 28 31 19 48 19C65 19 79 28 91 48C79 68 65 77 48 77C31 77 17 68 5 48Z" fill="#dde1fa" stroke="#aab4c4" stroke-width="8" stroke-linejoin="round"/><circle cx="48" cy="48" r="17" fill="#aab4c4"/><circle cx="48" cy="48" r="8" fill="#7d8798"/><path d="M18 10L78 86" fill="none" stroke="#ff7a4d" stroke-width="11" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  fileArrowUp(
    '<path d="M20 14A6 6 0 0 1 26 8H56L78 30V82A6 6 0 0 1 72 88H26A6 6 0 0 1 20 82Z" fill="#dde1fa"/><path d="M56 8V24A6 6 0 0 0 62 30H78Z" fill="#b9b7f5"/><path d="M49 78L49 44M38.5 54.7L49 44L59.5 54.7" fill="none" stroke="#3a9a5c" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  filePdf(
    '<path d="M20 14A6 6 0 0 1 26 8H56L78 30V82A6 6 0 0 1 72 88H26A6 6 0 0 1 20 82Z" fill="#dde1fa"/><path d="M56 8V24A6 6 0 0 0 62 30H78Z" fill="#b9b7f5"/><rect x="10" y="46" width="76" height="30" rx="7" fill="#ff7a4d"/><path d="M24 69V53H29A5 5 0 0 1 29 63H24M42 53V69H45A8 8 0 0 0 45 53ZM62 69V53H72M62 61H70" fill="none" stroke="#fff6e2" stroke-width="4.5" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  folderOpen(
    '<path d="M8 24A7 7 0 0 1 15 17H36L45 27H75A7 7 0 0 1 82 34V46H8Z" fill="#e8925a"/><path d="M4 45A5 5 0 0 1 9 39H87A5 5 0 0 1 92 45L85 77A7 7 0 0 1 78 82H18A7 7 0 0 1 11 77Z" fill="#ffc94f"/>',
  ),
  forkKnife(
    '<path d="M18 10V30A12 12 0 0 0 42 30V10M30 10V86" fill="none" stroke="#7d8798" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/><path d="M62 8C76 12 82 30 80 54H70V82A5 5 0 0 1 60 82V10A2 2 0 0 1 62 8Z" fill="#aab4c4"/>',
  ),
  googleDriveLogo(
    '<path d="M34 12H62L90 60H62Z" fill="#ffc94f"/><path d="M34 12L48 36L20 84L6 60Z" fill="#3fae6a"/><path d="M34 60H90L76 84H20Z" fill="#3f7fe0"/>',
  ),
  hammer(
    '<g transform="rotate(-40 48 48)"><rect x="42" y="26" width="12" height="66" rx="6" fill="#b9774a"/><rect x="22" y="8" width="44" height="24" rx="6" fill="#7d8798"/><rect x="60" y="5" width="14" height="30" rx="4" fill="#aab4c4"/></g>',
  ),
  handCoins(
    '<circle cx="60" cy="26" r="18" fill="#ffc94f"/><circle cx="60" cy="26" r="10" fill="#e8925a"/><circle cx="30" cy="34" r="11" fill="#ffc94f"/><path d="M4 64H18L40 72H62A6 6 0 0 1 62 84H46L72 78L84 68A6.5 6.5 0 0 1 93 77L76 92H26L4 86Z" fill="#ecbb96"/><rect x="0" y="60" width="12" height="30" rx="3" fill="#2f8fc0"/>',
  ),
  house(
    '<path d="M48 8L92 48H4Z" fill="#ff7a4d"/><rect x="18" y="46" width="60" height="42" rx="4" fill="#e0b07a"/><path d="M58 46H78V84A4 4 0 0 1 74 88H58Z" fill="#cf9a62"/><rect x="40" y="60" width="16" height="28" rx="2" fill="#8a4a2f"/><circle cx="52" cy="75" r="2" fill="#ffc94f"/>',
  ),
  key(
    '<circle cx="30" cy="30" r="15" fill="none" stroke="#ffc94f" stroke-width="11"/><path d="M42 42L82 82M68 68L58 78M80 80L71 89" fill="none" stroke="#ffc94f" stroke-width="11" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  lightbulb(
    '<path d="M48 6A29 29 0 0 0 31 58V66H65V58A29 29 0 0 0 48 6Z" fill="#ffc94f"/><path d="M48 6A29 29 0 0 1 65 58V66H48Z" fill="#e8925a"/><path d="M40 42L48 52L56 42" fill="none" stroke="#fff6e2" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/><rect x="33" y="68" width="30" height="9" rx="4" fill="#7d8798"/><rect x="38" y="80" width="20" height="9" rx="4.5" fill="#7d8798"/>',
  ),
  link(
    '<g transform="rotate(-45 48 48)"><rect x="6" y="35" width="46" height="26" rx="13" fill="none" stroke="#6b68d6" stroke-width="10"/><rect x="44" y="35" width="46" height="26" rx="13" fill="none" stroke="#25c1c4" stroke-width="10"/></g>',
  ),
  linkBreak(
    '<g transform="rotate(-45 48 48)"><path d="M36 35H19A13 13 0 0 0 19 61H36" fill="none" stroke="#6b68d6" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/><path d="M60 35H77A13 13 0 0 1 77 61H60" fill="none" stroke="#25c1c4" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/><path d="M48 20V30M48 66V76" fill="none" stroke="#ff7a4d" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/></g>',
  ),
  listBullets(
    '<circle cx="16" cy="24" r="7" fill="#ff7a4d"/><circle cx="16" cy="48" r="7" fill="#ffc94f"/><circle cx="16" cy="72" r="7" fill="#25c1c4"/><path d="M36 24H84M36 48H84M36 72H84" fill="none" stroke="#6b68d6" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  lock(
    '<path d="M31 46V32A17 17 0 0 1 65 32V46" fill="none" stroke="#7d8798" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/><rect x="18" y="42" width="60" height="46" rx="10" fill="#ffc94f"/><path d="M68 42A10 10 0 0 1 78 52V78A10 10 0 0 1 68 88H60V42Z" fill="#e8925a"/><circle cx="48" cy="61" r="6.5" fill="#8a4a2f"/><rect x="45" y="62" width="6" height="14" rx="3" fill="#8a4a2f"/>',
  ),
  magnifyingGlass(
    '<path d="M58 58L84 84" fill="none" stroke="#b9774a" stroke-width="12" stroke-linecap="round" stroke-linejoin="round"/><circle cx="40" cy="40" r="26" fill="#a8dcf2" stroke="#6b68d6" stroke-width="10"/><path d="M28 38A13 13 0 0 1 40 27" fill="none" stroke="#fff6e2" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  mapPin(
    '<path d="M48 90C28 64 18 52 18 38A30 30 0 0 1 78 38C78 52 68 64 48 90Z" fill="#ff7a4d"/><path d="M48 8A30 30 0 0 1 78 38C78 52 68 64 48 90Z" fill="#d9552b"/><circle cx="48" cy="38" r="11" fill="#fff6e2"/>',
  ),
  minusCircle(
    '<circle cx="48" cy="48" r="40" fill="#ff7a4d"/><path d="M48 8A40 40 0 0 1 48 88Z" fill="#d9552b"/><path d="M28 48H68" fill="none" stroke="#fff6e2" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  money(
    '<rect x="4" y="22" width="88" height="52" rx="9" fill="#5dbb7a"/><path d="M48 22H83A9 9 0 0 1 92 31V65A9 9 0 0 1 83 74H48Z" fill="#3a9a5c"/><circle cx="48" cy="48" r="14" fill="#cdeed6"/><circle cx="20" cy="48" r="4.5" fill="#cdeed6"/><circle cx="76" cy="48" r="4.5" fill="#cdeed6"/>',
  ),
  package(
    '<path d="M48 6L88 26L48 46L8 26Z" fill="#e0b07a"/><path d="M8 26L48 46V92L8 72Z" fill="#b9774a"/><path d="M88 26L48 46V92L88 72Z" fill="#8a4a2f"/><path d="M28 16L68 36V52L58 57V41L18 21Z" fill="#fff6e2"/>',
  ),
  paintBrush(
    '<g transform="rotate(40 48 48)"><rect x="41" y="0" width="14" height="44" rx="7" fill="#b9774a"/><rect x="37" y="40" width="22" height="14" rx="2" fill="#aab4c4"/><path d="M37 54H59V68C59 80 53 88 48 94C43 88 37 80 37 68Z" fill="#e0709c"/><path d="M48 54H59V68C59 80 53 88 48 94Z" fill="#b84a78"/></g>',
  ),
  paperclip(
    '<g transform="rotate(40 48 48)"><path d="M38 32V62A10 10 0 0 0 58 62V24A16 16 0 0 0 26 24V64A22 22 0 0 0 70 64V32" fill="none" stroke="#7d8798" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/></g>',
  ),
  paperPlaneTilt(
    '<path d="M6 42L90 8L46 56Z" fill="#25c1c4"/><path d="M90 8L66 88L46 56Z" fill="#159a9f"/><path d="M46 56L42 80L56 70Z" fill="#0f7f84"/>',
  ),
  pawPrint(
    '<path d="M48 44C61 44 72 58 72 70C72 82 60 84 48 79C36 84 24 82 24 70C24 58 35 44 48 44Z" fill="#b9774a"/><ellipse cx="18" cy="42" rx="8.5" ry="10.5" fill="#8a4a2f"/><ellipse cx="36" cy="22" rx="9" ry="11.5" fill="#8a4a2f"/><ellipse cx="60" cy="22" rx="9" ry="11.5" fill="#8a4a2f"/><ellipse cx="78" cy="42" rx="8.5" ry="10.5" fill="#8a4a2f"/>',
  ),
  pencilSimple(
    '<g transform="rotate(45 48 48)"><rect x="39" y="2" width="18" height="14" rx="5" fill="#e0709c"/><rect x="39" y="12" width="18" height="8" rx="0" fill="#aab4c4"/><rect x="39" y="20" width="18" height="50" rx="0" fill="#ffc94f"/><path d="M39 70H57L48 92Z" fill="#f2cfa5"/><path d="M44.3 81.5H51.7L48 92Z" fill="#4b4994"/><rect x="48" y="20" width="9" height="50" rx="0" fill="#e8925a"/></g>',
  ),
  phone(
    '<path d="M27 27C30 48 48 66 69 69" fill="none" stroke="#3a9a5c" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/><rect x="11" y="8" width="26" height="32" rx="10" transform="rotate(-28 24 24)" fill="#5dbb7a"/><rect x="56" y="59" width="32" height="26" rx="10" transform="rotate(-28 72 72)" fill="#5dbb7a"/>',
  ),
  plant(
    '<path d="M48 56V32" fill="none" stroke="#3a9a5c" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/><path d="M48 36C32 36 22 26 22 10C38 10 48 20 48 36Z" fill="#5dbb7a"/><path d="M48 44C62 44 74 34 74 20C60 20 48 30 48 44Z" fill="#3a9a5c"/><path d="M26 62H70L64 86A4 4 0 0 1 60 89H36A4 4 0 0 1 32 86Z" fill="#ff7a4d"/><rect x="22" y="54" width="52" height="12" rx="5" fill="#d9552b"/>',
  ),
  plusCircle(
    '<circle cx="48" cy="48" r="40" fill="#5dbb7a"/><path d="M48 8A40 40 0 0 1 48 88Z" fill="#3a9a5c"/><path d="M48 28V68M28 48H68" fill="none" stroke="#fff6e2" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  qrCode(
    '<rect x="8" y="8" width="32" height="32" rx="7" fill="#6b68d6"/><rect x="17" y="17" width="14" height="14" rx="2" fill="#fff6e2"/><rect x="56" y="8" width="32" height="32" rx="7" fill="#6b68d6"/><rect x="65" y="17" width="14" height="14" rx="2" fill="#fff6e2"/><rect x="8" y="56" width="32" height="32" rx="7" fill="#6b68d6"/><rect x="17" y="65" width="14" height="14" rx="2" fill="#fff6e2"/><rect x="56" y="56" width="14" height="14" rx="3" fill="#25c1c4"/><rect x="74" y="56" width="14" height="14" rx="3" fill="#6b68d6"/><rect x="56" y="74" width="14" height="14" rx="3" fill="#6b68d6"/><rect x="74" y="74" width="14" height="14" rx="3" fill="#ff7a4d"/>',
  ),
  receipt(
    '<path d="M18 8H78V88L68 80L58 88L48 80L38 88L28 80L18 88Z" fill="#dde1fa"/><path d="M32 26H64M32 42H64" fill="none" stroke="#6b68d6" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/><path d="M32 58H50" fill="none" stroke="#ff7a4d" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  recycle(
    '<path d="M54.4 19.7A31 31 0 0 1 78.7 54.3" fill="none" stroke="#5dbb7a" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/><path d="M76.9 67.2L65.8 52.5L91.6 56.1Z" fill="#5dbb7a" stroke="#5dbb7a" stroke-width="3" stroke-linejoin="round"/><path d="M71 70.7A31 31 0 0 1 28.9 74.4" fill="none" stroke="#3a9a5c" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/><path d="M18.7 66.4L36.9 64.2L20.9 84.7Z" fill="#3a9a5c" stroke="#3a9a5c" stroke-width="3" stroke-linejoin="round"/><path d="M18.5 59.6A31 31 0 0 1 36.4 21.3" fill="none" stroke="#5dbb7a" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/><path d="M48.4 16.4L41.3 33.3L31.5 9.2Z" fill="#5dbb7a" stroke="#5dbb7a" stroke-width="3" stroke-linejoin="round"/>',
  ),
  shieldCheck(
    '<path d="M48 6C58 14 70 17 84 17V46C84 68 68 83 48 91C28 83 12 68 12 46V17C26 17 38 14 48 6Z" fill="#6b68d6"/><path d="M48 6C58 14 70 17 84 17V46C84 68 68 83 48 91Z" fill="#5552bb"/><path d="M30 49L43 62L67 35" fill="none" stroke="#ffc94f" stroke-width="11" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  shoppingCart(
    '<path d="M4 14H16L30 62H78" fill="none" stroke="#7d8798" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/><path d="M20 26H90L80 56H29Z" fill="#25c1c4"/><path d="M56 26H90L80 56H56Z" fill="#159a9f"/><circle cx="36" cy="80" r="8.5" fill="#7d8798"/><circle cx="72" cy="80" r="8.5" fill="#7d8798"/>',
  ),
  shovel(
    '<path d="M68 14L42 54" fill="none" stroke="#b9774a" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/><path d="M58 8L78 20" fill="none" stroke="#8a4a2f" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/><path transform="rotate(33 34 68)" d="M19 50H49V70C49 81 40 89 34 92C28 89 19 81 19 70Z" fill="#aab4c4"/><path transform="rotate(33 34 68)" d="M34 50H49V70C49 81 40 89 34 92Z" fill="#7d8798"/>',
  ),
  shower(
    '<path d="M18 88V30A18 18 0 0 1 54 30" fill="none" stroke="#7d8798" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/><path d="M34 34H74L82 48H26Z" fill="#aab4c4"/><circle cx="38" cy="60" r="4.5" fill="#2f8fc0"/><circle cx="54" cy="60" r="4.5" fill="#2f8fc0"/><circle cx="70" cy="60" r="4.5" fill="#2f8fc0"/><circle cx="46" cy="74" r="4.5" fill="#2f8fc0"/><circle cx="62" cy="74" r="4.5" fill="#2f8fc0"/><circle cx="54" cy="88" r="4.5" fill="#2f8fc0"/>',
  ),
  signOut(
    '<path d="M42 12H22A8 8 0 0 0 14 20V76A8 8 0 0 0 22 84H42" fill="none" stroke="#6b68d6" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/><path d="M40 48L86 48M73.2 35.3L86 48L73.2 60.7" fill="none" stroke="#ff7a4d" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  sprayBottle(
    '<path d="M28 14H60A6 6 0 0 1 66 20V30H38L28 22Z" fill="#ff7a4d"/><path d="M40 30L32 42" fill="none" stroke="#d9552b" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/><rect x="40" y="28" width="16" height="18" rx="0" fill="#159a9f"/><path d="M30 44H66V80A8 8 0 0 1 58 88H38A8 8 0 0 1 30 80Z" fill="#25c1c4"/><rect x="38" y="56" width="20" height="18" rx="3" fill="#fff6e2"/><circle cx="78" cy="12" r="3.5" fill="#2f8fc0"/><circle cx="88" cy="22" r="3.5" fill="#2f8fc0"/><circle cx="78" cy="28" r="3.5" fill="#2f8fc0"/>',
  ),
  star(
    '<path d="M48 11L58.3 36.8L86 38.6L64.6 56.4L71.5 83.4L48 68.5L24.5 83.4L31.4 56.4L10 38.6L37.7 36.8Z" fill="#ffc94f" stroke="#ffc94f" stroke-width="5" stroke-linejoin="round"/><path d="M48 20L41 40" fill="none" stroke="#fff6e2" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  tag(
    '<path d="M10 18A8 8 0 0 1 18 10H46L86 50A8 8 0 0 1 86 61L61 86A8 8 0 0 1 50 86L10 46Z" fill="#e0709c"/><path d="M66 30L86 50A8 8 0 0 1 86 61L61 86A8 8 0 0 1 50 86L44 80Z" fill="#b84a78"/><circle cx="29" cy="29" r="7.5" fill="#fff6e2"/>',
  ),
  tent(
    '<path d="M38 4L48 14L58 4" fill="none" stroke="#b9774a" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/><path d="M48 12L92 84H4Z" fill="#5dbb7a"/><path d="M48 12L92 84H62Z" fill="#3a9a5c"/><path d="M48 38L66 84H30Z" fill="#4b4994"/><rect x="2" y="82" width="92" height="7" rx="3.5" fill="#b9774a"/>',
  ),
  thermometer(
    '<rect x="38" y="6" width="20" height="62" rx="10" fill="#b9b7f5"/><circle cx="48" cy="72" r="18" fill="#ff7a4d"/><rect x="43.5" y="30" width="9" height="40" rx="4.5" fill="#ff7a4d"/><path d="M66 18H78M66 32H78M66 46H78" fill="none" stroke="#7d8798" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  toilet(
    '<rect x="22" y="8" width="52" height="30" rx="7" fill="#b9b7f5"/><rect x="40" y="70" width="20" height="18" rx="4" fill="#7d8798"/><path d="M16 44H80C80 62 66 76 48 76S16 62 16 44Z" fill="#aab4c4"/><rect x="10" y="36" width="76" height="12" rx="6" fill="#2f8fc0"/>',
  ),
  toiletPaper(
    '<path d="M34 14H68A26 26 0 0 1 68 66H34Z" fill="#b9b7f5"/><path d="M68 40H94V86L88 81L82 86L76 81L68 86Z" fill="#dde1fa"/><circle cx="34" cy="40" r="26" fill="#dde1fa"/><circle cx="34" cy="40" r="9" fill="#b9774a"/>',
  ),
  train(
    '<path d="M32 74L20 91M64 74L76 91" fill="none" stroke="#7d8798" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/><rect x="18" y="6" width="60" height="72" rx="14" fill="#6b68d6"/><path d="M18 54H78V64A14 14 0 0 1 64 78H32A14 14 0 0 1 18 64Z" fill="#4b4994"/><rect x="27" y="22" width="42" height="24" rx="5" fill="#dde1fa"/><rect x="38" y="11" width="20" height="6" rx="3" fill="#ffc94f"/><circle cx="33" cy="65" r="5" fill="#ffc94f"/><circle cx="63" cy="65" r="5" fill="#ffc94f"/>',
  ),
  trash(
    '<rect x="36" y="8" width="24" height="14" rx="6" fill="#d9552b"/><rect x="12" y="18" width="72" height="12" rx="6" fill="#d9552b"/><path d="M19 34H77L72 80A9 9 0 0 1 63 88H33A9 9 0 0 1 24 80Z" fill="#ff7a4d"/><path d="M38 46V74M48 46V74M58 46V74" fill="none" stroke="#fff6e2" stroke-width="5.5" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  tree(
    '<rect x="42" y="58" width="12" height="32" rx="3" fill="#b9774a"/><circle cx="48" cy="34" r="26" fill="#5dbb7a"/><circle cx="30" cy="48" r="15" fill="#5dbb7a"/><circle cx="66" cy="48" r="15" fill="#5dbb7a"/><path d="M48 8A26 26 0 0 1 72 44A15 15 0 0 1 66 63A15 15 0 0 1 54 60V58H48Z" fill="#3a9a5c"/><circle cx="40" cy="27" r="7" fill="#8ad69f"/>',
  ),
  user(
    '<g transform="translate(48 48) scale(1.4)"><path d="M-24 26V22C-24 9-13 4 0 4S24 9 24 22V26Q24 32 18 32H-18Q-24 32-24 26Z" fill="#2f8fc0"/><rect x="-5" y="-4" width="10" height="11" rx="0" fill="#cf9670"/><path d="M-10.5 5L0 17.5L10.5 5L6.5 4.3L0 12L-6.5 4.3Z" fill="#011831"/><circle cx="0" cy="15.5" r="3.2" fill="#ffc94f"/><g transform="translate(0 -36.1) scale(0.74)"><ellipse cx="-14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><ellipse cx="14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><path d="M-14.5 27C-14.5 15-8 10 0 10S14.5 15 14.5 27C14.5 35 12.5 41 8.5 46C5.5 49.8 2.8 51.5 0 51.5S-5.5 49.8-8.5 46C-12.5 41-14.5 35-14.5 27Z" fill="#ecbb96"/><path d="M-15.2 25C-17 16-13.5 8-4 6.8C4 5 13.5 6.5 15.2 13C16.3 17 16.3 21 15.4 25L13.6 24.5C13.5 22.5 13 20.5 12 19Q0 15.5-12 19C-13 20.5-13.5 22.5-13.6 24.5Z" fill="#7a4a30"/></g></g>',
  ),
  userCircle(
    '<circle cx="48" cy="48" r="42" fill="#b9b7f5"/><g transform="translate(48 54) scale(0.9)"><path d="M-24 26V22C-24 9-13 4 0 4S24 9 24 22V26Q24 32 18 32H-18Q-24 32-24 26Z" fill="#6b68d6"/><rect x="-5" y="-4" width="10" height="11" rx="0" fill="#cf9670"/><path d="M-10.5 5L0 17.5L10.5 5L6.5 4.3L0 12L-6.5 4.3Z" fill="#011831"/><circle cx="0" cy="15.5" r="3.2" fill="#ffc94f"/><g transform="translate(0 -36.1) scale(0.74)"><ellipse cx="-14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><ellipse cx="14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><path d="M-14.5 27C-14.5 15-8 10 0 10S14.5 15 14.5 27C14.5 35 12.5 41 8.5 46C5.5 49.8 2.8 51.5 0 51.5S-5.5 49.8-8.5 46C-12.5 41-14.5 35-14.5 27Z" fill="#ecbb96"/><path d="M-15.2 25C-17 16-13.5 8-4 6.8C4 5 13.5 6.5 15.2 13C16.3 17 16.3 21 15.4 25L13.6 24.5C13.5 22.5 13 20.5 12 19Q0 15.5-12 19C-13 20.5-13.5 22.5-13.6 24.5Z" fill="#7a4a30"/></g></g>',
  ),
  userList(
    '<g transform="translate(30 53) scale(1.1)"><path d="M-24 26V22C-24 9-13 4 0 4S24 9 24 22V26Q24 32 18 32H-18Q-24 32-24 26Z" fill="#25c1c4"/><rect x="-5" y="-4" width="10" height="11" rx="0" fill="#cf9670"/><path d="M-10.5 5L0 17.5L10.5 5L6.5 4.3L0 12L-6.5 4.3Z" fill="#011831"/><circle cx="0" cy="15.5" r="3.2" fill="#ffc94f"/><g transform="translate(0 -36.1) scale(0.74)"><ellipse cx="-14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><ellipse cx="14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><path d="M-14.5 27C-14.5 15-8 10 0 10S14.5 15 14.5 27C14.5 35 12.5 41 8.5 46C5.5 49.8 2.8 51.5 0 51.5S-5.5 49.8-8.5 46C-12.5 41-14.5 35-14.5 27Z" fill="#ecbb96"/><path d="M-15.2 25C-17 16-13.5 8-4 6.8C4 5 13.5 6.5 15.2 13C16.3 17 16.3 21 15.4 25L13.6 24.5C13.5 22.5 13 20.5 12 19Q0 15.5-12 19C-13 20.5-13.5 22.5-13.6 24.5Z" fill="#7a4a30"/></g></g><path d="M64 34H90M64 52H90M64 70H80" fill="none" stroke="#6b68d6" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  userPlus(
    '<g transform="translate(40 48) scale(1.3)"><path d="M-24 26V22C-24 9-13 4 0 4S24 9 24 22V26Q24 32 18 32H-18Q-24 32-24 26Z" fill="#25c1c4"/><rect x="-5" y="-4" width="10" height="11" rx="0" fill="#cf9670"/><path d="M-10.5 5L0 17.5L10.5 5L6.5 4.3L0 12L-6.5 4.3Z" fill="#011831"/><circle cx="0" cy="15.5" r="3.2" fill="#ffc94f"/><g transform="translate(0 -36.1) scale(0.74)"><ellipse cx="-14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><ellipse cx="14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><path d="M-14.5 27C-14.5 15-8 10 0 10S14.5 15 14.5 27C14.5 35 12.5 41 8.5 46C5.5 49.8 2.8 51.5 0 51.5S-5.5 49.8-8.5 46C-12.5 41-14.5 35-14.5 27Z" fill="#ecbb96"/><path d="M-15.2 25C-17 16-13.5 8-4 6.8C4 5 13.5 6.5 15.2 13C16.3 17 16.3 21 15.4 25L13.6 24.5C13.5 22.5 13 20.5 12 19Q0 15.5-12 19C-13 20.5-13.5 22.5-13.6 24.5Z" fill="#7a4a30"/></g></g><circle cx="74" cy="70" r="17" fill="#5dbb7a"/><path d="M74 60.5V79.5M64.5 70H83.5" fill="none" stroke="#fff6e2" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>',
  ),
  users(
    '<g transform="translate(64 48) scale(1.05)"><path d="M-24 26V22C-24 9-13 4 0 4S24 9 24 22V26Q24 32 18 32H-18Q-24 32-24 26Z" fill="#2f8fc0"/><rect x="-5" y="-4" width="10" height="11" rx="0" fill="#cf9670"/><path d="M-10.5 5L0 17.5L10.5 5L6.5 4.3L0 12L-6.5 4.3Z" fill="#011831"/><circle cx="0" cy="15.5" r="3.2" fill="#ffc94f"/><g transform="translate(0 -36.1) scale(0.74)"><ellipse cx="-14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><ellipse cx="14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><path d="M-14.5 27C-14.5 15-8 10 0 10S14.5 15 14.5 27C14.5 35 12.5 41 8.5 46C5.5 49.8 2.8 51.5 0 51.5S-5.5 49.8-8.5 46C-12.5 41-14.5 35-14.5 27Z" fill="#ecbb96"/><path d="M-15.2 25C-17 16-13.5 8-4 6.8C4 5 13.5 6.5 15.2 13C16.3 17 16.3 21 15.4 25L13.6 24.5C13.5 22.5 13 20.5 12 19Q0 15.5-12 19C-13 20.5-13.5 22.5-13.6 24.5Z" fill="#3f2b26"/></g></g><g transform="translate(36 54) scale(1.15)"><path d="M-24 26V22C-24 9-13 4 0 4S24 9 24 22V26Q24 32 18 32H-18Q-24 32-24 26Z" fill="#25c1c4"/><rect x="-5" y="-4" width="10" height="11" rx="0" fill="#cf9670"/><path d="M-10.5 5L0 17.5L10.5 5L6.5 4.3L0 12L-6.5 4.3Z" fill="#011831"/><circle cx="0" cy="15.5" r="3.2" fill="#ffc94f"/><g transform="translate(0 -36.1) scale(0.74)"><ellipse cx="-14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><ellipse cx="14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><path d="M-14.5 27C-14.5 15-8 10 0 10S14.5 15 14.5 27C14.5 35 12.5 41 8.5 46C5.5 49.8 2.8 51.5 0 51.5S-5.5 49.8-8.5 46C-12.5 41-14.5 35-14.5 27Z" fill="#ecbb96"/><path d="M-15.2 25C-17 16-13.5 8-4 6.8C4 5 13.5 6.5 15.2 13C16.3 17 16.3 21 15.4 25L13.6 24.5C13.5 22.5 13 20.5 12 19Q0 15.5-12 19C-13 20.5-13.5 22.5-13.6 24.5Z" fill="#7a4a30"/></g></g>',
  ),
  usersFour(
    '<g transform="translate(30 40) scale(0.95)"><path d="M-24 26V22C-24 9-13 4 0 4S24 9 24 22V26Q24 32 18 32H-18Q-24 32-24 26Z" fill="#2f8fc0"/><rect x="-5" y="-4" width="10" height="11" rx="0" fill="#cf9670"/><path d="M-10.5 5L0 17.5L10.5 5L6.5 4.3L0 12L-6.5 4.3Z" fill="#011831"/><circle cx="0" cy="15.5" r="3.2" fill="#ffc94f"/><g transform="translate(0 -36.1) scale(0.74)"><ellipse cx="-14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><ellipse cx="14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><path d="M-14.5 27C-14.5 15-8 10 0 10S14.5 15 14.5 27C14.5 35 12.5 41 8.5 46C5.5 49.8 2.8 51.5 0 51.5S-5.5 49.8-8.5 46C-12.5 41-14.5 35-14.5 27Z" fill="#ecbb96"/><path d="M-15.2 25C-17 16-13.5 8-4 6.8C4 5 13.5 6.5 15.2 13C16.3 17 16.3 21 15.4 25L13.6 24.5C13.5 22.5 13 20.5 12 19Q0 15.5-12 19C-13 20.5-13.5 22.5-13.6 24.5Z" fill="#3f2b26"/></g></g><g transform="translate(66 40) scale(0.95)"><path d="M-24 26V22C-24 9-13 4 0 4S24 9 24 22V26Q24 32 18 32H-18Q-24 32-24 26Z" fill="#6b68d6"/><rect x="-5" y="-4" width="10" height="11" rx="0" fill="#cf9670"/><path d="M-10.5 5L0 17.5L10.5 5L6.5 4.3L0 12L-6.5 4.3Z" fill="#011831"/><circle cx="0" cy="15.5" r="3.2" fill="#ffc94f"/><g transform="translate(0 -36.1) scale(0.74)"><ellipse cx="-14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><ellipse cx="14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><path d="M-14.5 27C-14.5 15-8 10 0 10S14.5 15 14.5 27C14.5 35 12.5 41 8.5 46C5.5 49.8 2.8 51.5 0 51.5S-5.5 49.8-8.5 46C-12.5 41-14.5 35-14.5 27Z" fill="#ecbb96"/><path d="M-15.2 25C-17 16-13.5 8-4 6.8C4 5 13.5 6.5 15.2 13C16.3 17 16.3 21 15.4 25L13.6 24.5C13.5 22.5 13 20.5 12 19Q0 15.5-12 19C-13 20.5-13.5 22.5-13.6 24.5Z" fill="#c5683a"/></g></g><g transform="translate(32 70) scale(0.68)"><path d="M-24 26V22C-24 9-13 4 0 4S24 9 24 22V26Q24 32 18 32H-18Q-24 32-24 26Z" fill="#25c1c4"/><rect x="-5" y="-4" width="10" height="11" rx="0" fill="#cf9670"/><path d="M-10.5 5L0 17.5L10.5 5L6.5 4.3L0 12L-6.5 4.3Z" fill="#011831"/><circle cx="0" cy="15.5" r="3.2" fill="#ffc94f"/><g transform="translate(0 -36.1) scale(0.74)"><ellipse cx="-14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><ellipse cx="14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><path d="M-14.5 27C-14.5 15-8 10 0 10S14.5 15 14.5 27C14.5 35 12.5 41 8.5 46C5.5 49.8 2.8 51.5 0 51.5S-5.5 49.8-8.5 46C-12.5 41-14.5 35-14.5 27Z" fill="#ecbb96"/><path d="M-15.2 25C-17 16-13.5 8-4 6.8C4 5 13.5 6.5 15.2 13C16.3 17 16.3 21 15.4 25L13.6 24.5C13.5 22.5 13 20.5 12 19Q0 15.5-12 19C-13 20.5-13.5 22.5-13.6 24.5Z" fill="#d9a441"/></g></g><g transform="translate(64 70) scale(0.68)"><path d="M-24 26V22C-24 9-13 4 0 4S24 9 24 22V26Q24 32 18 32H-18Q-24 32-24 26Z" fill="#ff7a4d"/><rect x="-5" y="-4" width="10" height="11" rx="0" fill="#cf9670"/><path d="M-10.5 5L0 17.5L10.5 5L6.5 4.3L0 12L-6.5 4.3Z" fill="#011831"/><circle cx="0" cy="15.5" r="3.2" fill="#ffc94f"/><g transform="translate(0 -36.1) scale(0.74)"><ellipse cx="-14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><ellipse cx="14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><path d="M-14.5 27C-14.5 15-8 10 0 10S14.5 15 14.5 27C14.5 35 12.5 41 8.5 46C5.5 49.8 2.8 51.5 0 51.5S-5.5 49.8-8.5 46C-12.5 41-14.5 35-14.5 27Z" fill="#ecbb96"/><path d="M-15.2 25C-17 16-13.5 8-4 6.8C4 5 13.5 6.5 15.2 13C16.3 17 16.3 21 15.4 25L13.6 24.5C13.5 22.5 13 20.5 12 19Q0 15.5-12 19C-13 20.5-13.5 22.5-13.6 24.5Z" fill="#7a4a30"/></g></g>',
  ),
  usersThree(
    '<g transform="translate(21 50) scale(0.9)"><path d="M-24 26V22C-24 9-13 4 0 4S24 9 24 22V26Q24 32 18 32H-18Q-24 32-24 26Z" fill="#2f8fc0"/><rect x="-5" y="-4" width="10" height="11" rx="0" fill="#cf9670"/><path d="M-10.5 5L0 17.5L10.5 5L6.5 4.3L0 12L-6.5 4.3Z" fill="#011831"/><circle cx="0" cy="15.5" r="3.2" fill="#ffc94f"/><g transform="translate(0 -36.1) scale(0.74)"><ellipse cx="-14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><ellipse cx="14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><path d="M-14.5 27C-14.5 15-8 10 0 10S14.5 15 14.5 27C14.5 35 12.5 41 8.5 46C5.5 49.8 2.8 51.5 0 51.5S-5.5 49.8-8.5 46C-12.5 41-14.5 35-14.5 27Z" fill="#ecbb96"/><path d="M-15.2 25C-17 16-13.5 8-4 6.8C4 5 13.5 6.5 15.2 13C16.3 17 16.3 21 15.4 25L13.6 24.5C13.5 22.5 13 20.5 12 19Q0 15.5-12 19C-13 20.5-13.5 22.5-13.6 24.5Z" fill="#c5683a"/></g></g><g transform="translate(75 50) scale(0.9)"><path d="M-24 26V22C-24 9-13 4 0 4S24 9 24 22V26Q24 32 18 32H-18Q-24 32-24 26Z" fill="#6b68d6"/><rect x="-5" y="-4" width="10" height="11" rx="0" fill="#cf9670"/><path d="M-10.5 5L0 17.5L10.5 5L6.5 4.3L0 12L-6.5 4.3Z" fill="#011831"/><circle cx="0" cy="15.5" r="3.2" fill="#ffc94f"/><g transform="translate(0 -36.1) scale(0.74)"><ellipse cx="-14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><ellipse cx="14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><path d="M-14.5 27C-14.5 15-8 10 0 10S14.5 15 14.5 27C14.5 35 12.5 41 8.5 46C5.5 49.8 2.8 51.5 0 51.5S-5.5 49.8-8.5 46C-12.5 41-14.5 35-14.5 27Z" fill="#ecbb96"/><path d="M-15.2 25C-17 16-13.5 8-4 6.8C4 5 13.5 6.5 15.2 13C16.3 17 16.3 21 15.4 25L13.6 24.5C13.5 22.5 13 20.5 12 19Q0 15.5-12 19C-13 20.5-13.5 22.5-13.6 24.5Z" fill="#3f2b26"/></g></g><g transform="translate(48 56) scale(1.08)"><path d="M-24 26V22C-24 9-13 4 0 4S24 9 24 22V26Q24 32 18 32H-18Q-24 32-24 26Z" fill="#25c1c4"/><rect x="-5" y="-4" width="10" height="11" rx="0" fill="#cf9670"/><path d="M-10.5 5L0 17.5L10.5 5L6.5 4.3L0 12L-6.5 4.3Z" fill="#011831"/><circle cx="0" cy="15.5" r="3.2" fill="#ffc94f"/><g transform="translate(0 -36.1) scale(0.74)"><ellipse cx="-14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><ellipse cx="14.8" cy="33" rx="2.6" ry="4" fill="#cf9670"/><path d="M-14.5 27C-14.5 15-8 10 0 10S14.5 15 14.5 27C14.5 35 12.5 41 8.5 46C5.5 49.8 2.8 51.5 0 51.5S-5.5 49.8-8.5 46C-12.5 41-14.5 35-14.5 27Z" fill="#ecbb96"/><path d="M-15.2 25C-17 16-13.5 8-4 6.8C4 5 13.5 6.5 15.2 13C16.3 17 16.3 21 15.4 25L13.6 24.5C13.5 22.5 13 20.5 12 19Q0 15.5-12 19C-13 20.5-13.5 22.5-13.6 24.5Z" fill="#7a4a30"/></g></g>',
  ),
  wallet(
    '<rect x="8" y="24" width="74" height="58" rx="11" fill="#b9774a"/><path d="M8 40V30A10 10 0 0 1 18 20H68A8 8 0 0 1 76 28V40Z" fill="#8a4a2f"/><rect x="58" y="44" width="32" height="20" rx="10" fill="#ffc94f"/><circle cx="70" cy="54" r="4" fill="#8a4a2f"/>',
  ),
  washingMachine(
    '<rect x="12" y="6" width="72" height="84" rx="11" fill="#aab4c4"/><path d="M12 28V17A11 11 0 0 1 23 6H73A11 11 0 0 1 84 17V28Z" fill="#7d8798"/><circle cx="26" cy="17" r="4.5" fill="#ff7a4d"/><rect x="50" y="13" width="24" height="8" rx="4" fill="#d3d9e6"/><circle cx="48" cy="57" r="22" fill="#6b68d6"/><circle cx="48" cy="57" r="14" fill="#a8dcf2"/>',
  ),
  woodBadge(
    '<path d="M26 4C31 15 38 23 45 30" fill="none" stroke="#2b201c" stroke-width="4.5" stroke-linecap="round" stroke-linejoin="round"/><path d="M58 4C56 13 54 21 51 29" fill="none" stroke="#2b201c" stroke-width="4.5" stroke-linecap="round" stroke-linejoin="round"/><path d="M45 36C40 43 35 50 31 57" fill="none" stroke="#2b201c" stroke-width="4.5" stroke-linecap="round" stroke-linejoin="round"/><path d="M51 36C56 39 62 42 68 45" fill="none" stroke="#2b201c" stroke-width="4.5" stroke-linecap="round" stroke-linejoin="round"/><path d="M43 28Q48.5 24 53.5 28.5Q56.5 34 52 38Q46.5 40.5 43 35.5Q41 31.5 43 28Z" fill="#2b201c"/><g transform="translate(29 66) rotate(-27) scale(1.55)"><path d="M-16 -7.5C-8 -4.6 8 -4.6 16 -7.5Q12 0 16 7.5C8 4.6 -8 4.6 -16 7.5Q-12 0 -16 -7.5Z" fill="#dba565"/><path d="M-14.1 0C-8 1.6 8 1.6 14.1 0Q14.3 4 16 7.5C8 4.6 -8 4.6 -16 7.5Q-14.3 4 -14.1 0Z" fill="#b9774a" opacity=".55"/><path d="M-9 -3.6C-4 -2.9 3 -2.9 8 -3.5" fill="none" stroke="#efc48a" stroke-width="1.3" stroke-linecap="round"/><path d="M16 -7.5Q12 0 16 7.5L11.4 6.1Q8.6 0 11.4 -6.1Z" fill="#4a2a1c"/><path d="M-16 -7.5Q-12 0 -16 7.5L-11.4 6.1Q-8.6 0 -11.4 -6.1Z" fill="#4a2a1c"/><circle cx="0" cy="6.6" r="3.3" fill="#2b201c"/><path d="M-1.8 5.4Q0 4.2 1.8 5.6" fill="none" stroke="#5a463c" stroke-width="1" stroke-linecap="round"/></g><g transform="translate(70 53) rotate(30) scale(1.55)"><path d="M-16 -7.5C-8 -4.6 8 -4.6 16 -7.5Q12 0 16 7.5C8 4.6 -8 4.6 -16 7.5Q-12 0 -16 -7.5Z" fill="#dba565"/><path d="M-14.1 0C-8 1.6 8 1.6 14.1 0Q14.3 4 16 7.5C8 4.6 -8 4.6 -16 7.5Q-14.3 4 -14.1 0Z" fill="#b9774a" opacity=".55"/><path d="M-9 -3.6C-4 -2.9 3 -2.9 8 -3.5" fill="none" stroke="#efc48a" stroke-width="1.3" stroke-linecap="round"/><path d="M16 -7.5Q12 0 16 7.5L11.4 6.1Q8.6 0 11.4 -6.1Z" fill="#4a2a1c"/><path d="M-16 -7.5Q-12 0 -16 7.5L-11.4 6.1Q-8.6 0 -11.4 -6.1Z" fill="#4a2a1c"/><circle cx="0" cy="6.6" r="3.3" fill="#2b201c"/><path d="M-1.8 5.4Q0 4.2 1.8 5.6" fill="none" stroke="#5a463c" stroke-width="1" stroke-linecap="round"/></g>',
  ),
  wrench(
    '<g transform="rotate(40 48 48)"><path d="M39 4V22H57V4A18 18 0 0 1 57 38V82A9 9 0 0 1 39 82V38A18 18 0 0 1 39 4Z" fill="#aab4c4"/><path d="M48 22H57V4A18 18 0 0 1 57 38V82A9 9 0 0 1 48 91Z" fill="#7d8798"/><circle cx="48" cy="80" r="3.5" fill="#fff6e2"/></g>',
  );

  const AppIcons(this.drawing);

  final String drawing;
}

/// Phosphor's regular icons, for the signs that are no object: an [Icon] draws them.
abstract final class LineIcons {
  static const arrowsClockwise = IconData(0xe094, fontFamily: 'Phosphor');
  static const calendarBlank = IconData(0xe10a, fontFamily: 'Phosphor');
  static const caretDown = IconData(0xe136, fontFamily: 'Phosphor');
  static const caretLeft = IconData(0xe138, fontFamily: 'Phosphor');
  static const caretRight = IconData(0xe13a, fontFamily: 'Phosphor');
  static const caretUp = IconData(0xe13c, fontFamily: 'Phosphor');
  static const check = IconData(0xe182, fontFamily: 'Phosphor');
  static const dotsSixVertical = IconData(0xeae2, fontFamily: 'Phosphor');
  static const dotsThreeVertical = IconData(0xe208, fontFamily: 'Phosphor');
  static const listBullets = IconData(0xe2f2, fontFamily: 'Phosphor');
  static const listNumbers = IconData(0xe2f6, fontFamily: 'Phosphor');
  static const minus = IconData(0xe32a, fontFamily: 'Phosphor');
  static const plus = IconData(0xe3d4, fontFamily: 'Phosphor');
  static const textB = IconData(0xe5be, fontFamily: 'Phosphor');
  static const textH = IconData(0xe6ba, fontFamily: 'Phosphor');
  static const textItalic = IconData(0xe5c0, fontFamily: 'Phosphor');
  static const textUnderline = IconData(0xe5c4, fontFamily: 'Phosphor');
  static const wifiSlash = IconData(0xe4f2, fontFamily: 'Phosphor');
  static const x = IconData(0xe4f6, fontFamily: 'Phosphor');
}

/// One of the [AppIcons], of the size an icon has there, and as faint where a button is disabled.
class AppIcon extends StatelessWidget {
  const AppIcon(this.icon, {super.key, this.size, this.semanticLabel});

  final AppIcons icon;
  final double? size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final side = size ?? theme.size;
    return Opacity(
      opacity: theme.color!.a,
      // A field stretches what stands before its text: the icon keeps its size.
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: SvgPicture.string(
          '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 96">${icon.drawing}</svg>',
          width: side,
          height: side,
          semanticsLabel: semanticLabel,
          excludeFromSemantics: semanticLabel == null,
        ),
      ),
    );
  }
}
