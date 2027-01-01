# Tâches — Événements du calendrier Nextcloud

Coché = fait et vérifié par la commande indiquée. Voir
`design-calendrier-evenements-nextcloud.md` pour les choix techniques et
`avancement-calendrier-evenements-nextcloud.md` pour les décisions.

## 1. Bug « rien ne se passe » à l'ajout

- [x] Relire le câblage complet (`headerActions` → `openNewEvent` →
      `saveEvent` → `createEventIn` → PUT) : cohérent, aucune cause unique sur
      le papier — la suite traite les trois défauts réels qui produisent ce
      symptôme
- [x] Message d'erreur d'enregistrement déplacé hors de la `Flickable`, juste
      au-dessus des boutons, visible seulement quand il y a un texte ; le
      dialogue reste ouvert à tout échec (validation ou serveur)
- [x] `parseDateTime` combiné avec le constructeur local `Date` (plus de
      `new Date("yyyy-MM-ddTHH:mm:00")`), heures et minutes invalides refusées
- [x] `toolKit/mocks/caldav-mock.py` : défi `WWW-Authenticate` sur 401
      (vérifié : `python3 -m py_compile`, puis `curl` → 401 avec défi sans
      identifiants, 207 avec)
- [x] Reproduire sur desktop avec le mock et confirmer la cause vécue par le
      mainteneur : reproduit avec le code d'origine, cause racine = le
      `Repeater` de l'en-tête qui réduit `action` à `undefined` (fix dans
      `Main.qml`, détail dans l'avancement)
- [ ] Cycle créer → réapparaît → modifier prouvé sur desktop (PUT 201, refresh,
      PUT `If-Match`) ; **supprimer reste à prouver** — le clic synthétique
      n'atteint pas le bouton du dialogue de confirmation (à refaire à la main
      sur desktop ou appareil)

## 2. Fermeture au clic hors du dialogue

- [x] `eventDialog` : `__closeOnDismissAreaPress: false` (Annuler, Enregistrer
      en cas de succès et la suppression restent les seules sorties)
- [x] Vérifié d'un vrai clic (desktop, `toolKit/x11/xact.py`) : clic dans le
      voile → dialogue reste ouvert ; Annuler et Escape le ferment

## 3. Refonte « Durée »

- [x] `qml/pages/nextcloudcalendar/Duration.js` (`.pragma library`, logique
      pure : `PRESET_MINUTES`, `DEFAULT_MINUTES`, `EDIT_MODE`,
      `ALL_DAY_START_TIME`/`ALL_DAY_END_TIME`, `isChoice`, `initialChoice`,
      `applyChoice`, `displayTimes`, `keepsAllDay`, `exclusiveEnd`)
- [x] Rangée « Durée * » : six pastilles (journée entière, 30/60/90/120 min,
      personnalisé) dans un `Flow`, style des boutons de mode de la page,
      `Accessible.name`, `activeFocusOnTab`, activation clavier + `FocusFrame`
- [x] Lignes date + heure début/fin visibles seulement en « personnalisé » ;
      switch « All day », `applyAllDay` et l'import `QtQuick.Controls 2.2`
      retirés ; hauteur de la zone défilante qui suit les rangées
- [x] `openNewEvent` : créneau par défaut appliqué au jour regardé à 09:00 ;
      `openEvent` : toujours « personnalisé » ; `setDurationChoice` et
      `saveEvent` calculent début/fin par `applyChoice`
- [x] Édition d'une journée entière : dernier jour inclusif affiché
      (`displayTimes`) et journée conservée à l'enregistrement tant que les
      heures ne sont pas touchées (`keepsAllDay`)
- [ ] Captures des trois états (création sur un créneau, journée entière,
      personnalisé en édition) et clics réels sur chaque pastille (desktop)

## 4. Champs obligatoires

- [x] Astérisque sur « Titre * » et « Durée * », hors de la chaîne traduite,
      sans HTML
- [x] Validation dans l'ordre des astérisques : titre non vide, choix de durée
      applicable, date/heure valides, fin après début — chaque refus affiche
      `eventError` et garde le dialogue ouvert
- [ ] Rendu de l'astérisque et des libellés dans une traduction longue
      (allemand) sur desktop

## 5. Client CalDAV journée entière

- [x] `isAllDayValue` : valeur de `DTSTART` à 8 chiffres = journée entière, avec
      ou sans le paramètre `VALUE=DATE` (remplace le test `indexOf("T")`)
- [x] Défaut sans `DTEND` : lendemain à minuit (exclusive) pour une journée,
      une heure pour un timé ; `parseDurationMillis` lit `DURATION` et passe
      avant le défaut, refus des années/mois
- [x] `buildEventIcs` : `DTEND;VALUE=DATE` jamais égal au jour de départ
      (minimum lendemain), fin plus lointaine conservée

## 6. Tests CalDAV journée entière

- [x] Infrastructure `tools/tests/` : `run.mjs` + `harnais.mjs` (node 22 sur
      l'hôte, zéro dépendance, chargement d'une `.pragma library`)
- [x] `caldav.test.mjs` : 13 cas (les deux formes serveur, sans `DTEND`, avec
      `DURATION`, fin de mois, non-régression timé, aller simple écriture →
      lecture, `DTEND` exclusif défensif, `DURATION`)
- [x] `node tools/tests/run.mjs caldav` → 13/13

## 7. Test du créneau par défaut

- [x] `duration.test.mjs` : 15 cas, dont le créneau par défaut (60 min) et ce
      qu'il produit à l'ouverture du dialogue, chaque preset, journée exclusive,
      « personnalisé » passe-plat, choix invalides, aller-retour édition →
      enregistrement d'une journée
- [x] `node tools/tests/run.mjs duration` → 15/15 ;
      `node tools/tests/run.mjs` → 28/28

## 8. Documentation

- [x] `docs/ARCHITECTURE.md` : page `NextcloudCalendar`, bibliothèques
      JavaScript pures, tests `tools/tests/`, invariant `DTEND` exclusif dans
      §12
- [x] `toolKit/docs/DEBUG_README.md` : §6.1ter, comment lancer les tests JS
- [x] `docs/README.md` : ligne pour `docs/work/` dans la cartographie
- [ ] `docs/UI_VALIDATION.md` recochée dans le rapport de livraison (les
      contrôles d'exécution restent à faire sur desktop et sur l'appareil)
- [x] Ce fichier et `avancement-calendrier-evenements-nextcloud.md` à jour

## 9. Robustesse réseau (12 décembre)

- [x] `NetworkHelper::sendRequest` : délai maximal de 30 s (`QTimer` enfant du
      reply, `abort()`), l'abandon passe par le `finished` existant et remonte
      en statut 0 — plus d'écran bloqué sur « chargement »
- [x] Modèle : statut 0 → « Le serveur n'a pas répondu (délai dépassé ou
      erreur de connexion) » au lieu de « HTTP 0 » (liste et lecture)
- [x] Réglages : un serveur muet affiche `lastError` en rouge, plus
      « No calendar found »
- [ ] Comportement réel en veille / perte de réseau sur l'appareil (le timeout
      doit rendre la main en 30 s avec le message)
