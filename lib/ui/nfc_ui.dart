import 'package:material_ui/material_ui.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models/item.dart';
import '../platform.dart';
import '../services/nfc_service.dart';
import 'screens/item_detail_screen.dart';
import 'screens/item_edit_screen.dart';
import 'screens/item_picker_screen.dart';
import 'widgets.dart';

/// Prüft, ob NFC bereit ist, und zeigt sonst einen Hinweis.
Future<bool> ensureNfcReady(BuildContext context) async {
  final av = await NfcService.instance.availability();
  if (av == NfcAvailability.enabled) return true;
  if (!context.mounted) return false;
  final disabled = av == NfcAvailability.disabled;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.nfc),
      title: Text(disabled ? 'NFC ist ausgeschaltet' : 'Kein NFC verfügbar'),
      content: Text(
        disabled
            ? 'Bitte schalte NFC in den Einstellungen deines Handys ein '
                  '(meist unter «Verbindungen» oder im Schnellmenü).'
            : 'Dieses Gerät unterstützt kein NFC. Alle anderen Funktionen '
                  'der App kannst du trotzdem nutzen.',
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('OK'),
        ),
      ],
    ),
  );
  return false;
}

/// Führt eine NFC-Aktion aus. Auf Android wird dabei ein eigenes Hinweisblatt
/// angezeigt, auf dem iPhone übernimmt das System den Dialog.
Future<T?> _runNfc<T>(
  BuildContext context, {
  required String title,
  required String hint,
  required Future<T?> Function() action,
}) async {
  if (!await ensureNfcReady(context)) return null;
  if (!context.mounted) return null;
  if (isIOS) return action();

  final nav = Navigator.of(context);
  var sheetOpen = true;
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => _NfcSheet(title: title, hint: hint),
  ).then((_) {
    sheetOpen = false;
    NfcService.instance.cancel();
  });
  try {
    return await action();
  } finally {
    if (sheetOpen) nav.pop();
  }
}

class _NfcSheet extends StatefulWidget {
  const _NfcSheet({required this.title, required this.hint});
  final String title;
  final String hint;

  @override
  State<_NfcSheet> createState() => _NfcSheetState();
}

class _NfcSheetState extends State<_NfcSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 140,
              height: 140,
              child: AnimatedBuilder(
                animation: _ctrl,
                builder: (context, _) {
                  final t = _ctrl.value;
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      for (final offset in [0.0, 0.5])
                        Opacity(
                          opacity: (1 - ((t + offset) % 1)).clamp(0, 1) * 0.5,
                          child: Container(
                            width: 70 + 70 * ((t + offset) % 1),
                            height: 70 + 70 * ((t + offset) % 1),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: scheme.primary.withValues(alpha: 0.35),
                            ),
                          ),
                        ),
                      Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: scheme.primary,
                        ),
                        child: Icon(
                          Icons.nfc,
                          size: 40,
                          color: scheme.onPrimary,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 20),
            Text(
              widget.hint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Abbrechen'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Schreibt die Material-ID auf einen Sticker und verknüpft ihn.
Future<bool> writeTagForItem(BuildContext context, Item item) async {
  final store = context.read<Store>();
  try {
    final result = await _runNfc(
      context,
      title: 'Sticker beschreiben',
      hint:
          'Halte den NFC-Sticker an die Rückseite deines Handys, '
          'um ihn mit «${item.name}» zu verknüpfen.',
      action: () => NfcService.instance.writeItem(item.id),
    );
    if (result == null) return false;
    if (result.uid != null) {
      await store.linkNfc(item, result.uid!);
    }
    if (!context.mounted) return true;
    showMessage(
      context,
      result.written ? 'Sticker beschrieben und mit «${item.name}» verknüpft.' : 'Sticker ist schreibgeschützt, wurde aber über seine Kennung verknüpft.',
    );
    return true;
  } on NfcException catch (e) {
    if (context.mounted) showMessage(context, e.message);
    return false;
  }
}

/// Scannt einen Sticker und öffnet das zugehörige Material.
Future<void> scanAndOpen(BuildContext context) async {
  final store = context.read<Store>();
  NfcScan? scan;
  try {
    scan = await _runNfc(
      context,
      title: 'Bereit zum Scannen',
      hint: 'Halte den NFC-Sticker an die Rückseite deines Handys.',
      action: () => NfcService.instance.scan(),
    );
  } on NfcException catch (e) {
    if (context.mounted) showMessage(context, e.message);
    return;
  }
  if (scan == null || !context.mounted) return;

  Item? item;
  if (scan.itemId != null) item = store.itemById(scan.itemId!);
  if (item == null && scan.uid != null) item = store.itemByNfcUid(scan.uid!);

  if (item != null) {
    // Kennung nachtragen, falls Sticker auf einem anderen Handy beschrieben wurde.
    if (scan.uid != null && item.nfcUid == null) {
      await store.linkNfc(item, scan.uid!);
    }
    if (!context.mounted) return;
    openItem(context, item.id);
    return;
  }
  await _handleUnknownTag(context, scan);
}

void openItem(BuildContext context, String itemId) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ItemDetailScreen(itemId: itemId)),
  );
}

Future<void> _handleUnknownTag(BuildContext context, NfcScan scan) async {
  final foreign = scan.itemId != null;
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    foreign ? 'Material nicht gefunden' : 'Neuer Sticker',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    foreign
                        ? 'Dieser Sticker gehört zu einem Material, das auf '
                              'diesem Handy nicht erfasst ist. Importiere ein '
                              'aktuelles Backup oder ordne ihn neu zu.'
                        : 'Dieser Sticker ist noch keinem Material zugeordnet.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.add_circle_outline),
              title: const Text('Neues Material erfassen'),
              subtitle: const Text(
                'Sticker wird mit dem neuen Material verknüpft',
              ),
              onTap: () => Navigator.pop(ctx, 'new'),
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('Bestehendem Material zuordnen'),
              onTap: () => Navigator.pop(ctx, 'existing'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
  if (choice == null || !context.mounted) return;
  final store = context.read<Store>();

  Item? item;
  if (choice == 'new') {
    item = await Navigator.of(context).push<Item>(
      MaterialPageRoute(builder: (_) => ItemEditScreen(presetNfcUid: scan.uid)),
    );
  } else {
    item = await Navigator.of(
      context,
    ).push<Item>(MaterialPageRoute(builder: (_) => const ItemPickerScreen()));
    if (item != null && scan.uid != null) await store.linkNfc(item, scan.uid!);
  }
  if (item == null || !context.mounted) return;

  final write = await confirm(
    context,
    title: 'Sticker beschreiben?',
    message:
        'Damit der Sticker auf jedem Handy mit dieser App erkannt wird '
        '(und die App direkt öffnet), wird die Material-Kennung darauf '
        'gespeichert. Halte dazu den Sticker nochmals ans Handy.',
    action: 'Beschreiben',
    destructive: false,
  );
  if (!context.mounted) return;
  if (write) await writeTagForItem(context, item);
  if (context.mounted) openItem(context, item.id);
}
