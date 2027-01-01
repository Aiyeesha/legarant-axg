# API SOCMOB (Heroku)

API Express qui lit et écrit les tables `salesforce.*` d'une base Postgres synchronisée par Heroku Connect.

```bash
npm install
cp .env.example .env   # renseigner DATABASE_URL et API_KEY
npm start              # http://localhost:3000
npm test
```

| Variable | Rôle |
| --- | --- |
| `DATABASE_URL` | Base Postgres de Heroku Connect |
| `API_KEY` | Clé exigée dans l'en-tête `X-Api-Key` |
| `ALLOWED_ORIGINS` | Origines autorisées (CORS) |
| `DATABASE_SSL_REJECT_UNAUTHORIZED` | Vérification du certificat de la base |
| `RATE_LIMIT_WINDOW_MS`, `RATE_LIMIT_MAX` | Limite du nombre de requêtes |

## Sécurité

Toutes les routes de données exigent la clé : `401` si elle manque ou si elle est fausse, `503` si le serveur n'en a pas. Seuls `/health` et la console de test sont publics.

## Identifiants

Après une création, l'API renvoie `id` (Heroku Connect). `GET /contact/:id/status` (ou `/account`, `/contract`) donne ensuite `sfid`, l'Id Salesforce, une fois la synchronisation faite. Les autres routes utilisent `sfid`.

`DELETE /contact/:sfid` passe `active__c` à `false` : aucune ligne n'est supprimée.

## Déployer depuis ce sous-dossier

```bash
git subtree push --prefix heroku <remote-heroku> main
```
