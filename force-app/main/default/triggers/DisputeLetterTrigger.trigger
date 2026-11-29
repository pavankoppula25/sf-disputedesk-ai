trigger DisputeLetterTrigger on Dispute_Letter__c(before insert, before update, after insert, after update) {
    if (Trigger.isBefore) {
        DisputeLetters.beforeSave(Trigger.new);
    } else {
        DisputeLetters.afterSave(Trigger.new, (Map<Id, Dispute_Letter__c>) Trigger.oldMap);
    }
}
