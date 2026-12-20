@RestResource(urlMapping='/v1/contacts')
global with sharing class ContactInboundRest {
    @HttpPost
    global static void createContacts() {
        RestContext.response.addHeader('Content-Type', 'application/json');
        Blob body = RestContext.request.requestBody;
        ContactInboundRequest payload;
        try {
            if (body != null) {
                payload = (ContactInboundRequest) JSON.deserializeStrict(body.toString(), ContactInboundRequest.class);
            }
        } catch (Exception invalidBody) {
            fail(400, 'INVALID_JSON', 'Expected UTF-8 JSON matching the contact request schema.');
            return;
        }
        if (payload == null || payload.records == null || payload.records.isEmpty() || payload.records.size() > 200) {
            fail(400, 'INVALID_BATCH', 'Provide between 1 and 200 records.');
            return;
        }

        Savepoint beforeInsert = Database.setSavepoint();
        try {
            ContactInboundResponse report = ContactInboundService.ingest(payload);
            RestContext.response.statusCode = 200;
            RestContext.response.responseBody = Blob.valueOf(JSON.serialize(report, true));
        } catch (Exception unexpected) {
            Database.rollback(beforeInsert);
            fail(500, 'PROCESSING_ERROR', 'The batch could not be processed. No contacts were inserted.');
        }
    }

    private static void fail(Integer httpCode, String code, String reason) {
        RestContext.response.statusCode = httpCode;
        RestContext.response.responseBody = Blob.valueOf(JSON.serialize(new Map<String, String>{
            'status' => 'FAILED', 'errorCode' => code, 'message' => reason
        }));
    }
}
