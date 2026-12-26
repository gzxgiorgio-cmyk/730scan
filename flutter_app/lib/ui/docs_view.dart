import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/report.dart';
import '../data/store.dart';
import 'format.dart';
import 'theme.dart';
import 'widgets.dart';

const _months = [
  'Gennaio', 'Febbraio', 'Marzo', 'Aprile', 'Maggio', 'Giugno', //
  'Luglio', 'Agosto', 'Settembre', 'Ottobre', 'Novembre', 'Dicembre',
];

/// Archivio: riepilogo dell'anno a forma di scontrino, ricerca e documenti divisi per mese.
class DocsView extends StatefulWidget {
  final Store store;
  final int year;
  final ValueChanged<Expense> onOpen;
  final String? selectedId;

  /// Per la guida dei primi passi: apre una scheda (2 Persone, 3 Altro, 4 Calcolo) o la scansione.
  final ValueChanged<int>? onGo;
  final VoidCallback? onScan;
  const DocsView(
      {super.key,
      required this.store,
      required this.year,
      required this.onOpen,
      this.selectedId,
      this.onGo,
      this.onScan});

  @override
  State<DocsView> createState() => _DocsViewState();
}

class _DocsViewState extends State<DocsView> {
  bool detail = false;
  bool guideOpen = false; // con documenti già salvati la guida resta chiusa su una riga
  String query = '';

  bool _match(Expense e) {
    if (query.isEmpty) return true;
    final hay = [
      e.supplier,
      e.summary,
      e.note,
      docTypes[e.type] ?? '',
      catName(e.category),
      shortCat(e.category),
      widget.store.personName(e.cf),
      isoToIt(e.date),
      euro(e.amount),
    ].join(' ').toLowerCase();
    return query.toLowerCase().split(RegExp(r'\s+')).every(hay.contains);
  }

