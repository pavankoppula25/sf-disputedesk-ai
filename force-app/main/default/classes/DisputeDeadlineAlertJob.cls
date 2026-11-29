/**
 * Nightly job that sends Salesforce notifications for dispute deadlines that are close or overdue.
 * Owners get an alert when a deadline is within the Alert Business Days setting (default 2).
 * Overdue deadlines are also sent to the owner's manager.
 *
 * Runs without sharing because it must check every open dispute, not only those the scheduling user can see.
 * It sends notifications only; it never changes dispute records.
 *
 * Schedule on weekdays at 7am:  DisputeDeadlineAlertJob.scheduleWeekdays();
 */
public without sharing class DisputeDeadlineAlertJob implements Schedulable {
    public static final String JOB_NAME = 'DisputeDesk AI deadline alerts';
    public static final String NOTIFICATION_TYPE = 'DisputeDesk_Deadline';

    public class Alert {
        public Id disputeId;
        public String title;
        public String body;
        public Set<String> recipients = new Set<String>();
        public Boolean overdue;
    }

    @TestVisible
    private static List<Alert> sent = new List<Alert>();

    public static Id scheduleWeekdays() {
        return System.schedule(JOB_NAME, '0 0 7 ? * MON-FRI', new DisputeDeadlineAlertJob());
    }

    public void execute(SchedulableContext context) {
        run();
    }

    public static List<Alert> run() {
        List<Alert> alerts = buildAlerts(Date.today(), DisputeRules.settings().alertBusinessDays);
        List<CustomNotificationType> types = [SELECT Id FROM CustomNotificationType WHERE DeveloperName = :NOTIFICATION_TYPE LIMIT 1];
        if (types.isEmpty()) {
            System.debug(LoggingLevel.WARN, 'DisputeDesk AI: notification type ' + NOTIFICATION_TYPE + ' is not deployed.');
            return alerts;
        }
        for (Alert a : alerts) {
            Messaging.CustomNotification n = new Messaging.CustomNotification();
            n.setNotificationTypeId(types[0].Id);
            n.setTitle(a.title.abbreviate(250));
            n.setBody(a.body.abbreviate(750));
            n.setTargetId(a.disputeId);
            try {
                n.send(a.recipients);
                sent.add(a);
            } catch (Exception e) {
                System.debug(LoggingLevel.ERROR, 'DisputeDesk AI: could not send alert for ' + a.disputeId + ': ' + e.getMessage());
            }
        }
        return alerts;
    }

    /** Works out which disputes need an alert today, without sending anything. */
    public static List<Alert> buildAlerts(Date today, Integer alertBusinessDays) {
        // Calendar-day window wide enough to cover the business-day threshold over weekends and holidays.
        Date horizon = today.addDays(alertBusinessDays * 2 + 7);
        List<Dispute__c> due = [
            SELECT Id, Name, OwnerId, Account__r.Name, Amount__c, Next_Deadline__c, Next_Deadline_Type__c
            FROM Dispute__c
            WHERE Next_Deadline__c != null AND Next_Deadline__c <= :horizon
            ORDER BY Next_Deadline__c
            LIMIT 500
        ];
        Set<Id> ownerIds = new Set<Id>();
        for (Dispute__c d : due) {
            ownerIds.add(d.OwnerId);
        }
        Map<Id, User> owners = new Map<Id, User>([SELECT Id, ManagerId FROM User WHERE Id IN :ownerIds]);

        List<Alert> alerts = new List<Alert>();
        for (Dispute__c d : due) {
            Integer left = DisputeCalendar.businessDaysUntil(today, d.Next_Deadline__c);
            Boolean overdue = d.Next_Deadline__c < today;
            if (!overdue && left > alertBusinessDays) {
                continue;
            }
            Alert a = new Alert();
            a.disputeId = d.Id;
            a.overdue = overdue;
            String when = overdue ? 'OVERDUE' : (left == 0 ? 'Due today' : 'Due in ' + left + ' business day' + (left == 1 ? '' : 's'));
            a.title = d.Name + ': ' + when + ', ' + d.Next_Deadline_Type__c;
            a.body = 'Deadline ' + d.Next_Deadline__c.format() +
                (d.Account__r == null ? '' : ' | ' + d.Account__r.Name) +
                (d.Amount__c == null ? '' : ' | $' + String.valueOf(d.Amount__c.setScale(2)));
            a.recipients.add(String.valueOf(d.OwnerId));
            User owner = owners.get(d.OwnerId);
            if (overdue && owner != null && owner.ManagerId != null) {
                a.recipients.add(String.valueOf(owner.ManagerId));
            }
            alerts.add(a);
        }
        return alerts;
    }
}
