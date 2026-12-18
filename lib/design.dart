import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'currency.dart';
import 'ledger.dart';

const _brandBlue = Color(0xff3456df);
const _lightInk = Color(0xff17223b);
const brandName = "Where's My Money?";
const incomeColor = Color(0xFF48A860);
const expenseColor = Color(0xFFFF2C2C);

Color transactionColor(TransactionType type) =>
    type == TransactionType.cashIn ? incomeColor : expenseColor;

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
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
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

class TrackerPageHeader extends StatelessWidget {
  const TrackerPageHeader({
    super.key,
    required this.title,
    this.leading,
    this.sync,
    this.onAppearanceChanged,
  });

  static const contentWidth = 984.0;
  static const _backButtonWidth = 44.0;
  static const _backButtonGap = 8.0;
  static double contentInset(double width, bool wide) =>
      ((width - contentWidth) / 2).clamp(wide ? 28.0 : 17.0, double.infinity);

  final String title;
  final Widget? leading;
  final Widget? sync;
  final ValueChanged<bool>? onAppearanceChanged;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 780;
    final leadingWidth = leading != null
        ? _backButtonWidth + _backButtonGap
        : 0.0;
    return LayoutBuilder(
      builder: (context, bounds) => Padding(
        padding: EdgeInsetsDirectional.only(
          start: (contentInset(bounds.maxWidth, wide) - leadingWidth).clamp(
            0.0,
            double.infinity,
          ),
          top: wide ? 33 : 20,
          end: 14,
        ),
        child: Row(
          children: [
            if (leading != null) ...[
              SizedBox(width: _backButtonWidth, child: leading),
              const SizedBox(width: _backButtonGap),
            ],
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: lettering(
                    wide ? 34 : 30,
                    weight: FontWeight.w700,
                    spacing: -1.2,
                  ),
                ),
              ),
            ),
            ?sync,
            if (onAppearanceChanged case final change?)
              AppearanceButton(onChanged: change),
          ],
        ),
      ),
    );
  }
}

class AppearanceButton extends StatelessWidget {
  const AppearanceButton({super.key, required this.onChanged});

  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SpringPress(
      child: IconButton(
        tooltip: dark ? 'Switch to light mode' : 'Switch to dark mode',
        icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
        onPressed: () => onChanged(!dark),
      ),
    );
  }
}

