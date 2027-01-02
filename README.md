# 99e Admin

L'application d'administration de la 99e unité scoute : une application Flutter (web, Android et iOS) et son serveur Node.js, avec sa base SQLite, sur [fly.io](https://fly.io).

Les comptes s'ouvrent sur invitation : le premier devient administrateur, les suivants demandent un code qu'un administrateur génère, au besoin au nom d'un animateur, dont la fiche est alors reliée au compte. On se connecte par mot de passe ou avec Google. Les droits viennent des fonctions que Desk donne, dans l'année scoute en cours, au membre relié au compte : un animateur voit sa section, le staff d'unité toutes ; les animés n'ont pas accès aux modules.

| Module | |
| --- | --- |
| **Membres** | Le registre importé de Desk, par année scoute, par section, par fonction et par sizaine ou patrouille, avec l'année de chaque animé dans sa section, les contacts, les familles et une recherche. Un administrateur y ajoute les années scoutes et choisit l'année en cours. |
| **Compta** | Les comptes de chaque section, par année scoute et par activité, tenus par ses comptables : dépenses et recettes, comptes bancaires, débiteurs et créditeurs, récapitulatif par e-mail de ce qu'un tiers doit encore et de ce que la section lui doit, tickets de caisse scannés, lus et rangés dans un Google Drive ; factures de plusieurs pages, scannées ou importées en PDF, qui sont des dépenses dues à un fournisseur jusqu'à leur échéance ; [extraits de compte](#extraits-de-compte) importés de la banque et rapprochés des opérations. Plusieurs opérations d'une activité se sélectionnent pour être supprimées ou déplacées ensemble vers une autre. Les comptables d'une section mettent ses activités de l'année, communes comprises, dans l'ordre qu'ils veulent ; une activité ajoutée ensuite vient à la fin. Tant qu'ils ne l'ont pas fait, les activités communes viennent d'abord, dans l'ordre où les comptables du staff d'unité les ont mises pour l'année, puis les autres par ordre alphabétique ; sans l'ordre des uns ni des autres, toutes sont par ordre alphabétique. Les Ventes et les Cotisations les proposent dans le même ordre. L'année d'une section s'exporte en PDF, aux couleurs de l'écusson du module et sous le logo de sa branche : chiffres de l'année, récapitulatif et état de ses activités, dans le même ordre, totaux, catégories, puis les opérations de chaque activité, en résumé (une recette due par plusieurs membres y tient en une ligne, comme dans l'application) ou en détail (une ligne par membre). |
| **Attestations** | Les attestations fiscales de frais de garde que les Scouts envoient à l’unité, toutes dans un PDF : importé, il est découpé par enfant, chaque attestation va au membre de son nom (et de sa date de naissance), puis part par e-mail à ses parents, en pièce jointe. Pour le staff d’unité ; l’accueil ne le montre qu’à lui et aux administrateurs. |
| **Ventes** | Les articles qu'une section vend, avec leur image (dans le Google Drive relié, sous « articles », puis la section), chacun dans une ou plusieurs des listes de la section, au même prix ; deux listes peuvent aussi avoir chacune leur article du même nom, à des prix différents. Une liste, ou un article seul, se met en vente ou se retire de la vente sans être supprimé ; un article se vend tant qu'une de ses listes est en vente ; en vendant, on passe d'une liste à l'autre, et une même vente prend des articles de plusieurs. Ils sont payés par un QR code de virement SEPA ou en espèces, ou vendus à crédit à un membre, que l'animateur choisit parmi toute l'unité (nom, totem et sections seulement), puis validés en recettes par un comptable : à crédit, la recette est due par le membre jusqu'à ce que son paiement soit noté dans la Compta. |
| **Cotisations** | Ce que chaque membre doit pour l'année, selon le nombre d'animés de sa famille, un montant à part pour les animateurs et pour la Route, ou celui que le comptable fixe pour un membre en particulier, même 0 €, généré en recettes du staff d'unité, puis demandé par un e-mail avec ses QR codes de paiement et par des rappels ; qui a payé, qui n'a pas payé, et ce qui est reçu en solidarité. Pour le staff d'unité ; l'accueil ne le montre qu'à lui et aux administrateurs. |
| **Locaux** | Les locaux de l'unité, que le staff d'unité définit et que les animateurs réservent pour leur section, d'une heure à une autre, sur un ou plusieurs jours ; selon le local, la réservation est confirmée d'office ou attend l'accord du staff d'unité. Un calendrier les montre mois par mois, parmi les réunions de l'unité. Les réservations confirmées s'affichent dans un Google Agenda. |
| **Tâches** | Les [tâches des locaux](#tâches) (sortie des poubelles, nettoyage des communs), que le staff d'unité définit et planifie, à tour de rôle entre les sections ou une seule fois pour une ou plusieurs d'entre elles, qui les cochent une fois faites et se les échangent par un QR code ou par un lien. |
| **Calendrier** | Le [calendrier de l'unité](#calendrier), une année scoute à la fois : réunions, weekends, grands camps et autres activités, chacune pour les sections concernées, parmi les CU ajoutés dans le module CU. Le staff d'unité les planifie, plusieurs réunions à la fois et avec des horaires types, et le calendrier reste synchronisé dans les deux sens avec l'agenda Google des réunions ; tous les membres les lisent. Une année scoute suivante se prépare en brouillon, dans un autre agenda Google, avant d'être publiée. L'année affichée s'exporte en PDF, sur une feuille A4 : une colonne par mois, une ligne par jour. Une pastille « Explo » marque les activités où des pionniers viennent en explo ; une réunion s'ouvre sur ce que chaque section en prépare, un weekend ou un camp sur le camp de la section, dans le module Camps. |
| **CU** | Les [Conseils d'Unité](#conseils-dunité) : le prochain et son ordre du jour, les suivants, et les rapports de ceux passés, par année scoute puis par date, avec une recherche parmi tous les documents. Le staff d'unité importe les rapports (PDF), ajoute un CU et écrit l'ordre du jour ; les animateurs et la Route les lisent. |
| **Camps** | Les [camps](#camps) des sections, une année scoute à la fois, planifiés heure par heure : chaque jour du camp a ses activités, avec leur lieu, leur description, leur matériel et leurs responsables, et des journées types s'appliquent aux jours choisis ; le PASS de Les Scouts relie chaque activité à la méthode scoute, à l'ambition éducative et aux valeurs scoutes. Les animateurs des sections qui l'organisent le planifient ensemble et choisissent ses participants dans toute l'unité ; ceux-ci voient le camp, son adresse, le départ et le retour, et les activités qui leur sont publiées. Les weekends et les grands camps du Calendrier y sont aussi, un camp par section. |
| **Formations** | Le [parcours de formation](#formations) des animateurs, tel que Les Scouts le décrivent : T1 ou pi-days, T2, T3, deux TU et le ou les camps, puis le brevet d'animateur et les bûchettes, avec les autres formations suivies. Le staff d'unité a le sien : journée Bon to go, JANU et relais, puis les bûchettes. Chaque animateur note ses étapes, le staff d'unité celles de tous, et les animateurs des pionniers le pi-days de leurs pionniers ; les animateurs, la Route et le staff d'unité voient le parcours de chacun. |
| **Explos π** | Les [explos](#explos-π) des pionniers : leurs stages dans les sections des baladins, des louveteaux et des éclaireurs, pour apprendre à animer. Une explo est un pionnier dans une section, à des réunions, des weekends ou des camps de son Calendrier ; l'objectif est de passer dans chaque branche, puis dans chaque section, et la page de chaque pionnier dit ce qui lui reste. Les animateurs des pionniers et le staff d'unité les planifient depuis un calendrier du mois : une activité, une section, puis les pionniers à y envoyer ; la section qui accueille écrit ensuite comment l'explo s'est passée ; les animateurs, la Route et le staff d'unité les voient. |
| **Mode admin** | **Utilisateurs** : les comptes (avec une recherche, et un filtre de ceux qui ne sont plus ni animateur, ni de la Route, ni du staff d'unité d'après le dernier import Desk), les boutons pour inviter et, sous « Invitations », celles qui n'ont pas encore ouvert de compte. **Connexions** : le Google Agenda des locaux, celui des réunions, où va aussi le Calendrier, avec son agenda brouillon, le Google Drive des tickets, des attestations, des images des articles et des rapports de CU et le serveur d'envoi des e-mails, avec en tête de page ce qui marche, ce qui n'est pas relié et ce qui est en panne, puis les dix derniers e-mails, ceux qui ne sont pas partis d'abord. |

**Import Desk** : dans [Desk](https://desk.lesscouts.be), « Export des membres avec contacts » (CSV), puis **Membres › Importer de Desk**. L'import va dans l'année scoute choisie en haut de la page. L'application montre avant de l'appliquer qui arrive, qui change de section et qui part, par rapport à cette année si elle est déjà importée, sinon à la dernière importée avant elle ; le registre de l'année devient celui du fichier, les autres années gardent le leur.

**Sizaines et patrouilles** : l'import lit la colonne « Sizaine/Patrouille » de Desk pour les animés des louveteaux et des éclaireurs. Les animateurs de la section, le staff d'unité et les administrateurs les définissent aussi sur la page de la section, dans **Membres** : en créer une, la renommer, y mettre ou en retirer des animés, dire qui la mène, la supprimer ; la liste montre d'abord les animés qui n'en ont pas, avec leur totem, et se cherche par nom, prénom ou totem ; la fiche d'un animé change aussi la sienne ; un animé est dans une seule à la fois. Un ou plusieurs de ses animés sont ses sizeniers ou ses CP (chefs de patrouille) : la page de la section les montre en premier, et leur fiche le dit ; Desk ne le sait pas, l'import le garde donc, sauf pour un animé que Desk change de sizaine ou de patrouille. Elles valent pour une année scoute. Le serveur retient ce que Desk disait au dernier import (`patrol_members`, `server/desk.js`) : le suivant garde ce que l'application a changé, sauf pour un animé dont la sizaine ou la patrouille a changé dans Desk entre-temps, et une case vidée dans Desk ne retire que ce qui venait de Desk. Elles servent à cocher d'un coup les participants d'un camp ou les débiteurs d'une recette.

**Année dans la section** : la page de la section et la fiche d'un animé disent en quelle année il y est : deux années chez les baladins (à partir de 6 ans), quatre chez les louveteaux (8 ans) et chez les éclaireurs (12 ans), deux chez les pionniers (16 ans). Elle dépend de l'année de naissance : l'âge compté est celui atteint le 31 décembre qui suit le début de l'année scoute, comme à la fédération. Sans date de naissance, ou hors des âges de la branche, elle est « à définir ». Les animateurs de la section, le staff d'unité et les administrateurs la changent sur la fiche de l'animé ; les années scoutes suivantes se comptent alors à partir d'elle, aussi dans la branche suivante, et celles d'avant ne changent pas. Choisir l'année que donne la naissance revient à la règle. Un import de Desk n'y touche pas (`counted_birth_years`, `server/desk.js`).

- Chaque module prend les membres de l'année qu'il montre : les débiteurs, les créditeurs et les familles de la Compta, les Cotisations. Une année sans import n'a donc aucun membre. Les Attestations cherchent parmi tous ceux qui sont ou ont été membres, et montrent leurs sections pendant l'année des dépenses.
- Les coordonnées et les contacts d'un membre sont ceux de l'année la plus récente où il figure ; seuls ses sections, ses fonctions et sa famille sont gardés par année.
- En septembre : un administrateur ajoute l'année dans **Membres**, sous « Années scoutes », à côté des années ; on y importe le fichier de Desk, puis il la choisit comme année en cours, sur la même page « Années scoutes ». Les accès, les invitations et les notifications suivent alors les nouvelles fonctions ; une année sans membres ne peut pas devenir l'année en cours.

Les règles détaillées sont dans les tests et dans les messages de commit.

**Aide** : les membres ont une aide, publique comme la page de confidentialité, sous `/aide/index.html` (`app/web/aide`) : une page pour ce qui vaut partout, une par module et une pour le mode admin, écrites à la main et servies telles quelles. Le bouton « Aide » de la barre ouvre, dans le navigateur, celle du module affiché.

## L'accueil au fil des fêtes

La page d'accueil et sa barre sont habillées tous les jours, de la même façon sur un appareil clair ou sombre : de petits motifs entre les écussons des modules et une scène en bas de page. Les jours de fête, un message et un vœu prennent la place de « Bonjour » :

| Quand | Thème |
| --- | --- |
| 1er janvier | Jour de l'An |
| 6 janvier | Épiphanie |
| Nouvelle lune du nouvel an chinois, entre le 21 janvier et le 20 février | Nouvel an chinois |
| 2 février | Chandeleur |
| 14 février | Saint-Valentin |
| Mardi gras, 47 jours avant Pâques | Carnaval |
| 22 février | Journée mondiale du scoutisme |
| 8 mars | Journée internationale des droits des femmes |
| 14 mars | Jour de π |
| 17 mars | Saint-Patrick |
| 22 mars | Journée mondiale de l'eau |
| 1er avril | Poisson d'avril |
| Dimanche de Pâques | Pâques |
| 22 avril | Jour de la Terre |
| 23 avril | Saint-Georges |
| 1er mai | 1er mai |
| 4 mai | Jour de Star Wars |
| 5 mai | Anniversaire du rail belge |
| 2e dimanche de mai | Fête des mères |
| 17 mai | Journée contre l'homophobie, la transphobie et la biphobie |
| 1er juin | Journée mondiale des dinosaures |
| 2e dimanche de juin | Fête des pères |
| 18 juin | Bataille de Waterloo |
| 21 juillet | Fête nationale |
| 31 juillet | Anniversaire de Harry Potter |
| 12 août | Nuit des Perséides |
| Une semaine à partir de l'équinoxe de mars, du solstice de juin, de l'équinoxe de septembre et du solstice de décembre | Printemps, été, automne, hiver |
| 21 septembre | Journée internationale de la Paix |
| 31 octobre | Halloween |
| 1er et 2 novembre | Día de los Muertos |
| 11 novembre | 11 novembre |
| 20 novembre | Journée mondiale de l'enfance |
| 3 décembre | Journée internationale des personnes handicapées |
| 6 décembre | Saint-Nicolas |
| 3e vendredi de décembre | Journée du pull de Noël |
| 25 décembre | Noël |
| 31 décembre | Saint-Sylvestre |
| Un vendredi 13 | Vendredi 13 |
| Le jour où une section du membre part en camp | Départ en camp |
| Le jour des passages de l'unité | Journée des Passages |
| Le week-end de l'opération Arc-en-Ciel | Opération Arc-en-Ciel |
| L'anniversaire du membre auquel le compte est relié | Anniversaire |

- L'anniversaire passe avant le départ en camp, le départ en camp avant la journée des Passages, celle-ci avant l'opération Arc-en-Ciel, l'opération avant la fête du jour, et la fête du jour avant la saison. Un Mardi gras qui tombe un 14 ou un 22 février laisse la page à la Saint-Valentin ou à la Journée mondiale du scoutisme, et le poisson d'avril, le Jour de la Terre ou la Saint-Georges la laissent à Pâques quand Pâques tombe ce jour-là. Né un 29 février, on est fêté le 28 les années qui n'en ont pas.
- L'anniversaire vient de la date de naissance que Desk donne au membre ; le serveur n'en dit au compte que le jour et le mois. Un compte relié à aucun membre n'a pas ce thème.
- Le départ en camp est le premier jour d'une activité « Camp » publiée au Calendrier pour une section dont le membre fait partie cette année ; un week-end n'en est pas un. Un compte relié à aucun membre, ou dont le membre n'est d'aucune section qui part, n'a pas ce thème.
- La journée des Passages est le premier jour d'une activité publiée au Calendrier dont le titre contient le mot « passage » ou « passages », pour tous les comptes.
- L'opération Arc-en-Ciel habille la page le samedi et le dimanche de son week-end, pour tous les comptes. Le week-end de 2027 (20 et 21 mars) est connu du serveur. Pour les années suivantes, le serveur le demande au site de l'ASBL Arc-en-Ciel (`https://arc-en-ciel.be/recoltes/`) : une fois par jour du 20 février au 31 mars, jusqu'à ce que la page le donne (« le week-end des 20 et 21 mars », avec ou sans l'année). Il ne retient qu'un samedi et un dimanche de mars de l'année, et rien si la page en donne deux ; si le site ne répond pas ou change sa phrase, la page d'accueil n'a pas ce thème cette année-là (`server/arc-en-ciel.js`).
- Le nouvel an chinois vient d'une table de dates qui va jusqu'en 2050 (`app/lib/core/feasts.dart`) ; son vœu nomme l'animal de l'année. Il laisse la page à la Chandeleur, à la Saint-Valentin ou à Mardi gras quand il tombe le même jour (2029, 2043, 2046, 2048, 2049).
- Un jour sans fête, la page garde « Bonjour » ou « Bonsoir » et montre un des neuf décors de la vie de l'unité : la prairie au matin, la rando, le feu de camp, la rivière, la ronde, la forêt, le grand jeu, le woodcraft, carte et boussole. Chacun est dessiné aux quatre saisons (on patine sur la rivière en hiver) et sort dans celle du jour ; deux des six motifs entre les écussons sont ceux de la saison.
- Le décor du jour est tiré au sort sur l'appareil et y reste jusqu'au lendemain : les neuf passent tous, un par jour sans fête, avant qu'un seul ne revienne, et jamais le même deux jours de suite. Deux appareils n'ont donc pas le même ordre.
- Le jour est celui de l'horloge de l'appareil, comme pour « Bonjour » et « Bonsoir ».
- Le décor suit les rangées d'écussons, quels que soient le nombre de modules du membre et la largeur de l'écran ; l'ornement à côté du message s'efface quand le message a besoin de la place.
- La scène du bas tient à l'écran sans défiler : à sa taille là où l'écran lui laisse la place sous les modules, plus petite sinon, et la frise sous la barre rétrécit d'autant. Sur un écran que les modules dépassent à eux seuls, le thème est à sa taille, sa scène au bout de la page.
- Un administrateur essaie un thème dans **Mon compte › Apparence**, celui d'une fête ou un décor de jour sans fête dans la saison de son choix : sur cet appareil, jusqu'à la fin de la journée, après quoi la page reprend le thème du jour.

Le calendrier des fêtes est dans `app/lib/core/feasts.dart`, l'habillage de chacune dans `app/lib/ui/home_dress.dart` et ses dessins dans `app/assets/home`.

## Hors ligne

L'application et la webapp s'ouvrent sans connexion. Un bandeau, au-dessus de chaque page, dit « Hors ligne », de quand datent les données et combien de saisies attendent.

| Sans connexion | |
| --- | --- |
| **Lire** | Toute page déjà ouverte sur l'appareil, telle que le serveur l'a donnée la dernière fois. |
| **Saisir** | Une vente (avec son QR code), son paiement, sa vente à crédit à un membre et son annulation ; une dépense ou une recette, avec un nouveau tiers ; un ticket photographié et sa dépense ; une facture ; le paiement d'une cotisation et un montant solidaire. |
| **Le reste** | Demande une connexion : l'application le dit. |

Le même bandeau dit « Nouvelle version disponible » dans une webapp restée ouverte pendant un déploiement : elle le demande au serveur en s'ouvrant, quand on y revient et quand la connexion revient. Touché, il charge la nouvelle version puis recharge la page ; un formulaire en cours est perdu, pas les saisies en attente.

Une saisie faite sans connexion s'affiche tout de suite dans ses pages, marquée « En attente d'envoi », et part d'elle-même, dans l'ordre, dès que le serveur répond. Une vente faite ainsi porte une référence de six caractères (« Vente K7Q2MX ») à la place d'un numéro, sur son QR code comme dans la comptabilité. Ce que le serveur refuse reste sous « En attente d'envoi » (le bandeau y mène), avec la raison, pour réessayer ou abandonner.

## Attestations fiscales

Chaque printemps, les Scouts envoient à l’unité un PDF de toutes les attestations fiscales (frais de garde) de l’année précédente. Dans **Attestations**, le staff d’unité l’importe :

- L’appareil lit le PDF et le découpe lui-même (`app/lib/core/pdf_file.dart`, `attestations_pdf.dart`) : une attestation commence à chaque page « Aux parents de » et va jusqu’à la suivante. Il y lit le nom et le prénom de l’enfant, sa date de naissance, le numéro d’ordre et l’année des dépenses, puis envoie au serveur chaque attestation à part (quelques centaines de kilo-octets), et non le fichier entier.
- Chaque attestation va au membre de son nom né le même jour, sinon au seul membre de son nom, sinon au seul de son nom de famille né ce jour-là ; les accents et les majuscules ne comptent pas. Le membre se choisit aussi à la main, pour un enfant que son nom ne trouve pas.
- Une attestation importée à nouveau, du même numéro, remplace l’ancienne, en gardant le membre choisi, les adresses encodées à la main et la date de son envoi.
- L’e-mail part au nom du staff d’unité (réponses à admin@99eme.be), aux parents que Desk donne pour l’enfant, ou à l’enfant lui-même s’il n’y en a pas, avec l’attestation en pièce jointe. Pour une attestation sans membre, ou dont Desk ne donne aucune adresse, le staff d’unité encode une ou plusieurs adresses à la main ; elles ne servent que pour cette attestation, et tant que Desk n’en donne aucune. La page dit quand et à qui chacune a été envoyée.
- Les PDF vont dans le Google Drive relié (mode admin › **Connexions**), sous « Attestations », puis l’année des dépenses, à côté du dossier « Compta » des tickets ; sans Drive relié, rien ne s’importe. Ceux importés avant ce rangement restent dans la base jusqu’à ce qu’ils soient importés à nouveau.
- Les attestations restent dans l’application jusqu’à ce que le staff d’unité les supprime, une à une ou toutes celles d’une année : leurs PDF vont alors à la corbeille du Drive.

## Factures

Une facture se photographie page par page, ou s'importe (un PDF, ou les photos de ses pages, réunies en un seul PDF). L'appareil y lit le fournisseur, la date, l'échéance et le montant ; le comptable vérifie, choisit l'activité et la catégorie, puis enregistre. Elle compte alors dans les dépenses de l'activité, « non payée » : elle ne sort de la caisse ou du compte bancaire que le jour noté comme celui de son paiement. Son fichier va dans le Google Drive, sous « Compta », avec les tickets.

## Extraits de compte

Dans l'onglet **Banque** de sa section, un comptable ouvre les extraits d'un compte, y importe ceux de la banque et dit ce qu'est chaque mouvement. Les comptables du staff d'unité les consultent aussi, en lecture seule. Personne d'autre ne les voit, ni les autres animateurs de la section, ni le reste du staff d'unité : ils nomment qui paie la section, et depuis quel compte.

- Le format connu est celui d'Argenta : le classeur Excel (`.xlsx`) que sa banque par internet exporte, aux colonnes en français ou en néerlandais. L'appareil le lit lui-même (`readArgenta`, dans `app/lib/core/bank_statement.dart`) ; une autre banque demande un autre lecteur, qui donne les mêmes lignes.
- Un fichier s'importe autant de fois qu'on veut, même s'il recouvre le précédent : un mouvement déjà connu n'entre pas deux fois. L'extrait d'un autre compte est refusé.
- Un mouvement est rapproché quand ses opérations (dépenses, recettes, dépôts, retraits, transferts) en font exactement le montant. Il peut en payer plusieurs ; une opération n'est que dans un seul mouvement de chaque compte. Si une opération change de montant, de compte ou disparaît ensuite, le mouvement redevient « à rapprocher » de lui-même.
- L'application propose une opération du même montant, à dix jours près, ou une somme encore due dont le mouvement nomme le tiers ou porte l'IBAN (`suggest`, dans `server/bank-lines.js`) ; quand deux se valent, elle ne propose rien. Rien n'est rapproché sans l'accord du comptable.
- Une somme encore due rapprochée d'un mouvement est notée payée ce jour-là, sur ce compte ; défaire le rapprochement la remet « non payée ».
- Ce qui manque à la comptabilité s'y ajoute depuis le mouvement, déjà rempli. Ce qui n'a rien à y faire, comme les mouvements d'avant le solde initial, se laisse hors de la comptabilité.
- La page liste aussi les opérations de la période qu'aucun mouvement ne montre.

## Locaux et Google Agenda

Le staff d'unité (ou un administrateur) définit les locaux dans le module, sous « Liste des locaux », au bas du planning : leur nom, leur couleur, et ceux dont les réservations sont à approuver. Un administrateur relie le compte Google de l'unité dans mode admin › **Connexions**, sous « Agenda des locaux » (depuis l'application web). L'application y crée un seul calendrier, « 99e Admin – Locaux » (« 99e Admin Test - Locaux » en qa, d'après `ROOMS_CALENDAR`), à partager ensuite depuis Google Agenda. Si le compte a déjà un calendrier de ce nom, que l'application y a créé auparavant (le compte a été délié, par exemple), elle propose de le reprendre ou d'en créer un nouveau.

- Les réservations vont de l'application vers l'agenda, jamais l'inverse : un événement ajouté ou changé à la main dans Google ne réserve ni ne libère un local.
- Une réservation est faite même si Google ne répond pas : l'agenda la reçoit au changement suivant, au redémarrage du serveur ou dans les 10 minutes. La page **Connexions** du mode admin dit combien de changements attendent.
- Une réservation à approuver retient sa plage en attendant la réponse, et n'entre dans l'agenda qu'une fois acceptée.
- Chaque local a une couleur, la même dans l'application et dans l'agenda : sept, choisies parmi celles des événements de Google Agenda pour rester distinctes, même pour un daltonien (`app/lib/ui/rooms/event_colors.dart`).
- La page du module montre un mois à la fois, comme celle des [tâches](#tâches) : une grille, puis une liste, avec les réunions de l'unité (voir [Réunions](#réunions)) et les réservations de tous les locaux ou d'un seul, passées comprises. Une réservation y a la couleur de son local, pleine une fois confirmée, en contour tant qu'elle est à approuver. Au-dessus de la liste viennent, quel que soit leur mois, celles que le staff d'unité doit approuver et, pour la section qui les a demandées, celles qu'il a refusées. Une demande restée sans réponse jusqu'à sa fin disparaît du calendrier.
- Une réservation confirmée, ouverte dans la liste, dit si l'agenda l'a reçue.
- Les heures sont celles de Belgique, où que soit le serveur.

### Réunions

Les réunions de l'unité sont dans un Google Agenda, que le staff d'unité tient à jour depuis le module [Calendrier](#calendrier). Dans mode admin › **Connexions**, sous « Agenda des réunions », un administrateur relie (depuis l'application web) un compte Google qui lit leur calendrier et y écrit, le même que celui des locaux ou un autre, puis choisit ce calendrier parmi ceux du compte ; il peut y choisir aussi, parmi les autres, l'agenda brouillon du [Calendrier](#calendrier). Qui planifie une tâche des locaux voit alors, sur la grille de ses jours, les événements de chaque mois : un repère pour retirer un jour, ou pour choisir les jours de réunion d'une tâche dont les tours vont d'une réunion à la suivante. Les Tâches et les Locaux les demandent à Google à chaque fois et n'en gardent pas de copie ; si Google ne répond pas, la tâche se planifie sans elles. La page des tâches et celle des locaux les montrent aussi, mois par mois, aux animateurs comme au staff d'unité : tout ce que contient l'agenda choisi y est donc lisible par eux.

## Tâches

Dans le module **Tâches**, le staff d'unité (ou un administrateur) planifie une tâche, ponctuelle ou à tour de rôle : une des tâches fixes ou une autre, son jour de la semaine ou « n'importe quel jour », ses heures si elle en a, une période, les jours de celle-ci où elle ne se fait pas et les sections ; à tour de rôle, dans l'ordre où elles se relaient, avec ce que dure le tour de chacune (1, 2 ou 4 semaines, ou d'une réunion à la suivante). Les animateurs lisent tout le planning, celui de leur section d'abord.

- Les **tâches fixes** sont la liste que le staff d'unité (ou un administrateur) définit dans le module, sous « Tâches fixes », au bas du planning : un nom, une description si elle en a besoin, un logo parmi ceux de `app/lib/ui/tasks/task_icons.dart` et une couleur, une de celles des locaux. Qui planifie une tâche la choisit dans cette liste, ou choisit « Autre » et lui donne un nom. Une tâche planifiée suit sa tâche fixe quand elle change ; celle-ci supprimée, elle garde son nom et sa description, sans logo ni couleur. Une tâche planifiée sous un nom à elle devient une tâche fixe quand le staff d'unité la modifie.
- Une tâche peut avoir une **description**, un texte mis en page (gras, italique, souligné, titres, listes à puces ou numérotées ; une adresse web y devient un lien). Celle d'une tâche fixe s'écrit avec elle, et vaut pour toutes les tâches planifiées à partir d'elle ; celle d'une autre tâche, en la planifiant ou en la modifiant. Les animateurs l'ouvrent par « Description », sur chaque tour et sur la page d'un échange. Elle ne va ni dans Google Agenda, ni dans les notifications. L'éditeur est [fleather](https://pub.dev/packages/fleather) (`app/lib/ui/rich_text.dart`) ; le serveur n'accepte que les mises en page de cet éditeur (`server/rich-text.js`).
- Un **tour** est celui d'une section, qui fait la tâche une seule fois pendant ce tour, un des jours où elle peut se faire. Une tâche du lundi aux tours d'une semaine revient chaque lundi à une autre section ; avec des tours de quatre semaines, chaque section a quatre lundis pour la faire une fois ; avec « n'importe quel jour », elle choisit son jour.
- Une **tâche ponctuelle** se donne à une ou plusieurs sections : chacune la fait une fois, le jour choisi ou un des jours d'une période, avec son propre tour, ses rappels et sa case à cocher. Elle ne revient pas.
- **D'une réunion à la suivante** : pour une tâche à faire une fois avant la prochaine réunion, comme sortir les poubelles un lundi soir. Le staff d'unité choisit lui-même les jours de réunion, en les touchant sur le calendrier (sous « Réunions », un anneau les entoure ; sous « Jours de la tâche », un toucher retire ou remet un jour comme d'habitude). Chaque tour va d'une réunion choisie à la suivante : une semaine entre deux réunions ne laisse qu'un lundi à la section, trois semaines lui en laissent trois, dont un seul à faire. Le jour d'une réunion ouvre le tour suivant, et le premier tour va du début de la période à la première réunion. Les événements de l'agenda des réunions (voir [Réunions](#réunions)), affichés sur la grille, ne sont qu'un repère : cet agenda ne contient pas que des réunions, et n'a pas besoin d'être relié.
- En planifiant une tâche, la même grille, mois par mois, montre les jours de la période où la tâche se fait, encadrés, parmi les réunions (voir [Réunions](#réunions)) et les tâches déjà planifiées : le staff d'unité en touche un pour le retirer (un dimanche de vacances, par exemple) ou le remettre. Un tour dont tous les jours sont retirés n'existe pas : la section suivante prend le suivant.
- La page montre un mois à la fois : une **grille**, puis la liste de ce que le mois contient, jour par jour. Deux icônes, en haut de la page, retirent ou remettent la grille. Sur un téléphone, un doigt qui glisse vers la gauche ou vers la droite passe au mois suivant ou précédent, comme les flèches, là aussi où les jours d'une tâche se choisissent. Sur un autre mois, « Aujourd'hui » ramène au mois en cours. Dans la grille, un tour à faire est sur chaque jour où il peut se faire, un tour fait sur le jour où il l'a été, dans la couleur de sa tâche, avec son logo et le nom de sa section ; toucher un jour amène sa ligne à l'écran. Dans la liste, un tour est à son premier jour possible du mois ; le toucher l'ouvre sur ses jours, ses boutons et, si sa tâche en a une, sa « Description ». Un tour à cheval sur deux mois est dans chacun. « Ma section » ne garde que les tours des sections qu'on anime.
- Le nom d'une section est partout celui que l'unité lui donne dans **Membres**, pas celui de Desk : sur un téléphone, un jour de la grille tient un mot de sept lettres environ à côté du logo ; un nom de plusieurs mots passe à la ligne, un mot plus long est écrit plus petit.
- Les **réunions** de l'agenda de l'unité (voir [Réunions](#réunions)) sont dans la grille et dans la liste, avec leurs heures en court, d'après celles de l'événement (« Réunion 14-18 », « Réunion 9h30-17 ») ; celles que le titre répète n'y sont pas deux fois, et « Weekend » ou « Week-end » se lit « WE ». Un événement de plusieurs jours est une bande sur ces jours. Un titre qui commence par « Pour les chefs », « Pour les staff » ou « Pour les animateurs », suivi d'un tiret, d'une virgule ou de deux points, perd ces mots et prend une autre couleur ; la liste dit « pour les animateurs ». Un « Souper … » dont le titre contient le nom d'une section, quelles que soient les majuscules et les accents, a le logo et le nom de cette section.
- Un animateur de la section, ou le staff d'unité, coche **Fait**, en disant quel jour si le tour en a plusieurs, et peut décocher. Un tour qui n'est pas coché après son dernier jour reste en tête de la liste, sous « En retard », quel que soit le mois affiché.
- Le staff d'unité change une tâche (la tâche fixe, son nom, sa description, ses heures) pour tous ses tours, sous « Tâches planifiées » ou depuis le menu « ⋮ » d'un tour. Ce menu change aussi les **dates de ce tour** seul, tant qu'il n'est pas fait : un seul jour ou une période, sur le jour de la semaine de la tâche ou sur un autre (une collecte reportée, par exemple) ; il donne le tour à une autre section ou le retire. Le jour de la semaine de la tâche et le découpage en tours ne changent plus : un autre planning est une nouvelle tâche.
- **Le temps de corriger** : une section n'est prévenue de ce que le staff d'unité planifie ou change qu'une fois la tâche laissée telle quelle pendant une demi-heure (`CORRECTING_MS`, `server/tasks.js`) ; chaque nouveau changement de la tâche fait repartir ce délai. Elle ne reçoit alors que ce qui diffère de ce qu'elle savait : une erreur corrigée entre-temps ne s'annonce pas, et les rappels d'un tour attendent aussi. Seules les notifications attendent : le planning et Google Agenda changent tout de suite. Un échange entre sections s'annonce, lui, aussitôt.
- **Échanger** : un animateur propose un tour de sa section aux sections qu'il choisit, dont les animateurs reçoivent une notification (la première qui accepte le reprend), ou par un QR code, qu'un téléphone lit avec son appareil photo, ou par le lien que le code contient ; tous deux ouvrent l'application web. L'animateur d'une autre section qui l'ouvre reprend le tour pour sa section, et choisit de donner en retour un des tours à venir de celle-ci, ou rien. C'est fait dès qu'il accepte, sans autre validation. Le lien reste le même, et valable, jusqu'à ce que le tour soit repris, fait ou retiré, ou la proposition retirée.
- Les tours s'affichent dans le Google Agenda des locaux, au nom de la tâche et de la section, sur la journée entière ou aux heures de la tâche : un tour à faire, à chaque jour où il peut se faire (un événement répété, ou un seul événement sur toute la période pour une tâche de n'importe quel jour sans heures ni jour retiré) ; un tour fait, seulement au jour où il a été fait, précédé de « ✓ ». Une tâche fixe y a sa couleur. Comme pour les réservations, rien ne revient de l'agenda vers l'application.
- Une section qui a des tours à venir ne se supprime pas.
- **Notifications** : voir [Notifications](#notifications).

## Calendrier

Dans le module **Calendrier**, le staff d'unité (ou un administrateur) tient le planning de l'unité, une année scoute à la fois ; tous les membres le lisent, un animé aussi (`server/schedule.js`).

- Une activité est une réunion, un souper, la Veillée de Noël, un weekend, un grand camp ou autre chose : un jour (les trois premières) ou plusieurs, deux mois au plus, en journées entières ou avec ses heures, pour les sections choisies. Par défaut, ce sont celles des animés : toutes sauf le staff d'unité et la Route.
- Elle est de l'année scoute de son premier jour, du 1ᵉʳ septembre au 31 août. La page s'ouvre sur l'année en cours et propose celles qui contiennent quelque chose ; le staff d'unité a aussi la suivante, à planifier avant qu'elle commence, et toutes celles qu'un administrateur a ajoutées. Un administrateur arrive aux années scoutes de l'unité par le crayon à côté de l'année, comme dans **Membres** : ce sont les mêmes, pour tous les modules. L'année choisie comme année en cours décide des accès et de la Compta ; le calendrier, lui, suit la date du jour. Une année supprimée garde ce qui y est planifié, et reste proposée tant qu'elle contient quelque chose. Ce qui vient s'affiche mois par mois, puis ce qui est passé, mois par mois aussi, le plus récent d'abord.
- Deux boutons passent de cette **liste de l'année** au **calendrier du mois**, une grille puis une liste, comme dans les [tâches](#tâches) et les locaux. Les mois se tournent d'une année scoute à l'autre, et changer d'année garde le mois. Comme l'année se termine en pratique vers la mi-septembre, septembre se lit dans les deux : on y arrive depuis août sans quitter l'année, et c'est octobre qui ouvre la suivante ; sous la grille, le staff d'unité touche une activité pour la modifier ou la supprimer.
- **L'export en PDF**, à côté de l'année, donne à tout membre l'année scoute affichée sur une feuille A4 en paysage, aux couleurs de l'écusson du module (`app/lib/ui/schedule/schedule_pdf.dart`) : une colonne par mois, de septembre à août, une ligne par jour, les samedis, les dimanches et les jours fériés belges mis à part (`app/lib/core/holidays.dart`). Chaque activité et chaque CU y est sur ses jours, sous son titre, dans la couleur de ce qu'il est, que la légende rappelle ; une activité de plusieurs jours couvre ses jours d'un seul bloc, et celles qui se chevauchent, comme les grands camps, se partagent la largeur du mois. Le staff d'unité y a aussi ses brouillons, en pointillé. Le PDF est fait sur l'appareil, de ce que la page montre.
- **Horaires types** : des heures sous un nom (« Grande réunion » de 9h30 à 17h, « Petite réunion » de 14h à 18h), que le staff d'unité applique d'un toucher aux réunions, dans le formulaire « Ajouter une activité », où il les tient aussi à jour (« Gérer »). L'horaire type appliqué y reste marqué tant que les heures sont les siennes. Elles sont copiées : changer un horaire type ne change pas les réunions déjà planifiées.
- **Planifier des réunions** : sous « Ajouter une activité », pour le type « Réunion », le staff d'unité touche, d'un mois à l'autre à partir de celui que montre le calendrier, les jours des réunions ; elles sont créées ensemble, aux mêmes heures et pour les mêmes sections.
- **Le texte dans Google Agenda** est aussi le nom de l'activité dans l'application. Il est proposé d'après l'activité (« Réunion 14-18 », « Weekend (sauf Rangers) », « Grand camp (Baladins et Meute) », « Souper Rangers ») et suit ses heures et ses sections tant que le staff d'unité ne l'a pas écrit lui-même ; un texte écrit à la main reste tel quel, et un bouton remet celui qui est proposé. Une activité d'un autre type n'a que le texte qu'on lui donne (`app/lib/ui/schedule/schedule_texts.dart`).
- **Les CU** ajoutés dans le module CU s'y affichent à leur date, sous « Pour les staffs, CU », comme dans Google Agenda (voir [Conseils d'Unité](#conseils-dunité)) ; ceux que l'agenda contient, écrits à la main, y viennent avec le reste.
- **Synchronisé avec Google Agenda**, dans les deux sens et sans rien demander : ce qui est planifié, modifié ou supprimé ici part aussitôt dans l'agenda des réunions (voir [Réunions](#réunions)), et ce qui est ajouté, modifié ou supprimé dans l'agenda l'est aussi ici. L'application lit l'agenda à chaque ouverture de la page, toutes les cinq minutes, et dès qu'il est relié ou choisi : tout ce qu'il contient, des premières années jusqu'à la fin de l'année scoute suivante, ou de la dernière qu'un administrateur a ajoutée.
- **Un événement ajouté dans l'agenda** devient une activité sous son titre, qui dit le type (« Réunion… », « Souper… », « Veillée de Noël », « WE » ou « weekend », « camp », autre chose sinon) et les sections : celles des animés qu'il nomme, par leur nom ou par celui de leur branche (« baladins », « meute », « troupe », « pionniers »), sans celles nommées après « sauf », toutes s'il n'en nomme aucune. Le staff d'unité corrige ce qui doit l'être : ses corrections restent, même quand le titre change dans l'agenda. Un événement garde sa description et ses rappels.
- **Modifiée des deux côtés**, une activité est comme l'application l'a. Si Google ne répond pas, la page le dit au staff d'unité, et le changement part à la synchronisation suivante. Une réunion planifiée ici alors que l'agenda en a déjà une le même jour y est deux fois : l'application ne les rapproche pas.
- **Changer d'agenda** dans **Connexions** retire du calendrier les activités venues de l'ancien, où elles restent ; celles planifiées ici et à venir vont dans le nouveau. Deux serveurs (qa et prod) ne peuvent pas partager un agenda : une suppression faite en qa y supprimerait les vraies réunions. Celui de qa doit être un agenda de test.
- **Le brouillon des années suivantes** : une fois qu'un administrateur a choisi un **agenda brouillon** dans **Connexions**, sous « Agenda des réunions » (un autre calendrier du même compte Google), ce que le staff d'unité planifie pour une année scoute suivante est un brouillon. Il va dans l'agenda brouillon, pas dans celui des réunions ; dans l'application, seuls le staff d'unité et les administrateurs le voient, marqué « Brouillon », et les Explos ne le proposent pas. L'agenda brouillon est synchronisé comme l'autre, dans les deux sens : un événement qu'on y ajoute à la main est un brouillon, quelle que soit son année.
- **Publier** : sur la page de l'année, le staff d'unité publie le brouillon. Ses activités deviennent visibles par tous les membres et leurs événements passent de l'agenda brouillon à celui des réunions, déplacés par Google avec leur description et leurs rappels ; un événement que Google refuse de déplacer est recréé dans l'agenda des réunions et supprimé du brouillon. Ce qui est planifié ensuite pour cette année est publié directement. Une année qui commence sans avoir été publiée garde ses brouillons jusqu'à ce qu'on les publie ; ce qu'on y planifie alors ne l'est plus. Un événement déplacé à la main d'un agenda à l'autre, dans Google, reste la même activité, publiée ou remise en brouillon.
- Sans agenda brouillon, rien n'est en brouillon : l'année suivante se planifie comme l'année en cours. Si un administrateur y renonce (« Aucun »), les brouillons venus de cet agenda quittent le calendrier et y restent ; ceux planifiés ici restent des brouillons, à publier ou à envoyer dans un autre agenda brouillon. L'agenda brouillon ne reçoit pas les CU, qui vont toujours dans l'agenda des réunions.
- Un compte relié quand l'application ne faisait que lire l'agenda n'y écrit rien, et le calendrier suit seulement ce qui change dans l'agenda : **Connexions** et la page du calendrier le disent, et un administrateur relie à nouveau le compte, à qui Google demande alors le droit d'écrire. Sans agenda relié, le calendrier se planifie quand même ; l'agenda relié plus tard reçoit ce qui a été planifié.
- **La pastille « Explo »** marque, dans la liste de l'année comme dans le calendrier du mois, une activité où au moins un pionnier vient en explo dans une section (voir [Explos π](#explos-π)). Les animateurs, la Route, le staff d'unité et les administrateurs la voient ; un animé ne la voit pas.
- **Une réunion s'ouvre** d'un toucher, pour les mêmes, sur sa page : ses heures, ses sections, puis les pionniers qui y viennent en explo, section par section, ceux qui viennent dans les sections du membre en premier. Un souper, la Veillée de Noël et une autre activité s'ouvrent de même. Dans le calendrier du mois, le staff d'unité y arrive par « Ouvrir », à côté de « Modifier » et « Supprimer ».
- **Ce que chaque section prépare d'une réunion** est sur cette page, pour ses animateurs, le staff d'unité et les administrateurs ; les autres sections ne le voient pas. Qui prépare pour plusieurs sections, comme le staff d'unité, en lit une à la fois : une pastille par section, la sienne d'abord. La section y choisit ses **animateurs en charge** de la réunion, parmi ses animateurs (à ne pas confondre avec l'animateur responsable de la section, que Desk donne), et y ajoute ses **activités**, heure par heure, avec le formulaire des [Camps](#camps) : titre, heures, lieu, responsables, description, matériel et le PASS (méthode scoute, ambition éducative, valeurs scoutes). Si le staff d'unité déplace la réunion, ses activités la suivent. Si la réunion quitte le Calendrier, ce qui y était préparé reste, comme un camp d'un jour de la section dans le module Camps ; une réunion où rien n'était prévu ne laisse rien.
- **Un weekend ou un grand camp s'ouvre dans le module Camps**, sur le camp de la section : celui d'une section que le membre anime, ou auquel il participe ; avec plusieurs sections (le staff d'unité, ou un animateur de deux sections), l'application demande laquelle. Le camp d'une section est créé la première fois qu'un de ses animateurs l'ouvre (voir [Camps](#camps)). Un membre qui n'a aucun camp à y ouvrir touche sans effet.

## Conseils d'Unité

Dans le module **CU**, un Conseil d'Unité est une date : son ordre du jour avant, ses rapports après. Les animateurs, la Route et le staff d'unité lisent tout ; le staff d'unité et les administrateurs écrivent.

- **Les dates** viennent de l'agenda des réunions (voir [Réunions](#réunions)) : tout événement dont le titre contient le mot « CU » ou « Conseil d'unité », avec ses heures et son lieu, lu à chaque fois et sans copie. Le staff d'unité en ajoute aussi dans l'application ; un CU ajouté s'affiche dans le Calendrier et parmi les réunions, dans les Tâches et les Locaux, et va dans l'agenda des réunions sous « Pour les staffs, CU », avec ses heures et son lieu ; il y suit ce que le staff d'unité en change ici, et le quitte quand il est supprimé. Ajouté un jour où l'agenda en a déjà un, écrit à la main, il ne compte qu'une fois dans l'application, mais l'agenda a alors les deux.
- **L'ordre du jour** est un texte mis en page, avec l'éditeur des descriptions de tâches. Il reste un brouillon, que voient le staff d'unité et les administrateurs, jusqu'à ce que l'un d'eux le publie. Il est gardé par date : si le CU est déplacé dans Google Agenda, l'ancienne date reste dans la liste, et « Changer la date » y emporte l'ordre du jour et les documents vers la nouvelle.
- **Les rapports** sont des PDF de 10 Mo au plus, un ou plusieurs par CU, chacun avec un titre. L'application propose la date qu'elle lit dans le nom du fichier, sinon dans son texte (`app/lib/core/cu_pdf.dart`), sinon celle du dernier CU ; qui importe la vérifie. L'année scoute vient de la date : les archives d'avant l'application s'importent aussi, sans ajouter leur année dans **Membres**.
- Ils vont dans le Google Drive relié, sous « CU », puis l'année scoute (« 2026-2027 »), sous un nom qui commence par la date. Sans Drive relié, rien ne s'importe. L'application n'y voit que les fichiers qu'elle y a mis : un PDF déposé à la main dans ce dossier n'apparaît pas dans le module. Un rapport supprimé va à la corbeille du Drive.
- **La recherche** trouve les rapports et les ordres du jour qui contiennent tous les mots tapés, ou des mots qui commencent ainsi, sans tenir compte des accents ni des majuscules. L'appareil lit le texte du PDF en l'important, et le serveur l'indexe (FTS5 de SQLite, `server/cu.js`). Un PDF scanné n'a pas de texte : il est marqué « Texte non lu », et ne se trouve que par son titre.
- L'application affiche les vingt premières pages d'un rapport ; il se télécharge en entier.

## Camps

Dans le module **Camps**, un camp a un nom, un lieu, une adresse complète, un premier et un dernier jour (deux mois au plus) et une ou plusieurs sections qui l'organisent. Les animateurs de ces sections le lisent et le planifient ensemble, le staff d'unité et les administrateurs aussi. Les autres ne le voient que s'ils y participent. Un animateur crée un camp pour une de ses sections au moins.

- **Une année scoute à la fois**, comme le [Calendrier](#calendrier) : un camp est de l'année scoute de son premier jour, du 1ᵉʳ septembre au 31 août, et un grand camp d'août est donc de l'année qui se termine. La page s'ouvre sur l'année en cours, avec les camps en cours et à venir puis les camps passés, le plus récent d'abord ; des flèches mènent aux autres années, et « Année en cours » en revient. Les années proposées sont celle en cours et celles où le membre a un camp, ou un weekend ou un grand camp du Calendrier à préparer ; tant qu'il n'y en a qu'une, la page ne la nomme pas.
- **Le planning** va jour par jour : une activité a un titre, une heure de début, une heure de fin si on veut (avant celle du début, l'activité finit après minuit), un lieu, une description mise en page, du matériel et des responsables, choisis parmi les animateurs des sections du camp dans l'année scoute en cours. Un responsable qui quitte ces sections le reste pour les activités qu'il avait déjà.
- **Un repas** s'ajoute en trois touches, à un jour du camp ou à une journée type : petit déjeuner, dîner, goûter ou souper, à ses heures habituelles (`app/lib/ui/camps/camp_meal.dart`), qu'on peut changer, avec son menu si on veut. C'est ensuite une activité comme les autres, le menu dans sa description.
- **Le PASS** (Plan d'Animation de Section Scoute, [tel que Les Scouts le décrivent](https://www.lesscouts.be/fr/site-equipes-d-unite/etre-garant-du-scoutisme/pass)) relie le planning à la pédagogie de la fédération. Chaque activité, d'un jour ou d'une journée type, se relie si on veut à un élément de la méthode scoute (8), et à un objectif de l'ambition éducative (7), un de chaque au plus, « le choix le plus évident » comme dit la brochure, et à autant de valeurs scoutes (18) qu'on veut ; les mots sont ceux des étiquettes de « Créez votre PASS » (septembre 2024), dans `server/camps.js` et `app/lib/ui/camps/camp_pass.dart`. La page du camp dit, pour chacun des trois, combien sont mis en œuvre par les activités de ses jours, combien de fois, et lesquels manquent encore. Les organisateurs y écrivent aussi leurs intentions, un texte mis en page : ce qu'ils souhaitent pour leurs scouts d'ici la fin du camp. La page du camp et le formulaire d'une activité ouvrent les pages de la fédération sur le PASS et sur [sa pédagogie](https://www.lesscouts.be/fr/le-scoutisme/la-federation-les-scouts/notre-pedagogie). Le PASS est celui des organisateurs : les participants n'en voient rien.
- **L'adresse** du camp s'ouvre dans Google Maps, sur iPhone aussi : le lien est fait par l'application à partir du texte tapé (`app/lib/ui/map_button.dart`), rien n'est vérifié ni enregistré chez Google.
- **Le départ et le retour**, le premier et le dernier jour du camp, disent chacun comment on y va (les parents conduisent ou viennent rechercher sur place, le train ou le car), le lieu du rendez-vous, avec son lien Google Maps, l'heure et des précisions. Tout est facultatif ; un trajet vidé redevient « pas encore défini ». Les participants le lisent dès qu'il est enregistré, sans le publier.
- **Les participants** se choisissent parmi tous les membres de l'unité dans l'année scoute en cours, animés et animateurs de toutes les sections, un par un, par sizaine ou patrouille ou par section entière (`app/lib/ui/members_field.dart`, le même choix que pour les débiteurs d'une recette). Il part de la section qui organise ou, pour le staff d'unité, des animateurs de toutes les sections. Un participant qui n'est plus membre l'année suivante reste dans la liste du camp.
- **Ce que voit un participant**, si un compte est relié à sa fiche : le nom, le lieu, l'adresse, les dates et les sections du camp, le départ et le retour, et le titre et les heures des activités publiées. Le serveur ne lui envoie ni le lieu, ni la description, ni le matériel, ni les responsables d'une activité, ni la liste des participants, ni rien du PASS.
- **Publier** : aucune activité ne l'est par défaut, pas même une copie d'une journée type. Un organisateur publie une activité (l'œil à côté d'elle), une journée ou tout le programme, et les retire de même. Une activité publiée puis modifiée reste publiée.
- **Une journée type** est un horaire qui porte un nom, propre au camp (« Journée normale », « Hike »). Elle s'applique aux jours choisis : ses activités s'y ajoutent, ou y remplacent celles du jour. Ce sont des copies : chaque jour se modifie ensuite sans changer la journée type, et supprimer la journée type laisse les jours comme ils sont.
- **Changer les dates** : quand le premier jour change, le dernier suit, et l'application propose de déplacer les activités avec lui ; sinon chacune reste à sa date. Le serveur refuse des dates qui laisseraient une activité hors du camp.
- **Les weekends et les grands camps du Calendrier** sont des camps du module, un par section : tant qu'il n'est pas terminé, celui qu'une section du membre n'a pas encore préparé s'affiche parmi les camps à venir, marqué « Dans le Calendrier, pas encore préparé ». Le toucher crée le camp de la section, sous le nom que l'activité a dans le Calendrier et à ses dates, puis l'ouvre ; le staff d'unité choisit d'abord pour quelle section. On y arrive aussi depuis le [Calendrier](#calendrier), en touchant le weekend ou le camp. Les animateurs le renomment, lui donnent un lieu et y ajoutent d'autres sections, pour un camp commun.
- **Ses dates sont celles du Calendrier** : le formulaire du camp ne les propose pas, et le staff d'unité les change dans le Calendrier. Le camp suit alors : le planning se déplace avec le premier jour, et ce qui tomberait après le dernier jour d'un camp raccourci va sur ce dernier jour. Si l'activité quitte le Calendrier, le camp reste, avec tout son planning, et ses organisateurs en changent alors les dates.
- La page d'un tel camp nomme les pionniers qui y viennent en explo dans ses sections.
- Supprimer un camp supprime son planning, ses trajets et ses journées types. Tout est dans la base (`server/camps.js`), rien dans le Drive ni dans Google Agenda.

## Formations

Le module **Formations** suit le [parcours de formation](https://www.lesscouts.be/fr/site-animateurs/formation/le-parcours-de-formation) des animateurs et [celui des équipes d'unité](https://www.lesscouts.be/fr/site-equipes-d-unite/se-former), tels que Les Scouts les décrivent. Il liste, section par section, les animateurs de l'année scoute en cours, la Route et le staff d'unité compris, chacun avec les parties de son parcours : faites, elles prennent leur couleur. Chacun est montré avec son totem et, dans une meute, son totem louveteau. L'animateur responsable vient en premier dans sa section, comme l'animateur d'unité dans le staff d'unité. Le parcours de celui qui regarde vient en premier.

- **Chercher** se fait par nom, prénom, totem ou totem louveteau. **T1**, **T2** et **T3** gardent ceux qui ont suivi chacune des formations choisies ; un pi-days ou une équivalence au brevet compte pour le T1, une formation à venir ne compte pas encore. La recherche et les formations choisies se combinent.
- **Le parcours d'un animateur** est un T1, un T2, un T3, deux TU (temps d'unité) et un camp de 10 jours au moins, ou deux camps de 6 à 9 jours. Il commence aussi par le pi-days d'un pionnier de dernière année, ou par une équivalence au brevet, qui mène droit au T2. L'application dit ce qui reste à faire.
- **Une étape** a une date : le premier jour de la formation ou du camp. Notée à une date à venir, elle est « prévue », et ne compte qu'une fois ce jour arrivé. Un camp a un nombre de jours, 6 au moins. Le début du parcours, le T2, le T3, la journée Bon to go, le brevet et les bûchettes se notent une seule fois ; un TU, un camp, une JANU, un relais ou une autre formation, autant de fois qu'on en a suivi.
- **Le brevet d'animateur** demande un parcours terminé dans les 3 ans qui suivent le T1 ou le pi-days : l'application donne l'échéance, puis dit qu'elle est dépassée. **Les bûchettes** se reçoivent à la fin du parcours, quel que soit le temps qu'il a pris. Le jour où on les reçoit se note comme une étape.
- **Le parcours du staff d'unité** est une journée Bon to go, une JANU, quatre relais et, en plus, une seconde JANU ou deux autres relais. Il mène aux bûchettes, sans brevet ni délai. Qui est à la fois du staff d'unité et animateur d'une section a les deux parcours. Un membre du staff d'unité qui a été animateur note aussi les étapes du parcours qu'il a suivi alors (T1, T2, T3…) : dès la première, ce parcours s'affiche au-dessus de l'autre, et y reste.
- **Les autres formations** (Scoutopia, JANIM, ForInter, secourisme…) se notent sous leur nom, à côté du parcours.
- **Qui note** : chaque animateur ses propres étapes, le staff d'unité et les administrateurs celles de tous. Les animateurs des pionniers et le staff d'unité notent le pi-days d'un pionnier, et rien d'autre pour lui ; devenu animateur, il commence son parcours avec ce pi-days.
- **Qui voit** : les animateurs, la Route, le staff d'unité et les administrateurs voient le parcours de chacun.
- Tout est dans la base (`server/trainings.js`). Les étapes d'un membre sont effacées avec lui, quand Desk ne l'inscrit plus dans aucune année.

## Explos π

Une explo est un stage d'un pionnier dans une section plus jeune, pour apprendre à animer. Le module **Explos π** liste les pionniers de l'année scoute en cours, poste par poste, chacun avec son totem, son année chez les pionniers et, en pastilles, les sections qui accueillent (celles des baladins, des louveteaux et des éclaireurs), rien d'autre : une section prend la couleur de sa branche une fois explorée, et se teinte tant qu'une explo y est prévue. Les pionniers se cherchent par leur nom ou leur totem. Toucher un pionnier ouvre ses explos : ce qui lui reste à explorer, puis chaque explo avec ses activités et le retour de la section.

- **Une explo** est un pionnier dans une section pendant une année scoute, à une ou plusieurs réunions, weekends ou camps que le **Calendrier** a pour cette section ; ses soupers, la veillée de Noël et ses autres activités ne se proposent pas. Les activités d'une même année auxquelles un pionnier va dans une section font une seule explo, avec un seul retour. Un pionnier n'est à une activité que dans une seule section.
- **Planifier** part du calendrier : ceux qui planifient ont, au-dessus des pionniers, le mois en grille puis en liste, avec ses réunions, ses weekends et ses camps, pleins quand des pionniers y sont en explo ; la liste dit qui s'y trouve, chaque section dans une pastille à la couleur de sa branche. Toucher une activité, dont la barre dit « Planifier », ouvre ses sections ; une section choisie, ses pionniers se cochent, puis ceux d'une autre section, et le tout s'enregistre ensemble. Un pionnier coché pour une autre section quitte la première ; décoché, il n'y va plus, et une explo qui n'a plus d'activité disparaît. Les activités passées, depuis le début de l'année scoute précédente, servent à noter une explo déjà faite.
- **Les pionniers à envoyer** se cherchent par leur nom ou leur totem, chacun avec son année (1re ou 2e) et les sections qu'il a déjà explorées ou va explorer. Viennent d'abord ceux qui sont déjà envoyés dans la section à cette activité, puis ceux qui n'ont pas d'explo dans sa branche, puis ceux qui n'en ont pas dans la section ; ceux qu'une autre section accueille à cette activité ferment la liste.
- **L'objectif** est de passer dans chaque branche, puis dans chaque section. Une explo compte une fois sa dernière activité passée : jusque-là elle est « prévue ». La page d'un pionnier dit ce qui reste : les branches d'abord, puis les sections. Les explos de l'année précédente comptent toujours, un pionnier l'étant deux ans.
- **L'explo suit le Calendrier** : une activité que le staff d'unité déplace est déplacée dans l'explo ; une activité annulée avant son jour la quitte, et une explo qui n'en a plus est « à replanifier » : elle reprend la prochaine activité où le pionnier est envoyé dans sa section, ou se retire. Une réunion dont le staff d'unité fait autre chose reste dans l'explo qui l'a déjà. Une activité passée qui quitte le Calendrier (supprimée, ou partie avec un autre Google Agenda) reste dans l'explo telle qu'elle était.
- **Le retour** : dès la première activité de l'explo, les animateurs de la section qui accueille écrivent comment elle s'est passée, et le modifient ou le retirent ensuite. Ils le lisent, avec les animateurs des pionniers, le staff d'unité et les administrateurs ; les autres voient seulement qu'il est écrit. Tant que le retour est là, l'explo garde sa dernière activité. Les sections que le membre anime viennent en premier sur la page : les pionniers qu'elles attendent, et ceux pour qui le retour reste à écrire.
- **Qui planifie** : les animateurs des pionniers pour leurs pionniers, le staff d'unité et les administrateurs pour tous.
- **Qui voit** : les animateurs, la Route, le staff d'unité et les administrateurs.
- **Dans le Calendrier**, une pastille « Explo » marque les activités où un pionnier est envoyé, et une réunion s'ouvre sur ceux qui y viennent (voir [Calendrier](#calendrier)) ; le camp qu'une section prépare d'un weekend ou d'un grand camp les nomme aussi.
- **Notifications** : la section qui accueille est prévenue quand un pionnier y est attendu, quand les activités à venir de l'explo changent et quand elle est annulée ; les animateurs des pionniers, quand la section écrit son retour.
- Tout est dans la base (`server/explos.js`). Les explos d'un pionnier sont effacées avec lui, quand Desk ne l'inscrit plus dans aucune année.

## Notifications

Une cloche, en haut des pages, ouvre la liste : tout y arrive, sans réglage (`server/notifications.js`). Une notification n'y reste que tant que ce qu'elle dit tient, et 90 jours au plus : une demande, tant qu'elle reste à traiter ; une information, tant que ce dont elle parle existe et n'est pas passé. Elle porte deux pastilles, dont les couleurs marquent aussi les notifications dans la liste :

- **rouge**, en haut : les nouvelles, que le membre n'a pas lues. Ouvrir la liste les marque comme lues ;
- **bleue**, en bas : celles qui restent à traiter, lues ou non ; la liste les met en premier. Rien n'est à cocher sur celles-là : une demande est traitée quand ce qu'elle demande est fait dans l'application, par n'importe qui, ou n'a plus lieu d'être ; elle quitte alors la liste de tous ceux qui l'ont reçue. De plusieurs rappels de la même chose, seul le dernier y est.

| À traiter | Jusqu'à ce que |
| --- | --- |
| Tour à faire, tour en retard | le tour soit coché, déplacé, supprimé ou confié à une autre section |
| Tour proposé en échange | une section le reprenne, l'offre soit retirée ou le tour passé |
| Réservation à approuver | quelqu'un y réponde, ou qu'elle soit annulée ou passée |
| Argent à payer | le membre ne doive plus rien à la section |
| Facture à payer | toutes les factures annoncées soient payées |
| Ventes à valider | toutes les ventes de la section, payées ou à crédit, soient dans la Compta |
| Sauvegarde ou compte Google en panne | une copie soit faite, ou le compte lié à nouveau |

Les autres notifications informent seulement : elles ne comptent que dans la rouge. Elles quittent aussi la liste d'elles-mêmes, pour tous ceux qui les ont reçues, et de plusieurs sur la même chose, seule la dernière y est (`news`, dans `server/notifications.js`) :

| Information | Jusqu'à ce que |
| --- | --- |
| Changement dans les tours | le tour soit coché, passé, ou qu'un changement plus récent la remplace ; un tour supprimé ou confié à une autre section s'annonce jusqu'à ses jours |
| Échange accepté | le tour soit coché, supprimé ou passé |
| Réponse à une réservation | la réservation soit passée, ou qu'une autre réponse ou son rappel la remplace |
| Local réservé par une autre section | la réservation soit annulée ou passée |
| Réservation du lendemain | la réservation soit annulée ou passée |
| Ordre du jour du CU | il soit dépublié, ou le CU supprimé ou passé |
| Nouveau rapport de CU | les documents annoncés soient tous supprimés |
| Pionnier en explo dans ta section | l'explo soit supprimée, que ses activités soient passées, ou qu'un changement plus récent la remplace ; une explo annulée s'annonce jusqu'au dernier jour qu'elle avait |
| Retour sur une explo | le retour soit effacé, ou l'explo supprimée |
| Dépense remboursée | le remboursement soit repris, ou la dépense supprimée |
| Nouveau compte | le compte soit supprimé ; pour un compte lié à aucun membre, qu'il le soit |

Une notification dont le type ne concerne plus le membre (il n'est plus animateur, comptable ou administrateur) quitte aussi sa liste.

Une information se range aussi à la main : la coche à droite de sa carte, ou la carte glissée sur le côté, la marque comme **traitée** ; « Tout marquer comme traité » le fait pour toutes. Elle quitte alors la liste de ce membre seulement, et « Annuler », dans le bandeau qui suit, l'y remet. Une demande n'a ni coche ni glissement : sa carte dit ce qu'elle attend (« Jusqu'à ce que le tour soit coché »).

Dans **Mon compte**, le membre choisit d'afficher les notifications sur l'appareil qu'il utilise (« Notifications sur cet appareil », avec une notification d'essai) et, pour tous ses appareils, lesquelles : un interrupteur par type, sous « Détails », tous activés au départ. Seuls les types qui le concernent y figurent. Personne n'est prévenu de ce qu'il fait lui-même. Les heures sont celles de Belgique.

| Notification | À qui | Quand |
| --- | --- | --- |
| Tour à faire | la section | la veille à 18 h et chaque jour où le tour peut se faire à 8 h, tant qu'il n'est pas coché |
| Tour en retard | la section, puis le staff d'unité | le lendemain à 8 h ; trois jours après la fin du tour pour le staff. Un tour fini depuis plus d'une semaine n'est plus annoncé |
| Changement dans les tours | la section | quand des tours sont planifiés, déplacés, confiés à une autre section ou supprimés, ou que leurs heures changent : une demi-heure après le dernier changement de la tâche |
| Tour proposé en échange | les sections choisies | quand une section leur propose un de ses tours |
| Échange accepté | la section qui proposait | quand une autre reprend le tour, avec le nom de qui a accepté |
| Réservation à approuver | le staff d'unité et les administrateurs | à la demande |
| Réponse à une réservation | la section | quand elle est acceptée, refusée ou annulée |
| Local réservé par une autre section | les autres sections | quand la réservation est confirmée, d'office ou une fois approuvée |
| Réservation du lendemain | la section | la veille à 18 h |
| Ordre du jour du CU | les animateurs, la Route et le staff d'unité | quand il est publié, pour un CU à venir |
| Nouveau rapport de CU | les animateurs, la Route et le staff d'unité | une demi-heure après le dernier import, pour les CU de l'année scoute en cours |
| Pionnier en explo dans ta section | la section qui accueille | quand une explo y est planifiée, que ses activités à venir changent ou qu'elle est annulée |
| Retour sur une explo | les animateurs des pionniers | quand la section qui a accueilli le pionnier écrit son retour |
| Argent à payer | le membre | le lendemain de l'encodage à 8 h, puis toutes les deux semaines jusqu'au paiement |
| Dépense remboursée | le membre | quand un comptable la note remboursée ou la lie à l'extrait de compte |
| Facture à payer | les comptables de la section | trois jours avant l'échéance, puis une fois dépassée |
| Ventes à valider | les comptables de la section | le lundi à 8 h |
| Sauvegarde ou compte Google en panne | les administrateurs | après deux jours, puis chaque semaine |
| Nouveau compte | les administrateurs | quand une personne invitée a créé le sien |

« Argent à payer » compte, par section et sur toutes les années scoutes, les recettes que le membre doit encore, moins les dépenses que la section doit encore lui rembourser. Elle ouvre **Ce que je dois** (Mon compte), qui donne le détail et le QR code de paiement vers le compte par défaut de la section. La notification sur l'appareil ne dit pas le montant. Seul un membre lié à un compte la reçoit : les parents gardent l'e-mail récapitulatif du comptable.

### Sur les appareils

Dans un navigateur, les notifications passent par le Web Push (`server/push.js`, sans compte ni service tiers à configurer) : le navigateur s'abonne auprès de son propre service (Google pour Chrome, Mozilla pour Firefox, Apple pour Safari), le serveur y poste un message chiffré pour ce navigateur seul, et `app/web/sw.js` l'affiche, application fermée. La paire de clés par laquelle ces services reconnaissent le serveur est créée au premier usage et gardée dans la base.

- **Android, ordinateur** : dans le navigateur, ou dans la webapp installée.
- **iPhone, iPad** : seulement dans la webapp ajoutée à l'écran d'accueil (Partager › Sur l'écran d'accueil), iOS 16.4 au moins ; l'application le dit dans Safari.
- **Application Android** : par Firebase Cloud Messaging (voir [Builds Android](#builds-android)), une fois l'APK construit avec le projet Firebase et le serveur muni de `FIREBASE_ACCOUNT` ; jusque-là, l'interrupteur n'y apparaît pas. Une notification touchée ouvre la page dont elle parle ; reçue application ouverte, elle s'affiche en bas de l'écran.
- **Application iOS** : seulement la cloche (il faudrait le service d'Apple).
- Le serveur regarde toutes les 5 minutes ce qui est à annoncer, et à son démarrage : un serveur arrêté à l'heure dite (qa s'endort sans visite) annonce à son réveil ce qui vaut encore pour le jour même.
- Un abonnement que son service ne connaît plus (navigateur désinstallé, notifications retirées) est oublié au premier envoi. Se déconnecter désabonne l'appareil.

## Architecture

```
app/       application Flutter : web, Android et iOS
server/    serveur Node.js : comptes, invitations, connexion Google (aucune dépendance npm)
test/      tests du serveur ; test/acceptance : tests de recette, contre l'environnement déployé
scripts/   mise en place de Fly, icônes de qa, mot de passe oublié
```

| | |
| --- | --- |
| Application | Flutter. Pages et adresses dans `app/lib/ui/router.dart` (go_router). La session est gardée sur l'appareil (shared_preferences). |
| Apparence | Clair ou sombre comme l'appareil, sauf si le membre choisit dans **Mon compte** ; ce choix reste sur l'appareil, et `app/web/theme.js` l'applique à la page de chargement. Thème dans `app/lib/ui/theme.dart`, icônes dans `app/lib/ui/icons.dart`. Polices Barlow (OFL) et signes au trait Phosphor (MIT) dans `app/assets/fonts/` ; icônes en couleurs dessinées pour 99e Admin ; les icônes de qa portent un bandeau « TEST » (`app/web/test/`, `app/android/app/src/qa/`), dessiné par `scripts/test-icons.sh` à relancer quand une icône change ; écussons des modules dans `app/assets/modules/` et icônes de la barre dans `app/assets/bar/`, dessinés pour 99e Admin ; le scout de **Mon compte** porte la chemise de la branche du membre relié au compte, la plus âgée s'il est dans plusieurs sections (staff d'unité, Route, pionniers, éclaireurs, louveteaux, baladins), avec la bande Belgique et, sauf au staff d'unité, l'insigne de sa section sur la poche, ou le t-shirt turquoise de la Route au logo des Scouts (`account_<branche>.svg`), et la chemise de `account.svg` pour un compte relié à aucun membre ; celui des Ventes montre la couverture du calendrier de l'année, à redessiner quand elle change ; logos des branches du [modèle de site d'unité des Scouts](https://github.com/lesscouts/template-unite/tree/main/images/logos) (MIT) dans `app/assets/logos/`. |
| Serveur | Node.js ≥ 22.13 : `node:http`, SQLite par `node:sqlite`, scrypt. Il sert aussi l'application web compilée. |
| Authentification | Mot de passe (8 caractères au moins, pas un [mot de passe courant](#mots-de-passe-courants)) ou Google (ID token vérifié par le serveur) ; session de 90 jours après sa dernière utilisation. |
| Hors ligne | L'application garde sur l'appareil les réponses du serveur et les saisies en attente (`app/lib/data/device_store.dart` : son dossier sur un téléphone, IndexedDB dans un navigateur ; `app/lib/data/outbox.dart`). Les fichiers de la webapp sont gardés par son service worker (`app/web/sw.js`). Une saisie part sous une clé (`Idempotency-Key`) : renvoyée, le serveur ne la fait qu'une fois. |
| Base de données | Un fichier SQLite (`/data/admin-scouts.db` sur Fly, sur un volume), migré par `MIGRATIONS` dans `server/db.js`. |

## Lancer en local

Il faut Node.js ≥ 22.13 et Flutter 3.50 (ou seulement Docker, voir plus bas).

```sh
cd app && flutter build web --wasm --no-web-resources-cdn && cd ..
scripts/ocr-files.sh          # la lecture des tickets et l'affichage des PDF dans le navigateur (npm)
npm start                     # http://localhost:3000, données dans ./data
```

`scripts/ocr-files.sh` copie Tesseract.js et pdf.js (`ocr/package-lock.json`) dans `app/build/web/ocr` : la page ne charge aucun script d'un CDN. L'image Docker le fait d'elle-même.

Le premier compte créé devient administrateur. Avec le rechargement à chaud :

```sh
npm run dev
cd app && flutter run -d chrome --dart-define=SERVER_URL=http://localhost:3000
```

Tests :

```sh
npm test                                  # serveur
cd app && flutter analyze && flutter test # application
```

### Avec Docker

```sh
docker compose up -d --build
```

Données dans le volume `admin-scouts-data` ; les e-mails restent dans le [Mailpit](https://mailpit.axllent.org) lancé à côté (`http://localhost:8025`).

### Sur un téléphone

```sh
cd app
flutter run --flavor qa --dart-define=SERVER_URL=https://99eme-admin-test.fly.dev
flutter build apk --release --flavor prod --dart-define=SERVER_URL=https://99eme-admin.fly.dev
flutter build ipa --dart-define=SERVER_URL=https://99eme-admin.fly.dev   # iOS, sur un Mac
```

Android a deux saveurs, qui s'installent côte à côte : `qa` (`be.scouts99eme.admin.qa`) et `prod` (`be.scouts99eme.admin`). Un build release est signé avec la clé de debug locale, sauf si `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` et `ANDROID_KEY_PASSWORD` sont définis.

Un build mobile doit définir `SERVER_URL` (le web parle au serveur qui le sert). Le HTTP simple n'est accepté que vers le réseau local.

### Derrière HTTPS

Placez le serveur derrière un reverse proxy (Caddy, Traefik, nginx) et mettez `TRUST_PROXY=true`. Exemple de `Caddyfile` :

```
admin.example.be {
  reverse_proxy localhost:3000
}
```

## Configuration du serveur

| Variable | Défaut | Rôle |
| --- | --- | --- |
| `PORT` | `3000` | |
| `HOST` | `0.0.0.0` | |
| `DATA_DIR` | `./data` | Dossier de la base SQLite |
| `DB_FILE` | `$DATA_DIR/admin-scouts.db` | |
| `WEB_DIR` | `app/build/web` | Application web compilée à servir |
| `TRUST_PROXY` | `false` | Derrière un proxy HTTPS : l'adresse du client est la dernière entrée de `X-Forwarded-For`, et les réponses portent HSTS |
| `CLIENT_IP_HEADER` | _(aucun)_ | En-tête du proxy qui donne l'adresse du client (`Fly-Client-IP` sur Fly), seulement derrière un proxy qui l'écrase |
| `SESSION_DAYS` | `90` | Jours de validité d'une session après sa dernière utilisation |
| `GOOGLE_CLIENT_ID` | _(aucun)_ | Client OAuth web ; active la connexion avec Google |
| `GOOGLE_CLIENT_SECRET` | _(aucun)_ | Son secret ; sans lui, pas de bouton Google sur le web, ni de Drive, ni d'agenda. Secret Fly |
| `GOOGLE_API_KEY` | _(aucun)_ | Clé d'API du même projet, pour choisir le dossier du Drive. Secret Fly |
| `DRIVE_FOLDER` | `99e Admin` | Dossier que l'application crée dans le Drive relié (« 99e Admin Test » en qa). Un Drive déjà relié garde son dossier et le nom de celui-ci : renommez-le dans Google Drive |
| `BACKUP_KEY` | _(aucun)_ | Clé (32 octets en base64) qui chiffre la [sauvegarde](#sauvegarde) quotidienne de la base dans le Drive relié ; sans elle, pas de sauvegarde. Secret Fly, en prod seulement |
| `ROOMS_CALENDAR` | `99e Admin – Locaux` | Agenda que l'application crée pour les locaux dans le compte Google relié (« 99e Admin Test - Locaux » en qa). Un agenda déjà créé garde son nom : renommez-le dans Google Agenda, sans quoi l'application ne le retrouve pas si le compte est délié puis relié |
| `SETUP_CODE` | _(aucun)_ | Code exigé pour créer le premier compte. À définir sur tout serveur public |
| `TEST_ICONS` | `false` | Sert les icônes de la webapp avec un bandeau « TEST » (`true` en qa) |
| `REVISION` | _(aucun)_ | Commit du serveur, renvoyé par `/api/auth/status`. Mis par la CI, qui le compile aussi dans la webapp (`--dart-define=REVISION`) pour qu’elle sache quand le serveur en a une autre version |
| `SMTP_HOST` | _(aucun)_ | Serveur d'envoi des e-mails ; sans lui, aucun e-mail ne part |
| `SMTP_PORT` | `587` | TLS dès le départ sur `465`, STARTTLS sinon |
| `SMTP_USER`, `SMTP_PASSWORD` | _(aucun)_ | Identifiants SMTP, envoyés seulement sur une connexion chiffrée. Secrets Fly |
| `MAIL_FROM` | _(aucun)_ | Expéditeur (`99e Admin <compta@example.be>`) ; obligatoire avec `SMTP_HOST` |
| `MAIL_ONLY_TO` | _(aucun)_ | Seules adresses (`test@example.be`) ou domaines (`@example.be`) qui reçoivent des e-mails, séparés par des virgules : pour un serveur de test relié à un vrai serveur d'envoi |
| `APP_URL` | _(aucun)_ | Adresse de l'application (`https://admin.example.be`), pour le lien d'un mot de passe oublié ; sans elle, il n'est pas proposé |
| `FIREBASE_ACCOUNT` | _(aucun)_ | La clé JSON du compte de service qui envoie les notifications à l'application Android par Firebase (voir [Builds Android](#builds-android)) ; sans elle, seuls les navigateurs en reçoivent. Secret Fly |

## E-mails

Le serveur envoie en SMTP (`server/smtp.js`) et note chaque envoi dans la table `emails` (`server/mail.js`). Cinq e-mails existent : l'e-mail d'essai du mode admin, le lien pour un [mot de passe oublié](#mot-de-passe-oublié), l'invitation d'un animateur (plus bas), l'e-mail de cotisation (plus bas) et le récapitulatif qu'un comptable envoie à un tiers depuis l'onglet « Tiers » ou depuis sa page, après l'avoir lu et avoir coché ses destinataires : ce que le tiers doit encore à la section et ce qu'elle lui doit encore, l'un compensant l'autre. Ce récapitulatif tutoie un animateur, un membre de la Route ou du staff d'unité, et vouvoie les autres ; les e-mails qui ne vont qu'à eux les tutoient aussi. Les réponses à tous ces e-mails arrivent à l'adresse qui les envoie, `MAIL_FROM` (en prod, `admin@99eme.be`). Quand le solde est dû par le tiers et que la section a un compte bancaire dont le titulaire est connu, le récapitulatif porte un QR code de paiement de ce solde, que le serveur dessine lui-même (`server/qr.js`). Un serveur de test n'écrit jamais à un membre : son `SMTP_HOST` est un [Mailpit](https://mailpit.axllent.org), qui garde les e-mails au lieu de les remettre, ou il a `MAIL_ONLY_TO`.

L'**invitation** (`server/invite-email.js`) part quand un administrateur invite un animateur, à son adresse de Desk, au nom du staff d'unité, sans nommer l'administrateur. Son lien ouvre la création du compte, code déjà rempli, à l'adresse par laquelle l'administrateur est dans l'application. Il en invite aussi plusieurs à la fois : tous ceux qui n'ont ni compte ni invitation en cours, ou ceux d'une section. L'inviter à nouveau renvoie le même code tant qu'il est valable. Dans mode admin › **Utilisateurs**, « Invitations » liste celles qui n'ont pas encore ouvert de compte (une invitation utilisée n'y est plus : son compte est dans la liste des utilisateurs) et renvoie l'e-mail à qui n'a pas encore répondu, même après l'expiration : le même code est alors à nouveau valable au moins 14 jours. Sans serveur d'envoi, sans adresse, ou si l'e-mail ne part pas, l'administrateur transmet lui-même le code affiché ; une invitation « Sans membre » se transmet toujours ainsi. Un administrateur change son texte dans l'application, comme celui des cotisations.

L'**e-mail de cotisation** (`server/dues-email.js`) part du module Cotisations, un par membre dont la cotisation est générée et pas encore payée : aux parents d'un animé (contacts « Père » et « Mère » de Desk, ou son adresse à lui si aucun n'en a), au membre lui-même s'il est animateur, de la Route ou du staff d'unité. Il porte un QR code de paiement de la cotisation et un autre du montant solidaire de l'année, vers le compte bancaire par défaut du staff d'unité. Son **rappel** part de la même façon, aux mêmes adresses, avec un texte à lui. Le comptable les envoie à plusieurs membres à la fois, ou à un seul depuis sa ligne, après avoir lu l'e-mail : le premier tant qu'aucun n'est parti, un rappel ensuite. Chacun des deux a deux textes : l'un vouvoie les parents d'un animé, l'autre tutoie les animateurs, la Route et le staff d'unité. Un comptable du staff d'unité change ces quatre textes dans l'application ; leurs champs, comme `{prénom}`, y sont listés.

`docker compose up` lance ce Mailpit ; avec `npm start` :

```sh
docker run --rm -p 127.0.0.1:1025:1025 -p 127.0.0.1:8025:8025 axllent/mailpit
SMTP_HOST=localhost SMTP_PORT=1025 MAIL_FROM="99e Admin <99e-admin@example.be>" APP_URL=http://localhost:3000 npm start
```

Les e-mails se lisent sur `http://localhost:8025` ; mode admin › **Connexions** en envoie un d'essai, sous « E-mails ».

**qa** envoie les siens à son propre Mailpit, l'application Fly `99eme-admin-mail` (`fly.mail.toml`), et les montre sur `https://admin-test-mail.99eme.be` et `https://99eme-admin-mail.fly.dev`, sous mot de passe. Trois choses l'empêchent d'écrire à un membre :

- son `SMTP_HOST` est dans `fly.qa.toml`, et `scripts/check-fly-configs.sh` (lancé par *Deliver*) refuse tout autre serveur d'envoi que ce Mailpit ;
- ce Mailpit ne remet aucun e-mail, et son port SMTP n'est joignable que par le réseau privé de Fly ;
- qa ne reçoit ni `SMTP_USER` ni `SMTP_PASSWORD` : ne définissez aucun secret `SMTP_*` sur l'application de qa.

Le Mailpit se met en place une fois (voir [Premier déploiement](#premier-déploiement)) ; aucun workflow ne le déploie. Pour passer à une autre version, changez l'image de `fly.mail.toml`, puis `flyctl deploy --config fly.mail.toml --ha=false`. Il garde les 500 derniers e-mails, jusqu'à son prochain redémarrage.

**prod** envoie de vrais e-mails, depuis la boîte `admin@99eme.be` chez OVH, qui héberge déjà le domaine et ses e-mails : `SMTP_HOST`, `SMTP_PORT` et `MAIL_FROM` sont dans `fly.prod.toml`. OVH limite une boîte à environ 200 e-mails par heure. Ses identifiants sont des secrets Fly, à définir avant de déployer (sans eux, aucun e-mail ne part), et à redéfinir quand le mot de passe de la boîte change :

```sh
fly secrets set --stage SMTP_USER=admin@99eme.be SMTP_PASSWORD=… -a 99eme-admin
```

`--stage` les applique au déploiement suivant ; sans lui, tout de suite.

## Mise en place avec le nouveau compte Google

Un compte Google dédié à l'application possède ses deux projets Google Cloud et son projet Firebase ; son adresse est le contact de `app/web/privacy.html`. La première fois :

1. Créez le compte Google, et faites-en le propriétaire de ce qui précède.
2. [Fly](#premier-déploiement) : les deux environnements et leurs secrets GitHub.
3. [Connexion avec Google](#connexion-avec-google) : les deux projets Google Cloud, puis `GOOGLE_CLIENT_ID` dans `fly.qa.toml` et `fly.prod.toml`, et `GOOGLE_CLIENT_SECRET` en secret Fly.
4. [Builds Android](#builds-android) : la clé de signature, le projet Firebase et ses secrets GitHub.

### Connexion avec Google

Facultative pour le serveur, attendue par les tests de recette. Un compte Google ne crée un compte qu'avec un code d'invitation ; il n'est pas lié d'office à un compte existant de même adresse, que son propriétaire lie depuis **Mon compte**.

Chaque environnement a son projet Google Cloud, pour séparer les utilisateurs de test : **99e Admin** (prod) et **99e Admin Test** (qa). Dans la [console Google Cloud](https://console.cloud.google.com/) (Google Auth Platform), dans chaque projet :

1. **Écran de consentement OAuth** : type d'utilisateur *Externe*, champs d'application `openid email profile` et, pour le Drive des tickets, des attestations, des images des articles et des rapports de CU, `…/auth/drive.file` (non sensible : l'application ne voit que les fichiers qu'elle crée) et, pour l'agenda des locaux, `…/auth/calendar.app.created` (l'application n'ouvre que les calendriers qu'elle crée ; la page **Accès aux données** de la console dit si Google le range parmi les champs sensibles, qu'il demande alors de vérifier). L'agenda des locaux demande aussi `…/auth/calendar.calendarlist.readonly`, la liste des agendas du compte, pour y retrouver celui que l'application a déjà créé. Le calendrier des réunions demande ce même champ et `…/auth/calendar.events` : ils ouvrent tous les agendas du compte relié, leur liste en lecture et leurs événements en lecture et en écriture, pour que le module Calendrier écrive dans un agenda que l'application n'a pas créé (Google n'a pas de champ plus étroit) ; la même page de la console dit s'ils sont sensibles ; tant que Google n'a pas vérifié un champ sensible, il affiche un avertissement à l'administrateur qui relie le compte. Pour le publier (sortir du mode *Test*), la page **Branding** demande la page d'accueil (`https://<app>.fly.dev/`), le lien de la politique de confidentialité (`https://<app>.fly.dev/privacy.html`, de `app/web/privacy.html`) et le domaine autorisé `<app>.fly.dev`, ainsi que `99eme.be`. Sans logo et sans champ d'application sensible, Google ne demande pas de vérification.
2. **API et services → Bibliothèque** : activez **Google Drive API** (sans elle, relier un Drive échoue), **Google Picker API** (pour choisir le dossier du Drive) et **Google Calendar API** (sans elle, relier un agenda échoue).
3. **Identifiants → ID client OAuth → Application Web**, avec ces origines JavaScript autorisées : l'adresse de l'environnement (`https://admin.99eme.be` et `https://99eme-admin.fly.dev` en prod, `https://admin-test.99eme.be` et `https://99eme-admin-test.fly.dev` en qa), `http://localhost:3000` et `http://localhost`. Aucune URI de redirection. Puis **Ajouter un secret** : Google ne le montre qu'une fois.
4. **ID client OAuth → Android** : un client par package et par clé de signature (un client ne tient qu'un SHA-1). Package `be.scouts99eme.admin` dans 99e Admin, `be.scouts99eme.admin.qa` dans 99e Admin Test (Google refuse le même package et le même SHA-1 dans deux projets) ; clés : la clé release de la CI (voir [Builds Android](#builds-android)) et la clé de debug de chaque machine qui lance `flutter run` (`cd app/android && ./gradlew signingReport`).

5. **Identifiants → Créer des identifiants → Clé API**, restreinte aux sites web `https://<app>.fly.dev/*` et `https://admin.99eme.be/*` (en qa, `https://admin-test.99eme.be/*`) et à la seule Google Picker API.

L'id du client **web** va dans `GOOGLE_CLIENT_ID` (section `[env]` de `fly.prod.toml` et `fly.qa.toml`, ou `compose.yaml`) ; son secret et la clé d'API en secrets Fly, appliqués au déploiement suivant :

```sh
fly secrets set --stage GOOGLE_CLIENT_SECRET=… GOOGLE_API_KEY=… -a 99eme-admin   # et -a 99eme-admin-test, avec ceux de 99e Admin Test
```

Tant que l'écran de consentement est en mode *Test*, seuls les **Utilisateurs test** du projet se connectent avec Google, et l'autorisation du Drive et de l'agenda expire après 7 jours : publiez l'écran avant de relier ceux de l'unité.

**iOS** : la connexion Google n'y est pas encore branchée (`app/lib/main.dart`). Pour l'ajouter : un ID client OAuth **iOS** (bundle `be.scouts99eme.admin`) dans le projet 99e Admin, son id en `GIDClientID` et son id inversé en schéma d'URL dans `app/ios/Runner/Info.plist`, puis `PluginGoogleAuth` aussi pour iOS dans `main.dart`.

## Déploiement (fly.io)

Deux environnements, chacun avec sa base : **qa** (`https://admin-test.99eme.be` et `https://99eme-admin-test.fly.dev`) et **prod** (`https://admin.99eme.be` et `https://99eme-admin.fly.dev`). Chaque adresse en `99eme.be`, celle du Mailpit de qa comprise (voir [E-mails](#e-mails)), est un CNAME de la zone DNS de `99eme.be`, chez OVH, vers son application Fly, qui en tient le certificat (`fly certs check admin.99eme.be -a 99eme-admin`) ; les APK et les workflows se servent des adresses en `fly.dev`. Chaque version suit un pipeline de déploiement : une étape n'accepte qu'une version qui a passé les précédentes.

| Étape | Lancée | Workflow | Ce qu'elle fait |
| --- | --- | --- | --- |
| 1. Commit | à chaque push sur `main` | Deliver | les tests, et l'image Docker construite une fois (`ghcr.io/99emeunite/99e-admin:<sha>`) |
| 2. Recette | juste après | Deliver | l'image déployée en qa, puis les tests de recette contre elle ; tag `qa-<sha>` |
| 3. qa | à la main | *Deploy to qa* (`deploy-qa.yml`) | le web (s'il n'y est pas déjà), puis les APK qa et prod, celui de qa envoyé au groupe Firebase `admin-test` |
| 4. Production | à la main : c'est l'approbation | *Promote to prod* (`promote.yml`) | la même image en prod, après un instantané du volume ; l'APK prod envoyé au groupe Firebase `admin-prod` |

- Une pull request ne lance que l'étape 1 ; un changement de la seule documentation ne lance rien.
- Android est facultatif aux étapes 3 et 4 (entrée `android`, activée par défaut).
- *Promote to prod* refuse une version plus ancienne que celle de la prod, sauf avec l'entrée `rollback=true` : un serveur plus ancien que sa base peut perdre ce que les migrations plus récentes stockent.
- Chaque déploiement est un déploiement GitHub (`qa`, `prod`, `android-qa`, `android-prod`) ; l'image reçoit les tags `qa-<sha>` et `prod-<sha>`.
- Seuls le propriétaire du dépôt (`99emeunite`) et `xdeclercq` lancent *Deploy to qa* et *Promote to prod* :

```sh
gh workflow run deploy-qa.yml -f sha=<sha>
gh workflow run promote.yml -f sha=<sha>    # sans sha : la version actuellement en qa
```

**Tests de recette** (`npm run acceptance`, avec `BASE_URL` et `REVISION`) : ce que seul le serveur déployé peut montrer (HTTPS, commit, en-têtes, connexion Google). Aucun ne se connecte avec un compte : `npm test` vérifie la connexion.

### Premier déploiement

Jusqu'au bout de ces étapes, la recette de *Deliver* échoue sur `main` : c'est attendu.

1. Installez [flyctl](https://fly.io/docs/flyctl/install/), puis `flyctl auth login`. Il faut aussi `gh auth login`.
2. Créez les deux environnements :

   ```sh
   bash scripts/fly-bootstrap.sh qa
   bash scripts/fly-bootstrap.sh prod
   ```

   Chacun crée l'application, son volume, un `SETUP_CODE` (affiché une seule fois : gardez-le) et le secret GitHub `FLY_API_TOKEN_QA` ou `FLY_API_TOKEN_PROD`.
3. Relancez *Deliver* sur `main` (ou poussez un commit), attendez le déploiement en qa, puis créez le compte administrateur sur `https://99eme-admin-test.fly.dev` avec le code d'installation de qa.
4. Lancez *Promote to prod* avec `rollback` activé (aucun serveur de prod ne dit encore sa version), puis faites de même sur `https://99eme-admin.fly.dev`.
5. Créez le Mailpit de qa, dans la même organisation Fly que qa (voir [E-mails](#e-mails)) :

   ```sh
   bash scripts/fly-mail-bootstrap.sh
   ```

   Il crée l'application, lance sa machine et affiche le mot de passe de sa page (une seule fois : gardez-le). Tant qu'il n'existe pas, les e-mails de qa ne partent pas, et la page **E-mails** de qa le dit.

Le nom de chaque application est la ligne `app = "…"` de `fly.qa.toml` et `fly.prod.toml` (et l'adresse de chaque saveur dans `.github/workflows/android-build.yml`). Les deux fichiers ne diffèrent que par `app`, `auto_stop_machines`, `min_machines_running`, `GOOGLE_CLIENT_ID`, `DRIVE_FOLDER`, `ROOMS_CALENDAR`, `SMTP_HOST`, `SMTP_PORT`, `MAIL_FROM`, `APP_URL` et `TEST_ICONS` (`scripts/check-fly-configs.sh`).

### Restaurer la base de prod

Un instantané du volume est pris avant chaque déploiement en prod, et chaque jour (gardés 14 jours).

```sh
flyctl volumes list --app 99eme-admin                       # id du volume actuel
flyctl volumes snapshots list <volume-id>                   # choisir un instantané
flyctl volumes create admin_scouts_data --app 99eme-admin --region fra --snapshot-id <snapshot-id> --yes
flyctl machine list --app 99eme-admin                       # id de la machine actuelle
flyctl machine clone <machine-id> --app 99eme-admin --attach-volume <new-volume-id>:/data
flyctl machine destroy <machine-id> --app 99eme-admin --force
```

Vérifiez l'application, puis supprimez l'ancien volume (`flyctl volumes destroy <old-volume-id>`).

Si les instantanés sont perdus ou trop récents, repartez d'une [sauvegarde du Drive](#restaurer-une-sauvegarde-du-drive).

## Builds Android

*Deploy to qa* construit les deux APK (ARM 64 bits) et les distribue par [Firebase App Distribution](https://firebase.google.com/docs/app-distribution) : celui de qa au groupe `admin-test`, celui de prod au groupe `admin-prod` quand *Promote to prod* met ce commit en prod. Le *version code* est le nombre de minutes depuis le 01/01/2026 (UTC). Sans les ids Firebase, les jobs Android ne font qu'avertir.

Un testeur s'ajoute au groupe Firebase et, tant que l'écran de consentement Google est en mode *Test*, aux utilisateurs test du projet correspondant ; il installe par Firebase App Tester.

**Mise en place**, avec le nouveau compte Google :

1. La clé de signature release, une fois (gardez-en une copie hors de GitHub : la remplacer oblige à réinstaller les applications) :

   ```sh
   keytool -genkeypair -v -storetype PKCS12 -keystore release.p12 -alias release -keyalg RSA -keysize 4096 -validity 10000
   keytool -list -v -keystore release.p12 -alias release   # son SHA-1, pour les clients Android de Google
   ```

2. Un projet Firebase (il peut être le projet Google Cloud « 99e Admin »), avec deux applications Android : `be.scouts99eme.admin.qa` et `be.scouts99eme.admin`. Dans App Distribution, les groupes `admin-test` et `admin-prod`.
3. Un compte de service avec le seul rôle *Firebase App Distribution Admin*, et sa clé JSON.
4. Dans GitHub → Settings → Secrets and variables → Actions :

| Nom | Type | Contenu |
|---|---|---|
| `ANDROID_KEYSTORE_BASE64` | secret | la clé release (PKCS12), en base64 (`base64 -w0 release.p12`) |
| `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | secret | son mot de passe, l'alias et le mot de passe de la clé |
| `FIREBASE_SERVICE_ACCOUNT` | secret | la clé JSON du compte de service |
| `FIREBASE_APP_ID_QA`, `FIREBASE_APP_ID_PROD` | variable | les ids Firebase des deux applications Android |
| `FIREBASE_API_KEY`, `FIREBASE_PROJECT_ID` | variable | pour les notifications : la clé d'API Android du projet Firebase et son id (`current_key` et `project_id` du `google-services.json` que Firebase propose de télécharger ; ce fichier lui-même ne sert pas). Sans elles, les APK sont construits sans notifications |

**Notifications de l'application Android**, en plus des deux variables ci-dessus :

1. Dans le projet Google Cloud du projet Firebase, **Firebase Cloud Messaging API** activée (elle l'est d'office dans un projet Firebase récent).
2. Un compte de service avec le seul rôle *Firebase Cloud Messaging API Admin* (un autre que celui d'App Distribution, qui reste dans GitHub), et sa clé JSON en secret Fly de chaque environnement, sur une ligne : `fly secrets set --stage FIREBASE_ACCOUNT="$(jq -c . cle.json)" -a 99eme-admin` (et `-a 99eme-admin-test`).
3. *Deploy to qa*, puis, dans l'application qa, **Mon compte › Notifications sur cet appareil › Envoyer une notification d'essai**.

## iOS

Le projet iOS (`app/ios`, bundle `be.scouts99eme.admin`, iOS 15 au moins pour ML Kit) se construit sur un Mac avec Xcode. Il n'est pas dans le pipeline (TestFlight demande un compte Apple Developer). La lecture des tickets n'y est pas encore : il faut le modèle `LatinOCRResources.bundle` de `google_mlkit_text_recognition`, puis l'ouvrir à iOS dans `app/lib/data/receipt_device_io.dart`.

## Contrôles de sécurité

- **`test/security.test.js`** (`npm test`) : toute route répond 401 sans session, sauf celles de sa liste, et les routes d'administration 403 à un membre ; les en-têtes de sécurité ; les limites des essais de connexion.
- **Le workflow Security** (`.github/workflows/security.yml`), à chaque push et chaque lundi : gitleaks, osv-scanner, semgrep et zizmor.
- **Dependabot** (`.github/dependabot.yml`), chaque semaine.

Relisez à la main tout changement de la connexion, des sessions ou des droits.

## Sauvegarde

La base de prod est copiée à deux endroits :

| | Où | Gardé |
| --- | --- | --- |
| Instantanés du volume | chez Fly | 14 jours (voir [Restaurer la base de prod](#restaurer-la-base-de-prod)) |
| Copie chiffrée, chaque jour peu après minuit (`server/backup.js`) | le Google Drive relié, dossier « Sauvegardes » | 30 jours, et la première de chaque mois pendant un an ; une copie retirée passe encore 30 jours dans la corbeille du Drive |

La page mode admin › **Connexions** dit de quand date la dernière copie, en rouge après deux jours sans copie. Les tickets, les attestations, les images des articles et les rapports de CU, déjà dans le Drive, ne sont pas dans la copie.

**Mise en place**, une fois. Sans la clé, les copies sont illisibles : gardez-la dans un gestionnaire de mots de passe, hors de Fly et de ce Drive, avant de la donner à Fly. Reliez ensuite le Drive de l'unité (mode admin › **Connexions**) : sans Drive relié, rien n'est copié.

```sh
openssl rand -base64 32                                    # la clé, à garder
fly secrets set --stage BACKUP_KEY=… -a 99eme-admin        # appliquée au déploiement suivant
```

Changer de clé ne rechiffre pas les anciennes copies : gardez l'ancienne aussi longtemps qu'elles.

### Restaurer une sauvegarde du Drive

Téléchargez la copie depuis le dossier « Sauvegardes », puis ouvrez-la ; la commande vérifie son intégrité. À essayer de temps en temps, sans aller plus loin :

```sh
BACKUP_KEY=… node scripts/open-backup.js admin-scouts-2026-12-27.db.gz.enc restored.db
```

Pour la remettre en prod (sur une application Fly perdue, refaites d'abord le [premier déploiement](#premier-déploiement) et ses secrets). Ce qui a été saisi depuis la copie est perdu :

```sh
flyctl volumes snapshots create <volume-id>                 # l'état actuel, au cas où
flyctl ssh sftp put restored.db /data/restored.db --app 99eme-admin
flyctl ssh console --app 99eme-admin -C "sh -c 'chown node:node /data/restored.db && rm -f /data/admin-scouts.db-wal /data/admin-scouts.db-shm && mv /data/restored.db /data/admin-scouts.db'"
flyctl machine restart <machine-id> --app 99eme-admin
```

Supprimez ensuite `restored.db` de votre ordinateur : elle n'est pas chiffrée.

### À la main

```sh
sqlite3 data/admin-scouts.db ".backup backup.db"                  # avec npm start
docker compose exec app node -e "new (require('node:sqlite').DatabaseSync)('/data/admin-scouts.db').exec(\"VACUUM INTO '/data/backup.db'\")" \
  && docker compose cp app:/data/backup.db ./backup.db             # avec Docker
```

## Mots de passe courants

`server/common-passwords.txt` liste les mots de passe refusés (comparés sans majuscules) : ceux de 8 caractères ou plus de trois listes des plus courants.

- `10k-most-common.txt` et les 10 000 premières lignes de `Dutch_common-pasword-list.txt`, de SecLists (https://github.com/danielmiessler/SecLists, `Passwords/Common-Credentials/`), licence MIT, Copyright (c) 2018 Daniel Miessler.
- `french_passwords_top20000.txt`, de Richelieu (https://github.com/tarraschk/richelieu) par Maxime Alay-Eddine et Paul Barbaste, licence CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/).

Leurs licences sont dans `server/common-passwords.LICENSE.md`.

## Ouvrir le compte d'un membre

Pour voir l'application comme un membre la voit, un administrateur ouvre son compte depuis la page de celui-ci, sous **Utilisateurs** : **Se connecter à sa place**. Il en a alors tous les droits, et rien de plus ; ce qu'il y fait est enregistré au nom du membre, sans trace que c'était un administrateur. Une ligne en haut de chaque page le rappelle et ramène à son propre compte.

Le membre n'est ni déconnecté ni prévenu. Son mot de passe, son compte Google lié et ses réglages de notifications ne changent pas depuis une telle session, et ce qu'il n'a pas lu le reste (`refuseImpersonated`, dans `server/auth.js`). Elle dure un jour au plus et finit avec celle de l'administrateur, ou quand il perd ses droits.

Un animateur de l'année qui n'a pas encore de compte s'ouvre de la même façon, depuis sa fiche dans les Membres, à côté d'**Inviter**. Le serveur lui crée d'abord un compte à son nom et à l'adresse que Desk donne pour lui, relié à sa fiche, sans mot de passe ni Google : personne ne s'y connecte, et « Mot de passe oublié » l'ignore (`SIGNS_IN`, dans `server/auth.js`). L'animateur le reprend en s'inscrivant avec l'invitation à son nom, sous le nom et l'adresse qu'il choisit, au lieu d'ouvrir un second compte (`signUpGrant`, dans `server/app.js`) ; une invitation sans membre ne le lui donne pas. Un mot de passe temporaire le lui ouvre aussi.

## Mot de passe oublié

Sur l'écran de connexion, **Mot de passe oublié ?** envoie à l'adresse du compte un lien pour choisir un nouveau mot de passe (`server/reset-email.js`). Il sert une fois, pendant une heure ; s'en servir déconnecte les autres appareils. La réponse est la même que l'adresse ait un compte ou non ; un e-mail qui n'est pas parti se voit dans mode admin › **E-mails**. Le bouton n'apparaît que si le serveur a `SMTP_HOST` et `APP_URL`.

Sinon, un administrateur génère un mot de passe temporaire depuis la page du compte, sous **Utilisateurs**, ou en ligne de commande, sur le serveur :

```sh
npm run reset-password -- prenom@example.be
flyctl ssh console -a 99eme-admin -C "npm run reset-password -- prenom@example.be"   # sur Fly
```

## Licence

Le code de 99e Admin est sous licence MIT, © 2026 Les Amis de la 99ème ASBL : voir `LICENSE`.

La licence ne couvre pas le nom « 99e » ni le logo de l'unité (`app/assets/logos/unite.png` et les icônes de l'application), qui restent ceux de la 99e unité. Les logos des branches (les autres fichiers de `app/assets/logos/`) restent ceux des Scouts : ils viennent de leur modèle de site d'unité, sous la licence de `app/assets/logos/LICENSE.md`.

Les polices et la liste des mots de passe courants gardent leur propre licence : `app/assets/fonts/OFL.txt` (Barlow), `app/assets/fonts/Phosphor-LICENSE.txt` (Phosphor) et `server/common-passwords.LICENSE.md`.
