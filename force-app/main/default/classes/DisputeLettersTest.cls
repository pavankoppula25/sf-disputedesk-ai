@IsTest
private class DisputeLettersTest {
    @TestSetup
    static void setup() {
        insert new Account(Name = 'Letter Customer');
    }

    private static Dispute__c newDispute(String cardType) {
        Dispute__c d = new Dispute__c(
            Account__c = [SELECT Id FROM Account LIMIT 1].Id,
            Card_Type__c = cardType,
            Card_Last4__c = '4417',
            Merchant__c = 'BLUE PLATE DINER',
            Amount__c = 86.40,
            Transaction_Date__c = Date.today().addDays(-5),
            Customer_Statement__c = 'I was charged twice for the same dinner'
        );
        insert d;
        return d;
    }

    private static Dispute__c reload(Id id) {
        return [
            SELECT Name, Status__c, Acknowledged__c, Provisional_Credit_Date__c, Provisional_Notice_By__c, Provisional_Notice_Sent__c,
                Resolution_Date__c, Results_Notice_By__c, Results_Notice_Sent__c, Next_Deadline__c, Next_Deadline_Type__c,
                Card_Type__c, Missing_Evidence__c
            FROM Dispute__c
            WHERE Id = :id
        ];
    }

    private static Dispute_Letter__c draft(Id disputeId, String type) {
        Dispute_Letter__c l = new Dispute_Letter__c(Dispute__c = disputeId, Letter_Type__c = type);
        insert l;
        return [SELECT Id, Body__c, Status__c FROM Dispute_Letter__c WHERE Id = :l.Id];
    }

    @IsTest
    static void acknowledgmentMarksDisputeAcknowledged() {
        Dispute__c d = newDispute('Credit');
        Assert.isTrue(DisputeLetters.suggested(reload(d.Id)).contains(DisputeLetters.ACKNOWLEDGMENT));
        Dispute_Letter__c l = draft(d.Id, DisputeLetters.ACKNOWLEDGMENT);
        Assert.areEqual('Draft', l.Status__c);
        Assert.isTrue(l.Body__c.contains(reload(d.Id).Name));
        Assert.isTrue(l.Body__c.contains('do not have to pay the disputed amount'));
        Assert.isTrue(l.Body__c.contains('Sample Community Bank') || l.Body__c.contains('Your bank'));

        l.Status__c = 'Sent';
        update l;
        Assert.areEqual(Date.today(), [SELECT Sent_On__c FROM Dispute_Letter__c WHERE Id = :l.Id].Sent_On__c);
        Dispute__c after = reload(d.Id);
        Assert.isTrue(after.Acknowledged__c);
        Assert.areNotEqual('Send written acknowledgment (Reg Z)', after.Next_Deadline_Type__c);
    }

    @IsTest
    static void provisionalCreditNoticeFlow() {
        Dispute__c d = newDispute('Debit');
        update new Dispute__c(Id = d.Id, Status__c = DisputeService.PROVISIONAL_CREDIT_STATUS);
        Dispute__c after = reload(d.Id);
        Assert.areEqual(Date.today(), after.Provisional_Credit_Date__c);
        Assert.areEqual(DisputeCalendar.addBusinessDays(Date.today(), 2), after.Provisional_Notice_By__c);
        Assert.areEqual('Send provisional credit notice (Reg E)', after.Next_Deadline_Type__c);

        Dispute_Letter__c l = draft(d.Id, DisputeLetters.PROVISIONAL_CREDIT);
        Assert.isTrue(l.Body__c.contains('provisionally credited $86.40'));
        l.Status__c = 'Sent';
        update l;
        Assert.isTrue(reload(d.Id).Provisional_Notice_Sent__c);
        Assert.areNotEqual('Send provisional credit notice (Reg E)', reload(d.Id).Next_Deadline_Type__c);
    }