class DialogContent extends StatelessWidget {
  const DialogContent({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                namesRoute: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

/// Gives pointer presses a small spring without changing the hit target.
class SpringPress extends StatefulWidget {
  const SpringPress({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<SpringPress> createState() => _SpringPressState();
}

class _SpringPressState extends State<SpringPress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 75),
    reverseDuration: const Duration(milliseconds: 250),
  );
  int? _pointer;

  void _down(PointerDownEvent event) {
    if (_pointer != null ||
        !widget.enabled ||
        MediaQuery.disableAnimationsOf(context) ||
        event.buttons != 1) {
      return;
    }
    _pointer = event.pointer;
    _press.animateTo(1, curve: Curves.easeOut);
  }

  Future<void> _up(PointerEvent event) async {
    if (event.pointer != _pointer) return;
    _pointer = null;
    // A quick tap still gets a visible compression before the spring back.
    final animation = _press.animateTo(1);
    await animation;
    if (mounted && _pointer == null) {
      _press.animateBack(0, curve: Curves.easeOutBack);
    }
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _down,
    onPointerUp: _up,
    onPointerCancel: _up,
    child: AnimatedBuilder(
      animation: _press,
      child: widget.child,
      builder: (context, child) => Transform.scale(
        scale: 1 - .055 * _press.value,
        transformHitTests: false,
        child: child,
      ),
    ),
  );
}

class _MoneyCounter extends StatelessWidget {
  const _MoneyCounter({
    required this.amount,
    required this.currency,
    required this.style,
    this.label = '',
    this.colorNegative = false,
  });

  final int amount;
  final LedgerCurrency currency;
  final TextStyle style;
  final String label;
  final bool colorNegative;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<int>(
    key: ValueKey(currency),
    tween: IntTween(begin: amount, end: amount),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 430),
    curve: Curves.easeOutCubic,
    builder: (context, value, _) => Text(
      '$label${currency.format(value)}',
      semanticsLabel: '$label${currency.format(amount)}',
      style: style.copyWith(
        color: colorNegative && value < 0 ? expenseColor : null,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );
}

const categorySymbols = <CategorySymbol, ({IconData icon, String label})>{
  CategorySymbol.person: (icon: Icons.person_outline, label: 'Person'),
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
    Category.receivables => 'Receivables',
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
  const Panel({
    super.key,
    required this.child,
    this.padding = 20,
    this.openTop = false,
  });
  final Widget child;
  final double padding;
  final bool openTop;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final outline = BorderSide(color: colors.outlineVariant);
    const corner = Radius.circular(21);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: openTop
            ? const BorderRadius.vertical(bottom: corner)
            : const BorderRadius.all(corner),
        border: Border(
          top: openTop ? BorderSide.none : outline,
          bottom: outline,
          left: outline,
          right: outline,
        ),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

const _tabTopCorners = BorderRadius.vertical(top: Radius.circular(8));

class TabbedPanel extends StatelessWidget {
  const TabbedPanel({super.key, required this.header, required this.child});

  final Widget header, child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Stack(
        alignment: AlignmentDirectional.bottomStart,
        clipBehavior: Clip.none,
        children: [
          // Overlap the matching surfaces where a scaled preview can put the
          // join between physical pixels.
          Positioned(
            left: 0,
            right: 0,
            bottom: -1,
            height: 2,
            child: ColoredBox(color: Theme.of(context).colorScheme.surface),
          ),
          header,
        ],
      ),
      Panel(padding: 16, openTop: true, child: child),
    ],
  );
}

class SlidingTabs extends StatelessWidget {
  const SlidingTabs({
    super.key,
    required this.widths,
    required this.active,
    required this.children,
  });

  final List<double> widths;
  final int active;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final inactiveTabTheme = theme.copyWith(hoverColor: Colors.transparent);
    final outline = BorderSide(color: colors.outlineVariant);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 230);
    const curve = Curves.easeOutCubic;
    final totalWidth = widths.fold(0.0, (sum, width) => sum + width);
    final widestTab = widths.reduce(math.max);
    return LayoutBuilder(
      builder: (context, bounds) {
        final equalWidth = bounds.maxWidth / widths.length;
        final extraWidth = math.max(0.0, bounds.maxWidth - totalWidth);
        final cells = [
          for (final width in widths)
            equalWidth >= widestTab
                ? equalWidth
                : width + extraWidth / widths.length,
        ];
        final start = cells
            .take(math.max(0, active))
            .fold(0.0, (sum, width) => sum + width);
        final selectedWidth = active < 0 ? 0.0 : cells[active];
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              if (!dark)
                Positioned.fill(
                  bottom: outline.width,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: _tabTopCorners,
                    ),
                  ),
                ),
              AnimatedPositionedDirectional(
                start: 0,
                width: start,
                bottom: 0,
                height: outline.width,
                duration: duration,
                curve: curve,
                child: ColoredBox(color: outline.color),
              ),
              AnimatedPositionedDirectional(
                start: start + selectedWidth,
                end: 0,
                bottom: 0,
                height: outline.width,
                duration: duration,
                curve: curve,
                child: ColoredBox(color: outline.color),
              ),
              AnimatedPositionedDirectional(
                start: start,
                width: selectedWidth,
                top: 0,
                bottom: 0,
                duration: duration,
                curve: curve,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: _tabTopCorners,
                    border: Border(top: outline, left: outline, right: outline),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (index, tab) in children.indexed)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: cells[index],
                        maxWidth: cells[index],
                        minHeight: 40,
                      ),
                      child: Semantics(
                        selected: active == index,
                        child: dark
                            ? Theme(
                                data: active == index
                                    ? theme
                                    : inactiveTabTheme,
                                child: tab,
                              )
                            : tab,
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class SlidingTabButton extends StatelessWidget {
  const SlidingTabButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = selected ? colors.onSurface : colors.onSurfaceVariant;
    final inactiveDarkTab = !selected && colors.brightness == Brightness.dark;
    return SpringPress(
      child: TextButton(
        onPressed: onPressed,
        style:
            TextButton.styleFrom(
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              shape: const RoundedRectangleBorder(borderRadius: _tabTopCorners),
              foregroundColor: foreground,
              textStyle: lettering(
                13,
                weight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ).copyWith(
              overlayColor: inactiveDarkTab
                  ? WidgetStateProperty<Color?>.fromMap({
                      WidgetState.pressed | WidgetState.focused: foreground
                          .withValues(alpha: .1),
                      WidgetState.hovered: Colors.transparent,
                    })
                  : null,
            ),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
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

class SpendingCard extends StatelessWidget {
  const SpendingCard({
    super.key,
    required this.ledger,
    required this.day,
    required this.onFunds,
    required this.onMoneyBreakdown,
  });
  final Ledger ledger;
  final DateTime day;
  final VoidCallback onFunds, onMoneyBreakdown;
  @override
  Widget build(BuildContext context) {
    final balance = ledger.balance;
    final spent = Ledger.total(ledger.on(day));
    final amountStyle = lettering(
      39,
      weight: FontWeight.w700,
      color: Colors.white,
      spacing: -1.7,
    );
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
            top: 19,
            right: 19,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xffeef4ff),
                borderRadius: BorderRadius.circular(19),
              ),
              child: const Padding(
                padding: EdgeInsets.all(10),
                child: BrandIcon(size: 46),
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
                      child: _MoneyCounter(
                        amount: balance ?? spent,
                        colorNegative: balance != null,
                        currency: ledger.currency,
                        style: amountStyle,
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
                      _MoneyCounter(
                        amount: spent,
                        currency: ledger.currency,
                        label: 'Spent today  ',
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
                    if (balance != null)
                      TextButton.icon(
                        onPressed: onMoneyBreakdown,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                        ),
                        icon: const Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 16,
                        ),
                        label: const Text('Money breakdown'),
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
