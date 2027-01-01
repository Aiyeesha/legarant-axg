@IsTest
private class AccountApiV1Test {

    @IsTest
    static void testGetAndPatch_ByExternalId_And_ById() {
        System.runAs(IntegrationUserTestFactory.create()) {
        // Création d’un Account (ne pas toucher Active__c car c’est un Picklist dans cet org)
        Account a = new Account(Name='AXG GmbH', Phone='12345', Website='https://axg.example');
        insert a;
        a = [SELECT Id, AXG_Account_Id__c FROM Account WHERE Id=:a.Id];

        // GET par ExternalId
        RestRequest g1 = new RestRequest();
        g1.requestUri  = '/services/apexrest/v1/accounts/' + a.AXG_Account_Id__c;
        g1.httpMethod  = 'GET';
        RestContext.request  = g1;
        RestContext.response = new RestResponse();
        AccountApiV1.getOne();
        System.assertEquals(200, RestContext.response.statusCode, 'GET by externalId doit répondre 200');

        // PATCH par ExternalId (modifie Phone + BillingCity)
        RestRequest p1 = new RestRequest();
        p1.requestUri  = '/services/apexrest/v1/accounts/' + a.AXG_Account_Id__c;
        p1.httpMethod  = 'PATCH';
        p1.requestBody = Blob.valueOf('{"Phone":"99999","BillingCity":"Berlin","Website":"https://maj.example"}');
        RestContext.request  = p1;
        RestContext.response = new RestResponse();
        AccountApiV1.patchOne();
        System.assertEquals(200, RestContext.response.statusCode, 'PATCH by externalId doit répondre 200');
        Account after1 = [SELECT Phone, BillingCity, Website FROM Account WHERE Id=:a.Id];
        System.assertEquals('99999', after1.Phone);
        System.assertEquals('Berlin',  after1.BillingCity);
        System.assertEquals('https://maj.example', after1.Website);

        // GET par Id
        RestRequest g2 = new RestRequest();
        g2.requestUri  = '/services/apexrest/v1/accounts/' + a.Id;
        g2.httpMethod  = 'GET';
        RestContext.request  = g2;
        RestContext.response = new RestResponse();
        AccountApiV1.getOne();
        System.assertEquals(200, RestContext.response.statusCode, 'GET by Id doit répondre 200');

        // PATCH par Id (modifie ShippingCity + Industry + NumberOfEmployees)
        RestRequest p2 = new RestRequest();
        p2.requestUri  = '/services/apexrest/v1/accounts/' + a.Id;
        p2.httpMethod  = 'PATCH';
        p2.requestBody = Blob.valueOf('{"ShippingCity":"Hamburg","Industry":"Insurance","NumberOfEmployees":123}');
        RestContext.request  = p2;
        RestContext.response = new RestResponse();
        AccountApiV1.patchOne();
        System.assertEquals(200, RestContext.response.statusCode, 'PATCH by Id doit répondre 200');
        Account after2 = [SELECT ShippingCity, Industry, NumberOfEmployees FROM Account WHERE Id=:a.Id];
        System.assertEquals('Hamburg',   after2.ShippingCity);
        System.assertEquals('Insurance', after2.Industry);
        System.assertEquals(123,         after2.NumberOfEmployees);
        }
    }

    @IsTest
    static void test_full() {
        System.runAs(IntegrationUserTestFactory.create()) {
        // POST
        RestRequest r = new RestRequest(); r.httpMethod='POST'; r.requestUri='/services/apexrest/v1/accounts';
        r.requestBody = Blob.valueOf('{"Name":"AXG GmbH","Phone":"12345"}');
        RestContext.request=r; RestContext.response=new RestResponse();
        AccountApiV1.createOne(); System.assertEquals(201, RestContext.response.statusCode);

        Account a = [SELECT Id, AXG_Account_Id__c FROM Account WHERE Name='AXG GmbH' LIMIT 1];
        System.assert(RestContext.response.responseBody.toString().contains(a.Id), 'POST doit renvoyer l\'Id créé');

        // GET by ext id
        RestRequest g = new RestRequest(); g.httpMethod='GET'; g.requestUri='/services/apexrest/v1/accounts/'+a.AXG_Account_Id__c;
        RestContext.request=g; RestContext.response=new RestResponse();
        AccountApiV1.getOne(); System.assertEquals(200, RestContext.response.statusCode);

        // PATCH by id
        RestRequest p = new RestRequest(); p.httpMethod='PATCH'; p.requestUri='/services/apexrest/v1/accounts/'+a.Id;
        p.requestBody = Blob.valueOf('{"BillingCity":"Berlin","Website":"https://axg.de"}');
        RestContext.request=p; RestContext.response=new RestResponse();
        AccountApiV1.patchOne(); System.assertEquals(200, RestContext.response.statusCode);

        // DELETE by id
        RestRequest d = new RestRequest(); d.httpMethod='DELETE'; d.requestUri='/services/apexrest/v1/accounts/'+a.Id;
        RestContext.request=d; RestContext.response=new RestResponse();
        AccountApiV1.deleteOne(); System.assertEquals(403, RestContext.response.statusCode, 'L\'utilisateur d\'intégration ne peut pas supprimer un compte');
        System.assertEquals(1, [SELECT COUNT() FROM Account WHERE Id=:a.Id]);
        }
    }


    @IsTest
    static void testGetPatch_BadCases() {
        System.runAs(IntegrationUserTestFactory.create()) {
        // GET sans identifiant
        RestRequest gBad = new RestRequest();
        gBad.requestUri  = '/services/apexrest/v1/accounts/';
        gBad.httpMethod  = 'GET';
        RestContext.request  = gBad;
        RestContext.response = new RestResponse();
        AccountApiV1.getOne();
        System.assertEquals(400, RestContext.response.statusCode, 'GET sans id doit répondre 400');

        // PATCH sur un externalId inexistant
        RestRequest pBad = new RestRequest();
        pBad.requestUri  = '/services/apexrest/v1/accounts/AXG-ACCT-DOESNOTEXIST';
        pBad.httpMethod  = 'PATCH';
        pBad.requestBody = Blob.valueOf('{"Name":"X"}');
        RestContext.request  = pBad;
        RestContext.response = new RestResponse();
        AccountApiV1.patchOne();
        System.assertEquals(404, RestContext.response.statusCode, 'PATCH not found doit répondre 404');
        }
    }

    @IsTest
    static void testDelete_AvecDroitDeSuppression() {
        // Un administrateur, lui, garde la suppression standard
        Account a = new Account(Name='A supprimer'); insert a;
        RestRequest d = new RestRequest(); d.httpMethod='DELETE'; d.requestUri='/services/apexrest/v1/accounts/'+a.Id;
        RestContext.request=d; RestContext.response=new RestResponse();
        AccountApiV1.deleteOne();
        System.assertEquals(200, RestContext.response.statusCode);
        System.assertEquals(0, [SELECT COUNT() FROM Account WHERE Id=:a.Id]);
    }
}
