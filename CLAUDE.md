# Travailler sur 99e Admin

- L'interface est en français ; le code, ses commentaires et les messages de commit sont en anglais ; la documentation (README, ce fichier, `docs/`) est en français.
- Un texte que lit un membre est écrit en français dans le code, avec l'apostrophe typographique (’) et les guillemets « » ; les messages d'erreur du serveur passent par `errorText` (`app/lib/ui/messages.dart`), qui traduit le code d'erreur.
- On tutoie les animateurs, la Route et le staff d'unité : l'interface, les notifications et les e-mails qui leur vont. On vouvoie les parents, l'acheteur d'une vente, les tiers extérieurs à l'unité et le public (`app/web/privacy.html`). Un e-mail qui part aux uns et aux autres a les deux formes (`server/dues-email.js`, `server/reminder.js`).
- L'aide des membres (`app/web/aide`) suit l'application : un changement que voit un membre met à jour la page de son module dans le même commit. La page d'un module porte le nom de son adresse (`/rooms`, `rooms.html`), que le bouton « Aide » de la barre ouvre, et a sa carte dans `index.html` ; toute adresse y finit par `.html`, car `app/web/sw.js` prend une adresse sans extension pour une page de l'application.
- Tout changement du schéma de la base est une nouvelle entrée de `MIGRATIONS` (`server/db.js`) : une migration déjà déployée ne change plus.

Vérifications avant de pousser : `npm test`, puis `cd app && flutter analyze && flutter test`.

## Livrer : directement dans `main`

Par défaut, le travail fini va dans `main`, sans qu'on le demande : ne poussez pas de branche de travail et n'ouvrez pas de pull request. Travaillez sur une branche `main` locale qui suit `origin/main`, commitez, rebasez sur `origin/main`, lancez les vérifications, puis poussez `main` en avance rapide. Jamais de commit de fusion.

```sh
git fetch origin main
git checkout -B main origin/main   # au début, avant tout changement
git rebase origin/main
# les tests du serveur (npm test) et de l'application (cd app && flutter analyze && flutter test)
git push origin main   # en avance rapide seulement ; s'il est refusé, fetch et rebase à nouveau
```

Ne poussez une branche que si on le demande.

## Qui commite

Chaque commit a pour auteur et pour committer la personne qui mène la session, jamais Claude.

Avant le premier commit, lancez `git var GIT_AUTHOR_IDENT` et `git var GIT_COMMITTER_IDENT` et dites en une ligne sous quel nom vous allez commiter. Contrairement à `git config`, ils voient aussi les variables `GIT_AUTHOR_*` et `GIT_COMMITTER_*`.

- S'ils montrent tous deux le nom d'une personne, commitez tel quel, sans `--author`. Dans une session cloud, le nom vient des variables `GIT_AUTHOR_NAME`, `GIT_AUTHOR_EMAIL`, `GIT_COMMITTER_NAME` et `GIT_COMMITTER_EMAIL` de l'environnement cloud.
- Si l'un échoue ou montre `Claude <noreply@anthropic.com>`, demandez qui mène la session, en proposant les noms que l'historique connaît déjà (`git log --format='%an <%ae>' | sort | uniq -c`).

## Les commentaires dans le code

Un commentaire dit seulement le pourquoi que le code ne peut pas montrer : une contrainte, un cas limite, d'où vient un nombre. Il ne répète jamais un nom ou une ligne, et il n'y a pas de séparateurs de sections. La règle que rencontre un membre va dans le nom du test et dans le message de commit, pas dans un paragraphe au-dessus de la fonction.

## D'abord ranger

Quand un changement ne rentre pas dans le code tel qu'il est, restructurez d'abord, dans un commit à part qui ne change rien de ce que voit un membre, puis faites le changement. Ne restructurez que le code que le changement touche ; une restructuration plus large se propose d'abord, elle ne se fait pas d'office.

## Avant la relecture

Avant toute relecture, relisez votre propre diff pour les quatre façons dont le code d'agent pourrit :

- une fonction, un analyseur, une requête ou une règle réécrits alors que le code en a déjà un pour ce cas : lisez le code voisin avant d'écrire ;
- une valeur manquante cachée derrière une valeur par défaut, un test de nullité sur ce qui ne peut pas être nul, un try/catch autour de ce qui ne peut pas lever d'exception ;
- de la généralité, un cache ou une indirection pour un problème que 99e Admin n'a pas ;
- des noms, une gestion d'erreurs ou un style asynchrone étrangers au fichier.

## Où va le test d'une correction

Le test d'une correction passe par l'étape la plus extérieure que traversent les vraies données (la route que l'application appelle, l'écran qui affiche la réponse), pas seulement par la fonction qui a changé, pour qu'il échoue comme le membre a vu le bug.

Un test du serveur envoie le corps que l'application envoie vraiment, jamais une clé que l'application laisse de côté.

## La sécurité

Une nouvelle route est fermée par défaut (`auth: 'user'`) ; une route d'administration est sous `/api/admin` avec `auth: 'admin'` ; `test/security.test.js` le vérifie pour toutes. Une route ouverte sans session s'ajoute exprès à la liste de ce test.
