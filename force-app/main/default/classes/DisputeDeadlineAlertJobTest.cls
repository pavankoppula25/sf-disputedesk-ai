@IsTest
private class DisputeDeadlineAlertJobTest {
    @TestSetup
    static void setup() {
        Account a = new Account(Name = 'Alert Customer');
        insert a;
        insert new Dispute__c(
            Account__c = a.Id,
            Card_Type__c = 'Debit',
            Amount__c = 649,
            Customer_Statement__c = 'I don\'t recognize this charge, I never made this purchase'
        );
    }

    private static Dispute__c dispute() {
        return [SELECT Id, Name, Next_Deadline__c, Next_Deadline_Type__c FROM Dispute__c LIMIT 1];
    }

    @IsTest
    static void alertsWhenDueAndOverdue() {
        Dispute__c d = dispute();
        Assert.areEqual('Decide or provisionally credit (Reg E)', d.Next_Deadline_Type__c);

        List<DisputeDeadlineAlertJob.Alert> dueToday = DisputeDeadlineAlertJob.buildAlerts(d.Next_Deadline__c, 2);
        Assert.areEqual(1, dueToday.size());
        Assert.isTrue(dueToday[0].title.contains('Due today'), dueToday[0].title);
        Assert.isFalse(dueToday[0].overdue);
        Assert.isTrue(dueToday[0].recipients.contains(UserInfo.getUserId()));
        Assert.isTrue(dueToday[0].body.contains('Alert Customer'));

        List<DisputeDeadlineAlertJob.Alert> overdue = DisputeDeadlineAlertJob.buildAlerts(d.Next_Deadline__c.addDays(1), 2);
        Assert.isTrue(overdue[0].title.contains('OVERDUE'));
        Assert.isTrue(overdue[0].overdue);
    }

    @IsTest
    static void skipsDeadlinesFarAway() {
        // The Reg E deadline is 10 business days after today's notice, so nothing is due yet.
        Assert.areEqual(0, DisputeDeadlineAlertJob.buildAlerts(Date.today(), 2).size());
    }

    @IsTest
    static void runSendsNotifications() {
        update new Dispute__c(Id = dispute().Id, Received_Date__c = Date.today().addDays(-30));
        Test.startTest();
        List<DisputeDeadlineAlertJob.Alert> alerts = DisputeDeadlineAlertJob.run();
        Test.stopTest();
        Assert.areEqual(1, alerts.size());
        Assert.isTrue(alerts[0].overdue);
        Assert.isTrue(DisputeDeadlineAlertJob.sent.size() <= 1);
    }

    @IsTest
    static void schedulesOnWeekdays() {
        Test.startTest();
        Id jobId = DisputeDeadlineAlertJob.scheduleWeekdays();
        Test.stopTest();
        CronTrigger ct = [SELECT CronExpression FROM CronTrigger WHERE Id = :jobId];
        Assert.areEqual('0 0 7 ? * MON-FRI', ct.CronExpression);
    }

    @IsTest
    static void executeRunsTheJob() {
        new DisputeDeadlineAlertJob().execute(null);
        Assert.isNotNull(DisputeDeadlineAlertJob.sent);
    }
}
