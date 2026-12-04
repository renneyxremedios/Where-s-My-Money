import 'dart:async' show Timer;
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'ledger.dart';

const _brandBlue = Color(0xff3456df);
const _lightInk = Color(0xff17223b);
const brandName = "Where's My Money?";

final lightMoneyTheme = _moneyTheme(Brightness.light);
final darkMoneyTheme = _moneyTheme(Brightness.dark);

ThemeData _moneyTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final colors = ColorScheme.fromSeed(
    seedColor: _brandBlue,
    brightness: brightness,
    primary: dark ? const Color(0xffaebcff) : _brandBlue,
    onPrimary: dark ? const Color(0xff18264d) : Colors.white,
    primaryContainer: dark ? const Color(0xff293754) : const Color(0xffeaf0ff),
    surface: dark ? const Color(0xff1b2333) : Colors.white,
    onSurface: dark ? const Color(0xffedf0fa) : _lightInk,
    onSurfaceVariant: dark ? const Color(0xffb3bdd4) : const Color(0xff58677e),
    surfaceContainerLowest: dark
        ? const Color(0xff121827)
        : const Color(0xfff5f7fc),
    surfaceContainerLow: dark
        ? const Color(0xff242e42)
        : const Color(0xfff5f7fc),
    outlineVariant: dark ? const Color(0xff35405a) : const Color(0xffe1e6ef),
  );
  final outline = OutlineInputBorder(
    borderRadius: BorderRadius.circular(13),
    borderSide: BorderSide(color: colors.outlineVariant),
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'DM Sans',
    colorScheme: colors,
    scaffoldBackgroundColor: colors.surfaceContainerLowest,
    dividerColor: colors.outlineVariant,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 40),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(
          fontFamily: 'DM Sans',
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 40),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(
          fontFamily: 'DM Sans',
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surface,
      showDragHandle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerLow,
      border: outline,
      enabledBorder: outline,
    ),
  );
}

TextStyle lettering(
  double size, {
  FontWeight weight = FontWeight.w600,
  Color? color,
  double spacing = -.3,
}) => TextStyle(
  fontSize: size,
  fontWeight: weight,
  color: color,
  letterSpacing: spacing,
  height: 1.18,
);

const categorySymbols = <CategorySymbol, ({IconData icon, String label})>{
  CategorySymbol.label: (icon: Icons.label_outline_rounded, label: 'Label'),
  CategorySymbol.heart: (icon: Icons.favorite_outline_rounded, label: 'Heart'),
  CategorySymbol.health: (
    icon: Icons.medical_services_outlined,
    label: 'Health',
  ),
  CategorySymbol.home: (icon: Icons.home_outlined, label: 'Home'),
  CategorySymbol.rent: (icon: Icons.apartment_rounded, label: 'Rent'),
  CategorySymbol.utilities: (
    icon: Icons.lightbulb_outline_rounded,
    label: 'Utilities',
  ),
  CategorySymbol.phone: (icon: Icons.phone_android_rounded, label: 'Phone'),
  CategorySymbol.internet: (icon: Icons.wifi_rounded, label: 'Internet'),
  CategorySymbol.education: (icon: Icons.school_outlined, label: 'Education'),
  CategorySymbol.book: (icon: Icons.menu_book_rounded, label: 'Books'),
  CategorySymbol.work: (icon: Icons.work_outline_rounded, label: 'Work'),
  CategorySymbol.fitness: (
    icon: Icons.fitness_center_rounded,
    label: 'Fitness',
  ),
  CategorySymbol.coffee: (icon: Icons.coffee_rounded, label: 'Coffee'),
  CategorySymbol.restaurant: (icon: Icons.restaurant_rounded, label: 'Dining'),
  CategorySymbol.groceries: (
    icon: Icons.local_grocery_store_outlined,
    label: 'Groceries',
  ),
  CategorySymbol.car: (icon: Icons.directions_car_outlined, label: 'Car'),
  CategorySymbol.fuel: (icon: Icons.local_gas_station_outlined, label: 'Fuel'),
  CategorySymbol.flight: (icon: Icons.flight_rounded, label: 'Flights'),
  CategorySymbol.travel: (icon: Icons.luggage_outlined, label: 'Travel'),
  CategorySymbol.hotel: (icon: Icons.hotel_outlined, label: 'Hotel'),
  CategorySymbol.pet: (icon: Icons.pets_rounded, label: 'Pets'),
  CategorySymbol.gift: (icon: Icons.card_giftcard_rounded, label: 'Gifts'),
  CategorySymbol.entertainment: (icon: Icons.movie_outlined, label: 'Movies'),
  CategorySymbol.music: (icon: Icons.music_note_outlined, label: 'Music'),
  CategorySymbol.gaming: (icon: Icons.sports_esports_outlined, label: 'Gaming'),
  CategorySymbol.clothing: (icon: Icons.checkroom_rounded, label: 'Clothing'),
  CategorySymbol.beauty: (icon: Icons.spa_outlined, label: 'Beauty'),
  CategorySymbol.tools: (icon: Icons.build_outlined, label: 'Tools'),
  CategorySymbol.savings: (icon: Icons.savings_outlined, label: 'Savings'),
  CategorySymbol.tech: (icon: Icons.computer_rounded, label: 'Tech'),
};

