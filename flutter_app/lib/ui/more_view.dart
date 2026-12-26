import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../data/backup.dart';
import '../data/calc.dart';
import '../data/learn.dart';
import '../data/models.dart';
import '../data/store.dart';
import 'pick.dart';
import 'theme.dart';
import 'widgets.dart';

// Lavoro pesante (foto in base64, cifratura) in un isolate a parte, per non bloccare lo schermo.
// Funzioni di primo livello: la chiusura non deve portarsi dietro lo stato del widget.
Future<Uint8List> _makeBackup(List<Expense> expenses, List<Person> people, List<CalcProfile> profiles, String pass) =>
    Isolate.run(() {
      var json = buildBackupJson(expenses, people, readImageFile, profiles: profiles);
      if (pass.isNotEmpty) json = encryptBackup(json, pass);
      return Uint8List.fromList(utf8.encode(json));
    });

Future<BackupContent> _openBackup(String text, String? pass) => Isolate.run(() => readBackup(text, password: pass));

/// Altro: aspetto dell'app, archivio, backup e ripristino.
class MoreView extends StatefulWidget {
  final Store store;
  const MoreView({super.key, required this.store});

  @override
  State<MoreView> createState() => _MoreViewState();
}

class _MoreViewState extends State<MoreView> {
  String? busy;

  Store get store => widget.store;

