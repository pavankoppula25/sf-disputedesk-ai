/**
 * Business-day math for Regulation E deadlines.
 * A business day is Monday to Friday, excluding the dates in the Dispute Holiday custom metadata.
 */
public with sharing class DisputeCalendar {
    // 1900-01-07 was a Sunday.
    private static final Date KNOWN_SUNDAY = Date.newInstance(1900, 1, 7);

    @TestVisible
    private static Set<Date> holidayOverride;
    private static Set<Date> cachedHolidays;

    public static Set<Date> holidays() {
        if (holidayOverride != null) {
            return holidayOverride;
        }
        if (cachedHolidays == null) {
            cachedHolidays = new Set<Date>();
            for (Dispute_Holiday__mdt h : Dispute_Holiday__mdt.getAll().values()) {
                if (h.Date__c != null) {
                    cachedHolidays.add(h.Date__c);
                }
            }
        }
        return cachedHolidays;
    }

    /** 0 = Sunday ... 6 = Saturday */
    public static Integer dayOfWeek(Date d) {
        return Math.mod(KNOWN_SUNDAY.daysBetween(d), 7);
    }

    public static Boolean isBusinessDay(Date d) {
        Integer dow = dayOfWeek(d);
        return dow != 0 && dow != 6 && !holidays().contains(d);
    }

    /** The date that is the given number of business days after start (start itself is not counted). */
    public static Date addBusinessDays(Date start, Integer days) {
        if (start == null || days == null) {
            return null;
        }
        Date d = start;
        Integer added = 0;
        while (added < days) {
            d = d.addDays(1);
            if (isBusinessDay(d)) {
                added++;
            }
        }
        return d;
    }

    /** Business days from today until the date. Negative when the date has passed. */
    public static Integer businessDaysUntil(Date fromDate, Date target) {
        if (fromDate == null || target == null) {
            return null;
        }
        Integer count = 0;
        if (target >= fromDate) {
            Date d = fromDate;
            while (d < target) {
                d = d.addDays(1);
                if (isBusinessDay(d)) {
                    count++;
                }
            }
            return count;
        }
        Date d = target;
        while (d < fromDate) {
            d = d.addDays(1);
            if (isBusinessDay(d)) {
                count--;
            }
        }
        return count;
    }
}
