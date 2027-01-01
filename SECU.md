# SECU.md — Sécurité de Launcher Modular

Document de référence de l'audit de sécurité (novembre 2026) et de son
traitement. Les faiblesses historiques restent décrites dans
`docs/KNOWN_ISSUES.md` §1 ; ce fichier donne l'état après corrections et les
limites assumées.

Contexte assumé (voir `docs/ARCHITECTURE.md` §10) : l'application est
`unconfined` (template AppArmor), décision documentée et acceptée en revue
OpenStore parce que l'exécution de commandes et l'inventaire des paquets sont
le cœur de la fonctionnalité. Ce document ne re-flagge pas ce choix mais ses
conséquences. Note : les `policy_groups` déclarés dans
`launchermodular.apparmor` sont ignorés sous le template `unconfined`
(inoffensif mais trompeur).

## Périmètre d'environnement

Les corrections s'appliquent sur les trois familles de cibles du projet :

- **Ubuntu Touch / Lomiri** (frameworks 24.04-1.x et 20.04, click) : chemin
  `phablet` + `click unregister` inchangés, protégés par
  `Platform.canUninstallApps`.
- **deb (Ubuntu, Linux Mint)** et **rpm (Mageia, Fedora)** (paquets desktop,
  `packaging/desktop/` et `packaging/rpm/`) : aucune dépendance nouvelle ;
  tout repose sur Qt5 et OpenSSL déjà requis.

## État des points audités

### S1. Élevée — sudo : prompt, placeholder, allow-list — CORRIGÉ
- La comparaison binaire `"[sudo] password for phablet: "`
  (`plugins/Terminalaccess/terminalaccess.cpp`) est remplacée par une regex
  `\[sudo\] password for [^:]*:` et l'environnement des commandes filles force
  `LC_ALL=C` : le prompt d'authentification sudo fonctionne avec **n'importe
  quel compte** et **n'importe quelle locale** (Ubuntu, Mint, Mageia, Fedora
  en français comme en anglais).
- Le placeholder du dialogue d'authentification n'affiche plus le mot de passe
  par défaut ; titre et libellés passent par `i18n.tr`
  (`qml/pages/Home.qml`).
- **Allow-list** : `Terminalaccess.isCommandAllowed()` (C++) refuse tout
  opérateur shell (`; | & \` $ < > ( ) { } * ? ! ' "`), tout métacaractère et
  tout binaire hors liste (`reboot`, `poweroff`, `halt`, `shutdown`, `sync`,
  `uptime`, `date`, `df`, `free`, `ls`, `echo`, `hostname`, `uname`). Elle est
  appliquée à l'exécution des actions `terminal:///` (`qml/pages/Home.qml`)
  **et** à la création d'icônes personnalisées (`qml/Main.qml`).
  L'utilisateur peut désactiver ce garde-fou par un interrupteur explicite
  **« Mode développeur »** (Réglages → Général) ; un message traduit explique
  le refus sinon.
- Le `package_name` issu des fichiers `.desktop` est validé par
  `^[A-Za-z0-9._+-]+$` avant concaténation dans `click unregister` ; les
  métacaractères d'un `.desktop` malveillant ne peuvent plus être exécutés.
- Résiduel assumé : `sudo -S` via stdin reste le mécanisme (pwexec/pkexec
  envisagé à terme) ; le mot de passe est saisi dans un champ masqué et n'est
  jamais journalisé.

### S2. Élevée → traitée — SecureStore : fail-open supprimé — CORRIGÉ
- `encrypt()` ne renvoie **plus jamais** le texte clair : en cas de clé ou d'IV
  indisponible, il renvoie une chaîne vide et l'appelant refuse l'enregistrement
  (`plugins/SecureStore/securestore.cpp`).
