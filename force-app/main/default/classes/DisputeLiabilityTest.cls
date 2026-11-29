@IsTest
private class DisputeLiabilityTest {
    private static DisputeRules.Settings settings() {
        return new DisputeRules.Settings();
    }

    private static DisputeLiability.Result calc(Dispute__c d) {
        return DisputeLiability.calculate(d, 'FRAUD', true, settings());
    }

    @IsTest
    static void onlyForUnauthorizedUse() {
        DisputeLiability.Result r = DisputeLiability.calculate(new Dispute__c(Amount__c = 100), 'DUPLICATE', true, settings());
        Assert.isNull(r.maxLiability);
        Assert.isTrue(r.rule.startsWith('Not applicable'));
    }

    @IsTest
    static void creditCardFiftyDollarLimit() {
        Assert.areEqual(30, calc(new Dispute__c(Card_Type__c = 'Credit', Amount__c = 30)).maxLiability);
        DisputeLiability.Result r = calc(new Dispute__c(Card_Type__c = 'Credit', Amount__c = 900));
        Assert.areEqual(50, r.maxLiability);
        Assert.isTrue(r.rule.contains('1026.12(b)'));
    }

    @IsTest
    static void debitLostCardTiers() {
        DisputeCalendar.holidayOverride = new Set<Date>();
        Date learned = Date.newInstance(2026, 12, 4); // Friday; 2 business days later is Tuesday Dec 8

        DisputeLiability.Result quick = calc(new Dispute__c(Card_Type__c = 'Debit', Amount__c = 300, Lost_Or_Stolen__c = true,
            Loss_Learned_Date__c = learned, Received_Date__c = Date.newInstance(2026, 12, 8)));
        Assert.areEqual(50, quick.maxLiability);
        Assert.isTrue(quick.rule.contains('(b)(1)'));

        DisputeLiability.Result earlyTxn = calc(new Dispute__c(Card_Type__c = 'Debit', Amount__c = 300, Lost_Or_Stolen__c = true,
            Loss_Learned_Date__c = learned, Received_Date__c = Date.newInstance(2026, 12, 15), Transaction_Date__c = Date.newInstance(2026, 12, 5)));
        Assert.areEqual(50, earlyTxn.maxLiability);
        Assert.isTrue(earlyTxn.rule.contains('(b)(2)(i)'));

        DisputeLiability.Result late = calc(new Dispute__c(Card_Type__c = 'Debit', Amount__c = 300, Lost_Or_Stolen__c = true,
            Loss_Learned_Date__c = learned, Received_Date__c = Date.newInstance(2026, 12, 15), Transaction_Date__c = Date.newInstance(2026, 12, 10)));
        Assert.areEqual(300, late.maxLiability);
        Assert.isTrue(late.notes[0].contains('only if the bank can show'));

        DisputeLiability.Result capped = calc(new Dispute__c(Card_Type__c = 'Debit', Amount__c = 900, Lost_Or_Stolen__c = true,
            Loss_Learned_Date__c = learned, Received_Date__c = Date.newInstance(2026, 12, 15), Transaction_Date__c = Date.newInstance(2026, 12, 10)));
        Assert.areEqual(500, capped.maxLiability);
    }

    @IsTest
    static void lostCardNeedsLearnedDate() {
        DisputeLiability.Result r = calc(new Dispute__c(Card_Type__c = 'Debit', Amount__c = 100, Lost_Or_Stolen__c = true));
        Assert.isNull(r.maxLiability);
        Assert.isTrue(r.rule.contains('needs the date'));
    }

    @IsTest
    static void cardNotLostIsZero() {
        DisputeLiability.Result r = calc(new Dispute__c(Card_Type__c = 'Debit', Amount__c = 100));
        Assert.areEqual(0, r.maxLiability);
        Assert.isTrue(r.rule.contains('(b)(3)'));
        Assert.isTrue(String.join(r.notes, ' ').contains('Statement date not recorded'));
    }

    @IsTest
    static void addsNotesForLateNoticeExtenuatingAndPolicy() {
        DisputeRules.Settings s = settings();
        s.zeroLiability = true;
        Dispute__c d = new Dispute__c(Card_Type__c = 'Debit', Statement_Date__c = Date.newInstance(2026, 9, 1), Extenuating_Circumstances__c = true);
        String notes = String.join(DisputeLiability.calculate(d, 'FRAUD', false, s).notes, ' ');
        Assert.isTrue(notes.contains('no dollar cap'), notes);
        Assert.isTrue(notes.contains('Extenuating'), notes);
        Assert.isTrue(notes.contains('zero liability'), notes);
        Assert.isTrue(notes.contains('Amount not recorded'), notes);
    }

    @IsTest
    static void storedOnDispute() {
        insert new Account(Name = 'Liability Customer');
        Dispute__c d = new Dispute__c(
            Account__c = [SELECT Id FROM Account LIMIT 1].Id,
            Card_Type__c = 'Credit',
            Amount__c = 400,
            Customer_Statement__c = 'This is fraud, I did not authorize it'
        );
        insert d;
        d = [SELECT Max_Customer_Liability__c, Liability_Rule__c, Case_Notes__c FROM Dispute__c WHERE Id = :d.Id];
        Assert.areEqual(50, d.Max_Customer_Liability__c);
        Assert.isTrue(d.Case_Notes__c.contains('Max customer liability'));
    }
}
