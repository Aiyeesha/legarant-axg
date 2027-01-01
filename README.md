# LEGARANT – AXG : Salesforce ⇄ Heroku

Projet de formation (titre RNCP 6 « Développeur Concepteur Logiciel », OpenClassrooms). Scénario fictif : LEGARANT, assureur français, rachète AXG en Allemagne. Il faut reprendre les clients d'AXG dans Salesforce et préparer les données pour une application mobile.

## Deux voies d'intégration

```
Reprise AXG        ──►  API Apex REST (/services/apexrest/v1/…)  ──►  Salesforce
Application mobile ◄─►  API Node.js ◄─► Heroku Postgres ◄─► Heroku Connect ◄─► Salesforce
```

| Dossier | Contenu |
| --- | --- |
| [`salesforce/`](salesforce) | 3 API Apex REST, triggers d'External ID, règles de doublons, Permission Set, tests |
| [`heroku/`](heroku) | API SOCMOB (Express, PostgreSQL) et console web de test |
| [`postman/`](postman) | Collections : API Apex, API standard Salesforce, API Heroku |
| [`checks/`](checks) | Contrôles automatiques du Permission Set et des fichiers Postman |

## API Apex REST

L'API standard ne couvre pas deux règles du cahier des charges : vérifier l'e-mail avant de créer un contact, et désactiver un contact au lieu de le supprimer. D'où ces contrôleurs.

| Ressource | `POST` | `GET` | `PATCH` | `DELETE` |
| --- | --- | --- | --- | --- |
| `/v1/contacts` | crée, ou renvoie le contact qui a déjà cet External ID ou cet e-mail | lit | modifie | passe `Active__c` à `false` |
| `/v1/accounts` | crée, ou renvoie le compte qui a déjà cet External ID | lit | modifie | supprime, si l'utilisateur en a le droit (403 pour l'utilisateur d'intégration) |
| `/v1/contracts` | crée, ou renvoie le contrat qui a déjà cet External ID | lit | modifie | passe le statut à `Cancelled` |

`GET`, `PATCH` et `DELETE` acceptent l'Id Salesforce ou l'External ID (`AXG_…_Id__c`). Un trigger remplit l'External ID quand il est vide.

## Doublons

1. L'API Apex et l'API Heroku cherchent l'e-mail avant de créer un contact.
2. La règle `Contact_Prevent_Duplicates` (e-mail, ou prénom et nom proches) alerte dans l'interface et rejette les écritures venues de Heroku Connect.

## Droits de l'utilisateur d'intégration

Le Permission Set `INTG_API_Policies_CRUD` donne l'accès API, l'écriture sur Account, Contact et Contract, et la lecture sur Order, Product2 et Pricebook2. Il n'autorise aucune suppression. Les tests Apex des API s'exécutent avec un utilisateur à profil minimal qui n'a que ce Permission Set.

## Branches

`staging` reçoit les changements, `main` contient la version validée. Le passage de l'une à l'autre se fait par pull request. À chaque pull request et à chaque envoi sur ces branches, GitHub Actions lance les tests Node.js, les contrôles et la recherche de secrets.

Le déploiement vers Salesforce et Heroku reste manuel.

### Tests Apex sur GitHub

Quand `salesforce/` change, le contrôle « Apex » lance les tests en simulation dans une org Salesforce. Rien n'y est enregistré. Il a besoin du secret `SFDX_AUTH_URL` ; sans lui, il est ignoré.

Utiliser une org réservée aux tests (Developer Edition ou Playground) : ce secret donne accès à toute l'org.

```powershell
sf org login web --alias legarant-ci
(sf org auth show-sfdx-auth-url --target-org legarant-ci --json | ConvertFrom-Json).result.sfdxAuthUrl | gh secret set SFDX_AUTH_URL --repo Aiyeesha/legarant-axg
```

La valeur va directement dans GitHub, sans s'afficher.

## Installer

**Salesforce** (Developer Edition, Playground ou sandbox) :

```bash
cd salesforce
sf org login web --alias legarant
# Simulation : lance les tests, n'enregistre rien
sf project deploy start --dry-run --source-dir force-app --target-org legarant \
  --test-level RunSpecifiedTests --tests AccountApiV1Test --tests ContactApiV1Test \
  --tests ContractApiV1Test --tests AXG_IdGeneratorHandlerTest
```

Le déploiement ajoute le statut de contrat `Cancelled`. La Connected App (OAuth, Client Credentials) se crée dans l'org : elle n'est pas versionnée.

**Heroku** : voir [`heroku/README.md`](heroku/README.md).

## Tests

| Quoi | Résultat |
| --- | --- |
| Apex, en simulation sur une Developer Edition (1er janvier 2027) | 16 tests sur 16, 81 % des lignes couvertes |
| API Heroku | clé exigée sur toutes les routes de données |

## Limites

- L'API Heroku est testée sans base de données : les requêtes SQL ne sont pas couvertes.
- Le Permission Set réduit est validé pour les API Apex. Il reste à l'essayer avec Heroku Connect.
