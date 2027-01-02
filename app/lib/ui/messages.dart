import 'package:material_ui/material_ui.dart';

import '../data/api.dart';

/// What the person reads for an error of the server or of the connection.
String errorText(Object error) {
  if (error is! ApiException) return 'Une erreur inattendue est survenue.';
  return switch (error.code) {
    'network' => 'Le serveur ne répond pas. Vérifie la connexion.',
    'page_not_kept' =>
      'Hors ligne : cette page n’a pas encore été ouverte sur cet appareil.',
    'bad_credentials' => 'Adresse e-mail ou mot de passe incorrect.',
    'rate_limited' => 'Trop d’essais. Réessaie dans quelques minutes.',
    'invalid_invite' =>
      'Ce code d’invitation n’est pas valable : déjà utilisé, expiré ou mal recopié.',
    'invite_required' => 'Il faut un code d’invitation pour créer un compte.',
    'invalid_setup_code' => 'Code d’installation incorrect.',
    'email_taken' => 'Un compte existe déjà avec cette adresse.',
    'google_link_required' =>
      'Un compte existe déjà avec l’adresse de ce compte Google. Connecte-toi avec ton mot de passe, puis lie Google depuis « Mon compte ».',
    'google_taken' => 'Ce compte Google est déjà lié à un autre compte.',
    'invalid_google_token' => 'La connexion avec Google a échoué. Réessaie.',
    'google_unavailable' => 'Google ne répond pas. Réessaie plus tard.',
    'password_too_short' =>
      'Le mot de passe doit compter au moins 8 caractères.',
    'common_password' =>
      'Ce mot de passe est trop courant. Choisis-en un autre.',
    'bad_password' => 'Le mot de passe actuel est incorrect.',
    'invalid_reset' =>
      'Ce lien n’est plus valable : déjà utilisé ou expiré. Demandes-en un nouveau.',
    'last_login_method' =>
      'Définis d’abord un mot de passe : sans Google, tu ne pourrais plus te connecter.',
    'scout_year_taken' => 'Cette année scoute existe déjà.',
    'scout_year_current' =>
      'C’est l’année en cours : choisis-en d’abord une autre.',
    'scout_year_in_use' =>
      'Cette année scoute a des activités ou des membres : elle ne peut pas être supprimée.',
    'scout_year_without_members' =>
      'Importe d’abord de Desk les membres de cette année, dans le module Membres : les accès de chacun viennent des membres de l’année en cours.',
    'activity_name_taken' =>
      'Cette année, une activité de ce nom existe déjà dans la section.',
    'patrol_name_taken' => 'La section en a déjà une de ce nom.',
    'section_name_taken' => 'Une section porte déjà ce nom.',
    'category_name_taken' => 'Une catégorie de cette liste porte déjà ce nom.',
    'category_in_use' =>
      'Des dépenses ou des recettes sont dans cette catégorie : elle ne peut pas être supprimée.',
    'activity_in_use' =>
      'Cette activité a des dépenses ou des recettes : elle ne peut pas être supprimée.',
    'activity_closed' =>
      'Cette activité est clôturée : ses dépenses et recettes ne changent plus, sauf leur date de remboursement ou de paiement.',
    'activity_section_in_use' =>
      'Une section que tu retires a des dépenses ou des recettes pour cette activité.',
    'section_has_entries' =>
      'Cette section a des opérations : elle ne peut pas être supprimée.',
    'user_already_linked' => 'Ce compte est déjà relié à un autre membre.',
    'too_large' => 'Ce fichier est trop volumineux.',
    'desk_empty' => 'Ce fichier est vide.',
    'desk_columns_missing' =>
      'Ce fichier n’est pas l’« Export des membres avec contacts » de Desk : il y manque ${(error.data['columns'] as List).join(', ')}.',
    'desk_unknown_branch' =>
      'Branche inconnue dans le fichier : ${(error.data['values'] as List).map((v) => '« $v »').join(', ')}.',
    'desk_invalid_rows' =>
      'Lignes sans numéro Desk (colonne ID Membre) ou sans nom : ${(error.data['lines'] as List).join(', ')}.',
    'not_a_leader' => 'Seul un animateur de la section peut en être comptable.',
    'invite_not_a_leader' => 'Seul un animateur peut être invité à son nom.',
    'invite_no_address' =>
      'Desk ne donne aucune adresse e-mail pour ce membre : transmets-lui le code toi-même.',
    'invite_template_fields' =>
      'Champs inconnus, ou lien ou code dans l’objet : ${(error.data['fields'] as List).map((f) => '{$f}').join(', ')}.',
    'invite_template_link' =>
      'Le message doit garder {lien}, qui ouvre la création du compte.',
    'person_has_account' => 'Ce membre a déjà un compte.',
    'person_no_address' =>
      'Desk ne donne aucune adresse e-mail pour ce membre : son compte ne peut pas être créé d’avance.',
    'iban_taken' => 'Ce compte bancaire est déjà enregistré.',
    'bank_account_in_use' =>
      'Des opérations passent par ce compte : il ne peut pas être supprimé.',
    'statement_other_account' =>
      'Ce fichier est l’extrait d’un autre compte : ouvre ce compte-là pour l’importer.',
    'operation_matched' =>
      'Une de ces opérations est déjà rapprochée d’un autre mouvement du compte.',
    'counterparty_taken' => 'Ce membre est déjà dans cette liste.',
    'drive_not_granted' =>
      'Google n’a pas donné l’accès à Google Drive : coche-le dans sa fenêtre.',
    'drive_grant_missing' =>
      'Google n’a pas redonné d’accès durable à ce compte. Retires-y l’accès de 99e Admin (myaccount.google.com/connections), puis relie-le à nouveau.',
    'drive_unavailable' => 'Google Drive ne répond pas : réessaie plus tard.',
    'drive_api_disabled' =>
      'L’API Google Drive n’est pas activée dans le projet Google Cloud de ce serveur : active-la (API et services › Bibliothèque › Google Drive API), puis réessaie.',
    'drive_not_linked' =>
      'Aucun Google Drive n’est relié : un administrateur en relie un dans le mode admin, sous « Connexions ».',
    'drive_access_lost' =>
      'L’accès au Google Drive a été retiré : un administrateur doit le relier à nouveau.',
    'drive_folder_gone' =>
      'Le dossier de 99e Admin n’est plus dans le Google Drive : un administrateur doit le relier à nouveau.',
    'drive_folder_unreachable' =>
      'Ce dossier n’est pas accessible : choisis-le avec le compte Google du Drive relié.',
    'drive_folder_inside' =>
      'Ce dossier est un de ceux que 99e Admin range dans le sien : choisis un autre dossier.',
    'drive_in_use' =>
      'Des tickets, des attestations, des images d’articles ou des rapports de CU sont dans le Drive relié : relie ce même compte Google.',
    'receipt_file_gone' =>
      'La photo de ce ticket n’est plus dans le Google Drive.',
    'attestation_file_gone' =>
      'Le PDF de cette attestation n’est plus dans le Google Drive : importe-la à nouveau.',
    'cu_file_gone' =>
      'Ce document n’est plus dans le Google Drive : importe-le à nouveau.',
    'cu_exists' => 'Un CU est déjà prévu ce jour-là.',
    'camp_period' =>
      'Le camp doit finir après son début, et durer deux mois au plus.',
    'camp_days_planned' =>
      'Des activités sont prévues un jour que le camp n’aurait plus : déplace-les ou supprime-les d’abord.',
    'camp_days_scheduled' =>
      'Les dates de ce camp sont celles du Calendrier : le staff d’unité les y change.',
    'day_type_name_taken' => 'Le camp a déjà une journée type de ce nom.',
    'training_step_noted' => 'Cette étape est déjà notée dans ce parcours.',
    'section_has_receipts' =>
      'Cette section a des tickets : elle ne peut pas être supprimée.',
    'section_has_sales' =>
      'Cette section a des ventes : elle ne peut pas être supprimée.',
    'article_off_sale' => 'Un article de cette vente n’est plus en vente.',
    'list_name_taken' => 'La section a déjà une liste de ce nom.',
    'list_has_articles' =>
      'Des articles ne sont que dans cette liste : mets-les dans une autre ou supprime-les d’abord.',
    'article_name_taken' =>
      'Une des listes choisies a déjà un article de ce nom.',
    'sale_paid' => 'Cette vente est déjà payée.',
    'sale_on_credit' =>
      'Cette vente est déjà à crédit : un comptable de la section la valide, puis note son paiement dans la Compta.',
    'sale_validated' =>
      'Cette vente est déjà dans la comptabilité de la section : supprimes-y la recette d’abord.',
    'nothing_due' =>
      'Tout est réglé avec ce tiers : aucun récapitulatif à envoyer.',
    'dues_nothing_due' =>
      'Ce membre n’a aucune cotisation due pour cette année.',
    'dues_not_generated' =>
      'La cotisation de ce membre n’est pas encore générée.',
    'dues_paid' =>
      'Cette cotisation est déjà payée : note-la d’abord « Non payée » pour en changer le montant.',
    'dues_split' =>
      'Cette cotisation est répartie entre plusieurs catégories : change son montant dans la Compta.',
    'dues_no_account' =>
      'Le staff d’unité n’a pas de compte bancaire par défaut dont le titulaire est connu : ajoute-le dans la Compta, pour les QR codes de paiement.',
    'dues_no_address' => 'Desk ne donne aucune adresse e-mail pour ce membre.',
    'attestation_no_member' =>
      'Aucun membre de l’unité ne porte le nom de cette attestation : choisis-le, ou encode les adresses e-mail à la main.',
    'attestation_no_address' =>
      'Desk ne donne aucune adresse e-mail pour ce membre ni pour ses parents : encode-les à la main.',
    'dues_template_fields' =>
      'Champs inconnus, ou QR code dans l’objet : ${(error.data['fields'] as List).map((f) => '{$f}').join(', ')}.',
    'dues_template_qr' =>
      'Le message doit garder {QR cotisation}, le QR code de paiement.',
    'room_name_taken' => 'Un local porte déjà ce nom.',
    'room_taken' =>
      'Ce local est déjà réservé par ${error.data['section']}, ${periodText(DateTime.parse(error.data['startsAt'] as String), DateTime.parse(error.data['endsAt'] as String))}.',
    'room_has_bookings' =>
      'Ce local a des réservations à venir : annule-les d’abord.',
    'section_has_bookings' =>
      'Cette section a des réservations de locaux à venir : annule-les d’abord.',
    'booking_decided' => 'Cette réservation a déjà reçu une réponse.',
    'section_has_tasks' =>
      'Cette section a des tours à venir dans les Tâches : le staff d’unité les donne d’abord à une autre section, ou les retire.',
    'fixed_task_name_taken' => 'Une tâche fixe porte déjà ce nom.',
    'task_without_day' =>
      'Cette période ne compte aucun jour où faire la tâche : change-la, ou le jour de la semaine, ou remets un jour retiré.',
    'turn_done' =>
      'Ce tour vient d’être coché « Fait » : décoche-le d’abord pour changer ses dates.',
    'offer_gone' =>
      'Cette proposition n’est plus valable : le tour a déjà été repris ou fait, ou sa section a retiré la proposition.',
    'calendar_not_granted' =>
      'Google n’a pas donné tous les accès à Google Agenda : coche-les dans sa fenêtre.',
    'calendar_grant_missing' =>
      'Google n’a pas redonné d’accès durable à ce compte. Retires-y l’accès de 99e Admin (myaccount.google.com/connections), puis relie-le à nouveau, ainsi que le Drive des tickets s’il est de ce compte.',
    'calendar_unavailable' =>
      'Google Agenda ne répond pas : réessaie plus tard.',
    'calendar_api_disabled' =>
      'L’API Google Calendar n’est pas activée dans le projet Google Cloud de ce serveur : active-la (API et services › Bibliothèque › Google Calendar API), puis réessaie.',
    'calendar_not_linked' => 'Aucun Google Agenda n’est relié.',
    'calendar_access_lost' =>
      'L’accès au Google Agenda a été retiré : un administrateur doit le relier à nouveau.',
    'calendar_gone' =>
      'Le calendrier des locaux n’est plus dans le Google Agenda : un administrateur doit le relier à nouveau.',
    'meetings_gone' =>
      'Le calendrier des réunions n’est plus dans le Google Agenda relié : un administrateur doit en choisir un autre.',
    'explo_evaluated' =>
      'La section a écrit son retour sur l’explo de ${error.data['name']}, qui n’a que cette activité : elle y reste tant que le retour est là.',
    'explo_to_come' => 'Cette explo n’a pas encore commencé.',
    'mail_off' => 'Ce serveur n’envoie pas d’e-mails.',
    'mail_tests_only' =>
      'Ce serveur n’écrit qu’à ses adresses de test : ${(error.data['emails'] as List).join(', ')} n’en est pas.',
    'mail_unavailable' =>
      'L’e-mail n’est pas parti : le serveur d’envoi l’a refusé ou ne répond pas.',
    'waiting_refused' =>
      'Elle dépend d’une saisie que le serveur a refusée, ou que tu as abandonnée.',
    'sale_reference_taken' => 'Une vente porte déjà cette référence.',
    'forbidden' => 'Tu n’as pas le droit de faire cela.',
    'cannot_change_self' => 'Un autre administrateur doit le faire pour toi.',
    'invalid' when error.data['field'] == 'email' => 'Adresse e-mail invalide.',
    'invalid' when error.data['email'] != null =>
      '« ${error.data['email']} » n’est pas une adresse e-mail valide.',
    'invalid' when error.data['field'] == 'emails' =>
      'Encode dix adresses e-mail au plus.',
    'invalid' when error.data['field'] == 'name' => 'Indique un nom.',
    'invalid' when error.data['field'] == 'description' =>
      'La description est trop longue : 20 000 caractères au plus.',
    'invalid' when error.data['field'] == 'agenda' =>
      'L’ordre du jour est trop long : 20 000 caractères au plus.',
    'invalid' when error.data['field'] == 'pdf' =>
      'Ce fichier n’est pas un PDF.',
    'invalid' when error.data['field'] == 'endsAt' =>
      'La fin doit venir après le début, et ne pas être passée.',
    'invalid' when error.data['field'] == 'toDay' =>
      'La période doit finir après son début, aujourd’hui au plus tôt, et durer deux ans au plus.',
    'invalid' when error.data['field'] == 'doneOn' =>
      'Ce jour n’est pas un de ceux de ce tour, ou il n’est pas encore venu.',
    'invalid' when error.data['field'] == 'turnId' =>
      'Le tour à donner en retour n’est plus à faire par ta section : choisis-en un autre.',
    'invalid' when error.data['field'] == 'sectionIds' =>
      'Choisis au moins une section.',
    'invalid' when error.data['field'] == 'activityIds' =>
      'Les activités ont changé entre-temps : ferme cette fenêtre et recommence.',
    'invalid' when error.data['field'] == 'pionniers' =>
      'Le calendrier a changé entre-temps : cette activité n’est plus pour cette section.',
    'invalid' when error.data['field'] == 'categories' =>
      'Les montants des catégories doivent faire, ensemble, celui de l’opération.',
    'invalid' when error.data['field'] == 'file' =>
      'Ce fichier n’est pas une photo lisible.',
    'invalid' when error.data['field'] == 'image' =>
      'Ce fichier n’est pas une image lisible.',
    'invalid' when error.data['field'] == 'iban' =>
      'Cet IBAN n’est pas valable : vérifie-le.',
    _ => 'Une erreur est survenue (${error.code}).',
  };
}

