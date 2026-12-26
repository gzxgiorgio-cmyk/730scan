import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/parse/analyze.dart';
import '../core/parse/receipt_parser.dart';
import '../core/parse/rules.g.dart';
import '../data/learn.dart';
import '../data/models.dart';
import '../data/report.dart';
import '../data/store.dart';
import '../core/ocr/raster.dart';
import '../ocr/ocr_service.dart';
import 'format.dart';
import 'theme.dart';
import 'widgets.dart';

const _other = '__altro';

/// Verifica e modifica di un documento: foto, campi a blocchi, persona e rigo con un tocco.
/// Si usa a tutto schermo sul telefono ([VerifyPage]) e nel pannello di destra sul PC.
class VerifyPanel extends StatefulWidget {
  final Store store;
  final Expense expense;
  final bool isNew;
  final int? readMs;
  final ValueChanged<bool> onClose; // true se salvato
  const VerifyPanel({
    super.key,
    required this.store,
    required this.expense,
    required this.onClose,
    this.isNew = false,
    this.readMs,
  });

  @override
  State<VerifyPanel> createState() => _VerifyPanelState();
}

class _VerifyPanelState extends State<VerifyPanel> {
  late final Expense e = widget.expense;
  ParsedDocument? parsed;

  final date = TextEditingController();
  final amount = TextEditingController();
  final admitted = TextEditingController();
  final refund = TextEditingController();
  final supplier = TextEditingController();
  final vat = TextEditingController();
  final summary = TextEditingController();
  final note = TextEditingController();
  final cfManual = TextEditingController();

  late int fiscalYear = e.fiscalYear;
  late String type = docTypes.containsKey(e.type) ? e.type : 'altro';
  late String category = CAT_META.containsKey(e.category) ? e.category : 'ND';
  late bool refundAll = e.refundAll;
  late String person; // codice fiscale scelto, '' = nessuno, _other = scritto a mano
  String? posText;
  double? posAmount;
  late String pay = e.pay;
  String message = '';
  String? error;
  bool busy = false;

  /// Documento già confermato: si apre come scheda fissa, i campi si cambiano solo con "Modifica".
  late bool editing = widget.isNew;

  /// Persona e rigo: le alternative si vedono solo per i documenti nuovi o dopo "Cambia".
  late bool pickPerson = widget.isNew || e.cf.isEmpty;
  late bool pickCat = widget.isNew || !CAT_META.containsKey(e.category) || e.category == 'ND';

  Store get store => widget.store;
  List<String> get known => store.people.map((p) => p.cf).where((c) => c.isNotEmpty).toList();

  @override
  void initState() {
    super.initState();
    posText = e.posText;
    posAmount = e.posAmount;
    date.text = e.date.isEmpty ? '' : isoToIt(e.date);
    amount.text = e.amount > 0 || !widget.isNew ? euro(e.amount) : '';
    admitted.text = e.deductible == null || (e.deductible! - e.amount).abs() < 0.005 ? '' : euro(e.deductible!);
    refund.text = e.refund > 0 && !e.refundAll ? euro(e.refund) : '';
    supplier.text = e.supplier;
    vat.text = e.supplierVat;
    summary.text = e.summary;
    note.text = e.note;
    if (e.cf.isEmpty) {
      person = '';
    } else if (store.personByCf(e.cf) != null) {
      person = e.cf;
    } else {
      person = _other;
      cfManual.text = e.cf;
    }
    if (e.rawText.isNotEmpty) {
      final an = _analyze(forcedType: widget.isNew ? null : type);
      parsed = an.parsed;
      if (widget.isNew && an.note.isNotEmpty) message = an.note;
    }
  }

  Analysis _analyze({String? forcedType}) => analyze(e.rawText,
      known: known,
      year: fiscalYear,
      forcedType: forcedType,
      posText: posText,
      suppliers: store.suppliersByVat..remove(e.supplierVat));

  @override
  void dispose() {
    for (final c in [date, amount, admitted, refund, supplier, vat, summary, note, cfManual]) {
      c.dispose();
    }
    super.dispose();
  }

