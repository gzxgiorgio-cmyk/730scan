import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/parse/receipt_parser.dart';
import '../core/parse/rules.g.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../ocr/ocr_service.dart';
import 'format.dart';

const _manual = '__manuale';

/// Verifica e modifica dei dati di un documento, con tutti i campi della web app.
class VerifyPage extends StatefulWidget {
  final Store store;
  final Expense expense;
  final bool isNew;
  final int? readMs;
  const VerifyPage({super.key, required this.store, required this.expense, this.isNew = false, this.readMs});

  @override
  State<VerifyPage> createState() => _VerifyPageState();
}

class _VerifyPageState extends State<VerifyPage> {
  late final Expense e = widget.expense;
  late ParsedDocument parsed;

  final date = TextEditingController();
  final amount = TextEditingController();
  final deductible = TextEditingController();
  final nonDeductible = TextEditingController();
  final refund = TextEditingController();
  final supplier = TextEditingController();
  final vat = TextEditingController();
  final summary = TextEditingController();
  final note = TextEditingController();
  final cfManual = TextEditingController();

  late int fiscalYear = e.fiscalYear;
  late String type = e.type;
  late String category = CAT_META.containsKey(e.category) ? e.category : 'ND';
  late bool refundAll = e.refundAll;
  late String person; // codice fiscale della persona scelta, '' = nessuna, _manual = scritto a mano
  String? posText;
  double? posAmount;
  String message = '';
  String? error;
  bool busy = false;

  List<String> get known => widget.store.people.map((p) => p.cf).where((c) => c.isNotEmpty).toList();

  @override
  void initState() {
    super.initState();
    posText = e.posText;
    posAmount = e.posAmount;
    date.text = e.date.isEmpty ? '' : isoToIt(e.date);
    amount.text = e.amount > 0 || !widget.isNew ? euro(e.amount) : '';
    deductible.text = e.deductible == null ? '' : euro(e.deductible!);
    nonDeductible.text = e.nonDeductible == null ? '' : euro(e.nonDeductible!);
    refund.text = e.refund > 0 ? euro(e.refund) : '';
    supplier.text = e.supplier;
    vat.text = e.supplierVat;
    summary.text = e.summary;
    note.text = e.note;
    if (e.cf.isEmpty) {
      person = '';
    } else if (widget.store.people.any((p) => p.cf == e.cf)) {
      person = e.cf;
    } else {
      person = _manual;
      cfManual.text = e.cf;
    }
    parsed = _parse(forcedType: widget.isNew ? null : type);
    if (widget.isNew) message = parsed.dedNote;
  }

  ParsedDocument _parse({String? forcedType}) =>
      parseDocument(e.rawText, known: known, year: fiscalYear, forcedType: forcedType, posText: posText);

  @override
  void dispose() {
    for (final c in [date, amount, deductible, nonDeductible, refund, supplier, vat, summary, note, cfManual]) {
      c.dispose();
    }
    super.dispose();
  }

  String get currentCf => person == _manual ? cfNormalize(cfManual.text) : person;

  /// "Rileggi importi": rianalizza il testo con la tipologia scelta (e lo scontrino POS, se c'è).
  void _reread() {
    final p = _parse(forcedType: type);
    setState(() {
      parsed = p;
      if (p.amount != null) amount.text = euro(p.amount!);
      deductible.text = p.deductible == null ? '' : euro(p.deductible!);
      nonDeductible.text = p.nonDeductible == null ? '' : euro(p.nonDeductible!);
      message = p.dedNote.isEmpty ? 'Importi riletti come ${docTypes[type]}.' : p.dedNote;
    });
  }

