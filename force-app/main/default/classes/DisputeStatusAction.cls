/**
 * Agentforce action: tells a customer where their dispute stands.
 *
 * Runs without sharing because the agent user does not own disputes opened by phone or branch staff.
 * It only returns a dispute when both the dispute number and the verified customer's account match,
 * so one customer can never look up another customer's dispute.
 */
public without sharing class DisputeStatusAction {
    public class Request {
        @InvocableVariable(label='Dispute Number' description='For example DD-000123.' required=true)
        public String disputeNumber;
        @InvocableVariable(label='Account ID' description='Verified customer account. The dispute must belong to it.' required=true)
        public Id accountId;
    }

    public class Response {
        @InvocableVariable(label='Found' description='False when no dispute with that number belongs to this customer.')
        public Boolean found;
        @InvocableVariable(label='Status' description='Current status of the dispute.')
        public String status;
        @InvocableVariable(label='Customer Message' description='Plain-language update to read to the customer.')
        public String customerMessage;
    }

    @InvocableMethod(
        label='Get Card Dispute Status'
        description='Looks up a dispute by number for the verified customer and returns its status and a plain-language update. Never returns another customer\'s dispute.'
        category='DisputeDesk AI'
    )
    public static List<Response> status(List<Request> requests) {
        Set<String> numbers = new Set<String>();
        for (Request r : requests) {
            if (r.disputeNumber != null) {
                numbers.add(r.disputeNumber.trim().toUpperCase());
            }
        }
        Map<String, Dispute__c> byNumber = new Map<String, Dispute__c>();
        for (Dispute__c d : [
            SELECT Name, Account__c, Status__c, Missing_Evidence__c, Resolve_By__c
            FROM Dispute__c
            WHERE Name IN :numbers
        ]) {
            byNumber.put(d.Name, d);
        }

        List<Response> responses = new List<Response>();
        for (Request r : requests) {
            Response res = new Response();
            Dispute__c d = r.disputeNumber == null ? null : byNumber.get(r.disputeNumber.trim().toUpperCase());
            if (d == null || d.Account__c != r.accountId) {
                res.found = false;
                res.customerMessage = 'I could not find a dispute with that number on your account. Please check the number.';
            } else {
                res.found = true;
                res.status = d.Status__c;
                res.customerMessage = message(d);
            }
            responses.add(res);
        }
        return responses;
    }

    private static String message(Dispute__c d) {
        String due = d.Resolve_By__c == null ? '' : ' We expect to finish by ' + d.Resolve_By__c.format() + '.';
        switch on d.Status__c {
            when 'Evidence Needed' {
                return 'Your dispute ' + d.Name + ' is waiting on information from you: ' +
                    (d.Missing_Evidence__c == null ? 'supporting documents' : d.Missing_Evidence__c.replace('\n', '; ')) + '.' + due;
            }
            when 'Provisional Credit Issued' {
                return 'We have provisionally credited your account for dispute ' + d.Name + ' while we finish investigating.' + due;
            }
            when 'Filed with Network' {
                return 'Dispute ' + d.Name + ' has been sent to the card network and we are waiting for the merchant\'s response.' + due;
            }
            when 'Resolved - Customer Favor' {
                return 'Dispute ' + d.Name + ' was resolved in your favor.';
            }
            when 'Resolved - Merchant Favor' {
                return 'Dispute ' + d.Name + ' has been resolved and the charge stands. You will receive a written explanation of the outcome, and you can ask for the documents we relied on.';
            }
            when 'Withdrawn' {
                return 'Dispute ' + d.Name + ' was withdrawn.';
            }
            when else {
                return 'We are investigating dispute ' + d.Name + '.' + due;
            }
        }
    }
}