  String get currentCf => person == _other ? cfNormalize(cfManual.text) : person;
  double get _tot => parseEuro(amount.text) ?? 0;
  double get _adm => admitted.text.trim().isEmpty ? _tot : (parseEuro(admitted.text) ?? _tot);

  /// Rianalizza il testo già letto con la tipologia scelta (e lo scontrino POS, se c'è).
  void _reread({String? note}) {
    if (e.rawText.isEmpty) return;
    final an = _analyze(forcedType: type);
    setState(() {
      parsed = an.parsed;
      if (an.posText != null) posText = an.posText;
      if (an.amount != null) amount.text = euro(an.amount!);
      admitted.text = an.deductible == null || an.amount == null || (an.deductible! - an.amount!).abs() < 0.005
          ? ''
          : euro(an.deductible!);
      message = an.note.isNotEmpty ? an.note : (note ?? 'Importi riletti come ${docTypes[type]}.');
    });
  }

  Future<void> _addPos() async {
    final picker = ImagePicker();
    final f = await picker.pickImage(
      source: picker.supportsImageSource(ImageSource.camera) ? ImageSource.camera : ImageSource.gallery,
      requestFullMetadata: false,
    );
    if (f == null) return;
    setState(() {
      busy = true;
      message = 'Leggo lo scontrino del POS…';
    });
    try {
      final out = await OcrService.instance.read(await File(f.path).readAsBytes());
      final pos = parsePos(out.text);
      if (pos == null) {
        setState(() => message = 'In questa foto non riconosco uno scontrino del POS.');
        return;
      }
      posText = out.text;
      posAmount = pos.amount;
      if (pay.isEmpty) pay = 'tracc';
      _reread(note: 'Scontrino POS aggiunto: ${euro(pos.amount)} €.');
    } catch (err) {
      setState(() => message = 'Lettura non riuscita: $err');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Scontrino POS pinzato capovolto o di lato nella stessa foto: si rilegge la foto girata.
  Future<void> _findPos() async {
    final f = e.imageFile;
    if (f == null) return;
    setState(() {
      busy = true;
      message = 'Cerco lo scontrino del POS nella foto…';
    });
    try {
      final img = await decodeImage(await File(f).readAsBytes());
      for (final (k, how) in const [(2, 'capovolto'), (1, 'di lato'), (3, 'di lato')]) {
        if (!mounted) return;
        setState(() => message = 'Cerco lo scontrino del POS $how…');
        final out = await OcrService.instance.readImage(rotate90(img, k));
        final pos = parsePos(out.text);
        if (pos != null) {
          posText = out.text;
          posAmount = pos.amount;
          if (pay.isEmpty) pay = 'tracc';
          _reread(note: 'Scontrino POS trovato $how nella foto: ${euro(pos.amount)} €.');
          return;
        }
      }
      setState(() => message = 'Nella foto non trovo uno scontrino del POS. Puoi allegarne una foto a parte.');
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

  Future<void> _pickCategory() async {
    final p = context.pal;
    final groups = <String, List<MapEntry<String, CatMeta>>>{};
    for (final en in CAT_META.entries) {
      groups.putIfAbsent(en.value.group, () => []).add(en);
    }
    final v = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        builder: (c, sc) => ListView(controller: sc, children: [
          for (final g in groups.entries) ...[
            Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: Kicker(g.key, color: p.primary)),
            for (final en in g.value)
              ListTile(
                dense: true,
                selected: en.key == category,
                title: Text(en.value.label),
                subtitle:
                    en.value.hint.isEmpty ? null : Text(en.value.hint, maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: en.key == category ? Icon(Icons.check, color: p.primary) : null,
                onTap: () => Navigator.pop(c, en.key),
              ),
          ],
        ]),
      ),
    );
    if (v != null) setState(() => category = v);
  }

  /// Righi proposti: i più probabili secondo il riconoscimento, poi quelli usati più spesso.
  List<String> _suggestedCats() {
    final out = <String>[];
    void add(String c) {
      if (c != 'ND' && CAT_META.containsKey(c) && !out.contains(c) && out.length < 3) {
        out.add(c);
      }
    }

    if (category != 'ND') add(category);
    final sc = parsed?.catScores.entries.toList() ?? [];
    sc.sort((a, b) => b.value.compareTo(a.value));
    for (final en in sc) {
      add(en.key);
    }
    final freq = <String, int>{};
    for (final x in store.expenses) {
      freq[x.category] = (freq[x.category] ?? 0) + 1;
    }
    final byFreq = freq.keys.toList()..sort((a, b) => freq[b]!.compareTo(freq[a]!));
    for (final c in [...byFreq, 'E1']) {
      add(c);
    }
    return out;
  }

  Future<void> _save() async {
    void fail(String m) => setState(() => error = m);
    final iso = itToIso(date.text);
    if (iso == null) {
      return fail('Data non valida: scrivila come gg/mm/aaaa (per esempio 05/03/2026).');
    }
    final tot = parseEuro(amount.text);
    if (tot == null || tot < 0) return fail('Totale non valido.');
    final adm = admitted.text.trim().isEmpty ? null : parseEuro(admitted.text);
    if (admitted.text.trim().isNotEmpty && (adm == null || adm < 0)) {
      return fail('Importo ammesso non valido.');
    }
    if (adm != null && adm > tot + 0.004) {
      return fail('L’importo ammesso non può superare il totale.');
    }
    final ammesso = adm ?? tot;
    final ref = refundAll ? ammesso : (refund.text.trim().isEmpty ? 0.0 : parseEuro(refund.text));
    if (ref == null || ref < 0) return fail('Quota rimborsata non valida.');
    if (ref > ammesso + 0.004) {
      return fail('La quota rimborsata non può superare l’importo ammesso (${euro(ammesso)}).');
    }
    final cf = currentCf;
    if (person == _other && cf.isNotEmpty && !cfValid(cf)) {
      return fail('Il codice fiscale scritto non è valido: controllalo.');
    }
    setState(() {
      busy = true;
      error = null;
    });
    var img = e.imageFile;
    if (widget.isNew && img != null) img = await store.keepImage(img, e.id);
    e
      ..date = iso
      ..fiscalYear = fiscalYear
      ..type = type
      ..category = category
      ..amount = tot
      ..deductible = adm
      ..nonDeductible = tot - ammesso > 0.004 ? tot - ammesso : null
      ..refund = refundAll ? 0 : ref
      ..refundAll = refundAll
      ..cf = cf
      ..supplier = supplier.text.trim()
      ..supplierVat = vat.text.replaceAll(RegExp(r'\s'), '')
      ..summary = summary.text.trim()
      ..note = note.text.trim()
      ..imageFile = img
      ..posText = posText
      ..posAmount = posAmount
      ..pay = pay;
    await store.upsert(e);
    // codice fiscale nuovo: entra tra le persone note, così le prossime letture lo riconoscono
    if (cf.isNotEmpty && cfValid(cf) && store.personByCf(cf) == null) {
      await store.savePerson(Person('', cf));
      if (mounted) await _askName(cf);
    }
    if (mounted) widget.onClose(true);
  }

  Future<void> _askName(String cf) async {
    final name = TextEditingController();
    var rel = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Nuova persona'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Ho salvato il codice fiscale $cf: da ora lo riconosco nei documenti. Come si chiama?'),
              const SizedBox(height: 12),
              TextField(controller: name, autofocus: true, decoration: const InputDecoration(hintText: 'Nome')),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: rel,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Ruolo in famiglia'),
                items: [for (final r in relLabels.entries) DropdownMenuItem(value: r.key, child: Text(r.value))],
                onChanged: (v) => set(() => rel = v ?? ''),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Più tardi')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salva')),
          ],
        ),
      ),
    );
    if (ok == true && (name.text.trim().isNotEmpty || rel.isNotEmpty)) {
      await store.savePerson(Person(name.text.trim(), cf, rel: rel));
    }
    // il controller non si chiude qui: il dialogo può essere ancora in animazione di chiusura
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Eliminare il documento?'),
        content: const Text('Il documento e la sua foto vengono tolti dall’archivio.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annulla')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.pal.bad),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await store.remove(e);
    if (mounted) widget.onClose(false);
  }

  void _zoomPhoto(String path) {
    showDialog<void>(
      context: context,
      builder: (c) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(children: [
          Positioned.fill(child: InteractiveViewer(maxScale: 6, child: Image.file(File(path), fit: BoxFit.contain))),
          Positioned(
            top: 8,
            right: 8,
            child: SafeArea(
              child: IconButton.filled(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close)),
            ),
          ),
        ]),
      ),
    );
  }

  // ------------------------------------------------------------------ interfaccia

  Widget _num(TextEditingController c, {String? hint}) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: TextStyle(fontFamily: fontMono, fontWeight: FontWeight.w600),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(hintText: hint, suffixText: '€'),
      );

  Widget _two(Widget a, Widget b, {int fa = 1, int fb = 1}) =>
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: fa, child: a),
        const SizedBox(width: 10),
        Expanded(flex: fb, child: b),
      ]);

  Widget _labeled(String label, Widget field) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [FieldLabel(label), field]);

  Widget _block(String title, List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Kicker(title, color: context.pal.primary),
            const SizedBox(height: 10),
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              children[i],
            ],
          ]),
        ),
      );

  List<Widget> _fields() {
    final p = context.pal;
    final y = DateTime.now().year;
    final years = {for (var k = y - 2; k <= y + 1; k++) k, fiscalYear}.toList()..sort();
    final notAdm = (_tot - _adm).clamp(0, double.infinity).toDouble();
    final meta = CAT_META[category];
    final cf = currentCf;
    final cats = _suggestedCats();
    return [
      if (widget.isNew) ...[
        const Notice('L’OCR può sbagliare: controlla importo, data e persona prima di salvare.'),
        const SizedBox(height: 10),
      ],
      _block('Quando', [
        LayoutBuilder(builder: (context, box) {
          final dateF = _labeled(
            'Data',
            TextField(
              controller: date,
              keyboardType: TextInputType.datetime,
              style: TextStyle(fontFamily: fontMono, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                hintText: 'gg/mm/aaaa',
                suffixIcon: IconButton(
                  tooltip: 'Calendario',
                  icon: const Icon(Icons.calendar_month_outlined, size: 20),
                  onPressed: _pickDate,
                ),
              ),
            ),
          );
          final yearF = _labeled(
            'Anno di competenza',
            DropdownButtonFormField<int>(
              initialValue: fiscalYear,
              isExpanded: true,
              items: [for (final k in years) DropdownMenuItem(value: k, child: Text('$k'))],
              onChanged: (v) => setState(() => fiscalYear = v ?? fiscalYear),
            ),
          );
          // la data deve vedersi sempre intera: affiancata all'anno solo se c'è spazio
          final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
          if (box.maxWidth / scale < 480) {
            return Column(children: [dateF, const SizedBox(height: 12), yearF]);
          }
          return _two(dateF, yearF, fa: 3, fb: 2);
        }),
      ]),
      _block('Importi', [
        _two(_labeled('Totale', _num(amount)), _labeled('Importo ammesso', _num(admitted, hint: '= totale'))),
        Row(children: [
          Expanded(child: Text('Non detraibile', style: TextStyle(color: p.muted))),
          Money(notAdm, size: 14, color: notAdm > 0 ? p.ink : p.muted),
        ]),
        Divider(height: 1, color: p.line),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: _labeled(
              'Rimborso mutua o fondo',
              refundAll
                  ? Container(
                      height: 44,
                      alignment: Alignment.centerLeft,
                      child: Money(_adm, size: 15, color: p.accent),
                    )
                  : _num(refund, hint: '0,00'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: () => setState(() => refundAll = !refundAll),
              child: Row(children: [
                Checkbox(value: refundAll, onChanged: (v) => setState(() => refundAll = v ?? false)),
                const Flexible(child: Text('Rimborsato per intero', style: TextStyle(fontSize: 13.5))),
              ]),
            ),
          ),
        ]),
        if (message.isNotEmpty) Notice(message),
        if (widget.isNew && e.learned.isNotEmpty)
          Notice('Come le volte scorse per questo fornitore, ho già corretto: '
              '${e.learned.keys.map((k) => readFieldLabels[k]!.toLowerCase()).join(', ')}. Controlla comunque.'),
      ]),
      _block('Chi e cosa', [
        _labeled(
          'Persona',
          pickPerson
              ? PickChips<String>(
                  items: [
                    for (final x in store.people) (x.cf, x.label),
                    (_other, store.people.isEmpty ? 'Scrivi il codice fiscale' : 'Altro…'),
                    ('', 'Nessuna'),
                  ],
                  selected: person,
                  onPick: (v) => setState(() => person = v),
                )
              : _chosen(
                  person == _other ? cfManual.text : (store.personByCf(person)?.label ?? 'Nessuna'),
                  () => setState(() => pickPerson = true),
                ),
        ),
        if (person == _other && pickPerson)
          TextField(
            controller: cfManual,
            textCapitalization: TextCapitalization.characters,
            style: TextStyle(fontFamily: fontMono, fontWeight: FontWeight.w600),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Codice fiscale',
              helperText: cf.isEmpty ? 'Se è valido, lo ricordo per i prossimi documenti.' : null,
              suffixIcon: cf.isEmpty
                  ? null
                  : Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(cfValid(cf) ? 'valido' : 'non valido',
                          style: TextStyle(fontWeight: FontWeight.w600, color: cfValid(cf) ? p.ok : p.bad)),
                    ),
            ),
          ),
        _labeled(
          'Rigo del 730',
          pickCat
              ? PickChips<String>(
                  items: [for (final c in cats) (c, '${shortCat(c)} ${catName(c)}')],
                  selected: category,
                  onPick: (v) => setState(() => category = v),
                  trailing: ActionChip(
                    avatar: const Icon(Icons.list, size: 18),
                    label: Text(cats.contains(category) || category == 'ND'
                        ? 'Tutti i righi'
                        : '${shortCat(category)} ${catName(category)}'),
                    onPressed: _pickCategory,
                  ),
                )
              : _chosen('${shortCat(category)} ${catName(category)}', () => setState(() => pickCat = true)),
        ),
        if (cfWarning(category, person == _other ? cfManual.text.trim() : person) case final w?) Notice(w),
        if (category == 'ND')
          const Notice('Da classificare: non entra nei totali finché non scegli un rigo.')
        else if (meta != null && meta.hint.isNotEmpty)
          Text(meta.hint, style: TextStyle(fontSize: 12.5, color: p.muted)),
        _labeled(
          'Tipologia',
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: type,
                isExpanded: true,
                items: [for (final t in docTypes.entries) DropdownMenuItem(value: t.key, child: Text(t.value))],
                onChanged: (v) => setState(() => type = v ?? type),
              ),
            ),
            if (e.rawText.isNotEmpty) ...[
              const SizedBox(width: 6),
              IconButton.outlined(
                tooltip: 'Rileggi gli importi con questa tipologia',
                onPressed: _reread,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ]),
        ),
      ]),
      _block('Fornitore', [
        _labeled('Fornitore della prestazione', TextField(controller: supplier)),
        _two(
          _labeled('P.IVA',
              TextField(controller: vat, keyboardType: TextInputType.number, style: TextStyle(fontFamily: fontMono))),
          _labeled('Sunto', TextField(controller: summary, decoration: const InputDecoration(hintText: 'Es. visita'))),
        ),
        _labeled('Note', TextField(controller: note, maxLines: 2, minLines: 1)),
        // farmaci, dispositivi medici e strutture pubbliche si possono pagare anche in contanti: lì non si chiede
        if (needsTraceableFor(category, type, '${supplier.text} ${summary.text}') || pay.isNotEmpty)
          _labeled(
            'Pagato con',
            PickChips<String>(
              items: const [('tracc', 'Carta, bancomat o bonifico'), ('cont', 'Contanti'), ('', 'Non so')],
              selected: pay,
              onPick: (v) => setState(() => pay = v),
            ),
          ),
        if (payWarning(category, type, '${supplier.text} ${summary.text}', pay) case final w?)
          Notice(w, bad: pay == 'cont'),
        if (posAmount != null)
          Row(children: [
            Icon(Icons.credit_card, size: 18, color: p.primary),
            const SizedBox(width: 6),
            Expanded(child: Text('Scontrino POS allegato: ${euro(posAmount!)} €')),
            TextButton(
              onPressed: () {
                posText = null;
                posAmount = null;
                _reread(note: 'Scontrino POS tolto.');
              },
              child: const Text('Togli'),
            ),
          ])
        else if (e.rawText.isNotEmpty)
          Wrap(spacing: 4, children: [
            TextButton.icon(
              onPressed: busy ? null : _addPos,
              icon: const Icon(Icons.credit_card, size: 18),
              label: const Text('Allega lo scontrino del POS'),
            ),
            if (e.imageFile != null)
              TextButton.icon(
                onPressed: busy ? null : _findPos,
                icon: const Icon(Icons.screen_rotation_alt, size: 18),
                label: const Text('Cerca il POS capovolto o di lato'),
              ),
          ]),
      ]),
    ];
  }

  /// Valore già scelto, con "Cambia" per vedere le alternative.
  Widget _chosen(String label, VoidCallback onChange) {
    final p = context.pal;
    return Row(children: [
      Flexible(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(20)),
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.onPrimary)),
        ),
      ),
      const SizedBox(width: 6),
      TextButton(onPressed: onChange, child: const Text('Cambia')),
    ]);
  }

  /// Scheda del documento confermato: solo i valori, senza campi da compilare né alternative.
  List<Widget> _details() {
    final p = context.pal;
    final reg = regimeOf(e.category);
    final who = store.personByCf(e.cf);
    final meta = CAT_META[e.category];
    Widget row(String k, String v, {bool mono = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 120, child: Text(k, style: TextStyle(color: p.muted, fontSize: 13.5))),
            Expanded(
              child: Text(v.isEmpty ? '—' : v,
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, fontFamily: mono ? fontMono : null)),
            ),
          ]),
        );
    return [
      Paper(
        child: Builder(builder: (context) {
          final p = context.pal; // colori di dentro il riepilogo
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.supplier.isEmpty ? (docTypes[e.type] ?? 'Documento') : e.supplier,
                style: TextStyle(fontFamily: fontHead, fontSize: 22, fontWeight: FontWeight.w600, color: p.ink)),
            const SizedBox(height: 2),
            Text('${isoToIt(e.date)} · ${docTypes[e.type] ?? e.type} · competenza ${e.fiscalYear}',
                style: TextStyle(fontFamily: fontMono, fontSize: 12.5, color: p.muted)),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              if (reg == 'none')
                const Tag('Da classificare', kind: TagKind.none)
              else
                Tag('${shortCat(e.category)} · ${catName(e.category)}', kind: reg == 'ded' ? TagKind.ded : TagKind.cat),
              if (who != null)
                Tag(who.label, kind: TagKind.person)
              else if (e.cf.isNotEmpty)
                Tag(e.cf, kind: TagKind.person),
            ]),
            Divider(color: p.line, height: 22),
            SumLine('Totale documento', e.amount),
            if (e.notAdmitted > 0.004) SumLine('Non detraibile', e.notAdmitted, color: p.muted),
            if (e.refunded > 0.004)
              SumLine(e.refundAll ? 'Rimborsato per intero' : 'Rimborso mutua o fondo', e.refunded, color: p.accent),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(child: Kicker(reg == 'ded' ? 'Deducibile' : 'In detrazione', color: p.primary)),
              Money(reg == 'none' ? 0 : e.net, size: 22, color: reg == 'ded' ? p.ded : p.primary),
            ]),
          ]);
        }),
      ),
      const SizedBox(height: 10),
      CardBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 120, child: Text('Persona', style: TextStyle(color: p.muted, fontSize: 13.5))),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (who != null) Text(who.label, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500)),
                  if (e.cf.isEmpty)
                    const Text('—')
                  else
                    CfText(e.cf,
                        style: who == null
                            ? const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500)
                            : TextStyle(fontSize: 13, color: p.muted)),
                ]),
              ),
            ]),
          ),
          row('P.IVA fornitore', e.supplierVat, mono: true),
          if (e.summary.isNotEmpty) row('Sunto', e.summary),
          if (e.posAmount != null) row('Scontrino POS', '${euro(e.posAmount!)} €', mono: true),
          if (e.pay.isNotEmpty) row('Pagato con', payLabels[e.pay]!),
          if (payWarning(e.category, e.type, '${e.supplier} ${e.summary}', e.pay) case final w?)
            Padding(padding: const EdgeInsets.only(top: 6), child: Notice(w, bad: e.pay == 'cont')),
          if (cfWarning(e.category, e.cf) case final w?)
            Padding(padding: const EdgeInsets.only(top: 6), child: Notice(w)),
          if (e.note.isNotEmpty) row('Note', e.note),
          if (reg == 'none')
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Notice('Da classificare: non entra nei totali finché non scegli un rigo con Modifica.'),
            )
          else if (meta != null && meta.hint.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(meta.hint, style: TextStyle(fontSize: 12.5, color: p.muted)),
            ),
        ]),
      ),
    ];
  }

  Widget _actions() {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: BoxDecoration(color: p.surface, border: Border(top: BorderSide(color: p.line))),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Notice(error!, bad: true)),
          Row(children: [
            if (!widget.isNew) ...[
              IconButton.outlined(
                tooltip: 'Elimina documento',
                color: p.bad,
                style: IconButton.styleFrom(side: BorderSide(color: p.bad), minimumSize: const Size(46, 46)),
                onPressed: busy ? null : _delete,
                icon: const Icon(Icons.delete_outline),
              ),
              const SizedBox(width: 8),
            ],
            if (!editing) ...[
              Expanded(
                flex: 2,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                  onPressed: () => widget.onClose(false),
                  child: const Text('Chiudi', maxLines: 1, softWrap: false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  onPressed: () => setState(() => editing = true),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Modifica'),
                ),
              ),
            ] else ...[
              Expanded(
                flex: 2,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                  onPressed: () => widget.isNew ? widget.onClose(false) : setState(() => editing = false),
                  child: const Text('Annulla', maxLines: 1, softWrap: false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(flex: 3, child: FilledButton(onPressed: busy ? null : _save, child: const Text('Salva'))),
            ],
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final img = e.imageFile;
    final hasImg = img != null && File(img).existsSync();
    return LayoutBuilder(builder: (context, box) {
      final side = box.maxWidth >= 640 && hasImg;
      final form = ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        children: [
          if (hasImg && !side)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GestureDetector(
                onTap: () => _zoomPhoto(img),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(children: [
                    SizedBox(
                      height: 150,
                      width: double.infinity,
                      child: Image.file(File(img), fit: BoxFit.cover, alignment: Alignment.topCenter, cacheWidth: 900),
                    ),
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                        child: const Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.zoom_in, size: 16, color: Colors.white),
                          SizedBox(width: 4),
                          Text('Ingrandisci', style: TextStyle(color: Colors.white, fontSize: 12)),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ...(editing ? _fields() : _details()),
        ],
      );
      return Column(children: [
        Expanded(
          child: side
              ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(
                    flex: 4,
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(12, 12, 0, 12),
                      decoration: BoxDecoration(
                        color: p.raise,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: p.line),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InteractiveViewer(maxScale: 6, child: Image.file(File(img), fit: BoxFit.contain)),
                    ),
                  ),
                  Expanded(flex: 6, child: form),
                ])
              : form,
        ),
        _actions(),
      ]);
    });
  }
}

/// Telefono: la verifica a tutto schermo.
class VerifyPage extends StatelessWidget {
  final Store store;
  final Expense expense;
  final bool isNew;
  final int? readMs;
  const VerifyPage({super.key, required this.store, required this.expense, this.isNew = false, this.readMs});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(isNew ? 'Verifica i dati' : 'Documento',
              style:
                  TextStyle(fontFamily: fontHead, fontWeight: FontWeight.w600, fontSize: 20, color: context.pal.ink)),
        ),
        body: VerifyPanel(
          store: store,
          expense: expense,
          isNew: isNew,
          readMs: readMs,
          onClose: (_) => Navigator.of(context).pop(),
        ),
      );
}
