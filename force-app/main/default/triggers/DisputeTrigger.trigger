trigger DisputeTrigger on Dispute__c(before insert, before update) {
    DisputeService.beforeSave(Trigger.new, (Map<Id, Dispute__c>) Trigger.oldMap);
}
