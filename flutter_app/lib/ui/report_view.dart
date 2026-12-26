import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/report.dart';
import '../data/store.dart';
import '../core/parse/rules.g.dart' show CAT_META;
import 'report_tools.dart';
import 'format.dart';
import 'theme.dart';
import 'widgets.dart';

/// Report: riepilogo per rigo del 730 e tabella persona × rigo, come nella web app.
class ReportView extends StatefulWidget {
  final Store store;
  final int year;
  final bool wide;

  /// Apre un documento (dal dettaglio di un rigo).
  final void Function(Expense e)? onOpen;
  const ReportView({super.key, required this.store, required this.year, this.wide = false, this.onOpen});

  @override
  State<ReportView> createState() => _ReportViewState();
}

class _ReportViewState extends State<ReportView> {
  String? cf; // null = tutte le persone
  String? cat; // null = tutti i righi
  bool total = false; // importi: ammessi (false) o totale speso (true)
  final open = <String>{}; // righe aperte: "cf|rigo" (cf '*' per il totale)

  /// Riga di un rigo del 730: toccandola si apre l'elenco dei documenti, e da lì il documento.
  Widget _catRow(Palette p, String key, String cat, int count, double sum, List<Expense> docs) {
    final isOpen = open.contains(key);
    final sorted = [...docs]..sort((a, b) => a.date.compareTo(b.date));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => setState(() => isOpen ? open.remove(key) : open.add(key)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Icon(isOpen ? Icons.expand_more : Icons.chevron_right, size: 18, color: p.muted),
            Container(
              width: 7,
              height: 7,
              margin: const EdgeInsets.only(right: 8, left: 2),
              decoration: BoxDecoration(shape: BoxShape.circle, color: regimeOf(cat) == 'ded' ? p.ded : p.primary),
            ),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${shortCat(cat)} · ${catName(cat)}'),
                  TextSpan(text: ' ($count)', style: TextStyle(color: p.muted)),
                ]),
                maxLines: isOpen ? 3 : 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13.5),
              ),
            ),
            Money(sum, size: 13.5, weight: FontWeight.w500),
          ]),
        ),
      ),
      if (isOpen)
        Container(
          margin: const EdgeInsets.only(left: 26, bottom: 6),
          decoration: BoxDecoration(border: Border(left: BorderSide(color: p.line, width: 2))),
          child: Column(children: [
            for (final e in sorted)
              InkWell(
                onTap: widget.onOpen == null ? null : () => widget.onOpen!(e),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 0, 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                        width: 84,
                        child: Text(isoToIt(e.date),
                            style: TextStyle(fontFamily: fontMono, fontSize: 12.5, color: p.muted))),
                    Expanded(
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(text: e.supplier.isNotEmpty ? e.supplier : (docTypes[e.type] ?? 'Documento')),
                          if (e.summary.isNotEmpty)
                            TextSpan(
                                text: ' · ${e.summary}', style: TextStyle(color: p.muted, fontStyle: FontStyle.italic)),
                        ]),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    Money(total ? e.amount : e.net, size: 13, weight: FontWeight.w500),
                  ]),
                ),
              ),
          ]),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final store = widget.store;
    final r = YearReport(store.expenses, year: widget.year, cf: cf, cat: cat, total: total);
    final summary = Paper(
      child: Builder(builder: (context) {
        final p = context.pal; // colori di dentro il riepilogo
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
        ]);
      }),
    );
    final cfs = r.byPerson.keys.toList()..sort((a, b) => r.personTotal(b).compareTo(r.personTotal(a)));
    final allKeys = {
      for (final k in cfs)
        for (final c in r.byPerson[k]!.keys) '$k|$c',
      if (cfs.length > 1)
        for (final c in r.byCategory.keys) '*|$c',
    };
    final allOpen = allKeys.isNotEmpty && allKeys.every(open.contains);
    final matrix = [
      if (allKeys.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => allOpen ? open.clear() : open.addAll(allKeys)),
            icon: Icon(allOpen ? Icons.unfold_less : Icons.unfold_more, size: 18),
            label: Text(allOpen ? 'Chiudi tutti i documenti' : 'Mostra tutti i documenti'),
          ),
        ),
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
                    if (k.isNotEmpty) CfText(k, style: TextStyle(fontSize: 12, color: p.muted)),
                  ]),
                ),
                Money(r.personTotal(k), size: 16),
              ]),
              const SizedBox(height: 6),
              for (final en in YearReport.ordered(r.byPerson[k]!))
                _catRow(p, '$k|${en.key}', en.key, en.value.count, en.value.sum,
                    r.docs.where((e) => e.cf == k && e.category == en.key).toList()),
            ]),
          ),
        ),
      if (cfs.length > 1)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: CardBox(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(child: Text('Totale', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16))),
                Money(cfs.fold<double>(0, (t, k) => t + r.personTotal(k)), size: 16),
              ]),
              const SizedBox(height: 6),
              for (final en in YearReport.ordered(r.byCategory))
                _catRow(p, '*|${en.key}', en.key, en.value.count, en.value.sum,
                    r.docs.where((e) => e.category == en.key).toList()),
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
    // documenti con qualcosa da controllare (contanti dove serve la tracciabilità, senza codice fiscale)
    final toCheck = [
      for (final e in r.docs)
        if (docIssues(e).isNotEmpty) e
    ];
    final check = toCheck.isEmpty
        ? null
        : CardBox(
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                leading: Icon(Icons.warning_amber_rounded, color: p.bad),
                title: Text('Da controllare: ${toCheck.length} ${toCheck.length == 1 ? 'documento' : 'documenti'}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('Pagamento in contanti o da indicare, codice fiscale mancante',
                    style: TextStyle(fontSize: 12.5, color: p.muted)),
                children: [
                  for (final e in toCheck)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      onTap: widget.onOpen == null ? null : () => widget.onOpen!(e),
                      title: Text(
                          '${isoToIt(e.date)} · ${e.supplier.isEmpty ? (docTypes[e.type] ?? 'Documento') : e.supplier}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      subtitle: Text(docIssues(e).join(' · '), style: TextStyle(color: p.bad, fontSize: 12.5)),
                      trailing: Money(e.amount, size: 14),
                    ),
                ],
              ),
            ),
          );
    if (widget.wide) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        filter,
        const SizedBox(height: 12),
        if (check != null) ...[check, const SizedBox(height: 12)],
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
      if (check != null) ...[check, const SizedBox(height: 12)],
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
