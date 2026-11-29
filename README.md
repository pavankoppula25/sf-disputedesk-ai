# DisputeDesk AI: Card Dispute & Chargeback Assistant for Agentforce

[![Validate](https://github.com/pavankoppula25/sf-disputedesk-ai/actions/workflows/validate.yml/badge.svg)](https://github.com/pavankoppula25/sf-disputedesk-ai/actions/workflows/validate.yml)
![Apex](https://img.shields.io/badge/Apex-API%2062.0-00A1E0)
![LWC](https://img.shields.io/badge/LWC-Lightning%20Web%20Components-032D60)
![License](https://img.shields.io/badge/license-MIT-green)

DisputeDesk AI helps banks and credit unions handle card disputes on Salesforce. A customer tells an **Agentforce** agent *"I was charged twice"* or *"I don't recognize this charge."* DisputeDesk AI then does five things:

- Classifies the dispute reason.
- Calculates the **Regulation E** (debit) or **Regulation Z** (credit) deadlines, counting business days and holidays.
- Scores investigation risk.
- Works out the customer's **maximum liability** for unauthorized use.
- Lists the evidence still needed.
- Drafts the **customer letters** and the case notes.
- **Alerts** investigators and their managers before deadlines are missed.

Investigators work a queue sorted by the next deadline, so none are missed.

It's built entirely in **Apex and Lightning Web Components**, with no managed packages, external services or callouts. It doesn't need Financial Services Cloud; it links to standard Accounts, Contacts and Cases.

> **Important:** DisputeDesk AI supports investigators; it doesn't make decisions. Deadline calculations follow 12 CFR 1005.11 (Reg E) and 12 CFR 1026.13 (Reg Z) as summarized below, but your compliance team should confirm them against your policies. The risk score only guides review. It never changes a customer's rights or the bank's obligations.

## Live demo

**[Try the interactive demo →](https://pavankoppula25.github.io/sf-disputedesk-ai/docs/demo/)** Type a customer complaint and watch the agent classify it, open the dispute, calculate the Regulation E or Z deadlines and the customer's liability, and draft the letters. The demo runs the same rules as the Apex code in your browser, with sample data.

## Why

Missing a Reg E provisional-credit deadline or a card network chargeback window costs a bank money and creates regulatory findings. In many banks, agents still work out reason codes, deadlines and evidence lists by hand from spreadsheets. DisputeDesk AI puts all of that on the dispute record the moment it's created, whether the dispute came from an agent conversation, a phone call or a branch.

## What it does

| | |
| --- | --- |
| 🧭 **Classifies the reason** | 8 reasons: fraud, not received, not as described, duplicate, cancelled recurring, incorrect amount, refund not processed, ATM cash |
| ⏱️ **Calculates deadlines** | Reg E: 10 or 20 business days, then 45 or 90 days. Reg Z: 30-day acknowledgment, two billing cycles, 90-day cap. Plus the card network filing window |
| 🗓️ **Counts business days** | Skips weekends and the bank's holidays (2026–2027 Federal Reserve holidays included) |
| 🚩 **Scores risk** | Repeat disputes, late notice, high amount, fraud claimed on a card-present transaction, a family member mentioned, new account |
| 📋 **Tracks evidence** | Required evidence per reason and an interactive checklist. Status moves from *Evidence Needed* to *Under Investigation* automatically |
| ⚖️ **Customer liability** | Reg E $50 / $500 tiers for lost or stolen cards based on the 2-business-day rule, the 60-day statement rule, and the Reg Z $50 limit for credit cards |
| ✉️ **Customer letters** | Acknowledgment, provisional credit notice, evidence request and both resolution letters. Unfinished `[Investigator: ...]` notes block sending, and marking a letter sent clears its deadline |
| 🔔 **Deadline alerts** | A weekday 7am job notifies owners 2 business days before a deadline, and their manager when it's overdue |
| 📝 **Drafts case notes** | A summary ready to review and paste into the network or core system |
| 🔒 **Masks data** | Full card numbers (Luhn-checked) and SSNs in customer statements are masked on save |
| 🤖 **Agentforce actions** | **Classify Card Dispute**, **Open Card Dispute**, **Get Card Dispute Status** |
| 📊 **Investigator queue** | Open, overdue, due-soon, high-risk and waiting-on-evidence views |

## Deadline rules

| | Debit card: Regulation E | Credit card: Regulation Z |
| --- | --- | --- |
| Customer notice | Within 60 days of the statement | Within 60 days of the statement |
| First deadline | Decide, or provisionally credit, within **10 business days** (20 for new accounts) | Written acknowledgment within **30 days** |
| Final deadline | **45 days**, or **90 days** for point-of-sale, foreign-initiated or new-account transactions | **Two complete billing cycles**, never more than **90 days** |
| Card network | Typical chargeback window from the transaction date, set per reason | Same |

DisputeDesk AI also tracks the customer notices: the Reg E **provisional credit notice within 2 business days** of the credit, and the **results letter** (3 business days after a Reg E investigation, or by the Reg Z resolution deadline).

### Customer liability for unauthorized use

| Situation | Maximum liability |
| --- | --- |
| Debit card lost or stolen, reported within 2 business days of learning of it | Lesser of $50 or the transfers before notice (Reg E 1005.6(b)(1)) |
| Debit card lost or stolen, reported later | Up to $500, and only for transfers the bank shows timely notice would have prevented (1005.6(b)(2)) |
| Debit card not lost (number compromised), reported within 60 days of the statement | $0 (1005.6(b)(3)) |
| Credit card | Lesser of $50 or the amount before notice (Reg Z 1026.12(b)) |

Bank and card network zero liability policies can lower these amounts. Turn on **Zero Liability Policy** in the settings to note this on every record.

Every dispute shows its **next open deadline**. Recording that provisional credit was issued, an acknowledgment was sent, or a chargeback was filed moves the next deadline forward.

## How a dispute flows

```text
Customer ─► Agentforce ─► Classify Card Dispute ─► Open Card Dispute
                                                         │
                                       Dispute__c saved  ▼
            ┌──────────────── DisputeTrigger (before save) ────────────────┐
            │ mask card numbers & SSNs → classify reason → Reg E / Reg Z    │
            │ deadlines → risk score → evidence checklist → draft notes     │
            └───────────────────────────────────────────────────────────────┘
                                                         │
                       Investigator queue (sorted by next deadline) + insight panel
```

## Quick start

```bash
git clone https://github.com/pavankoppula25/sf-disputedesk-ai.git
cd sf-disputedesk-ai
sf org login web --alias my-org
sf project deploy start --source-dir force-app --target-org my-org
sf org assign permset --name DisputeDesk_User --target-org my-org
sf org open --target-org my-org --path lightning/n/DisputeDesk_Queue
```

Then create a test dispute:

```bash
sf data create record --sobject Dispute__c --target-org my-org \
  --values "Merchant__c='ELECTROSHOP' Amount__c=89.99 Card_Type__c=Debit Card_Last4__c=4417 Customer_Statement__c='I do not recognize this charge, I never made this purchase'"
```

To load nine sample disputes at different stages, run:

```bash
sf apex run --file scripts/apex/demo-data.apex --target-org my-org
```

To present it, use the five-minute walkthrough in **[docs/DEMO.md](docs/DEMO.md)**. To connect an agent, follow **[docs/AGENTFORCE_SETUP.md](docs/AGENTFORCE_SETUP.md)**.

## Use it from Apex

```apex
DisputeClassifier.Result r = DisputeClassifier.classify('I was charged twice for the same dinner', 'Debit');
System.debug(r.code + ' ' + r.confidence + '% ' + r.requiredEvidence);   // DUPLICATE 75% (...)

Date decideBy = DisputeCalendar.addBusinessDays(Date.today(), 10);       // skips weekends and holidays
```

## Project structure

```text
force-app/main/default/
├── classes/
│   ├── DisputeService.cls          # runs on save: masking, classification, deadlines, risk, evidence, notes
│   ├── DisputeClassifier.cls       # weighted pattern matching across dispute reasons
│   ├── DisputeDeadlines.cls        # Regulation E and Z deadline rules
│   ├── DisputeCalendar.cls         # business days with holidays
│   ├── DisputeRisk.cls             # investigation risk signals
│   ├── DisputeTextGuard.cls        # card number (Luhn) and SSN masking
│   ├── DisputeRules.cls            # loads reasons and settings from custom metadata
│   ├── DisputeLiability.cls        # Reg E and Z customer liability limits
│   ├── DisputeLetters.cls          # customer letter drafts and notice tracking
│   ├── DisputeDeadlineAlertJob.cls # weekday deadline notifications
│   ├── DisputeOpenAction.cls       # Agentforce: Open Card Dispute
│   ├── DisputeClassifyAction.cls   # Agentforce: Classify Card Dispute
│   ├── DisputeStatusAction.cls     # Agentforce: Get Card Dispute Status
│   ├── DisputeDeskController.cls   # Apex for the LWCs
│   └── *Test.cls                   # Apex tests
├── triggers/                       # DisputeTrigger, DisputeLetterTrigger
├── lwc/disputeQueue/               # investigator queue tab
├── lwc/disputeInsight/             # record page panel
├── notificationtypes/              # DisputeDesk AI Deadline
├── objects/                        # Dispute__c, Dispute_Letter__c, Dispute_Reason__mdt, Dispute_Setting__mdt, Dispute_Holiday__mdt
├── customMetadata/                 # 8 reasons, default settings, 2026-2027 holidays
├── layouts/  tabs/  permissionsets/
```

## Limitations

- Reason classification uses weighted patterns, not a language model, so it's fast, explainable and free to run. Statements that don't match any pattern are classified as *Other or unclear* for a person to review. The rules are written for English.
- Network filing windows are typical values. Card networks set limits per reason code, so configure them from your current network rules.
- Reg Z billing cycles are calculated from a single monthly close day.
- Holidays after 2027 need to be added to **Dispute Holiday**.
- The liability calculator looks at the disputed transaction only. When several unauthorized transactions are disputed separately, the $50 and $500 limits apply to their total, so review them together.
- Letter wording is a starting point. Have compliance approve it before use.

## License

MIT. See [LICENSE](LICENSE).