extension CategoryDesign on Category {
  String get label => switch (this) {
    Category.food => 'Food',
    Category.transport => 'Transport',
    Category.shopping => 'Shopping',
    Category.other => 'Other',
    _ => customName,
  };
  IconData get icon => switch (this) {
    Category.food => Icons.restaurant_rounded,
    Category.transport => Icons.directions_transit_rounded,
    Category.shopping => Icons.shopping_bag_outlined,
    Category.other => Icons.more_horiz_rounded,
    _ => categorySymbols[symbol]!.icon,
  };
  Color get tint => switch (this) {
    Category.food => const Color(0xffffeddc),
    Category.transport => const Color(0xffddf2e9),
    Category.shopping => const Color(0xffeee6ff),
    Category.other => const Color(0xffe2edff),
    _ => const Color(0xffe2edff),
  };
  Color get accent => switch (this) {
    Category.food => const Color(0xffae591e),
    Category.transport => const Color(0xff247151),
    Category.shopping => const Color(0xff8054b5),
    Category.other => const Color(0xff4266af),
    _ => const Color(0xff4266af),
  };
}

class CategoryIcon extends StatelessWidget {
  const CategoryIcon(this.category, {super.key, this.size = 40});
  final Category category;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: category.tint, shape: BoxShape.circle),
    child: category.image == null
        ? Icon(category.icon, size: size * .5, color: category.accent)
        : ClipOval(
            child: Image.memory(
              base64Decode(category.image!),
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) =>
                  Icon(category.icon, size: size * .5, color: category.accent),
            ),
          ),
  );
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = 20});
  final Widget child;
  final double padding;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

class BrandIcon extends StatelessWidget {
  const BrandIcon({super.key, this.size = 38});

  static const image = AssetImage('web/icons/wallet-logo.png');
  final double size;

  @override
  Widget build(BuildContext context) => Image(
    image: image,
    width: size,
    height: size,
    excludeFromSemantics: true,
  );
}

