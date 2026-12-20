public class ContactInboundRequest {
    public String requestId;
    public String sourceSystem;
    public List<Customer> records;

    public class Customer {
        public String externalId;
        public String firstName;
        public String lastName;
        public String email;
    }
}
