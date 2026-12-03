import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../data/store.dart';
import '../../models/item.dart';
import '../../platform.dart';
import '../theme.dart';
import '../widgets.dart';

class ItemEditScreen extends StatefulWidget {
  const ItemEditScreen({
    super.key,
    this.item,
    this.presetNfcUid,
    this.presetCategory,
  });

  /// null = neues Material erfassen.
  final Item? item;
  final String? presetNfcUid;
  final String? presetCategory;

  @override
  State<ItemEditScreen> createState() => _ItemEditScreenState();
}

class _ItemEditScreenState extends State<ItemEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final Item _draft;
  late final TextEditingController _name;
  late final TextEditingController _unit;
  late final TextEditingController _notes;
  late final TextEditingController _location;
  String? _originalPhoto;
  final _tempPhotos = <String>{};
  bool _saving = false;

  bool get _isNew => widget.item == null;

  @override
  void initState() {
    super.initState();
    final store = context.read<Store>();
    _draft =
        widget.item?.copy() ??
        Item(
          id: store.newId(),
          name: '',
          category: widget.presetCategory ?? '',
          nfcUid: widget.presetNfcUid,
        );
    _originalPhoto = _draft.photo;
    _name = TextEditingController(text: _draft.name);
    _unit = TextEditingController(text: _draft.unit);
    _notes = TextEditingController(text: _draft.notes);
    _location = TextEditingController(text: _draft.location);
  }

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    _notes.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final hasPhoto = _draft.photo != null;
    final source = (!cameraSupported && !hasPhoto)
        ? 'gallery'
        : await showModalBottomSheet<String>(
            context: context,
            showDragHandle: true,
            builder: (ctx) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (cameraSupported)
                    ListTile(
                      leading: const Icon(Icons.photo_camera_outlined),
                      title: const Text('Foto aufnehmen'),
                      onTap: () => Navigator.pop(ctx, 'camera'),
                    ),
                  ListTile(
                    leading: const Icon(Icons.photo_library_outlined),
                    title: Text(
                      cameraSupported ? 'Aus Galerie wählen' : 'Bild auswählen',
                    ),
                    onTap: () => Navigator.pop(ctx, 'gallery'),
                  ),
                  if (hasPhoto)
                    ListTile(
                      leading: Icon(
                        Icons.delete_outline,
                        color: Theme.of(ctx).colorScheme.error,
                      ),
                      title: Text(
                        'Foto entfernen',
                        style: TextStyle(
                          color: Theme.of(ctx).colorScheme.error,
                        ),
                      ),
                      onTap: () => Navigator.pop(ctx, 'remove'),
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
    if (source == null || !mounted) return;
    if (source == 'remove') {
      setState(() => _draft.photo = null);
      return;
    }
    try {
      final file = await ImagePicker().pickImage(
        source: source == 'camera' ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final name = await context.read<Store>().importPhoto(
        bytes,
        extension: p.extension(file.name),
      );
      _tempPhotos.add(name);
      setState(() => _draft.photo = name);
    } catch (e) {
      if (mounted) showMessage(context, 'Foto konnte nicht geladen werden.');
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final store = context.read<Store>();
    _draft
      ..name = _name.text.trim()
      ..unit = _unit.text.trim().isEmpty ? 'Stk.' : _unit.text.trim()
      ..notes = _notes.text.trim()
      ..location = _location.text.trim();
    await store.saveItem(_draft);
    // Nicht mehr benötigte Fotos aufräumen.
    for (final p in {..._tempPhotos, ?_originalPhoto}) {
      if (p != _draft.photo) await store.discardPhoto(p);
    }
    if (mounted) Navigator.pop(context, _draft);
  }

  Future<void> _discardTemps() async {
    final store = context.read<Store>();
    for (final p in _tempPhotos) {
      await store.discardPhoto(p);
    }
  }

  Future<void> _addCategory() async {
    final name = await askText(
      context,
      title: 'Neue Kategorie',
      hint: 'z.B. Pioniermaterial',
      confirm: 'Hinzufügen',
    );
    if (name == null || name.isEmpty || !mounted) return;
    await context.read<Store>().addCategory(name);
    setState(() => _draft.category = name);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final categories = [
      ...store.categories,
      if (_draft.category.isNotEmpty &&
          !store.categories.contains(_draft.category))
        _draft.category,
    ];

    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop && result == null) _discardTemps();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isNew ? 'Neues Material' : 'Material bearbeiten'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: const Text('Speichern'),
              ),
            ),
          ],
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: EdgeInsets.fromLTRB(_side(context), 8, _side(context), 32),
            children: [
              _PhotoBox(photo: _draft.photo, onTap: _pickPhoto),
              const SizedBox(height: 20),
              TextFormField(
                controller: _name,
                autofocus: _isNew,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Bezeichnung *',
                  hintText: 'z.B. Spatz-Zelt 6 Personen',
                  prefixIcon: Icon(Icons.label_outline),
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Bitte eine Bezeichnung eingeben'
                    : null,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _draft.category.isEmpty
                          ? null
                          : _draft.category,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Kategorie'),
                      items: [
                        const DropdownMenuItem(value: '', child: Text('Keine')),
                        for (final c in categories)
                          DropdownMenuItem(
                            value: c,
                            child: Row(
                              children: [
                                Icon(categoryIcon(c), size: 18),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Text(
                                    c,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      onChanged: (v) =>
                          setState(() => _draft.category = v ?? ''),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Neue Kategorie',
                    onPressed: _addCategory,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _LocationField(
                controller: _location,
                suggestions: store.locations,
              ),
              const SizedBox(height: 20),
              _Section(
                title: 'Menge',
                child: Column(
                  children: [
                    Row(
                      children: [
                        QuantityStepper(
                          value: _draft.quantity,
                          onChanged: (v) => setState(() => _draft.quantity = v),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextFormField(
                            controller: _unit,
                            decoration: const InputDecoration(
                              labelText: 'Einheit',
                              hintText: 'Stk.',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 28),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Mindestbestand',
                                style: theme.textTheme.titleSmall,
                              ),
                              Text(
                                _draft.minQuantity == 0
                                    ? 'Keine Warnung'
                                    : 'Warnung unter ${_draft.minQuantity} ${_unit.text}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        QuantityStepper(
                          value: _draft.minQuantity,
                          onChanged: (v) =>
                              setState(() => _draft.minQuantity = v),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _Section(
                title: 'Zustand',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in ItemCondition.values)
                      ChoiceChip(
                        avatar: Icon(
                          conditionIcon(c),
                          size: 18,
                          color: conditionColor(context, c),
                        ),
                        label: Text(c.label),
                        selected: _draft.condition == c,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _draft.condition = c),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _notes,
                minLines: 3,
                maxLines: 8,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Notizen',
                  hintText: 'z.B. Ein Hering fehlt, Reissverschluss klemmt …',
                  alignLabelWithHint: true,
                ),
              ),
              if (_draft.nfcUid != null) ...[
                const SizedBox(height: 14),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.nfc),
                  title: const Text('NFC-Sticker verknüpft'),
                  subtitle: Text(_draft.nfcUid!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Seitenabstand, damit das Formular auf grossen Bildschirmen nicht zu breit wird.
double _side(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  return w > 752 ? (w - 720) / 2 : 16;
}

class _PhotoBox extends StatelessWidget {
  const _PhotoBox({required this.photo, required this.onTap});
  final String? photo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AspectRatio(
      aspectRatio: isWide(context) ? 2.4 : 16 / 10,
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: photo == null
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.add_a_photo_outlined,
                      size: 40,
                      color: scheme.primary,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Foto hinzufügen',
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(color: scheme.primary),
                    ),
                  ],
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    StoredPhoto(name: photo!),
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: FilledButton.tonalIcon(
                        onPressed: onTap,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Ändern'),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _LocationField extends StatefulWidget {
  const _LocationField({required this.controller, required this.suggestions});
  final TextEditingController controller;
  final List<String> suggestions;

  @override
  State<_LocationField> createState() => _LocationFieldState();
}

class _LocationFieldState extends State<_LocationField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: _focus,
      optionsBuilder: (value) {
        final q = value.text.trim().toLowerCase();
        return widget.suggestions.where(
          (s) => s.toLowerCase().contains(q) && s != value.text.trim(),
        );
      },
      fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextFormField(
        controller: ctrl,
        focusNode: focus,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Lagerort',
          hintText: 'z.B. Materialraum › Regal 3',
          prefixIcon: Icon(Icons.place_outlined),
        ),
      ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: 240,
              maxWidth: MediaQuery.of(context).size.width - 32,
            ),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final o in options)
                  ListTile(
                    leading: const Icon(Icons.place_outlined),
                    title: Text(o),
                    onTap: () => onSelected(o),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}
