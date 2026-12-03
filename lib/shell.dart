part of 'main.dart';

class TrackerShell extends StatelessWidget {
  const TrackerShell({
    super.key,
    required this.tab,
    required this.day,
    required this.select,
    required this.add,
    required this.settings,
    required this.child,
  });
  final int tab;
  final DateTime day;
  final ValueChanged<int> select;
  final VoidCallback? add, settings;
  final Widget child;
  static const names = ['Today', 'History', 'Insights', 'Plans'];
  static const icons = [
    Icons.dashboard_outlined,
    Icons.history_rounded,
    Icons.bar_chart_rounded,
    Icons.event_repeat_outlined,
  ];
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 780;
    final colors = Theme.of(context).colorScheme;
    final nav = Row(
      children: [
        for (var i = 0; i < names.length; i++)
          Expanded(
            child: Semantics(
              selected: tab == i,
              child: InkWell(
                onTap: () => select(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 52,
                        height: 28,
                        decoration: BoxDecoration(
                          color: tab == i ? colors.primaryContainer : null,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          icons[i],
                          color: tab == i
                              ? colors.primary
                              : colors.onSurfaceVariant,
                          size: 20,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        names[i],
                        style: lettering(
                          11,
                          color: i == tab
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
    );
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        excludeHeaderSemantics: true,
        titleSpacing: 0,
        toolbarHeight: wide ? 80 : 66,
        backgroundColor: colors.surface,
        scrolledUnderElevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: colors.outlineVariant),
        ),
        title: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: wide ? 28 : 17),
              child: Row(
                children: [
                  const BrandIcon(),
                  const Spacer(),
                  if (wide) ...[
                    for (var i = 0; i < names.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 3),
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: i == tab
                                ? colors.primary
                                : colors.onSurfaceVariant,
                            backgroundColor: i == tab
                                ? colors.primaryContainer
                                : null,
                          ),
                          onPressed: () => select(i),
                          icon: Icon(icons[i], size: 18),
                          label: Text(names[i]),
                        ),
                      ),
                    const SizedBox(width: 16),
                  ],
                  IconButton(
                    tooltip: 'Settings',
                    onPressed: settings,
                    icon: Icon(
                      Icons.tune_rounded,
                      color: colors.onSurfaceVariant,
                      size: 22,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              names[tab],
                              style: lettering(
                                wide ? 34 : 30,
                                weight: FontWeight.w700,
                                spacing: -1.2,
                              ),
                            ),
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
                        ),
                      ),
                      if (tab != names.indexOf('Plans'))
                        FilledButton.icon(
                          onPressed: add,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add expense'),
                        ),
                    ],
                  ),
                  SizedBox(height: wide ? 23 : 18),
                  child,
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(top: BorderSide(color: colors.outlineVariant)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: nav,
                ),
              ),
            ),
    );
  }
}
