# La Clé du Village

Mini jeu d'aventure top-down en Lua + LÖVE 11.x. Aucun asset externe : graphismes et sons sont générés par le code.

## Lancer

1. Installe LÖVE 11.5 : https://love2d.org
2. Dans ce dossier : `love .`
   (ou glisse le dossier sur l'exécutable LÖVE)

## Commandes

| Action | Touches |
|---|---|
| Se déplacer | ZQSD (AZERTY) / WASD (QWERTY) / flèches |
| Frapper | Espace ou J |
| Parler / continuer un dialogue | E ou Entrée |
| Quitter | Échap |

## But

Parle à l'Ancien, retrouve la clé au sud-ouest, ouvre la porte au nord-est et récupère le trésor. Les slimes te font perdre un coeur ; les coeurs au sol (ou lâchés par les slimes) te soignent.

## Structure

- `conf.lua` : fenêtre 800x600
- `world.lua` : carte (tableau de chaînes), collisions, dessin du décor
- `main.lua` : joueur, ennemis, dialogues, interface, sons

## Idées pour continuer

- Ajouter une 2e carte (donjon) et un changement de salle via une porte
- Un inventaire, de nouveaux objets (bombes, potions)
- Des sprites : remplacer les `love.graphics.rectangle/circle` par des images
- Un boss à la fin du donjon
