# Mission

Construis avec moi une application iOS de musculation, pour mon usage personnel, installée sur mon iPhone. Interface en français. Je suis développeur (TypeScript, Java, C/C++) mais pas forcément à l'aise en Swift : explique les choix propres à iOS en une ou deux phrases quand tu en fais.

## Contraintes

- Swift et SwiftUI, cible iOS 26, stockage local avec SwiftData. Aucun serveur, aucun compte, aucune clé API.
- Compte Apple gratuit (Personal Team) : profil valable 7 jours, pas de capacités payantes, pas de MusicKit. Une réinstallation par-dessus doit conserver les données, donc prévois les migrations du modèle.
- Aucune dépendance tierce sans me demander.
- Fonctionne hors ligne.

## Avant tout code

1. Vérifie mon environnement : macOS, version de Xcode, iPhone branché, mode développeur.
2. Crée un projet vide avec la capacité HealthKit et fais-le tourner sur mon iPhone. Les sources se contredisent sur HealthKit avec un compte gratuit. Si la signature échoue, dis-le-moi et propose le repli : poids saisi à la main, cœur en Bluetooth seulement.
3. Propose-moi l'architecture et le modèle de données, puis attends mon accord.

## Phases

Livre une phase à la fois. À la fin de chacune : compile, lance les tests, dis-moi quoi vérifier sur l'iPhone, fais un commit, puis attends.

### Phase 1 : séance, chrono, carnet

- Programmes : créer, modifier, réordonner les exercices. Séries, fourchette de reps et repos par exercice.
- Séance en cours : charge et reps par série, préremplies avec la dernière séance, validation en un geste.
- Chrono de repos : démarre à la validation, -15 s / +15 s, pause, passer. Basé sur une date de fin pour rester juste en arrière-plan. Notification locale à zéro.
- Live Activity sur l'écran verrouillé et dans la Dynamic Island, avec boutons +15 s et passer.
- Bilan de séance avec conseil de charge et ressenti (facile, correct, dur).

Règle de surcharge (double progression), en code pur avec tests unitaires : si toutes les séries atteignent le haut de la fourchette, proposer +2,5 kg (+1 kg aux haltères et isolations) et repartir au bas de la fourchette. Sinon garder la charge. Objectif RIR 1 à 3.

### Phase 2 : bibliothèque et progrès

- Exercices issus de free-exercise-db (github.com/yuhonas/free-exercise-db, domaine public), embarqués dans l'app. Recherche, filtre par muscle, fiche avec images et consignes. Noms et consignes à traduire en français, au moins pour les exercices de mon programme.
- Progrès : séries par muscle et par semaine, cible 10 à 20, hors cible signalé. Historique et records par exercice. Tendance du poids sur 2 à 3 semaines, objectif +0,25 à +0,5 kg par semaine.

### Phase 3 : musique, cœur, santé

- Mini lecteur avec MPMusicPlayerController.systemMusicPlayer : titre, pochette, lecture, pause, précédent, suivant. Teste tôt sur l'appareil.
- Cœur en direct du Fitbit Air par CoreBluetooth (service Heart Rate 0x180D, caractéristique 0x2A37). Je l'active avec « Share heart rate » dans Google Health. Affichage pendant la séance et le repos, à titre indicatif : il ne pilote pas le chrono. Gère la déconnexion.
- HealthKit si l'étape 2 a réussi : lire cœur, sommeil, poids ; écrire les séances de musculation. Google Health alimente Apple Santé.

### Phase 4 : coach IA

- Framework Foundation Models, modèle sur l'appareil. Vérifie sa disponibilité et masque l'écran proprement sinon.
- Deux usages : proposer un remplaçant quand une machine est prise (choisi uniquement dans la bibliothèque, via tool calling), et résumer ma semaine à partir de chiffres calculés par le code.
- Le modèle ne calcule jamais les charges ni les volumes.

## Design

Thème sombre. Fond #0E0F11, cartes #1A1C20, accent #C8F135, texte #F4F5F2, texte secondaire #A3A7AE, alerte #FF9F43. Police système, coins arrondis de 14 à 24, cibles tactiles de 44 pt minimum, utilisable d'une main en salle.

Onglets : Aujourd'hui, Programmes, Exercices, Progrès, Coach.
Écrans : Aujourd'hui, Séance, Repos, Lecteur, Activité sur écran verrouillé, Bilan, Programmes, Éditeur de séance, Exercices, Fiche exercice, Progrès, Coach, Santé et montre.

Si je te fournis des captures de la maquette, suis-les.

## Programme à précharger

PPL 6 jours : lundi Push, mardi Pull, mercredi Legs, jeudi Push, vendredi Pull, samedi Legs, dimanche repos.
Notation : séries × haut de fourchette (repos). Bas de fourchette par défaut : 6 pour 10 reps sur les polyarticulaires, sinon 3 reps sous le haut. Tout reste modifiable.

**Push**
- Développé couché barre 3×10 (2:00)
- Développé incliné haltères 3×10 (2:00)
- Pec fly machine 3×12 (1:30)
- Extension triceps overhead 3×12 (1:30)
- Pushdown corde 3×15 (1:30)
- Élévations latérales assis 5×15 (1:30)

**Pull** (tout à 1:30)
- Tirage vertical prise barre 3×10
- Tirage horizontal prise serrée 3×10
- Tirage vertical unilatéral prise neutre 3×15
- Tirage horizontal prise large 3×10
- Curl incliné 3×10 en superset avec curl marteau 3×10
- Curl pupitre machine 2×15
- Oiseau ou face pull 3×15
- Rotation externe à l'élastique 3×15

**Legs**
- Squat barre 3×10 (2:00)
- Soulevé de terre roumain 3×12 (1:30)
- Hack squat 3×10 (2:00)
- Leg curl en superset avec leg extension 3×12 (1:30)
- Extension mollets 3×20 (0:45)

Prévois une décharge proposée toutes les 5 à 6 semaines.
