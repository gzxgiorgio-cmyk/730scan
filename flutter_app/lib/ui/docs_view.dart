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
  const DocsView({super.key, required this.store, required this.year, required this.onOpen, this.selectedId});

  @override
  State<DocsView> createState() => _DocsViewState();
}

class _DocsViewState extends State<DocsView> {
  bool detail = false;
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
        if (reminder != null) ...[Notice(reminder), const SizedBox(height: 10)],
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
