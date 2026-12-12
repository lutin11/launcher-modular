# Spécifications — Événements du calendrier Nextcloud

Fonctionnalité concernée : page « Nextcloud calendar »
(`qml/pages/NextcloudCalendar.qml`), création et modification d'un
événement. Public : l'utilisateur du launcher, sur téléphone ou desktop.

## Besoin (retour du mainteneur)

1. **Ajout d'événement cassé** : quand l'utilisateur demande à créer un
   événement, rien ne se passe. L'ajout doit fonctionner de bout en bout
   (enregistrement sur le serveur et réaffichage).
2. **Fermeture involontaire** : un clic hors de la fenêtre de création
   ferme le dialogue et fait perdre la saisie. Ce clic ne doit plus
   rien fermer ; seuls « Annuler », « Enregistrer » ou la suppression
   ferment le dialogue.
3. **Refonte de la partie « Durée »** : au lieu de saisir quatre champs
   date/heure, l'utilisateur choisit la durée dans une série de petits
   boutons :
   - journée entière ;
   - 30 min ;
   - 60 min ;
   - 90 min ;
   - 120 min ;
   - personnalisé → dans ce cas seulement, faire apparaître date + heure
     de début et date + heure de fin.
   En édition/modification d'un événement existant, la partie Durée est
   toujours affichée en « personnalisé » (les dates et heures exactes de
   l'événement sont visibles).
4. **Champs obligatoires** : afficher l'astérisque sur les champs
   obligatoires et les valider : le titre et un choix de durée au moins.
5. **Journée entière côté serveur** : un événement « journée entière »
   créé ou modifié depuis l'application doit être correctement écrit et
   relu sur Nextcloud (comportement attendu par les autres clients), y
   compris les événements journée entière créés ailleurs et lus par
   l'application.

## Règles métier

- Un événement a un titre (obligatoire) et une durée (obligatoire).
- La fin est toujours après le début.
- Journée entière : l'événement occupe une journée complète, sans
  heure ; il est vu le jour même par les autres agendas.
- Un événement journée entière créé ailleurs (même sans le marqueur
  explicite de date) doit s'afficher comme journée entière ici.

## Hors périmètre

- Événements récurrents, fusion de calendriers, catégories.
- Sélection d'un autre calendrier destinataire que le compte cible
  déjà géré.
