# Postman

| Collection | Cible | Environnement |
| --- | --- | --- |
| `LEGARANT-AXG-Apex-REST` | API Apex (`/services/apexrest/v1/…`) | `LEGARANT-AXG-Salesforce` |
| `LEGARANT-AXG-API-standard` | API REST standard (`/services/data/…`), lots compris | `LEGARANT-AXG-Salesforce` |
| `LEGARANT-SOCMOB-Heroku` | API du dossier `heroku/` | `LEGARANT-SOCMOB-Heroku` |

Importer la collection et son environnement, puis saisir les identifiants dans Postman, jamais dans ces fichiers. Commencer par une requête `Auth – Get Access Token` pour Salesforce.

Les lots utilisent `allOrNone: false` : chaque enregistrement est traité séparément, une erreur ne bloque pas les autres.
