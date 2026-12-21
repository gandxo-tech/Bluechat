# Guide de test Bluechat sur deux téléphones Android

## 1. Installation
1. Télécharge l'APK de la version 1.18.0 (versionCode 46) depuis la release GitHub.
2. Sur chaque téléphone : Paramètres → Sécurité → autoriser l'installation depuis cette source.
3. Installe l'APK sur les deux téléphones, puis ouvre Bluechat.
4. Crée le profil (pseudo + bio), accepte les conditions, choisis un code à 6 chiffres.

## 2. Autorisations (Android 12 et plus)
Sur les deux téléphones :
- Autorise « Appareils à proximité » (Bluetooth : chercher, diffuser, se connecter).
- Autorise les notifications si tu veux l'alerte de message.
- Active le Bluetooth.
- Pour recevoir app fermée ou écran verrouillé : Réglages → « Recevoir app fermée » (niveau Normale), puis accepte la notification permanente.

## 3. Premier appairage
1. Sur téléphone A : onglet « À portée » → « Chercher ».
2. B apparaît dans « À PORTÉE ». Appuie sur « Connecter ».
3. Sur B : « Appairage à confirmer » → « Accepter » (le code à 4 chiffres est le même des deux côtés).
4. Les deux se voient dans « CONTACT ENREGISTRÉS ». Le code du téléphone (8 caractères) est affiché dans la fiche appareil.

## 4. Ensuite, plus de geste à faire
- Les téléphones diffusent « nom + début du code du téléphone ».
- Dès qu'un contact connu est à portée, la reconnexion et l'acceptation sont automatiques.
- Si la connexion tombe (écart, écran verrouillé, Bluetooth coupé), le message reste « en attente d'un contact » ou « envoyé » et repart seul dès le retour, avec renvoi toutes les 1 s, 2 s, 4 s, 8 s puis 10 s.
- Verrouiller l'écran ou passer au second plan ne coupe plus le lien Bluetooth.

## 5. Ce qu'il faut vérifier
- Message tapé → arrive sur l'autre téléphone en moins d'une seconde quand les deux sont à portée.
- La bulle passe « envoyé », puis « remis », puis « lu » quand l'autre ouvre la discussion.
- Éloigne les téléphones (hors portée) : la bulle reste « en attente ». Reviens : elle part seule.
- Verrouille l'écran du téléphone B : envoie depuis A. Le message doit arriver sans réouvrir B (si la veille est allumée).
- Redémarre l'application sur A : le contact reste connu, la reconnexion se fait seule.

## 6. Si ça échoue : lire le Diagnostic
1. Réglages → Diagnostic.
2. Vérifie : Bluetooth, autorisation à portée, nombre d'appareils à portée, messages en attente, journal des événements.
3. Copie le rapport (bouton rapport) et partage-le.

## 7. Mesure du ping (côté test, aucun bouton dans l'app)
La mesure se fait avec un transport simulé à 30 ms par trajet :

```
cd flutter
flutter test test/ping_measure_test.dart --reporter expanded
```

Chaque ligne `MESURE|...` donne le délai de réception, le ping aller-retour et la récupération après perte.
