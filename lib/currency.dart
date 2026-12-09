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

  String greeting(DateTime now) {
    final phrases = switch (this) {
      LedgerCurrency.php => (
        'Magandang umaga!',
        'Magandang tanghali!',
        'Magandang hapon!',
        'Magandang gabi!',
      ),
      LedgerCurrency.twd => ('早安！', '中午好！', '午安！', '晚上好！'),
      LedgerCurrency.cny => ('早上好！', '中午好！', '下午好！', '晚上好！'),
      LedgerCurrency.hkd => ('早晨！', '中午好！', '午安！', '晚上好！'),
      LedgerCurrency.jpy => ('おはようございます！', 'こんにちは！', 'こんにちは！', 'こんばんは！'),
      LedgerCurrency.krw => ('좋은 아침이에요!', '좋은 정오예요!', '좋은 오후예요!', '좋은 저녁이에요!'),
      LedgerCurrency.inr => (
        'सुप्रभात!',
        'शुभ दोपहर!',
        'शुभ अपराह्न!',
        'शुभ संध्या!',
      ),
      LedgerCurrency.myr => (
        'Selamat pagi!',
        'Selamat tengah hari!',
        'Selamat petang!',
        'Selamat malam!',
      ),
      LedgerCurrency.thb => (
        'อรุณสวัสดิ์!',
        'สวัสดีตอนเที่ยง!',
        'สวัสดีตอนบ่าย!',
        'สวัสดีตอนเย็น!',
      ),
      _ => ('Good morning!', 'Good noon!', 'Good afternoon!', 'Good evening!'),
    };
    return switch (now.hour) {
      >= 5 && < 12 => phrases.$1,
      12 => phrases.$2,
      >= 13 && < 17 => phrases.$3,
      _ => phrases.$4,
    };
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
