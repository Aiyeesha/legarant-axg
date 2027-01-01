@RestResource(urlMapping='/v1/contacts/*')
global with sharing class ContactApiV1 {

    /* ---------- Utils ---------- */
    private static void respond(Integer code, String json) {
        RestContext.response.statusCode  = code;
        RestContext.response.addHeader('Content-Type','application/json');
        RestContext.response.responseBody = Blob.valueOf(json);
    }
    private static Boolean isValidEmail(String e) {
        if (String.isBlank(e)) return false;
        Pattern p = Pattern.compile('^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$');
        return p.matcher(e).matches();
    }
    private static Boolean isSfId(String key) {
        try { Id d = (Id) key; return true; } catch (Exception e) { return false; }
    }
    private static void ensureCreate() {
        if (!Schema.sObjectType.Contact.isCreateable()) {
            respond(403, '{"error":"Insufficient access: Contact create not allowed."}');
            throw new AuraHandledException('403');
        }
    }
    private static void ensureRead() {
        if (!Schema.sObjectType.Contact.isAccessible()) {
            respond(403, '{"error":"Insufficient access: Contact read not allowed."}');
            throw new AuraHandledException('403');
        }
    }
    private static void ensureUpdate() {
        if (!Schema.sObjectType.Contact.isUpdateable()) {
            respond(403, '{"error":"Insufficient access: Contact update not allowed."}');
            throw new AuraHandledException('403');
        }
    }

    /* ============ POST /v1/contacts ============ */
    @HttpPost
    global static void createOrReturnByEmail() {
        try {
            ensureCreate();
            Map<String,Object> b = (Map<String,Object>) JSON.deserializeUntyped(RestContext.request.requestBody.toString());
            String email = (String) b.get('Email');
            String last  = (String) b.get('LastName');
            if (String.isBlank(last) || !isValidEmail(email)) { respond(400,'{"error":"Email valide et LastName requis."}'); return; }

            // ExternalId fourni et déjà connu : renvoyer le contact existant
            String ext = (String) b.get('AXG_Contact_Id__c');
            if (!String.isBlank(ext)) {
                List<Contact> ex = [SELECT Id FROM Contact WHERE AXG_Contact_Id__c=:ext LIMIT 1];
                if (!ex.isEmpty()) { respond(200, '{"ok":true,"existing":true,"contactId":"'+ex[0].Id+'"}'); return; }
            }

            // existe déjà par email ?
            List<Contact> dup = [SELECT Id FROM Contact WHERE Email=:email LIMIT 1];
            if (!dup.isEmpty()) { respond(200, '{"ok":true,"existing":true,"contactId":"'+dup[0].Id+'"}'); return; }

            // rattachement (optionnel)
            Id accountId;
            if (b.containsKey('AccountExternalId')) {
                List<Account> acc = [SELECT Id FROM Account WHERE AXG_Account_Id__c=: (String) b.get('AccountExternalId') LIMIT 1];
                if (acc.isEmpty()) { respond(400,'{"error":"AccountExternalId introuvable."}'); return; }
                accountId = acc[0].Id;
            } else if (b.containsKey('AccountId') && b.get('AccountId') != null) {
                accountId = (Id) b.get('AccountId');
            }

            Contact c = new Contact(
                FirstName   = (String) b.get('FirstName'),
                LastName    = last,
                Email       = email,
                MobilePhone = (String) b.get('MobilePhone'),
                AccountId   = accountId,
                Active__c   = true
            );
            // Sans ExternalId reçu, le trigger en génère un
            if (!String.isBlank(ext)) c.AXG_Contact_Id__c = ext;
            SObjectAccessDecision sec = Security.stripInaccessible(AccessType.CREATABLE, new List<SObject>{ c });
            insert (List<Contact>) sec.getRecords();
            Contact created = ((List<Contact>) sec.getRecords())[0];
            respond(201,'{"ok":true,"existing":false,"contactId":"'+created.Id+'"}');

        } catch (AuraHandledException ahx) {
        } catch (JSONException je) { respond(400,'{"error":"JSON invalide."}'); }
          catch (DmlException dmx){ respond(400,'{"error":"Validation/DML: '+String.escapeSingleQuotes(dmx.getDmlMessage(0))+'"}'); }
          catch (Exception e)     { respond(500,'{"error":"Erreur serveur."}'); }
    }

    /* ============ GET /v1/contacts/{IdSF|AXG_Contact_Id__c} ============ */
    @HttpGet
    global static void getOne() {
        try {
            ensureRead();
            String key = RestContext.request.requestURI.substringAfterLast('/');
            if (String.isBlank(key)) { respond(400,'{"error":"Identifiant requis."}'); return; }

            List<Contact> L = isSfId(key)
                ? [SELECT Id, FirstName, LastName, Email, Active__c, AXG_Contact_Id__c, AccountId FROM Contact WHERE Id=: (Id) key LIMIT 1]
                : [SELECT Id, FirstName, LastName, Email, Active__c, AXG_Contact_Id__c, AccountId FROM Contact WHERE AXG_Contact_Id__c=: key LIMIT 1];

            if (L.isEmpty()) { respond(404,'{"error":"Contact introuvable."}'); return; }
            Contact c = L[0];
            respond(200, JSON.serialize(new Map<String,Object>{
                'id'=>c.Id, 'externalId'=>c.AXG_Contact_Id__c, 'firstName'=>c.FirstName, 'lastName'=>c.LastName,
                'email'=>c.Email, 'active'=>c.Active__c, 'accountId'=>c.AccountId
            }));
        } catch (AuraHandledException ahx) {
        } catch (Exception e) { respond(500,'{"error":"Erreur serveur."}'); }
    }

    /* ============ PATCH /v1/contacts/{IdSF|AXG_Contact_Id__c} ============ */
    @HttpPatch
    global static void patchOne() {
        try {
            ensureUpdate();
            String key = RestContext.request.requestURI.substringAfterLast('/');
            if (String.isBlank(key)) { respond(400,'{"error":"Identifiant requis."}'); return; }
            Map<String,Object> b = (Map<String,Object>) JSON.deserializeUntyped(RestContext.request.requestBody.toString());
            if (b==null || b.isEmpty()) { respond(400,'{"error":"Aucun champ."}'); return; }
            if (b.containsKey('Email') && !isValidEmail((String)b.get('Email'))) { respond(400,'{"error":"Email invalide."}'); return; }

            List<Contact> L = isSfId(key) ? [SELECT Id FROM Contact WHERE Id=: (Id) key LIMIT 1]
                                          : [SELECT Id FROM Contact WHERE AXG_Contact_Id__c=: key LIMIT 1];
            if (L.isEmpty()) { respond(404,'{"error":"Contact introuvable."}'); return; }
            Contact c = L[0];

            Set<String> allowed = new Set<String>{
                'FirstName','LastName','Email','Phone','MobilePhone','Active__c',
                'MailingStreet','MailingCity','MailingPostalCode','MailingCountry','Title','Department','AccountId'
            };
            for (String k : b.keySet()) if (allowed.contains(k)) c.put(k, b.get(k));

            SObjectAccessDecision sec = Security.stripInaccessible(AccessType.UPDATABLE, new List<SObject>{ c });
            update (List<Contact>) sec.getRecords();
            respond(200,'{"ok":true,"id":"'+c.Id+'"}');

        } catch (AuraHandledException ahx) {
        } catch (JSONException je) { respond(400,'{"error":"JSON invalide."}'); }
          catch (DmlException dmx){ respond(400,'{"error":"Validation/DML: '+String.escapeSingleQuotes(dmx.getDmlMessage(0))+'"}'); }
          catch (Exception e)     { respond(500,'{"error":"Erreur serveur."}'); }
    }

    /* ============ DELETE (désactivation) /v1/contacts/{IdSF|AXG_Contact_Id__c} ============ */
    @HttpDelete
    global static void deactivate() {
        try {
            ensureUpdate();
            String key = RestContext.request.requestURI.substringAfterLast('/');
            if (String.isBlank(key)) { respond(400,'{"error":"Identifiant requis."}'); return; }

            List<Contact> L = isSfId(key) ? [SELECT Id, Active__c FROM Contact WHERE Id=: (Id) key LIMIT 1]
                                          : [SELECT Id, Active__c FROM Contact WHERE AXG_Contact_Id__c=: key LIMIT 1];
            if (L.isEmpty()) { respond(404,'{"error":"Contact introuvable."}'); return; }

            Contact c = L[0]; c.Active__c = false;
            SObjectAccessDecision sec = Security.stripInaccessible(AccessType.UPDATABLE, new List<SObject>{ c });
            update (List<Contact>) sec.getRecords();
            respond(200,'{"ok":true,"message":"Contact désactivé."}');

        } catch (AuraHandledException ahx) {
        } catch (DmlException dmx){ respond(400,'{"error":"Validation/DML: '+String.escapeSingleQuotes(dmx.getDmlMessage(0))+'"}'); }
          catch (Exception e)     { respond(500,'{"error":"Erreur serveur."}'); }
    }
}