public class ContactInboundValidator {
    public static Boolean validate(ContactInboundRequest.Customer row, ContactInboundResponse.Outcome item) {
        if (row == null || String.isBlank(row.externalId)) {
            item.reject('MISSING_REQUIRED_FIELD', 'External ID is required.', false);
        } else if (String.isBlank(row.lastName)) {
            item.reject('MISSING_REQUIRED_FIELD', 'Last name is required.', false);
        } else if (row.externalId.trim().length() > 100 || row.lastName.length() > 80 ||
                   (row.firstName != null && row.firstName.length() > 40) ||
                   (row.email != null && row.email.length() > 80)) {
            item.reject('FIELD_TOO_LONG', 'A field exceeds its maximum length.', false);
        } else {
            return true;
        }
        return false;
    }
}
