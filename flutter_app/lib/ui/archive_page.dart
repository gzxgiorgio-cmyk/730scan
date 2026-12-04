import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/parse/rules.g.dart';
import '../data/models.dart';
import '../data/store.dart';
import 'format.dart';
import 'people_page.dart';
import 'scan_page.dart';
import 'verify_page.dart';

class ArchivePage extends StatefulWidget {
  final Store store;
  const ArchivePage({super.key, required this.store});

  @override
  State<ArchivePage> createState() => _ArchivePageState();
}

class _ArchivePageState extends State<ArchivePage> {
  late int year = DateTime.now().year;
  final _picker = ImagePicker();

  Store get store => widget.store;

  Future<void> _pick(ImageSource source) async {
    final XFile? f;
    try {
      f = await _picker.pickImage(source: source, requestFullMetadata: false);
    } catch (e) {
      _snack('Non riesco ad aprire ${source == ImageSource.camera ? 'la fotocamera' : 'le immagini'}: $e');
      return;
    }
    if (f == null || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ScanPage(store: store, imagePath: f!.path, fiscalYear: year),
    ));
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final canCamera = _picker.supportsImageSource(ImageSource.camera);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final items = store.expenses.where((e) => e.fiscalYear == year).toList()
          ..sort((a, b) => b.date.compareTo(a.date));
        final det = items.where((e) => regimeOf(e.category) == 'det').fold<double>(0, (a, e) => a + e.net);
        final ded = items.where((e) => regimeOf(e.category) == 'ded').fold<double>(0, (a, e) => a + e.net);
        final toCheck = items.where((e) => e.category == 'ND').length;
        return Scaffold(
          appBar: AppBar(
            title: const Text('730 Scan'),
            actions: [
              DropdownButton<int>(
                value: year,
                underline: const SizedBox.shrink(),
                items: [for (final y in store.years) DropdownMenuItem(value: y, child: Text('Spese $y'))],
                onChanged: (v) => setState(() => year = v ?? year),
              ),
              IconButton(
                tooltip: 'Persone',
                icon: const Icon(Icons.people_outline),
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PeoplePage(store: store))),
              ),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                children: [
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    _Metric('Detraibili (netto rimborsi)', '${euro(det)} €'),
                    _Metric('Deducibili', '${euro(ded)} €'),
                    _Metric('Documenti', '${items.length}'),
                    if (toCheck > 0) _Metric('Da classificare', '$toCheck', warn: true),
                  ]),
                  const SizedBox(height: 12),
                  if (items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Column(children: [
                        Icon(Icons.receipt_long_outlined, size: 48),
                        SizedBox(height: 12),
                        Text('Fotografa il primo scontrino', style: TextStyle(fontSize: 18)),
                        SizedBox(height: 6),
                        Text('La lettura avviene sul dispositivo: nessun dato esce dal telefono o dal PC.',
                            textAlign: TextAlign.center),
                      ]),
                    ),
                  for (final e in items) _ExpenseTile(store: store, e: e),
                ],
              ),
            ),
          ),
          floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
          floatingActionButton: Row(mainAxisSize: MainAxisSize.min, children: [
            if (canCamera)
              FloatingActionButton.extended(
                heroTag: 'cam',
                onPressed: () => _pick(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Scatta'),
              ),
            if (canCamera) const SizedBox(width: 12),
            FloatingActionButton.extended(
              heroTag: 'gal',
              onPressed: () => _pick(ImageSource.gallery),
              icon: const Icon(Icons.photo_outlined),
              label: Text(canCamera ? 'Galleria' : 'Apri immagine'),
            ),
          ]),
        );
      },
    );
  }
}

class _Metric extends StatelessWidget {
  final String label, value;
  final bool warn;
  const _Metric(this.label, this.value, {this.warn = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 150),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warn ? cs.errorContainer : cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 2),
        Text(value, style: Theme.of(context).textTheme.titleLarge),
      ]),
    );
  }
}

class _ExpenseTile extends StatelessWidget {
  final Store store;
  final Expense e;
  const _ExpenseTile({required this.store, required this.e});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final who = store.personName(e.cf);
    final cat = e.category == 'ND' ? 'Da classificare' : (CAT_META[e.category]?.label.split(' - ').first ?? e.category);
    final img = e.imageFile;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: img != null && File(img).existsSync()
            ? ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.file(File(img), width: 44, height: 44, fit: BoxFit.cover, cacheWidth: 120),
              )
            : const Icon(Icons.receipt_outlined),
        title: Text(e.supplier.isEmpty ? (docTypes[e.type] ?? e.type) : e.supplier,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text([isoToIt(e.date), if (who.isNotEmpty) who].join(' · ')),
        trailing:
            Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${euro(e.net)} €', style: const TextStyle(fontWeight: FontWeight.w600)),
          Text(cat, style: TextStyle(fontSize: 12, color: e.category == 'ND' ? cs.error : cs.primary)),
        ]),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => VerifyPage(store: store, expense: e),
        )),
      ),
    );
  }
}
