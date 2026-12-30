import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/calc/sim730.dart';
import '../core/parse/js_compat.dart';
import '../core/parse/rules.g.dart' show CAT_META;
import '../data/calc.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../ocr/pdf_reader.dart';
import 'format.dart';
import 'pick.dart';
import 'theme.dart';
import 'widgets.dart';

/// Calcolo del 730: redditi dell'anno (anche dalla CU in PDF), dati che si ripetono, risultato con grafico
/// e prospetto del 730-3. Stessi calcoli della web app.
class CalcView extends StatefulWidget {
  final Store store;
  final int year;
  final bool wide;
  final VoidCallback? onOpenPeople;
  const CalcView({super.key, required this.store, required this.year, this.wide = false, this.onOpenPeople});

  @override
  State<CalcView> createState() => _CalcViewState();
}

const _numFields = [
  's-income', 's-days', 's-days-p', 's-altri', 's-rit', 's-rit-d', 's-acc', 's-atr-r', 's-atr-c',
  's-terr', 's-faba', 's-fabm', 's-areg', //
  's-acom',
];

class _CalcViewState extends State<CalcView> {
  late CalcProfile prof;
  final ctl = <String, TextEditingController>{};

  /// Righi del quadro C (lavoro e pensione separati) e le loro caselle del reddito.
  var cRowsNow = <CRow>[];
  final cCtl = <TextEditingController>[];
  final rate = TextEditingController();
  String person = '';
  bool showAll = false;
  bool readingCu = false;
  String cuMsg = '';
  Timer? _debounce;

  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CalcView old) {
    super.didUpdateWidget(old);
    if (old.year != widget.year) _load();
  }

  void _load() {
    prof = store.profileFor(widget.year);
    for (final k in _numFields) {
      (ctl[k] ??= TextEditingController()).text = prof.text(k).replaceAll('.', ',');
    }
    rate.text = prof.text('s-rate');
    cuMsg = '';
    _loadCRows();
  }

  void _loadCRows() {
    cRowsNow = cRows(prof);
    for (final c in cCtl) {
      c.dispose();
    }
    cCtl
      ..clear()
      ..addAll([for (final x in cRowsNow) TextEditingController(text: x.r.replaceAll('.', ','))]);
  }

  void _saveCRows() {
    setState(() => setCRows(prof, cRowsNow));
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => store.saveProfile(prof));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in ctl.values) {
      c.dispose();
    }
    for (final c in cCtl) {
      c.dispose();
    }
    rate.dispose();
    super.dispose();
  }

  void _set(String k, Object? v) {
    setState(() {
      prof.f[k] = v;
      if (carriedFields.contains(k)) prof.reviewed.add(k);
      if (k == 's-atr-r' || k == 's-atr-c') {
        final t = prof.number('s-atr-r') + prof.number('s-atr-c');
        prof.f['s-atr'] = t == 0 ? '' : '${round2(t)}';
      }
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => store.saveProfile(prof));
  }

  void _setNum(String k, String text) => _set(k, text.trim().replaceAll('.', '').replaceAll(',', '.'));

  // ------------------------------------------------------------------ CU

  Future<void> _loadCu() async {
    final files = await pickAny(const ['pdf']);
    if (files.isEmpty) return;
    final picked = files.first;
    setState(() {
      readingCu = true;
      cuMsg = '';
    });
    try {
      final f = picked;
      final bytes = f.path != null ? await File(f.path!).readAsBytes() : await f.readAsBytes();
      final cu = parseCU(await pdfCuItems(bytes));
      if (cu == null) {
        setState(() => cuMsg = 'Non trovo i dati della CU in questo PDF. Controlla che sia una Certificazione Unica '
            'con testo selezionabile, non una foto.');
        return;
      }
      await _applyCu(cu);
    } catch (e) {
      setState(() => cuMsg = 'Non riesco a leggere il PDF ($e). Puoi inserire i dati a mano.');
    } finally {
      if (mounted) setState(() => readingCu = false);
    }
  }

  Future<void> _applyCu(Map<String, Object?> o) async {
    final y = o['anno'] as int? ?? widget.year;
    final target = y == widget.year ? prof : store.profileFor(y);
    double n(String k) => (o[k] as num?)?.toDouble() ?? 0;
    String s(double v) => v == 0 ? '' : _plain(v);
    final reddito = n('reddito');
    final com = round2(n('addComAcc') + n('addComSaldo'));
    // la CU riempie il quadro C con un rigo; gli altri redditi si aggiungono con «Aggiungi rigo»
    final pens = o['kind'] == 'pensione';
    setCRows(target, [
      CRow(const {'dipendente': '2', 'pensione': '1', 'assimilato': 'A'}[o['kind']] ?? '2',
          d: o['determinato'] == true, r: _plain(reddito))
    ]);
    target.f
      ..['s-days'] = pens ? '' : _plain(n('giorni'))
      ..['s-days-p'] = pens ? _plain(n('giorni')) : '';
    target.f
      ..['s-rit'] = s(n('ritenute'))
      ..['s-acc'] = s(n('accIrpef'))
      ..['s-atr-r'] = s(round2(n('addReg')))
      ..['s-atr-c'] = s(com)
      ..['s-atr'] = s(round2(n('addReg') + com));
    if (reddito > 0 && n('addReg') > 0 && (round2(addRegPiemonte(reddito, y)) - n('addReg')).abs() <= 1.5) {
      target.f['s-reg'] = 'piemonte';
    }
    if (reddito > 0) {
      target.f['s-areg'] = n('addReg') == 0 ? '' : _plain(jsRound(n('addReg') / reddito * 1e6) / 1e4);
      target.f['s-acom'] = com == 0 ? '' : _plain(jsRound(com / reddito * 1e6) / 1e4);
    }
    target.cu = o;
    await store.saveProfile(target);
    // ruoli dalla CU: il dichiarante e i familiari a carico
    final msgs = <String>[];
    final cf = o['cf'] as String?;
    final hasDich = store.people.any((p) => p.rel == 'dich');
    final me = cf == null ? null : store.personByCf(cf);
    if (me != null && !hasDich) {
      await store.savePerson(me.copyWith(rel: 'dich'));
      msgs.add('«${me.label}» impostato come dichiarante');
    } else if (cf != null && me == null) {
      msgs.add('il tuo codice fiscale della CU non è tra le Persone: aggiungilo come dichiarante');
    }
    for (final f in (o['famCf'] as List? ?? const []).cast<String>()) {
      final p = store.personByCf(f);
      if (p != null && p.rel.isEmpty) {
        await store.savePerson(p.copyWith(rel: 'con'));
        msgs.add('«${p.label}» impostato come coniuge a carico (dalla CU)');
      } else if (p == null) {
        msgs.add('un familiare a carico indicato nella CU non è tra le Persone');
      }
    }
    if (!mounted) return;
    setState(() {
      if (y == widget.year) _load();
      cuMsg = [
        if (y != widget.year) 'La CU è dell’anno $y: i dati sono stati salvati in quell’anno.',
        ...msgs,
      ].join('\n');
    });
  }

  // ------------------------------------------------------------------ interfaccia

  final _k1 = GlobalKey(), _k2 = GlobalKey(), _k3 = GlobalKey();
  bool? recurOpen; // null: aperto solo se ci sono dati da controllare o da inserire

  void _goTo(GlobalKey k) {
    final c = k.currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final run = runCalc(store.expenses, store.people, prof, widget.year, person: person);
    final pending = prof.pendingCarried.isNotEmpty;
    final hasIncome =
        prof.number('s-income') + prof.number('s-altri') + prof.number('s-terr') + prof.number('s-faba') > 0;
    final step1 = <Widget>[
      _stepHead(p, 1, 'Dati che si ripetono', 'Famiglia, rate di lavori, addizionali: passano all’anno dopo',
          done: !pending, key: _k1),
      _recurringSection(p, run),
    ];
    final step2 = <Widget>[
      _stepHead(p, 2, 'Dati di quest’anno', 'Dalla CU in PDF o scritti a mano', done: hasIncome, key: _k2),
      _thisYearSection(p),
    ];
    final step3 = <Widget>[
      _stepHead(p, 3, 'Simulazione del 730', 'Con le spese dei documenti dell’anno',
          done: run != null && run.has, key: _k3),
      ..._simulation(p, run),
    ];
    final top = _header(p, run, pending, hasIncome);
    if (widget.wide) {
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          flex: 5,
          child: ListView(padding: const EdgeInsets.all(14), children: [
            top,
            const SizedBox(height: 14),
            ...step1,
            const SizedBox(height: 18),
            ...step2,
          ]),
        ),
        Expanded(
          flex: 6,
          child: ListView(padding: const EdgeInsets.fromLTRB(0, 14, 14, 14), children: step3),
        ),
      ]);
    }
    return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 28), children: [
      top,
      const SizedBox(height: 14),
      ...step1,
      const SizedBox(height: 18),
      ...step2,
      const SizedBox(height: 18),
      ...step3,
    ]);
  }

  /// Intestazione di un passo: numero nel cerchio (spunta quando è a posto), titolo, sottotitolo.
  Widget _stepHead(Palette p, int n, String title, String sub, {required bool done, Key? key}) => Padding(
        key: key,
        padding: const EdgeInsets.only(bottom: 8, left: 2),
        child: Row(children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? p.primary : p.surface,
              border: Border.all(color: p.primary, width: 2),
            ),
            child: done
                ? Icon(Icons.check, size: 17, color: p.onPrimary)
                : Text('$n', style: TextStyle(fontWeight: FontWeight.w700, color: p.primary)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: TextStyle(fontFamily: fontHead, fontSize: 19, fontWeight: FontWeight.w600, color: p.ink)),
              Text(sub, style: TextStyle(color: p.muted, fontSize: 12.5)),
            ]),
          ),
        ]),
      );

  Widget _title(String t, Palette p) =>
      Text(t, style: TextStyle(fontFamily: fontHead, fontSize: 21, fontWeight: FontWeight.w600, color: p.ink));

  Widget _header(Palette p, CalcRun? run, bool pending, bool hasIncome) {
    Widget chip(int n, String label, bool ok, GlobalKey k) => ActionChip(
          avatar: Icon(ok ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 18, color: ok ? p.primary : (n == 1 && pending ? p.accent : p.muted)),
          label: Text(label),
          onPressed: () => _goTo(k),
        );
    final ben = run?.s.totale;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Calcolo 730 · redditi ${widget.year}',
          style: TextStyle(fontFamily: fontHead, fontSize: 24, fontWeight: FontWeight.w600, color: p.ink)),
      Text('Stima indicativa, con le regole del 730/${widget.year + 1}.',
          style: TextStyle(color: p.muted, fontSize: 13)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 6, children: [
        chip(1, pending ? 'Ricorrenti da controllare' : 'Ricorrenti', !pending, _k1),
        chip(2, 'Quest’anno', hasIncome, _k2),
        chip(3, ben != null && run!.has ? 'Simulazione · risparmio ${euro(ben)}' : 'Simulazione',
            run != null && run.has, _k3),
      ]),
    ]);
  }

  Widget _familyCard(Palette p, CalcRun? run) {
    final fam = familyFromPeople([for (final p in store.people) famPerson(p, widget.year)], widget.year);
    return CardBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Kicker('Famiglia', color: p.primary),
        const SizedBox(height: 6),
        if (fam != null) ...[
          Text('Dichiarante: ${store.personByCf(fam.dich.cf)?.label ?? fam.dich.cf}',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          for (final d in fam.dettagli.isEmpty ? ['Nessun familiare a carico indicato.'] : fam.dettagli)
            Text(d, style: TextStyle(color: p.muted, fontSize: 13.5)),
        ] else ...[
          Text(
              'Nessun dichiarante indicato: nella scheda Persone assegna i ruoli (dichiarante, coniuge, figli, '
              'ascendenti). Fino ad allora il calcolo usa le persone scelte qui sotto e nessuna detrazione familiare.',
              style: TextStyle(color: p.muted, fontSize: 13.5)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: person,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Persona'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Tutte')),
              for (final cf in {for (final e in store.expenses) e.cf}.where((c) => c.isNotEmpty))
                DropdownMenuItem(value: cf, child: Text(store.personByCf(cf)?.label ?? cf)),
              if (store.expenses.any((e) => e.cf.isEmpty))
                const DropdownMenuItem(value: '_none', child: Text('Senza codice fiscale')),
            ],
            onChanged: (v) => setState(() => person = v ?? ''),
          ),
        ],
        if (widget.onOpenPeople != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: widget.onOpenPeople, child: const Text('Apri la scheda Persone')),
          ),
      ]),
    );
  }

  Widget _numField(String k, String label, {String hint = '0,00', bool carried = false, bool integer = false}) {
    final p = context.pal;
    final flagged = carried && prof.pendingCarried.contains(k);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: flagged ? BoxDecoration(border: Border(left: BorderSide(color: p.accent, width: 3))) : null,
        padding: flagged ? const EdgeInsets.only(left: 8) : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FieldLabel(carried ? '↻ $label' : label),
          TextField(
            controller: ctl[k],
            keyboardType: TextInputType.numberWithOptions(decimal: !integer),
            style: TextStyle(fontFamily: fontMono),
            decoration: InputDecoration(hintText: hint),
            onChanged: (v) => _setNum(k, v),
          ),
        ]),
      ),
    );
  }

  Widget _two(Widget a, Widget b) => LayoutBuilder(
        builder: (context, box) => box.maxWidth < 420
            ? Column(children: [a, b])
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: a),
                const SizedBox(width: 10),
                Expanded(child: b),
              ]),
      );

  Widget _switch(String k, String label, {bool carried = true}) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: prof.flag(k),
        title: Text(carried ? '↻ $label' : label, style: const TextStyle(fontSize: 14)),
        onChanged: (v) => _set(k, v),
      );

  Widget _recurringCard(Palette p) {
    final info = rateInfo(rate.text, widget.year);
    return CardBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Kicker('Rate di lavori e addizionali', color: p.primary),
        Text('I campi con ↻ passano in automatico all’anno dopo.', style: TextStyle(color: p.muted, fontSize: 13)),
        const SizedBox(height: 10),
        _switch('s-main', 'Lavori edilizi dell’anno sull’abitazione principale (aliquota maggiore)'),
        const FieldLabel('↻ Rate in corso: ristrutturazioni e mobili di anni precedenti'),
        TextField(
          controller: rate,
          minLines: 2,
          maxLines: 6,
          style: TextStyle(fontFamily: fontMono, fontSize: 14),
          decoration: const InputDecoration(
              hintText: 'Una per riga: anno, spesa, percentuale. Es.\n2023 31929 50\n'
                  '2023 1128 50 arredo'),
          onChanged: (v) => _set('s-rate', v),
        ),
        for (final r in info)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
                '${r.arr ? 'Mobili' : 'Ristrutturazione'}${r.year != null ? ' ${r.year}' : ''}: ${euro(r.spesa)} al '
                '${_plain(r.pct)}% · nel ${widget.year} ${r.state}'
                '${r.quota != null ? ' · detrazione ${euro(r.quota!)}' : ''}${r.last != null ? ' · ultima ${r.last}' : ''}',
                style: TextStyle(color: p.muted, fontSize: 12.5)),
          ),
        const SizedBox(height: 12),
        const FieldLabel('↻ Addizionale regionale'),
        PickChips<String>(
          items: const [('', 'Aliquota fissa'), ('piemonte', 'Piemonte (scaglioni)')],
          selected: prof.text('s-reg'),
          onPick: (v) => _set('s-reg', v),
        ),
        const SizedBox(height: 8),
        _two(
            prof.text('s-reg') == 'piemonte'
                ? const SizedBox.shrink()
                : _numField('s-areg', 'Regionale fissa (%)', hint: 'Es. 1,73', carried: true),
            _numField('s-acom', 'Comunale (%)', hint: 'Es. 0,8', carried: true)),
        _switch('s-round', 'Arrotonda all’euro come il modello 730'),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.tonalIcon(
            onPressed: () => setState(() {
              prof.reviewed.addAll(carriedFields);
              store.saveProfile(prof);
              recurOpen = false;
            }),
            icon: const Icon(Icons.check, size: 18),
            label: const Text('Fatto'),
          ),
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Regole applicate a questo anno', style: TextStyle(fontSize: 14)),
          children: [
            for (final n in yearNotes(widget.year))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(n, style: TextStyle(color: p.muted, fontSize: 12.5)),
              ),
          ],
        ),
      ]),
    );
  }

  bool get _recurEmpty =>
      prof.text('s-rate').trim().isEmpty &&
      prof.number('s-areg') == 0 &&
      prof.number('s-acom') == 0 &&
      prof.text('s-reg').isEmpty;

  /// Passo 1: famiglia e dati ricorrenti; quando sono a posto si mostra solo il riepilogo.
  Widget _recurringSection(Palette p, CalcRun? run) {
    final pending = prof.pendingCarried;
    final openNow = recurOpen ?? (pending.isNotEmpty || _recurEmpty);
    final notice = pending.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Notice('Ho riportato dal ${prof.carried} i dati che si ripetono: controlla i campi segnati a '
                'sinistra e tocca «Fatto».'),
          );
    if (openNow) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (notice != null) notice,
        _familyCard(p, run),
        const SizedBox(height: 10),
        _recurringCard(p),
      ]);
    }
    final fam = familyFromPeople([for (final p in store.people) famPerson(p, widget.year)], widget.year);
    final rate = parseRate(prof.text('s-rate'), widget.year);
    final items = <(IconData, String)>[
      if (rate.isNotEmpty) (Icons.construction, '${rate.length} ${rate.length == 1 ? 'rata' : 'rate'} di lavori'),
      (
        Icons.account_balance_outlined,
        prof.text('s-reg') == 'piemonte'
            ? 'Regionale Piemonte'
            : 'Regionale ${prof.number('s-areg') == 0 ? '—' : '${_plain(prof.number('s-areg')).replaceAll('.', ',')}%'}'
      ),
      (
        Icons.location_city,
        'Comunale ${prof.number('s-acom') == 0 ? '—' : '${_plain(prof.number('s-acom')).replaceAll('.', ',')}%'}'
      ),
    ];
    return CardBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.family_restroom, size: 20, color: p.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              fam == null
                  ? 'Nessun dichiarante indicato'
                  : '${store.personByCf(fam.dich.cf)?.label ?? fam.dich.cf}'
                      '${fam.coniuge ? ' · coniuge a carico' : ''}'
                      '${fam.figliTot > 0 ? ' · ${fam.figliTot} ${fam.figliTot == 1 ? 'figlio' : 'figli'}' : ''}'
                      '${fam.altri > 0 ? ' · ${fam.altri} ascendent${fam.altri == 1 ? 'e' : 'i'}' : ''}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (ic, t) in items)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: p.tint, borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(ic, size: 15, color: p.primary),
                const SizedBox(width: 6),
                Text(t, style: TextStyle(fontSize: 13, color: p.ink)),
              ]),
            ),
        ]),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => setState(() => recurOpen = true),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Modifica'),
          ),
        ),
      ]),
    );
  }

  /// Passo 2: redditi e ritenute dell'anno, quadro per quadro, con la CU nello stesso riquadro.
  Widget _thisYearSection(Palette p) => _incomeCard(p);

  final _shownQ = <String>{}; // quadri aggiunti a mano, ancora vuoti

  bool _hasQ(String q) {
    final pend = prof.pendingCarried;
    return switch (q) {
          'D' => prof.number('s-altri') + prof.number('s-rit-d') > 0,
          'A' => prof.number('s-terr') > 0 || pend.contains('s-terr'),
          'B' =>
            prof.number('s-faba') + prof.number('s-fabm') > 0 || pend.contains('s-faba') || pend.contains('s-fabm'),
          _ => true,
        } ||
        _shownQ.contains(q);
  }

  /// Casella numerica compatta, allineata a destra; bordo colorato se il dato riportato va controllato.
  Widget _cell(String k, {String hint = '0', bool integer = false}) {
    final p = context.pal;
    final flagged = prof.pendingCarried.contains(k);
    final side = BorderSide(color: flagged ? p.accent : p.line, width: flagged ? 1.6 : 1);
    return TextField(
      controller: ctl[k],
      textAlign: TextAlign.right,
      keyboardType: TextInputType.numberWithOptions(decimal: !integer),
      style: TextStyle(fontFamily: fontMono, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        contentPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(9), borderSide: side),
      ),
      onChanged: (v) => _setNum(k, v),
    );
  }

  Widget _colHead(Palette p, String t) => Text(t.toUpperCase(),
      textAlign: TextAlign.right,
      style: TextStyle(fontSize: 10.5, letterSpacing: 0.6, color: p.muted, fontWeight: FontWeight.w700));

  Widget _badge(Palette p, String q) => Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: p.tint, borderRadius: BorderRadius.circular(7)),
        child: Text(q, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: p.primary)),
      );

  /// Quadro C: un rigo per ogni reddito (tipo, tempo determinato o no, importo), il totale con le ritenute
  /// e i giorni del rigo C5 per lavoro e pensione.
  List<Widget> _quadroC(Palette p, double col) {
    final rows = cRowsNow;
    final tot = rows.fold(0.0, (a, x) => a + x.amount);
    final hasLav = rows.any((x) => x.t == '2' || x.t == 'A');
    final hasPens = rows.any((x) => x.t == '1');
    final small = TextStyle(fontSize: 12, color: p.muted);
    final (lavD, pensD) = cDays(prof, rows);
    final over = hasLav && hasPens && prof.text('s-days-p').trim().isNotEmpty && lavD + pensD > 365;
    Widget total() => Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 11),
          alignment: Alignment.centerRight,
          decoration: BoxDecoration(color: p.raise, borderRadius: BorderRadius.circular(9)),
          child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(tot == 0 ? '0' : euro(tot).replaceAll(' €', ''),
                  style: TextStyle(fontFamily: fontMono, fontSize: 14, color: p.ink, fontWeight: FontWeight.w600))),
        );
    Widget chip(String text, {bool strong = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(color: p.tint, borderRadius: BorderRadius.circular(18)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
                child: Text(text,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12.5, color: p.ink, fontWeight: strong ? FontWeight.w600 : FontWeight.w500))),
            Icon(Icons.arrow_drop_down, size: 18, color: p.muted),
          ]),
        );
    Widget typePick(int i) => PopupMenuButton<String>(
          tooltip: 'Tipo di reddito',
          initialValue: rows[i].t,
          onSelected: (v) {
            rows[i].t = v;
            if (v != '2') rows[i].d = false;
            _saveCRows();
          },
          itemBuilder: (_) => [
            for (final e in cRowTypes.entries)
              PopupMenuItem(
                  value: e.key, child: Text(e.key == '2' || e.key == '1' ? '${e.value} (codice ${e.key})' : e.value)),
          ],
          child: chip(cRowTypes[rows[i].t]!, strong: true),
        );
    Widget detPick(int i) => PopupMenuButton<bool>(
          tooltip: 'Contratto',
          initialValue: rows[i].d,
          onSelected: (v) {
            rows[i].d = v;
            _saveCRows();
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: false, child: Text('Tempo indeterminato')),
            PopupMenuItem(value: true, child: Text('Tempo determinato')),
          ],
          child: chip(rows[i].d ? 'Determinato' : 'Indeterminato'),
        );
    Widget amountCell(int i) => TextField(
          controller: cCtl[i],
          textAlign: TextAlign.right,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: TextStyle(fontFamily: fontMono, fontSize: 14),
          decoration:
              const InputDecoration(hintText: '0', contentPadding: EdgeInsets.symmetric(horizontal: 9, vertical: 9)),
          onChanged: (v) {
            rows[i].r = v.trim().replaceAll('.', '').replaceAll(',', '.');
            _saveCRows();
          },
        );
    Widget rigo(int i) => Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.fromLTRB(8, 6, 4, 8),
          decoration: BoxDecoration(
            border: Border.all(color: p.line),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('C${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.primary)),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  typePick(i),
                  if (rows[i].t == '2') detPick(i),
                ]),
              ),
              if (rows.length > 1)
                IconButton(
                  tooltip: 'Togli il rigo C${i + 1}',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close, size: 18, color: p.muted),
                  onPressed: () {
                    rows.removeAt(i);
                    cCtl.removeAt(i).dispose();
                    _saveCRows();
                  },
                ),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              const SizedBox(width: 26),
              Expanded(child: Text('Reddito', style: small)),
              const SizedBox(width: 8),
              SizedBox(width: col > 0 ? col : 130, child: amountCell(i)),
              const SizedBox(width: 6),
            ]),
          ]),
        );
    Widget days(String k, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: small),
          const SizedBox(width: 6),
          SizedBox(width: 64, child: _cell(k, hint: k == 's-days' ? '365' : '${cDays(prof, rows).$2}', integer: true)),
        ]);
    return [
      _qRow(p, col,
          q: 'C',
          title: 'Lavoro o pensione',
          sub: rows.length > 1 ? 'totale dei ${rows.length} righi' : null,
          incomeW: total(),
          rit: 's-rit'),
      Padding(
        padding: const EdgeInsets.only(left: 32, top: 2, bottom: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
                'Un rigo per ogni CU o reddito: tipo (codice 2 lavoro dipendente, 1 pensione), contratto e reddito '
                '(punti 1, 2 o 3 della CU).',
                style: small),
          ),
          for (var i = 0; i < rows.length; i++) rigo(i),
          Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (rows.length < 6)
              TextButton.icon(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: () {
                  rows.add(CRow(rows.any((x) => x.t == '1') ? '2' : (rows.any((x) => x.t == '2') ? '1' : '2')));
                  cCtl.add(TextEditingController());
                  _saveCRows();
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Aggiungi rigo'),
              ),
            if (hasLav || !hasPens) days('s-days', 'giorni lavoro (C5 col. 1)'),
            if (hasPens) days('s-days-p', 'giorni pensione (C5 col. 2)'),
          ]),
          if (over)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                  'I giorni di lavoro e di pensione insieme non possono superare 365: '
                  'i periodi in cui li hai avuti tutti e due si contano una volta sola.',
                  style: TextStyle(fontSize: 12, color: p.bad)),
            ),
        ]),
      ),
    ];
  }

  /// Riga di un quadro: lettera, nome, reddito e (se c'è) ritenute.
  /// Con [col] = 0 (schermi stretti) il nome sta sopra e le due caselle sotto, affiancate.
  /// Succede anche con il testo ingrandito dalle impostazioni.
  Widget _qRow(Palette p, double col,
      {String? q,
      required String title,
      String? sub,
      String? income,
      Widget? incomeW,
      String? rit,
      bool carried = false}) {
    if (col <= 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            q == null ? const SizedBox(width: 24) : _badge(p, q),
            const SizedBox(width: 8),
            Flexible(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: title,
                      style: TextStyle(fontWeight: q == null ? FontWeight.w500 : FontWeight.w600, color: p.ink)),
                  if (sub != null) TextSpan(text: '  $sub', style: TextStyle(fontSize: 12, color: p.muted)),
                ]),
                style: const TextStyle(fontSize: 13.5),
              ),
            ),
            if (carried) ...[const SizedBox(width: 5), Icon(Icons.autorenew, size: 13, color: p.muted)],
          ]),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 32),
            child: Row(children: [
              Expanded(child: incomeW ?? _cell(income!)),
              const SizedBox(width: 8),
              Expanded(child: rit == null ? const SizedBox.shrink() : _cell(rit)),
            ]),
          ),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        q == null ? const SizedBox(width: 24) : _badge(p, q),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                  child: Text(title,
                      style: TextStyle(fontSize: 13.5, fontWeight: q == null ? FontWeight.w500 : FontWeight.w600))),
              if (carried) ...[const SizedBox(width: 4), Icon(Icons.autorenew, size: 13, color: p.muted)],
            ]),
            if (sub != null) Text(sub, style: TextStyle(fontSize: 11.5, color: p.muted)),
          ]),
        ),
        const SizedBox(width: 6),
        SizedBox(width: col, child: incomeW ?? _cell(income!)),
        const SizedBox(width: 6),
        SizedBox(
          width: col,
          child: rit == null ? Center(child: Text('–', style: TextStyle(color: p.muted))) : _cell(rit),
        ),
      ]),
    );
  }

  Widget _mini(Palette p, String label, Widget field) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: p.muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 3),
        field,
      ]);

  Widget _incomeCard(Palette p) {
    final cu = prof.cu;
    double n(String k) => (cu?[k] as num?)?.toDouble() ?? 0;
    const kinds = {
      'dipendente': 'Dipendente',
      'pensione': 'Pensione',
      'assimilato': 'Assimilati',
      'nessuno': 'Altro',
    };
    final totInc = prof.number('s-income') +
        prof.number('s-altri') +
        prof.number('s-terr') +
        prof.number('s-faba') +
        prof.number('s-fabm');
    final totRit = prof.number('s-rit') + prof.number('s-rit-d');
    final missing = [
      for (final (q, t) in const [('A', 'Terreni'), ('B', 'Fabbricati'), ('D', 'Altri redditi')])
        if (!_hasQ(q)) (q, t),
    ];
    return CardBox(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: LayoutBuilder(builder: (context, box) {
        // colonne affiancate solo se il nome del quadro ci sta comodo (conta anche la dimensione del testo)
        final wideCol = box.maxWidth < 480 ? 104.0 : 120.0;
        final col = box.maxWidth - 32 - 2 * wideCol - 12 >= MediaQuery.textScalerOf(context).scale(150) ? wideCol : 0.0;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Kicker('Redditi e ritenute ${widget.year}', color: p.primary),
            const TermInfo('Redditi e ritenute'),
            const Spacer(),
            if (readingCu)
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            else
              TextButton.icon(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: _loadCu,
                icon: const Icon(Icons.upload_file, size: 17),
                label: Text(cu == null ? 'Leggi la CU' : 'Altra CU'),
              ),
          ]),
          if (cu != null)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 6),
                title: Text(
                    'CU ${cu['anno'] ?? ''} letta · ${(kinds[cu['kind']] ?? '${cu['kind']}').toLowerCase()} · '
                    '${_plain(n('giorni'))} giorni',
                    style: TextStyle(fontSize: 12.5, color: p.muted)),
                children: [
                  for (final (l, v) in [
                    ('Addizionale regionale', n('addReg')),
                    ('Addizionale comunale (acconto + saldo)', round2(n('addComAcc') + n('addComSaldo'))),
                    ('Imposta lorda', n('impostaLorda')),
                    ('Detrazioni totali', n('totDetrazioni')),
                    ('Imposta netta', n('impostaNetta')),
                  ])
                    if (v != 0) SumLine(l, v),
                  if (n('assistenziali') != 0)
                    Text(
                        'Contributi assistenziali ${euro(n('assistenziali'))} (punto 441): già esclusi dal reddito, '
                        'non vanno dedotti di nuovo.',
                        style: TextStyle(color: p.muted, fontSize: 12)),
                  if (n('prevCompl') != 0)
                    Text(
                        'Previdenza complementare già dedotta in busta paga: ${euro(n('prevCompl'))} (punto 412). '
                        'Non aggiungere gli stessi versamenti come documento.',
                        style: TextStyle(color: p.muted, fontSize: 12)),
                ],
              ),
            ),
          if (cuMsg.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 6), child: Notice(cuMsg)),
          // intestazione delle colonne: sul telefono sopra le due caselle, che così hanno tutta la larghezza per i numeri
          Padding(
            padding: EdgeInsets.only(top: 2, bottom: 2, left: col > 0 ? 0 : 32),
            child: Row(children: [
              if (col > 0) const Spacer(),
              for (final (i, t) in const ['Reddito', 'Ritenute'].indexed) ...[
                if (col > 0 || i > 0) SizedBox(width: col > 0 ? 6 : 8),
                col > 0 ? SizedBox(width: col, child: _colHead(p, t)) : Expanded(child: _colHead(p, t)),
              ],
            ]),
          ),
          if (_hasQ('A')) _qRow(p, col, q: 'A', title: 'Terreni', income: 's-terr', carried: true),
          if (_hasQ('B')) ...[
            _qRow(p, col, q: 'B', title: 'Fabbricati', sub: 'altri immobili', income: 's-faba', carried: true),
            _qRow(p, col, title: 'Prima casa e pertinenze', income: 's-fabm', carried: true),
          ],
          ..._quadroC(p, col),
          if (_hasQ('D'))
            _qRow(p, col,
                q: 'D', title: 'Altri redditi', sub: 'es. lavoro occasionale', income: 's-altri', rit: 's-rit-d'),
          if (missing.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(spacing: 6, runSpacing: 4, children: [
                for (final (q, t) in missing)
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    avatar: Icon(Icons.add, size: 16, color: p.primary),
                    label: Text('$q · $t', style: const TextStyle(fontSize: 12.5)),
                    onPressed: () => setState(() => _shownQ.add(q)),
                  ),
              ]),
            ),
          Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1, color: p.line)),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _mini(p, 'Acconti IRPEF', _cell('s-acc'))),
            const SizedBox(width: 8),
            Expanded(child: _mini(p, 'Add. regionale', _cell('s-atr-r'))),
            const SizedBox(width: 8),
            Expanded(child: _mini(p, 'Add. comunale', _cell('s-atr-c'))),
          ]),
          if (totInc > 0) ...[
            const SizedBox(height: 8),
            Text('Totale redditi ${euro(totInc)}${totRit > 0 ? ' · ritenute ${euro(totRit)}' : ''}',
                style: TextStyle(fontSize: 12, color: p.muted)),
          ],
        ]);
      }),
    );
  }

  /// Riquadro con un numero importante.
  Widget _tile(Palette p, String label, double v, {Color? color, Color? bg, String? sub}) => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: bg ?? p.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: bg == null ? p.line : Colors.transparent),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: color == null ? p.muted : color.withValues(alpha: 0.85), fontSize: 12.5)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Money(v, size: 24, color: color ?? p.ink),
          ),
          if (sub != null)
            Text(sub, style: TextStyle(color: color == null ? p.muted : color.withValues(alpha: 0.85), fontSize: 11.5)),
        ]),
      );

  /// Passo 3: numeri principali, grafico, dettaglio e prospetto 730-3.
  List<Widget> _simulation(Palette p, CalcRun? run) {
    if (run == null) {
      return [
        const CardBox(child: Text('Nessun documento con un rigo del 730 per questo anno, e nessun reddito inserito.')),
      ];
    }
    final n = run.s;
    final out = <Widget>[];
    if (run.has) {
      final ex = n.ex!;
      final saldo = ex.saldo;
      final tiles = [
        ex.completo
            ? _tile(p, saldo > 0 ? 'Da versare con il 730 · stima' : 'A rimborso con il 730 · stima', saldo.abs(),
                color: p.onPrimary, bg: p.primary, sub: 'IRPEF e addizionali, meno ritenute e acconti')
            : _tile(p, 'IRPEF e addizionali dovute · stima', ex.dovuto,
                color: p.onPrimary, bg: p.primary, sub: 'Inserisci le ritenute per vedere il saldo'),
        _tile(p, 'Risparmio grazie alle spese', n.totale ?? 0, color: p.primary, bg: p.tint),
        _tile(p, 'IRPEF netta senza spese', n.nettaSenza ?? 0),
        _tile(p, 'IRPEF netta con le spese', n.nettaCon ?? 0),
      ];
      out.add(LayoutBuilder(builder: (context, box) {
        final cols = box.maxWidth >= 640 ? 4 : 2;
        final w = (box.maxWidth - 10 * (cols - 1)) / cols;
        return Wrap(spacing: 10, runSpacing: 10, children: [for (final t in tiles) SizedBox(width: w, child: t)]);
      }));
      out.add(const SizedBox(height: 12));
      if (run.cash > 0) {
        out.addAll([
          Notice(
              '${euro(run.cash)} € di spese pagate in contanti sono contati nella stima, ma per quelle spese la '
              'detrazione spetta solo con pagamento tracciabile: controllale nei documenti.',
              bad: true),
          const SizedBox(height: 10),
        ]);
      }
      if (run.noPay > 0) {
        out.addAll([
          Notice('${run.noPay} ${run.noPay == 1 ? 'spesa richiede' : 'spese richiedono'} il pagamento tracciabile e '
              'non ha${run.noPay == 1 ? '' : 'nno'} il modo di pagamento indicato: aprile e scegli «Pagato con».'),
          const SizedBox(height: 10),
        ]);
      }
    } else {
      out.addAll([
        const Notice('Per il risparmio e il saldo serve il reddito (passo 2). Intanto vedi detrazioni e spese.'),
        const SizedBox(height: 10),
      ]);
    }
    out.add(_resultCard(p, run));
    out.add(const SizedBox(height: 10));
    out.add(run.has
        ? _schemaCard(p, run)
        : CardBox(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _title('Sviluppo del calcolo (730-3)', p),
              const SizedBox(height: 6),
              Text('Il prospetto rigo per rigo compare appena c’è un reddito.',
                  style: TextStyle(color: p.muted, fontSize: 13.5)),
            ]),
          ));
    return out;
  }

  Widget _resultCard(Palette p, CalcRun? run) {
    if (run == null) {
      return const CardBox(
          child: Text('Nessun documento con un rigo del 730 per questo anno, e nessun reddito inserito.'));
    }
    final n = run.s;
    final notes = <String>[
      if (run.has && n.riordino != null)
        'Riordino delle detrazioni (reddito oltre 75.000): massimale ${euro(n.riordino!.max)} su '
            '${euro(n.riordino!.tot)} di spesa${n.riordino!.applied ? ': basi ridotte in proporzione.' : ': nessuna riduzione.'}'
            '${n.f120 != null ? ' Oltre 120.000 la detrazione si riduce al ${(100 * n.f120!).toStringAsFixed(1).replaceAll('.', ',')}%.' : ''}',
      if (run.family == null && run.people > 1)
        'Più persone nello stesso calcolo: nella scheda Persone indica chi è il dichiarante e chi è a carico.',
      if (run.family != null && run.esclusi > 0)
        '${run.esclusi} documenti di persone non a carico sono esclusi dal calcolo.',
    ];
    return Column(children: [
      if (run.s.rows.isNotEmpty) TaxChart(run: run),
      if (run.s.rows.isNotEmpty) const SizedBox(height: 10),
      CardBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _title('Detrazioni e deduzioni', p),
          for (final t in notes) ...[const SizedBox(height: 6), Notice(t)],
          const SizedBox(height: 8),
          for (final r in n.rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.label ?? shortCatName(r.cat), style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(
                        '${r.ded ? 'deduzione' : '${(100 * r.rate).toStringAsFixed(0)}%${r.tenth ? ' in 10 anni' : ''}'}'
                        '${r.flags.isNotEmpty ? ' · ${r.flags.join(', ')}' : ''}',
                        style: TextStyle(color: p.muted, fontSize: 12)),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Money(r.beneficio ?? 0, size: 14, color: r.beneficio == null ? p.muted : p.primary),
                  Text('base ${euro(r.base)}${r.spesa != r.base ? ' su ${euro(r.spesa)}' : ''}',
                      style: TextStyle(fontFamily: fontMono, color: p.muted, fontSize: 11.5)),
                ]),
              ]),
            ),
          Divider(color: p.line),
          SumLine('Detrazioni 19-30%', n.det19),
          SumLine('Detrazioni edilizie (1/10)', n.detEdil),
          if (run.has) ...[
            SumLine('Deduzioni (${euro(n.dedTot)}) → minore IRPEF', n.risparmioDed ?? 0),
            const SizedBox(height: 10),
            Text('Detrazioni di base (situazione familiare)',
                style: TextStyle(fontWeight: FontWeight.w600, color: p.ink)),
            for (final (l, v) in [
              ('Lavoro / pensione', n.base!.lavoro),
              ('Ulteriore detrazione lavoro dipendente', n.base!.ulteriore),
              ('Coniuge a carico', n.base!.coniuge),
              ('Figli 21-29 anni / disabili', n.base!.figli),
              ('Altri familiari a carico', n.base!.altri),
            ])
              if (v > 0) SumLine(l, v),
            SumLine('Totale detrazioni di base', n.base!.totale, strong: true),
            SumLine('IRPEF lorda dopo le deduzioni', n.imposta ?? 0),
            if (n.capped)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Notice('Le detrazioni superano l’IRPEF dovuta dopo quelle di base: il beneficio utilizzabile '
                    'è limitato a ${euro(n.detUsable)}.'),
              ),
            if (n.base!.totale > (n.lorda0 ?? 0))
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Notice('Le detrazioni di base superano l’IRPEF lorda: parte non è utilizzabile (per redditi '
                    'bassi può spettare il trattamento integrativo).'),
              ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Inserisci il reddito per calcolare anche il risparmio delle deduzioni e il totale.',
                  style: TextStyle(color: p.muted, fontSize: 13)),
            ),
          const SizedBox(height: 8),
          Text(
              'Aliquote IRPEF 23% fino a 28.000, ${(yearRules(widget.year).aliq2 * 100).round()}% fino a 50.000, '
              '43% oltre. I rimborsi da mutua sono già sottratti.',
              style: TextStyle(color: p.muted, fontSize: 12)),
        ]),
      ),
    ]);
  }

  Widget _schemaCard(Palette p, CalcRun run) {
    final secs = schema730(run, prof, widget.year, all: showAll);
    return CardBox(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          initiallyExpanded: true,
          title: _title('Sviluppo del calcolo (730-3)', p),
          childrenPadding: EdgeInsets.zero,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: showAll,
              title: const Text('Mostra anche i righi a zero', style: TextStyle(fontSize: 13.5)),
              onChanged: (v) => setState(() => showAll = v),
            ),
            for (final s in secs) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Align(alignment: Alignment.centerLeft, child: Kicker(s.title, color: p.primary)),
              ),
              for (final l in s.lines) _line(p, l),
              for (final t in s.notes)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(t, style: TextStyle(color: p.muted, fontSize: 12)),
                ),
            ],
            const SizedBox(height: 8),
            Text(
                'Tutti i righi sono in euro interi, come nel modello. Il saldo considera un solo reddito complessivo: '
                'altri crediti (bonus, residui di anni precedenti, IMU, cedolare secca, altri quadri) non sono inclusi.',
                style: TextStyle(color: p.muted, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _line(Palette p, Line730 l) {
    final weight = l.tot ? FontWeight.w700 : FontWeight.w500;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (l.code != null)
            SizedBox(
                width: 34,
                child: Text(l.code!,
                    style:
                        TextStyle(fontFamily: fontMono, color: p.accent, fontWeight: FontWeight.w600, fontSize: 13))),
          Expanded(child: Text(l.label, style: TextStyle(fontWeight: weight, fontSize: 13.5))),
          if (l.sign != null && l.sign!.isNotEmpty) Text('${l.sign} ', style: TextStyle(color: p.muted, fontSize: 12)),
          if (l.value != null)
            Text(euro(l.value!), style: TextStyle(fontFamily: fontMono, fontWeight: weight, fontSize: 13.5)),
        ]),
        for (final (t, v) in l.subs)
          Padding(
            padding: const EdgeInsets.only(left: 34, top: 1),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(t, style: TextStyle(color: p.muted, fontSize: 12))),
              if (v != null) Text(euro(v), style: TextStyle(fontFamily: fontMono, color: p.muted, fontSize: 12)),
            ]),
          ),
      ]),
    );
  }
}

