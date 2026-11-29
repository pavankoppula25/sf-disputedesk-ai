/**
 * Regulatory deadlines for card disputes.
 *
 * Debit cards, Regulation E (12 CFR 1005.11):
 *  - Investigate within 10 business days of the notice (20 for new accounts), or
 *  - provisionally credit within that time and finish within 45 calendar days
 *    (90 days for point-of-sale debit, foreign-initiated or new-account transfers).
 * Credit cards, Regulation Z (12 CFR 1026.13):
 *  - Acknowledge in writing within 30 days of the notice.
 *  - Resolve within two complete billing cycles, and never later than 90 days.
 * Both: the customer's notice should arrive within 60 days of the statement that first showed the error.
 *
 * Card network chargeback windows come from the dispute reason and are typical values only.
 * These calculations support the investigator. Confirm them with your compliance team.
 */
public with sharing class DisputeDeadlines {
    public class Result {
        public String regulation;
        public Boolean noticeTimely;
        public Date provisionalCreditBy;
        public Date acknowledgeBy;
        public Date resolveBy;
        public Date networkDeadline;
    }

    public static final String REG_E = 'Regulation E';
    public static final String REG_Z = 'Regulation Z';

    public static Result calculate(Dispute__c d, Integer networkFilingDays, Integer noticeWindowDays) {
        Result r = new Result();
        Date received = d.Received_Date__c != null ? d.Received_Date__c : Date.today();
        Integer window = noticeWindowDays == null ? 60 : noticeWindowDays;
        r.noticeTimely = d.Statement_Date__c == null || received <= d.Statement_Date__c.addDays(window);

        if (d.Card_Type__c == 'Credit') {
            r.regulation = REG_Z;
            r.acknowledgeBy = received.addDays(30);
            r.resolveBy = regZResolveBy(received, d.Billing_Cycle_Close_Day__c);
        } else {
            r.regulation = REG_E;
            Integer businessDays = d.New_Account__c == true ? 20 : 10;
            r.provisionalCreditBy = DisputeCalendar.addBusinessDays(received, businessDays);
            Boolean extended = d.Point_Of_Sale__c == true || d.Foreign_Transaction__c == true || d.New_Account__c == true;
            r.resolveBy = received.addDays(extended ? 90 : 45);
        }

        if (d.Transaction_Date__c != null && networkFilingDays != null) {
            r.networkDeadline = d.Transaction_Date__c.addDays(networkFilingDays);
        }
        return r;
    }

    /**
     * Two complete billing cycles after the notice, capped at 90 days.
     * Without a cycle close day, the 90-day outer limit is used.
     */
    public static Date regZResolveBy(Date received, Decimal closeDay) {
        Date cap = received.addDays(90);
        if (closeDay == null || closeDay < 1 || closeDay > 31) {
            return cap;
        }
        Date currentClose = closeDate(received.year(), received.month(), closeDay.intValue());
        if (currentClose < received) {
            Date next = received.addMonths(1);
            currentClose = closeDate(next.year(), next.month(), closeDay.intValue());
        }
        // The cycle that contains the notice is not complete; count the next two full cycles.
        Date twoCycles = closeDate(currentClose.addMonths(2).year(), currentClose.addMonths(2).month(), closeDay.intValue());
        return twoCycles < cap ? twoCycles : cap;
    }

    private static Date closeDate(Integer year, Integer month, Integer day) {
        return Date.newInstance(year, month, Math.min(day, Date.daysInMonth(year, month)));
    }
}
