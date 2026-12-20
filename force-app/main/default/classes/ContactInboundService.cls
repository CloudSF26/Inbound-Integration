public with sharing class ContactInboundService {
    public static ContactInboundResponse ingest(ContactInboundRequest payload) {
        ContactInboundResponse report = new ContactInboundResponse();
        report.requestId = payload.requestId;
        ContactDuplicateHandler duplicates = new ContactDuplicateHandler();
        List<ContactInboundResponse.Outcome> candidates = new List<ContactInboundResponse.Outcome>();
        for (ContactInboundRequest.Customer row : payload.records) {
            ContactInboundResponse.Outcome item = new ContactInboundResponse.Outcome();
            item.recordNumber = report.results.size() + 1;
            item.externalId = row?.externalId?.trim();
            report.results.add(item);
            if (ContactInboundValidator.validate(row, item) && duplicates.reserve(item)) {
                candidates.add(item);
            }
        }

        Set<String> existing = duplicates.existingKeys();
        List<Contact> pending = new List<Contact>();
        // Keep the original outcome references in the same order as the DML list.
        List<ContactInboundResponse.Outcome> submitted = new List<ContactInboundResponse.Outcome>();
        for (ContactInboundResponse.Outcome item : candidates) {
            if (existing.contains(item.externalId.toLowerCase())) {
                item.reject('DUPLICATE_IN_SALESFORCE', 'Contact already exists in Salesforce.', true);
                continue;
            }
            ContactInboundRequest.Customer row = payload.records[item.recordNumber - 1];
            pending.add(new Contact(
                External_Customer_ID__c = item.externalId, FirstName = row.firstName,
                LastName = row.lastName, Email = row.email
            ));
            submitted.add(item);
        }
        if (!pending.isEmpty()) {
            List<Database.SaveResult> saves = Database.insert(pending, false, AccessLevel.USER_MODE);
            for (Integer i = 0; i < saves.size(); i++) {
                ContactInboundResponse.Outcome item = submitted[i];
                if (saves[i].isSuccess()) {
                    item.status = 'SUCCESS';
                    item.salesforceId = saves[i].getId();
                    item.message = 'Contact created successfully.';
                } else {
                    StatusCode code = saves[i].getErrors()[0].getStatusCode();
                    if (code == StatusCode.DUPLICATE_VALUE || code == StatusCode.DUPLICATES_DETECTED) {
                        item.reject('DUPLICATE_IN_SALESFORCE', 'Salesforce rejected a duplicate.', true);
                    } else {
                        item.reject('DML_' + String.valueOf(code), 'Salesforce rejected this contact.', false);
                    }
                }
            }
        }
        report.summarize();
        return report;
    }
}
