@IsTest
private class DisputeCalendarTest {
    @IsTest
    static void skipsWeekends() {
        DisputeCalendar.holidayOverride = new Set<Date>();
        // Friday 2026-12-04 + 1 business day = Monday 2026-12-07
        Date friday = Date.newInstance(2026, 12, 4);
        Assert.areEqual(5, DisputeCalendar.dayOfWeek(friday), 'Dec 4 2026 is a Friday');
        Assert.areEqual(Date.newInstance(2026, 12, 7), DisputeCalendar.addBusinessDays(friday, 1));
        Assert.areEqual(Date.newInstance(2026, 12, 18), DisputeCalendar.addBusinessDays(friday, 10));
    }

    @IsTest
    static void skipsHolidays() {
        // Thanksgiving 2026 is Thursday Nov 26.
        DisputeCalendar.holidayOverride = new Set<Date>{ Date.newInstance(2026, 11, 26) };
        Date wednesday = Date.newInstance(2026, 11, 25);
        Assert.areEqual(Date.newInstance(2026, 11, 27), DisputeCalendar.addBusinessDays(wednesday, 1));
        Assert.isFalse(DisputeCalendar.isBusinessDay(Date.newInstance(2026, 11, 26)));
    }

    @IsTest
    static void countsBusinessDaysBothWays() {
        DisputeCalendar.holidayOverride = new Set<Date>();
        Date monday = Date.newInstance(2026, 12, 7);
        Date nextMonday = Date.newInstance(2026, 12, 14);
        Assert.areEqual(5, DisputeCalendar.businessDaysUntil(monday, nextMonday));
        Assert.areEqual(-5, DisputeCalendar.businessDaysUntil(nextMonday, monday));
        Assert.areEqual(0, DisputeCalendar.businessDaysUntil(monday, monday));
        Assert.isNull(DisputeCalendar.addBusinessDays(null, 3));
    }

    @IsTest
    static void loadsHolidayMetadata() {
        Assert.isNotNull(DisputeCalendar.holidays());
    }
}
