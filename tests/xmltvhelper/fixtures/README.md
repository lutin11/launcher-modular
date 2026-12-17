# Fixtures XMLTV des tests

Extraits fidèles (texte brut, particuliers d'origine conservés) de guides
réellement diffusés, téléchargés le 2026-12-17 et réduits aux 3 premiers
`<channel>` et aux `<programme>` des 24 premières heures du fichier.

| Fichier | Source (URL d'origine) | Particularités exercées |
| --- | --- | --- |
| `fr-tnt.xml` | https://xmltvfr.fr/xmltv/xmltv_tnt.zip (extrait avant décompression du cache) | DOCTYPE externe sur sa propre ligne, accents et entités `&amp; &lt; &gt;`, éléments multilignes |
| `fr-tnt.xml.gz` | même XML, rempaqueté en gzip | décompression gzip du plugin |
| `fr-tnt.zip` | même XML, rempaqueté en zip (entrée `xmltv_tnt.xml`) | décompression zip du plugin |
| `us-pluto.xml` | https://i.mjh.nz/PlutoTV/us.xml | DOCTYPE en ligne (même ligne que la déclaration XML), ids de chaînes hexadécimaux |
| `ar-pluto.xml` | https://i.mjh.nz/PlutoTV/ar.xml | arabe (UTF-8 non latin), DOCTYPE en ligne |
| `jp-japanterebi.xml` | https://animenosekai.github.io/japanterebi-xmltv/guide.xml | japonais, un élément par ligne (dense), pas de DOCTYPE |

Ces extraits servent à `tests/xmltvhelper` (parsing des horaires, retrait du
DOCTYPE, décompression gzip/zip, filtrage par fenêtre horaire `slim()`).
Pour regénérer un extrait quand un guide change de structure : prélever les
3 premiers blocs `<channel>` et les `<programme>` des 24 premières heures,
en conservant l'en-tête brut (déclaration XML + DOCTYPE le cas échéant).

`xmltv.dtd` est un DTD factice local, uniquement pour la validation XML dans
l'IDE (les tests et l'application retirent le DOCTYPE avant toute analyse et
ne chargent jamais ce fichier). IDEA ne résolvant pas seul le SYSTEM relatif
`xmltv.dtd`, l'enregistrer dans Settings | Languages & Frameworks | Schemas
and DTDs (URI `xmltv.dtd` vers ce fichier) ou ignorer l'avertissement « URI
is not registered ».