void showError(BuildContext context, Object error) {
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(errorText(error))));
}

/// Under a linked Google account whose access Google refuses.
const accessLostText =
    'Google refuse l’accès à ce compte : relie-le à nouveau.';

/// 13/12/2026.
String frDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

const _weekdays = [
  'lundi',
  'mardi',
  'mercredi',
  'jeudi',
  'vendredi',
  'samedi',
  'dimanche',
];

/// « lundi » for 1, « dimanche » for 7.
String frWeekday(int weekday) => _weekdays[weekday - 1];

const _months = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

/// « janvier » for 1, « décembre » for 12.
String frMonth(int month) => _months[month - 1];

const _shortMonths = [
  'janv.',
  'févr.',
  'mars',
  'avr.',
  'mai',
  'juin',
  'juil.',
  'août',
  'sept.',
  'oct.',
  'nov.',
  'déc.',
];

/// « janv. » for 1, « déc. » for 12.
String frShortMonth(int month) => _shortMonths[month - 1];

/// « Lundi 13/12/2026 ».
String frDayDate(DateTime d) {
  final day = frWeekday(d.weekday);
  return '${day[0].toUpperCase()}${day.substring(1)} ${frDate(d)}';
}

/// 14:05.
String frTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// « le 16/01/2027 de 14:00 à 17:00 », « du 16/01/2027 14:00 au 17/01/2027 10:00 ».
String periodText(DateTime from, DateTime to) => frDate(from) == frDate(to)
    ? 'le ${frDate(from)} de ${frTime(from)} à ${frTime(to)}'
    : 'du ${frDate(from)} ${frTime(from)} au ${frDate(to)} ${frTime(to)}';

