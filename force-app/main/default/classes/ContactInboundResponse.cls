public class ContactInboundResponse {
    public String requestId;
    public String status;
    public Summary summary = new Summary();
    public List<Outcome> results = new List<Outcome>();

    public class Summary {
        public Integer totalReceived = 0;
        public Integer successfullyInserted = 0;
        public Integer duplicatesRejected = 0;
        public Integer validationFailures = 0;
        public Integer insertionFailures = 0;
    }

    public class Outcome {
        public Integer recordNumber;
        public String externalId;
        public String status;
        public Id salesforceId;
        public String errorCode;
        public String message;

        public void reject(String code, String reason, Boolean duplicate) {
            status = duplicate ? 'DUPLICATE' : 'FAILED';
            errorCode = code;
            message = reason;
        }
    }

    public void summarize() {
        summary = new Summary();
        summary.totalReceived = results.size();
        for (Outcome item : results) {
            if (item.status == 'SUCCESS') {
                summary.successfullyInserted++;
            } else if (item.status == 'DUPLICATE') {
                summary.duplicatesRejected++;
            } else if (item.errorCode.startsWith('DML_')) {
                summary.insertionFailures++;
            } else {
                summary.validationFailures++;
            }
        }
        status = summary.successfullyInserted == 0 ? 'FAILED' :
            (summary.successfullyInserted == results.size() ? 'SUCCESS' : 'PARTIAL_SUCCESS');
    }
}
