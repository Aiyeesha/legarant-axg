@IsTest
private class ContactApiV1Test {

    @IsTest
    static void testPost_Create_Then_Existing() {
        System.runAs(IntegrationUserTestFactory.create()) {
        // Prépare un Account pour éventuel rattachement
        Account a = new Account(Name='LEGARANT DE');
        insert a;

        // POST create
        Map<String,Object> m1 = new Map<String,Object>{
            'FirstName' => 'Erika',
            'LastName'  => 'Mustermann',
            'Email'     => 'erika.mustermann@example.de',
            'AccountId' => a.Id
        };
        RestRequest req1 = new RestRequest();
        req1.requestUri  = '/services/apexrest/v1/contacts';
        req1.httpMethod  = 'POST';
        req1.requestBody = Blob.valueOf(JSON.serialize(m1));
        RestContext.request  = req1;
        RestContext.response = new RestResponse();

        ContactApiV1.createOrReturnByEmail();
        System.assertEquals(201, RestContext.response.statusCode);
        Map<String,Object> r1 = (Map<String,Object>) JSON.deserializeUntyped(RestContext.response.responseBody.toString());
        Id id1 = (Id) r1.get('contactId');
        System.assertNotEquals(null, id1);

        // POST même email → existing
        Map<String,Object> m2 = new Map<String,Object>{
            'LastName'  => 'X',
            'Email'     => 'erika.mustermann@example.de'
        };
        RestRequest req2 = new RestRequest();
        req2.requestUri  = '/services/apexrest/v1/contacts';
        req2.httpMethod  = 'POST';
        req2.requestBody = Blob.valueOf(JSON.serialize(m2));
        RestContext.request  = req2;
        RestContext.response = new RestResponse();

        ContactApiV1.createOrReturnByEmail();
        System.assertEquals(200, RestContext.response.statusCode);
        Map<String,Object> r2 = (Map<String,Object>) JSON.deserializeUntyped(RestContext.response.responseBody.toString());
        System.assertEquals(true, r2.get('existing'));
        System.assertEquals(id1, (Id) r2.get('contactId'));
        }
    }

