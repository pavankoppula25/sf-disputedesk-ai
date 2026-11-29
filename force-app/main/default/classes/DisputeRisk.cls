/**
 * Scores how closely an investigator should look at a dispute.
 * The score never changes the customer's rights or the regulatory deadlines.
 */
public with sharing class DisputeRisk {
    public class Result {
        public Integer score = 0;
        public String level = 'Low';
        public List<String> signals = new List<String>();
    }

    private static final Pattern FAMILY = Pattern.compile(
        '(?i)\\b(my|our) (son|daughter|kid|kids|child|children|husband|wife|partner|boyfriend|girlfriend|roommate|friend|brother|sister|mom|dad|mother|father|nephew|niece|grandson|granddaughter)\\b'
    );

    /** Number of other disputes on each account inside the repeat window. */
    public static Map<Id, Integer> otherDisputeCounts(List<Dispute__c> disputes, Integer windowDays) {
        Map<Id, Integer> counts = new Map<Id, Integer>();
        Set<Id> accountIds = new Set<Id>();
        Set<Id> selfIds = new Set<Id>();
        for (Dispute__c d : disputes) {
            if (d.Account__c != null) {
                accountIds.add(d.Account__c);
            }
            if (d.Id != null) {
                selfIds.add(d.Id);
            }
        }
        if (accountIds.isEmpty()) {
            return counts;
        }
        Date since = Date.today().addDays(-windowDays);
        for (AggregateResult ar : [
            SELECT Account__c acc, COUNT(Id) n
            FROM Dispute__c
            WHERE Account__c IN :accountIds AND Received_Date__c >= :since AND Id NOT IN :selfIds
            GROUP BY Account__c
        ]) {
            counts.put((Id) ar.get('acc'), (Integer) ar.get('n'));
        }
        return counts;
    }

    public static Result score(Dispute__c d, String reasonCode, Boolean noticeTimely, Integer otherDisputes, DisputeRules.Settings s) {
        Result r = new Result();
        Integer others = otherDisputes == null ? 0 : otherDisputes;
        if (others >= s.repeatCount * 2) {
            add(r, 35, others + ' other disputes on this account in the last ' + s.repeatWindowDays + ' days');
        } else if (others >= s.repeatCount) {
            add(r, 20, others + ' other disputes on this account in the last ' + s.repeatWindowDays + ' days');
        }
        if (noticeTimely == false) {
            add(r, 15, 'Reported more than ' + s.noticeWindowDays + ' days after the statement. Check how late notice affects liability');
        }
        if (d.Amount__c != null && d.Amount__c >= s.highAmount) {
            add(r, 15, 'Amount is at or above ' + s.highAmount.setScale(2));
        }
        if (reasonCode == 'FRAUD') {
            if (d.Card_Present__c == true) {
                add(r, 20, 'Fraud claimed on a card-present transaction');
            }
            if (String.isNotBlank(d.Customer_Statement__c) && FAMILY.matcher(d.Customer_Statement__c).find()) {
                add(r, 20, 'Statement mentions a family member or friend. Check whether they had permission to use the card');
            }
        }
        if (d.New_Account__c == true) {
            add(r, 10, 'Account is less than 30 days old');
        }
        if (String.isBlank(d.Customer_Statement__c)) {
            add(r, 5, 'No customer statement yet');
        }
        r.score = Math.min(100, r.score);
        r.level = r.score >= 50 ? 'High' : (r.score >= 25 ? 'Medium' : 'Low');
        return r;
    }

    private static void add(Result r, Integer points, String signal) {
        r.score += points;
        r.signals.add(signal + ' (+' + points + ')');
    }
}
