# R990BT

Télécommande libre pour les enceintes Edifier R990BT, dans un seul fichier HTML (Web Bluetooth). Pas de compte, pas de serveur, pas de dépendance.

## Sur PC (Windows, macOS)

Ouvre `index.html` dans Chrome ou Edge, puis **Connecter l'enceinte** et choisis **EDIFIER BLE**. Firefox et Safari n'ont pas le Web Bluetooth.

## Sur téléphone

Ouvre **https://lucienbaz1.github.io/r990bt/** dans Chrome sur Android (Bluefy sur iPhone), puis « Ajouter à l'écran d'accueil ».

## Appli iPhone

Version native, sans Bluefy : [installation](ios/README.md).

## Améliorer le son

L'onglet **Son** propose des corrections par défaut ressenti, et une calibration : l'enceinte joue un souffle, le micro du téléphone mesure, l'appli calcule six bandes. Un micro de téléphone est approximatif : l'appli ne remonte jamais la bande la plus grave et laisse la plus aiguë à plat. La mesure reste dans le téléphone.

Sur iPhone, iOS coupe la sortie Bluetooth de la page dès que le micro écoute : le souffle se joue alors depuis un second appareil relié à l'enceinte, avec `souffle.html`.

## Code

Tout est dans `index.html`, en six parties : protocole (`Proto`), transports Bluetooth et démo, session, commandes, interface, calibration (`Room`).

L'appli n'envoie jamais de mise à jour de firmware, de réinitialisation d'usine ni d'effacement des appairages.

## Limites

- Une seule appli de contrôle à la fois : ferme ConneX.
- L'enceinte ne peut pas être rallumée à distance.
- Protocole relevé sur la R990BT en firmware 1.0.2 (identifiant BLE `d300`). Les révisions plus récentes peuvent différer.

Licence MIT. Protocole d'après [edifier-r990bt-control](https://github.com/frangiac0/edifier-r990bt-control). Projet non officiel, sans lien avec Edifier.
