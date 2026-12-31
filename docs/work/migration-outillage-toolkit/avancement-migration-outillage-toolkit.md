# Avancement — migration de l'outillage de débogage vers le dépôt toolKit

## Décisions de l'utilisateur (31 décembre 2026)

- **Les sondes restent** dans launcherModular : les sondes de non-
  régression du code de l'app, y compris celles que la CI ne lance pas,
  sont considérées comme des tests, pas comme du débogage.
- **Copie simple** vers toolKit, sans transport d'historique git
  (l'historique reste dans le dépôt launcherModular). toolKit n'avait
  aucun commit, local ni distant.
- **Nettoyer aussi les journaux** `docs/work/*` (contrairement à la
  recommandation initiale qui les laissait figés).
- **toolKit doit être mentionné** dans la doc du launcher (c'est un dépôt
  à connaître), **sans jamais être un prérequis**. Son rôle attendu va au
 -delà des scripts : un environnement de test (faux Nextcloud, faux Kodi,
  faux serveur RSS…) pour des tests fonctionnels en environnement de
  test.
- Licence toolKit : **GPL-3.0**, copyright lutin11.
- `sessionStrix` (4,9 Mo, committé) : **supprimé**.

## Faits consignés pendant le chantier

- Le faux serveur Kodi `/tmp/opencode/kodifake/server.py` cité par le
  chantier `kodi-navigation-lecture` **n'existe plus sur le disque** ;
  le faux serveur RSS et le faux OpenWeatherMap du « toolkit de démo »
  n'ont pas été retrouvés non plus. Ils sont inscrits « à fournir » dans
  l'inventaire toolKit.
- Le faux radio Frontier Silicon `hifi_fake_radio.py` existe encore dans
  `/tmp/opencode/` ; il rejoint `mocks/`.
- `xraise.py` portait un `sys.path` codé en dur vers
  `/home/david/Documents/workspace/launcher-modular/tools/debug` :
  corrigé vers le répertoire du script lors de la copie.
- `hifi-nodes-check.sh` validait son extraction sur la fixture réelle
  `tools/tests/fixtures/hifi/list-validmodes-majority.xml` : une copie
  suit les sondes dans `toolKit/hifi/fixtures/`.
- La CI (`main.yml`) lance six scripts de `tools/debug/` : ces six-là
  sont restés (règle d'indépendance), le job `verify` est inchangé.
- Accident d'exécution consigné par honnêteté : une passe de
  remplacement lancée sous zsh (qui ne découpe pas les listes de mots
  comme bash) a corrompu les documents visés avec un motif de
  substitution à capture vide. Tout a été restauré depuis git
  (`git checkout`, aucune perte — les seules modifications en cours
  étaient les miennes) et rejoué sous bash ; les deux fichiers de
  chantier non suivis, seuls corrompus hors suivi, ont été réécrits
  intégralement. Un fichier résidu de `perl -i`
  (`docs/work/page-hifi/XXPa2dQu`) a été retiré.
- Deux références échappaient au motif préfixé et ont été corrigées à
  la main : une occurrence nue `qsettings_variant.py dump page` dans
  `avancement-kodi-navigation-lecture.md`, et le commentaire de la
  sonde `tools/debug/delegate-scope-check.sh` qui citait le runbook.
- L'asset livré `demo-forecast.xml` et le script qui le régénère
  portent désormais le même renvoi : `toolKit/demo/make-demo-forecast.py`.
