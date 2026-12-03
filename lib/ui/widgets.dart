import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models/item.dart';
import 'theme.dart';

/// Zeigt ein gespeichertes Foto an (Handy: Datei, Browser: Datenbank).
class StoredPhoto extends StatelessWidget {
  const StoredPhoto({
    super.key,
    required this.name,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.placeholder,
  });

  final String name;
  final double? width;
  final double? height;
  final BoxFit fit;
  final int? cacheWidth;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    final store = context.read<Store>();
    final empty = placeholder ?? SizedBox(width: width, height: height);
    return FutureBuilder<Uint8List?>(
      future: store.photoBytes(name),
      initialData: store.cachedPhoto(name),
      builder: (context, snap) {
        final bytes = snap.data;
        if (bytes == null) return empty;
        return Image.memory(
          bytes,
          width: width,
          height: height,
          fit: fit,
          cacheWidth: cacheWidth,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => empty,
        );
      },
    );
  }
}

/// Vorschaubild eines Materials: Foto oder Kategorie-Symbol.
class ItemThumb extends StatelessWidget {
  const ItemThumb({super.key, required this.item, this.size = 56});

  final Item item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(size * 0.22);
    final placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: radius,
      ),
      child: Icon(
        categoryIcon(item.category),
        color: scheme.onSecondaryContainer,
        size: size * 0.48,
      ),
    );
    if (item.photo == null) return placeholder;
    return ClipRRect(
      borderRadius: radius,
      child: StoredPhoto(
        name: item.photo!,
        width: size,
        height: size,
        cacheWidth: (size * 3).round(),
        placeholder: placeholder,
      ),
    );
  }
}

/// Listeneintrag für ein Material.
class ItemTile extends StatelessWidget {
  const ItemTile({
    super.key,
    required this.item,
    this.onTap,
    this.showCategory = false,
    this.selected = false,
  });

  final Item item;
  final VoidCallback? onTap;
  final bool showCategory;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final loaned = store.loanedQuantity(item);
    final reserved = store.reservedQuantity(item);
    final overbooked = (loaned > 0 || reserved > 0) && store.isOverbooked(item);
    final subtitle = showCategory
        ? (item.category.isEmpty ? 'Ohne Kategorie' : item.category)
        : (item.location.isEmpty ? 'Kein Lagerort' : item.location);

    final badges = <Widget>[
      if (item.isBelowMinimum)
        _Badge(
          icon: Icons.trending_down,
          label: 'Mindestbestand',
          color: warningColor(context),
        ),
      if (item.condition.needsAttention)
        _Badge(
          icon: conditionIcon(item.condition),
          label: item.condition.label,
          color: conditionColor(context, item.condition),
        ),
      if (overbooked)
        _Badge(
          icon: Icons.error_outline,
          label: 'Doppelt belegt',
          color: scheme.error,
        ),
      if (loaned > 0)
        _Badge(
          icon: Icons.outbox_outlined,
          label: '$loaned ausgeliehen',
          color: scheme.primary,
        ),
      if (reserved > 0)
        _Badge(
          icon: Icons.event_available_outlined,
          label: '$reserved reserviert',
          color: scheme.secondary,
        ),
    ];

    return Material(
      color: selected ? scheme.secondaryContainer : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Hero(
                tag: 'thumb-${item.id}',
                child: ItemThumb(item: item),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          showCategory
                              ? categoryIcon(item.category)
                              : Icons.place_outlined,
                          size: 14,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (badges.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, runSpacing: 4, children: badges),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _QuantityPill(item: item),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuantityPill extends StatelessWidget {
  const _QuantityPill({required this.item});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final low = item.isBelowMinimum;
    return Container(
      constraints: const BoxConstraints(minWidth: 52),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: low
            ? warningColor(context).withValues(alpha: 0.14)
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${item.quantity}',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: low ? warningColor(context) : scheme.onSurface,
            ),
          ),
          Text(
            item.unit,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.label, required this.color});
  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing, this.icon});
  final String title;
  final String? trailing;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer.withValues(
                  alpha: 0.6,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 44, color: theme.colorScheme.primary),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 8),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

/// Plus/Minus-Eingabe für Mengen.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 999999,
  });

  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          tooltip: 'Weniger',
          onPressed: value > min ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove),
        ),
        GestureDetector(
          onTap: () async {
            final v = await askNumber(context, value, min: min, max: max);
            if (v != null) onChanged(v);
          },
          child: Container(
            constraints: const BoxConstraints(minWidth: 56),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '$value',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        IconButton.filledTonal(
          tooltip: 'Mehr',
          onPressed: value < max ? () => onChanged(value + 1) : null,
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}

Future<int?> askNumber(
  BuildContext context,
  int current, {
  int min = 0,
  int max = 999999,
  String title = 'Menge eingeben',
}) {
  final ctrl = TextEditingController(text: '$current');
  return showDialog<int>(
    context: context,
    builder: (ctx) {
      void submit() {
        final v = int.tryParse(ctrl.text.trim());
        if (v != null) Navigator.pop(ctx, v.clamp(min, max));
      }

      return AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          onSubmitted: (_) => submit(),
          decoration: InputDecoration(helperText: 'Zwischen $min und $max'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Abbrechen'),
          ),
          FilledButton(onPressed: submit, child: const Text('OK')),
        ],
      );
    },
  );
}

Future<String?> askText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  String confirm = 'Speichern',
}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: Text(confirm),
        ),
      ],
    ),
  );
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  String action = 'Löschen',
  bool destructive = true,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      );
    },
  );
  return res ?? false;
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Vollbildanzeige eines Fotos mit Zoom.
class PhotoViewer extends StatelessWidget {
  const PhotoViewer({super.key, required this.photo, required this.heroTag});
  final String photo;
  final String heroTag;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: InteractiveViewer(
          maxScale: 5,
          child: Hero(
            tag: heroTag,
            child: StoredPhoto(name: photo, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}

/// Begrenzt die Breite von Inhalten auf grossen Bildschirmen.
class MaxWidth extends StatelessWidget {
  const MaxWidth({super.key, required this.child, this.maxWidth = 760});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// Ab dieser Breite wird das Layout für Tablet/PC verwendet.
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

/// Seitenabstand, damit Inhalte auf breiten Flächen mittig und lesbar bleiben.
double sidePadding(double availableWidth, {double maxWidth = 760}) =>
    availableWidth > maxWidth + 32 ? (availableWidth - maxWidth) / 2 : 16;

/// Seitenabstand für ganze Seiten (berücksichtigt die Navigationsleiste).
double pageSide(BuildContext context, {double maxWidth = 760}) {
  final w = MediaQuery.sizeOf(context).width - (isWide(context) ? 100 : 0);
  return sidePadding(w, maxWidth: maxWidth);
}
