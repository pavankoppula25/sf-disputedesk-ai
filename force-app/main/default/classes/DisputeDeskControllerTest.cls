@IsTest
private class DisputeDeskControllerTest {
    @TestSetup
    static void setup() {
        Account a = new Account(Name = 'Jordan Rivera');
        insert a;
        insert new List<Dispute__c>{
            new Dispute__c(Account__c = a.Id, Customer_Statement__c = 'I was charged twice for the same dinner', Amount__c = 45),
            new Dispute__c(
                Account__c = a.Id,
                Customer_Statement__c = 'This is fraud, my son used the card',
                Card_Present__c = true,
                Amount__c = 5000,
                Statement_Date__c = Date.today().addDays(-80)
            ),
            new Dispute__c(Account__c = a.Id, Customer_Statement__c = 'It never arrived', Status__c = 'Withdrawn')
        };
    }

    @IsTest
    static void buildsInsight() {
        Dispute__c d = [SELECT Id FROM Dispute__c WHERE Amount__c = 45];
        DisputeDeskController.Insight i = DisputeDeskController.getInsight(d.Id);
        Assert.areEqual('Duplicate charge', i.reason);
        Assert.areEqual(DisputeDeadlines.REG_E, i.regulation);
        Assert.isFalse(i.deadlines.isEmpty());
        Assert.isFalse(i.evidence.isEmpty());
        Assert.isFalse(i.evidence[0].provided);
        Assert.isTrue(String.isNotBlank(i.notes));
    }

    @IsTest
    static void savesEvidenceAndReanalyzes() {
        Dispute__c d = [SELECT Id FROM Dispute__c WHERE Amount__c = 45];
        DisputeDeskController.Insight before = DisputeDeskController.getInsight(d.Id);
        List<String> all = new List<String>();
        for (DisputeDeskController.EvidenceItem e : before.evidence) {
            all.add(e.label);
        }
        DisputeDeskController.saveEvidence(d.Id, all);
        Assert.areEqual('Under Investigation', [SELECT Status__c FROM Dispute__c WHERE Id = :d.Id].Status__c);

        update new Dispute__c(Id = d.Id, Reason_Code__c = 'FRAUD');
        DisputeDeskController.reanalyze(d.Id);
        Assert.areEqual('DUPLICATE', [SELECT Reason_Code__c FROM Dispute__c WHERE Id = :d.Id].Reason_Code__c);
    }

    @IsTest
    static void queueListsOpenDisputes() {
        DisputeDeskController.QueueSummary all = DisputeDeskController.queue('all');
        Assert.areEqual(2, all.openCount, 'Withdrawn dispute is excluded');
        Assert.areEqual(2, all.rows.size());
        Assert.areEqual(1, all.highRisk);
        Assert.areEqual(2, all.evidenceNeeded);
        Assert.areEqual(1, DisputeDeskController.queue('high').rows.size());
        Assert.areEqual(2, DisputeDeskController.queue('evidence').rows.size());
        Assert.areEqual(0, DisputeDeskController.queue('overdue').rows.size());
        Assert.isNotNull(DisputeDeskController.queue('soon'));
        Assert.isTrue(all.rows[0].recordUrl.startsWith('/'));
        Assert.areEqual('Jordan Rivera', all.rows[0].customer);
    }

    @IsTest
    static void urgencyStates() {
        Assert.areEqual('ok', DisputeDeskController.urgency(null, null));
        Assert.areEqual('overdue', DisputeDeskController.urgency(Date.today().addDays(-1), -1));
        Assert.areEqual('soon', DisputeDeskController.urgency(Date.today().addDays(2), 2));
        Assert.areEqual('ok', DisputeDeskController.urgency(Date.today().addDays(30), 20));
    }

    @IsTest
    static void unknownDisputeThrows() {
        Dispute__c d = [SELECT Id FROM Dispute__c LIMIT 1];
        Id missing = d.Id;
        delete d;
        try {
            DisputeDeskController.getInsight(missing);
            Assert.fail('Expected an exception');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e);
        }
    }
}
