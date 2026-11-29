/**
 * Agentforce action: opens a card dispute from a customer conversation.
 */
public with sharing class DisputeOpenAction {
    public class Request {
        @InvocableVariable(label='Account ID' description='Verified customer account the card belongs to.' required=true)
        public Id accountId;
        @InvocableVariable(label='Contact ID' description='Customer reporting the dispute, if known.')
        public Id contactId;
        @InvocableVariable(label='Case ID' description='Service case to link, if any.')
        public Id caseId;
        @InvocableVariable(label='Customer Statement' description='What the customer said about the charge, in their own words.' required=true)
        public String statement;
        @InvocableVariable(label='Merchant' description='Merchant name as it appears on the statement.')
        public String merchant;
        @InvocableVariable(label='Amount' description='Disputed amount.')
        public Decimal amount;
        @InvocableVariable(label='Transaction Date' description='Date of the disputed transaction.')
        public Date transactionDate;
        @InvocableVariable(label='Statement Date' description='Date of the statement that first showed the charge.')
        public Date statementDate;
        @InvocableVariable(label='Card Type' description='Debit or Credit.')
        public String cardType;
        @InvocableVariable(label='Card Last 4' description='Last four digits of the card. Never pass the full card number.')
        public String cardLast4;
        @InvocableVariable(label='Card Present' description='True if the physical card was used (chip, tap or swipe).')
        public Boolean cardPresent;
        @InvocableVariable(label='ATM or Transfer' description='True when the debit transaction was an ATM withdrawal or a transfer rather than a card purchase.')
        public Boolean atmOrTransfer;
    }

    public class Response {
        @InvocableVariable(label='Dispute Number' description='Number to give the customer, for example DD-000123.')
        public String disputeNumber;
        @InvocableVariable(label='Dispute ID' description='Record ID of the new dispute.')
        public Id disputeId;
        @InvocableVariable(label='Reason' description='Dispute reason DisputeDesk AI identified.')
        public String reason;
        @InvocableVariable(label='Evidence Needed' description='What the customer should still provide.')
        public String evidenceNeeded;
        @InvocableVariable(label='Customer Message' description='Plain-language confirmation to read back to the customer.')
        public String customerMessage;
    }

    @InvocableMethod(
        label='Open Card Dispute'
        description='Opens a card dispute for the verified customer. Returns the dispute number, the reason, the evidence still needed and a message to read back to the customer.'
        category='DisputeDesk AI'
    )
    public static List<Response> open(List<Request> requests) {
        List<Dispute__c> disputes = new List<Dispute__c>();
        for (Request r : requests) {
            String last4 = r.cardLast4 == null ? null : r.cardLast4.replaceAll('[^0-9]', '').right(4);
            disputes.add(
                new Dispute__c(
                    Account__c = r.accountId,
                    Contact__c = r.contactId,
                    Case__c = r.caseId,
                    Customer_Statement__c = r.statement,
                    Merchant__c = r.merchant == null ? null : r.merchant.left(120),
                    Amount__c = r.amount,
                    Transaction_Date__c = r.transactionDate,
                    Statement_Date__c = r.statementDate,
                    Card_Type__c = r.cardType == 'Credit' ? 'Credit' : 'Debit',
                    Card_Last4__c = last4,
                    Card_Present__c = r.cardPresent == true,
                    Point_Of_Sale__c = r.atmOrTransfer != true,
                    Channel__c = 'Agentforce',
                    Received_Date__c = Date.today()
                )
            );
        }
        insert disputes;

        Map<Id, Dispute__c> saved = new Map<Id, Dispute__c>(
            [
                SELECT Id, Name, Reason_Label__c, Missing_Evidence__c, Card_Type__c, Provisional_Credit_By__c,
                    Acknowledge_By__c, Resolve_By__c
                FROM Dispute__c
                WHERE Id IN :disputes
            ]
        );
        List<Response> responses = new List<Response>();
        for (Dispute__c d : disputes) {
            Dispute__c s = saved.get(d.Id);
            Response res = new Response();
            res.disputeId = s.Id;
            res.disputeNumber = s.Name;
            res.reason = s.Reason_Label__c;
            res.evidenceNeeded = s.Missing_Evidence__c == null ? '' : s.Missing_Evidence__c.replace('\n', '; ');
            res.customerMessage = customerMessage(s);
            responses.add(res);
        }
        return responses;
    }

    public static String customerMessage(Dispute__c d) {
        String msg = 'Your dispute ' + d.Name + ' is open. ';
        if (d.Card_Type__c == 'Credit') {
            msg += 'We will confirm it in writing by ' + d.Acknowledge_By__c.format() + ' and resolve it by ' + d.Resolve_By__c.format() + '.';
        } else {
            msg += 'We will update you by ' + d.Provisional_Credit_By__c.format() + '. If we need more time to investigate, we will tell you then.';
        }
        if (String.isNotBlank(d.Missing_Evidence__c)) {
            msg += ' To help us investigate, please send: ' + d.Missing_Evidence__c.replace('\n', '; ') + '.';
        }
        return msg;
    }
}