/// 1 234,50 € for 123450 cents.
String euros(int cents) {
  final whole = (cents.abs() ~/ 100).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+$)'),
    (_) => '\u00a0',
  );
  final sign = cents < 0 ? '−' : '';
  return '$sign$whole,${(cents.abs() % 100).toString().padLeft(2, '0')}\u00a0€';
}

/// The cents of an amount as the person types it (« 42 », « 42,5 », « 1 234,50 € »), null when it is
/// no amount above zero, or zero itself where [orZero].
int? parseCents(String text, {bool orZero = false}) {
  final m = RegExp(
    r'^(\d+)(?:[.,](\d{1,2}))?$',
  ).firstMatch(text.replaceAll(RegExp(r'[\s€]'), ''));
  if (m == null) return null;
  final cents =
      int.parse(m[1]!) * 100 + int.parse((m[2] ?? '0').padRight(2, '0'));
  return cents > 0 || orZero ? cents : null;
}

/// 42,50 for 4250 cents: an amount as the person types it again.
String typedEuros(int cents) =>
    '${cents < 0 ? '-' : ''}${cents.abs() ~/ 100},${(cents.abs() % 100).toString().padLeft(2, '0')}';

/// The cents of a balance as the person types it, below zero after a minus sign, 0 when left empty;
/// null when it is no amount.
int? parseBalance(String text) {
  final typed = text.trim();
  final negative = typed.startsWith('-') || typed.startsWith('−');
  final amount = negative ? typed.substring(1) : typed;
  final zero = RegExp(
    r'^(0+(?:[.,]0{1,2})?)?$',
  ).hasMatch(amount.replaceAll(RegExp(r'[\s€]'), ''));
  final cents = zero ? 0 : parseCents(amount);
  return cents == null ? null : (negative ? -cents : cents);
}

/// « 1 vente », « 3 ventes ».
String salesText(int n) => '$n vente${n > 1 ? 's' : ''}';

/// « 1 article », « 3 articles ».
String articlesText(int n) => '$n article${n > 1 ? 's' : ''}';

/// « 1 opération », « 3 opérations ».
String operationsText(int n) => '$n opération${n > 1 ? 's' : ''}';

/// « 1 mouvement », « 3 mouvements ».
String bankLinesText(int n) => '$n mouvement${n > 1 ? 's' : ''}';

/// « +42,50 € », « −42,50 € »: what an account receives or gives.
String signedEuros(int cents) => cents > 0 ? '+${euros(cents)}' : euros(cents);

/// « 3 participants », « Aucun participant ».
String participantsText(int n) =>
    n == 0 ? 'Aucun participant' : '$n participant${n > 1 ? 's' : ''}';

/// « 3 activités », « Aucune activité ».
String activitiesText(int n) =>
    n == 0 ? 'Aucune activité' : '$n activité${n > 1 ? 's' : ''}';
