import 'package:material_ui/material_ui.dart';

import 'design.dart';

class AmountKeypad extends StatelessWidget {
  const AmountKeypad({
    super.key,
    required this.onNumber,
    required this.onBackspace,
  });

  final ValueChanged<String> onNumber;
  final VoidCallback onBackspace;

  static const _rows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['.', '0', 'backspace'],
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final keyStyle = TextButton.styleFrom(
      backgroundColor: colors.primaryContainer,
      foregroundColor: colors.onSurface,
      minimumSize: const Size(0, 44),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle: lettering(20, weight: FontWeight.w600),
    );
    return Column(
      spacing: 6,
      children: [
        for (final row in _rows)
          Row(
            spacing: 6,
            children: [
              for (final key in row)
                Expanded(
                  child: TextButton(
                    style: keyStyle,
                    onPressed: key == 'backspace'
                        ? onBackspace
                        : () => onNumber(key),
                    child: switch (key) {
                      'backspace' => const Icon(
                        Icons.backspace_outlined,
                        semanticLabel: 'Delete digit',
                        size: 19,
                      ),
                      '.' => const Text('.', semanticsLabel: 'Decimal point'),
                      _ => Text(key),
                    },
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
