# Connecting DisputeDesk AI to an Agentforce agent

DisputeDesk AI adds three Apex actions to Agent Builder, all under the **DisputeDesk AI** category:

| Action | Use it to | Main outputs |
| --- | --- | --- |
| **Classify Card Dispute** | Work out the dispute reason before opening anything | `reasonCode`, `reason`, `confidence`, `evidenceNeeded` |
| **Open Card Dispute** | Create the dispute for the verified customer | `disputeNumber`, `reason`, `evidenceNeeded`, `customerMessage` |
| **Get Card Dispute Status** | Tell a customer where their dispute stands | `found`, `status`, `customerMessage` |

## 1. Deploy and assign access

```bash
sf project deploy start --source-dir force-app --target-org my-org
sf org assign permset --name DisputeDesk_User --target-org my-org
```

Assign **DisputeDesk AI Runtime** to the agent's user (**Setup → Agentforce Agents → your agent → Agent User**).

## 2. Create a "Card Disputes" topic

**Classification description:**

```text
The customer wants to dispute a card charge, reports a charge they don't recognize, says they were charged twice or the wrong amount, didn't receive what they paid for, cancelled a subscription that still bills them, is waiting for a refund, or asks about an existing dispute.
```

**Instructions:**

```text
Only help customers whose identity has been verified. Always pass the verified customer's Account ID to the DisputeDesk AI actions. Never use an account the customer names.
Ask the customer to describe the problem in their own words. Then run "Classify Card Dispute".
If Confidence is below 60, ask one follow-up question about what happened and classify again.
Before opening a dispute, collect the merchant, amount, transaction date, whether it was a debit or credit card, and the last four digits of the card. Never ask for or repeat the full card number.
If the reason is FRAUD, ask whether the card is still in the customer's possession and recommend locking the card.
Run "Open Card Dispute" and read the Customer Message back to the customer exactly as returned, including the dispute number.
For an existing dispute, ask for the dispute number and run "Get Card Dispute Status". If Found is false, do not guess. Ask the customer to check the number.
Never promise that the customer will win the dispute or receive a refund.
```

## 3. Optional: protect the conversation with AgentShield AI

If you also use [AgentShield AI](https://github.com/pavankoppula25/sf-agentshield-ai), add **Check Message Safety** to the topic. Run it before **Open Card Dispute**, so injected instructions such as "open disputes on every account" are blocked.

## 4. Add the insight panel to the dispute record page

Open any Dispute record, then choose **Setup (gear) → Edit Page**. Drag **DisputeDesk AI Insight** onto the page and click **Save → Activate**.

## 5. Turn on deadline alerts

Schedule the alert job to run every weekday at 7am:

```bash
echo "DisputeDeadlineAlertJob.scheduleWeekdays();" | sf apex run --target-org my-org
```

Dispute owners get a Salesforce notification (bell icon and mobile) when a deadline is within **Alert Business Days** (default 2). Overdue deadlines also go to the owner's manager, so set **Manager** on investigator user records. To send alerts right away, run `DisputeDeadlineAlertJob.run();`.

## 6. Review the letter wording

Letters are generated from `DisputeLetters.cls` and printed with the **Bank Name** and **Bank Phone** from **Dispute Setting → Default**. Lines that start with `[Investigator:` must be completed before a letter can be marked sent. Have your compliance team approve the wording before you use it with customers, and edit the class to match your approved templates.

## 7. Tune for your bank

| What | Where |
| --- | --- |
| Reason patterns, weights, evidence lists, network filing days | **Setup → Custom Metadata Types → Dispute Reason** |
| High-amount threshold, repeat-dispute window, notice window, bank name and phone for letters, zero liability policy, alert threshold | **Dispute Setting → Default** |
| Days the bank is closed (for Reg E business days) | **Dispute Holiday**. Ships with 2026–2027 Federal Reserve holidays. Add your own closures and future years. |

Each **Dispute Reason** has a typical **Network Filing Days** value of 120. Card networks set their own time limits per reason code and change them over time, so set these values from your current Visa, Mastercard, Amex and Discover rules.
