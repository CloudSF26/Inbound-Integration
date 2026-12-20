@IsTest
private class ContactInboundServiceTest {
    @TestSetup
    static void grantInboundAccess() {
        PermissionSet accessSet = [
            SELECT Id FROM PermissionSet WHERE Name = 'Contact_Inbound' WITH SYSTEM_MODE
        ];
        Id userId = UserInfo.getUserId();
        if ([SELECT COUNT() FROM PermissionSetAssignment
             WHERE AssigneeId = :userId AND PermissionSetId = :accessSet.Id WITH SYSTEM_MODE] == 0) {
            insert as system new PermissionSetAssignment(AssigneeId = userId, PermissionSetId = accessSet.Id);
        }
    }

    private static ContactInboundRequest batch() {
        ContactInboundRequest payload = new ContactInboundRequest();
        payload.records = new List<ContactInboundRequest.Customer>();
        return payload;
    }

    private static ContactInboundRequest.Customer customer(String key, String surname) {
        ContactInboundRequest.Customer row = new ContactInboundRequest.Customer();
        row.externalId = key;
        row.lastName = surname;
        return row;
    }

    @IsTest
    static void invalidRowsDoNotReserveKeys() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            ContactInboundRequest payload = batch();
            payload.records.add(null);
            payload.records.add(customer(' ', 'Blank'));
            payload.records.add(customer('A', ' '));
            payload.records.add(customer('A', 'Valid'));
            payload.records.add(customer('B', 'x'.leftPad(81, 'x')));
            ContactInboundResponse report = ContactInboundService.ingest(payload);
            Assert.areEqual(4, report.summary.validationFailures);
            Assert.areEqual('SUCCESS', report.results[3].status);
            Assert.areEqual('FIELD_TOO_LONG', report.results[4].errorCode);
        }
    }

    @IsTest
    static void platformFailureDoesNotRollBackValidContact() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            ContactInboundRequest payload = batch();
            ContactInboundRequest.Customer invalid = customer('BAD', 'Invalid');
            invalid.email = 'invalid email';
            payload.records.add(invalid);
            payload.records.add(customer('GOOD', 'Accepted'));
            ContactInboundResponse report = ContactInboundService.ingest(payload);
            Assert.areEqual(1, report.summary.insertionFailures);
            Assert.areEqual('DML_INVALID_EMAIL_ADDRESS', report.results[0].errorCode);
            Assert.isNotNull(report.results[1].salesforceId);
            Assert.areEqual(1, [SELECT COUNT() FROM Contact]);
        }
    }

    @IsTest
    static void fullBatchAndAllDuplicateRetry() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            ContactInboundRequest payload = batch();
            for (Integer i = 0; i < 200; i++) {
                payload.records.add(customer('B-' + i, 'Customer' + i));
            }
            Test.startTest();
            ContactInboundResponse report = ContactInboundService.ingest(payload);
            ContactInboundResponse retryReport = ContactInboundService.ingest(payload);
            Test.stopTest();
            Assert.areEqual('SUCCESS', report.status);
            Assert.areEqual(200, report.summary.successfullyInserted);
            Assert.areEqual(200, retryReport.summary.duplicatesRejected);
            Assert.areEqual(0, retryReport.summary.successfullyInserted);
            Assert.areEqual(200, [SELECT COUNT() FROM Contact]);
        }
    }
}
