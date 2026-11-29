@IsTest
private class DisputeClassifierTest {
    private static String classify(String text) {
        return DisputeClassifier.classify(text, 'Debit').code;
    }

    @IsTest
    static void classifiesEachReason() {
        Assert.areEqual('FRAUD', classify('I don\'t recognize this charge, I never made this purchase'));
        Assert.areEqual('NOT_RECEIVED', classify('I ordered a couch three weeks ago and it never arrived'));
        Assert.areEqual('NOT_AS_DESCRIBED', classify('The laptop came broken and the seller refuses to take it back'));
        Assert.areEqual('DUPLICATE', classify('I was charged twice for the same dinner'));
        Assert.areEqual('CANCELLED_RECURRING', classify('I cancelled my gym membership in August but they keep charging me'));
        Assert.areEqual('INCORRECT_AMOUNT', classify('The restaurant changed the tip, I was overcharged by $20'));
        Assert.areEqual('CREDIT_NOT_PROCESSED', classify('I returned the shoes a month ago and still no refund'));
        Assert.areEqual('ATM_CASH', classify('The ATM did not give me the cash but my account was debited'));
    }

    @IsTest
    static void prefersSpecificReasonWhenTwoMatch() {
        DisputeClassifier.Result r = DisputeClassifier.classify('I never received my refund from the airline', 'Debit');
        Assert.areEqual('CREDIT_NOT_PROCESSED', r.code);
        Assert.isFalse(r.alsoMatched.isEmpty(), 'Not received also matched');
        Assert.isTrue(r.confidence < 85);
    }

    @IsTest
    static void atmReasonIsDebitOnly() {
        DisputeClassifier.Result r = DisputeClassifier.classify('The ATM did not give me the cash', 'Credit');
        Assert.areNotEqual('ATM_CASH', r.code);
    }

    @IsTest
    static void unclearTextIsOther() {
        DisputeClassifier.Result r = DisputeClassifier.classify('Can you tell me my current balance', 'Debit');
        Assert.areEqual(DisputeRules.OTHER_CODE, r.code);
        Assert.areEqual(0, r.confidence);
        Assert.areEqual(DisputeRules.OTHER_CODE, DisputeClassifier.classify(null, 'Debit').code);
    }

    @IsTest
    static void confidenceRisesWithMoreMatches() {
        Assert.areEqual(75, DisputeClassifier.classify('It never arrived', 'Debit').confidence);
        Assert.areEqual(90, DisputeClassifier.classify('This is fraud, I did not authorize it', 'Debit').confidence);
    }

    @IsTest
    static void skipsInvalidPatterns() {
        Assert.isNull(DisputeRules.newReason('BAD', 'Bad', 10, 'A; B', 120, false, new List<String>{ '([unclosed' }));
        DisputeRules.Reason ok = DisputeRules.newReason('OK', 'Ok', 10, 'A; B', 120, false, new List<String>{ '([unclosed', 'widget' });
        Assert.areEqual(1, ok.patterns.size());
        Assert.areEqual(2, ok.requiredEvidence.size());
    }

    @IsTest
    static void usesOverrides() {
        DisputeRules.reasonOverride = new List<DisputeRules.Reason>{
            DisputeRules.newReason('CUSTOM', 'Custom reason', 10, 'Proof', 60, false, new List<String>{ '\\bwidget\\b' })
        };
        DisputeClassifier.Result r = DisputeClassifier.classify('The widget thing', 'Debit');
        Assert.areEqual('CUSTOM', r.code);
        Assert.areEqual(60, r.networkFilingDays);
        Assert.areEqual('Custom reason', DisputeRules.find('CUSTOM').label);
    }
}