  /// Totali della ricerca: per ogni persona trovata, il totale dell'anno oltre ai totali per mese più sotto.
  Widget _searchTotals(BuildContext context, List<Expense> items) {
    final p = context.pal;
    final per = <String, (double, double, int)>{};
    for (final e in items) {
      final (net, spent, n) = per[e.cf] ?? (0.0, 0.0, 0);
      per[e.cf] = (net + e.net, spent + e.amount, n + 1);
    }
    final keys = per.keys.toList()..sort((a, b) => widget.store.personName(a).compareTo(widget.store.personName(b)));
    String who(String cf) {
      final n = widget.store.personName(cf);
      return n.isNotEmpty ? n : (cf.isEmpty ? 'Senza persona' : cf);
    }

    return Paper(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Kicker(
            items.isEmpty
                ? 'Nessun documento trovato'
                : 'Ricerca · ${items.length} ${items.length == 1 ? 'documento' : 'documenti'} nel ${widget.year}',
            color: p.primary),
        if (items.isNotEmpty) ...[
          const SizedBox(height: 4),
          for (final k in keys)
            SumLine('Totale ${widget.year} · ${who(k)}', per[k]!.$1, count: '${per[k]!.$3}', strong: keys.length == 1),
          if (keys.length > 1)
            SumLine('Totale ${widget.year} della ricerca', items.fold(0.0, (a, e) => a + e.net), strong: true),
          Text(
              'Importi ammessi (al netto dei rimborsi); speso in tutto ${euro(items.fold(0.0, (a, e) => a + e.amount))}. '
              'Sotto, gli stessi documenti divisi per mese.',
              style: TextStyle(fontSize: 12, color: p.muted)),
        ],
      ]),
    );
  }

  /// Primi passi per chi apre l'app la prima volta; sparisce quando sono fatti tutti o se la si nasconde.
  Widget? _guide(BuildContext context) {
    final st = widget.store;
    if (st.guideHidden) return null;
    final p = context.pal;
    final prof = st.profiles['${widget.year}'];
    final steps = [
      (
        st.people.any((x) => x.rel == 'dich'),
        'Chi c’è in famiglia',
        'In Persone aggiungi te e i familiari con il codice fiscale, e indica chi è il dichiarante.',
        'Persone',
        () => widget.onGo?.call(2),
      ),
      (
        st.expenses.isNotEmpty,
        'La prima spesa',
        'Fotografa uno scontrino o una fattura: data, importo e persona si leggono da soli, tu controlli.',
        'Scansiona',
        () => widget.onScan?.call(),
      ),
      (
        prof != null && prof.number('s-income') + prof.number('s-altri') > 0,
        'Il reddito',
        'Nel Calcolo carica la CU (il riepilogo annuale del datore di lavoro o dell’INPS) o scrivi il reddito.',
        'Calcolo',
        () => widget.onGo?.call(4),
      ),
      (
        st.lastBackup != 0,
        'Il backup',
        'I dati stanno solo su questo dispositivo: salvane una copia da Altro, per non perderli.',
        'Altro',
        () => widget.onGo?.call(3),
      ),
    ];
    if (steps.every((s) => s.$1)) return null;
    final left = steps.where((s) => !s.$1).length;
    if (st.expenses.isNotEmpty && !guideOpen) {
      return CardBox(
        padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
        child: Row(children: [
          Icon(Icons.flag_outlined, size: 18, color: p.primary),
          const SizedBox(width: 8),
          Expanded(
              child: Text('Per iniziare: ${left == 1 ? 'manca un passo' : 'mancano $left passi'}',
                  style: const TextStyle(fontWeight: FontWeight.w600))),
          TextButton(onPressed: () => setState(() => guideOpen = true), child: const Text('Mostra')),
        ]),
      );
    }
    return CardBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Kicker('Per iniziare', color: p.primary)),
          TextButton(
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: () async {
              await st.hideGuide();
              if (mounted) setState(() {});
            },
            child: const Text('Nascondi'),
          ),
        ]),
        Text('L’anno in alto è quello delle spese: le spese del ${widget.year} vanno nel 730 del ${widget.year + 1}.',
            style: TextStyle(fontSize: 12.5, color: p.muted)),
        const SizedBox(height: 6),
        for (final (i, (done, title, text, action, go)) in steps.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: done ? p.primary : p.tint, shape: BoxShape.circle),
                child: done
                    ? Icon(Icons.check, size: 15, color: p.onPrimary)
                    : Text('${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.primary)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: done ? p.muted : p.ink,
                          decoration: done ? TextDecoration.lineThrough : null)),
                  if (!done) Text(text, style: TextStyle(fontSize: 12.5, color: p.muted)),
                ]),
              ),
              if (!done)
                TextButton(
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  onPressed: go,
                  child: Text(action),
                ),
            ]),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final r = YearReport(widget.store.expenses, year: widget.year);
    final items = r.docs.where(_match).toList()..sort((a, b) => b.date.compareTo(a.date));
    final groups = <String, List<Expense>>{};
    for (final e in items) {
      final m = int.tryParse(e.date.length >= 7 ? e.date.substring(5, 7) : '') ?? 0;
      final y = e.date.length >= 4 ? e.date.substring(0, 4) : '';
      groups.putIfAbsent(m >= 1 ? '${_months[m - 1]} $y' : 'Senza data', () => []).add(e);
    }
    final reminder = widget.store.backupReminder;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        if (_guide(context) case final g?) ...[g, const SizedBox(height: 10)],
        if (reminder != null && widget.store.lastBackup != 0) ...[Notice(reminder), const SizedBox(height: 10)],
        Paper(
          child: Builder(builder: (context) {
            final p = context.pal; // colori di dentro il riepilogo
            return InkWell(
              onTap: () => setState(() => detail = !detail),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Kicker('Anno di competenza ${widget.year}', color: p.primary),
                const SizedBox(height: 6),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Kicker('Detraibili'),
                      FittedBox(fit: BoxFit.scaleDown, child: Money(r.detTotal, size: 30, color: p.primary)),
                    ]),
                  ),
                  if (r.dedTotal > 0)
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      const Kicker('Deducibili'),
                      FittedBox(fit: BoxFit.scaleDown, child: Money(r.dedTotal, size: 18, color: p.ded)),
                    ]),
                  if (r.toClassify > 0) ...[
                    const SizedBox(width: 14),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Kicker('Da classificare', color: p.accent),
                      FittedBox(fit: BoxFit.scaleDown, child: Money(r.toClassify, size: 18, color: p.accent)),
                    ]),
                  ],
                ]),
                const SizedBox(height: 6),
                if (detail) ...[
                  Divider(color: p.line, height: 18),
                  for (final en in YearReport.ordered(r.det))
                    SumLine('${shortCat(en.key)} · ${catName(en.key)}', en.value.sum, count: '${en.value.count}'),
                  if (r.refundedDet > 0) SumLine('di cui rimborsato (già sottratto)', r.refundedDet, color: p.muted),
                  for (final en in YearReport.ordered(r.ded))
                    SumLine('${shortCat(en.key)} · ${catName(en.key)}', en.value.sum,
                        count: '${en.value.count}', color: p.ded),
                  Divider(color: p.line, height: 18),
                  SumLine('Totale speso', r.spent),
                  SumLine('Non ammesso', r.notAdmitted),
                  SumLine('Rimborsato', r.refunded),
                ],
                Row(children: [
                  Expanded(
                    child: Text('${r.docs.length} documenti',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: fontMono, fontSize: 12, color: p.muted)),
                  ),
                  Flexible(
                    child: Text(detail ? 'Nascondi dettaglio' : 'Dettaglio per rigo',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.primary)),
                  ),
                  Icon(detail ? Icons.expand_less : Icons.expand_more, size: 18, color: p.primary),
                ]),
              ]),
            );
          }),
        ),
        if (r.docs.length >= 6)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 4),
            child: TextField(
              onChanged: (v) => setState(() => query = v.trim()),
              decoration: InputDecoration(
                hintText: 'Cerca nei documenti…',
                prefixIcon: const Icon(Icons.search, size: 20),
                fillColor: p.surface,
              ),
            ),
          ),
        if (r.docs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Column(children: [
              Text('Nessun documento', style: TextStyle(fontWeight: FontWeight.w600, color: p.muted, fontSize: 16)),
              const SizedBox(height: 6),
              Text('Fotografa uno scontrino con il pulsante Scansiona.',
                  textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
            ]),
          ),
        if (query.isNotEmpty) _searchTotals(context, items),
        for (final g in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
            child: Row(children: [
              Kicker(g.key, color: p.primary),
              const Spacer(),
              Money(g.value.fold(0.0, (a, e) => a + e.net), size: 12, color: p.muted, weight: FontWeight.w500),
            ]),
          ),
          for (final e in g.value)
            DocRow(store: widget.store, e: e, selected: e.id == widget.selectedId, onTap: () => widget.onOpen(e)),
        ],
      ],
    );
  }
}

