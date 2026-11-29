@IsTest
private class DisputeActionsTest {
    @TestSetup
    static void setup() {
        insert new List<Account>{ new Account(Name = 'Customer A'), new Account(Name = 'Customer B') };
    }

    private static Id accountId(String name) {
        return [SELECT Id FROM Account WHERE Name = :name].Id;
    }

    @IsTest
    static void opensDebitDispute() {
        DisputeOpenAction.Request r = new DisputeOpenAction.Request();
        r.accountId = accountId('Customer A');
        r.statement = 'I ordered a couch three weeks ago and it never arrived';
        r.merchant = 'Comfy Couches';
        r.amount = 899;
        r.transactionDate = Date.today().addDays(-21);
        r.cardType = 'Debit';
        r.cardLast4 = '**** 4417';

        DisputeOpenAction.Response res = DisputeOpenAction.open(new List<DisputeOpenAction.Request>{ r })[0];
        Assert.isTrue(res.disputeNumber.startsWith('DD-'), res.disputeNumber);
        Assert.areEqual('Goods or services not received', res.reason);
        Assert.isTrue(res.customerMessage.contains(res.disputeNumber));
        Assert.isTrue(res.customerMessage.contains('please send'));

        Dispute__c d = [SELECT Card_Last4__c, Channel__c FROM Dispute__c WHERE Id = :res.disputeId];
        Assert.areEqual('4417', d.Card_Last4__c);
        Assert.areEqual('Agentforce', d.Channel__c);
    }

    @IsTest
    static void opensCreditDispute() {
        DisputeOpenAction.Request r = new DisputeOpenAction.Request();
        r.accountId = accountId('Customer A');
        r.statement = 'I was charged twice for the same dinner';
        r.cardType = 'Credit';
        DisputeOpenAction.Response res = DisputeOpenAction.open(new List<DisputeOpenAction.Request>{ r })[0];
        Assert.isTrue(res.customerMessage.contains('in writing'));
    }

    @IsTest
    static void classifiesWithoutCreatingRecord() {
        DisputeClassifyAction.Request r = new DisputeClassifyAction.Request();
        r.statement = 'I cancelled my gym membership but they keep charging me';
        r.cardType = 'Debit';
        DisputeClassifyAction.Response res = DisputeClassifyAction.classify(new List<DisputeClassifyAction.Request>{ r })[0];
        Assert.areEqual('CANCELLED_RECURRING', res.reasonCode);
        Assert.isTrue(res.confidence > 0);
        Assert.isTrue(res.evidenceNeeded.contains('Cancellation date'));
        Assert.areEqual(0, [SELECT COUNT() FROM Dispute__c]);
    }

    @IsTest
    static void statusOnlyForOwningCustomer() {
        Dispute__c d = new Dispute__c(Account__c = accountId('Customer A'), Customer_Statement__c = 'It never arrived');
        insert d;
        String num = [SELECT Name FROM Dispute__c WHERE Id = :d.Id].Name;

        DisputeStatusAction.Request mine = new DisputeStatusAction.Request();
        mine.disputeNumber = num.toLowerCase();
        mine.accountId = accountId('Customer A');
        DisputeStatusAction.Request theirs = new DisputeStatusAction.Request();
        theirs.disputeNumber = num;
        theirs.accountId = accountId('Customer B');

        List<DisputeStatusAction.Response> res = DisputeStatusAction.status(new List<DisputeStatusAction.Request>{ mine, theirs });
        Assert.isTrue(res[0].found);
        Assert.areEqual('Evidence Needed', res[0].status);
        Assert.isTrue(res[0].customerMessage.contains('waiting on information'));
        Assert.isFalse(res[1].found, 'Another customer must not see this dispute');
        Assert.isNull(res[1].status);
    }

    @IsTest
    static void statusMessagesForEachStage() {
        Dispute__c d = new Dispute__c(Account__c = accountId('Customer A'), Customer_Statement__c = 'It never arrived');
        insert d;
        String num = [SELECT Name FROM Dispute__c WHERE Id = :d.Id].Name;
        Map<String, String> expected = new Map<String, String>{
            'Under Investigation' => 'investigating',
            'Provisional Credit Issued' => 'provisionally credited',
            'Filed with Network' => 'card network',
            'Resolved - Customer Favor' => 'in your favor',
            'Resolved - Merchant Favor' => 'written explanation',
            'Withdrawn' => 'withdrawn'
        };
        for (String status : expected.keySet()) {
            d.Status__c = status;
            update d;
            DisputeStatusAction.Request r = new DisputeStatusAction.Request();
            r.disputeNumber = num;
            r.accountId = accountId('Customer A');
            String msg = DisputeStatusAction.status(new List<DisputeStatusAction.Request>{ r })[0].customerMessage;
            Assert.isTrue(msg.contains(expected.get(status)), status + ': ' + msg);
        }
    }
}
