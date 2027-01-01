/**
 * Utilisateur d'intégration pour les tests : profil minimal + INTG_API_Policies_CRUD.
 * Les tests exécutés avec lui prouvent que le Permission Set suffit à l'API.
 */
@IsTest
public class IntegrationUserTestFactory {
    public static User create() {
        String unique = String.valueOf(Crypto.getRandomLong()).replace('-', '') + '@legarant.test';
        User u = new User(
            LastName = 'Integration', Alias = 'intaxg', Email = 'integration@example.com',
            Username = unique, TimeZoneSidKey = 'Europe/Paris', LocaleSidKey = 'fr_FR',
            EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Minimum Access - Salesforce' LIMIT 1].Id
        );
        insert u;
        insert new PermissionSetAssignment(
            AssigneeId = u.Id,
            PermissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'INTG_API_Policies_CRUD' LIMIT 1].Id
        );
        return u;
    }
}
