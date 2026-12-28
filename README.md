# LOTRate

**Lua Of the Rates** : *One Lua to rule them all*

Script Lua pour EdgeTX : saisis tes rates sur la radio, puis écrase celles du drone.
Pour Betaflight avec un lien ELRS ou Crossfire.

## Fonctions

- 3 profils sur la radio, avec des noms personnalisés (8 caractères max)
- Les 5 types de rates : ACTUAL, BETAFLIGHT, RACEFLIGHT, KISS, QUICK
- Roll, pitch et yaw (ne touche ni au throttle, ni aux PID, ni aux filtres)
- Envoi, sauvegarde, puis relecture de vérification
- Comparaison radio / drone avec `LIRE DRONE`

## Installation

Copie `LOTRate.lua` dans `/SCRIPTS/TOOLS/` sur la carte SD de la radio.

## Utilisation

1. Allume le drone, désarmé, et attends la liaison.
2. Sur la radio : SYS → Tools → **LOTRate**.
3. Choisis un profil, modifie les valeurs si besoin, puis `ENVOYER` et confirme.

L'envoi écrase le **profil de rates actif** du drone. Les valeurs de départ sont des
valeurs par défaut : saisis les tiennes avant d'envoyer. Changer de type ne convertit
pas les valeurs.

## Avertissement

Testé en conditions réelles. Par prudence, fais le premier essai **hélices démontées**, puis vérifie
dans Betaflight Configurator.

## Licence

[MIT](LICENSE)
