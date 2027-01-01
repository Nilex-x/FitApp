# FitApp — avancement de la roadmap

Détail des versions : `AMELIORATIONS-ROADMAP.md`. Dernière mise à jour : 28 décembre 2026.

| Version | Thème | État |
|---|---|---|
| V1.1 | Séance fluide et modifiable | Mergée ([PR #3](https://github.com/Nilex-x/FitApp/pull/3)), à valider sur iPhone |
| V1.2 | Progression directement exploitable | Développée, à valider sur iPhone |
| V1.3 | Accueil et statistiques | Développée, à valider sur iPhone ([conception](https://claude.ai/artifact/DEU1QwXYJHbuqcWuTevAD8)) |
| V1.4 | Programmes et cycles | Développée, à valider sur iPhone |
| V1.5 | Fiabilité, santé et données | Développée, à valider sur iPhone |
| V2.0 | Coach et personnalisation | Développée, à essayer sur iPhone |

## V1.1

### Livré

- [x] Saisie rapide avec difficulté facultative
- [x] Annulation et rétablissement d'une série validée
- [x] Ajout, retrait, réorganisation et report des exercices et séries, sans modifier le programme
- [x] Exercice improvisé
- [x] Illustrations et consignes en mode guidé
- [x] Durée écoulée, progression et prochaine étape
- [x] Note par exercice et par séance
- [x] Réglages de machine
- [x] Migration SwiftData V3 → V4 et sauvegarde en version 3

### Retours de relecture corrigés après la PR #3

- [x] « Retirer une série » ne retire plus l'exercice entier
- [x] La difficulté est aussi demandée en mode Liste, hors saisie rapide
- [x] Valider une série pendant un repos ne relance plus le chrono
- [x] Test du parcours « annuler une série, terminer, enregistrer »

### À vérifier sur iPhone

- [ ] Exporter une sauvegarde **avant** d'installer (la base change de format)
- [ ] Les données existantes sont intactes après la mise à jour
- [ ] Usage à une main pendant une vraie séance
- [ ] Lisibilité avec de grandes tailles de texte
- [ ] Reprise après fermeture forcée de l'app

## V1.2

### Livré

- [x] Recommandation de charge avant la séance (accueil) et pendant, avec « Pourquoi ? »
- [x] Appliquer, modifier ou ignorer la recommandation
- [x] Séries d'échauffement, exclues de la progression, du volume et des records
- [x] Records de charge, répétitions et volume, avec date et séance
- [x] Signalement de stagnation ou de baisse
- [x] Comparaison de deux séances d'un exercice
- [x] Stratégie par exercice : double progression, linéaire ou manuelle
- [x] RIR détaillé, en option
- [x] Migration SwiftData V4 → V5 et sauvegarde en version 4

### À vérifier sur iPhone

- [ ] Exporter une sauvegarde **avant** d'installer (la base change de format)
- [ ] Les données existantes sont intactes après la mise à jour
- [ ] La carte de recommandation ne gêne pas la saisie en mode guidé

## V1.3

Développée avec les recommandations de la proposition pour les 9 décisions.

### Livré

- [x] Accueil : durée estimée, semaine, dernière séance et son record
- [x] Calendrier avec repos et séances datés ; le carnet y est déplacé, mois par mois
- [x] Comparaison de deux séances similaires
- [x] Graphiques par exercice (4 mesures, 4 périodes) et par muscle
- [x] Carte musculaire avant/arrière et objectifs par muscle, repris par le coach
- [x] Records annoncés en fin de séance, à partir de la 4ᵉ séance d'un exercice
- [x] Migration SwiftData V5 → V6 et sauvegarde en version 5

### À vérifier sur iPhone

- [ ] Exporter une sauvegarde **avant** d'installer (la base change de format)
- [ ] La carte musculaire est lisible et les groupes sont reconnaissables
- [ ] Fluidité avec un long historique (mesures faites sur simulateur seulement)
- [ ] Grandes tailles de texte et VoiceOver sur le calendrier et la carte

## V1.4

### Livré

- [x] Plusieurs programmes : activation, duplication, archivage
- [x] Cycles de 2 à 8 semaines (séries, reps, charge en %), annoncés sur l'accueil et en séance
- [x] Séance manquée : la faire aujourd'hui, la replacer ou la laisser
- [x] Types de séries : AMRAP, dropset, rest-pause, isométrie, unilatéral, avec leur règle de calcul
- [x] Import et export d'un programme ou d'une séance, sans notes ni réglages personnels
- [x] Matériel disponible, pris en compte par les alternatives, la bibliothèque et le coach
- [x] Migration SwiftData V6 → V7 et sauvegarde en version 6

### À vérifier sur iPhone

- [ ] Exporter une sauvegarde **avant** d'installer (la base change de format)
- [ ] Les trois séances sont bien dans « Programme principal » après la mise à jour
- [ ] Import et export par Fichiers et AirDrop
- [ ] Un cycle sur deux vraies semaines

## V1.5

### Livré

- [x] Rappel de sauvegarde après un nombre de séances réglable
- [x] Copies locales (10 dernières) avec date, raison et contenu
- [x] Aperçu avant restauration : ajouté, gardé, remplacé
- [x] Correction d'une séance terminée ; corbeille de 30 jours
- [x] État des envois vers Santé et nouvelle tentative sans doublon
- [x] Sauvegarde en version 7 : préférences et corbeille incluses (pas de nouveau schéma)

### Non fait

- Verrouillage Face ID et chiffrement de l'export (« à envisager » dans la roadmap) : l'export reste en clair

### À vérifier sur iPhone

- [ ] Envoi vers Santé, refus d'autorisation puis « Réessayer » : une seule séance dans Santé
- [ ] Restaurer une copie locale
- [ ] Fluidité en fin de séance avec un gros historique (copie automatique)

## V2.0

### Livré

- [x] Questions cadrées (progrès, muscles négligés, records) et question libre classée par le modèle
- [x] Bilan hebdomadaire, avec « D'où ça vient ? » sur chaque fait
- [x] Alternatives : favoris, exercices à éviter, matériel pris
- [x] Adaptation de la séance du jour au temps ou au matériel, sans toucher au programme
- [x] Onglet Coach toujours présent ; calculs disponibles sans modèle
- [x] Schéma V8 (préférence d'exercice) et sauvegarde en version 8

### Écarts avec le design

- L'adaptation ne s'applique pas à une séance déjà commencée : on abandonne la séance adaptée pour revenir en arrière

### À vérifier sur iPhone

- [ ] Exporter une sauvegarde **avant** d'installer (la base change de format)
- [ ] Qualité du français rédigé par le modèle et classement des questions libres
- [ ] Choix du remplaçant conseillé

## Suivi des calories (30 décembre 2026)

### Livré

- [x] Onglet « Calories » : objectif du jour, 3 repas et une collation, reprise du dernier repas
- [x] Profil : poids (ou dernière pesée), taux de graisse, activité, surplus, déficit, protéines et lipides par kilo sec
- [x] Mêmes calculs que le calculateur Numbers (Katch-McArdle, arrondis à 50 kcal et 5 g)
- [x] Liste d'aliments modifiable, reprise du fichier, avec 13 valeurs fausses remplacées
- [x] Schéma V9 et sauvegarde en version 9

### À vérifier sur iPhone

- [ ] Exporter une sauvegarde **avant** d'installer (la base change de format)
- [ ] Les valeurs des aliments corrigés contre les étiquettes
- [ ] La bibliothèque d’exercices, désormais ouverte depuis l’onglet Programmes

## Réinstallation automatique (profil gratuit de 7 jours)

- [x] `Scripts/reinstallation/` : chaque nuit à 23 h, quand il reste 3 jours ou moins, le Mac renouvelle le profil, re-signe la dernière compilation Xcode pour iPhone, sauvegarde les données puis réinstalle
- [x] Installation : `Scripts/reinstallation/installer.sh <identifiant iPhone>` (à relancer si le script, les identifiants ou les droits de l'app changent)
- [x] Premier essai forcé réussi le 31/12/2026, données conservées
- [ ] Ouvrir l'app sur l'iPhone et vérifier que les séances et le widget sont là
- [ ] Vérifier dans `~/Library/Application Support/FitApp-resign/journal.log` qu'un premier renouvellement de nuit réussit
