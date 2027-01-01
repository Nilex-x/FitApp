# FitApp — axes d'amélioration et roadmap

Document de travail établi à partir de l'état du projet au 28 décembre 2026. FitApp dispose déjà d'une base solide : séances guidées, supersets, suivi de l'effort, chronomètre, Live Activity, catalogue hors ligne, progression, statistiques, HealthKit, Bluetooth, sauvegarde et coach local. Les propositions ci-dessous prolongent ces éléments en gardant les contraintes du projet : iOS/SwiftUI, données locales, fonctionnement hors ligne et absence de compte ou serveur.

## Vision

Faire de FitApp un assistant d'entraînement personnel qui prépare chaque séance à partir du programme, des performances passées et des préférences de l'utilisateur. En salle, les informations utiles doivent rester accessibles rapidement, avec une saisie fiable et une récupération simple après interruption.

## Principes de priorisation

- **P0 — Fiabilité** : les séances et données doivent rester exactes et récupérables.
- **P1 — Usage en salle** : réduire les manipulations et interruptions pendant l'entraînement.
- **P2 — Progression** : rendre les historiques et recommandations actionnables.
- **P3 — Extension** : ajouter des fonctions avancées une fois les parcours principaux éprouvés.

Chaque version ci-dessous est une étape proposée, pas une estimation calendaire. Les points iOS ou matériels sont à valider sur appareil avant de les considérer livrés.

# Roadmap détaillée

## V1.1 — Séance fluide et modifiable

**But** : rendre l'enregistrement d'une séance rapide et corrigeable.

### Fonctionnalités

- Rendre le choix de difficulté facultatif, avec préférence entre saisie rapide et saisie détaillée.
- Ajouter annulation/rétablissement d'une validation de série.
- Ajouter, retirer et réordonner les exercices ou séries pendant une séance.
- Permettre l'ajout d'un exercice improvisé sans altérer le programme enregistré.
- Reporter un exercice en fin de séance et gérer les changements d'ordre dans les supersets.
- Afficher illustrations et consignes de l'exercice dans le mode guidé.
- Afficher durée écoulée, progression de séance et prochaine étape.
- Ajouter une note par exercice ou séance.
- Enregistrer les réglages de machine : siège, dossier, poignée, poulie et identifiant facultatif.

### Critères d'acceptation

- Une série validée par erreur peut être restaurée sans perdre charge, répétitions ni effort.
- Modifier une séance en cours ne change pas le programme modèle.
- La reprise après fermeture de l'application retrouve le bon exercice et les valeurs saisies.
- Les commandes principales restent utilisables d'une main et avec de grandes tailles de texte.

## V1.2 — Progression directement exploitable

**But** : relier les résultats passés à la préparation de la prochaine séance.

### Fonctionnalités

- Présenter la recommandation de charge avant et pendant la séance.
- Permettre d'appliquer, modifier ou ignorer la recommandation en un geste.
- Distinguer séries prévues, effectuées, échauffement et travail pour le calcul de progression.
- Ajouter records de répétitions, volume et charge, avec date et contexte.
- Signaler les tendances de stagnation ou de baisse sur plusieurs séances.
- Ajouter un historique détaillé par exercice avec comparaison de séances.
- Permettre des stratégies de progression configurables par exercice, après la double progression existante.
- Ajouter une option RIR détaillée tout en conservant la difficulté simple.

### Critères d'acceptation

- Une recommandation est explicable à partir des séries sources et de la règle appliquée.
- Les séries non terminées, les échecs et les séances de décharge sont traités de façon cohérente.
- Les changements de fourchette de répétitions n'altèrent pas rétroactivement les séances passées.
- Des tests unitaires couvrent les règles métier et les cas limites.

## V1.3 — Accueil et statistiques

**But** : rendre l'état de la semaine et les progrès compréhensibles dès l'ouverture.

### Fonctionnalités

- Accueil sous forme de tableau de bord : séance du jour, progression de semaine, dernière séance et accès à la reprise.
- Estimation indicative de la durée d'une séance basée sur l'historique.
- Calendrier d'entraînement avec jours de repos planifiés.
- Comparaison de deux séances similaires : durée, séries, répétitions, volume et records.
- Graphiques par exercice et groupe musculaire avec périodes sélectionnables.
- Carte musculaire avant/arrière affichant le volume de la période.
- Personnalisation des objectifs hebdomadaires par groupe musculaire.
- Détection et célébration discrète des records personnels.

### Critères d'acceptation

- Les graphiques indiquent clairement les unités, périodes et données manquantes.
- Le volume musculaire explicite le traitement des muscles secondaires.
- Les semaines incomplètes et décharges sont identifiables.
- Les agrégations restent réactives sur un historique de plusieurs années.

## V1.4 — Programmes et cycles

**But** : dépasser le planning fixe et prendre en charge des blocs d'entraînement.

### Fonctionnalités

- Plusieurs programmes, avec activation, duplication et archivage.
- Cycles de plusieurs semaines avec évolution de séries, répétitions ou charges.
- Ajustement du planning en cas de séance manquée, avec choix manuel.
- Échauffements exclus des volumes de travail par défaut.
- Types de séries : dropset, rest-pause, AMRAP, isométrie et unilatéral.
- Import/export de programmes et modèles de séance.
- Gestion de matériel disponible pour aider au choix d'alternatives.

### Critères d'acceptation

- L'édition d'un programme ne réécrit pas les séances terminées.
- Les cycles et changements de semaine sont explicitement présentés à l'utilisateur.
- Les statistiques traitent chaque type de série selon une règle documentée.
- La sauvegarde et restauration préservent les nouveaux champs via migration testée.

