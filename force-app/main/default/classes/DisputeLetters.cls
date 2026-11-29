/**
 * Drafts customer letters for a dispute and keeps the dispute's notice flags in step with them.
 *
 * Letters are drafts: lines starting with "[Investigator:" must be completed and removed before
 * a letter can be marked Sent. Have compliance approve the wording before you use it with customers.
 */
public with sharing class DisputeLetters {
    public static final String ACKNOWLEDGMENT = 'Acknowledgment';
    public static final String PROVISIONAL_CREDIT = 'Provisional Credit Notice';
    public static final String EVIDENCE_REQUEST = 'Evidence Request';
    public static final String ERROR_FOUND = 'Resolution - Error Found';
    public static final String NO_ERROR = 'Resolution - No Error';
    public static final String PLACEHOLDER = '[Investigator:';

    /** Letters that apply to the dispute right now, most urgent first. */
    public static List<String> suggested(Dispute__c d) {
        List<String> types = new List<String>();
        if (d.Card_Type__c == 'Credit' && d.Acknowledged__c != true) {
            types.add(ACKNOWLEDGMENT);
        }
        if (d.Provisional_Credit_Date__c != null && d.Provisional_Notice_Sent__c != true) {
            types.add(PROVISIONAL_CREDIT);
        }
        if (String.isNotBlank(d.Missing_Evidence__c) && !(d.Status__c != null && d.Status__c.startsWith('Resolved'))) {
            types.add(EVIDENCE_REQUEST);
        }
        if (d.Status__c == 'Resolved - Customer Favor' && d.Results_Notice_Sent__c != true) {
            types.add(ERROR_FOUND);
        }
        if (d.Status__c == 'Resolved - Merchant Favor' && d.Results_Notice_Sent__c != true) {
            types.add(NO_ERROR);
        }
        return types;
    }

    public static void beforeSave(List<Dispute_Letter__c> letters) {
        Set<Id> disputeIds = new Set<Id>();
        for (Dispute_Letter__c l : letters) {
            if (String.isBlank(l.Letter_Type__c)) {
                l.Letter_Type__c.addError('Choose a letter type.');
                continue;
            }
            if (String.isBlank(l.Status__c)) {
                l.Status__c = 'Draft';
            }
            if (l.Status__c == 'Sent') {
                if (String.isNotBlank(l.Body__c) && l.Body__c.contains(PLACEHOLDER)) {
                    l.Body__c.addError('Complete and remove the ' + PLACEHOLDER + ' ...] lines before marking the letter sent.');
                }
                if (l.Sent_On__c == null) {
                    l.Sent_On__c = Date.today();
                }
            }
            if (String.isBlank(l.Body__c)) {
                disputeIds.add(l.Dispute__c);
            }
        }
        if (disputeIds.isEmpty()) {
            return;
        }
        Map<Id, Dispute__c> disputes = new Map<Id, Dispute__c>(load(disputeIds));
        DisputeRules.Settings s = DisputeRules.settings();
        for (Dispute_Letter__c l : letters) {
            if (String.isBlank(l.Body__c) && String.isNotBlank(l.Letter_Type__c) && disputes.containsKey(l.Dispute__c)) {
                l.Body__c = build(disputes.get(l.Dispute__c), l.Letter_Type__c, s);
            }
        }
    }

    /** Marks the dispute's acknowledgment, provisional notice or results flag when a letter is sent. */
    public static void afterSave(List<Dispute_Letter__c> letters, Map<Id, Dispute_Letter__c> oldMap) {
        Map<Id, Dispute__c> updates = new Map<Id, Dispute__c>();
        for (Dispute_Letter__c l : letters) {
            Dispute_Letter__c old = oldMap == null ? null : oldMap.get(l.Id);
            Boolean nowSent = l.Status__c == 'Sent' && (old == null || old.Status__c != 'Sent');
            if (!nowSent) {
                continue;
            }
            Dispute__c d = updates.containsKey(l.Dispute__c) ? updates.get(l.Dispute__c) : new Dispute__c(Id = l.Dispute__c);
            if (l.Letter_Type__c == ACKNOWLEDGMENT) {
                d.Acknowledged__c = true;
            } else if (l.Letter_Type__c == PROVISIONAL_CREDIT) {
                d.Provisional_Notice_Sent__c = true;
            } else if (l.Letter_Type__c == ERROR_FOUND || l.Letter_Type__c == NO_ERROR) {
                d.Results_Notice_Sent__c = true;
            } else {
                continue;
            }
            updates.put(d.Id, d);
        }
        if (!updates.isEmpty()) {
            update updates.values();
        }
    }

    public static List<Dispute__c> load(Set<Id> ids) {
        return [
            SELECT Id, Name, Account__r.Name, Contact__r.Name, Merchant__c, Amount__c, Transaction_Date__c, Received_Date__c,
                Card_Type__c, Card_Last4__c, Reason_Label__c, Missing_Evidence__c, Provisional_Credit_Date__c,
                Resolve_By__c, Acknowledged__c, Provisional_Notice_Sent__c, Results_Notice_Sent__c, Status__c
            FROM Dispute__c
            WHERE Id IN :ids
        ];
    }

    public static String build(Dispute__c d, String type, DisputeRules.Settings s) {
        String customer = d.Contact__r != null ? d.Contact__r.Name : (d.Account__r != null ? d.Account__r.Name : 'Customer');
        String amount = d.Amount__c == null ? 'the disputed amount' : '$' + String.valueOf(d.Amount__c.setScale(2));
        String card = (d.Card_Type__c == null ? 'debit' : d.Card_Type__c.toLowerCase()) + ' card' +
            (String.isBlank(d.Card_Last4__c) ? '' : ' ending in ' + d.Card_Last4__c);
        String charge = amount + (String.isBlank(d.Merchant__c) ? '' : ' from ' + d.Merchant__c) +
            (d.Transaction_Date__c == null ? '' : ' on ' + d.Transaction_Date__c.format());
        String resolveBy = d.Resolve_By__c == null ? 'as soon as possible' : 'by ' + d.Resolve_By__c.format();
        String phone = String.isBlank(s.bankPhone) ? 'us' : 'us at ' + s.bankPhone;
        Boolean credit = d.Card_Type__c == 'Credit';

        List<String> p = new List<String>();
        p.add(s.bankName);
        p.add(Date.today().format());
        p.add('');
        p.add(customer);
        p.add('Re: Dispute ' + d.Name + ', ' + card);
        p.add('');
        p.add('Dear ' + customer + ',');
        p.add('');

        if (type == ACKNOWLEDGMENT) {
            p.add('We received your notice on ' + d.Received_Date__c.format() + ' about a charge of ' + charge + ' on your ' + card + '. We are investigating it under dispute ' + d.Name + '.');
            if (credit) {
                p.add('');
                p.add('While we investigate, you do not have to pay the disputed amount or any finance charges on it, and we will not report it as delinquent. You must still pay the rest of your bill.');
            }
            p.add('');
            p.add('We will finish our investigation ' + resolveBy + ' and write to you with the results.');
        } else if (type == PROVISIONAL_CREDIT) {
            p.add('On ' + (d.Provisional_Credit_Date__c == null ? Date.today() : d.Provisional_Credit_Date__c).format() + ' we provisionally credited ' + amount + ' to your account while we investigate dispute ' + d.Name + '.');
            p.add('');
            p.add('You can use these funds during our investigation. We will finish ' + resolveBy + ' and tell you the results. If we find that no error occurred, we will tell you the date and amount before we reverse the credit.');
        } else if (type == EVIDENCE_REQUEST) {
            p.add('We are investigating your dispute of ' + charge + '. To help us, please send the following:');
            for (String item : DisputeRules.splitList(d.Missing_Evidence__c)) {
                p.add('  - ' + item);
            }
            p.add('');
            p.add('You can reply to this letter, upload documents in online banking or call ' + phone + '.');
        } else if (type == ERROR_FOUND) {
            p.add('We have completed our investigation of dispute ' + d.Name + ' for ' + charge + '. We found an error, and the ' + amount + ' credit to your account is now final.');
            p.add('');
            p.add('[Investigator: confirm any related fees or interest that were refunded, then delete this line.]');
        } else if (type == NO_ERROR) {
            p.add('We have completed our investigation of dispute ' + d.Name + ' for ' + charge + '. We found that the charge was correct.');
            p.add('');
            p.add('[Investigator: explain the findings and the reasons for this decision, then delete this line.]');
            p.add('');
            p.add('You may ask for copies of the documents we relied on in our investigation by calling ' + phone + '.');
            if (!credit && d.Provisional_Credit_Date__c != null) {
                p.add('');
                p.add('We will reverse the provisional credit of ' + amount + ' on [Investigator: date of the debit]. For five business days after this notice, we will honor checks and preauthorized payments to others that would have been paid if the credit had stayed, without charging you for them.');
            }
            if (credit) {
                p.add('');
                p.add('[Investigator: state the amount now due and the date it must be paid, then delete this line.]');
            }
        }

        p.add('');
        p.add('If you have questions, please contact ' + phone + '.');
        p.add('');
        p.add('Sincerely,');
        p.add(s.bankName + ' Card Disputes');
        return String.join(p, '\n');
    }
}