String _plain(num v) {
  final d = v.toDouble();
  return d == d.truncateToDouble() ? '${d.toInt()}' : '${round2(d)}';
}

// ---------------------------------------------------------------------------------------------
// Grafico: risparmio sull'IRPEF, divisione delle spese dell'anno, dalla spesa al risparmio per rigo

/// Colori per le fette (categorici, ordine fisso), chiaro e scuro.
const _lightSlices = [
  Color(0xFF257DE0),
  Color(0xFFF47230),
  Color(0xFF00B894),
  Color(0xFFF2A600),
  Color(0xFFEE7FAC),
  Color(0xFF008A17)
];
const _darkSlices = [
  Color(0xFF338CED),
  Color(0xFFE76624),
  Color(0xFF00A888),
  Color(0xFFD28E05),
  Color(0xFFE24D8B),
  Color(0xFF0AAC23)
];

class TaxChart extends StatelessWidget {
  final CalcRun run;
  const TaxChart({super.key, required this.run});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final n = run.s;
    final all = n.rows.where((r) => r.spesa > 0).toList();
    final past = all.where((r) => r.label != null).toList();
    final rows = all.where((r) => r.label == null).toList();
    final pastB = past.fold<double>(0, (s, r) => s + (r.beneficio ?? 0));
    final out = <Widget>[
      Text('Spese e tasse a colpo d’occhio',
          style: TextStyle(fontFamily: fontHead, fontSize: 19, fontWeight: FontWeight.w600, color: p.ink)),
      const SizedBox(height: 8),
    ];
    if (run.has && (n.nettaSenza ?? 0) > 0) {
      final tot = n.nettaSenza!;
      final sav = (n.totale ?? 0).clamp(0, tot).toDouble();
      final rest = math.max(0, tot - sav).toDouble();
      out.addAll([
        Text('Le spese ti fanno risparmiare', style: TextStyle(color: p.ink)),
        Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 10, children: [
          Text('${euro(sav)} €',
              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w600, color: p.primary, fontFamily: fontHead)),
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Text('cioè il ${(100 * sav / tot).round()}% dell’IRPEF che pagheresti senza',
                style: TextStyle(color: p.muted, fontSize: 13)),
          ),
        ]),
        const SizedBox(height: 8),
        Tooltip(
          message: 'Risparmio ${euro(sav)} €, IRPEF che resta ${euro(rest)} €',
          child: SizedBox(
            height: 20,
            child: Row(children: [
              if (sav > 0)
                Expanded(
                    flex: math.max(1, (1000 * sav / tot).round()),
                    child:
                        Container(decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(4)))),
              if (sav > 0 && rest > 0) const SizedBox(width: 2),
              if (rest > 0)
                Expanded(
                    flex: math.max(1, (1000 * rest / tot).round()),
                    child: Container(
                        decoration: BoxDecoration(
                            color: Color.lerp(p.surface, p.muted, 0.38), borderRadius: BorderRadius.circular(4)))),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 14, runSpacing: 4, children: [
          _key(p.primary, 'Risparmio ${euro(sav)}'),
          _key(Color.lerp(p.surface, p.muted, 0.38)!, 'IRPEF che resta ${euro(rest)}'),
          Text('su ${euro(tot)} senza spese', style: TextStyle(color: p.muted, fontSize: 12.5)),
        ]),
        if (pastB > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
                'Nel risparmio ci sono anche ${euro(pastB)} € di rate di spese degli anni passati '
                '(${past.map((r) => r.label).join(', ')}): quei soldi li hai già spesi, quindi non sono nei grafici qui sotto.',
                style: TextStyle(color: p.muted, fontSize: 12.5)),
          ),
        Divider(color: p.line, height: 26),
      ]);
    }
    if (rows.isEmpty) {
      out.add(Text('Quest’anno non ci sono spese nuove: solo rate di anni passati.',
          style: TextStyle(color: p.muted, fontSize: 13)));
    } else {
      final srt = [...rows]..sort((a, b) => b.spesa.compareTo(a.spesa));
      final top = srt.take(srt.length > 6 ? 5 : 6).toList();
      final others = srt.skip(top.length).toList();
      final pal = dark ? _darkSlices : _lightSlices;
      final slices = <({String nm, String full, double v, double? b, Color c})>[
        for (var j = 0; j < top.length; j++)
          (nm: shortCatName(top[j].cat), full: _full(top[j].cat), v: top[j].spesa, b: top[j].beneficio, c: pal[j]),
        if (others.isNotEmpty)
          (
            nm: 'Altro',
            full: '${others.length} righi',
            v: others.fold<double>(0, (s, r) => s + r.spesa),
            b: others.fold<double>(0, (s, r) => s + (r.beneficio ?? 0)),
            c: Color.lerp(p.surface, p.muted, 0.45)!
          ),
      ];
      final tsp = slices.fold<double>(0, (s, x) => s + x.v);
      out.addAll([
        Text('Come sono divise le spese di quest’anno', style: TextStyle(fontWeight: FontWeight.w600, color: p.ink)),
        const SizedBox(height: 8),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 18, runSpacing: 10, children: [
          SizedBox(
            width: 150,
            height: 150,
            child: Stack(alignment: Alignment.center, children: [
              CustomPaint(size: const Size(150, 150), painter: _Donut([for (final s in slices) (s.v, s.c)], p.surface)),
              Column(mainAxisSize: MainAxisSize.min, children: [
                Text('spese', style: TextStyle(color: p.muted, fontSize: 11)),
                Text(euro(tsp), style: TextStyle(fontFamily: fontMono, fontWeight: FontWeight.w600, fontSize: 14)),
              ]),
            ]),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final s in slices)
                Tooltip(
                  message: 'Spesa ${euro(s.v)} € · risparmio ${s.b == null ? '–' : '${euro(s.b!)} €'}',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(color: s.c, borderRadius: BorderRadius.circular(3))),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(text: s.nm, style: const TextStyle(fontWeight: FontWeight.w600)),
                            TextSpan(text: ' ${s.full}'),
                          ]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      Text('${(100 * s.v / tsp).round()}%', style: TextStyle(fontFamily: fontMono, fontSize: 13)),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
        Divider(color: p.line, height: 26),
      ]);
      final max = rows.fold<double>(0, (m, r) => math.max(m, r.spesa));
      final sp = rows.fold<double>(0, (s, r) => s + r.spesa);
      final bn = rows.fold<double>(0, (s, r) => s + (r.beneficio ?? 0));
      out.addAll([
        Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
          Text('Dalla spesa al risparmio, per rigo', style: TextStyle(fontWeight: FontWeight.w600, color: p.ink)),
          if (bn > 0)
            Text('ogni 100 € spesi ne tornano ${euro(100 * bn / sp)}',
                style: TextStyle(color: p.muted, fontSize: 12.5)),
        ]),
        const SizedBox(height: 6),
        Wrap(spacing: 14, children: [
          _key(Color.lerp(p.surface, p.primary, 0.2)!, 'Spesa'),
          _key(Color.lerp(p.surface, p.primary, 0.42)!, 'Considerata'),
          _key(p.primary, 'Risparmio'),
        ]),
        const SizedBox(height: 6),
        for (final r in rows)
          Tooltip(
            message: '${shortCatName(r.cat)} · ${_full(r.cat)}\nSpesa ${euro(r.spesa)} · considerata ${euro(r.base)}\n'
                'Risparmio ${r.beneficio == null ? 'da calcolare col reddito' : euro(r.beneficio!)}',
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: shortCatName(r.cat), style: const TextStyle(fontWeight: FontWeight.w600)),
                        TextSpan(text: ' ${_full(r.cat)}'),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  Text(r.beneficio == null ? '–' : '${euro(r.beneficio!)} €',
                      style: TextStyle(fontFamily: fontMono, fontSize: 13)),
                  Text(' su ${euro(r.spesa)}', style: TextStyle(fontFamily: fontMono, fontSize: 12, color: p.muted)),
                ]),
                const SizedBox(height: 3),
                _bar(p, r.spesa / max, r.spesa == 0 ? 0 : r.base / r.spesa,
                    r.spesa == 0 ? 0 : (r.beneficio ?? 0) / r.spesa),
              ]),
            ),
          ),
      ]);
    }
    return CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: out));
  }

  static String _full(String cat) => (CAT_META[cat]?.label ?? '').replaceFirst(RegExp(r'^.*?\s-\s'), '');

  Widget _key(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(t, style: const TextStyle(fontSize: 12.5)),
      ]);

  Widget _bar(Palette p, double w, double base, double ben) => LayoutBuilder(builder: (context, box) {
        final full = box.maxWidth * w.clamp(0, 1);
        Widget seg(double f, Color c) => Container(
              width: math.max(f > 0 ? 3 : 0, full * f.clamp(0, 1)),
              height: 12,
              decoration: BoxDecoration(
                color: c,
                borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                boxShadow: [BoxShadow(color: p.surface, offset: const Offset(2, 0))],
              ),
            );
        return SizedBox(
          height: 12,
          child: Stack(children: [
            seg(1, Color.lerp(p.surface, p.primary, 0.2)!),
            seg(base, Color.lerp(p.surface, p.primary, 0.42)!),
            seg(ben, p.primary),
          ]),
        );
      });
}

