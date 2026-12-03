import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/store.dart';
import '../nfc_ui.dart';
import '../widgets.dart';

/// Tab zum Scannen von NFC-Stickern.
class ScanScreen extends StatelessWidget {
  const ScanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final store = context.watch<Store>();
    final linked = store.items.where((i) => i.nfcUid != null).length;

    return Scaffold(
      appBar: AppBar(title: const Text('NFC-Sticker')),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            pageSide(context, maxWidth: 600),
            16,
            pageSide(context, maxWidth: 600),
            24,
          ),
          children: [
            const SizedBox(height: 16),
            Center(
              child: Material(
                color: scheme.primary,
                shape: const CircleBorder(),
                elevation: 2,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => scanAndOpen(context),
                  child: SizedBox(
                    width: 180,
                    height: 180,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.nfc, size: 72, color: scheme.onPrimary),
                        const SizedBox(height: 6),
                        Text(
                          'Scannen',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: scheme.onPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 28),
            Text(
              'Sticker scannen',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tippe auf «Scannen» und halte den Sticker an die Rückseite '
              'deines Handys. Das passende Material öffnet sich automatisch.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 28),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(Icons.link, color: scheme.primary),
                    title: Text(
                      '$linked von ${store.items.length} Materialien '
                      'mit Sticker verknüpft',
                    ),
                  ),
                  const Divider(height: 1),
                  const ListTile(
                    leading: Icon(Icons.lightbulb_outline),
                    title: Text('So verknüpfst du einen Sticker'),
                    subtitle: Text(
                      'Öffne ein Material und tippe auf «Sticker beschreiben». '
                      'Oder scanne einen neuen Sticker hier und wähle '
                      '«Neues Material erfassen».',
                    ),
                  ),
                  const Divider(height: 1),
                  const ListTile(
                    leading: Icon(Icons.sell_outlined),
                    title: Text('Empfohlene Sticker'),
                    subtitle: Text(
                      'NTAG213, NTAG215 oder NTAG216 (NFC Forum Typ 2). '
                      'Auf Metall braucht es «On-Metal»-Sticker.',
                    ),
                  ),
                  const Divider(height: 1),
                  const ListTile(
                    leading: Icon(Icons.phone_android),
                    title: Text('Tipp für Android'),
                    subtitle: Text(
                      'Beschriebene Sticker öffnen die App direkt, auch wenn '
                      'sie geschlossen ist – einfach Handy entsperren und '
                      'an den Sticker halten.',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
