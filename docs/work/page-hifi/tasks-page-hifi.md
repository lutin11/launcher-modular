# Tâches — page Télécommande Hi-Fi

**Fonctionnalité** : `page-hifi` · Spécifications :
`specifications-page-hifi.md` · Design : `design-page-hifi.md` · Journal :
`avancement-page-hifi.md`.

Les tâches sont dans l'ordre d'exécution. Rien de la partie « Code » ne commence
avant que les questions Q1–Q4 des spécifications aient une réponse, et avant que
la sonde d'écriture (T3) ait statué sur les commandes non prouvées.

## 0. Décisions à obtenir du mainteneur

- [ ] Q1 — widget d'accueil « radio du salon » dans ce lot, ou page seule.
- [ ] Q2 — préréglages : tenter l'activation de la navigation (`nav.caps`, une
      écriture), ou rester hors du lot.
- [ ] Q3 — nombre réel d'appareils à piloter (change l'ordre de la liste et
      l'utilité de la vue « toutes les zones »).
- [ ] Q4 — rafraîchissement spontané pendant que la page est à l'écran, ou
      uniquement à la demande (comme Kodi).
- [ ] Autorisation écrite pour T3 : la sonde éteint et rallume chaque radio, et
      change de source avant de la remettre.

## 1. Preuve avant code

