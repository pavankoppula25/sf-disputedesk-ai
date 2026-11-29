/**
 * Works out why the customer is disputing a charge from what they said.
 * Each reason's patterns are counted against the statement; the highest weighted total wins.
 */
public with sharing class DisputeClassifier {
    public class Result {
        @AuraEnabled public String code;
        @AuraEnabled public String label;
        @AuraEnabled public Integer confidence;
        @AuraEnabled public List<String> requiredEvidence = new List<String>();
        @AuraEnabled public List<String> alsoMatched = new List<String>();
        public Integer networkFilingDays;
    }

    public static Result classify(String statement, String cardType) {
        Result res = new Result();
        res.code = DisputeRules.OTHER_CODE;
        res.label = DisputeRules.OTHER_LABEL;
        res.confidence = 0;
        res.requiredEvidence = DisputeRules.OTHER_EVIDENCE.clone();
        res.networkFilingDays = DisputeRules.DEFAULT_NETWORK_DAYS;
        if (String.isBlank(statement)) {
            return res;
        }
        String text = statement.toLowerCase();
        Boolean isCredit = cardType == 'Credit';

        DisputeRules.Reason best;
        Integer bestScore = 0;
        Integer bestHits = 0;
        Integer total = 0;
        Integer reasonsHit = 0;
        Map<String, Integer> scores = new Map<String, Integer>();
        for (DisputeRules.Reason r : DisputeRules.reasons()) {
            if (r.debitOnly && isCredit) {
                continue;
            }
            Integer hits = 0;
            for (Pattern p : r.patterns) {
                Matcher m = p.matcher(text);
                while (m.find()) {
                    hits++;
                }
            }
            if (hits == 0) {
                continue;
            }
            Integer score = hits * r.weight;
            scores.put(r.label, score);
            total += score;
            reasonsHit++;
            if (score > bestScore) {
                best = r;
                bestScore = score;
                bestHits = hits;
            }
        }
        if (best == null) {
            return res;
        }
        res.code = best.code;
        res.label = best.label;
        res.requiredEvidence = best.requiredEvidence.clone();
        if (best.networkFilingDays != null) {
            res.networkFilingDays = best.networkFilingDays;
        }
        if (reasonsHit == 1) {
            res.confidence = bestHits >= 2 ? 90 : 75;
        } else {
            res.confidence = Math.min(85, (Integer) Math.round(100.0 * bestScore / total));
        }
        for (String label : scores.keySet()) {
            if (label != best.label) {
                res.alsoMatched.add(label);
            }
        }
        return res;
    }
}
