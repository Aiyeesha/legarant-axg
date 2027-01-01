@IsTest
private class ContractApiV1Test {

    @IsTest
    static void testGetAndPatch_Contract_ByExternalId_And_ById() {
        System.runAs(IntegrationUserTestFactory.create()) {
        Account a = new Account(Name='A'); insert a;

        // Crée Contract (ExternalId auto via trigger si vide)
        Contract ct = new Contract(AccountId=a.Id, StartDate=System.today(), Status='Draft', ContractTerm=12);
        insert ct;
        ct = [SELECT Id, AXG_Contract_Id__c, AccountId, Status FROM Contract WHERE Id=:ct.Id];

        // GET par ExternalId
        RestRequest g1 = new RestRequest();
        g1.requestUri  = '/services/apexrest/v1/contracts/' + ct.AXG_Contract_Id__c;
        g1.httpMethod  = 'GET';
        RestContext.request  = g1;
        RestContext.response = new RestResponse();
        ContractApiV1.getOne();
        System.assertEquals(200, RestContext.response.statusCode, 'GET by externalId doit répondre 200');

        // PATCH (sans toucher Status) : ContractTerm + Description
        RestRequest p1 = new RestRequest();
        p1.requestUri  = '/services/apexrest/v1/contracts/' + ct.AXG_Contract_Id__c;
        p1.httpMethod  = 'PATCH';
        p1.requestBody = Blob.valueOf('{"ContractTerm":24,"Description":"Maj"}');
        RestContext.request  = p1;
        RestContext.response = new RestResponse();
        ContractApiV1.patchOne();
        System.assertEquals(200, RestContext.response.statusCode, 'PATCH by externalId doit répondre 200');
        Contract after1 = [SELECT ContractTerm, Description FROM Contract WHERE Id=:ct.Id];
        System.assertEquals(24, after1.ContractTerm);
        System.assertEquals('Maj', after1.Description);

        // PATCH par Id : changer Account via AccountExternalId
        Account b = new Account(Name='B'); insert b; 
        b = [SELECT Id, AXG_Account_Id__c FROM Account WHERE Id=:b.Id];
        RestRequest p2 = new RestRequest();
        p2.requestUri  = '/services/apexrest/v1/contracts/' + ct.Id;
        p2.httpMethod  = 'PATCH';
        p2.requestBody = Blob.valueOf('{"AccountExternalId":"'+b.AXG_Account_Id__c+'"}');
        RestContext.request  = p2;
        RestContext.response = new RestResponse();
        ContractApiV1.patchOne();
        System.assertEquals(200, RestContext.response.statusCode, 'PATCH by Id doit répondre 200');
        Contract after2 = [SELECT AccountId FROM Contract WHERE Id=:ct.Id];
        System.assertEquals(b.Id, after2.AccountId);
        }
    }
    

    @IsTest
    static void testGetPatch_BadCases() {
        System.runAs(IntegrationUserTestFactory.create()) {
        // GET sans id
        RestRequest gBad = new RestRequest();
        gBad.requestUri  = '/services/apexrest/v1/contracts/';
        gBad.httpMethod  = 'GET';
        RestContext.request  = gBad;
        RestContext.response = new RestResponse();
        ContractApiV1.getOne();
        System.assertEquals(400, RestContext.response.statusCode, 'GET sans id doit répondre 400');

        // PATCH not found
        RestRequest pBad = new RestRequest();
        pBad.requestUri  = '/services/apexrest/v1/contracts/AXG-CTR-DOESNOTEXIST';
        pBad.httpMethod  = 'PATCH';
        pBad.requestBody = Blob.valueOf('{"ContractTerm":18}');
        RestContext.request  = pBad;
        RestContext.response = new RestResponse();
        ContractApiV1.patchOne();
        System.assertEquals(404, RestContext.response.statusCode, 'PATCH not found doit répondre 404');
        }
    }

    @IsTest
static void test_Post_Create_UsesTermAndNotEndDate() {
        System.runAs(IntegrationUserTestFactory.create()) {
    Account a = new Account(Name='LEGARANT DE'); insert a;
    a = [SELECT Id, AXG_Account_Id__c FROM Account WHERE Id=:a.Id];

    Date startD = Date.newInstance(2025, 1, 15);
    Date endD   = Date.newInstance(2026, 1, 14); // fourni en entrée (non writable)

    Map<String,Object> body = new Map<String,Object>{
        'AccountExternalId' => a.AXG_Account_Id__c,
        'AXG_Contract_Id__c'=> 'TEST-CTR-POST-001',
        'Status'            => 'Draft',
        'StartDate'         => startD,
        'EndDate'           => endD,
        'Description'       => 'Créé via API',
        'SpecialTerms'      => '—'
    };

    RestRequest req = new RestRequest();
    req.requestUri  = '/services/apexrest/v1/contracts';
    req.httpMethod  = 'POST';
    req.requestBody = Blob.valueOf(JSON.serialize(body));
    RestContext.request  = req;
    RestContext.response = new RestResponse();

    ContractApiV1.createOne();
    System.assertEquals(201, RestContext.response.statusCode, 'POST doit créer (201)');

    Contract c = [SELECT Id, AccountId, Status, StartDate, EndDate, ContractTerm
                  FROM Contract WHERE AXG_Contract_Id__c = 'TEST-CTR-POST-001' LIMIT 1];

    System.assertEquals(a.Id, c.AccountId);
    System.assert(RestContext.response.responseBody.toString().contains(c.Id), 'POST doit renvoyer l\'Id créé');
    System.assertEquals('Draft', c.Status);
    System.assertEquals(startD, c.StartDate);

    // ✅ Vérifie que ContractTerm a bien été recalculé depuis l’EndDate d’entrée
    Integer expectedMonths = (endD.year() - startD.year())*12 + (endD.month() - startD.month());
    if (endD.day() < startD.day()) expectedMonths--;
    System.assertEquals(expectedMonths, c.ContractTerm, 'ContractTerm recalculé depuis EndDate+StartDate');

    // ✅ EndDate : on ne vérifie pas l’égalité exacte (org-dependent).
    // On garantit seulement que l’API ne l’a pas forcé "à tort" :
    //  - EndDate peut être null (selon org) ou présent mais ≥ StartDate.
    System.assert( c.EndDate == null || c.EndDate >= c.StartDate,
        'EndDate doit être null ou postérieur à StartDate (pas forcé par l’API)'
    );
        }
}


    @IsTest
    static void test_Delete_SoftCancel_ByExternalId() {
        System.runAs(IntegrationUserTestFactory.create()) {
        Account a = new Account(Name='LEGARANT FR'); insert a;
        // IMPORTANT: ne pas activer à la création (FAILED_ACTIVATION sinon)
        Contract ct = new Contract(AccountId=a.Id, StartDate=Date.newInstance(2025, 3, 1), Status='Draft', ContractTerm=12);
        insert ct;

        ct = [SELECT Id, AXG_Contract_Id__c, Status FROM Contract WHERE Id=:ct.Id];

        RestRequest del = new RestRequest();
        del.requestUri  = '/services/apexrest/v1/contracts/' + ct.AXG_Contract_Id__c;
        del.httpMethod  = 'DELETE';
        RestContext.request  = del;
        RestContext.response = new RestResponse();

        ContractApiV1.deleteOne();
        System.assertEquals(200, RestContext.response.statusCode);

        Contract after = [SELECT Id, Status FROM Contract WHERE Id=:ct.Id];
        System.assertEquals('Cancelled', after.Status, 'Soft delete = statut "Cancelled"');
        }
    }
}
