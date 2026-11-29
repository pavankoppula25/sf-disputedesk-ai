/**
 * Most a customer can be held liable for when they report unauthorized use.
 *
 * Debit cards, Regulation E (12 CFR 1005.6(b)):
 *  (b)(1) Card lost or stolen, notice within 2 business days of learning of it: lesser of $50 or the transfers before notice.
 *  (b)(2) Notice later: lesser of $500 or ($50 or less for transfers in the first 2 business days, plus later transfers
 *         the bank shows would have been prevented by timely notice).
 *  (b)(3) Unauthorized transfers on a statement must be reported within 60 days of the statement. Missing that window
 *         exposes the customer to later transfers the bank shows would have been prevented, with no dollar cap.
 *  (b)(4) Extenuating circumstances extend these time limits to a reasonable period.
 * Credit cards, Regulation Z (12 CFR 1026.12(b)): lesser of $50 or the amount obtained before notice.
 *
 * Liability can be imposed only if the bank gave the required disclosures. Bank or network zero liability policies
 * may lower these amounts. This is a calculator for the investigator, not a legal determination.
 */
public with sharing class DisputeLiability {
    public class Result {
        public Decimal maxLiability;
        public String rule;
        public List<String> notes = new List<String>();
    }

    public static Result calculate(Dispute__c d, String reasonCode, Boolean noticeTimely, DisputeRules.Settings s) {
        Result r = new Result();
        if (reasonCode != 'FRAUD') {
            r.rule = 'Not applicable: liability limits cover unauthorized use only';
            return r;
        }
        Decimal amount = d.Amount__c == null ? 0 : d.Amount__c;
        if (d.Amount__c == null) {
            r.notes.add('Amount not recorded, so the limit is shown for a $0 transaction. Add the amount to recalculate.');
        }

        if (d.Card_Type__c == 'Credit') {
            r.rule = 'Reg Z 1026.12(b): lesser of $50 or the amount before notice';
            r.maxLiability = lesser(50, amount);
        } else if (d.Lost_Or_Stolen__c == true) {
            if (d.Loss_Learned_Date__c == null) {
                r.rule = 'Reg E 1005.6(b): needs the date the customer learned of the loss';
                r.notes.add('Record when the customer learned the card was lost or stolen to choose between the $50 and $500 tiers.');
            } else {
                Date received = d.Received_Date__c == null ? Date.today() : d.Received_Date__c;
                Date twoDayEnd = DisputeCalendar.addBusinessDays(d.Loss_Learned_Date__c, 2);
                if (received <= twoDayEnd) {
                    r.rule = 'Reg E 1005.6(b)(1): reported within 2 business days, lesser of $50 or transfers before notice';
                    r.maxLiability = lesser(50, amount);
                } else if (d.Transaction_Date__c != null && d.Transaction_Date__c <= twoDayEnd) {
                    r.rule = 'Reg E 1005.6(b)(2)(i): reported late, but this transaction was within the first 2 business days';
                    r.maxLiability = lesser(50, amount);
                    r.notes.add('Two-business-day window ended ' + twoDayEnd.format() + '. Later transactions may count toward the $500 limit.');
                } else {
                    r.rule = 'Reg E 1005.6(b)(2): reported after 2 business days, up to $500';
                    r.maxLiability = lesser(500, amount);
                    r.notes.add(
                        'The customer is liable for this amount only if the bank can show it would not have happened had the customer reported by ' +
                        twoDayEnd.format() + '. Otherwise liability is $0.'
                    );
                }
            }
        } else {
            r.rule = 'Reg E 1005.6(b)(3): card not lost or stolen, $0 if reported within 60 days of the statement';
            r.maxLiability = 0;
            if (d.Statement_Date__c == null) {
                r.notes.add('Statement date not recorded. The $0 limit assumes the customer reported within 60 days of the statement.');
            }
        }

        if (d.Card_Type__c != 'Credit' && noticeTimely == false && d.Statement_Date__c != null) {
            r.notes.add(
                'Reported more than ' + s.noticeWindowDays + ' days after the statement. The customer may also be liable, with no dollar cap, ' +
                'for unauthorized transfers made after ' + d.Statement_Date__c.addDays(s.noticeWindowDays).format() +
                ' and before notice, if the bank shows timely notice would have prevented them.'
            );
        }
        if (d.Extenuating_Circumstances__c == true) {
            r.notes.add('Extenuating circumstances: extend the time limits to a reasonable period (Reg E 1005.6(b)(4)) and review this limit manually.');
        }
        if (s.zeroLiability && r.maxLiability != null) {
            r.notes.add('Bank policy: card network zero liability applies, so the customer pays $0 for confirmed unauthorized use.');
        }
        r.notes.add('Liability can be imposed only if the bank gave the required disclosures (Reg E 1005.7(b) or Reg Z 1026.12(b)(2)).');
        return r;
    }

    private static Decimal lesser(Decimal cap, Decimal amount) {
        return amount < cap ? amount : cap;
    }
}
