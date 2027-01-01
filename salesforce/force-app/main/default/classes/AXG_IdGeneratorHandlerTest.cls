@IsTest
private class AXG_IdGeneratorHandlerTest {

    @IsTest
    static void testGenerateExternalIds_AutoFill_And_NoOverwrite() {
        // 1) Auto-fill
        Account a = new Account(Name='Test A');
        insert a;
        Contact c = new Contact(LastName='Test C', Email='testc@example.com');
        insert c;
        Contract ct = new Contract(AccountId=a.Id, ContractTerm=12, StartDate=System.today(), Status='Draft');
        insert ct;

        a = [SELECT AXG_Account_Id__c FROM Account WHERE Id=:a.Id];
        c = [SELECT AXG_Contact_Id__c FROM Contact WHERE Id=:c.Id];
        ct = [SELECT AXG_Contract_Id__c FROM Contract WHERE Id=:ct.Id];

        System.assertEquals(true, !String.isBlank(a.AXG_Account_Id__c), 'Account ExternalId manquant');
        System.assertEquals(true, !String.isBlank(c.AXG_Contact_Id__c), 'Contact ExternalId manquant');
        System.assertEquals(true, !String.isBlank(ct.AXG_Contract_Id__c), 'Contract ExternalId manquant');

        // 2) Pas d’écrasement si fourni
        Account a2 = new Account(Name='WithExt', AXG_Account_Id__c='CUSTOM-123');
        insert a2;
        a2 = [SELECT AXG_Account_Id__c FROM Account WHERE Id=:a2.Id];
        System.assertEquals('CUSTOM-123', a2.AXG_Account_Id__c, 'Ne doit pas écraser l’existant');
    }

    @IsTest
    static void testBulkUniqueness() {
        List<Contact> contacts = new List<Contact>();
        for (Integer i=0; i<10; i++) contacts.add(new Contact(LastName='C'+i, Email='c'+i+'@ex.com'));
        insert contacts;
        Set<String> ids = new Set<String>();
        for (Contact c : [SELECT AXG_Contact_Id__c FROM Contact WHERE Id IN :contacts]) {
            System.assertEquals(true, !String.isBlank(c.AXG_Contact_Id__c));
            System.assertEquals(true, !ids.contains(c.AXG_Contact_Id__c), 'Duplicat ExternalId contact');
            ids.add(c.AXG_Contact_Id__c);
        }
    }
}