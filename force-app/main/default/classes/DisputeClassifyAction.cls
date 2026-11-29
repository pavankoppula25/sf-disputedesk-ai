/**
 * Agentforce action: classifies a dispute without creating a record.
 * Use it to ask the right follow-up questions before opening the dispute.
 */
public with sharing class DisputeClassifyAction {
    public class Request {
        @InvocableVariable(label='Customer Statement' description='What the customer said about the charge.' required=true)
        public String statement;
        @InvocableVariable(label='Card Type' description='Debit or Credit.')
        public String cardType;
    }

    public class Response {
        @InvocableVariable(label='Reason Code' description='For example FRAUD, DUPLICATE or NOT_RECEIVED. OTHER when unclear.')
        public String reasonCode;
        @InvocableVariable(label='Reason' description='Readable dispute reason.')
        public String reason;
        @InvocableVariable(label='Confidence' description='0-100. Below 60, ask the customer to describe the problem in more detail.')
        public Integer confidence;
        @InvocableVariable(label='Evidence Needed' description='Evidence to ask the customer for, separated by semicolons.')
        public String evidenceNeeded;
    }

    @InvocableMethod(
        label='Classify Card Dispute'
        description='Works out why the customer is disputing a charge (fraud, not received, duplicate and so on) and what evidence is needed. Does not create a record.'
        category='DisputeDesk AI'
    )
    public static List<Response> classify(List<Request> requests) {
        List<Response> responses = new List<Response>();
        for (Request r : requests) {
            DisputeClassifier.Result c = DisputeClassifier.classify(DisputeTextGuard.mask(r.statement), r.cardType);
            Response res = new Response();
            res.reasonCode = c.code;
            res.reason = c.label;
            res.confidence = c.confidence;
            res.evidenceNeeded = String.join(c.requiredEvidence, '; ');
            responses.add(res);
        }
        return responses;
    }
}
