@RestResource(urlMapping='/v1/accounts/*')
global with sharing class AccountApiV1 {

    private static void respond(Integer code, String json) {
        RestContext.response.statusCode  = code;
        RestContext.response.addHeader('Content-Type','application/json');
        RestContext.response.responseBody = Blob.valueOf(json);
    }
    private static Boolean isSfId(String key) {
        try { Id d=(Id)key; } catch(Exception e){ return false; }
        return key != null && key.length()>=3 && key.substring(0,3)=='001';
    }
    private static void ensureCreate(){ if(!Schema.sObjectType.Account.isCreateable()){ respond(403,'{"error":"Account create not allowed"}'); throw new AuraHandledException('403'); } }
    private static void ensureRead(){   if(!Schema.sObjectType.Account.isAccessible()){ respond(403,'{"error":"Account read not allowed"}');   throw new AuraHandledException('403'); } }
    private static void ensureUpdate(){ if(!Schema.sObjectType.Account.isUpdateable()){ respond(403,'{"error":"Account update not allowed"}'); throw new AuraHandledException('403'); } }
    private static void ensureDelete(){ if(!Schema.sObjectType.Account.isDeletable()){  respond(403,'{"error":"Account delete not allowed"}'); throw new AuraHandledException('403'); } }

    /* POST /v1/accounts */
    @HttpPost
    global static void createOne() {
        try {
            ensureCreate();
            Map<String,Object> b = (Map<String,Object>) JSON.deserializeUntyped(RestContext.request.requestBody.toString());
            String name = (String) b.get('Name');
            if (String.isBlank(name)) { respond(400,'{"error":"Name requis."}'); return; }

            // Si ExternalId fourni et déjà existant → renvoyer l’existant
            if (b.containsKey('AXG_Account_Id__c')) {
                String ext = (String) b.get('AXG_Account_Id__c');
                if (!String.isBlank(ext)) {
                    List<Account> ex = [SELECT Id FROM Account WHERE AXG_Account_Id__c=:ext LIMIT 1];
                    if (!ex.isEmpty()) { respond(200,'{"ok":true,"existing":true,"id":"'+ex[0].Id+'"}'); return; }
                }
            }

            Account a = new Account(
                Name = name,
                Phone = (String) b.get('Phone'),
                Website = (String) b.get('Website'),
                BillingCity = (String) b.get('BillingCity'),
                ShippingCity = (String) b.get('ShippingCity')
            );
            if (b.containsKey('AXG_Account_Id__c')) a.AXG_Account_Id__c = (String) b.get('AXG_Account_Id__c');

            SObjectAccessDecision sec = Security.stripInaccessible(AccessType.CREATABLE, new List<SObject>{ a });
            // stripInaccessible renvoie des copies : l'Id créé est sur la copie insérée
            List<Account> created = (List<Account>) sec.getRecords();
            insert created;
            respond(201,'{"ok":true,"id":"'+created[0].Id+'"}');

        } catch (AuraHandledException ahx) {
        } catch (JSONException je) { respond(400,'{"error":"JSON invalide."}'); }
          catch (DmlException dmx){ respond(400,'{"error":"Validation/DML: '+String.escapeSingleQuotes(dmx.getDmlMessage(0))+'"}'); }
          catch (Exception e)     { respond(500,'{"error":"Erreur serveur."}'); }
    }

    /* GET /v1/accounts/{IdSF|AXG_Account_Id__c} */
    @HttpGet
    global static void getOne() {
        try {
            ensureRead();
            String key = RestContext.request.requestURI.substringAfterLast('/');
            if (String.isBlank(key)) { respond(400,'{"error":"Identifiant requis."}'); return; }
            List<Account> L = isSfId(key)
                ? [SELECT Id, Name, Phone, Website, Industry, NumberOfEmployees, Active__c, AXG_Account_Id__c, BillingCity, ShippingCity FROM Account WHERE Id=: (Id) key LIMIT 1]
                : [SELECT Id, Name, Phone, Website, Industry, NumberOfEmployees, Active__c, AXG_Account_Id__c, BillingCity, ShippingCity FROM Account WHERE AXG_Account_Id__c=: key LIMIT 1];
            if (L.isEmpty()) { respond(404,'{"error":"Account introuvable."}'); return; }
            Account a = L[0];
            respond(200, JSON.serialize(new Map<String,Object>{
              'id'=>a.Id,'externalId'=>a.AXG_Account_Id__c,'name'=>a.Name,'phone'=>a.Phone,'website'=>a.Website,
              'industry'=>a.Industry,'numberOfEmployees'=>a.NumberOfEmployees,'active'=>a.Active__c,
              'billingCity'=>a.BillingCity,'shippingCity'=>a.ShippingCity
            }));
        } catch (AuraHandledException ahx) {
        } catch (Exception e) { respond(500,'{"error":"Erreur serveur."}'); }
    }

    /* PATCH /v1/accounts/{IdSF|AXG_Account_Id__c} */
    @HttpPatch
global static void patchOne() {
    try {
        ensureUpdate();
        String key = RestContext.request.requestURI.substringAfterLast('/');
        if (String.isBlank(key)) { respond(400,'{"error":"Identifiant requis."}'); return; }

        Map<String,Object> b = (Map<String,Object>) JSON.deserializeUntyped(RestContext.request.requestBody.toString());
        if (b==null || b.isEmpty()) { respond(400,'{"error":"Aucun champ."}'); return; }

        Account a = (isSfId(key))
            ? [SELECT Id FROM Account WHERE Id=: (Id) key LIMIT 1]
            : [SELECT Id FROM Account WHERE AXG_Account_Id__c=: key LIMIT 1]
              .isEmpty() ? null : [SELECT Id FROM Account WHERE AXG_Account_Id__c=: key LIMIT 1];

        if (a==null) { respond(404,'{"error":"Account introuvable."}'); return; }

        Set<String> allowed = new Set<String>{
            'Name','Phone','Website','Industry','NumberOfEmployees',
            'Type','Rating','AccountSource','Active__c',
            'BillingStreet','BillingCity','BillingPostalCode','BillingCountry',
            'ShippingStreet','ShippingCity','ShippingPostalCode','ShippingCountry'
        };

        for (String k : b.keySet()) {
            if (allowed.contains(k)) {
                a.put(k, b.get(k));
            }
        }

        SObjectAccessDecision dec = Security.stripInaccessible(AccessType.UPDATABLE, new List<SObject>{ a });
        update (List<SObject>)dec.getRecords();

        respond(200, '{"result":"updated","accountId":"'+a.Id+'"}');
    } catch (AuraHandledException ahx) {
        // déjà répondu
    } catch (Exception e) {
        respond(500,'{"error":"Erreur serveur."}');
    }
}


    /* DELETE /v1/accounts/{IdSF|AXG_Account_Id__c} — suppression standard */
    @HttpDelete
    global static void deleteOne() {
        try {
            ensureDelete();
            String key = RestContext.request.requestURI.substringAfterLast('/');
            if (String.isBlank(key)) { respond(400,'{"error":"Identifiant requis."}'); return; }
            List<Account> L = isSfId(key) ? [SELECT Id FROM Account WHERE Id=: (Id) key LIMIT 1]
                                          : [SELECT Id FROM Account WHERE AXG_Account_Id__c=: key LIMIT 1];
            if (L.isEmpty()) { respond(404,'{"error":"Account introuvable."}'); return; }
            delete L[0];
            respond(200,'{"ok":true}');
        } catch (AuraHandledException ahx) {
        } catch (DmlException dmx){ respond(400,'{"error":"Validation/DML: '+String.escapeSingleQuotes(dmx.getDmlMessage(0))+'"}'); }
          catch (Exception e)     { respond(500,'{"error":"Erreur serveur."}'); }
    }
}