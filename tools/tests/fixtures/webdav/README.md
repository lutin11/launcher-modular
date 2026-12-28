# Fixtures WebDAV

Ces réponses `PROPFIND` reproduisent le format d'une réponse Nextcloud
(`d:multistatus`, `d:response`, `d:collection`, `d:getlastmodified`), avec les
`href` en percent-encoding comme sur le fil.

**Ce ne sont pas des captures d'un serveur réel.** L'appareil est débranché et
aucune réponse réelle n'a été enregistrée dans le dépôt le 28 décembre 2026 :
`folder.xml` est le modèle d'un `PROPFIND Depth: 1` de Nextcloud (le dossier
demandé puis ses enfants) ; `single.xml`, `empty.xml` et `truncated.xml` sont
les jeux demandés par la tâche 3.3. Lors d'une session réseau/appareil,
remplacer `folder.xml` par une capture réelle (ou en ajouter une) sans changer
les attentes de `tools/tests/webdav.test.mjs`.
