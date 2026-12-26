import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/report.dart';
import '../data/store.dart';
import 'format.dart';
import '../core/calc/sim730.dart' show cfBirth, personBirth, notCaricoReason;
import '../data/calc.dart' show famPerson;
import 'calc_view.dart' show figlioSpiegazione;
import 'theme.dart';
import 'widgets.dart';

/// Persone note: codici fiscali della famiglia, con nome e ruolo.
/// Entrano anche da sole quando salvi un documento con un codice fiscale nuovo.
class PeopleView extends StatefulWidget {
  final Store store;
  final int? year;
  const PeopleView({super.key, required this.store, this.year});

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
    final year = widget.year ?? store.years.first;
    final n = TextEditingController(text: x.name);
    var rel = x.rel;
    var dis = x.dis;
    var quota = x.quota;
    var conv = x.conv;
    final inc0 = x.incomeIn(year);
    final income = TextEditingController(
        text: inc0 == null ? '' : inc0.toStringAsFixed(2).replaceAll('.', ',').replaceAll(',00', ''));
    final b0 = personBirth(x.cf, x.birth, year);
    final birth = TextEditingController(
        text: b0 == null ? '' : '${b0.d.toString().padLeft(2, '0')}/${b0.m.toString().padLeft(2, '0')}/${b0.y}');
    final res = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: CfText(x.cf, style: const TextStyle(fontSize: 18)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(controller: n, decoration: const InputDecoration(labelText: 'Nome')),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: relLabels.containsKey(rel) ? rel : '',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Ruolo nella dichiarazione'),
                items: [for (final r in relLabels.entries) DropdownMenuItem(value: r.key, child: Text(r.value))],
                onChanged: (v) => set(() => rel = v ?? ''),
              ),
              if (rel == 'fig' || rel == 'con' || rel == 'alt')
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: dis,
                  title: const Text('Disabilità accertata (art. 3 L. 104/92)', style: TextStyle(fontSize: 14)),
                  onChanged: (v) => set(() => dis = v),
                ),
              if (rel == 'fig') ...[
                const FieldLabel('Ripartizione della detrazione'),
                PickChips<int>(
                  items: const [(100, '100% a carico del dichiarante'), (50, '50% con l’altro genitore')],
                  selected: quota,
                  onPick: (v) => set(() => quota = v),
                ),
              ],
              if (rel == 'alt')
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: conv,
                  title: const Text('Convive con il dichiarante', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('Dal 2025 genitori e nonni sono a carico solo se conviventi',
                      style: TextStyle(fontSize: 12)),
                  onChanged: (v) => set(() => conv = v),
                ),
              if (rel == 'con' || rel == 'fig' || rel == 'alt') ...[
                const SizedBox(height: 10),
                TextField(
                  controller: income,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(fontFamily: fontMono),
                  decoration: InputDecoration(
                    labelText: 'Reddito nel $year (EUR, facoltativo)',
                    helperText: 'A carico solo fino a 2.840,51 € (4.000 € per i figli fino a 24 anni)',
                    helperMaxLines: 2,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: birth,
                keyboardType: TextInputType.datetime,
                style: TextStyle(fontFamily: fontMono),
                decoration: const InputDecoration(
                    labelText: 'Data di nascita', helperText: 'Ricavata dal codice fiscale: correggi se serve'),
              ),
            ]),
          ),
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
      // la data si salva solo se è diversa da quella del codice fiscale
      final iso = itToIso(birth.text.trim()) ?? '';
      final fromCf = cfBirth(x.cf, year);
      final same = fromCf != null &&
          iso == '${fromCf.y}-${fromCf.m.toString().padLeft(2, '0')}-${fromCf.d.toString().padLeft(2, '0')}';
      final incs = Map<String, double>.of(x.inc);
      final v = double.tryParse(income.text.trim().replaceAll('.', '').replaceAll(',', '.'));
      if (v == null || v < 0) {
        incs.remove('$year');
      } else {
        incs['$year'] = v;
      }
      await store.savePerson(x.copyWith(
          name: n.text.trim(), rel: rel, dis: dis, quota: quota, birth: same ? '' : iso, inc: incs, conv: conv));
    }
    if (res == 'remove') await store.removePerson(x.cf);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final year = widget.year ?? store.years.first;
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
                style: TextStyle(fontFamily: fontMono),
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
                subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CfText(x.cf, style: TextStyle(fontSize: 12.5, color: p.muted)),
                  if (x.rel.isNotEmpty || x.dis)
                    Text(
                      [
                        if (x.rel.isNotEmpty) relLabels[x.rel],
                        if (x.dis) 'disabilità',
                        if (x.rel == 'fig' && x.quota == 50) '50%',
                      ].join(' · '),
                      style: TextStyle(fontSize: 12.5, color: p.muted),
                    ),
                  if (x.rel == 'fig') Text(figlioSpiegazione(x, year), style: TextStyle(fontSize: 12, color: p.muted)),
                  if (const ['con', 'fig', 'alt'].contains(x.rel))
                    if (notCaricoReason(famPerson(x, year), year) case final why?)
                      Text('Non a carico nel $year: $why. Le sue spese restano fuori dal calcolo.',
                          style: TextStyle(fontSize: 12, color: p.bad, fontWeight: FontWeight.w600)),
                ]),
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
