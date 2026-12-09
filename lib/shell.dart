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

class TrackerShell extends StatelessWidget {
  const TrackerShell({
    super.key,
    required this.tab,
    required this.title,
    required this.day,
    required this.select,
    required this.child,
    this.onTransaction,
  });
  final TrackerTab tab;
  final String title;
  final DateTime day;
  final ValueChanged<TrackerTab> select;
  final Widget child;
  final ValueChanged<TransactionType>? onTransaction;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 780;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          key: ValueKey(tab),
          physics: const ClampingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            wide ? 28 : 17,
            wide ? 33 : 20,
            wide ? 28 : 17,
            25,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 984),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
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
                  if (tab == TrackerTab.today) ...[
                    const SizedBox(height: 3),
                    Text(
                      DateFormat('EEEE, MMMM d').format(day),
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
                  child,
                ],
              ),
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
              constraints: const BoxConstraints(maxWidth: 984),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onTransaction case final open?)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(17, 7, 17, 7),
                        child: Row(
                          children: [
                            for (final type in TransactionType.values) ...[
                              if (type == TransactionType.cashOut)
                                const SizedBox(width: 12),
                              Expanded(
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
                            ],
                          ],
                        ),
                      ),
                    Row(
                      children: [
                        for (final destination in TrackerTab.values)
                          Expanded(
                            child: Semantics(
                              selected: tab == destination,
                              button: true,
                              child: InkWell(
                                onTap: () => select(destination),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 5,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 52,
                                        height: 28,
                                        decoration: BoxDecoration(
                                          color: tab == destination
                                              ? colors.primaryContainer
                                              : null,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Icon(
                                          destination.icon,
                                          color: tab == destination
                                              ? colors.primary
                                              : colors.onSurfaceVariant,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        destination.label,
                                        style: lettering(
                                          11,
                                          color: tab == destination
                                              ? colors.primary
                                              : colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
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
