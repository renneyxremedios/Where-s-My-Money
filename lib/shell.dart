part of 'main.dart';

enum TrackerTab {
  today('Today', Icons.dashboard_outlined),
  ledger('Ledger', Icons.receipt_long_outlined),
  insights('Insights', Icons.bar_chart_rounded),
  plans('Plans', Icons.event_repeat_outlined),
  me('Me', Icons.person_outline);

  const TrackerTab(this.label, this.icon);

  final String label;
  final IconData icon;
}

class TrackerShell extends StatefulWidget {
  const TrackerShell({
    super.key,
    required this.tab,
    required this.title,
    required this.day,
    required this.select,
    required this.child,
    this.onTransaction,
    this.onAppearanceChanged,
  });
  final TrackerTab tab;
  final String title;
  final DateTime day;
  final ValueChanged<TrackerTab> select;
  final Widget child;
  final ValueChanged<TransactionType>? onTransaction;
  final ValueChanged<bool>? onAppearanceChanged;

  @override
  State<TrackerShell> createState() => _TrackerShellState();
}

class _TrackerShellState extends State<TrackerShell> {
  double slideFrom = 0;

  @override
  void didUpdateWidget(covariant TrackerShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != widget.tab) {
      slideFrom = widget.tab.index > oldWidget.tab.index ? .035 : -.035;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tab = widget.tab;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final motion = reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 230);
    final wide = MediaQuery.sizeOf(context).width >= 780;
    final colors = Theme.of(context).colorScheme;
    const contentWidth = 984.0;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: TweenAnimationBuilder<double>(
          key: ValueKey(tab),
          tween: Tween(begin: reducedMotion || slideFrom == 0 ? 1 : 0, end: 1),
          duration: motion,
          curve: Curves.easeOutCubic,
          builder: (context, progress, child) => FractionalTranslation(
            translation: Offset(slideFrom * (1 - progress), 0),
            transformHitTests: false,
            child: Opacity(opacity: progress, child: child),
          ),
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: EdgeInsets.only(top: wide ? 33 : 20, bottom: 25),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final pageMargin = wide ? 28.0 : 17.0;
                final contentInset = ((bounds.maxWidth - contentWidth) / 2)
                    .clamp(pageMargin, double.infinity);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsetsDirectional.only(
                        start: contentInset,
                        end: 14,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                widget.title,
                                style: lettering(
                                  wide ? 34 : 30,
                                  weight: FontWeight.w700,
                                  spacing: -1.2,
                                ),
                              ),
                            ),
                          ),
                          if (widget.onAppearanceChanged case final change?)
                            AppearanceButton(onChanged: change),
                        ],
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: contentInset),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (tab == TrackerTab.today) ...[
                            const SizedBox(height: 3),
                            Text(
                              DateFormat('EEEE, MMMM d').format(widget.day),
                              style: lettering(
                                13,
                                color: colors.onSurfaceVariant,
                                weight: FontWeight.w400,
                              ),
                            ),
                          ],
                          SizedBox(
                            height: tab == TrackerTab.ledger
                                ? 8
                                : wide
                                ? 23
                                : 18,
                          ),
                          widget.child,
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(top: BorderSide(color: colors.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: contentWidth),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.onTransaction case final open?)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(17, 7, 17, 7),
                        child: Row(
                          children: [
                            for (final type in TransactionType.values) ...[
                              if (type == TransactionType.cashOut)
                                const SizedBox(width: 12),
                              Expanded(
                                child: SpringPress(
                                  child: FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: transactionColor(type),
                                      foregroundColor: Colors.black,
                                      shape: const StadiumBorder(),
                                      minimumSize: const Size(0, 44),
                                    ),
                                    onPressed: () => open(type),
                                    child: Text(
                                      type.label,
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    Stack(
                      children: [
                        Positioned.fill(
                          top: 5,
                          child: IgnorePointer(
                            child: AnimatedAlign(
                              alignment: AlignmentDirectional(
                                2 * tab.index / (TrackerTab.values.length - 1) -
                                    1,
                                -1,
                              ),
                              duration: motion,
                              curve: Curves.easeOutCubic,
                              child: FractionallySizedBox(
                                widthFactor: 1 / TrackerTab.values.length,
                                child: Center(
                                  heightFactor: 1,
                                  child: Container(
                                    width: 52,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      color: colors.primaryContainer,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (final destination in TrackerTab.values)
                              Expanded(
                                child: Semantics(
                                  selected: tab == destination,
                                  button: true,
                                  child: SpringPress(
                                    child: InkWell(
                                      onTap: () => widget.select(destination),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 5,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            SizedBox(
                                              height: 28,
                                              child: Center(
                                                child: Icon(
                                                  destination.icon,
                                                  color: tab == destination
                                                      ? colors.primary
                                                      : colors.onSurfaceVariant,
                                                  size: 20,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            AnimatedDefaultTextStyle(
                                              duration: motion,
                                              style: lettering(
                                                11,
                                                color: tab == destination
                                                    ? colors.primary
                                                    : colors.onSurfaceVariant,
                                              ),
                                              child: Text(destination.label),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
