# Guide de test Bluechat sur deux téléphones Android

## 1. Installation
1. Télécharge l'APK `bluechat-latest.apk` (version 1.17.8, versionCode 25).
2. Sur chaque téléphone : Paramètres → Sécurité → autoriser l'installation depuis cette source.
3. Installe l'APK sur les deux téléphones.
4. Ouvre l'app, crée le profil (pseudo + bio), accepte les conditions.

## 2. Permissions (Android 12+)
Sur les deux téléphones :
- Autorise le Bluetooth (BLUETOOTH_SCAN, BLUETOOTH_CONNECT).
- Autorise la localisation si demandée (certains appareils).
- Vérifie que le Bluetooth est activé.

## 3. Appairage
1. Sur téléphone A : Contacts → « Rechercher des appareils » (ou attendre la découverte).
2. Téléphone B apparaît : « Appairage proposé, code XXXX ».
3. Sur B : accepte la demande (code identique sur les deux).
4. Vérifie que les deux se voient « À portée » et que le contact apparaît dans la liste.

## 4. À vérifier
- À portée : le contact affiche « À portée » quand les deux sont proches.
- Envoi : tape un message, appuie sur envoyer → arrive en moins d'une seconde sur l'autre téléphone.
- Réception : le message reçu s'affiche avec vibration (si activée dans Réglages).
- Vibrations : Réglages → Vibrations activées → un message reçu fait vibrer.
- Glisser pour répondre : appui long sur un message → « Répondre » → la citation apparaît dans la bulle.
- Hors ligne : désactive le Bluetooth sur un téléphone → l'autre affiche « hors portée », le message se met en file et part dès la reconnexion.

## 5. Si ça échoue : lire le Diagnostic
1. Réglages → Diagnostic.
2. Vérifie :
   - Bluetooth : activé / permissions accordées.
   - Appareils trouvés / connectés.
   - Journal des événements (recherche lancée, appareil trouvé, connexion établie).
3. Si « Permission refusée » : réautorise dans Paramètres Android.
4. Si « Bluetooth éteint » : active le Bluetooth.
5. Si pas de connexion : rapproche les téléphones, relance la recherche, recommence l'appairage.
6. Copie le rapport (bouton rapport) et partage-le pour analyse.

## 6. Attendu pour la v1.17.8
- Message envoyé à un contact déjà ajouté part tout de suite et arrive en < 1 s à portée.
- Aucun scan/redécouverte/réappairage pour un contact déjà ajouté.
- Interface claire (fond blanc→bleu pâle), cartes blanches, accents bleu #1B4DE4.
"