class StartupScreen extends StatefulWidget {
  const StartupScreen({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  State<StartupScreen> createState() => _StartupScreenState();
}

class _StartupScreenState extends State<StartupScreen> {
  static const bounceMilliseconds = 420;
  static const wordStaggerMilliseconds = 100;
  static const bounceCount = 2;
  Future<void>? logoReady;
  Timer? revealTimer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    logoReady ??= precacheImage(BrandIcon.image, context);
  }

  void finish() {
    revealTimer ??= Timer(const Duration(seconds: 1), widget.onFinished);
  }

  @override
  void dispose() {
    revealTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: FutureBuilder<void>(
            future: logoReady,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const SizedBox.shrink();
              }
              final reduceMotion = MediaQuery.disableAnimationsOf(context);
              final titleSize = (MediaQuery.sizeOf(context).width * .062).clamp(
                19.0,
                28.0,
              );
              final words = brandName.split(' ');
              final animationMilliseconds =
                  bounceMilliseconds * bounceCount +
                  (words.length - 1) * wordStaggerMilliseconds;
              return Semantics(
                liveRegion: true,
                label: 'Loading $brandName',
                excludeSemantics: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 14,
                  children: [
                    const BrandIcon(size: 64),
                    Flexible(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(
                          begin: 0,
                          end: animationMilliseconds.toDouble(),
                        ),
                        duration: reduceMotion
                            ? Duration.zero
                            : Duration(milliseconds: animationMilliseconds),
                        onEnd: finish,
                        builder: (context, elapsed, _) => Wrap(
                          spacing: 6,
                          children: [
                            for (final (index, word) in words.indexed)
                              Transform.translate(
                                offset: Offset(
                                  0,
                                  -8 *
                                      math
                                          .sin(
                                            math.pi *
                                                ((elapsed -
                                                            index *
                                                                wordStaggerMilliseconds) /
                                                        bounceMilliseconds)
                                                    .clamp(
                                                      0.0,
                                                      bounceCount.toDouble(),
                                                    ),
                                          )
                                          .abs(),
                                ),
                                child: Text(
                                  word,
                                  style: lettering(
                                    titleSize,
                                    weight: FontWeight.bold,
                                    color: _lightInk,
                                    spacing: -.6,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}

// The folded wallet and banknote are drawn at any pixel density.
class WalletArt extends CustomPainter {
  const WalletArt();
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 150, size.height / 122);
    void rect(Rect r, double radius, Color fill, [Color? edge]) {
      final shape = RRect.fromRectAndRadius(r, Radius.circular(radius));
      c.drawRRect(shape, Paint()..color = fill);
      if (edge != null) {
        c.drawRRect(
          shape,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = edge,
        );
      }
    }

    const dark = Color(0xff152f95),
        cream = Color(0xffffeab6),
        gold = Color(0xffe8a946);
    c.save();
    c.translate(70, 73);
    c.rotate(-.13);
    rect(const Rect.fromLTWH(-48, -25, 100, 57), 10, dark);
    c.save();
    c.rotate(-.19);
    rect(const Rect.fromLTWH(-34, -52, 71, 39), 3, cream, dark);
    rect(const Rect.fromLTWH(-29, -47, 61, 29), 2, cream, gold);
    c.drawCircle(const Offset(1, -32), 8, Paint()..color = gold);
    c.drawCircle(const Offset(-22, -32), 2, Paint()..color = gold);
    c.drawCircle(const Offset(23, -32), 2, Paint()..color = gold);
    c.restore();
    rect(
      const Rect.fromLTWH(-42, -36, 76, 25),
      5,
      const Color(0xffbcceff),
      dark,
    );
    rect(
      const Rect.fromLTWH(-50, -23, 103, 60),
      10,
      const Color(0xff879ff8),
      dark,
    );
    final seam = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-45, -18, 93, 50),
      const Radius.circular(7),
    );
    c.drawRRect(
      seam,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xffbccaff),
    );
    rect(const Rect.fromLTWH(24, -6, 33, 20), 7, const Color(0xffd3ddff), dark);
    c.drawCircle(const Offset(34, 4), 3, Paint()..color = dark);
    c.restore();
    for (final point in [const Offset(120, 22), const Offset(17, 65)]) {
      final path = Path()
        ..moveTo(point.dx, point.dy - 4)
        ..quadraticBezierTo(point.dx, point.dy, point.dx + 4, point.dy)
        ..quadraticBezierTo(point.dx, point.dy, point.dx, point.dy + 4)
        ..quadraticBezierTo(point.dx, point.dy, point.dx - 4, point.dy)
        ..quadraticBezierTo(point.dx, point.dy, point.dx, point.dy - 4);
      c.drawPath(path, Paint()..color = cream);
    }
  }

  @override
  bool shouldRepaint(WalletArt old) => false;
}

class SpendingCard extends StatelessWidget {
  const SpendingCard({
    super.key,
    required this.ledger,
    required this.day,
    required this.onFunds,
  });
  final Ledger ledger;
  final DateTime day;
  final VoidCallback onFunds;
  @override
  Widget build(BuildContext context) {
    final balance = ledger.balance;
    final spent = Ledger.total(ledger.on(day));
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(23),
        gradient: LinearGradient(
          colors: dark
              ? const [Color(0xff27366b), Color(0xff344b95)]
              : const [Color(0xff324bc9), Color(0xff4368e9)],
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -94,
            right: -45,
            child: Container(
              width: 254,
              height: 254,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: .08),
                  width: 32,
                ),
              ),
            ),
          ),
          Positioned(
            top: 15,
            right: 10,
            child: ExcludeSemantics(
              child: CustomPaint(
                size: const Size(127, 105),
                painter: const WalletArt(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 21, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  balance == null ? 'Spent today' : 'Available money',
                  style: lettering(
                    14,
                    color: Colors.white,
                    weight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.only(right: 90),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        ledger.currency.format(balance ?? spent),
                        style: lettering(
                          39,
                          weight: FontWeight.w700,
                          color: Colors.white,
                          spacing: -1.7,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                const Divider(color: Color(0x48ffffff), height: 1),
                const SizedBox(height: 3),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    if (balance != null)
                      Text(
                        'Spent today  ${ledger.currency.format(spent)}',
                        style: lettering(13, color: Colors.white),
                      ),
                    TextButton.icon(
                      onPressed: onFunds,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                      ),
                      icon: const Icon(Icons.add_circle_outline, size: 16),
                      label: Text(
                        balance == null ? 'Set starting balance' : 'Add money',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TrendCard extends StatelessWidget {
  const TrendCard({super.key, required this.ledger, required this.day});
  final Ledger ledger;
  final DateTime day;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final days = List.generate(
      7,
      (i) => DateTime(day.year, day.month, day.day - 6 + i),
    );
    final amounts = days.map((d) => Ledger.total(ledger.on(d))).toList();
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Spending trend',
                  style: lettering(17, weight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'Last 7 days',
                style: lettering(12, color: colors.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            ledger.currency.format(amounts.reduce((a, b) => a + b)),
            style: lettering(24, weight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Semantics(
            label: [
              for (var i = 0; i < 7; i++)
                '${DateFormat.MMMd().format(days[i])} ${ledger.currency.format(amounts[i])}',
            ].join(', '),
            child: SizedBox(
              height: 67,
              width: double.infinity,
              child: CustomPaint(painter: TrendPainter(amounts, colors)),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final d in days)
                Text(
                  DateFormat.E().format(d),
                  style: lettering(
                    10,
                    color: d == days.last
                        ? colors.primary
                        : colors.onSurfaceVariant,
                    weight: d == days.last ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class TrendPainter extends CustomPainter {
  TrendPainter(this.values, this.colors);
  final List<int> values;
  final ColorScheme colors;
  @override
  void paint(Canvas c, Size s) {
    final grid = Paint()
      ..color = colors.outlineVariant
      ..strokeWidth = .8;
    final bottom = s.height - 9, peak = math.max(1, values.reduce(math.max));
    for (var i = 0; i < 3; i++) {
      final y = 3 + (bottom - 3) * i / 2;
      for (double x = 0; x < s.width; x += 7) {
        c.drawLine(Offset(x, y), Offset(x + 3, y), grid);
      }
    }
    final pts = [
      for (var i = 0; i < 7; i++)
        Offset(
          9 + (s.width - 18) * i / 6,
          bottom - (bottom - 5) * values[i] / peak,
        ),
    ];
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final prev = pts[i - 1], next = pts[i], mid = (prev.dx + next.dx) / 2;
      path.cubicTo(mid, prev.dy, mid, next.dy, next.dx, next.dy);
    }
    final area = Path.from(path)
      ..lineTo(pts.last.dx, bottom)
      ..lineTo(pts.first.dx, bottom)
      ..close();
    c.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          colors: [
            colors.primary.withValues(alpha: .4),
            colors.primary.withValues(alpha: .016),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Offset.zero & s),
    );
    c.drawPath(
      path,
      Paint()
        ..color = colors.primary
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke,
    );
    for (final p in pts) {
      c.drawCircle(p, 3, Paint()..color = colors.primary);
      c.drawCircle(p, 1.4, Paint()..color = colors.surface);
    }
  }

  @override
  bool shouldRepaint(TrendPainter old) => true;
}
