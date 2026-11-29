/**
 * Masks full card numbers and SSNs in free text before it is stored or shown.
 */
public with sharing class DisputeTextGuard {
    private static final Pattern CARD = Pattern.compile('(?<!\\d)(?:\\d[ -]?){12,18}\\d(?!\\d)');
    private static final Pattern SSN = Pattern.compile('(?<!\\d)\\d{3}-\\d{2}-(\\d{4})(?!\\d)');

    public static String mask(String text) {
        if (String.isBlank(text)) {
            return text;
        }
        String out = maskCards(text);
        return SSN.matcher(out).replaceAll('***-**-$1');
    }

    private static String maskCards(String text) {
        Matcher m = CARD.matcher(text);
        String result = '';
        Integer last = 0;
        while (m.find()) {
            String digits = m.group().replaceAll('[^0-9]', '');
            if (luhn(digits)) {
                result += text.substring(last, m.start()) + '**** ' + digits.right(4);
                last = m.end();
            }
        }
        return result + text.substring(last);
    }

    public static Boolean luhn(String digits) {
        if (digits == null || digits.length() < 13 || digits.length() > 19) {
            return false;
        }
        Integer sum = 0;
        Boolean doubleIt = false;
        for (Integer i = digits.length() - 1; i >= 0; i--) {
            Integer n = Integer.valueOf(digits.substring(i, i + 1));
            if (doubleIt) {
                n *= 2;
                if (n > 9) {
                    n -= 9;
                }
            }
            sum += n;
            doubleIt = !doubleIt;
        }
        return Math.mod(sum, 10) == 0;
    }
}
