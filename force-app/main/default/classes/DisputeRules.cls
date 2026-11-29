/**
 * Loads the dispute reasons and settings from custom metadata.
 */
public with sharing class DisputeRules {
    public class Reason {
        public String code;
        public String label;
        public Integer weight;
        public List<String> requiredEvidence = new List<String>();
        public Integer networkFilingDays;
        public Boolean debitOnly = false;
        public String description;
        public List<Pattern> patterns = new List<Pattern>();
    }

    public class Settings {
        public Decimal highAmount = 1000;
        public Integer repeatWindowDays = 90;
        public Integer repeatCount = 2;
        public Integer noticeWindowDays = 60;
        public String bankName = 'Your bank';
        public String bankPhone = '';
        public Boolean zeroLiability = false;
        public Integer alertBusinessDays = 2;
    }

    public static final String OTHER_CODE = 'OTHER';
    public static final String OTHER_LABEL = 'Other or unclear';
    public static final List<String> OTHER_EVIDENCE = new List<String>{
        'Customer explanation of the problem',
        'Any receipts or messages from the merchant'
    };
    public static final Integer DEFAULT_NETWORK_DAYS = 120;

    @TestVisible
    private static List<Reason> reasonOverride;
    @TestVisible
    private static Settings settingsOverride;
    private static List<Reason> cachedReasons;

    public static List<Reason> reasons() {
        if (reasonOverride != null) {
            return reasonOverride;
        }
        if (cachedReasons == null) {
            cachedReasons = new List<Reason>();
            for (Dispute_Reason__mdt r : Dispute_Reason__mdt.getAll().values()) {
                if (!r.Active__c) {
                    continue;
                }
                Reason reason = newReason(
                    r.Code__c,
                    r.MasterLabel,
                    r.Weight__c == null ? 10 : r.Weight__c.intValue(),
                    r.Required_Evidence__c,
                    r.Network_Filing_Days__c == null ? null : r.Network_Filing_Days__c.intValue(),
                    r.Debit_Only__c,
                    new List<String>{ r.Pattern__c, r.Pattern_2__c }
                );
                if (reason != null) {
                    reason.description = r.Description__c;
                    cachedReasons.add(reason);
                }
            }
        }
        return cachedReasons;
    }

    public static Reason find(String code) {
        for (Reason r : reasons()) {
            if (r.code == code) {
                return r;
            }
        }
        return null;
    }

    /** Builds a reason. Invalid patterns are skipped; returns null when no pattern compiles. */
    public static Reason newReason(
        String code,
        String label,
        Integer weight,
        String evidence,
        Integer networkDays,
        Boolean debitOnly,
        List<String> patternTexts
    ) {
        Reason r = new Reason();
        r.code = code;
        r.label = label;
        r.weight = weight == null ? 10 : weight;
        r.networkFilingDays = networkDays;
        r.debitOnly = debitOnly == true;
        r.requiredEvidence = splitList(evidence);
        for (String p : patternTexts) {
            if (String.isBlank(p)) {
                continue;
            }
            try {
                r.patterns.add(Pattern.compile('(?i)' + p));
            } catch (Exception e) {
                System.debug(LoggingLevel.WARN, 'DisputeDesk AI: skipped invalid pattern for ' + code + ': ' + e.getMessage());
            }
        }
        return r.patterns.isEmpty() ? null : r;
    }

    public static Settings settings() {
        if (settingsOverride != null) {
            return settingsOverride;
        }
        Settings s = new Settings();
        Dispute_Setting__mdt d = Dispute_Setting__mdt.getInstance('Default');
        if (d != null) {
            if (d.High_Amount__c != null) {
                s.highAmount = d.High_Amount__c;
            }
            if (d.Repeat_Window_Days__c != null) {
                s.repeatWindowDays = d.Repeat_Window_Days__c.intValue();
            }
            if (d.Repeat_Count__c != null) {
                s.repeatCount = d.Repeat_Count__c.intValue();
            }
            if (d.Notice_Window_Days__c != null) {
                s.noticeWindowDays = d.Notice_Window_Days__c.intValue();
            }
            if (String.isNotBlank(d.Bank_Name__c)) {
                s.bankName = d.Bank_Name__c;
            }
            if (String.isNotBlank(d.Bank_Phone__c)) {
                s.bankPhone = d.Bank_Phone__c;
            }
            s.zeroLiability = d.Zero_Liability_Policy__c == true;
            if (d.Alert_Business_Days__c != null) {
                s.alertBusinessDays = d.Alert_Business_Days__c.intValue();
            }
        }
        return s;
    }

    /** Splits a semicolon or newline separated list, trimming blanks. */
    public static List<String> splitList(String value) {
        List<String> items = new List<String>();
        if (String.isBlank(value)) {
            return items;
        }
        for (String part : value.split('[;\\n]')) {
            if (String.isNotBlank(part)) {
                items.add(part.trim());
            }
        }
        return items;
    }
}
