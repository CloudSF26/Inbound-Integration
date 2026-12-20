public with sharing class ContactDuplicateHandler {
    private Map<String, Integer> firstRows = new Map<String, Integer>();

    public Boolean reserve(ContactInboundResponse.Outcome item) {
        String key = item.externalId.toLowerCase();
        if (firstRows.containsKey(key)) {
            item.reject('DUPLICATE_IN_REQUEST', 'Duplicate of record number ' + firstRows.get(key) + '.', true);
            return false;
        }
        firstRows.put(key, item.recordNumber);
        return true;
    }

    public Set<String> existingKeys() {
        Set<String> keys = firstRows.keySet();
        Set<String> found = new Set<String>();
        if (!keys.isEmpty()) {
            List<Contact> matches = [
                SELECT External_Customer_ID__c FROM Contact
                WHERE External_Customer_ID__c IN :keys WITH USER_MODE
            ];
            for (Contact stored : matches) {
                found.add(stored.External_Customer_ID__c.toLowerCase());
            }
        }
        return found;
    }
}
