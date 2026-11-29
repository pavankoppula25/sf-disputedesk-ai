/**
 * Analyzes disputes when they are saved: masks sensitive data, classifies the reason,
 * calculates deadlines, scores risk, lists missing evidence and drafts case notes.
 */
public with sharing class DisputeService {
    public static final Set<String> CLOSED_STATUSES = new Set<String>{
        'Resolved - Customer Favor',
        'Resolved - Merchant Favor',
        'Withdrawn'
    };

    private static final List<String> ANALYSIS_INPUTS = new List<String>{
        'Customer_Statement__c',
        'Card_Type__c',
        'Received_Date__c',
        'Statement_Date__c',
        'Transaction_Date__c',
        'Amount__c',
        'Card_Present__c',
        'Point_Of_Sale__c',
        'Foreign_Transaction__c',
        'New_Account__c',
        'Billing_Cycle_Close_Day__c',
        'Evidence_Provided__c',
        'Status__c',
        'Acknowledged__c',
        'Account__c',
        'Reason_Code__c',
        'Lost_Or_Stolen__c',
        'Loss_Learned_Date__c',
        'Extenuating_Circumstances__c',
        'Provisional_Credit_Date__c',
        'Provisional_Notice_Sent__c',
        'Resolution_Date__c',
        'Results_Notice_Sent__c'
    };

    public static final String PROVISIONAL_CREDIT_STATUS = 'Provisional Credit Issued';

    /** Called from DisputeTrigger before insert and before update. */
    public static void beforeSave(List<Dispute__c> records, Map<Id, Dispute__c> oldMap) {
        List<Dispute__c> toAnalyze = new List<Dispute__c>();
        for (Dispute__c d : records) {
            if (d.Received_Date__c == null) {
                d.Received_Date__c = Date.today();
            }
            if (String.isBlank(d.Status__c)) {
                d.Status__c = 'New';
            }
            if (String.isNotBlank(d.Customer_Statement__c)) {
                d.Customer_Statement__c = DisputeTextGuard.mask(d.Customer_Statement__c);
            }
            if (d.Status__c == PROVISIONAL_CREDIT_STATUS && d.Provisional_Credit_Date__c == null) {
                d.Provisional_Credit_Date__c = Date.today();
            }
            if (d.Status__c != null && d.Status__c.startsWith('Resolved') && d.Resolution_Date__c == null) {
                d.Resolution_Date__c = Date.today();
            }
            Dispute__c old = oldMap == null ? null : oldMap.get(d.Id);
            if (old == null || inputsChanged(d, old)) {
                toAnalyze.add(d);
            }
        }
        if (!toAnalyze.isEmpty()) {
            analyze(toAnalyze, oldMap);
        }
    }

    private static Boolean inputsChanged(Dispute__c d, Dispute__c old) {
        for (String f : ANALYSIS_INPUTS) {
            if (d.get(f) != old.get(f)) {
                return true;
            }
        }
        return false;
    }

    /** Analyzes the records in memory. The caller saves them. */
    public static void analyze(List<Dispute__c> records, Map<Id, Dispute__c> oldMap) {
        DisputeRules.Settings settings = DisputeRules.settings();
        Map<Id, Integer> others = DisputeRisk.otherDisputeCounts(records, settings.repeatWindowDays);

        for (Dispute__c d : records) {
            Dispute__c old = oldMap == null ? null : oldMap.get(d.Id);
            Boolean statementChanged = old == null || d.Customer_Statement__c != old.Customer_Statement__c || d.Card_Type__c != old.Card_Type__c;
            Boolean reasonEditedByUser = old != null && d.Reason_Code__c != old.Reason_Code__c;

            DisputeClassifier.Result c;
            if (reasonEditedByUser && String.isNotBlank(d.Reason_Code__c)) {
                c = fromCode(d.Reason_Code__c);
            } else if (statementChanged || String.isBlank(d.Reason_Code__c)) {
                c = DisputeClassifier.classify(d.Customer_Statement__c, d.Card_Type__c);
            } else {
                c = fromCode(d.Reason_Code__c);
                c.confidence = d.Confidence__c == null ? null : d.Confidence__c.intValue();
            }
            d.Reason_Code__c = c.code;
            d.Reason_Label__c = c.label;
            d.Confidence__c = c.confidence;

            DisputeDeadlines.Result dl = DisputeDeadlines.calculate(d, c.networkFilingDays, settings.noticeWindowDays);
            d.Regulation__c = dl.regulation;
            d.Notice_Timely__c = dl.noticeTimely;
            d.Provisional_Credit_By__c = dl.provisionalCreditBy;
            d.Acknowledge_By__c = dl.acknowledgeBy;
            d.Resolve_By__c = dl.resolveBy;
            d.Network_Deadline__c = dl.networkDeadline;
            Boolean credit = d.Card_Type__c == 'Credit';
            d.Provisional_Notice_By__c = (!credit && d.Provisional_Credit_Date__c != null)
                ? DisputeCalendar.addBusinessDays(d.Provisional_Credit_Date__c, 2)
                : null;
            if (d.Resolution_Date__c == null || d.Status__c == 'Withdrawn') {
                d.Results_Notice_By__c = null;
            } else {
                d.Results_Notice_By__c = credit
                    ? (d.Resolve_By__c != null ? d.Resolve_By__c : d.Resolution_Date__c)
                    : DisputeCalendar.addBusinessDays(d.Resolution_Date__c, 3);
            }

            DisputeLiability.Result liability = DisputeLiability.calculate(d, c.code, dl.noticeTimely, settings);
            d.Max_Customer_Liability__c = liability.maxLiability;
            d.Liability_Rule__c = liability.rule == null ? null : liability.rule.left(255);
            d.Liability_Notes__c = String.join(liability.notes, '\n');
            NextDeadline next = nextDeadline(d);
            d.Next_Deadline__c = next == null ? null : next.dueDate;
            d.Next_Deadline_Type__c = next == null ? null : next.label;

            DisputeRisk.Result risk = DisputeRisk.score(d, c.code, dl.noticeTimely, others.get(d.Account__c), settings);
            d.Risk_Score__c = risk.score;
            d.Risk_Level__c = risk.level;
            d.Risk_Signals__c = String.join(risk.signals, '\n');

            List<String> missing = missingEvidence(c.requiredEvidence, d.Evidence_Provided__c);
            d.Required_Evidence__c = String.join(c.requiredEvidence, '\n');
            d.Missing_Evidence__c = String.join(missing, '\n');
            if (d.Status__c == 'New' && !missing.isEmpty()) {
                d.Status__c = 'Evidence Needed';
            } else if (d.Status__c == 'Evidence Needed' && missing.isEmpty()) {
                d.Status__c = 'Under Investigation';
            }

            d.Case_Notes__c = buildNotes(d, c, dl, risk, missing, liability);
            d.Analyzed_On__c = System.now();
        }
    }

    public static DisputeClassifier.Result fromCode(String code) {
        DisputeClassifier.Result c = new DisputeClassifier.Result();
        DisputeRules.Reason r = DisputeRules.find(code);
        if (r == null) {
            c.code = DisputeRules.OTHER_CODE;
            c.label = DisputeRules.OTHER_LABEL;
            c.requiredEvidence = DisputeRules.OTHER_EVIDENCE.clone();
            c.networkFilingDays = DisputeRules.DEFAULT_NETWORK_DAYS;
        } else {
            c.code = r.code;
            c.label = r.label;
            c.requiredEvidence = r.requiredEvidence.clone();
            c.networkFilingDays = r.networkFilingDays == null ? DisputeRules.DEFAULT_NETWORK_DAYS : r.networkFilingDays;
        }
        c.confidence = 100;
        return c;
    }

    public class NextDeadline {
        public String label;
        public Date dueDate;
        public NextDeadline(String label, Date dueDate) {
            this.label = label;
            this.dueDate = dueDate;
        }
    }

    /** All deadlines that still apply to the dispute, earliest first. */
    public static List<NextDeadline> openDeadlines(Dispute__c d) {
        List<NextDeadline> items = new List<NextDeadline>();
        if (!CLOSED_STATUSES.contains(d.Status__c)) {
            if (d.Provisional_Credit_By__c != null && d.Status__c != PROVISIONAL_CREDIT_STATUS && d.Provisional_Credit_Date__c == null) {
                items.add(new NextDeadline('Decide or provisionally credit (Reg E)', d.Provisional_Credit_By__c));
            }
            if (d.Acknowledge_By__c != null && d.Acknowledged__c != true) {
                items.add(new NextDeadline('Send written acknowledgment (Reg Z)', d.Acknowledge_By__c));
            }
            if (d.Network_Deadline__c != null && d.Status__c != 'Filed with Network') {
                items.add(new NextDeadline('File chargeback with the card network', d.Network_Deadline__c));
            }
            if (d.Resolve_By__c != null) {
                items.add(new NextDeadline('Finish the investigation', d.Resolve_By__c));
            }
        }
        if (d.Provisional_Notice_By__c != null && d.Provisional_Notice_Sent__c != true) {
            items.add(new NextDeadline('Send provisional credit notice (Reg E)', d.Provisional_Notice_By__c));
        }
        if (d.Results_Notice_By__c != null && d.Results_Notice_Sent__c != true) {
            items.add(new NextDeadline('Send results letter', d.Results_Notice_By__c));
        }
        // Simple insertion sort; there are at most four items.
        for (Integer i = 1; i < items.size(); i++) {
            NextDeadline current = items[i];
            Integer j = i - 1;
            while (j >= 0 && items[j].dueDate > current.dueDate) {
                items[j + 1] = items[j];
                j--;
            }
            items[j + 1] = current;
        }
        return items;
    }

    public static NextDeadline nextDeadline(Dispute__c d) {
        List<NextDeadline> items = openDeadlines(d);
        return items.isEmpty() ? null : items[0];
    }

    public static List<String> missingEvidence(List<String> required, String provided) {
        Set<String> have = new Set<String>();
        for (String p : DisputeRules.splitList(provided)) {
            have.add(p.toLowerCase());
        }
        List<String> missing = new List<String>();
        for (String r : required) {
            if (!have.contains(r.toLowerCase())) {
                missing.add(r);
            }
        }
        return missing;
    }

    public static String buildNotes(
        Dispute__c d,
        DisputeClassifier.Result c,
        DisputeDeadlines.Result dl,
        DisputeRisk.Result risk,
        List<String> missing,
        DisputeLiability.Result liability
    ) {
        List<String> lines = new List<String>();
        lines.add('DISPUTE SUMMARY (draft by DisputeDesk AI - review before filing)');
        lines.add('Reason: ' + c.label + (c.confidence == null ? '' : ' (confidence ' + c.confidence + '%)'));
        if (!c.alsoMatched.isEmpty()) {
            lines.add('Also possible: ' + String.join(c.alsoMatched, ', '));
        }
        String card = (d.Card_Type__c == null ? 'Debit' : d.Card_Type__c) + ' card';
        if (String.isNotBlank(d.Card_Last4__c)) {
            card += ' ending ' + d.Card_Last4__c;
        }
        card += d.Card_Present__c == true ? ', card present' : ', card not present';
        lines.add('Card: ' + card);
        String txn = 'Transaction: ' + (d.Amount__c == null ? 'amount not given' : String.valueOf(d.Amount__c.setScale(2)));
        if (String.isNotBlank(d.Merchant__c)) {
            txn += ' at ' + d.Merchant__c;
        }
        if (d.Transaction_Date__c != null) {
            txn += ' on ' + String.valueOf(d.Transaction_Date__c);
        }
        lines.add(txn);
        lines.add(
            'Notice received: ' + String.valueOf(d.Received_Date__c) +
            (d.Statement_Date__c == null ? ' (statement date not recorded)' : (dl.noticeTimely ? ' (within 60 days of statement)' : ' (LATE: more than 60 days after statement)'))
        );
        lines.add('Regulation: ' + dl.regulation);
        lines.add('Deadlines:');
        for (NextDeadline nd : openDeadlines(d)) {
            lines.add('  - ' + nd.label + ': ' + String.valueOf(nd.dueDate));
        }
        if (liability != null && liability.maxLiability != null) {
            lines.add('Max customer liability: ' + String.valueOf(liability.maxLiability.setScale(2)) + ' (' + liability.rule + ')');
        }
        lines.add('Risk: ' + risk.level + ' (' + risk.score + '/100)');
        for (String s : risk.signals) {
            lines.add('  - ' + s);
        }
        if (missing.isEmpty()) {
            lines.add('Evidence: all required evidence provided');
        } else {
            lines.add('Evidence still needed:');
            for (String m : missing) {
                lines.add('  - ' + m);
            }
        }
        if (String.isNotBlank(d.Customer_Statement__c)) {
            lines.add('Customer statement (masked): ' + d.Customer_Statement__c.abbreviate(1000));
        }
        return String.join(lines, '\n');
    }
}