class DocRow extends StatelessWidget {
  final Store store;
  final Expense e;
  final bool selected;
  final VoidCallback onTap;
  const DocRow({super.key, required this.store, required this.e, required this.onTap, this.selected = false});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final who = store.personName(e.cf);
    final reg = regimeOf(e.category);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: selected ? p.primary : p.line, width: selected ? 2 : 1),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              DocThumb(e.imageFile),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.supplier.isEmpty ? (docTypes[e.type] ?? 'Documento') : e.supplier,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, height: 1.25)),
                  const SizedBox(height: 2),
                  Text('${isoToIt(e.date)} · ${docTypes[e.type] ?? e.type}',
                      style: TextStyle(fontSize: 12.5, color: p.muted)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 5, runSpacing: 5, children: [
                    if (reg == 'none')
                      const Tag('Da classificare', kind: TagKind.none)
                    else
                      Tag('${shortCat(e.category)} · ${catName(e.category)}',
                          kind: reg == 'ded' ? TagKind.ded : TagKind.cat),
                    if (who.isNotEmpty) Tag(who, kind: TagKind.person),
                    if (e.refunded > 0)
                      Tag(e.refundAll ? 'Rimborsato' : 'Rimborso ${euro(e.refunded)}', kind: TagKind.warn),
                    for (final w in docIssues(e))
                      Tag(w, kind: w == 'Pagamento da indicare' ? TagKind.warn : TagKind.none),
                  ]),
                ]),
              ),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Money(e.amount, size: 15.5),
                if (e.net != e.amount && reg != 'none')
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Money(e.net, size: 12, color: p.primary, weight: FontWeight.w500),
                  ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
