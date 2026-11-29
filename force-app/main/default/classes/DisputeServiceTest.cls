@IsTest
private class DisputeServiceTest {
    @TestSetup
    static void setup() {
        insert new Account(Name = 'Jordan Rivera');
    }

    private static Account account() {
        return [SELECT Id FROM Account LIMIT 1];
    }

    private static Dispute__c reload(Id id) {
        return [
            SELECT Id, Name, Status__c, Reason_Code__c, Reason_Label__c, Confidence__c, Regulation__c, Notice_Timely__c,
                Provisional_Credit_By__c, Acknowledge_By__c, Resolve_By__c, Network_Deadline__c, Next_Deadline__c,
                Next_Deadline_Type__c, Risk_Score__c, Risk_Level__c, Risk_Signals__c, Required_Evidence__c,
                Missing_Evidence__c, Case_Notes__c, Customer_Statement__c, Received_Date__c, Analyzed_On__c
            FROM Dispute__c
            WHERE Id = :id
        ];
    }

    @IsTest
    static void analyzesOnInsert() {
        Dispute__c d = new Dispute__c(
            Account__c = account().Id,
            Card_Type__c = 'Debit',
            Card_Last4__c = '4417',
            Amount__c = 89.99,
            Merchant__c = 'ELECTROSHOP',
            Transaction_Date__c = Date.today().addDays(-10),
            Statement_Date__c = Date.today().addDays(-5),
            Customer_Statement__c = 'I don\'t recognize this charge, I never made this purchase'
        );
        insert d;
        d = reload(d.Id);
        Assert.areEqual('FRAUD', d.Reason_Code__c);
        Assert.areEqual(DisputeDeadlines.REG_E, d.Regulation__c);
        Assert.areEqual(Date.today(), d.Received_Date__c, 'Received date defaults to today');
        Assert.isTrue(d.Notice_Timely__c);
        Assert.isNotNull(d.Provisional_Credit_By__c);
        Assert.areEqual('Evidence Needed', d.Status__c, 'Fraud needs an affidavit');
        Assert.isTrue(d.Missing_Evidence__c.contains('affidavit'));
        Assert.areEqual(d.Provisional_Credit_By__c, d.Next_Deadline__c, 'The Reg E decision is the first deadline');
        Assert.isTrue(d.Case_Notes__c.contains('Fraud or unauthorized'));
        Assert.isTrue(d.Case_Notes__c.contains('ending 4417'));
        Assert.isNotNull(d.Analyzed_On__c);
    }

    @IsTest
    static void masksCardNumbersAndSsn() {
        Dispute__c d = new Dispute__c(
            Account__c = account().Id,
            Customer_Statement__c = 'My card 4111 1111 1111 1111 was stolen. SSN 123-45-6789. Order 1234567890123 never arrived'
        );
        insert d;
        String text = reload(d.Id).Customer_Statement__c;
        Assert.isFalse(text.contains('4111 1111 1111 1111'), text);
        Assert.isTrue(text.contains('**** 1111'), text);
        Assert.isTrue(text.contains('***-**-6789'), text);
        Assert.isTrue(text.contains('1234567890123'), 'Numbers that fail the Luhn check are kept: ' + text);
    }

    @IsTest
    static void creditCardUsesRegulationZ() {
        Dispute__c d = new Dispute__c(
            Account__c = account().Id,
            Card_Type__c = 'Credit',
            Customer_Statement__c = 'I was charged twice for the same dinner'
        );
        insert d;
        d = reload(d.Id);
        Assert.areEqual(DisputeDeadlines.REG_Z, d.Regulation__c);
        Assert.areEqual(Date.today().addDays(30), d.Acknowledge_By__c);
        Assert.isNull(d.Provisional_Credit_By__c);
        Assert.areEqual('Send written acknowledgment (Reg Z)', d.Next_Deadline_Type__c);

        d.Acknowledged__c = true;
        update d;
        Assert.areNotEqual('Send written acknowledgment (Reg Z)', reload(d.Id).Next_Deadline_Type__c);
    }