## V1.5 — Fiabilité, santé et données

**But** : améliorer la confiance dans la sauvegarde et la synchronisation.

### Fonctionnalités

- Rappel de sauvegarde après un nombre configurable de séances.
- Historique local de sauvegardes avec date et aperçu du contenu.
- Écran de prévisualisation avant restauration, avec détail des données ajoutées/remplacées.
- Correction d'une séance terminée et corbeille avec restauration.
- État visible des écritures HealthKit et nouvelle tentative manuelle.
- Protection contre les doublons lors des synchronisations Santé.
- Export complet des préférences et données personnelles.
- Envisager le verrouillage Face ID et le chiffrement d'export selon les besoins.

### Critères d'acceptation

- Une restauration invalide ou partielle laisse les données courantes intactes.
- Une erreur HealthKit est visible et peut être réessayée sans dupliquer la séance.
- Les migrations depuis toutes les versions prises en charge sont testées.
- Les limites de sauvegarde locale sont expliquées dans l'interface.

## V2.0 — Coach et personnalisation

**But** : faire du coach local une interface de consultation et d'aide à la décision.

### Fonctionnalités

- Questions sur les progrès et résumés à partir de statistiques calculées par FitCore.
- Suggestions d'alternatives fondées sur le catalogue, les muscles et le matériel.
- Adaptation proposée d'une séance à une contrainte de temps ou de disponibilité de matériel.
- Préférences locales : exercices favoris/à éviter, équipement, durée habituelle et objectifs.
- Bilan hebdomadaire consultable à la demande.
- Mode manuel de remplacement toujours disponible si le modèle local est indisponible.

### Critères d'acceptation

- Les calculs de charges, volumes et records restent déterministes et réalisés par le code métier.
- Toute suggestion est traçable aux données locales utilisées.
- L'écran explique l'indisponibilité du modèle et conserve les fonctions manuelles.
- Aucune donnée n'est envoyée à un service distant.

# Chantiers transversaux

## UX et accessibilité

- Cibles tactiles d'au moins 44 points pour les commandes clés.
- Contraste, tailles de texte, VoiceOver et mouvement réduit vérifiés.
- Retours haptiques et animations sobres, désactivables si nécessaire.
- Unité et contexte affichés pour chaque valeur : charge par haltère, durée, répétitions.

## Bibliothèque d'exercices

Le catalogue embarqué compte environ 897 exercices, tandis que 21 fiches disposent actuellement de contenus français spécifiques. Prioriser la traduction et les consignes des exercices réellement utilisés, puis étendre progressivement.

- Recherche française avec synonymes et tolérance aux fautes.
- Filtres matériel, muscle et type de mouvement.
- Favoris, exercices récents et exercices personnalisés.
- Illustrations, consignes, erreurs fréquentes et alternatives.
- Suivi de la taille de l'application et du coût des images embarquées.

## Architecture et qualité

- Conserver le partage des règles métier dans FitCore.
- Extraire progressivement les actions de séance des vues SwiftUI.
- Centraliser préférences, erreurs, composants graphiques et accès aux données.
- Remplacer les chargements forcés du catalogue par un état d'erreur compréhensible.
- Ajouter aperçus SwiftUI avec données représentatives.
- Mesurer les temps de chargement, mémoire et batterie sur appareil.

## Tests à étendre

- Fermeture forcée et reprise de séance.
- Redémarrage pendant le repos et changements de date.
- Superset modifié ou remplacé à mi-séance.
- Échec de sauvegarde et nouvelle tentative.
- Refus ou révocation des permissions Santé.
- Perte et retour de connexion Bluetooth.
- Anciennes sauvegardes, fichiers endommagés et migrations.
- Historique volumineux et diverses tailles d'écran.

# Ordre recommandé pour les premières itérations

1. Valider le parcours de séance sur iPhone et relever les irritants réels.
2. Livrer annulation de série, saisie rapide et modifications temporaires de séance.
3. Connecter les recommandations existantes à la saisie de la séance suivante.
4. Ajouter les réglages de machines et les notes personnelles.
5. Repenser l'accueil autour de la séance du jour et de la semaine.
6. Ajouter comparaison de séances et records.
7. Élargir programmes, cycles et types de séries.
8. Renforcer restauration et synchronisation Santé.
9. Étendre le coach local une fois les données et statistiques fiables.

# Indicateurs de réussite

- Temps et nombre d'actions pour valider une série.
- Part des séances commencées puis terminées sans perte de données.
- Nombre de corrections nécessaires après une séance.
- Temps pour retrouver la charge et les réglages de la dernière séance.
- Lisibilité des tendances et compréhension des recommandations.
- Réussite d'une restauration et d'une reprise après interruption.
- Temps d'ouverture et fluidité avec un historique volumineux.

# Décisions produit à prendre au fil de l'eau

- Validation de série avec effort facultatif ou requis selon préférence.
- Stratégies de progression à proposer après la double progression.
- Traitement exact des supersets et séries d'échauffement dans les volumes.
- Profondeur du suivi morphologique et stockage de photos.
- Portée des sauvegardes automatiques selon les contraintes du compte Apple.
- Priorité entre carte musculaire, cycles et accompagnement Apple Watch.

# État de référence de l'audit

Les tests du package FitCore ont été exécutés pendant l'audit initial : 24 tests réussis dans 8 suites. Les tests d'interface et l'application sur iPhone n'ont pas été vérifiés dans cet audit. Ce document est une proposition produit et technique, pas une confirmation de faisabilité de chaque fonction sur appareil.
