import 'package:material_ui/material_ui.dart';

import '../state/progress.dart';

/// Shown when a locked car, location, weather or customisation is tapped.
/// No purchase happens in the MVP: it records interest instead.
Future<void> showPremiumSheet(
  BuildContext context, {
  required String itemId,
  required String itemName,
}) {
  final progress = ProgressScope.of(context);
  return showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF1B1F27),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return ListenableBuilder(
        listenable: progress,
        builder: (ctx, _) {
          final already = progress.premiumInterest.contains(itemId);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.workspace_premium,
                        color: Color(0xFFFFC107),
                        size: 28,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '$itemName is Premium',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Premium is coming soon: luxury, sports and supercars, more beaches, islands '
                    'and cities, night and monsoon weather, and paint, wheels and accessories for your car.',
                    style: TextStyle(color: Colors.white70, height: 1.35),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: already
                            ? const Color(0xFF2E7D32)
                            : const Color(0xFFFF8F00),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: already
                          ? null
                          : () => progress.markInterest(itemId),
                      icon: Icon(already ? Icons.check : Icons.favorite),
                      label: Text(
                        already
                            ? "Thanks! We'll build this next."
                            : 'I want this',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class PremiumBadge extends StatelessWidget {
  const PremiumBadge({super.key, this.small = false});
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: small ? 6 : 8,
        vertical: small ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFFFC107),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock, size: small ? 11 : 13, color: Colors.black87),
          const SizedBox(width: 3),
          Text(
            'PREMIUM',
            style: TextStyle(
              fontSize: small ? 9 : 10,
              fontWeight: FontWeight.w900,
              color: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }
}