    @IsTest
    static void resultsLetterNeedsPlaceholdersRemoved() {
        Dispute__c d = newDispute('Debit');
        update new Dispute__c(Id = d.Id, Status__c = DisputeService.PROVISIONAL_CREDIT_STATUS);
        update new Dispute__c(Id = d.Id, Provisional_Notice_Sent__c = true);
        update new Dispute__c(Id = d.Id, Status__c = 'Resolved - Merchant Favor');
        Dispute__c resolved = reload(d.Id);
        Assert.areEqual(Date.today(), resolved.Resolution_Date__c);
        Assert.areEqual(DisputeCalendar.addBusinessDays(Date.today(), 3), resolved.Results_Notice_By__c);
        Assert.isTrue(DisputeLetters.suggested(resolved).contains(DisputeLetters.NO_ERROR));

        Dispute_Letter__c l = draft(d.Id, DisputeLetters.NO_ERROR);
        Assert.isTrue(l.Body__c.contains('copies of the documents we relied on'));
        Assert.isTrue(l.Body__c.contains('five business days'));
        l.Status__c = 'Sent';
        try {
            update l;
            Assert.fail('Placeholders must block sending');
        } catch (DmlException e) {
            Assert.isTrue(e.getMessage().contains('Investigator'));
        }

        List<String> kept = new List<String>();
        for (String line : l.Body__c.split('\n')) {
            kept.add(line.contains(DisputeLetters.PLACEHOLDER) ? 'We compared your receipt with the merchant records.' : line);
        }
        l.Body__c = String.join(kept, '\n');
        update l;
        Dispute__c done = reload(d.Id);
        Assert.isTrue(done.Results_Notice_Sent__c);
        Assert.isNull(done.Next_Deadline__c, 'Nothing left to do');
        Assert.areEqual(0, DisputeDeskController.queue('all').rows.size(), 'Finished dispute leaves the queue');
    }

    @IsTest
    static void otherLetterTypes() {
        Dispute__c d = newDispute('Credit');
        Assert.isTrue(draft(d.Id, DisputeLetters.EVIDENCE_REQUEST).Body__c.contains('Details of both charges'));
        Assert.isTrue(draft(d.Id, DisputeLetters.ERROR_FOUND).Body__c.contains('now final'));
        Assert.isTrue(draft(d.Id, DisputeLetters.NO_ERROR).Body__c.contains('amount now due'));
        update new Dispute__c(Id = d.Id, Status__c = 'Resolved - Customer Favor');
        Assert.isTrue(DisputeLetters.suggested(reload(d.Id)).contains(DisputeLetters.ERROR_FOUND));
    }

    @IsTest
    static void letterTypeIsRequired() {
        Dispute__c d = newDispute('Debit');
        try {
            insert new Dispute_Letter__c(Dispute__c = d.Id);
            Assert.fail('Expected an error');
        } catch (DmlException e) {
            Assert.isTrue(e.getMessage().contains('letter type'));
        }
    }

    @IsTest
    static void controllerCreatesAndSendsLetters() {
        Dispute__c d = newDispute('Credit');
        Id letterId = DisputeDeskController.createLetter(d.Id, DisputeLetters.ACKNOWLEDGMENT);
        DisputeDeskController.Insight i = DisputeDeskController.getInsight(d.Id);
        Assert.areEqual(1, i.letters.size());
        Assert.isFalse(i.letters[0].hasPlaceholders);
        Assert.areEqual(5, i.letterTypes.size());
        DisputeDeskController.saveLetter(letterId, i.letters[0].body + '\nEdited.', true);
        Assert.isTrue(reload(d.Id).Acknowledged__c);

        Id noError = DisputeDeskController.createLetter(d.Id, DisputeLetters.NO_ERROR);
        try {
            DisputeDeskController.saveLetter(noError, [SELECT Body__c FROM Dispute_Letter__c WHERE Id = :noError].Body__c, true);
            Assert.fail('Expected an error');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }
}
