// DisputeDesk AI demo data. Run in a Developer org or sandbox only:
//   sf apex run --file scripts/apex/demo-data.apex --target-org my-org
// Creates two demo customers and nine disputes at different stages, so the queue shows
// overdue, due-soon, high-risk and waiting-on-evidence work. Safe to run again: it deletes
// the previous demo records first.

List<Account> old = [SELECT Id FROM Account WHERE Name LIKE 'DisputeDesk Demo - %'];
delete [SELECT Id FROM Dispute__c WHERE Account__c IN :old];
delete old;

Account jordan = new Account(Name = 'DisputeDesk Demo - Jordan Rivera');
Account priya = new Account(Name = 'DisputeDesk Demo - Priya Shah');
insert new List<Account>{ jordan, priya };

Date today = Date.today();
List<Dispute__c> disputes = new List<Dispute__c>{
    // Fraud on a debit card, reported 12 business days ago: the Reg E decision is overdue.
    new Dispute__c(
        Account__c = jordan.Id, Channel__c = 'Phone', Card_Type__c = 'Debit', Card_Last4__c = '4417',
        Merchant__c = 'ELECTROSHOP ONLINE', Amount__c = 649.00,
        Transaction_Date__c = today.addDays(-25), Statement_Date__c = today.addDays(-20),
        Received_Date__c = today.addDays(-17),
        Customer_Statement__c = 'I don\'t recognize this charge. I never made this purchase and my card 4111 1111 1111 1111 is still in my wallet.'
    ),
    // Duplicate charge, reported a week ago: due soon.
    new Dispute__c(
        Account__c = jordan.Id, Channel__c = 'Agentforce', Card_Type__c = 'Debit', Card_Last4__c = '4417',
        Merchant__c = 'BLUE PLATE DINER', Amount__c = 86.40,
        Transaction_Date__c = today.addDays(-12), Statement_Date__c = today.addDays(-9), Received_Date__c = today.addDays(-9),
        Customer_Statement__c = 'I was charged twice for the same dinner.'
    ),
    // Gym subscription on a credit card: Reg Z acknowledgment.
    new Dispute__c(
        Account__c = priya.Id, Channel__c = 'Web', Card_Type__c = 'Credit', Card_Last4__c = '0092',
        Merchant__c = 'IRONWORKS GYM', Amount__c = 59.99, Billing_Cycle_Close_Day__c = 15,
        Transaction_Date__c = today.addDays(-30), Statement_Date__c = today.addDays(-20), Received_Date__c = today.addDays(-26),
        Customer_Statement__c = 'I cancelled my gym membership in August but they keep charging me every month.'
    ),
    // High risk: card-present fraud claim, family member mentioned, high amount, late notice.
    new Dispute__c(
        Account__c = priya.Id, Channel__c = 'Branch', Card_Type__c = 'Debit', Card_Last4__c = '7731', Card_Present__c = true,
        Merchant__c = 'GAMEZONE MEGASTORE', Amount__c = 1899.00,
        Transaction_Date__c = today.addDays(-95), Statement_Date__c = today.addDays(-90), Received_Date__c = today.addDays(-2),
        Customer_Statement__c = 'This is fraud. Maybe my son used the card, I did not authorize it.'
    ),
    // Package never arrived: all evidence collected, so it moves to Under Investigation.
    new Dispute__c(
        Account__c = jordan.Id, Channel__c = 'Agentforce', Card_Type__c = 'Credit', Card_Last4__c = '5512',
        Merchant__c = 'COMFY COUCHES', Amount__c = 899.00, Acknowledged__c = true,
        Transaction_Date__c = today.addDays(-40), Statement_Date__c = today.addDays(-30), Received_Date__c = today.addDays(-14),
        Customer_Statement__c = 'I ordered a couch six weeks ago and it never arrived. The seller stopped answering.',
        Evidence_Provided__c = 'Expected delivery or service date\nProof the customer contacted the merchant\nOrder confirmation or receipt'
    ),
    // Refund not processed.
    new Dispute__c(
        Account__c = priya.Id, Channel__c = 'Email', Card_Type__c = 'Debit', Card_Last4__c = '7731',
        Merchant__c = 'TRAILHEAD OUTFITTERS', Amount__c = 129.95,
        Transaction_Date__c = today.addDays(-35), Statement_Date__c = today.addDays(-28), Received_Date__c = today.addDays(-1),
        Customer_Statement__c = 'I returned the boots a month ago and still no refund.'
    ),
    // Lost wallet: provisional credit issued today, so the 2-business-day notice deadline is open.
    new Dispute__c(
        Account__c = jordan.Id, Channel__c = 'Phone', Card_Type__c = 'Debit', Card_Last4__c = '4417',
        Lost_Or_Stolen__c = true, Loss_Learned_Date__c = today.addDays(-6),
        Merchant__c = 'NIGHTOWL TAXI', Amount__c = 212.50, Status__c = 'Provisional Credit Issued',
        Transaction_Date__c = today.addDays(-5), Statement_Date__c = today.addDays(-2), Received_Date__c = today.addDays(-3),
        Customer_Statement__c = 'My wallet was stolen on Friday and someone used my card for taxi rides. I did not make these charges.'
    ),
    // Resolved for the merchant today: the results letter is due within 3 business days.
    new Dispute__c(
        Account__c = priya.Id, Channel__c = 'Phone', Card_Type__c = 'Debit', Card_Last4__c = '7731',
        Merchant__c = 'SUNSET RESORTS', Amount__c = 340.00, Status__c = 'Resolved - Merchant Favor',
        Provisional_Credit_Date__c = today.addDays(-28), Provisional_Notice_Sent__c = true,
        Transaction_Date__c = today.addDays(-50), Statement_Date__c = today.addDays(-40), Received_Date__c = today.addDays(-35),
        Customer_Statement__c = 'The hotel charged a different amount than the price I booked, I was overcharged.'
    ),
    // ATM cash not dispensed.
    new Dispute__c(
        Account__c = jordan.Id, Channel__c = 'Phone', Card_Type__c = 'Debit', Card_Last4__c = '4417', Point_Of_Sale__c = false,
        Merchant__c = 'ATM 5TH AND MAIN', Amount__c = 200.00,
        Transaction_Date__c = today.addDays(-3), Statement_Date__c = null, Received_Date__c = today,
        Customer_Statement__c = 'The ATM did not give me the cash but my account was debited $200.'
    )
};
insert disputes;

for (Dispute__c d : [SELECT Name, Account__r.Name, Reason_Label__c, Status__c, Next_Deadline__c, Risk_Level__c FROM Dispute__c WHERE Id IN :disputes ORDER BY Next_Deadline__c]) {
    System.debug(d.Name + ' | ' + d.Account__r.Name + ' | ' + d.Reason_Label__c + ' | ' + d.Status__c + ' | next ' + d.Next_Deadline__c + ' | risk ' + d.Risk_Level__c);
}
