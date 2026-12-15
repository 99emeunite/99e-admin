# 99e Admin

L'application d'administration de la 99e unité scoute : une application web, Android et iOS, avec un serveur et sa base de données sur [fly.io](https://fly.io).

Cette première version pose la base : des comptes, et leur administration.

- **Comptes sur invitation** : le premier compte créé devient administrateur (avec le code d'installation du serveur) ; les suivants se créent avec un code d'invitation qu'un administrateur génère dans **Invitations**. Un code sert une fois, pendant 14 jours, et peut être prolongé. Une invitation peut être faite au nom d'un **animateur** qui n'a pas encore de compte, depuis **Invitations** ou depuis sa fiche : le compte ouvert avec ce code, par mot de passe ou par Google, est relié à sa fiche de membre. Invité une seconde fois, il reçoit le même code tant qu'il est valable ; un animateur que l'import ne liste plus perd son invitation.
- **Modules** : l'accueil présente les modules de l'application, comme Odoo ; chacun s'ouvre à sa propre adresse, et le bouton en haut à gauche ramène à l'accueil. Il y en a quatre : **Compta**, **Membres**, **Cotisations** et **Ventes**.
- **Mode admin** : un administrateur passe en mode admin, et en revient, par le bouton en haut à droite ; chaque mode rouvre la page où on l'a quitté. Le mode admin regroupe **Utilisateurs**, **Invitations**, **Années**, **Drive** et **E-mails**, sous une barre verte.
- **Mot de passe ou Google** : chacun se connecte avec son adresse e-mail et un mot de passe, ou avec son compte Google. **Mon compte** permet de lier ou délier Google, et de définir ou changer son mot de passe.
- **Utilisateurs** (administrateurs) : la liste des comptes ; un administrateur peut en nommer d'autres, générer un mot de passe temporaire ou supprimer un compte.
- **Membres** : le module montre à chacun les membres des sections qu'il peut lire. Un **animateur** voit ceux de la section qu'il anime (de chacune, s'il en anime plusieurs) ; le **staff d'unité** et les **administrateurs** voient toutes les sections, puis, sous « Unité », le staff d'unité et les **délégués**, qui s'ouvrent comme une section sur leur page : les délégués et les **suppléants délégués**, chacun avec la section qu'il anime. Les animés n'y ont pas accès, pas plus qu'un compte relié à aucun membre (sauf celui d'un administrateur) : le module le leur dit. Comme pour la Compta, ces droits viennent des fonctions que Desk donne au membre relié au compte. En haut de la page, une **recherche** liste, à la place des sections, les membres que l'on peut lire dont la fiche contient chaque mot tapé, dans n'importe lequel de ses champs, sauf l'adresse : le nom, le totem, le totem louveteau, la date de naissance, l'adresse e-mail, les téléphones, et chaque contact (qui il est, son nom, son adresse e-mail, ses téléphones). Les accents, les majuscules et l'ordre des mots ne comptent pas (« elephant », « ours baloo »), et un numéro de téléphone se tape comme il est écrit dans Desk ou d'un seul tenant, à partir de son zéro, de `+32` ou de `0032`. Chaque membre trouvé est montré avec ses sections et ses deux totems, et s'ouvre sur sa fiche. La page d'une section a la même recherche, qui n'y garde que ses membres trouvés, sous leur fonction. L'adresse, la famille, le compte relié, les fonctions et les sections ne sont pas cherchés. Chacun y lit les fiches ; seul un administrateur y change quelque chose : il crée, renomme ou supprime une section, relie un membre à un compte, l'invite, désigne un comptable ou saisit un totem louveteau. Chaque section a un nom, qui lui est propre, et une branche : baladins, louveteaux, éclaireurs, pionniers, route, Iama ou staff d'unité. La liste les range par branche, des plus jeunes aux plus âgés. Chaque branche a son logo : ceux des quatre branches de jeunes viennent du [modèle de site d'unité des Scouts](https://github.com/lesscouts/template-unite/tree/main/images/logos) (licence MIT, `app/assets/logos/LICENSE.md`) ; la route, les Iama et le staff d'unité prennent celui de l'application.
- **Années scoutes** (administrateurs) : la comptabilité se tient par année scoute, commune à toutes les sections. Elle va de septembre à septembre de l'année suivante et chevauche deux années civiles (2026-2027). Un administrateur les ajoute dans **Années** ; la boîte propose l'année qui suit la dernière. La liste compte les activités de chacune. L'une d'elles est l'**année en cours** : la première ajoutée, puis celle qu'un administrateur choisit dans la liste, d'une étoile, quand la nouvelle commence ; la Compta et les Ventes s'ouvrent sur elle, et elle ne peut pas être supprimée.
- **Drive** (administrateurs) : les tickets de caisse des comptables vont dans un Google Drive, celui du compte Google qu'un administrateur relie dans **Drive**, depuis l'application web. L'application y crée son dossier et n'y voit que ce qu'elle y dépose, ou ce qu'on lui ouvre (permission `drive.file`). Comme qa et prod peuvent être reliés au même compte, ce dossier porte le nom que donne `DRIVE_FOLDER` (« 99e Admin » en prod, « 99e Admin QA » en qa, dans `fly.<env>.toml` ; « 99e Admin » par défaut). L'administrateur peut ensuite **choisir lui-même le dossier** de base, n'importe lequel de ce Drive, par « Choisir le dossier », qui ouvre la fenêtre de Google (Google Picker) avec le compte relié : les dossiers des années déjà créés y déménagent, et les tickets suivants y vont. Il ne peut pas choisir un des dossiers d'année ou de section que l'application y range, ni un dossier d'un autre compte. La page montre le compte relié, le nom et l'adresse du dossier. Relier à nouveau le même compte garde son dossier, sauf s'il a disparu du Drive ; relier un autre compte, ou délier, rend à Google l'autorisation du précédent ; tant qu'il y a des tickets, seul le même compte se relie à nouveau. Le serveur garde l'autorisation durable du compte dans sa base. Voir [Connexion avec Google](#connexion-avec-google) pour ce qu'il faut activer chez Google.
- **E-mails** (administrateurs) : le serveur envoie ses e-mails par le serveur d'envoi (SMTP) de sa configuration, et n'en envoie aucun s'il n'en a pas. La page **E-mails** dit par quel serveur ils partent, sous quel identifiant et au nom de qui, et, sur un serveur de test, les seules adresses qui en reçoivent. « Envoyer un e-mail d'essai » en envoie un à l'administrateur, à l'adresse de son compte. Dessous, les derniers e-mails que le serveur a dû envoyer : leur objet, leur date, leurs destinataires, qui les a demandés, et, pour celui qui n'est pas parti, la réponse du serveur d'envoi. Aucun autre e-mail n'existe encore. Voir [E-mails](#e-mails).
- **Import Desk** (staff d'unité et administrateurs, eux seuls) : exportez de [Desk](https://desk.lesscouts.be) tous les membres avec leurs contacts (« Export des membres avec contacts », CSV), puis **Membres › Importer de Desk**. Ce fichier a une ligne par contact de chaque membre : les coordonnées du membre (adresse e-mail, téléphones, adresse) sont celles de son « Contact principal », que Desk met à son propre nom. L'« Export des membres », sans contacts, n'est plus lu : l'application le refuse en nommant les colonnes qui lui manquent. L'application montre d'abord ce que l'import fera : les nouveaux membres et ceux qui seront retirés, chacun avec son totem et ses sections, puis chaque section, qui se déplie sur ses membres ; ensuite seulement, elle l'applique d'un bloc. Le registre devient celui du fichier : les membres présents sont mis à jour, ceux que Desk ne liste plus sont retirés. Une section est reconnue par son code Desk (colonne `Section`, par exemple `BH099L1`), ou, au premier import, par son nom (colonne `SECTION`) si un administrateur l'avait déjà créée ; sinon elle est créée sous ce nom. Son nom dans l'application se change librement ; le nom et le code de Desk restent affichés à côté, en lecture seule, et chaque import relit le nom de Desk. Desk liste le staff d'unité sans branche ni section : il va dans la section « Staff d'unité ». Desk y liste aussi les fonctions de délégué et de suppléant délégué (toute fonction dont le nom contient « délégué », avec ou sans accents) : ce sont des rôles que tiennent des animateurs de section, pas une place dans le staff d'unité. L'import les garde à part, sur la fiche du membre, que la page « Délégués » montre avec ses sections : le membre n'est pas compté deux fois, et le rôle ne lui ouvre pas la Compta du staff d'unité. Desk écrit les branches Baladins, Louveteaux, Eclaireurs, Pionniers, Route et Iama locaux ; une autre est refusée en la nommant. Le fichier de Desk est en UTF-8 et séparé par des virgules ; un fichier réenregistré par un tableur (points-virgules, Windows-1252, dates en JJ/MM/AAAA) est lu aussi.
- **Membres par section** : chaque section s'ouvre sur ses membres, groupés par fonction : l'animateur responsable (ou l'animateur d'unité) d'abord, puis les autres fonctions, et les animés (« Scout » dans Desk) en dernier, chacun avec son totem à côté de son nom ; un membre montre ses coordonnées, puis chacun des contacts que Desk lui donne à côté de lui-même (« Père », « Mère », « Autre ») : son nom, son adresse e-mail et ses téléphones, que chaque import relit. L'adresse postale d'un contact n'est pas reprise. Sa fiche liste aussi les autres membres **de la même famille**, chacun avec ses sections : l'import range dans une même famille les membres qui partagent, dans Desk, une adresse e-mail, un numéro de téléphone ou une adresse postale, les leurs ou ceux d'un de leurs contacts (quelle que soit la façon de les écrire : majuscules, accents, `+32` ou `0`, espaces), et ceux qui en partagent avec eux à leur tour. Chaque import refait ces familles ; un parent membre de l'unité est dans celle de ses enfants.
- **Totem louveteau** : dans une meute (section de la branche Louveteaux), un animateur est montré sous son totem louveteau, dans la section comme dans l'aperçu de l'import. L'animateur responsable est toujours Akela ; celui des autres animateurs, que Desk n'a pas, se saisit dans leur fiche et survit aux imports. Tant qu'il n'est pas saisi, c'est le totem de Desk qui est montré. Ailleurs (staff d'unité, autres sections), le même animateur garde le totem de Desk. Certains membres ont un compte : un administrateur relie un membre à un compte (un compte par membre), depuis la fiche du membre ou depuis la liste des **Utilisateurs**, qui montre le membre de chaque compte et propose d'abord ceux qui ont la même adresse e-mail ; il peut y relier son propre compte. Ce lien survit aux imports suivants.
- **Compta** : chaque section a sa comptabilité. Un administrateur désigne, dans la fiche d'un animateur, un ou plusieurs **comptables** de sa section ; ils en tiennent les comptes, et les autres animateurs de la section les consultent. Les animés n'y ont pas accès. Le staff d'unité consulte la comptabilité de toutes les sections, et ses comptables, eux seuls, enregistrent les **comptes bancaires** de chaque section (intitulé, titulaire et IBAN, dont les chiffres de contrôle sont vérifiés), dans l'onglet « Banque » de la section. Le titulaire est le nom sous lequel la banque connaît le compte (70 caractères au plus) : la banque d'un payeur le compare à l'IBAN, et un QR code de paiement le donne. Un compte enregistré avant qu'on le demande est « Titulaire à indiquer » jusqu'à ce qu'un comptable du staff d'unité le complète. La comptabilité est organisée par année scoute, par section et par **activité** : la Compta s'ouvre sur l'année en cours et montre, pour chaque section, son bilan de l'année choisie : ses recettes, ses dépenses et son solde. Les sections dont le membre est comptable viennent d'abord, puis celles qu'il anime, sous « Vos sections », avant les autres ; un animateur, qui ne lit que la sienne, n'a pas ces titres. Chaque section s'ouvre sur sa page pour l'année choisie, sous cinq onglets : « Activités », « Catégories », « Tickets », « Banque » et « Tiers ». L'onglet « Activités », le premier, donne le bilan de la section, ses boutons « Nouvelle dépense », « Nouvelle recette » et « Dépôt ou retrait », puis le bilan de chacune de ses activités : ses recettes, ses dépenses et son solde, en rouge quand il est négatif. Tant que des débiteurs doivent encore une recette ou que des créditeurs attendent leur remboursement, ce solde devient le **bilan espéré**, une fois tout réglé, et le **bilan actuel** s'affiche à côté, avec ce qui reste à recevoir et à rembourser : pour la section, pour chaque activité dans la liste et sur sa page. Chaque activité s'ouvre sur sa page : son bilan et ses dépenses et recettes. Le comptable d'une section ajoute ses activités dans l'onglet « Activités », et les renomme ou les supprime sur leur page ; une dépense ou une recette entrée depuis la page d'une activité est d'office la sienne. Une fois ses comptes faits, il **clôture** une activité de sa section sur sa page, une activité commune comprise : celle-ci n'est clôturée que pour sa section, ses autres sections la gardant ouverte. Dans sa section, plus aucune dépense ni recette ne s'y ajoute, ne s'y modifie ni ne s'en supprime, ni depuis la Compta ni depuis les Ventes, mais il y note encore les dates de remboursement de ses débiteurs et de ses créditeurs ; le reste de chaque opération s'affiche sans pouvoir changer. Une activité clôturée le dit dans la liste des activités de la section (et la page « Activités communes », pour quelles sections), et se rouvre depuis sa page. Une activité commune n'y compte que les dépenses et recettes de la section. Les comptables du staff d'unité entrent aussi des **activités communes** (un souper d'unité, un week-end d'unité), en cochant les sections auxquelles elles s'appliquent, sur la page « Activités communes » de l'année, qu'ouvre le menu de la Compta ; eux seuls les modifient, et chaque section les lit parmi ses activités. Comme elles reviennent chaque année, ils les **recopient** de l'année précédente d'un bouton, avec les mêmes sections ; l'application les nomme avant, et laisse celles dont le nom existe déjà dans l'une de leurs sections cette année-là. Dans une année, deux activités d'une même section ne portent pas le même nom. Une année scoute qui a des activités ne peut pas être supprimée ; une section supprimée emporte ses propres activités. Les comptables du staff d'unité définissent aussi les **catégories** de l'unité, une liste pour les dépenses (nourriture / boissons, matériel d'animation, assurance…) et une pour les recettes (cotisations…), communes à toutes les sections et à toutes les années ; chaque membre qui ouvre la Compta les lit, depuis son menu. Une liste ne porte pas deux fois le même nom, mais un même nom peut être à la fois une dépense et une recette. Le comptable d'une section entre ses **dépenses et recettes** depuis sa page, depuis celle d'une activité ou depuis la Compta, par les boutons « Dépense » et « Recette » de sa section : chacune a une date, un montant, une activité de la section et une description, et a été payée (ou reçue) en espèces ou sur l'un des comptes bancaires de la section ; son compte **par défaut**, que choisissent les comptables du staff d'unité (au départ, le premier enregistré), est proposé d'office. Elle est dans une catégorie, « Autre » par défaut (aucune de celles de l'unité), ou répartie sur plusieurs, chacune avec son montant : ensemble, ils font celui de l'opération. Une dépense peut avoir un **créditeur**, qui l'a avancée à la place de la section et qu'elle rembourse ; une recette, un **débiteur**, qui la doit à la section et la lui rembourse. L'un et l'autre sont un membre de l'unité (son nom et son adresse e-mail repris de Desk) ou quelqu'un d'extérieur, avec son nom, son adresse e-mail et son IBAN ; le compte de l'opération est alors celui du remboursement, et sa date peut être notée. Les créditeurs et les débiteurs sont deux listes de toute l'unité : une dépense choisit parmi les créditeurs, une recette parmi les débiteurs, et un membre est au plus une fois dans chacune. D'office, sans qu'un comptable les ajoute, tous les membres d'une section (animés et animateurs) sont ses débiteurs, et ses animateurs ses créditeurs ; ceux du staff d'unité sont tous les membres de l'unité, staff d'unité compris, comme débiteurs, et les membres du staff d'unité comme créditeurs. Chacun d'eux se propose parmi les autres, et entre dans la liste de l'unité quand un comptable le choisit. Tout comptable en ajoute ou les modifie, et eux seuls voient leur adresse et leur IBAN. Celui qui était déjà dans les deux, créditeur d'une dépense et débiteur d'une recette, est désormais dans chaque liste. Une nouvelle recette peut aussi être due par **des membres de la section** : son comptable coche les animés (tous au départ) et les animateurs qui la doivent (pour le staff d'unité, ceux de toute l'unité, section par section), et l'application enregistre une recette par membre coché, du même montant, due par lui et à rembourser ; celui qui n'était pas encore débiteur le devient, avec son nom et son adresse e-mail repris de Desk. Ces recettes tiennent sur une seule ligne, avec leur total, le nombre de membres et combien restent à rembourser ; elle se déplie sur la recette de chaque membre, qui s'ouvre pour noter son paiement. Sur un téléphone, le formulaire d'une opération occupe tout l'écran, pour que le champ en cours reste au-dessus du clavier. Le comptable y entre aussi, depuis le bouton « Dépôt ou retrait », l'argent que la section déplace sans le dépenser ni le recevoir : un **dépôt** de sa caisse vers l'un de ses comptes, un **retrait** d'un compte vers sa caisse, ou un **transfert** d'un de ses comptes vers un autre ; chacun a une date dans l'année scoute de la page, un montant et une description facultative, et se liste sous les activités, dans l'onglet « Activités », le plus récent d'abord. Il faut à la section au moins un compte bancaire, et deux pour un transfert. Ces mouvements ne changent ni ses dépenses, ni ses recettes, ni son solde. L'onglet « Tiers » liste les **débiteurs** des recettes de la section dans l'année, puis les **créditeurs** de ses dépenses : pour chacun, ce qui est dû et ce qui est déjà réglé, le plus dû en premier, avec le total à recevoir et à rembourser ; chacun s'ouvre sur sa page, avec ses opérations, que le comptable modifie de là. Le staff d'unité, qui lit toutes les sections, ouvre aussi depuis le menu de la Compta la page **Familles** de l'année choisie : chaque famille (voir « Membres par section ») avec son **solde**, ce que ses membres doivent encore à l'unité, toutes sections confondues, moins ce qu'elle leur doit encore, la plus redevable d'abord, et le total de l'unité. Une famille s'ouvre sur chacun de ses membres : ses sections, son solde, et les recettes qu'il doit et les dépenses qu'il a avancées dans l'année, chacune avec sa date, son activité, sa section et si elle est réglée ; chacune s'ouvre sur ses opérations dans sa section, où le comptable la modifie. Les autres membres n'ont pas cette page. Sous « Banque », chacun lit ce que contiennent la **caisse** de la section et chacun de ses comptes : aujourd'hui, ou au dernier jour d'une année terminée, à partir de leur **solde initial**, ce qu'ils contenaient avant la première opération enregistrée, puis de toutes les opérations enregistrées jusque-là, années précédentes comprises. Seuls les comptables du staff d'unité fixent le solde initial, celui de la caisse depuis l'icône de modification à côté d'elle, celui d'un compte dans le formulaire du compte ; il peut être négatif (précédé de « - »), et vaut zéro tant qu'on ne l'a pas fixé. Une dépense avancée par un créditeur, ou une recette due par un débiteur, ne compte qu'une fois remboursée, à la date du remboursement. L'onglet « Tickets » garde les **tickets de caisse** de la section. Son comptable en ajoute par le bouton **« Ticket »** de sa section sur la page de la Compta (à côté de « Dépense » et « Recette » ; sur un téléphone, son icône d'appareil photo), par « Nouveau ticket » sur la page de la section (à côté de « Nouvelle dépense », « Nouvelle recette » et « Dépôt ou retrait ») ou dans l'onglet « Tickets ». Le bouton ouvre la caméra ; son chevron propose aussi « Importer un fichier » (des photos, et dans l'application web des PDF, plusieurs à la fois). Dans l'application web, sur un ordinateur comme sur un téléphone, la caméra est celle du navigateur (la caméra arrière d'un téléphone, la webcam d'un ordinateur ; le navigateur demande une fois l'accès) : on y prend une photo par ticket, autant qu'on veut, puis « Terminer ». Un seul ticket ajouté s'ouvre aussitôt, pour le vérifier et créer sa dépense ; plusieurs se retrouvent dans l'onglet « Tickets ». L'application réduit les photos comme ticket-scanner (niveaux de gris, 1024 pixels au plus), et le serveur les dépose dans le Google Drive relié, rangées par **année scoute** puis par section (`2026-2027/MEUTE FLEUR ROUGE/`, l'année allant de septembre à août), sous leur date, leur nom et leur montant (`2026-11-03 Colruyt 42,50.jpg`) ; un ticket sans date attend dans `Sans date/`, et rejoint le dossier de son année quand le comptable lui en donne une, ou change d'année avec sa date. Dans l'application Android, la caméra est le **scanner de documents** du téléphone (ML Kit, par les services Google Play, comme ticket-scanner) : il trouve les bords du ticket, laisse déplacer les coins, en scanne plusieurs d'affilée et reprend aussi des photos déjà sur le téléphone. À l'ajout, l'application **lit la photo** sur l'appareil même, sans l'envoyer nulle part ailleurs (dans le navigateur avec Tesseract.js, que le serveur fournit avec l'application ; sur Android avec la reconnaissance de texte de ML Kit ; pas encore sur iOS), et en tire, comme ticket-scanner, le nom du magasin, la date et le total ; le ticket arrive alors prérempli et « À vérifier » jusqu'à ce que le comptable l'enregistre, les autres montants lus sur la photo s'offrant d'un geste à la place du total. Si la lecture échoue ou ne trouve rien, le ticket s'ajoute quand même, à compléter. Une facture reçue en **PDF** s'importe aussi, dans l'application web (« Importer un fichier ») : le Drive la garde telle quelle (`2026-10-05 Decathlon 129,90.pdf`, 8 Mo au plus), l'application la lit de la même façon sur ses trois premières pages et la montre page par page (les dix premières), dessinée dans le navigateur par pdf.js ; l'application Android ou iOS, qui ne dessine pas les PDF, n'en importe pas et renvoie à l'application web pour les voir. Chaque ticket s'ouvre sur sa photo, à côté de son nom (le magasin), de sa date et de son montant, que le comptable saisit ou corrige ; tant que la date ou le montant manque, il est « À compléter ». Un ticket se **lie aux dépenses** qu'il justifie : à une ou plusieurs dépenses de la section déjà entrées dans l'année (« Lier à une dépense », celles de son montant d'abord, puis les plus proches de sa date), ou à une dépense que le comptable crée depuis le ticket (« Créer une dépense »), qui reprend son nom, sa date et ce qui reste de son montant ; une dépense peut aussi avoir plusieurs tickets. Le ticket montre ses dépenses, ce qui reste à lier de son montant, et se délie de chacune ; complet mais sans dépense, il est « À lier », et une dépense qui a un ticket porte un trombone dans les listes. Supprimer une dépense ou un ticket ne supprime pas l'autre. Une année liste les tickets dont la date y tombe, les plus récents d'abord, après ceux sans date. Un ticket supprimé va dans la corbeille du Drive. Les animateurs de la section et le staff d'unité les consultent, photo comprise. Tant qu'aucun Drive n'est relié, l'onglet le dit et aucun ticket ne s'ajoute. Les animateurs de la section et le staff d'unité lisent ses dépenses et recettes, avec le total des recettes, des dépenses et le solde de l'année, en rouge quand il est négatif. Une activité, une catégorie, un compte bancaire ou une section qui a des dépenses, des recettes ou des dépôts, retraits et transferts (pour un compte ou une section) ne peut pas être supprimé, pas plus qu'une section qui a des tickets, et une activité commune ne quitte pas une section où elle en a. Les droits viennent des fonctions que Desk donne au membre relié au compte : un compte relié à aucun membre ne voit aucune section, même celui d'un administrateur, et la Compta le lui dit. Un comptable que l'import ne liste plus comme animateur de la section cesse de l'être, et ne le redevient pas d'office s'il y revient.
- **Ventes** : chaque section vend ses articles (calendriers, gaufres…), sans paiement en ligne. Le module montre à chacun les sections dont il peut lire les ventes, comme la Compta : un animateur la sienne, le staff d'unité toutes, celles qu'il anime d'abord ; chacune dit combien de ventes attendent d'être payées et d'être validées. Les animés n'y ont pas accès, pas plus qu'un compte relié à aucun membre. La page d'une section a trois onglets :
  - **Articles** : les animateurs de la section y ajoutent, modifient et suppriment les articles qu'elle vend, chacun avec un nom (unique dans la section), un prix et, au besoin, une **activité** et une **catégorie** de recettes, où vont d'office ses ventes ; le staff d'unité les lit. L'activité d'un article est une de la section, ni clôturée, ni d'une autre année que l'année en cours. Un article dont l'activité est clôturée depuis, est d'une autre année (l'année en cours une fois changée) ou n'est plus de la section est « À éditer », avec la raison, et ses ventes n'ont pas d'activité d'office. « Changer l'activité d'articles » passe d'un coup ceux que l'on coche (d'abord ceux à éditer) dans une même activité, par exemple ceux de l'année finie dans celle de la nouvelle. Une vente garde le nom, le prix, l'activité et la catégorie qu'avaient ses articles, changés ou supprimés depuis.
  - **Vendre** (animateurs de la section) : le vendeur choisit combien de chaque article l'acheteur prend, puis « Encaisser » montre un **QR code de paiement** (le format EPC des banques européennes : un virement SEPA) que l'acheteur scanne avec l'application de sa banque. Le virement est prérempli : le compte par défaut de la section, son titulaire, le montant, et en communication le numéro de la vente avec la nature et la quantité des articles (« Vente 12 : 3 x Calendrier, 2 x Gaufres », en lettres sans accents, 140 caractères au plus, ce que toute banque accepte). Quand l'acheteur a payé, le vendeur le marque d'un bouton, « Virement reçu » ou « Payé en espèces » ; il peut aussi annuler la vente. Fermée sans cela, la vente attend sous « En attente de paiement », d'où elle se rouvre. Sans compte bancaire, ou tant que son titulaire n'est pas indiqué, il n'y a pas de QR code et la vente se paie en espèces ; la page le dit.
  - **Ventes** : par année scoute, ce que la section a vendu et qui est payé (le total, la part en espèces, et chaque article avec sa quantité et son montant), puis les ventes **à valider** et celles déjà validées. Une vente payée est une recette en attente (un « brouillon ») : un **comptable** de la section coche celles à valider (toutes au départ) puis choisit, pour chaque article vendu, une activité ouverte de l'année (d'office celle de l'article, ou la seule de la section), qu'il peut ajouter là si la section ne l'a pas encore, et une catégorie de recettes (d'office celle de l'article, « Autre » sinon). Chaque vente devient une recette de la section par activité, répartie entre les catégories de ses articles, à la date de la vente, avec pour description la communication de ces articles (« Vente 12 : 3 × Calendrier »), reçue sur le compte du QR code ou en espèces. Il la modifie ensuite dans la Compta comme toute recette ; s'il l'y supprime, ses articles redeviennent à valider. Un animateur de la section supprime une vente tant qu'elle n'est pas validée. Une section ou un compte bancaire qui a des ventes ne peut pas être supprimé.
- **Cotisations** : ce que chaque membre de l'unité doit pour une année scoute, et les recettes qui le lui réclament. Le **staff d'unité** les lit ; ses **comptables** changent les montants et génèrent les recettes ; les autres n'y ont pas accès. Les montants d'une année sont, par défaut, 120 € pour un animé seul de sa famille dans l'unité, 110 € chacun pour deux animés d'une famille, 100 € chacun pour trois et plus, et 50 € pour un animateur (un membre qui a une fonction autre qu'animé dans une section, quelles que soient les autres). Un comptable du staff d'unité les change pour chaque année ; une année qui n'en a pas encore reprend ceux de la dernière année avant elle qui en a, et la page le dit. Une famille réunit, comme dans la Compta, les membres qui partagent dans Desk une adresse e-mail, un téléphone ou une adresse. La page d'une année est l'**aperçu** : les montants, puis chaque famille avec ses membres et ce que chacun doit, le total déjà généré et celui à générer. Le comptable coche les membres dont il génère la cotisation (tous ceux qui n'en ont pas encore, au départ), choisit une activité ouverte de l'année du staff d'unité (d'office la seule, ou celle dont le nom parle de cotisation), qu'il peut ajouter là, et une catégorie de recettes (d'office celle des cotisations, « Autre » sinon). Chaque membre coché reçoit alors une recette des comptes du staff d'unité, datée du jour, sur son compte par défaut, avec pour description « Cotisation 2026-2027 », « Cotisation 2026-2027 : 2 animés de la famille » ou « Cotisation 2026-2027 : animateur », qu'il doit jusqu'à ce qu'il la paie ; il devient un débiteur s'il ne l'était pas. L'année garde alors les montants avec lesquels elle a été générée. Un membre n'a qu'une cotisation par année : supprimée dans la Compta, elle est à générer à nouveau. Une cotisation déjà générée garde son montant ; si la règle en donne un autre depuis (un frère arrivé dans l'unité, des montants changés), l'aperçu le dit.
- **Adresses** (web) : chaque page a son adresse (`/compta`, `/compta/categories`, `/compta/years/1/activities`, `/compta/sections/1/years/1`, `/compta/sections/1/years/1/activities/1`, `/members`, `/members/sections/1`, `/members/delegates`, `/dues`, `/sales`, `/sales/sections/1`, `/admin/users`, `/admin/invites`, `/admin/years`, `/admin/drive`, `/admin/mail`, `/account`) ; déconnecté, l'application demande de se connecter puis ouvre la page demandée.

L'interface est en français. Le code, ses commentaires et les messages de commit sont en anglais ; la documentation est en français.

## Architecture

```
app/       application Flutter : web, Android et iOS
server/    serveur Node.js : comptes, invitations, connexion Google (aucune dépendance npm)
test/      tests du serveur ; test/acceptance : tests de recette, contre l'environnement déployé
scripts/   mise en place de Fly, mot de passe oublié
```

| | |
| --- | --- |
| Application | Flutter. Pages et adresses dans `app/lib/ui/router.dart` (go_router). La session est gardée sur l'appareil (shared_preferences). |
| Apparence | Le thème est dans `app/lib/ui/theme.dart` : le bleu marine du logo (`#011831`) sert d'encre sur fond blanc, et de fond dans le thème sombre, avec un bleu roi pour l'accent ; les cartes et les puces ont un contour en pointillés, comme la corde du logo. Les polices Barlow et Barlow Semi Condensed (licence OFL) et les icônes Phosphor (licence MIT) sont embarquées dans `app/assets/fonts/`, avec leurs licences. Une icône s'ajoute dans `app/lib/ui/icons.dart`, par les codes de ses glyphes dans la police. |
| Serveur | Node.js ≥ 22.13 : `node:http`, SQLite par `node:sqlite`, scrypt. Il sert aussi l'application web compilée. |
| Authentification | Mot de passe ou Google (le serveur vérifie l'ID token de Google) ; jeton valable 90 jours après sa dernière utilisation. Un mot de passe compte au moins 8 caractères et n'est pas un [mot de passe courant](#mots-de-passe-courants). |
| Base de données | Un fichier SQLite (`/data/admin-scouts.db` sur Fly, sur un volume). Le schéma évolue par migrations numérotées dans `server/db.js`, jamais modifiées une fois déployées. |

## Lancer en local

Il faut Node.js ≥ 22.13 et Flutter 3.44 (ou seulement Docker, voir plus bas).

```sh
cd app && flutter build web --wasm --no-web-resources-cdn && cd ..
scripts/ocr-files.sh          # la lecture des tickets et l'affichage des PDF dans le navigateur (npm)
npm start                     # http://localhost:3000, données dans ./data
```

`scripts/ocr-files.sh` copie à côté de l'application compilée (`app/build/web/ocr`) Tesseract.js, ses moteurs WebAssembly et ses données pour le français, et pdf.js pour les tickets en PDF, depuis les paquets npm verrouillés dans `ocr/package-lock.json` ; l'image Docker le fait d'elle-même. La page ne charge ses scripts que du serveur : ces fichiers ne viennent d'aucun CDN.

Ouvrez l'application et créez le premier compte : il devient administrateur.

Pour développer l'application avec le rechargement à chaud, le serveur tournant à côté :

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

L'image compile l'application web et la sert avec le serveur. Les données vivent dans le volume Docker `admin-scouts-data`. Les e-mails vont dans le [Mailpit](https://mailpit.axllent.org) lancé à côté, qui n'en remet aucun : ils se lisent sur `http://localhost:8025`.

### Sur un téléphone

```sh
cd app
flutter run --flavor qa --dart-define=SERVER_URL=https://99eme-admin-test.fly.dev
flutter build apk --release --flavor prod --dart-define=SERVER_URL=https://99eme-admin.fly.dev
flutter build ipa --dart-define=SERVER_URL=https://99eme-admin.fly.dev   # iOS, sur un Mac
```

Les builds Android demandent une saveur (*flavor*) : `qa` (« 99e Admin QA », `be.scouts99eme.admin.qa`) ou `prod` (« 99e Admin », `be.scouts99eme.admin`) ; les deux applications s'installent côte à côte. Un build release est signé avec la clé de debug locale, sauf si `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` et `ANDROID_KEY_PASSWORD` sont définis (voir [Builds Android](#builds-android)).

L'application ne demande jamais l'adresse du serveur : un build mobile doit définir `SERVER_URL` (sur le web, l'application parle au serveur qui la sert). Le HTTP simple n'est accepté que pour un serveur du réseau local : un build Android dont `SERVER_URL` est en https le refuse, et iOS ne l'accepte que vers le réseau local.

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
| `TRUST_PROXY` | `false` | Derrière un proxy qui termine HTTPS : l'adresse du client est la dernière entrée de `X-Forwarded-For`, et les réponses portent `Strict-Transport-Security` |
| `CLIENT_IP_HEADER` | _(aucun)_ | En-tête où le proxy donne l'adresse du client, quand ce n'est pas la dernière entrée de `X-Forwarded-For` (`Fly-Client-IP` sur Fly). À ne définir que derrière un proxy qui écrase cet en-tête |
| `SESSION_DAYS` | `90` | Jours de validité d'une session après sa dernière utilisation |
| `GOOGLE_CLIENT_ID` | _(aucun)_ | Client OAuth web ; active la connexion avec Google (voir plus bas) |
| `GOOGLE_CLIENT_SECRET` | _(aucun)_ | Le secret de ce client ; sans lui, l'application web cache son bouton Google (Android n'en a pas besoin) et aucun Drive ne se relie. Un secret Fly, jamais dans `fly.*.toml` |
| `GOOGLE_API_KEY` | _(aucun)_ | Clé d'API (navigateur) du même projet Google Cloud, pour la fenêtre de Google où un administrateur choisit le dossier du Drive ; sans elle, les tickets restent dans le dossier que crée l'application. Un secret Fly, comme le client secret, même si Google la donne à chaque page |
| `DRIVE_FOLDER` | `99e Admin` | Nom du dossier que l'application crée dans le Drive relié, tant qu'un administrateur n'en choisit pas un autre |
| `SETUP_CODE` | _(aucun)_ | S'il est défini, le premier compte ne se crée qu'avec ce code. À définir sur tout serveur public |
| `REVISION` | _(aucun)_ | Commit dont le serveur est construit, renvoyé par `/api/auth/status`. Mis dans l'image par la CI |
| `SMTP_HOST` | _(aucun)_ | Le serveur d'envoi (SMTP) des e-mails ; sans lui, le serveur n'en envoie aucun (voir [E-mails](#e-mails)) |
| `SMTP_PORT` | `587` | Son port. Sur `465`, la connexion est chiffrée (TLS) dès le départ ; sur un autre, elle le devient (STARTTLS) si le serveur d'envoi le propose |
| `SMTP_USER`, `SMTP_PASSWORD` | _(aucun)_ | L'identifiant et le mot de passe à y donner, s'il en demande. Le mot de passe ne part que sur une connexion chiffrée. Des secrets Fly, jamais dans `fly.*.toml` |
| `MAIL_FROM` | _(aucun)_ | Au nom de qui partent les e-mails : `99e Admin <compta@example.be>`, ou l'adresse seule. Obligatoire avec `SMTP_HOST` : sans elle, le serveur ne démarre pas |
| `MAIL_ONLY_TO` | _(aucun)_ | Les seules adresses qui reçoivent des e-mails, séparées par des virgules : une adresse (`test@example.be`) ou tout un domaine (`@example.be`). Tout autre envoi est refusé. Pour un serveur de test relié à un vrai serveur d'envoi |

## E-mails

Le serveur envoie ses e-mails en SMTP, par `server/smtp.js` : toujours sans dépendance npm. Chaque envoi passe par `server/mail.js`, qui le note dans la table `emails`, parti ou non.

Un serveur de test n'écrit jamais à un membre, même si sa base contient de vraies adresses (un export de Desk importé pour essayer) :

- son `SMTP_HOST` est un [Mailpit](https://mailpit.axllent.org), un serveur d'envoi qui garde les e-mails au lieu de les remettre, et les montre sur une page web ;
- ou, relié à un vrai serveur d'envoi, il reçoit `MAIL_ONLY_TO` : ses adresses de test, les seules à qui il écrit.

En local, `docker compose up` lance ce Mailpit à côté du serveur. Avec `npm start` :

```sh
docker run --rm -p 127.0.0.1:1025:1025 -p 127.0.0.1:8025:8025 axllent/mailpit
SMTP_HOST=localhost SMTP_PORT=1025 MAIL_FROM="99e Admin <99e-admin@example.be>" npm start
```

Les e-mails se lisent sur `http://localhost:8025`. Pour un premier essai : mode admin › **E-mails** › « Envoyer un e-mail d'essai ».

qa et prod n'ont pas encore de serveur d'envoi : ils n'envoient aucun e-mail.

## Mise en place avec le nouveau compte Google

Un compte Google dédié à l'application (et non un compte personnel) possède tout ce que l'application enregistre chez Google : les deux projets Google Cloud (connexion avec Google) et le projet Firebase (distribution des APK Android). Son adresse est aussi l'adresse de contact de la page de confidentialité : `app/web/privacy.html` la donne.

Ordre conseillé, la première fois :

1. Créez le compte Google, puis ajoutez-le comme propriétaire là où il le faut (rien d'autre n'est lié à un compte personnel).
2. [Fly](#premier-déploiement) : les deux environnements et leurs secrets GitHub.
3. [Connexion avec Google](#connexion-avec-google) : les deux projets Google Cloud, puis `GOOGLE_CLIENT_ID` dans `fly.qa.toml` et `fly.prod.toml`, et `GOOGLE_CLIENT_SECRET` en secret Fly.
4. [Builds Android](#builds-android) : la clé de signature, le projet Firebase et ses secrets GitHub.

### Connexion avec Google

Facultative pour le serveur, attendue par les tests de recette. L'inscription reste sur invitation : un compte Google ne crée un compte qu'avec un code d'invitation, ou comme premier compte (avec le code d'installation s'il est demandé) ; ensuite il se connecte par son identité Google, quelle que soit devenue son adresse. Une connexion Google dont l'adresse vérifiée est celle d'un compte existant pas encore lié à Google est refusée, quel que soit le fournisseur de l'adresse : ce compte Google n'est peut-être pas celui du propriétaire (une adresse mal tapée à l'inscription) ; le propriétaire se connecte avec son mot de passe et lie Google depuis **Mon compte**.

Chaque environnement a son propre projet Google Cloud, pour que qa et prod aient des utilisateurs de test séparés : **99e Admin** pour prod et **99e Admin QA** pour qa, tous deux créés avec le nouveau compte Google. Dans la [console Google Cloud](https://console.cloud.google.com/) (Google Auth Platform), dans chaque projet :

1. **Écran de consentement OAuth** : type d'utilisateur *Externe*, champs d'application `openid email profile` et, pour le Drive des tickets, `…/auth/drive.file` (non sensible : l'application ne voit que les fichiers qu'elle crée). Pour le publier (sortir du mode *Test*, et laisser n'importe quel compte Google se connecter), la page **Branding** demande la page d'accueil (`https://<app>.fly.dev/`), le lien de la politique de confidentialité (`https://<app>.fly.dev/privacy.html`, de `app/web/privacy.html`) et le domaine autorisé `<app>.fly.dev`. Sans logo et avec ces seuls champs d'application, Google ne demande pas de vérification.
2. **API et services → Bibliothèque** : **Google Drive API** activée, pour le Drive des tickets ; sans elle, relier un Drive échoue (« L'API Google Drive n'est pas activée dans le projet Google Cloud de ce serveur… »). Et **Google Picker API**, pour choisir le dossier du Drive.
3. **Identifiants → ID client OAuth → Application Web**, avec ces origines JavaScript autorisées : l'adresse de l'environnement (`https://99eme-admin.fly.dev` ou `https://99eme-admin-test.fly.dev`), `http://localhost:3000` et `http://localhost`. Le bouton de l'application web ouvre la fenêtre de Google et le serveur échange le code qu'elle renvoie : le client n'a besoin d'aucune URI de redirection. Dans le client, **Ajouter un secret** : Google ne le montre qu'une fois.
4. **ID client OAuth → Android** : un client par package et par clé de signature (un client ne tient qu'un SHA-1). Package `be.scouts99eme.admin` dans 99e Admin, `be.scouts99eme.admin.qa` dans 99e Admin QA (Google refuse le même package et le même SHA-1 dans deux projets) ; clés : la clé release de la CI (voir [Builds Android](#builds-android)) et la clé de debug de chaque machine qui lance `flutter run` (`cd app/android && ./gradlew signingReport`).

Mettez ensuite l'id du client **web** de chaque projet dans `GOOGLE_CLIENT_ID` : dans `fly.prod.toml` (99e Admin) et `fly.qa.toml` (99e Admin QA), section `[env]`, ou dans `compose.yaml`, ou exporté pour `npm start`. Sans lui, la connexion Google est désactivée et ses boutons cachés.

Le secret de ce client va dans `GOOGLE_CLIENT_SECRET` : `fly secrets set --stage GOOGLE_CLIENT_SECRET=… -a 99eme-admin` (et `-a 99eme-admin-test` avec celui de 99e Admin QA), appliqué au déploiement suivant ; ou exporté pour `npm start` ou `compose.yaml`.

Pour choisir le dossier du Drive, chaque projet a aussi une **clé d'API** : **Identifiants → Créer des identifiants → Clé API**, restreinte aux sites web `https://99eme-admin.fly.dev/*` (ou `https://99eme-admin-test.fly.dev/*`) et à la seule Google Picker API. Elle va dans `GOOGLE_API_KEY` : `fly secrets set --stage GOOGLE_API_KEY=… -a 99eme-admin` (et `-a 99eme-admin-test` avec celle de 99e Admin QA). La fenêtre de Google s'ouvre au nom du projet du client web, dont le numéro est le début de son id.

Tant que l'écran de consentement est en mode *Test*, seuls les comptes Google listés dans **Audience → Utilisateurs test** du projet peuvent se connecter avec Google (web et Android), et l'autorisation du Drive relié expire après 7 jours : publiez l'écran avant de relier le Drive de l'unité.

**iOS** : la connexion Google n'y est pas encore branchée (`app/lib/main.dart`) ; on s'y connecte par mot de passe. Pour l'ajouter : un ID client OAuth **iOS** (bundle `be.scouts99eme.admin`) dans le projet 99e Admin, son id en `GIDClientID` et son id inversé en schéma d'URL dans `app/ios/Runner/Info.plist`, puis `PluginGoogleAuth` aussi pour iOS dans `main.dart`.

## Déploiement (fly.io)

Deux environnements, chacun avec sa base de données : **qa** (`https://99eme-admin-test.fly.dev`) et **prod** (`https://99eme-admin.fly.dev`).

Chaque version suit un **pipeline de déploiement** (comme le recommande *Continuous Delivery*, Humble et Farley). Une étape n'accepte qu'une version qui a passé les précédentes.

| Étape | Lancée | Workflow | Ce qu'elle fait |
| --- | --- | --- | --- |
| 1. Commit | à chaque push sur `main` | Deliver | les tests (serveur, application, analyse) ; l'image Docker construite une fois, en parallèle (`ghcr.io/xdeclercq/admin-scouts:<sha>`, elle connaît son commit) ; l'application web y est compilée sur le runner, par la commande du `Dockerfile` |
| 2. Recette (web) | juste après, automatiquement | Deliver | cette image déployée en qa ; le serveur doit répondre avec ce commit ; les tests de recette (`test/acceptance`) tournent contre lui. L'image reçoit alors le tag `qa-<sha>` |
| 3. qa, web et Android | à la main : vous choisissez la version que reçoivent les testeurs | *Deploy to qa* (`deploy-qa.yml`) | le web comme à l'étape 2 (sauté si qa tourne déjà cette version) ; puis, sauf si l'entrée `android` est désactivée, les APK qa et prod construits ensemble depuis ce commit, celui de qa envoyé au groupe Firebase `qa` |
| 4. Mise en production | à la main : c'est l'approbation | *Promote to prod* (`promote.yml`) | la même image (même digest `sha256`) déployée en prod, après un instantané du volume (sauté si prod la tourne déjà) ; sauf si l'entrée `android` est désactivée, l'APK prod construit avec celui testé, envoyé au groupe Firebase `membres` |

- Une pull request ne lance que l'étape 1. Un changement de la seule documentation (fichiers Markdown, `docs/`) ne lance rien.
- *Deploy to qa* accepte toute version qui a passé l'étape 1 : aussi pour revenir à une version antérieure. Chaque push ne déploie en qa que le web : les APK, qui coûtent le plus de minutes Actions, ne sont construits que par *Deploy to qa*.
- **Android est facultatif** aux étapes 3 et 4 (entrée `android`, activée par défaut) : une version peut aller en qa puis en prod sur le web seul.
- **Jamais un serveur plus ancien par erreur** : *Promote to prod* refuse une version qui n'est pas plus récente que celle que tourne la prod (`scripts/newer-than-live.sh`). Remettre une version plus ancienne demande l'entrée `rollback` : `gh workflow run promote.yml -f sha=<sha> -f rollback=true`. Un serveur plus ancien que sa base peut perdre ce que les migrations plus récentes stockent.
- Chaque déploiement et chaque APK envoyé est enregistré comme déploiement GitHub (environnements `qa`, `prod`, `android-qa`, `android-prod`). Les tags de l'image disent aussi où chaque version est allée : `qa` et `qa-<sha>`, `prod` et `prod-<sha>`.
- Seul le propriétaire du dépôt peut lancer *Deploy to qa* et *Promote to prod*.

Pour les lancer à la main : onglet *Actions* → le workflow → *Run workflow*, ou :

```sh
gh workflow run deploy-qa.yml -f sha=<sha>
gh workflow run promote.yml -f sha=<sha>    # sans sha : la version actuellement en qa
```

**Tests de recette** (`npm run acceptance`, avec `BASE_URL` et `REVISION`) : ce que seule l'application déployée peut montrer. Le serveur répond en HTTPS avec le commit déployé, a un compte et la connexion Google, redirige le HTTP, envoie HSTS et les en-têtes de sécurité, sert l'application web et refuse l'API sans session. Avec un compte de test (secrets `ACCEPTANCE_EMAIL` et `ACCEPTANCE_PASSWORD`), il se connecte aussi, lit son profil et se déconnecte ; sans eux, cette partie est sautée. Ce compte est un membre ordinaire de qa, gardé pour ces tests : invitez-le depuis l'écran **Invitations** de qa, puis définissez les deux secrets (GitHub → Settings → Secrets and variables → Actions).

### Premier déploiement

Tant que ces étapes ne sont pas faites, l'étape de recette de *Deliver* échoue sur `main` (pas de jeton Fly, puis pas de compte, puis pas de client Google) : c'est attendu.

1. Installez [flyctl](https://fly.io/docs/flyctl/install/), puis `flyctl auth login`. Il faut aussi `gh auth login`.
2. Créez les deux environnements :

   ```sh
   bash scripts/fly-bootstrap.sh qa
   bash scripts/fly-bootstrap.sh prod
   ```

   Le script crée l'application, son volume `admin_scouts_data` et un `SETUP_CODE` (affiché une seule fois : gardez-le), et enregistre un jeton de déploiement limité à cette application dans les secrets GitHub (`FLY_API_TOKEN_QA`, `FLY_API_TOKEN_PROD`).
3. Relancez *Deliver* sur `main` (ou poussez un commit), attendez le déploiement en qa, puis créez le compte administrateur sur `https://99eme-admin-test.fly.dev` avec le code d'installation de qa.
4. Lancez *Promote to prod* avec `rollback` activé (aucun serveur de prod ne dit encore sa version), puis faites de même sur `https://99eme-admin.fly.dev`.

Si un nom `*.fly.dev` est déjà pris, changez la ligne `app = "…"` de `fly.qa.toml` ou `fly.prod.toml` : les workflows et le script la lisent là (ce README utilise les noms par défaut, et `.github/workflows/android-build.yml` l'adresse de chaque saveur). Les deux fichiers doivent rester identiques, à part `app`, `auto_stop_machines`, `min_machines_running` et `GOOGLE_CLIENT_ID` (vérifié par `scripts/check-fly-configs.sh` dans la CI).

### Restaurer la base de prod

Avant chaque déploiement en prod, le workflow prend un instantané du volume ; Fly en prend aussi un par jour (gardés 14 jours en prod).

```sh
flyctl volumes list --app 99eme-admin                       # id du volume actuel
flyctl volumes snapshots list <volume-id>                   # choisir un instantané
flyctl volumes create admin_scouts_data --app 99eme-admin --region fra --snapshot-id <snapshot-id> --yes
flyctl machine list --app 99eme-admin                       # id de la machine actuelle
flyctl machine clone <machine-id> --app 99eme-admin --attach-volume <new-volume-id>:/data
flyctl machine destroy <machine-id> --app 99eme-admin --force
```

Vérifiez l'application, puis supprimez l'ancien volume (`flyctl volumes destroy <old-volume-id>`).

## Builds Android

La CI construit l'application Android et la distribue par [Firebase App Distribution](https://firebase.google.com/docs/app-distribution), mais pas à chaque push sur `main`.

| Application | Construite par | Depuis | Groupe Firebase |
|---|---|---|---|
| 99e Admin QA (`be.scouts99eme.admin.qa`, serveur qa) | *Deploy to qa* (étape 3 du [pipeline](#déploiement-flyio)), à la main | une version qui a passé la recette | `qa`, juste après le build |
| 99e Admin (`be.scouts99eme.admin`, serveur prod) | le même run, avec le même numéro de version | le même commit | `membres`, par *Promote to prod* une fois que la prod tourne ce commit |

Téléphones ARM 64 bits uniquement. Le numéro de version (*version code*) est le nombre de minutes depuis le 01/01/2026 (UTC) au moment du build : il croît à chaque build, et chaque APK s'installe par-dessus le précédent. Tant que les ids d'application Firebase ne sont pas définis, les jobs Android ne font qu'avertir et le pipeline reste vert.

**Testeurs** : Firebase leur envoie une invitation par e-mail, une fois ; ils installent et mettent à jour par l'application Firebase App Tester ou le lien de l'e-mail. Pour ajouter un testeur : son adresse dans le groupe Firebase (App Distribution → Testeurs et groupes) et, tant que l'écran de consentement Google est en mode Test, comme utilisateur test du projet correspondant (99e Admin QA pour `qa`, 99e Admin pour `membres`).

**Mise en place**, avec le nouveau compte Google :

1. La clé de signature release, une fois, sur votre machine (gardez une copie du fichier et des mots de passe hors de GitHub : elle ne peut pas être remplacée sans réinstaller les applications) :

   ```sh
   keytool -genkeypair -v -storetype PKCS12 -keystore release.p12 -alias release -keyalg RSA -keysize 4096 -validity 10000
   keytool -list -v -keystore release.p12 -alias release   # son SHA-1, pour les clients Android de Google
   ```

2. Un projet Firebase (console.firebase.google.com, avec le nouveau compte ; il peut être celui de Google Cloud « 99e Admin »), avec deux applications Android : `be.scouts99eme.admin.qa` et `be.scouts99eme.admin`. Dans App Distribution, les groupes `qa` et `membres`.
3. Un compte de service avec le seul rôle *Firebase App Distribution Admin*, et sa clé JSON.
4. Dans GitHub → Settings → Secrets and variables → Actions :

| Nom | Type | Contenu |
|---|---|---|
| `ANDROID_KEYSTORE_BASE64` | secret | la clé release (PKCS12), en base64 (`base64 -w0 release.p12`) |
| `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | secret | son mot de passe, l'alias et le mot de passe de la clé |
| `FIREBASE_SERVICE_ACCOUNT` | secret | la clé JSON du compte de service |
| `FIREBASE_APP_ID_QA`, `FIREBASE_APP_ID_PROD` | variable | les ids Firebase des deux applications Android |

## iOS

Le projet iOS (`app/ios`, bundle `be.scouts99eme.admin`) se construit sur un Mac avec Xcode, pour iOS 15 au moins : les paquets ML Kit de l'application (scanner et lecture des tickets, utilisés sur Android seulement) le demandent, et s'installent par Swift Package Manager. Pour lire aussi les tickets sur iOS, il faudra ajouter au projet le modèle `LatinOCRResources.bundle` que décrit `google_mlkit_text_recognition`, puis ouvrir la lecture à iOS dans `app/lib/data/receipt_device_io.dart`. Il n'est pas encore dans le pipeline : la distribution (TestFlight) demande un compte Apple Developer, une équipe de signature dans Xcode, et le client Google iOS décrit dans [Connexion avec Google](#connexion-avec-google).

## Contrôles de sécurité

- **`test/security.test.js`** (lancé par `npm test`, donc par Deliver à chaque pull request) : toute route, sauf celles de connexion, répond 401 sans session, et les routes d'administration répondent 403 à un membre ; chaque réponse porte les en-têtes de sécurité ; les essais de connexion sont limités par adresse, et les mauvais mots de passe par compte, de toute adresse (chaque 10e fait attendre le compte une minute de plus, 15 au plus, oubliés après 12 heures sans essai). Une nouvelle route est couverte sans toucher au test ; une nouvelle route ouverte sans session doit être ajoutée à sa liste, exprès.
- **Le workflow Security** (`.github/workflows/security.yml`) : à chaque pull request et push sur `main`, chaque lundi, et à la main. gitleaks (secrets dans l'historique), osv-scanner (paquets vulnérables de `app/pubspec.lock` et de `ocr/package-lock.json`, et de l'image de prod le lundi), semgrep (motifs risqués du serveur, du Dockerfile et du manifeste Android) et zizmor (workflows, réglages dans `.github/zizmor.yml`).
- **Dependabot** (`.github/dependabot.yml`) : des pull requests hebdomadaires pour les actions et les paquets de l'application.

Rien de tout cela ne remplace la lecture du code : relisez à la main tout changement de la connexion, des sessions ou des droits.

## Sauvegarde

```sh
sqlite3 data/admin-scouts.db ".backup backup.db"                  # avec npm start
docker compose exec app node -e "new (require('node:sqlite').DatabaseSync)('/data/admin-scouts.db').exec(\"VACUUM INTO '/data/backup.db'\")" \
  && docker compose cp app:/data/backup.db ./backup.db             # avec Docker
```

## Mots de passe courants

`server/common-passwords.txt` liste les mots de passe refusés à l'inscription et au changement, comparés sans majuscules : ceux de 8 caractères ou plus, en minuscules, de trois listes des plus courants.

- `10k-most-common.txt` et les 10 000 premières lignes de `Dutch_common-pasword-list.txt`, de SecLists (https://github.com/danielmiessler/SecLists, `Passwords/Common-Credentials/`), licence MIT, Copyright (c) 2018 Daniel Miessler.
- `french_passwords_top20000.txt`, de Richelieu (https://github.com/tarraschk/richelieu) par Maxime Alay-Eddine et Paul Barbaste, licence CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/).

Leurs licences sont dans `server/common-passwords.LICENSE.md`.

## Mot de passe oublié

Un administrateur génère un mot de passe temporaire depuis **Utilisateurs**, ou en ligne de commande, sur le serveur :

```sh
npm run reset-password -- prenom@example.be
flyctl ssh console -a 99eme-admin -C "npm run reset-password -- prenom@example.be"   # sur Fly
```
