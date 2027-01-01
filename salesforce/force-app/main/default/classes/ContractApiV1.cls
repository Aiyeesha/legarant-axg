@RestResource(urlMapping='/v1/contracts/*')
global with sharing class ContractApiV1 {

    /* ---------------- Utils ---------------- */
    private static void respond(Integer code, String json) {
        RestContext.response.statusCode  = code;
        RestContext.response.addHeader('Content-Type','application/json');
        RestContext.response.responseBody = Blob.valueOf(json);
    }
    private static Boolean isSfId(String key) {
        try { Id d=(Id)key; } catch(Exception e){ return false; }
        return key != null && key.length()>=3 && key.substring(0,3)=='800';
    }
    private static void ensureCreate(){ if(!Schema.sObjectType.Contract.isCreateable()){ respond(403,'{"error":"Contract create not allowed"}'); throw new AuraHandledException('403'); } }
    private static void ensureRead(){   if(!Schema.sObjectType.Contract.isAccessible()){ respond(403,'{"error":"Contract read not allowed"}');   throw new AuraHandledException('403'); } }
    private static void ensureUpdate(){ if(!Schema.sObjectType.Contract.isUpdateable()){ respond(403,'{"error":"Contract update not allowed"}'); throw new AuraHandledException('403'); } }
    private static void ensureDelete(){ if(!Schema.sObjectType.Contract.isDeletable()){  respond(403,'{"error":"Contract delete not allowed"}'); throw new AuraHandledException('403'); } }

    // Parse sûr pour dates venant de JSON.deserializeUntyped (strings ISO 'YYYY-MM-DD')
    private static Date parseDate(Object v) {
        if (v == null) return null;
        if (v instanceof Date)   return (Date) v;
        if (v instanceof String) {
            String s = (String) v;
            if (!String.isBlank(s)) {
                try { return Date.valueOf(s); } catch (Exception e) { /* continue */ }
            }
        }
        throw new AuraHandledException('400_BAD_DATE');
    }

    // Calcule un nombre de mois (entier) entre start et end
    private static Integer monthsBetween(Date startDt, Date endDt) {
        if (startDt == null || endDt == null) return null;
        Integer m = (endDt.year() - startDt.year()) * 12 + (endDt.month() - startDt.month());
        if (endDt.day() < startDt.day()) m--; // ajuste si jour fin < jour début
        return m;
    }

    /* ===================== POST /v1/contracts ===================== */
    @HttpPost
    global static void createOne() {
        try {
            ensureCreate();
            Map<String,Object> b = (Map<String,Object>) JSON.deserializeUntyped(RestContext.request.requestBody.toString());

            // 1) Résoudre l’Account
            Id accountId;
            if (b.containsKey('AccountExternalId')) {
                List<Account> acc = [SELECT Id FROM Account WHERE AXG_Account_Id__c=: (String) b.get('AccountExternalId') LIMIT 1];
                if (acc.isEmpty()) { respond(400,'{"error":"AccountExternalId introuvable."}'); return; }
                accountId = acc[0].Id;
            } else if (b.containsKey('AccountId') && b.get('AccountId') != null) {
                accountId = (Id) b.get('AccountId');
            } else {
                respond(400,'{"error":"AccountExternalId ou AccountId requis."}');
                return;
            }

            // 2) Si ExternalId fourni et existant → renvoyer l’existant
            if (b.containsKey('AXG_Contract_Id__c')) {
                String ext = (String) b.get('AXG_Contract_Id__c');
                if (!String.isBlank(ext)) {
                    List<Contract> ex = [SELECT Id FROM Contract WHERE AXG_Contract_Id__c=:ext LIMIT 1];
                    if (!ex.isEmpty()) { respond(200,'{"ok":true,"existing":true,"id":"'+ex[0].Id+'"}'); return; }
                }
            }

            // 3) Champs métier + gestion EndDate ⇒ ContractTerm
            Date startDate = parseDate(b.get('StartDate'));
            Integer term   = (Integer) b.get('ContractTerm');
            Date endDateIn = parseDate(b.get('EndDate'));

            if (endDateIn != null) {
                if (startDate == null) { respond(400,'{"error":"StartDate requis si EndDate est fourni."}'); return; }
                Integer calc = monthsBetween(startDate, endDateIn);
                if (calc == null || calc < 0) { respond(400,'{"error":"EndDate doit être après StartDate."}'); return; }
                term = calc;
            }

            Contract ct = new Contract(
                AccountId    = accountId,
                Status       = (String)  b.get('Status'),
                StartDate    = startDate,
                ContractTerm = term,
                Description  = (String)  b.get('Description'),
                SpecialTerms = (String)  b.get('SpecialTerms')
            );
            if (b.containsKey('AXG_Contract_Id__c')) ct.AXG_Contract_Id__c = (String) b.get('AXG_Contract_Id__c');

            SObjectAccessDecision sec = Security.stripInaccessible(AccessType.CREATABLE, new List<SObject>{ ct });
            // stripInaccessible renvoie des copies : l'Id créé est sur la copie insérée
            List<Contract> created = (List<Contract>) sec.getRecords();
            insert created;
            respond(201,'{"ok":true,"id":"'+created[0].Id+'"}');

        } catch (AuraHandledException ahx) {
            // 400_BAD_DATE par ex.
            if (ahx.getMessage() == '400_BAD_DATE') respond(400,'{"error":"Date invalide (format attendu YYYY-MM-DD)."}');
        } catch (JSONException je) { respond(400,'{"error":"JSON invalide."}'); }
          catch (DmlException dmx){ respond(400,'{"error":"Validation/DML: '+String.escapeSingleQuotes(dmx.getDmlMessage(0))+'"}'); }
          catch (Exception e)     { respond(500,'{"error":"Erreur serveur."}'); }
    }

    /* ===================== GET /v1/contracts/{IdSF|AXG_Contract_Id__c} ===================== */
    @HttpGet
    global static void getOne() {
        try {
            ensureRead();
            String key = RestContext.request.requestURI.substringAfterLast('/');
            if (String.isBlank(key)) { respond(400,'{"error":"Identifiant requis."}'); return; }

            List<Contract> L = isSfId(key)
                ? [SELECT Id, AXG_Contract_Id__c, ContractNumber, AccountId, Status, StartDate, EndDate, ContractTerm, Description, SpecialTerms FROM Contract WHERE Id=: (Id) key LIMIT 1]
                : [SELECT Id, AXG_Contract_Id__c, ContractNumber, AccountId, Status, StartDate, EndDate, ContractTerm, Description, SpecialTerms FROM Contract WHERE AXG_Contract_Id__c=: key LIMIT 1];
            if (L.isEmpty()) { respond(404,'{"error":"Contract introuvable."}'); return; }
            Contract c = L[0];

            respond(200, JSON.serialize(new Map<String,Object>{
                'id'=>c.Id,'externalId'=>c.AXG_Contract_Id__c,'contractNumber'=>c.ContractNumber,'accountId'=>c.AccountId,
                'status'=>c.Status,'startDate'=>c.StartDate,'endDate'=>c.EndDate,'contractTerm'=>c.ContractTerm,
                'description'=>c.Description,'specialTerms'=>c.SpecialTerms
            }));

        } catch (AuraHandledException ahx) {
        } catch (Exception e) { respond(500,'{"error":"Erreur serveur."}'); }
    }

    /* ===================== PATCH /v1/contracts/{IdSF|AXG_Contract_Id__c} ===================== */
    @HttpPatch
    global static void patchOne() {
        try {
            ensureUpdate();
            String key = RestContext.request.requestURI.substringAfterLast('/');
            if (String.isBlank(key)) { respond(400,'{"error":"Identifiant requis."}'); return; }

            Map<String,Object> b = (Map<String,Object>) JSON.deserializeUntyped(RestContext.request.requestBody.toString());
            if (b==null || b.isEmpty()) { respond(400,'{"error":"Aucun champ."}'); return; }

            List<Contract> L = isSfId(key)
                ? [SELECT Id, AccountId, StartDate, ContractTerm FROM Contract WHERE Id=: (Id) key LIMIT 1]
                : [SELECT Id, AccountId, StartDate, ContractTerm FROM Contract WHERE AXG_Contract_Id__c=: key LIMIT 1];
            if (L.isEmpty()) { respond(404,'{"error":"Contract introuvable."}'); return; }
            Contract ct = L[0];

            // Réassignation Account si demandé
            if (b.containsKey('AccountExternalId')) {
                List<Account> acc = [SELECT Id FROM Account WHERE AXG_Account_Id__c=: (String) b.get('AccountExternalId') LIMIT 1];
                if (acc.isEmpty()) { respond(400,'{"error":"AccountExternalId introuvable."}'); return; }
                ct.AccountId = acc[0].Id;
            } else if (b.containsKey('AccountId') && b.get('AccountId')!=null) {
                ct.AccountId = (Id) b.get('AccountId');
            }

            // Recalcule le ContractTerm si EndDate est fourni (ne jamais toucher EndDate en écriture)
            Date newStart = null, endDateIn = null;
            try { newStart = parseDate(b.get('StartDate')); } catch (AuraHandledException ex) { /* ignore si non fourni */ }
            try { endDateIn = parseDate(b.get('EndDate')); } catch (AuraHandledException ex) { /* ignore si non fourni */ }
            Integer newTerm = (Integer) b.get('ContractTerm');

            if (endDateIn != null) {
                Date baseStart = (newStart != null) ? newStart : ct.StartDate;
                if (baseStart == null) { respond(400,'{"error":"StartDate requis pour recalculer ContractTerm depuis EndDate."}'); return; }
                Integer calc = monthsBetween(baseStart, endDateIn);
                if (calc == null || calc < 0) { respond(400,'{"error":"EndDate doit être après StartDate."}'); return; }
                newTerm = calc;
            }

            if (newStart != null) ct.StartDate = newStart;
            if (newTerm  != null) ct.ContractTerm = newTerm;

            if (b.containsKey('Status'))        ct.Status        = (String)  b.get('Status');
            if (b.containsKey('Description'))   ct.Description   = (String)  b.get('Description');
            if (b.containsKey('SpecialTerms'))  ct.SpecialTerms  = (String)  b.get('SpecialTerms');

            SObjectAccessDecision sec = Security.stripInaccessible(AccessType.UPDATABLE, new List<SObject>{ ct });
            update (List<Contract>) sec.getRecords();
            respond(200,'{"ok":true,"id":"'+ct.Id+'"}');

        } catch (AuraHandledException ahx) {
            if (ahx.getMessage() == '400_BAD_DATE') respond(400,'{"error":"Date invalide (format attendu YYYY-MM-DD)."}');
        } catch (JSONException je) { respond(400,'{"error":"JSON invalide."}'); }
          catch (DmlException dmx){ respond(400,'{"error":"Validation/DML: '+String.escapeSingleQuotes(dmx.getDmlMessage(0))+'"}'); }
          catch (Exception e)     { respond(500,'{"error":"Erreur serveur."}'); }
    }

    /* ===================== DELETE (soft delete) /v1/contracts/{IdSF|AXG_Contract_Id__c} ===================== */
    @HttpDelete
    global static void deleteOne() {
        try {
            ensureUpdate(); // soft delete = update du statut
            String key = RestContext.request.requestURI.substringAfterLast('/');
            if (String.isBlank(key)) { respond(400,'{"error":"Identifiant requis."}'); return; }

            List<Contract> L = isSfId(key)
                ? [SELECT Id, Status FROM Contract WHERE Id=: (Id) key LIMIT 1]
                : [SELECT Id, Status FROM Contract WHERE AXG_Contract_Id__c=: key LIMIT 1];

            if (L.isEmpty()) { respond(404,'{"error":"Contract introuvable."}'); return; }

            Contract c = L[0];
            c.Status = 'Cancelled';
            SObjectAccessDecision sec = Security.stripInaccessible(AccessType.UPDATABLE, new List<SObject>{ c });
            update (List<Contract>) sec.getRecords();

            respond(200,'{"ok":true,"message":"Contract annulé (soft delete)."}');
        } catch (AuraHandledException ahx) {
        } catch (DmlException dmx){ respond(400,'{"error":"Validation/DML: '+String.escapeSingleQuotes(dmx.getDmlMessage(0))+'"}'); }
          catch (Exception e)     { respond(500,'{"error":"Erreur serveur."}'); }
    }
}