import 'package:intl/intl.dart';

enum LedgerCurrency {
  twd('TWD', 'New Taiwan dollar', r'NT$'),
  usd('USD', 'US dollar', r'US$'),
  eur('EUR', 'Euro', '€'),
  jpy('JPY', 'Japanese yen', '¥'),
  krw('KRW', 'South Korean won', '₩'),
  php('PHP', 'Philippine peso', '₱'),
  gbp('GBP', 'British pound', '£'),
  aud('AUD', 'Australian dollar', r'A$'),
  cad('CAD', 'Canadian dollar', r'C$'),
  cny('CNY', 'Chinese yuan', 'CN¥'),
  hkd('HKD', 'Hong Kong dollar', r'HK$'),
  inr('INR', 'Indian rupee', '₹'),
  myr('MYR', 'Malaysian ringgit', 'RM '),
  nzd('NZD', 'New Zealand dollar', r'NZ$'),
  sgd('SGD', 'Singapore dollar', r'S$'),
  thb('THB', 'Thai baht', '฿');

  const LedgerCurrency(this.code, this.label, this.prefix);

  final String code, label, prefix;

  static final _digits = NumberFormat('#,##0', 'en_US');

  static LedgerCurrency fromCode(Object? code) {
    return values.firstWhere(
      (currency) => currency.code == code,
      orElse: () => throw const FormatException('Unsupported currency'),
    );
  }

  String format(int hundredths) {
    final absolute = hundredths.abs();
    final fraction = absolute % 100;
    final whole = _digits.format(absolute ~/ 100);
    final decimals = fraction == 0
        ? ''
        : '.${fraction.toString().padLeft(2, '0')}';
    return '${hundredths < 0 ? '−' : ''}$prefix$whole$decimals';
  }
}