    @IsTest
    static void testPost_KeepsReceivedExternalId() {
        System.runAs(IntegrationUserTestFactory.create()) {
        Map<String,Object> m = new Map<String,Object>{
            'LastName' => 'Keller', 'Email' => 'keller@example.de', 'AXG_Contact_Id__c' => 'AXG-C-TEST-001'
        };
        RestRequest req = new RestRequest();
        req.requestUri  = '/services/apexrest/v1/contacts';
        req.httpMethod  = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(m));
        RestContext.request  = req;
        RestContext.response = new RestResponse();
        ContactApiV1.createOrReturnByEmail();
        System.assertEquals(201, RestContext.response.statusCode);
        Contact c = [SELECT Id, AXG_Contact_Id__c FROM Contact WHERE Email='keller@example.de'];
        System.assertEquals('AXG-C-TEST-001', c.AXG_Contact_Id__c, 'L\'identifiant reçu doit être conservé');

        // Même ExternalId, autre e-mail : le contact existant est renvoyé
        m.put('Email', 'keller.neu@example.de');
        req.requestBody = Blob.valueOf(JSON.serialize(m));
        RestContext.response = new RestResponse();
        ContactApiV1.createOrReturnByEmail();
        System.assertEquals(200, RestContext.response.statusCode);
        Map<String,Object> r = (Map<String,Object>) JSON.deserializeUntyped(RestContext.response.responseBody.toString());
        System.assertEquals(c.Id, (Id) r.get('contactId'));
        System.assertEquals(1, [SELECT COUNT() FROM Contact WHERE AXG_Contact_Id__c='AXG-C-TEST-001']);
        }
    }

    @IsTest
    static void testPost_InvalidOrMissingFields() {
        System.runAs(IntegrationUserTestFactory.create()) {
        // Email manquant
        Map<String,Object> m = new Map<String,Object>{ 'FirstName'=>'A', 'LastName'=>'B' };
        RestRequest req = new RestRequest();
        req.requestUri  = '/services/apexrest/v1/contacts';
        req.httpMethod  = 'POST';
        req.requestBody = Blob.valueOf(JSON.serialize(m));
        RestContext.request  = req;
        RestContext.response = new RestResponse();

        ContactApiV1.createOrReturnByEmail();
        System.assertEquals(400, RestContext.response.statusCode);

        // Email invalide
        m.put('Email','not-an-email');
        RestContext.request  = req;
        RestContext.response = new RestResponse();
        req.requestBody = Blob.valueOf(JSON.serialize(m));
        ContactApiV1.createOrReturnByEmail();
        System.assertEquals(400, RestContext.response.statusCode);
        }
    }

    @IsTest
    static void testDelete_BySalesforceId_Then_ByExternalId() {
        System.runAs(IntegrationUserTestFactory.create()) {
        Account a = new Account(Name='A'); insert a;
        Contact c = new Contact(LastName='L', Email='del@example.com', AccountId=a.Id, Active__c=true);
        insert c;

        // Récup ExternalId (généré par trigger)
        c = [SELECT Id, AXG_Contact_Id__c, Active__c FROM Contact WHERE Id=:c.Id];

        // DELETE par Id SF
        RestRequest d1 = new RestRequest();
        d1.requestUri  = '/services/apexrest/v1/contacts/' + c.Id;
        d1.httpMethod  = 'DELETE';
        RestContext.request  = d1;
        RestContext.response = new RestResponse();

        ContactApiV1.deactivate();
        System.assertEquals(200, RestContext.response.statusCode);
        System.assertEquals(false, [SELECT Active__c FROM Contact WHERE Id=:c.Id].Active__c);

        // Réactive, puis DELETE par ExternalId
        c.Active__c = true; update c;
        c = [SELECT Id, AXG_Contact_Id__c, Active__c FROM Contact WHERE Id=:c.Id];

        RestRequest d2 = new RestRequest();
        d2.requestUri  = '/services/apexrest/v1/contacts/' + c.AXG_Contact_Id__c;
        d2.httpMethod  = 'DELETE';
        RestContext.request  = d2;
        RestContext.response = new RestResponse();

        ContactApiV1.deactivate();
        System.assertEquals(200, RestContext.response.statusCode);
        System.assertEquals(false, [SELECT Active__c FROM Contact WHERE Id=:c.Id].Active__c);
        }
    }

     @IsTest
    static void test_post_get_patch_delete_flow() {
        System.runAs(IntegrationUserTestFactory.create()) {
        // Account parent
        Account a = new Account(Name='LEGARANT DE'); insert a;

        // POST (create)
        Map<String,Object> m = new Map<String,Object>{
            'FirstName'=>'Anna','LastName'=>'Schmidt','Email'=>'anna.schmidt@example.de','AccountId'=>a.Id
        };
        RestRequest r1 = new RestRequest(); r1.httpMethod='POST'; r1.requestUri='/services/apexrest/v1/contacts';
        r1.requestBody = Blob.valueOf(JSON.serialize(m));
        RestContext.request=r1; RestContext.response=new RestResponse();
        ContactApiV1.createOrReturnByEmail();
        System.assertEquals(201, RestContext.response.statusCode);

        // POST même email → existing
        RestContext.request=r1; RestContext.response=new RestResponse();
        ContactApiV1.createOrReturnByEmail();
        System.assertEquals(200, RestContext.response.statusCode);

        // Récup id
        Contact c = [SELECT Id, AXG_Contact_Id__c, Active__c FROM Contact WHERE Email='anna.schmidt@example.de' LIMIT 1];

        // GET by ext id
        RestRequest g = new RestRequest(); g.httpMethod='GET'; g.requestUri='/services/apexrest/v1/contacts/'+c.AXG_Contact_Id__c;
        RestContext.request=g; RestContext.response=new RestResponse();
        ContactApiV1.getOne(); System.assertEquals(200, RestContext.response.statusCode);

        // PATCH
        RestRequest p = new RestRequest(); p.httpMethod='PATCH'; p.requestUri='/services/apexrest/v1/contacts/'+c.Id;
        p.requestBody = Blob.valueOf('{"MobilePhone":"+491111"}');
        RestContext.request=p; RestContext.response=new RestResponse();
        ContactApiV1.patchOne(); System.assertEquals(200, RestContext.response.statusCode);

        // DELETE (désactivation)
        RestRequest d = new RestRequest(); d.httpMethod='DELETE'; d.requestUri='/services/apexrest/v1/contacts/'+c.AXG_Contact_Id__c;
        RestContext.request=d; RestContext.response=new RestResponse();
        ContactApiV1.deactivate(); System.assertEquals(200, RestContext.response.statusCode);
        System.assertEquals(false, [SELECT Active__c FROM Contact WHERE Id=:c.Id].Active__c);
        }
    }


    @IsTest
    static void testDelete_BadCases() {
        System.runAs(IntegrationUserTestFactory.create()) {
        // Id manquant
        RestRequest r1 = new RestRequest();
        r1.requestUri  = '/services/apexrest/v1/contacts/';
        r1.httpMethod  = 'DELETE';
        RestContext.request  = r1;
        RestContext.response = new RestResponse();
        ContactApiV1.deactivate();
        System.assertEquals(400, RestContext.response.statusCode);

        // Inexistant (Id SF formel valide)
        RestRequest r2 = new RestRequest();
        r2.requestUri  = '/services/apexrest/v1/contacts/003000000000000AAA';
        r2.httpMethod  = 'DELETE';
        RestContext.request  = r2;
        RestContext.response = new RestResponse();
        ContactApiV1.deactivate();
        System.assertEquals(404, RestContext.response.statusCode);
        }
    }
}
