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
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final p = c.pal;
        // intestazione chiara sopra ogni campo, come nel resto dell'app; spiegazioni intere sotto
        Widget help(String t) => Padding(
            padding: const EdgeInsets.only(top: 5), child: Text(t, style: TextStyle(fontSize: 12.5, color: p.muted)));
        Widget gap() => const SizedBox(height: 14);
        Widget swTitle(String t) =>
            Text(t, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.ink));
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('SCHEDA PERSONA',
                      style:
                          TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: p.primary)),
                  const SizedBox(height: 2),
                  Text(x.name.isNotEmpty ? x.name : 'Senza nome',
                      style: TextStyle(fontFamily: fontHead, fontSize: 21, fontWeight: FontWeight.w600, color: p.ink)),
                  CfText(x.cf, style: TextStyle(fontSize: 14, color: p.muted)),
                ]),
              ),
              Divider(height: 18, color: p.line),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const FieldLabel('Nome'),
                    TextField(controller: n, decoration: const InputDecoration(hintText: 'Come vuoi chiamarla')),
                    gap(),
                    const FieldLabel('Ruolo nella dichiarazione'),
                    DropdownButtonFormField<String>(
                      initialValue: relLabels.containsKey(rel) ? rel : '',
                      isExpanded: true,
                      items: [for (final r in relLabels.entries) DropdownMenuItem(value: r.key, child: Text(r.value))],
                      onChanged: (v) => set(() => rel = v ?? ''),
                    ),
                    if (rel == 'fig' || rel == 'con' || rel == 'alt') ...[
                      gap(),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: dis,
                        title: swTitle('Disabilità accertata (art. 3 L. 104/92)'),
                        onChanged: (v) => set(() => dis = v),
                      ),
                    ],
                    if (rel == 'fig') ...[
                      gap(),
                      const FieldLabel('Ripartizione della detrazione'),
                      PickChips<int>(
                        items: const [(100, '100% a carico del dichiarante'), (50, '50% con l’altro genitore')],
                        selected: quota,
                        onPick: (v) => set(() => quota = v),
                      ),
                    ],
                    if (rel == 'alt') ...[
                      gap(),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: conv,
                        title: swTitle('Convive con il dichiarante'),
                        subtitle: Text('Dal 2025 genitori e nonni sono a carico solo se conviventi',
                            style: TextStyle(fontSize: 12.5, color: p.muted)),
                        onChanged: (v) => set(() => conv = v),
                      ),
                    ],
                    if (rel == 'con' || rel == 'fig' || rel == 'alt') ...[
                      gap(),
                      FieldLabel('Reddito $year in euro (facoltativo)'),
                      TextField(
                        controller: income,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: TextStyle(fontFamily: fontMono),
                        decoration: const InputDecoration(hintText: '0'),
                      ),
                      help('A carico solo fino a 2.840,51 € di reddito (4.000 € per i figli fino a 24 anni).'),
                    ],
                    gap(),
                    const FieldLabel('Data di nascita'),
                    TextField(
                      controller: birth,
                      keyboardType: TextInputType.datetime,
                      style: TextStyle(fontFamily: fontMono),
                      decoration: const InputDecoration(hintText: 'gg/mm/aaaa'),
                    ),
                    help('Ricavata dal codice fiscale: correggila solo se serve.'),
                  ]),
                ),
              ),
              Divider(height: 1, color: p.line),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 16, 12),
                child: Row(children: [
                  TextButton(
                    onPressed: () => Navigator.pop(c, 'remove'),
                    style: TextButton.styleFrom(foregroundColor: p.bad),
                    child: const Text('Togli'),
                  ),
                  const Spacer(),
                  TextButton(onPressed: () => Navigator.pop(c), child: const Text('Annulla')),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: () => Navigator.pop(c, 'save'), child: const Text('Salva')),
                ]),
              ),
            ]),
          ),
        );
      }),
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
