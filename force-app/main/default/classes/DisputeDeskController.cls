/**
 * Apex for the DisputeDesk AI queue and the dispute insight panel.
 */
public with sharing class DisputeDeskController {
    public class DeadlineView {
        @AuraEnabled public String label;
        @AuraEnabled public Date dueDate;
        @AuraEnabled public Integer businessDaysLeft;
        @AuraEnabled public String state; // overdue, soon, ok
    }

    public class EvidenceItem {
        @AuraEnabled public String label;
        @AuraEnabled public Boolean provided;
    }

    public class LetterView {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public String letterType;
        @AuraEnabled public String status;
        @AuraEnabled public Date sentOn;
        @AuraEnabled public String body;
        @AuraEnabled public Boolean hasPlaceholders;
    }

    public class Insight {
        @AuraEnabled public Id disputeId;
        @AuraEnabled public String name;
        @AuraEnabled public String status;
        @AuraEnabled public String reason;
        @AuraEnabled public Integer confidence;
        @AuraEnabled public String regulation;
        @AuraEnabled public Boolean noticeTimely;
        @AuraEnabled public List<DeadlineView> deadlines = new List<DeadlineView>();
        @AuraEnabled public Integer riskScore;
        @AuraEnabled public String riskLevel;
        @AuraEnabled public List<String> riskSignals = new List<String>();
        @AuraEnabled public List<EvidenceItem> evidence = new List<EvidenceItem>();
        @AuraEnabled public String notes;
        @AuraEnabled public Decimal maxLiability;
        @AuraEnabled public String liabilityRule;
        @AuraEnabled public List<String> liabilityNotes = new List<String>();
        @AuraEnabled public List<LetterView> letters = new List<LetterView>();
        @AuraEnabled public List<String> suggestedLetters = new List<String>();
        @AuraEnabled public List<String> letterTypes = new List<String>{
            DisputeLetters.ACKNOWLEDGMENT,
            DisputeLetters.PROVISIONAL_CREDIT,
            DisputeLetters.EVIDENCE_REQUEST,
            DisputeLetters.ERROR_FOUND,
            DisputeLetters.NO_ERROR
        };
    }

    public class QueueRow {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public String recordUrl;
        @AuraEnabled public String customer;
        @AuraEnabled public String reason;
        @AuraEnabled public Decimal amount;
        @AuraEnabled public String cardType;
        @AuraEnabled public String status;
        @AuraEnabled public Date nextDeadline;
        @AuraEnabled public String nextDeadlineType;
        @AuraEnabled public Integer businessDaysLeft;
        @AuraEnabled public String urgency;
        @AuraEnabled public String riskLevel;
    }

    public class QueueSummary {
        @AuraEnabled public Integer openCount = 0;
        @AuraEnabled public Integer overdue = 0;
        @AuraEnabled public Integer dueSoon = 0;
        @AuraEnabled public Integer highRisk = 0;
        @AuraEnabled public Integer evidenceNeeded = 0;
        @AuraEnabled public List<QueueRow> rows = new List<QueueRow>();
    }

    public static final Integer SOON_BUSINESS_DAYS = 3;

    @AuraEnabled(cacheable=true)
    public static Insight getInsight(Id disputeId) {
        Dispute__c d = load(disputeId);
        Insight i = new Insight();
        i.disputeId = d.Id;
        i.name = d.Name;
        i.status = d.Status__c;
        i.reason = d.Reason_Label__c;
        i.confidence = d.Confidence__c == null ? null : d.Confidence__c.intValue();
        i.regulation = d.Regulation__c;
        i.noticeTimely = d.Notice_Timely__c;
        Date today = Date.today();
        for (DisputeService.NextDeadline nd : DisputeService.openDeadlines(d)) {
            DeadlineView v = new DeadlineView();
            v.label = nd.label;
            v.dueDate = nd.dueDate;
            v.businessDaysLeft = DisputeCalendar.businessDaysUntil(today, nd.dueDate);
            v.state = urgency(nd.dueDate, v.businessDaysLeft);
            i.deadlines.add(v);
        }
        i.riskScore = d.Risk_Score__c == null ? 0 : d.Risk_Score__c.intValue();
        i.riskLevel = d.Risk_Level__c;
        i.riskSignals = DisputeRules.splitList(d.Risk_Signals__c);
        Set<String> provided = new Set<String>();
        for (String p : DisputeRules.splitList(d.Evidence_Provided__c)) {
            provided.add(p.toLowerCase());
        }
        for (String r : DisputeRules.splitList(d.Required_Evidence__c)) {
            EvidenceItem e = new EvidenceItem();
            e.label = r;
            e.provided = provided.contains(r.toLowerCase());
            i.evidence.add(e);
        }
        i.notes = d.Case_Notes__c;
        i.maxLiability = d.Max_Customer_Liability__c;
        i.liabilityRule = d.Liability_Rule__c;
        i.liabilityNotes = DisputeRules.splitList(d.Liability_Notes__c);
        i.suggestedLetters = DisputeLetters.suggested(d);
        for (Dispute_Letter__c l : [
            SELECT Id, Name, Letter_Type__c, Status__c, Sent_On__c, Body__c
            FROM Dispute_Letter__c
            WHERE Dispute__c = :d.Id
            WITH USER_MODE
            ORDER BY CreatedDate DESC
        ]) {
            LetterView v = new LetterView();
            v.id = l.Id;
            v.name = l.Name;
            v.letterType = l.Letter_Type__c;
            v.status = l.Status__c;
            v.sentOn = l.Sent_On__c;
            v.body = l.Body__c;
            v.hasPlaceholders = l.Body__c != null && l.Body__c.contains(DisputeLetters.PLACEHOLDER);
            i.letters.add(v);
        }
        return i;
    }

    /** Saves which evidence items have been collected. The trigger re-analyzes the dispute. */
    @AuraEnabled
    public static void saveEvidence(Id disputeId, List<String> provided) {
        Dispute__c d = new Dispute__c(Id = load(disputeId).Id);
        d.Evidence_Provided__c = provided == null ? null : String.join(provided, '\n');
        update as user d;
    }

    /** Re-runs the full analysis, including reclassifying the customer statement. */
    @AuraEnabled
    public static void reanalyze(Id disputeId) {
        Dispute__c d = new Dispute__c(Id = load(disputeId).Id, Reason_Code__c = null);
        update as user d;
    }

    /** Drafts a letter from the dispute. Returns the new letter's ID. */
    @AuraEnabled
    public static Id createLetter(Id disputeId, String letterType) {
        Dispute_Letter__c l = new Dispute_Letter__c(Dispute__c = load(disputeId).Id, Letter_Type__c = letterType, Status__c = 'Draft');
        try {
            insert as user l;
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
        return l.Id;
    }

    @AuraEnabled
    public static void saveLetter(Id letterId, String body, Boolean markSent) {
        Dispute_Letter__c l = new Dispute_Letter__c(Id = letterId, Body__c = body);
        if (markSent == true) {
            l.Status__c = 'Sent';
        }
        try {
            update as user l;
        } catch (DmlException e) {
            throw new AuraHandledException(e.getDmlMessage(0));
        }
    }

    @AuraEnabled
    public static QueueSummary queue(String view) {
        QueueSummary s = new QueueSummary();
        Date today = Date.today();
        Set<String> closed = DisputeService.CLOSED_STATUSES;
        List<Dispute__c> openDisputes = [
            SELECT Id, Name, Account__r.Name, Reason_Label__c, Amount__c, Card_Type__c, Status__c, Next_Deadline__c,
                Next_Deadline_Type__c, Risk_Level__c
            FROM Dispute__c
            WHERE
                Status__c NOT IN :closed
                OR (Results_Notice_By__c != null AND Results_Notice_Sent__c = false)
                OR (Provisional_Notice_By__c != null AND Provisional_Notice_Sent__c = false)
            WITH USER_MODE
            ORDER BY Next_Deadline__c ASC NULLS LAST
            LIMIT 500
        ];
        for (Dispute__c d : openDisputes) {
            QueueRow row = new QueueRow();
            row.id = d.Id;
            row.name = d.Name;
            row.recordUrl = '/' + d.Id;
            row.customer = d.Account__r == null ? '' : d.Account__r.Name;
            row.reason = d.Reason_Label__c;
            row.amount = d.Amount__c;
            row.cardType = d.Card_Type__c;
            row.status = d.Status__c;
            row.nextDeadline = d.Next_Deadline__c;
            row.nextDeadlineType = d.Next_Deadline_Type__c;
            row.businessDaysLeft = DisputeCalendar.businessDaysUntil(today, d.Next_Deadline__c);
            row.urgency = urgency(d.Next_Deadline__c, row.businessDaysLeft);
            row.riskLevel = d.Risk_Level__c;

            s.openCount++;
            if (row.urgency == 'overdue') {
                s.overdue++;
            }
            if (row.urgency == 'soon') {
                s.dueSoon++;
            }
            if (row.riskLevel == 'High') {
                s.highRisk++;
            }
            if (row.status == 'Evidence Needed') {
                s.evidenceNeeded++;
            }
            if (matches(view, row)) {
                s.rows.add(row);
            }
        }
        return s;
    }

    private static Boolean matches(String view, QueueRow row) {
        switch on view {
            when 'overdue' {
                return row.urgency == 'overdue';
            }
            when 'soon' {
                return row.urgency == 'soon' || row.urgency == 'overdue';
            }
            when 'high' {
                return row.riskLevel == 'High';
            }
            when 'evidence' {
                return row.status == 'Evidence Needed';
            }
            when else {
                return true;
            }
        }
    }

    public static String urgency(Date dueDate, Integer businessDaysLeft) {
        if (dueDate == null) {
            return 'ok';
        }
        if (dueDate < Date.today()) {
            return 'overdue';
        }
        return businessDaysLeft <= SOON_BUSINESS_DAYS ? 'soon' : 'ok';
    }

    private static Dispute__c load(Id disputeId) {
        List<Dispute__c> rows = [
            SELECT Id, Name, Status__c, Reason_Code__c, Reason_Label__c, Confidence__c, Regulation__c, Notice_Timely__c,
                Provisional_Credit_By__c, Acknowledge_By__c, Acknowledged__c, Resolve_By__c, Network_Deadline__c,
                Risk_Score__c, Risk_Level__c, Risk_Signals__c, Required_Evidence__c, Evidence_Provided__c, Case_Notes__c,
                Card_Type__c, Missing_Evidence__c, Provisional_Credit_Date__c, Provisional_Notice_By__c, Provisional_Notice_Sent__c,
                Resolution_Date__c, Results_Notice_By__c, Results_Notice_Sent__c, Max_Customer_Liability__c, Liability_Rule__c,
                Liability_Notes__c
            FROM Dispute__c
            WHERE Id = :disputeId
            WITH USER_MODE
        ];
        if (rows.isEmpty()) {
            throw new AuraHandledException('Dispute not found or you do not have access to it.');
        }
        return rows[0];
    }
}
