# Importing customer contacts into Salesforce

A company keeps customer details in its order system. Its sales team uses Salesforce. When the order system sends a list of customers, this service creates a Salesforce contact for each new customer and explains what happened to every entry. Existing contacts stay unchanged.

**In this example, five entries arrive.** Salesforce creates two contacts, skips two duplicates and flags one missing last name. The team can correct just that entry and send it again.

## How it works

1. The order system sends a list of customers. Each customer has a customer number, called `externalId` in the examples.
2. The service checks that each entry has a customer number and a last name. It looks for repeated customer numbers in the list and checks which ones Salesforce already has.
3. Salesforce saves the eligible contacts. The service returns a summary and one result per entry, in the same order as the original list.

## 1. Incoming customer list

JSON is a text format that systems use to exchange information. Here, `requestId` identifies the delivery, `sourceSystem` names the sender and `records` contains the five entries. For this example, David Brown (C003) is already in Salesforce.

```json
{
  "requestId": "REQ-10001",
  "sourceSystem": "ERP",
  "records": [
    {
      "externalId": "C001",
      "firstName": "Jo",
      "lastName": "Green",
      "email": "jo@example.com"
    },
    {
      "externalId": "C002",
      "firstName": "Priya",
      "lastName": "Shah",
      "email": "priya@example.com"
    },
    {
      "externalId": "C001",
      "firstName": "Jo",
      "lastName": "Green",
      "email": "jo@example.com"
    },
    {
      "externalId": "C003",
      "firstName": "David",
      "lastName": "Brown",
      "email": "david@example.com"
    },
    {
      "externalId": "C004",
      "firstName": "Sam",
      "email": "sam@example.com"
    }
  ]
}
```

## 2. Which entries are duplicates?

The JSON below shows only the two entries skipped as duplicates. It is an excerpt from the incoming list for illustration. The sender makes just one request.

- **Entry 3 — Jo Green (C001)** repeats entry 1. The service accepts the first entry and skips the second copy.
- **Entry 4 — David Brown (C003)** appears only once in the list, but his customer number already exists in Salesforce. His existing contact stays unchanged.

```json
[
  {
    "externalId": "C001",
    "firstName": "Jo",
    "lastName": "Green",
    "email": "jo@example.com"
  },
  {
    "externalId": "C003",
    "firstName": "David",
    "lastName": "Brown",
    "email": "david@example.com"
  }
]
```

## 3. Response from Salesforce

`PARTIAL_SUCCESS` means Salesforce saved some of the entries. Each `recordNumber` points back to the original list, starting at 1. A successful entry includes its new Salesforce ID. The IDs shown here are examples.

```json
{
  "requestId": "REQ-10001",
  "status": "PARTIAL_SUCCESS",
  "summary": {
    "totalReceived": 5,
    "successfullyInserted": 2,
    "duplicatesRejected": 2,
    "validationFailures": 1,
    "insertionFailures": 0
  },
  "results": [
    {
      "recordNumber": 1,
      "externalId": "C001",
      "status": "SUCCESS",
      "salesforceId": "003000000000001AAA",
      "message": "Contact created successfully."
    },
    {
      "recordNumber": 2,
      "externalId": "C002",
      "status": "SUCCESS",
      "salesforceId": "003000000000002AAA",
      "message": "Contact created successfully."
    },
    {
      "recordNumber": 3,
      "externalId": "C001",
      "status": "DUPLICATE",
      "errorCode": "DUPLICATE_IN_REQUEST",
      "message": "Duplicate of record number 1."
    },
    {
      "recordNumber": 4,
      "externalId": "C003",
      "status": "DUPLICATE",
      "errorCode": "DUPLICATE_IN_SALESFORCE",
      "message": "Contact already exists in Salesforce."
    },
    {
      "recordNumber": 5,
      "externalId": "C004",
      "status": "FAILED",
      "errorCode": "MISSING_REQUIRED_FIELD",
      "message": "Last name is required."
    }
  ]
}
```

## Processing summary

| Outcome | Count | Entries |
| --- | ---: | --- |
| **Total received** | **5** | **1–5** |
| New contacts created | 2 | 1 and 2 — Jo Green and Priya Shah |
| Repeated in the list | 1 | 3 — Jo Green |
| Already in Salesforce | 1 | 4 — David Brown |
| Missing required information | 1 | 5 — Sam needs a last name |
| Other errors while saving | 0 | None |

