# FitApp — avancement de la roadmap

Détail des versions : `AMELIORATIONS-ROADMAP.md`. Dernière mise à jour : 28 décembre 2026.

| Version | Thème | État |
|---|---|---|
| V1.1 | Séance fluide et modifiable | Mergée ([PR #3](https://github.com/Nilex-x/FitApp/pull/3)), à valider sur iPhone |
| V1.2 | Progression directement exploitable | À faire |
| V1.3 | Accueil et statistiques | À faire |
| V1.4 et suivantes | Voir la roadmap | À faire |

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
