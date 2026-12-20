@IsTest
private class ContactInboundRestTest {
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

    private static String post(String body, Integer expectedStatus) {
        RestContext.request = new RestRequest();
        RestContext.request.httpMethod = 'POST';
        RestContext.request.requestURI = '/services/apexrest/v1/contacts';
        if (body != null) {
            RestContext.request.requestBody = Blob.valueOf(body);
        }
        RestContext.response = new RestResponse();
        ContactInboundRest.createContacts();
        Assert.areEqual(expectedStatus, RestContext.response.statusCode);
        return RestContext.response.responseBody.toString();
    }

    @IsTest
    static void mixedBatchPreservesOrderAndRejectsReplay() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert new Contact(LastName = 'Original', External_Customer_ID__c = 'C003');
            String body = '{"requestId":"REQ-1","sourceSystem":"ERP","records":[' +
                '{"externalId":"C001","firstName":"Jo","lastName":"Green","email":"jo@example.com"},' +
                '{"externalId":" c001 ","lastName":"Copy"},' +
                '{"externalId":"C003","lastName":"Changed"},' +
                '{"externalId":"C004"},' +
                '{"externalId":"C005","lastName":"Blue"}]}';
            Test.startTest();
            ContactInboundResponse report = (ContactInboundResponse) JSON.deserialize(post(body, 200), ContactInboundResponse.class);
            ContactInboundResponse replay = (ContactInboundResponse) JSON.deserialize(post(body, 200), ContactInboundResponse.class);
            Test.stopTest();
            Assert.areEqual('REQ-1', report.requestId);
            Assert.areEqual('PARTIAL_SUCCESS', report.status);
            Assert.areEqual(5, report.summary.totalReceived);
            Assert.areEqual(2, report.summary.successfullyInserted);
            Assert.areEqual(2, report.summary.duplicatesRejected);
            Assert.areEqual(1, report.summary.validationFailures);
            Assert.areEqual(0, report.summary.insertionFailures);
            Assert.areEqual('DUPLICATE_IN_REQUEST', report.results[1].errorCode);
            Assert.areEqual('DUPLICATE_IN_SALESFORCE', report.results[2].errorCode);
            Assert.areEqual('MISSING_REQUIRED_FIELD', report.results[3].errorCode);
            Assert.areEqual(5, report.results[4].recordNumber);
            Id lastId = report.results[4].salesforceId;
            Assert.areEqual('Blue', [SELECT LastName FROM Contact WHERE Id = :lastId].LastName);
            Assert.areEqual('Original', [SELECT LastName FROM Contact WHERE External_Customer_ID__c = 'C003'].LastName);
            Assert.areEqual('FAILED', replay.status);
            Assert.areEqual(4, replay.summary.duplicatesRejected);
            Assert.areEqual(3, [SELECT COUNT() FROM Contact]);
        }
    }

    @IsTest
    static void rejectsInvalidBodiesBeforeDml() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Integer beforeRequests = Limits.getDmlStatements();
            for (String body : new List<String>{null, '{', '{}', 'null', '{"records":[]}', '{"records":{}}',
                    '{"records":[{"unknown":true}]}'} ) {
                Assert.isTrue(post(body, 400).contains('errorCode'));
            }
            List<String> rows = new List<String>();
            for (Integer i = 0; i < 201; i++) {
                rows.add('{}');
            }
            Assert.isTrue(post('{"records":[' + String.join(rows, ',') + ']}', 400).contains('INVALID_BATCH'));
            Assert.areEqual(beforeRequests, Limits.getDmlStatements());
        }
    }
}