  Future<void> _addPos() async {
    final f = await ImagePicker().pickImage(
      source: ImagePicker().supportsImageSource(ImageSource.camera) ? ImageSource.camera : ImageSource.gallery,
      requestFullMetadata: false,
    );
    if (f == null) return;
    setState(() {
      busy = true;
      message = 'Leggo lo scontrino POS…';
    });
    try {
      final out = await OcrService.instance.read(await File(f.path).readAsBytes());
      final pos = parsePos(out.text);
      if (pos == null) {
        setState(() => message = 'Non riconosco uno scontrino del POS in questa foto.');
        return;
      }
      posText = out.text;
      posAmount = pos.amount;
      _reread();
    } catch (err) {
      setState(() => message = 'Lettura non riuscita: $err');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _pickDate() async {
    final cur = DateTime.tryParse(itToIso(date.text) ?? '') ?? DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: cur,
      firstDate: DateTime(2000),
      lastDate: DateTime(DateTime.now().year + 1, 12, 31),
    );
    if (d != null) {
      setState(() => date.text = isoToIt(d.toIso8601String().substring(0, 10)));
    }
  }

  Future<void> _save() async {
    void fail(String m) => setState(() => error = m);

    final iso = itToIso(date.text);
    if (iso == null) {
      fail('Data non valida: usa il formato gg/mm/aaaa.');
      return;
    }
    final tot = parseEuro(amount.text);
    if (tot == null || tot < 0) {
      fail('Totale non valido.');
      return;
    }
    final ded = deductible.text.trim().isEmpty ? null : parseEuro(deductible.text);
    if (deductible.text.trim().isNotEmpty && (ded == null || ded < 0)) {
      fail('Importo detraibile non valido.');
      return;
    }
    final non = nonDeductible.text.trim().isEmpty ? null : parseEuro(nonDeductible.text);
    if (nonDeductible.text.trim().isNotEmpty && (non == null || non < 0)) {
      fail('Importo non detraibile non valido.');
      return;
    }
    final admitted = ded ?? tot;
    final ref = refundAll ? admitted : (refund.text.trim().isEmpty ? 0.0 : parseEuro(refund.text));
    if (ref == null || ref < 0) {
      fail('Quota rimborsata non valida.');
      return;
    }
    if (ref > admitted + 0.004) {
      {
        fail('La quota rimborsata non può superare l’importo ammesso (${euro(admitted)}).');
        return;
      }
    }
    final cf = currentCf;
    if (person == _manual && cf.isNotEmpty && !cfValid(cf)) {
      {
        fail('Il codice fiscale scritto non è valido: controllalo.');
        return;
      }
    }
    setState(() => busy = true);
    var img = e.imageFile;
    if (widget.isNew && img != null) img = await widget.store.keepImage(img, e.id);
    e
      ..date = iso
      ..fiscalYear = fiscalYear
      ..type = type
      ..category = category
      ..amount = tot
      ..deductible = ded
      ..nonDeductible = non
      ..refund = ref
      ..refundAll = refundAll
      ..cf = cf
      ..supplier = supplier.text.trim()
      ..supplierVat = vat.text.replaceAll(RegExp(r'\s'), '')
      ..summary = summary.text.trim()
      ..note = note.text.trim()
      ..imageFile = img
      ..posText = posText
      ..posAmount = posAmount;
    await widget.store.upsert(e);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Eliminare il documento?'),
        content: const Text('Il documento e la sua foto vengono tolti dall’archivio.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Elimina')),
        ],
      ),
    );
    if (ok != true) return;
    await widget.store.remove(e);
    if (mounted) Navigator.of(context).pop();
  }

  // ------------------------------------------------------------------ interfaccia

  Widget _field(String label, TextEditingController c,
      {String? hint, TextInputType? kb, Widget? suffix, int maxLines = 1, ValueChanged<String>? onChanged}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        keyboardType: kb,
        maxLines: maxLines,
        onChanged: onChanged,
        decoration: InputDecoration(labelText: label, helperText: hint, helperMaxLines: 3, suffixIcon: suffix),
      ),
    );
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Text(t,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );

  Widget _chips(String label, List<(String, VoidCallback)> items) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (t, f) in items) ActionChip(label: Text(t), onPressed: f, visualDensity: VisualDensity.compact),
        ]),
      ]),
    );
  }

  Widget _row(List<Widget> children) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: children[i]),
        ],
      ]);

  List<Widget> _left() {
    final y = DateTime.now().year;
    final years = {for (var k = y - 2; k <= y + 1; k++) k, fiscalYear}.toList()..sort();
    final ded = parseEuro(deductible.text) ?? parseEuro(amount.text) ?? 0;
    return [
      _section('Quando'),
      _row([
        _field('Data', date,
            hint: 'gg/mm/aaaa',
            suffix: IconButton(icon: const Icon(Icons.calendar_month_outlined), onPressed: _pickDate)),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue: fiscalYear,
            decoration: const InputDecoration(
                labelText: 'Anno di competenza',
                helperText: 'Per documenti emessi l’anno dopo la spesa',
                helperMaxLines: 2),
            items: [for (final k in years) DropdownMenuItem(value: k, child: Text('$k'))],
            onChanged: (v) => setState(() => fiscalYear = v ?? fiscalYear),
          ),
        ),
      ]),
      _chips('Altre date trovate (tocca per usarla)', [
        for (final d in parsed.dateAlts) (isoToIt(d), () => setState(() => date.text = isoToIt(d))),
      ]),
      _section('Importi'),
      _row([
        _field('Totale documento (€)', amount,
            kb: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => setState(() {})),
        _field('Importo detraibile (€)', deductible,
            kb: const TextInputType.numberWithOptions(decimal: true),
            hint: 'Vuoto = uguale al totale',
            onChanged: (_) => setState(() {})),
      ]),
      _row([
        _field('Non detraibile (€)', nonDeductible, kb: const TextInputType.numberWithOptions(decimal: true)),
        _field('Rimborso mutua o fondo (€)', refund, kb: const TextInputType.numberWithOptions(decimal: true)),
      ]),
      CheckboxListTile(
        value: refundAll,
        onChanged: (v) => setState(() => refundAll = v ?? false),
        title: const Text('Rimborsato per intero'),
        subtitle:
            Text('La quota rimborsata viene sottratta dall’importo ammesso (${euro(ded)} €) e quindi dai totali.'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
      ),
      if (message.isNotEmpty)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.secondaryContainer, borderRadius: BorderRadius.circular(8)),
          child: Text(message),
        ),
      _chips('Importi trovati (tocca per usarlo come totale)', [
        for (final a in parsed.alts)
          (
            '${euro(a.amount)}${a.label.isEmpty ? '' : ' ${a.label}'}',
            () => setState(() => amount.text = euro(a.amount))
          ),
      ]),
    ];
  }

  List<Widget> _right() {
    final cf = currentCf;
    final meta = CAT_META[category];
    return [
      _section('Chi e cosa'),
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: DropdownButtonFormField<String>(
          initialValue: person,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Persona',
            helperText: person == e.cf && widget.isNew && parsed.cf != null ? parsed.cfMethod : null,
            helperMaxLines: 2,
          ),
          items: [
            const DropdownMenuItem(value: '', child: Text('Nessuna')),
            for (final p in widget.store.people)
              DropdownMenuItem(value: p.cf, child: Text('${p.name} · ${p.cf}', overflow: TextOverflow.ellipsis)),
            const DropdownMenuItem(value: _manual, child: Text('Altro codice fiscale…')),
          ],
          onChanged: (v) => setState(() => person = v ?? ''),
        ),
      ),
      if (person == _manual)
        _field('Codice fiscale', cfManual,
            onChanged: (_) => setState(() {}),
            suffix: cf.isEmpty
                ? null
                : Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(cfValid(cf) ? 'valido' : 'non valido',
                        style:
                            TextStyle(color: cfValid(cf) ? Colors.greenAccent : Theme.of(context).colorScheme.error)),
                  )),
      _row([
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: docTypes.containsKey(type) ? type : 'altro',
            decoration: const InputDecoration(labelText: 'Tipologia'),
            items: [for (final t in docTypes.entries) DropdownMenuItem(value: t.key, child: Text(t.value))],
            onChanged: (v) => setState(() => type = v ?? type),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: OutlinedButton.icon(
              onPressed: _reread, icon: const Icon(Icons.refresh), label: const Text('Rileggi importi')),
        ),
      ]),
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: DropdownButtonFormField<String>(
          initialValue: category,
          isExpanded: true,
          decoration: InputDecoration(
              labelText: 'Rigo del 730', helperText: meta?.hint.isEmpty ?? true ? null : meta!.hint, helperMaxLines: 4),
          items: [
            for (final c in CAT_META.entries)
              DropdownMenuItem(value: c.key, child: Text(c.value.label, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => category = v ?? category),
        ),
      ),
      _section('Fornitore'),
      _field('Fornitore della prestazione', supplier),
      _field('P.IVA fornitore', vat, kb: TextInputType.number),
      _field('Sunto', summary),
      _section('Scontrino POS allegato'),
      if (posAmount != null)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.credit_card),
          title: Text('Pagamento con carta: ${euro(posAmount!)} €'),
          trailing: IconButton(
            tooltip: 'Togli lo scontrino POS',
            icon: const Icon(Icons.close),
            onPressed: () {
              posText = null;
              posAmount = null;
              _reread();
            },
          ),
        )
      else
        OutlinedButton.icon(
          onPressed: busy ? null : _addPos,
          icon: const Icon(Icons.receipt_long_outlined),
          label: const Text('Aggiungi foto dello scontrino POS'),
        ),
      const SizedBox(height: 12),
      _field('Note', note, maxLines: 3),
    ];
  }

  Widget _ocrText() {
    final hl = {parsed.amountLine, parsed.dateLine, parsed.cfLine}..remove(-1);
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text('Testo letto${widget.readMs != null ? ' (in ${(widget.readMs! / 1000).toStringAsFixed(1)} s)' : ''}'),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(8)),
          child: SelectableText.rich(TextSpan(children: [
            for (var i = 0; i < parsed.lines.length; i++)
              TextSpan(
                text: '${parsed.lines[i]}\n',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  backgroundColor: hl.contains(i) ? Colors.amber.withValues(alpha: 0.3) : null,
                ),
              ),
          ])),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final img = e.imageFile;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? 'Verifica i dati' : 'Modifica documento'),
        actions: [
          if (!widget.isNew) IconButton(tooltip: 'Elimina', icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth > 900;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.tertiaryContainer, borderRadius: BorderRadius.circular(8)),
              child: const Text('L’OCR può sbagliare. Controlla importo, data e codice fiscale prima di salvare.'),
            ),
            if (img != null && File(img).existsSync())
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Foto del documento'),
                  children: [Image.file(File(img), cacheWidth: 1400)],
                ),
              ),
            if (wide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(children: _left())),
                const SizedBox(width: 24),
                Expanded(child: Column(children: _right())),
              ])
            else ...[
              ..._left(),
              ..._right(),
            ],
            if (e.rawText.isNotEmpty) _ocrText(),
          ],
        );
      }),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            Row(children: [
              Expanded(
                  child: OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annulla'))),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: FilledButton(onPressed: busy ? null : _save, child: const Text('Salva'))),
            ]),
          ]),
        ),
      ),
    );
  }
}
