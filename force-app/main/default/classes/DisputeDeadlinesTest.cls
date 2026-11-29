@IsTest
private class DisputeDeadlinesTest {
    @IsTest
    static void regulationEDefaultsForPointOfSaleDebit() {
        DisputeCalendar.holidayOverride = new Set<Date>();
        Dispute__c d = new Dispute__c(
            Card_Type__c = 'Debit',
            Point_Of_Sale__c = true,
            Received_Date__c = Date.newInstance(2026, 12, 4), // Friday
            Statement_Date__c = Date.newInstance(2026, 11, 30),
            Transaction_Date__c = Date.newInstance(2026, 11, 20)
        );
        DisputeDeadlines.Result r = DisputeDeadlines.calculate(d, 120, 60);
        Assert.areEqual(DisputeDeadlines.REG_E, r.regulation);
        Assert.isTrue(r.noticeTimely);
        Assert.areEqual(Date.newInstance(2026, 12, 18), r.provisionalCreditBy, '10 business days');
        Assert.areEqual(Date.newInstance(2026, 12, 4).addDays(90), r.resolveBy, 'POS debit gets 90 days');
        Assert.areEqual(Date.newInstance(2026, 11, 20).addDays(120), r.networkDeadline);
        Assert.isNull(r.acknowledgeBy);
    }

    @IsTest
    static void regulationEStandardAndNewAccount() {
        DisputeCalendar.holidayOverride = new Set<Date>();
        Date received = Date.newInstance(2026, 12, 4);
        Dispute__c standard = new Dispute__c(Card_Type__c = 'Debit', Point_Of_Sale__c = false, Received_Date__c = received);
        Assert.areEqual(received.addDays(45), DisputeDeadlines.calculate(standard, null, 60).resolveBy);

        Dispute__c newAccount = new Dispute__c(Card_Type__c = 'Debit', Point_Of_Sale__c = false, New_Account__c = true, Received_Date__c = received);
        DisputeDeadlines.Result r = DisputeDeadlines.calculate(newAccount, null, 60);
        Assert.areEqual(DisputeCalendar.addBusinessDays(received, 20), r.provisionalCreditBy, '20 business days');
        Assert.areEqual(received.addDays(90), r.resolveBy);

        Dispute__c foreign = new Dispute__c(Card_Type__c = 'Debit', Point_Of_Sale__c = false, Foreign_Transaction__c = true, Received_Date__c = received);
        Assert.areEqual(received.addDays(90), DisputeDeadlines.calculate(foreign, null, 60).resolveBy);
    }

    @IsTest
    static void lateNoticeIsFlagged() {
        Dispute__c d = new Dispute__c(
            Card_Type__c = 'Debit',
            Received_Date__c = Date.newInstance(2026, 12, 4),
            Statement_Date__c = Date.newInstance(2026, 9, 1)
        );
        Assert.isFalse(DisputeDeadlines.calculate(d, 120, 60).noticeTimely);
    }

    @IsTest
    static void regulationZWithoutCycleUsesNinetyDays() {
        Date received = Date.newInstance(2026, 12, 4);
        Dispute__c d = new Dispute__c(Card_Type__c = 'Credit', Received_Date__c = received);
        DisputeDeadlines.Result r = DisputeDeadlines.calculate(d, 120, 60);
        Assert.areEqual(DisputeDeadlines.REG_Z, r.regulation);
        Assert.areEqual(received.addDays(30), r.acknowledgeBy);
        Assert.areEqual(received.addDays(90), r.resolveBy);
        Assert.isNull(r.provisionalCreditBy);
    }

    @IsTest
    static void regulationZTwoCompleteCycles() {
        // Notice on Dec 4, cycle closes on the 15th: current cycle ends Dec 15,
        // then two complete cycles end Jan 15 and Feb 15.
        Assert.areEqual(Date.newInstance(2027, 2, 15), DisputeDeadlines.regZResolveBy(Date.newInstance(2026, 12, 4), 15));
        // Notice on Dec 20, after the Dec 15 close: current cycle ends Jan 15, then Feb 15 and Mar 15.
        Date received = Date.newInstance(2026, 12, 20);
        Assert.areEqual(Date.newInstance(2027, 3, 15), DisputeDeadlines.regZResolveBy(received, 15));
        // Notice on Nov 16: cycles end Dec 15, Jan 15 and Feb 15, but Feb 15 is past 90 days, so the cap applies.
        Date late = Date.newInstance(2026, 11, 16);
        Assert.areEqual(late.addDays(90), DisputeDeadlines.regZResolveBy(late, 15));
        // Close day 31 in a short month uses the last day of the month.
        Assert.areEqual(Date.newInstance(2027, 3, 31), DisputeDeadlines.regZResolveBy(Date.newInstance(2027, 1, 5), 31));
        Assert.areEqual(received.addDays(90), DisputeDeadlines.regZResolveBy(received, 0));
    }
}