    @IsTest
    static void evidenceMovesStatusForward() {
        Dispute__c d = new Dispute__c(Account__c = account().Id, Customer_Statement__c = 'I was charged twice for the same dinner');
        insert d;
        d = reload(d.Id);
        Assert.areEqual('Evidence Needed', d.Status__c);
        d.Evidence_Provided__c = d.Required_Evidence__c;
        update d;
        d = reload(d.Id);
        Assert.areEqual('Under Investigation', d.Status__c);
        Assert.isTrue(String.isBlank(d.Missing_Evidence__c));
        Assert.isTrue(d.Case_Notes__c.contains('all required evidence provided'));
    }

    @IsTest
    static void userCanOverrideReason() {
        Dispute__c d = new Dispute__c(Account__c = account().Id, Customer_Statement__c = 'It never arrived');
        insert d;
        d.Reason_Code__c = 'NOT_AS_DESCRIBED';
        update d;
        d = reload(d.Id);
        Assert.areEqual('NOT_AS_DESCRIBED', d.Reason_Code__c);
        Assert.areEqual(100, d.Confidence__c);

        // Saving again without changing the statement keeps the user's choice.
        d.Amount__c = 10;
        update d;
        Assert.areEqual('NOT_AS_DESCRIBED', reload(d.Id).Reason_Code__c);
    }

    @IsTest
    static void scoresRiskSignals() {
        Id accountId = account().Id;
        List<Dispute__c> earlier = new List<Dispute__c>();
        for (Integer i = 0; i < 4; i++) {
            earlier.add(new Dispute__c(Account__c = accountId, Customer_Statement__c = 'Charged twice'));
        }
        insert earlier;

        Dispute__c d = new Dispute__c(
            Account__c = accountId,
            Amount__c = 2500,
            Card_Present__c = true,
            Statement_Date__c = Date.today().addDays(-90),
            Customer_Statement__c = 'This is fraud, maybe my son used the card'
        );
        insert d;
        d = reload(d.Id);
        Assert.areEqual('High', d.Risk_Level__c);
        Assert.isFalse(d.Notice_Timely__c);
        Assert.isTrue(d.Risk_Signals__c.contains('4 other disputes'), d.Risk_Signals__c);
        Assert.isTrue(d.Risk_Signals__c.contains('card-present'));
        Assert.isTrue(d.Risk_Signals__c.contains('family member'));
        Assert.isTrue(d.Risk_Signals__c.contains('more than 60 days'));
        Assert.areEqual(100, d.Risk_Score__c, 'Score is capped at 100');
    }

    @IsTest
    static void closedDisputesHaveNoDeadline() {
        Dispute__c d = new Dispute__c(Account__c = account().Id, Customer_Statement__c = 'It never arrived');
        insert d;
        d.Status__c = 'Withdrawn';
        update d;
        Assert.isNull(reload(d.Id).Next_Deadline__c);
    }

    @IsTest
    static void deadlinesAreSorted() {
        Dispute__c d = new Dispute__c(
            Status__c = 'Under Investigation',
            Provisional_Credit_By__c = Date.today().addDays(14),
            Network_Deadline__c = Date.today().addDays(3),
            Resolve_By__c = Date.today().addDays(90)
        );
        List<DisputeService.NextDeadline> items = DisputeService.openDeadlines(d);
        Assert.areEqual(3, items.size());
        Assert.areEqual(Date.today().addDays(3), items[0].dueDate);
        Assert.areEqual(Date.today().addDays(90), items[2].dueDate);
    }

    @IsTest
    static void luhnCheck() {
        Assert.isTrue(DisputeTextGuard.luhn('4111111111111111'));
        Assert.isFalse(DisputeTextGuard.luhn('4111111111111112'));
        Assert.isFalse(DisputeTextGuard.luhn('123'));
        Assert.isNull(DisputeTextGuard.mask(null));
    }
}
