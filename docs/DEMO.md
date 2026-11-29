# Six-minute DisputeDesk AI demo

Use this to show DisputeDesk AI in a Developer org, or to record a demo video for the README.

## Before you start

```bash
sf project deploy start --source-dir force-app --target-org my-org
sf org assign permset --name DisputeDesk_User --target-org my-org
sf apex run --file scripts/apex/demo-data.apex --target-org my-org
echo "DisputeDeadlineAlertJob.run();" | sf apex run --target-org my-org
sf org open --target-org my-org --path lightning/n/DisputeDesk_Queue
```

The script creates two demo customers and nine disputes at different stages. Add **DisputeDesk AI Insight** to the Dispute record page once (see [AGENTFORCE_SETUP.md](AGENTFORCE_SETUP.md), step 4).

## Walkthrough

| Time | Show | Say |
| --- | --- | --- |
| 0:00 | **DisputeDesk AI** tab | "Every open card dispute, sorted by the next regulatory deadline. Missing a Reg E deadline means a regulatory finding." |
| 0:30 | Click the **Overdue** tile | "This fraud dispute passed its 10-business-day Reg E decision date. The count skips weekends and bank holidays." |
| 1:00 | Open the ELECTROSHOP dispute | "The customer's card number was masked automatically. The reason, the regulation and every deadline were filled in on save." |
| 1:45 | Open the GAMEZONE dispute | "High risk: fraud claimed on a card-present purchase, a family member mentioned, a high amount and late notice. The score guides the investigator; it doesn't change the customer's rights." |
| 2:30 | Tick the evidence boxes on the BLUE PLATE dispute | "When the last item is collected, the status moves from Evidence Needed to Under Investigation and the case notes update." |
| 3:00 | Open the NIGHTOWL TAXI dispute | "The card was stolen. Reg E caps this customer's liability at $50, and the provisional credit notice is due in 2 business days." |
| 3:20 | Draft the **Provisional Credit Notice** letter and click **Mark sent** | "Sending the letter clears that deadline automatically." |
| 3:40 | Open SUNSET RESORTS and draft **Resolution - No Error**, then try **Mark sent** | "The bank can't send a letter with unfinished investigator notes in it." |
| 4:00 | Show the bell icon (after running the alert job) | "Every weekday at 7am, owners get alerts for deadlines due within 2 business days. Overdue ones also go to their manager." |
| 4:20 | Click **Copy notes** | "The draft summary is ready to paste into the network filing." |
| 4:40 | Agentforce (if configured): *"I was charged twice at Blue Plate Diner for $86.40"* | "The agent classifies the dispute, opens it and reads back the dispute number and the evidence the customer needs to send." |
| 5:10 | Ask the agent for another customer's dispute number | "Not found. The status action only returns disputes on the verified customer's account." |

## Try your own

On the **Disputes** tab, create a dispute and type any complaint in **Customer Statement**. Change **Card Type** between Debit and Credit to see the Reg E and Reg Z deadlines switch.
