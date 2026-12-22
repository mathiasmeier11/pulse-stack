# Pulse Stack

App iOS qui organise tes compléments alimentaires : quoi prendre, quand, combien, et quel pot finir en premier.

## Fonctions
- **Aujourd'hui** : prises du jour, dose et photo du pot, à cocher.
- **Imprévus** : « Je ne m'entraîne pas » adapte le planning du jour ; « J'ai oublié » dit si la prise a encore du sens et quand.
- **Semaine** : planning calé sur tes entraînements (type, jours, heure, durée), avec choix « samedi ou dimanche ».
- **Stock** : photo de l'étiquette, péremption, quantité restante et alertes.
- **Questions** : l'app demande elle-même ce qui lui manque.
- **Partage** : une autre app de la même équipe peut lire les prises des 14 prochains jours et renvoyer ce qui est coché (groupe d'apps). Le profil santé n'est jamais partagé.
- **iCloud** : produits, photos, entraînements et prises synchronisés. Le profil santé reste sur l'appareil.

## Lancer sur ton iPhone
Il faut Xcode 16 ou plus récent et un compte Apple Developer.

1. Ouvre `PulseStack.xcodeproj`.
2. Cible **PulseStack** › *Signing & Capabilities* : vérifie ta Team. Le conteneur `iCloud.ch.mathiasmeier.pulsestack` doit être coché.
3. Choisis ton iPhone et lance (⌘R).

Avant TestFlight ou l'App Store : déploie le schéma en production dans la [console CloudKit](https://icloud.developer.apple.com).

## Structure
- `Core/` : règles (planning, doses, alertes, lecture d'étiquette), sans interface, testées avec `swift test --package-path Core`.
- `PulseStack/` : interface SwiftUI, iCloud (SwiftData + CloudKit), rappels, appareil photo.
- `.github/workflows/ci.yml` : tests, compilation et captures à chaque push.

Les marges après péremption sont des estimations prudentes, pas des normes. L'app ne remplace pas un avis médical.

Photos des pots de départ : facultatives, à déposer dans `PulseStack/SeedPhotos/` (ignoré par Git).