- Une clé non persistable n'est plus utilisée comme clé de session éphémère
  (perte de données assurée au redémarrant) : `SecureStore` refuse de
  fonctionner tant que la clé n'est pas sauvegardée, et les pages de réglages
  (Kodi, TVHeadend, Nextcloud dossiers, Nextcloud agenda, clé OpenWeatherMap)
  affichent un message d'erreur traduit au lieu d'écrire en clair.
- Liste explicite des clés sensibles (`launchermodular.isSensitiveKey`) :
  clés contenant `password` (compatibilité) **plus** `apiOpenWeatherMap`.
- **Migration** : `migrateCredentials()` chiffre au premier démarrage la clé
  API OpenWeatherMap stockée en clair par les versions antérieures, en plus des
  mots de passe Nextcloud déjà migrés. Les valeurs historiques en clair
  restent lisibles (comportement « legacy » inchangé) jusqu'à leur migration.
- Nettoyage mémoire (`OPENSSL_cleanse`) des buffers de texte clair, du buffer
  chiffré et de la clé dans le destructeur.
- Limite structurelle documentée : la clé (0600) vit dans le même profil que
  les données chiffrées ; un attaquant ayant lu tout le profil peut déchiffrer.
  Sans phrase de passe utilisateur, c'est le plafond de ce mécanisme ; il
  protège un fichier de settings copié, pas un accès au compte.

### S3. Moyenne — transports — CORRIGÉ
- Les prévisions météo passent en `https://api.openweathermap.org`
  (`qml/widgets/Weather.qml`) ; la clé API n'est plus jamais envoyée en clair
  (et est désormais chiffrée au repos).
- Avertissements visibles (rouge, traduits) dans les réglages Kodi, TVHeadend
  et Nextcloud quand une URL `http://` héberge des identifiants et que l'hôte
  n'est pas local (localhost, `.local`, 127/8, 10/8, 192.168/16, 172.16-31/12)
  ; la recommandation d'« app password » Nextcloud dédié est en place.
- Limite de taille des réponses HTTP : `NetworkHelper.sendRequest` coupe la
  réponse au-delà de 8 Mo (`plugins/NetworkHelper/networkhelper.cpp`) ;
  schèmes http/https et `NoLessSafeRedirectPolicy` déjà en place.

### S4. Moyenne — ouverture d'URL sans validation de schème — CORRIGÉ
Nouveau facteur commun `qml/helpers/UrlGuard.js` :
- `Rss.qml` : seules les URL `http/https` d'un flux distant sont ouvertes.
- `TvGuide.qml` : les streams d'une playlist m3u distante sont limités à
  `http/https/rtsp/rtmp` (jamais `file:` ni un gestionnaire local).
- Icônes personnalisées : schème validé **à la création** (website ⇒
  http/https) et **à l'exécution** (`browser:///` ⇒ http/https) ; les actions
  persistées ou importées avec un schème exotique sont refusées avec un message
  traduit.
- `internal:///` : restreint aux pages livrées avec le launcher
  (`UrlGuard.BUNDLED_PAGES`) et aux fichiers présents dans
  `~/.launchermodular/pages/` ; plus aucun chemin QML arbitraire (anti
  `../`).
- `isLocalHostUrl()` ne pilote **que** l'avertissement « ce serveur est atteint
  en http non chiffré » des trois pages de serveur (agenda Nextcloud, fichiers
  Nextcloud, TvHeadend) : les champs enregistrent de toute façon ce que
  l'utilisateur a tapé. Il jugeait les plages privées sur des préfixes de nom, ce
  qui taisait l'avertissement pour un nom public façon `10.evil.example`, et
  cassait `[::1]` en deux ; il juge désormais les octets et lit un littéral IPv6
  entre ses crochets (`docs/KNOWN_ISSUES.md` §4.14, corrigé le 27 décembre). La
  règle est tenue par `tools/tests/urlguard.test.mjs`, **montrée en échec sur le
  code d'avant**.