- [ ] T1. Recopier les réponses réellement reçues des deux appareils dans
      `tools/tests/fixtures/` (scalaires, liste de sources des deux modèles,
      réponse `FS_NODE_DOES_NOT_EXIST`, réponse `FS_NODE_BLOCKED`, réponse
      d'erreur de transport) — elles sont dans
      `design-page-hifi.md` §1.1.
- [ ] T2. Écrire `tools/tests/hififsapi.test.mjs` **avant** `qml/pages/hifi/FsApi.js`
      (harnais existant `node tools/tests/run.mjs`) :
      construction de chaque URL (`GET/`, `SET/`, `LIST_GET/`, `LIST_GET_NEXT/`,
      clé initiale `4294967295`), échappement des valeurs, analyse des corps
      (`FS_OK` scalaire `u8`/`u32`/`c8_array`, les cinq statuts d'erreur, absence
      de `value`), pagination jusqu'à `listend` sans doublon ni item perdu,
      curseur de volume borné par `volumeSteps`, refus d'un `200` dont le corps
      n'est pas `FS_OK`.
- [ ] T3. Écrire `tools/debug/hifi-control-check.sh` et la faire tourner sur les
      deux appareils **avec l'accord de T0**, pour établir ce que valent
      `SET/netRemote.sys.power`, `SET/netRemote.sys.mode` et
      `SET/netRemote.sys.audio.mute` (état lu, écriture, relecture, remise à
      l'état lu). Elle doit se prouver elle-même : un mutant copié doit être
      refusé, et elle sort `exit 1` sans rapport, comme les autres sondes de
      `tools/debug/`. Le PIN n'apparaît jamais dans sa sortie.
- [ ] T4. Consigner le résultat de T3 dans `design-page-hifi.md` §1.2 : pour
      chaque commande, « prouvée sur les deux », « prouvée sur une seule » ou
      « refusée ». Une commande refusée sort du périmètre des spécifications,
      avec une ligne dans `avancement-page-hifi.md`.

## 2. Modèle pur (sans écran)

- [ ] T5. `qml/pages/hifi/HiFiConfig.js` (`.pragma library`) : modèle
      d'instance (`id`, `name`, `host`, `pin` sous le nom de clé `password`,
      `radioId`, `label`), `fromConfig`/`toConfig`, tolérance aux entrées
      cassées.
- [ ] T6. `tools/tests/hifihificonfig.test.mjs` : aller-retour de configuration,
      entrée sans nom, entrée sans hôte, instance dupliquée, aucune instance.
- [ ] T7. `qml/pages/hifi/FsApi.js` : la grammaire, le seul endroit qui la
      connaît ; sortie typée `{ ok, value, status, items, listEnd }`. Vérifié
      par T2, pas par la QML.

## 3. Page et réglages

- [ ] T8. `qml/pages/HiFi.qml` : liste des appareils (aucune connexion avant le
      choix d'un appareil), vue commandes, ligne d'état, bouton Rafraîchir,
      en-tête partagé (`headerTitle`, `headerActions`) — patron
      `qml/pages/Kodi.qml`.
- [ ] T9. `qml/pages/hifi/InstanceList.qml` : une rangée par appareil avec son
      nom et sa dernière connaissance d'état ; un appareil injoignable reste
      visible et le dit.
- [ ] T10. La file de requêtes à un seul envoi en vol, `tag` par requête, délai
      entre écritures, **fusion des demandes de volume** successives (dernière
      valeur gagnante) ; annulation de la file quand on quitte la vue.
- [ ] T11. Les commandes du lot : marche/arrêt, volume (curseur borné par
      `volumeSteps` + touches − / +), muet, source (liste construite à partir de
      `caps.validModes`, libellés de l'appareil), affichage station + morceau.
- [ ] T12. Les états de `specifications-page-hifi.md` §3 : demande en cours,
      appareil injoignable avec horodatage de la dernière connaissance, code
      refusé avec accès aux réglages, commande inconnue de l'appareil masquée.
- [ ] T13. `qml/pages/hifi/Settings.qml` : liste des appareils, nom obligatoire,
      adresse, code (via `SecureStore`, refus d'enregistrer si `keyReady()` est
      faux), bouton Tester distinguant « injoignable » de « code refusé »,
      version du firmware affichée en diagnostic.
- [ ] T14. Brancher la page au lanceur : entrée dans la liste des pages,
      `PageRequirements.js` (la page est inutilisable sans appareil configuré),
      `tutorialTargets` si la visite guidée doit en parler.
- [ ] T15. Tous les textes visibles via `i18n.tr`, sans couleur codée en dur
      dans une chaîne traduisible.

## 4. Tests et vérification

- [ ] T16. `node tools/tests/run.mjs` — tout vert, y compris T2 et T6.
- [ ] T17. `sh tools/debug/connections-syntax-check.sh` sur l'arborescence de
      travail.
- [ ] T18. `clickable build` puis `tools/debug/qml-compile-check.sh` sur
      `ubuntu-touch-24.04-1.x` **et** sur la cible 20.04 (arbre de build du même
      framework que l'image de sonde).
- [ ] T19. `sh tools/debug/doc-line-check.sh` et `python3
      tools/debug/doc-line-drift.py` en même temps que le code, si des citations
      de lignes existent dans ce dossier.
- [ ] T20. Desktop contre **les deux radios réelles**
      (`CLICKABLE_FRAMEWORK=ubuntu-touch-24.04-1.x clickable desktop`) : les
      deux appareils, les cinq états, la rotation, l'orientation paysage,
      l'arrachement réseau en cours de commande.
- [ ] T21. `docs/UI_VALIDATION.md` coché, checklist recopiée avec ✓/✗/N/A dans
      le rapport de livraison.
- [ ] T22. Appareil réel : validation manuelle, en particulier les écritures que
      T3 n'aurait pas pu trancher. Le rapport distingue explicitement ce qui
      n'a pas été vérifié là.

## 5. Documentation

- [ ] T23. `docs/ARCHITECTURE.md` : la page dans la liste des pages, avec son
      contrat (aucune logique dans la QML qui ne soit pas déjà ailleurs ;
      `FsApi.js` comme frontière du protocole).
- [ ] T24. Mode d'emploi côté utilisateur : la page de réglages
      (`qml/pages/hifi/Settings.qml`) porte l'aide et l'« About this page », y
      compris la façon de trouver le code de l'appareil — c'est là que
      l'utilisateur le lit, pas dans `docs/` (`docs/README.md` §2).
- [ ] T25. Si une découverte nouvelle du protocole est faite en codant, elle est
      écrite dans `design-page-hifi.md` §1 avec la commande qui la prouve, pas
      seulement dans le code.
- [ ] T26. Traductions : vérifier que rien n'échappe à `i18n.tr` ; les `.po` ne
      sont pas modifiés à la main (Weblate).

## 6. Suite naturelle (pas de ce lot)

- [ ] Widget d'accueil « zone salon » (station en cours, volume, marche/arrêt).
- [ ] Minuterie d'arrêt (`sys.sleep`) et égaliseur (`eqPreset`, bass, treble).
- [ ] Préréglages et arbre de navigation (`nav.caps`, `nav.list`,
      `nav.action.selectPreset`) si Q2 est confirmé.
- [ ] Troisième appareil d'une autre marque : à condition de le sonder d'abord,
      comme ici.