## What the sales team gains

The team can use Jo’s and Priya’s new contacts immediately. Nobody needs to compare the two lists by hand or remove a second copy of David’s contact. To finish the import, the team only needs to supply Sam’s last name and resend entry 5 with customer number C004.

## Technical implementation

`POST /services/apexrest/v1/contacts` accepts 1–200 records per request. The Apex REST endpoint uses strict JSON deserialization. The service validates individual rows, checks for duplicates and calls `Database.insert` with `allOrNone` set to `false` so a failed save can leave other successful saves intact.

### Processing rules

- The optional requestId is echoed for correlation. The optional sourceSystem is informational. External IDs must be unique across sources.
- Each row requires externalId (100 characters after trimming) and lastName (80). Optional firstName and email allow 40 and 80 characters respectively. These are maximum lengths.
- The first row passing required-field and length checks reserves its trimmed, case-insensitive ID. Later matches are rejected even if Salesforce subsequently rejects that first row. Email format and org-specific rules are checked during insertion.
- A single user-mode query checks visible Contacts. A unique external ID field also guards against concurrent inserts and records hidden by sharing. Salesforce duplicate rules may reject additional matches.
- One user-mode bulk insert allows partial success. Each failed save reports its first Salesforce error code without exposing raw platform messages. Retrying the example after a successful commit gives four duplicates and one validation failure.

### Security and permission set

Salesforce checks what the user running the import is allowed to do. For example, if that user cannot read the customer number, the service cannot check for duplicates. If the user cannot create contacts, Salesforce cannot save new customers.

The [Contact Inbound permission set](../../force-app/main/default/permissionsets/Contact_Inbound.permissionset-meta.xml) (`Contact_Inbound`) groups these permissions so an administrator can assign them to the integration user. A user who already has equivalent access can run the service without this specific assignment.

| Access granted | Why the service needs it |
| --- | --- |
| Run the `ContactInboundRest` Apex class | Submit a customer list to the REST endpoint. |
| Read and create Contacts | Check for existing customers the user can see and save new contacts. |
| Read and write `Contact.External_Customer_ID__c` | Compare customer numbers and store the number on each new contact. |
| Read and write `Contact.Email` | Save the email address when the sender provides one. |

The import leaves existing contacts unchanged, so the permission set grants neither **Edit** nor **Delete** on Contacts. It also omits **View All** and **Modify All** to respect record visibility. The unique customer number field still blocks duplicates when an existing contact is hidden from the user. Permissions granted elsewhere remain in effect.

The duplicate query uses `WITH USER_MODE` and the insert uses `AccessLevel.USER_MODE` to enforce the user's access. Both Apex test classes assign the permission set to the test user if needed and use `System.runAs` to exercise those checks. Test assignments are temporary. Deploying the permission set alone does not assign it to a live user.

### HTTP responses

| HTTP | Meaning |
| --- | --- |
| 200 | Processed batch. SUCCESS means all inserted, PARTIAL_SUCCESS means some inserted, FAILED means none inserted. |
| 400 | INVALID_JSON for deserialization errors including unknown fields, or INVALID_BATCH for missing, empty or oversized batches. |
| 500 | PROCESSING_ERROR for a caught unexpected processing exception. The service rolls back the batch. |

Request-level failures return status, errorCode and message. Schema errors reject the whole request before processing. For processed batches, the four outcome counts sum to totalReceived.

## Test scenarios

| Scenario | Expected outcome |
| --- | --- |
| Send the five entries above | Two contacts are created. Each skipped entry has a reason. |
| Resend the same list after the first import | Four duplicates and one missing last name. No new contacts. |
| Send an invalid entry followed by a complete entry with the same ID | If the first entry lacks a last name, the complete entry can still be saved. |
| Send a bad email address alongside a valid contact | Salesforce can reject the bad address and save the valid contact. |
| Send 200 valid new customers | All 200 contacts are created. |
| Send an empty list, 201 entries or malformed JSON | The service rejects the entire request before saving contacts. |

`ContactInboundRestTest` simulates requests using `RestContext`. `ContactInboundServiceTest` checks individual outcomes, bulk processing and retries. Both use isolated test data. Salesforce validation rules and automation can affect results.