- `hostOf()` coupait l'autorité au premier `/` seulement : un « @ » placé dans
  le fragment ou la requete (`http://evil.com#@127.0.0.1`) etait lu comme un
  usager et laissait `127.0.0.1` comme hote — l'avertissement « http non
  chiffre » se taisait pour un hote public. Il coupe desormais a `/`, `?` ou
  `#` (RFC 3986), et `isPrivateIpAddress()` refuse les octets a zero initial
  que les resolveurs lisent en octal (`010` = 8, public). Test
  `hostOf: la requete et le fragment ne sont pas l'autorite`, rouge avant
  correction (revue PR #37, 1er janvier 2027).
- `hostOf()` / `hasHttpHost()` (ajoutés le 27 décembre) ne sont **pas** une
  frontière de sécurité : ils disent si une adresse nomme un hôte, pour que la
  boucle d'envoi des flux (`qml/pages/Rss.qml`) n'envoie pas une requête qui ne
  répondra jamais et que `RssModel.save()` n'enregistre pas une ligne vide. La
  frontière reste `isHttpUrl()` / `isStreamUrl()` devant `Qt.openUrlExternally`.
  `hostOf` est partagé avec `isLocalHostUrl()` pour que les deux règles coupent
  l'autorité au même endroit.
- Résiduel faible assumé : appels `Qt.openUrlExternally` sur des données
  purement locales (notes, images, widgets contacts/historique), déjà
  créées par l'utilisateur lui-même.

### S5. Faible — CalculatorHelper — CORRIGÉ (durcissement)
- La regex refuse désormais les newlines (`\s` → espace uniquement) :
  l'expression évaluée par `QJSEngine` est strictement mono-ligne et sans
  lettre, accolade ni guillemet (`plugins/CalculatorHelper/calculatorhelper.cpp`).

### S6. Élevée (conception) — pages et icônes tierces = exécution de code — ATTÉNUÉ
- Contrat conservé (demandé, cf. `AGENTS.md` règle 2) mais rendu explicite :
  - confirmation traduite avant l'ajout d'une page de
    `~/.launchermodular/pages/` (« Une page personnelle est un programme… ») ;
  - journal local horodaté des ajouts exécutables :
    `~/.launchermodular/imports.log` (pages ajoutées, icônes terminal créées)
    via `launchermodular.logCustomImport()` ;
  - allow-list des commandes terminal (S1) par défaut.
- Limite : une page tierce volontairement malveillante reste exécutable — la
  confirmation et le journal informent, ils n'isolent pas. C'est la
  conséquence assumée du choix `unconfined`.

### S7. Faible — traversée de chemin dans le cache Nextcloud — CORRIGÉ
- Les noms de fichiers issus des href WebDAV sont nettoyés avant écriture dans
  `~/.cache/…` : `/ \ .. \0` et octets de contrôle retirés, longueur bornée
  (`safeCacheName()` dans `qml/pages/NextcloudFolders.qml`). La fonction morte
  `shellEscape()` est supprimée.

### S8. Faible — journalisation des commandes sudo — CORRIGÉ
- Les journaux détaillés de `Terminalaccess` (ligne de commande, stdout,
  stderr) sont conditionnés à un build debug (`QT_DEBUG`) ou à la variable
  d'environnement `LAUNCHERMODULAR_DEBUG=1` ; une release ne montre plus les
  commandes exécutées. Les vraies erreurs restent en `qWarning`.

### S9. Moyenne — XSS visuel dans les titres RSS — CORRIGÉ
- `qml/components/FeedItem.qml` : le titre est dépouillé de son balisage et
  affiché en `Text.PlainText` comme le résumé ; un flux ne peut plus injecter
  de liens trompeurs.

### S10. Faible — hygiène/portabilité — CORRIGÉ
- Les chemins `/home/phablet` en dur étaient déjà migrés vers le home réel sur
  desktop via `Platform` (`qml/Main.qml`, `MySettings.getHomeLocation()`).
- Le chemin d'import arm64 de `main.cpp` passe par `__ARCH_TRIPLET__` et
  `LAUNCHERMODULAR_IMPORT_DIR` ; la note « hard-coded » des docs est corrigée.
- `clickable.yaml` : `skip_review: true` est un choix de l'auteur pour ses
  builds personnels ; **le réactiver avant toute publication** reste à la
  charge du mainteneur (non modifié ici).

### S11. Faible — les contacts écrits dans le journal système — CORRIGÉ
- `ContactHelper::getContactById()` écrivait en `qDebug()` l'identifiant du
  contact demandé, puis la carte « prénom + nom » trouvée, à **chaque appel**.
  Une publication déposait donc les noms des correspondants de l'utilisateur
  dans les journaux système — et dans tout rapport de bug envoyé avec. Les
  traces sont maintenant conditionnées à un build debug (`QT_DEBUG`) ou à
  `LAUNCHERMODULAR_DEBUG=1`, avec le même garde et la même variable que
  `Terminalaccess` (§S8) : `verboseLogs()` dans
  `plugins/ContactHelper/contacthelper.cpp`.
- Test : `tests/contacthelper/`, ajouté aux suites de `tests/run.sh` et vert
  sur les deux frameworks. Le même binaire est lancé deux fois par ctest —
  sans variable le journal doit rester muet, avec la variable la trace doit
  exister — parce que le garde lit la variable **une seule fois** (une
  `static`) : un processus ne peut démontrer qu'un des deux états. Le test a
  été **prouvé capable d'échouer** : garde retiré, `contacthelper-silence`
  échoue et la suite sort en erreur.
- Ce que le test ne couvre pas : le contenu réel d'un contact (aucun
  gestionnaire « galera » dans l'image Clickable) et l'affichage des widgets
  qui utilisent ce plugin — cela reste à valider sur téléphone.

### S12. Faible — traces QML visibles en release — CORRIGÉ
- Les `console.log` de déroulé (recherche de dossiers, actionneur, accueil,
  météo, cached-HTTP, pages) s'écrivaient au journal quel que soit le build,
  y compris des noms de fichiers et de dossiers parcourus. Ils sont
  maintenant gardés par `if (DEBUG_MODE)` — la propriété de contexte déjà en
  place (`debugflags.cpp`, bascule « Réglages »), même intention que §S8 et
  §S11 côté C++. Les vraies erreurs sont passées en `console.warn` et restent
  visibles. Les `.js` de `WorkerScript` ne peuvent pas lire cette propriété
  (mesuré, `worker-capabilities-check.sh`) ; leurs journaux sont des erreurs
  et restent tels quels. Détail du lot :
  `docs/work/refacto-qualite/avancement-refacto-qualite.md` (1er janvier).

## Données personnelles

- Locaux : `Lomiri.History` (Lastcall/Lastmessage), `QtContacts`
  (SearchContact/FavoriteContact), `QtOrganizer` (Calendar/Event).
- Sortants : uniquement les destinations configurées par l'utilisateur
  (Nextcloud, Kodi, TVHeadend, RSS, m3u) + OpenWeatherMap (`cityName`, clé et
  requêtes désormais en https et clé chiffrée au repos).
- **Aucune exfiltration détectée.**

## Reste à valider sur matériel réel (aucun test d'exécution de ces
corrections n'a été fait sur téléphone)

1. Déclenchement réel du prompt sudo sur un appareil (compte non-phablet,
   locale fr) et sur desktop (sudo interactif, `LC_ALL=C` forcé).
2. Migration SecureStore sur un profil 2.5.0 existant (mots de passe et clé
   API déjà en place) : le chiffrement post-migration doit rester lisible.
3. Comportement de l'allow-list avec les icônes `terminal:///` existantes des
   utilisateurs (bascule en mode développeur attendue).
4. Rendu des nouveaux messages sur téléphone et desktop (taille, traduction).
5. Paquets deb et rpm : mêmes binaires que le build clickable ; la
   compilation est vérifiée par les workflows, l'exécution desktop reste
   manuelle.
