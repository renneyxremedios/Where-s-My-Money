import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'privacy_policy.dart';

Future<void> openPrivacyPolicy(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const _PrivacyDialog());

class _PrivacyDialog extends StatelessWidget {
  const _PrivacyDialog();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final titleStyle = textTheme.titleLarge?.merge(
      lettering(24, weight: FontWeight.bold),
    );
    final sectionStyle = textTheme.titleMedium?.merge(lettering(16));
    final bodyStyle = textTheme.bodyMedium?.merge(
      lettering(14, weight: FontWeight.w400, spacing: 0).copyWith(height: 1.45),
    );
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      constraints: const BoxConstraints(maxWidth: 540, maxHeight: 620),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    namesRoute: true,
                    header: true,
                    child: Text('Privacy policy', style: titleStyle),
                  ),
                ),
                IconButton(
                  tooltip: 'Close privacy policy',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 20,
                children: [
                  for (final section in privacySections)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        Text(section.title, style: sectionStyle),
                        Text(section.text, style: bodyStyle),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