class _Donut extends CustomPainter {
  final List<(double, Color)> parts;
  final Color gap;
  _Donut(this.parts, this.gap);

  @override
  void paint(Canvas canvas, Size size) {
    final total = parts.fold<double>(0, (s, x) => s + x.$1);
    if (total <= 0) return;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: size.width / 2 - 14);
    var start = -math.pi / 2;
    for (final (v, c) in parts) {
      final sweep = 2 * math.pi * v / total;
      final gapA = parts.length > 1 ? math.min(0.03, sweep / 2) : 0.0;
      canvas.drawArc(
          rect,
          start,
          math.max(0.001, sweep - gapA),
          false,
          Paint()
            ..color = c
            ..style = PaintingStyle.stroke
            ..strokeWidth = 24);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_Donut old) => true;
}

// usato dalla scheda Persone per la riga di spiegazione dei figli
String figlioSpiegazione(Person e, int year) {
  final b = personBirth(e.cf, e.birth, year);
  final t = figlioMonths(b, year, e.dis);
  if (t == null) return '';
  final age = b == null ? null : year - b.y;
  return (t > 0
          ? 'Detrazione per $t mesi nel $year (dal compimento dei 21 anni${e.dis ? '' : ' al mese prima dei 30'}).'
          : 'Nel $year non spetta la detrazione per figli (età $age): sotto i 21 anni vale l’assegno unico.') +
      (age != null && age < 24
          ? ' Limite di reddito del figlio per essere a carico: 4.000 euro.'
          : ' Limite di reddito del figlio per essere a carico: 2.840,51 euro.');
}
