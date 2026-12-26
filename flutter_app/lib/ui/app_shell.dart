import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/models.dart';
import '../data/store.dart';
import 'docs_view.dart';
import 'calc_view.dart';
import 'more_view.dart';
import 'people_view.dart';
import 'report_view.dart';
import 'scan_panel.dart';
import 'pick.dart';
import 'theme.dart';
import 'verify_panel.dart';

/// Larghezza oltre la quale si usa la disposizione da PC (menu a sinistra, elenco e documento affiancati).
const wideBreakpoint = 1000.0;

class AppShell extends StatefulWidget {
  final Store store;
  final ImagePicker? picker; // sostituibile nei test
  const AppShell({super.key, required this.store, this.picker});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int tab = 0; // 0 documenti, 1 report, 2 persone, 3 altro
  late int year = widget.store.years.first;
  String? selectedId; // documento aperto nel pannello di destra (PC)
  String? scanning; // foto in lettura nel pannello di destra (PC)
  bool scanningHand = false; // la foto in lettura è scritta a mano
  Expense? draft; // documento appena letto, da verificare (PC)
  int? draftMs;
  late final ImagePicker picker = widget.picker ?? ImagePicker();

  Store get store => widget.store;

  /// Nuovo documento: foto, galleria, PDF o inserimento a mano. Con [source] si salta la scelta.
  /// Con [source] 'hand' il documento è scritto a mano: si sceglie poi da dove prendere la foto.
  Future<void> _scan({String? source}) async {
    final canCamera = picker.supportsImageSource(ImageSource.camera);
    var src = source;
    var hand = false;
    if (src == null) {
      src = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (canCamera)
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Scatta una foto'),
                onTap: () => Navigator.pop(c, 'camera'),
              ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Scegli dalla galleria'),
              onTap: () => Navigator.pop(c, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: const Text('Apri un PDF'),
              subtitle: const Text('Fatture e ricevute scaricate, anche scansioni'),
              onTap: () => Navigator.pop(c, 'file'),
            ),
            ListTile(
              leading: const Icon(Icons.draw_outlined),
              title: const Text('Documento scritto a mano'),
              subtitle: const Text('Ricevute compilate a penna: lettura adatta alla calligrafia'),
              onTap: () => Navigator.pop(c, 'hand'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_note),
              title: const Text('Inserisci senza foto'),
              onTap: () => Navigator.pop(c, 'manual'),
            ),
            const SizedBox(height: 8),
          ]),
        ),
      );
      if (src == null) return;
    }
    if (src == 'manual') return _manual();
    if (src == 'hand') {
      hand = true;
      if (!mounted) return;
      src = canCamera
          ? await showModalBottomSheet<String>(
              context: context,
              showDragHandle: true,
              builder: (c) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const ListTile(
                      title: Text('Documento scritto a mano', style: TextStyle(fontWeight: FontWeight.w600))),
                  ListTile(
                    leading: const Icon(Icons.photo_camera_outlined),
                    title: const Text('Scatta una foto'),
                    onTap: () => Navigator.pop(c, 'camera'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.photo_library_outlined),
                    title: const Text('Scegli dalla galleria'),
                    onTap: () => Navigator.pop(c, 'gallery'),
                  ),
                  const SizedBox(height: 8),
                ]),
              ),
            )
          : 'file';
      if (src == null || !mounted) return;
    }
    String? path;
    try {
      if (src == 'file') {
        final picked = await pickAny(const ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'heic']);
        final f = picked.isEmpty ? null : picked.first;
        if (f != null) {
          path = f.path;
          if (path == null) {
            // Android: il file arriva come contenuto, lo si copia in una cartella temporanea
            final ext = (f.extension ?? 'pdf').toLowerCase();
            path =
                '${Directory.systemTemp.path}${Platform.pathSeparator}doc_${DateTime.now().microsecondsSinceEpoch}.$ext';
            await File(path).writeAsBytes(await f.readAsBytes());
          }
        }
      } else {
        final f = await picker.pickImage(
            source: src == 'camera' ? ImageSource.camera : ImageSource.gallery, requestFullMetadata: false);
        path = f?.path;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Non riesco ad aprire il file: $e')));
      }
      return;
    }
    if (path == null || !mounted) return;
    final p = path;
    final wide = MediaQuery.sizeOf(context).width >= wideBreakpoint;
    if (wide) {
      setState(() {
        tab = 0;
        scanning = p;
        scanningHand = hand;
        draft = null;
        selectedId = null;
      });
    } else {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ScanPage(store: store, imagePath: p, fiscalYear: year, hand: hand),
      ));
    }
  }

  /// Documento senza foto: si compilano i campi a mano.
  Future<void> _manual() async {
    final now = DateTime.now();
    final d = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final e = Expense(id: now.microsecondsSinceEpoch.toRadixString(36), createdAt: now, date: d, fiscalYear: year);
    final wide = MediaQuery.sizeOf(context).width >= wideBreakpoint;
    if (wide) {
      setState(() {
        tab = 0;
        scanning = null;
        draft = e;
        draftMs = null;
        selectedId = null;
      });
    } else {
      await Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => VerifyPage(store: store, expense: e, isNew: true)));
    }
  }

  void _open(Expense e) {
    final wide = MediaQuery.sizeOf(context).width >= wideBreakpoint;
    if (wide) {
      setState(() {
        selectedId = e.id;
        scanning = null;
        draft = null;
      });
    } else {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => VerifyPage(store: store, expense: e)));
    }
  }

  Widget _yearPicker() {
    final p = context.pal;
    return DropdownButtonHideUnderline(
      child: DropdownButton<int>(
        value: year,
        borderRadius: BorderRadius.circular(10),
        style: TextStyle(fontFamily: fontMono, fontSize: 14, color: p.ink, fontWeight: FontWeight.w600),
        items: [for (final y in store.years) DropdownMenuItem(value: y, child: Text('Anno $y'))],
        onChanged: (v) => setState(() => year = v ?? year),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) => box.maxWidth >= wideBreakpoint ? _wide(context) : _narrow(context),
      ),
    );
  }

  // ------------------------------------------------------------------ telefono

  Widget _narrow(BuildContext context) {
    final p = context.pal;
    final body = switch (tab) {
      1 => ReportView(store: store, year: year, onOpen: _open),
      2 => PeopleView(store: store, year: year),
      3 => MoreView(store: store),
      4 => CalcView(key: ValueKey('calc$year'), store: store, year: year, onOpenPeople: () => setState(() => tab = 2)),
      _ =>
        DocsView(store: store, year: year, onOpen: _open, onGo: (t) => setState(() => tab = t), onScan: () => _scan()),
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('730 Scan'),
        actions: [if (tab < 2 || tab == 4) _yearPicker(), const SizedBox(width: 8)],
      ),
      body: body,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: p.surface,
          border: Border(top: BorderSide(color: p.line)),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, -3))
          ],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(children: [
              _navItem(0, Icons.receipt_long_outlined, 'Documenti'),
              _navItem(1, Icons.pie_chart_outline, 'Report'),
              Expanded(
                child: Center(
                  child: Semantics(
                    button: true,
                    label: 'Scansiona',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _scan,
                      child: Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: p.primary,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                                color: p.primary.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 3))
                          ],
                        ),
                        child: Icon(Icons.document_scanner_outlined, color: p.onPrimary, size: 26),
                      ),
                    ),
                  ),
                ),
              ),
              _navItem(4, Icons.calculate_outlined, 'Calcolo'),
              _navItem(2, Icons.people_outline, 'Persone'),
              _navItem(3, Icons.more_horiz, 'Altro'),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _navItem(int i, IconData icon, String label) {
    final p = context.pal;
    final on = tab == i;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => tab = i),
        child: Column(children: [
          Container(height: 3, width: 36, color: on ? p.primary : Colors.transparent),
          const Spacer(),
          Icon(icon, size: 22, color: on ? p.primary : p.muted),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label,
                style: TextStyle(
                    fontSize: 11.5, height: 1.2, fontWeight: FontWeight.w600, color: on ? p.primary : p.muted)),
          ),
          const Spacer(),
        ]),
      ),
    );
  }

  // ------------------------------------------------------------------ PC

  Widget _wide(BuildContext context) {
    final p = context.pal;
    final content = switch (tab) {
      1 => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: ReportView(
                  store: store,
                  year: year,
                  wide: true,
                  onOpen: (e) {
                    setState(() => tab = 0);
                    _open(e);
                  })),
        ),
      2 => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900), child: PeopleView(store: store, year: year)),
        ),
      4 => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1300),
            child: CalcView(
                key: ValueKey('calc$year'),
                store: store,
                year: year,
                wide: true,
                onOpenPeople: () => setState(() => tab = 2)),
          ),
        ),
      3 => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 700), child: MoreView(store: store)),
        ),
      _ => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 430,
            child: DocsView(
                store: store,
                year: year,
                onOpen: _open,
                selectedId: selectedId,
                onGo: (t) => setState(() => tab = t),
                onScan: () => _scan()),
          ),
          VerticalDivider(width: 1, color: p.line),
          Expanded(child: _detail()),
        ]),
    };
    return Scaffold(
      body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          width: 210,
          decoration: BoxDecoration(color: p.surface, border: Border(right: BorderSide(color: p.line))),
          padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('730 Scan',
                style: TextStyle(fontFamily: fontHead, fontSize: 26, fontWeight: FontWeight.w600, color: p.primary)),
            Text('Spese detraibili e deducibili', style: TextStyle(fontFamily: fontMono, fontSize: 11, color: p.muted)),
            const SizedBox(height: 18),
            _yearPicker(),
            const SizedBox(height: 10),
            _railItem(0, Icons.receipt_long_outlined, 'Documenti'),
            _railItem(1, Icons.pie_chart_outline, 'Report'),
            _railItem(4, Icons.calculate_outlined, 'Calcolo 730'),
            _railItem(2, Icons.people_outline, 'Persone'),
            _railItem(3, Icons.more_horiz, 'Altro'),
            const Spacer(),
            FilledButton.icon(
              onPressed: () => _scan(source: 'file'),
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('Apri foto o PDF'),
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () => _scan(source: 'hand'),
              icon: const Icon(Icons.draw_outlined),
              label: const Text('Scritto a mano'),
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () => _scan(source: 'manual'),
              icon: const Icon(Icons.edit_note),
              label: const Text('Senza foto'),
            ),
            const SizedBox(height: 8),
            Text('La lettura avviene su questo PC: nessun dato esce in rete.',
                style: TextStyle(fontSize: 11.5, color: p.muted)),
          ]),
        ),
        Expanded(child: content),
      ]),
    );
  }

  Widget _railItem(int i, IconData icon, String label) {
    final p = context.pal;
    final on = tab == i;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: on ? p.tint : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => tab = i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(children: [
              Icon(icon, size: 20, color: on ? p.primary : p.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w600, color: on ? p.primary : p.ink)),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _detail() {
    final p = context.pal;
    final s = scanning;
    if (s != null) {
      return ScanPanel(
        key: ValueKey(s),
        store: store,
        imagePath: s,
        fiscalYear: year,
        hand: scanningHand,
        onRead: (e, ms) => setState(() {
          scanning = null;
          draft = e;
          draftMs = ms;
        }),
        onCancel: () => setState(() => scanning = null),
      );
    }
    final d = draft;
    if (d != null) {
      return VerifyPanel(
        key: ValueKey('new-${d.id}'),
        store: store,
        expense: d,
        isNew: true,
        readMs: draftMs,
        onClose: (saved) => setState(() {
          draft = null;
          if (saved) selectedId = d.id;
        }),
      );
    }
    Expense? e;
    for (final x in store.expenses) {
      if (x.id == selectedId) e = x;
    }
    if (e == null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.receipt_long_outlined, size: 44, color: p.muted),
          const SizedBox(height: 10),
          Text('Scegli un documento dall’elenco', style: TextStyle(fontWeight: FontWeight.w600, color: p.muted)),
          const SizedBox(height: 4),
          Text('oppure apri la foto di uno nuovo.', style: TextStyle(color: p.muted)),
        ]),
      );
    }
    return VerifyPanel(
      key: ValueKey(e.id),
      store: store,
      expense: e,
      onClose: (_) => setState(() => selectedId = null),
    );
  }
}
