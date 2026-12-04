import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/report.dart';
import '../data/store.dart';
import 'format.dart';
import 'theme.dart';
import 'widgets.dart';

/// Persone note: codici fiscali della famiglia, con nome e ruolo.
/// Entrano anche da sole quando salvi un documento con un codice fiscale nuovo.
class PeopleView extends StatefulWidget {
  final Store store;
  const PeopleView({super.key, required this.store});

  @override
  State<PeopleView> createState() => _PeopleViewState();
}

class _PeopleViewState extends State<PeopleView> {
  final name = TextEditingController();
  final cf = TextEditingController();
  String? error;

  Store get store => widget.store;

  @override
  void dispose() {
    name.dispose();
    cf.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final c = cfNormalize(cf.text);
    if (!isCfValid(c)) {
      setState(() => error = 'Il codice fiscale non è valido: controllalo.');
      return;
    }
    if (store.personByCf(c) != null) {
      setState(() => error = 'Questa persona c’è già.');
      return;
    }
    await store.savePerson(Person(name.text.trim(), c));
    name.clear();
    cf.clear();
    setState(() => error = null);
  }

  Future<void> _edit(Person x) async {
    final n = TextEditingController(text: x.name);
    var rel = x.rel;
    final res = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(x.cf, style: const TextStyle(fontFamily: fontMono, fontSize: 18)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: n, decoration: const InputDecoration(labelText: 'Nome')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: relLabels.containsKey(rel) ? rel : '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Ruolo in famiglia'),
              items: [for (final r in relLabels.entries) DropdownMenuItem(value: r.key, child: Text(r.value))],
              onChanged: (v) => set(() => rel = v ?? ''),
            ),
          ]),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, 'remove'),
              style: TextButton.styleFrom(foregroundColor: context.pal.bad),
              child: const Text('Togli'),
            ),
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Annulla')),
            FilledButton(onPressed: () => Navigator.pop(c, 'save'), child: const Text('Salva')),
          ],
        ),
      ),
    );
    if (res == 'save') {
      await store.savePerson(x.copyWith(name: n.text.trim(), rel: rel));
    }
    if (res == 'remove') await store.removePerson(x.cf);
    n.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final year = store.years.first;
    final r = YearReport(store.expenses, year: year);
    return ListView(padding: const EdgeInsets.all(12), children: [
      CardBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Persone',
              style: TextStyle(fontFamily: fontHead, fontSize: 22, fontWeight: FontWeight.w600, color: p.ink)),
          const SizedBox(height: 4),
          Text(
            'L’OCR cerca questi codici fiscali nei documenti e corregge i caratteri letti male. '
            'Quando salvi un documento con un codice nuovo, la persona si aggiunge da sola.',
            style: TextStyle(color: p.muted, fontSize: 13.5),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, box) {
            final nameF = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const FieldLabel('Nome (facoltativo)'),
              TextField(controller: name, decoration: const InputDecoration(hintText: 'Mario')),
            ]);
            final cfF = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const FieldLabel('Codice fiscale'),
              TextField(
                controller: cf,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(fontFamily: fontMono),
                decoration: const InputDecoration(hintText: 'RSSMRA85T10A562S'),
              ),
            ]);
            return box.maxWidth > 560
                ? Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(flex: 2, child: nameF),
                    const SizedBox(width: 10),
                    Expanded(flex: 3, child: cfF),
                    const SizedBox(width: 10),
                    FilledButton(onPressed: _add, child: const Text('Aggiungi')),
                  ])
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    nameF,
                    const SizedBox(height: 10),
                    cfF,
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _add, child: const Text('Aggiungi')),
                  ]);
          }),
          if (error != null) ...[const SizedBox(height: 10), Notice(error!, bad: true)],
        ]),
      ),
      const SizedBox(height: 12),
      if (store.people.isEmpty)
        CardBox(
          child: Column(children: [
            Text('Nessuna persona', style: TextStyle(fontWeight: FontWeight.w600, color: p.muted)),
            const SizedBox(height: 4),
            Text('Aggiungi almeno il tuo codice fiscale.', style: TextStyle(color: p.muted)),
          ]),
        )
      else
        CardBox(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            for (final x in store.people) ...[
              ListTile(
                onTap: () => _edit(x),
                title: Text(x.name.isEmpty ? 'Senza nome' : x.name,
                    style: TextStyle(fontWeight: FontWeight.w600, color: x.name.isEmpty ? p.muted : p.ink)),
                subtitle: Text(
                  '${x.cf}${x.rel.isEmpty ? '' : ' · ${relLabels[x.rel]}'}',
                  style: TextStyle(fontFamily: fontMono, fontSize: 12.5, color: p.muted),
                ),
                trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Money(r.personTotal(x.cf), size: 14, color: p.primary),
                      Text('${r.docs.where((e) => e.cf == x.cf).length} doc. nel $year',
                          style: TextStyle(fontSize: 11.5, color: p.muted)),
                    ]),
              ),
              if (x != store.people.last) Divider(height: 1, color: p.line, indent: 16, endIndent: 16),
            ],
          ]),
        ),
    ]);
  }
}
