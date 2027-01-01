public class AXG_IdGeneratorHandler {

    // Générateur court pseudo-UUID (12 hex) + préfixes lisibles
    private static String rnd() {
        // Combine hasard + horodatage, SHA1, garde 12 hexdigits
        String seed = String.valueOf(Crypto.getRandomLong()) + String.valueOf(System.now().getTime());
        return EncodingUtil.convertToHex(Crypto.generateDigest('SHA1', Blob.valueOf(seed))).substring(0, 12);
    }

    public static void generateAccountExternalIds(List<Account> records) {
        for (Account a : records) {
            if (String.isBlank(a.AXG_Account_Id__c)) {
                a.AXG_Account_Id__c = 'AXG-ACC-' + rnd();
            }
        }
    }

    public static void generateContactExternalIds(List<Contact> records) {
        for (Contact c : records) {
            if (String.isBlank(c.AXG_Contact_Id__c)) {
                c.AXG_Contact_Id__c = 'AXG-C-' + rnd();
            }
        }
    }

    public static void generateContractExternalIds(List<Contract> records) {
        for (Contract ct : records) {
            if (String.isBlank(ct.AXG_Contract_Id__c)) {
                ct.AXG_Contract_Id__c = 'AXG-CTR-' + rnd();
            }
        }
    }
}