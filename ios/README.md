# Appli iPhone

La même interface que l'appli web, avec le Bluetooth et le micro natifs : connexion automatique à l'ouverture, sans Bluefy. iOS 17.5 ou plus récent.

## Installer (PC Windows)

1. Télécharge [R990BT.ipa](https://github.com/lucienbaz1/r990bt/releases/download/iphone/R990BT.ipa).
2. Installe [Sideloadly](https://sideloadly.io) et suis ses prérequis (iTunes et iCloud dans la version du site d'Apple).
3. Branche l'iPhone en USB, glisse `R990BT.ipa` dans Sideloadly, saisis ton identifiant Apple et lance.
4. Sur l'iPhone : Réglages > Général > VPN et gestion de l'appareil > ton identifiant > Faire confiance.
5. Réglages > Confidentialité et sécurité > Mode développeur : active-le, puis redémarre.

Avec un compte Apple gratuit, l'appli expire au bout de 7 jours. Laisse l'actualisation automatique de Sideloadly activée, ou réinstalle par-dessus sans supprimer l'appli : les réglages sont conservés.

## Code

`Sources/Speaker.swift` (Bluetooth), `RoomAudio.swift` et `Meter.swift` (calibration), `Bridge.swift` (relie la page au natif), `App.swift`. L'interface est `../index.html`, partagée avec le site. L'IPA est compilé et essayé dans un simulateur par `.github/workflows/iphone.yml`.
