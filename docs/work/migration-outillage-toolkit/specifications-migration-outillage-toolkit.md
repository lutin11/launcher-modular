# Spécifications — migration de l'outillage de débogage vers le dépôt toolKit

## Quoi

Le dépôt launcherModular contient aujourd'hui, mêlés aux sources du
projet, deux familles d'outils :

- ce qui **vérifie le projet** (tests du JavaScript embarqué, sondes de
  non-régression exécutées ou non par la CI) ;
- ce qui sert au **débogage sur le poste du mainteneur** (pilotage de
  l'application desktop, édition du profil de test, serveurs factices,
  sondes matériel radio).

La demande : ne garder dans launcherModular que le nécessaire au projet
et à ses tests, et migrer l'outillage de débogage vers le dépôt toolKit
(`github.com/lutin11/clickable_debut_tool_kit`).

## Pour qui

Le mainteneur et tout contributeur : le dépôt du projet doit se lire
comme un projet applicatif, l'outillage de debug a son dépôt propre.

## Règles métier (validées par le demandeur)

1. **launcherModular reste indépendant** : il doit continuer de builder
   en local et sur la CI sans que toolKit soit présent. Tout outil
   invoqué par la CI ou nécessaire aux tests reste donc dans le dépôt.
2. **Les sondes de non-régression restent** dans launcherModular, qu'elles
   soient lancées par la CI ou à la main (elles testent le code de
   l'application).
3. **La documentation de launcherModular ne référence plus un outil
   absent** : les mentions des outils migrés nomment l'outil et son dépôt
   d'accueil (toolKit), jamais un chemin inexistant. toolKit doit être
   mentionné — c'est un dépôt à connaître — sans jamais être un
   prérequis de build ou de test.
4. **toolKit tient un fichier décrivant tous les outils et leur
   utilisation**, et a vocation à héberger un environnement de test
   (faux Nextcloud, faux Kodi, faux serveur RSS…) utilisable pour des
   tests fonctionnels en environnement de test.
5. Les journaux de chantiers (`docs/work/*`), eux aussi, voient leurs
   références d'outils nettoyées.
6. Le fichier parasite `sessionStrix` (export de session de 4,9 Mo
   committé par erreur) est supprimé.
7. toolKit est sous licence GPL-3.0 (les outils déplacés viennent d'un
   projet GPL-3.0), copyright lutin11.

## Hors périmètre

- Reconstruction du faux serveur Kodi (`kodifake/server.py`, perdu avec
  `/tmp`) et du faux serveur RSS : consignés comme « à fournir » dans
  l'inventaire toolKit, pas écrits dans ce chantier.
- Déplacement des sondes de la CI (interdit par la règle 1).
- Ajout d'en-têtes licence dans les fichiers source déplacés (statu quo).
