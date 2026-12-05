import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/report.dart';
import '../data/store.dart';
import '../core/parse/rules.g.dart' show CAT_META;
import 'report_tools.dart';
import 'theme.dart';
import 'widgets.dart';

/// Report: riepilogo per rigo del 730 e tabella persona × rigo, come nella web app.
class ReportView extends StatefulWidget {
  final Store store;
  final int year;
  final bool wide;
  const ReportView({super.key, required this.store, required this.year, this.wide = false});

  @override
  State<ReportView> createState() => _ReportViewState();
}

class _ReportViewState extends State<ReportView> {
  String? cf; // null = tutte le persone
  String? cat; // null = tutti i righi
  bool total = false; // importi: ammessi (false) o totale speso (true)

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final store = widget.store;
    final r = YearReport(store.expenses, year: widget.year, cf: cf, cat: cat, total: total);
    final summary = Paper(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Kicker('Spese ${widget.year}${cf == null ? '' : ' · ${store.personName(cf!)}'}', color: p.primary),
        const SizedBox(height: 8),
        const Kicker('Detraibili'),
        Align(alignment: Alignment.centerRight, child: Money(r.detTotal, size: 30, color: p.primary)),
        for (final en in YearReport.ordered(r.det))
          SumLine('${shortCat(en.key)} · ${catName(en.key)}', en.value.sum, count: '${en.value.count}'),
        if (r.refundedDet > 0) SumLine('di cui rimborsato (già sottratto)', r.refundedDet, color: p.muted),
        Divider(color: p.line, height: 22),
        const Kicker('Deducibili'),
        Align(alignment: Alignment.centerRight, child: Money(r.dedTotal, size: 26, color: p.ded)),
        if (r.ded.isEmpty) Text('nessun documento', style: TextStyle(color: p.muted, fontSize: 13)),
        for (final en in YearReport.ordered(r.ded))
          SumLine('${shortCat(en.key)} · ${catName(en.key)}', en.value.sum, count: '${en.value.count}'),
        Divider(color: p.line, height: 22),
        SumLine('Totale speso', r.spent),
        SumLine('Non ammesso', r.notAdmitted),
        SumLine('Rimborsato', r.refunded),
        if (r.toClassify > 0) SumLine('Da classificare', r.toClassify, color: p.accent, strong: true),
        const SizedBox(height: 6),
        Text('${r.docs.length} documenti · ${r.byPerson.keys.where((k) => k.isNotEmpty).length} persone',
            style: TextStyle(fontFamily: fontMono, fontSize: 12, color: p.muted)),
      ]),
    );
    final cfs = r.byPerson.keys.toList()..sort((a, b) => r.personTotal(b).compareTo(r.personTotal(a)));
    final matrix = [
      for (final k in cfs)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: CardBox(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                        k.isEmpty
                            ? 'Senza persona'
                            : (store.personByCf(k)?.name.isNotEmpty ?? false
                                ? store.personByCf(k)!.name
                                : 'Senza nome'),
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                    if (k.isNotEmpty) Text(k, style: TextStyle(fontFamily: fontMono, fontSize: 12, color: p.muted)),
                  ]),
                ),
                Money(r.personTotal(k), size: 16),
              ]),
              const SizedBox(height: 6),
              for (final en in YearReport.ordered(r.byPerson[k]!))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Container(
                      width: 7,
                      height: 7,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: regimeOf(en.key) == 'ded' ? p.ded : p.primary,
                      ),
                    ),
                    Expanded(
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(text: '${shortCat(en.key)} · ${catName(en.key)}'),
                          TextSpan(text: ' (${en.value.count})', style: TextStyle(color: p.muted)),
                        ]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5),
                      ),
                    ),
                    Money(en.value.sum, size: 13.5, weight: FontWeight.w500),
                  ]),
                ),
            ]),
          ),
        ),
    ];
    final cats = [
      for (final k in CAT_META.keys)
        if (store.expenses.any((e) => e.fiscalYear == widget.year && e.category == k)) k
    ];
    final filter = CardBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Report', style: TextStyle(fontFamily: fontHead, fontSize: 22, fontWeight: FontWeight.w600, color: p.ink)),
        const SizedBox(height: 8),
        const FieldLabel('Persona'),
        PickChips<String?>(
          items: [(null, 'Tutte'), for (final x in store.people) (x.cf, x.label)],
          selected: cf,
          onPick: (v) => setState(() => cf = v),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.end, children: [
          SizedBox(
            width: 280,
            child: DropdownButtonFormField<String?>(
              initialValue: cats.contains(cat) ? cat : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Rigo del 730'),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Tutti i righi')),
                for (final k in cats)
                  DropdownMenuItem<String?>(
                      value: k, child: Text('${shortCat(k)} · ${catName(k)}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => cat = v),
            ),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            const FieldLabel('Importi'),
            PickChips<bool>(
              items: const [(false, 'Ammessi'), (true, 'Totale speso')],
              selected: total,
              onPick: (v) => setState(() => total = v),
            ),
          ]),
        ]),
      ]),
    );
    final tools = [
      ExportCard(store: store, year: widget.year, cf: cf, cat: cat, total: total),
      const SizedBox(height: 12),
      TsCheckCard(store: store, year: widget.year),
    ];
    if (widget.wide) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        filter,
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: summary),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('Persona × rigo del 730',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: p.ink)),
              ),
              ...matrix,
              const SizedBox(height: 4),
              ...tools,
            ]),
          ),
        ]),
      ]);
    }
    return ListView(padding: const EdgeInsets.all(12), children: [
      filter,
      const SizedBox(height: 12),
      summary,
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
        child:
            Text('Persona × rigo del 730', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: p.ink)),
      ),
      ...matrix,
      const SizedBox(height: 4),
      ...tools,
    ]);
  }
}