  void _say(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// Chiede una password. [create]: per un nuovo backup (facoltativa, almeno 8 caratteri).
  Future<String?> _askPassword({required bool create, bool wrong = false}) {
    final c = TextEditingController();
    String? err = wrong ? 'Password errata, riprova' : null;
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(create ? 'Proteggere il backup?' : 'Backup cifrato'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(create
                ? 'Con una password il file è cifrato come nella web app: senza password nessuno può leggerlo. '
                    'Se la dimentichi il backup non si apre più.'
                : 'Scrivi la password usata quando hai salvato il backup.'),
            const SizedBox(height: 12),
            TextField(
              controller: c,
              autofocus: true,
              obscureText: true,
              decoration: InputDecoration(labelText: 'Password', errorText: err),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annulla')),
            if (create) TextButton(onPressed: () => Navigator.pop(ctx, ''), child: const Text('Senza password')),
            FilledButton(
              onPressed: () {
                if (c.text.length < (create ? 8 : 1)) {
                  set(() => err = create ? 'Almeno 8 caratteri' : 'Scrivi la password');
                  return;
                }
                Navigator.pop(ctx, c.text);
              },
              child: Text(create ? 'Cifra e salva' : 'Apri'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _export() async {
    if (store.expenses.isEmpty && store.people.isEmpty) return _say('Niente da salvare: l’archivio è vuoto');
    final pass = await _askPassword(create: true);
    if (pass == null) return;
    setState(() => busy = 'Preparo il backup…');
    try {
      final bytes = await _makeBackup([...store.expenses], [...store.people], [...store.profiles.values], pass);
      final d = DateTime.now();
      final stamp = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final name = '730scan_backup_${pass.isNotEmpty ? 'cifrato_' : ''}$stamp.json';
      if (mounted) setState(() => busy = 'Scegli dove salvarlo…');
      final uri = await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: 'application/json');
      if (uri != null) {
        await store.markBackup();
        _say(pass.isNotEmpty ? 'Backup cifrato salvato' : 'Backup salvato');
      }
    } catch (e) {
      _say('Backup non riuscito: $e');
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  Future<void> _import() async {
    final files = await pickAny(const ['json']);
    if (files.isEmpty) return;
    final picked = files.first;
    setState(() => busy = 'Leggo il backup…');
    try {
      final text = utf8.decode(await picked.readAsBytes(), allowMalformed: true);
      String? pass;
      BackupContent? c;
      var wrong = false;
      while (c == null) {
        try {
          c = await _openBackup(text, pass);
        } on NeedsPassword catch (e) {
          if (mounted) setState(() => busy = null);
          pass = await _askPassword(create: false, wrong: wrong || e.wrong);
          if (pass == null) return;
          wrong = true;
          if (mounted) setState(() => busy = 'Decifro il backup…');
        }
      }
      final content = c;
      final fresh = content.expenses.where((e) => !store.expenses.any((x) => x.id == e.id)).length;
      if (mounted) setState(() => busy = null);
      if (!mounted) return;
      final have = store.expenses.length;
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Ripristinare il backup?'),
          content: Text('Nel file ci sono ${content.expenses.length} documenti e ${content.people.length} persone; '
              'qui ne hai $have.\n\n'
              '• Aggiungi: entrano i $fresh documenti che mancano, quelli che hai restano come sono.\n'
              '• Sostituisci: i $have documenti di qui vengono tolti e restano solo quelli del backup. '
              'Le persone restano.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annulla')),
            if (have > 0)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'replace'),
                style: TextButton.styleFrom(foregroundColor: Theme.of(ctx).colorScheme.error),
                child: const Text('Sostituisci tutto'),
              ),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'add'), child: const Text('Aggiungi')),
          ],
        ),
      );
      if (choice == null || !mounted) return;
      if (choice == 'replace') {
        final sure = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Sostituire tutti i documenti?'),
            content: Text('I $have documenti di questo dispositivo e le loro foto verranno cancellati. '
                'Se non hai un backup di questi dati, annulla e salvalo prima.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annulla')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sostituisci')),
            ],
          ),
        );
        if (sure != true) return;
      }
      setState(() => busy = 'Salvo i documenti…');
      final (docs, ppl) = await store.importBackup(content, replace: choice == 'replace');
      _say(choice == 'replace'
          ? 'Documenti sostituiti: ora sono $docs, più $ppl persone nuove'
          : 'Aggiunti $docs documenti e $ppl persone');
    } on FormatException catch (e) {
      _say('Backup non leggibile: ${e.message}');
    } catch (e) {
      _say('Backup non leggibile: $e');
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  /// Quanto la lettura ci azzecca: proposta della lettura confrontata con quello che hai salvato.
  Widget _readCard(BuildContext context, Widget Function(String) title) {
    final p = context.pal;
    final st = readStats(store.expenses);
    String pc(int a, int b) => b == 0 ? '—' : '${(a * 100 / b).round()}%';
    return CardBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        title('Precisione della lettura'),
        const SizedBox(height: 6),
        if (st.docs == 0)
          Text(
              'Qui vedrai quanto la lettura automatica ci azzecca, campo per campo, confrontando quello che propone '
              'con quello che salvi. Si conta dai prossimi documenti fotografati o caricati.',
              style: TextStyle(color: p.muted))
        else ...[
          Text(
              'Su ${st.docs} ${st.docs == 1 ? 'documento letto' : 'documenti letti'}, '
              '${st.perfect} ${st.perfect == 1 ? 'è stato salvato' : 'sono stati salvati'} senza correzioni '
              '(${pc(st.perfect, st.docs)}). Percentuale di campi giusti:',
              style: TextStyle(color: p.muted)),
          const SizedBox(height: 6),
          for (final f in readFields)
            if (st.fields[f] case (final ok, final tot) when tot > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  Expanded(child: Text(readFieldLabels[f]!)),
                  Text('$ok su $tot  ', style: TextStyle(fontSize: 12.5, color: p.muted)),
                  SizedBox(
                    width: 48,
                    child: Text(pc(ok, tot),
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            fontFamily: fontMono, fontWeight: FontWeight.w600, color: ok == tot ? p.primary : p.ink)),
                  ),
                ]),
              ),
          if (st.learnedTot > 0) ...[
            const SizedBox(height: 8),
            Text(
                'Memoria dei fornitori: ${st.learnedTot} ${st.learnedTot == 1 ? 'campo corretto' : 'campi corretti'} '
                'in automatico come le volte precedenti, ${st.learnedOk} ${st.learnedOk == 1 ? 'confermato' : 'confermati'} da te.',
                style: TextStyle(fontSize: 12.5, color: p.muted)),
          ],
        ],
        const SizedBox(height: 6),
        Text('I conti si fanno solo su questo dispositivo e non escono da qui.',
            style: TextStyle(fontSize: 12, color: p.muted)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget title(String t) =>
        Text(t, style: TextStyle(fontFamily: fontHead, fontSize: 22, fontWeight: FontWeight.w600, color: p.ink));
    return ListView(padding: const EdgeInsets.all(12), children: [
      CardBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          title('Aspetto'),
          const SizedBox(height: 10),
          const FieldLabel('Stile'),
          PickChips<String>(
            items: const [('classico', 'Classico'), ('registro', 'Registro')],
            selected: store.style,
            onPick: store.setStyle,
          ),
          const SizedBox(height: 12),
          const FieldLabel('Tema'),
          PickChips<String>(
            items: const [('auto', 'Come il sistema'), ('light', 'Chiaro'), ('dark', 'Scuro')],
            selected: store.look,
            onPick: store.setLook,
          ),
          const SizedBox(height: 12),
          const FieldLabel('Colore principale'),
          Wrap(spacing: 10, runSpacing: 8, children: [
            for (final en in Palette.accentsFor(store.style).entries)
              Tooltip(
                message: en.value.$3,
                child: Semantics(
                  button: true,
                  selected: store.accent == en.key,
                  label: en.value.$3,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => store.setAccent(en.key),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Theme.of(context).brightness == Brightness.dark ? en.value.$2.$1 : en.value.$1.$1,
                        border: Border.all(
                            color: store.accent == en.key ? p.ink : p.line, width: store.accent == en.key ? 3 : 1),
                      ),
                      child: store.accent == en.key
                          ? Icon(Icons.check,
                              size: 20,
                              color: Theme.of(context).brightness == Brightness.dark ? en.value.$2.$2 : en.value.$1.$2)
                          : null,
                    ),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 12),
          const FieldLabel('Dimensione del testo'),
          PickChips<String>(
            items: const [('m', 'Normale'), ('l', 'Grande'), ('xl', 'Molto grande')],
            selected: store.textSize,
            onPick: store.setTextSize,
          ),
          if (store.look != 'auto' || store.accent != 'teal' || store.textSize != 'm' || store.style != 'classico')
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () async {
                  await store.setLook('auto');
                  await store.setAccent('teal');
                  await store.setTextSize('m');
                  await store.setStyle('classico');
                },
                child: const Text('Ripristina l’aspetto originale'),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      _readCard(context, title),
      const SizedBox(height: 12),
      CardBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          title('Backup e ripristino'),
          const SizedBox(height: 6),
          Text(
              'Il file è lo stesso della web app: puoi salvare qui e aprire là, o il contrario. '
              'Contiene documenti, foto e persone.',
              style: TextStyle(color: p.muted)),
          const SizedBox(height: 12),
          if (busy != null)
            Row(children: [
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 10),
              Expanded(child: Text(busy!)),
            ])
          else
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                onPressed: _export,
                icon: const Icon(Icons.save_alt, size: 18),
                label: const Text('Salva backup'),
              ),
              OutlinedButton.icon(
                onPressed: _import,
                icon: const Icon(Icons.restore, size: 18),
                label: const Text('Ripristina da backup'),
              ),
            ]),
        ]),
      ),
      const SizedBox(height: 12),
      CardBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          title('Archivio'),
          const SizedBox(height: 6),
          Text(
              '${store.expenses.length} documenti e ${store.people.length} persone, salvati solo su questo dispositivo.',
              style: TextStyle(color: p.muted)),
          const SizedBox(height: 4),
          SelectableText(store.dir.path, style: TextStyle(fontFamily: fontMono, fontSize: 12, color: p.muted)),
        ]),
      ),
      const SizedBox(height: 12),
      Text('Calcolo 730, esportazione PDF e CSV e controllo con il precompilato sono nelle schede Calcolo e Report.',
          style: TextStyle(color: p.muted, fontSize: 12.5)),
    ]);
  }
}
