// Riconoscimento completo della versione Flutter: parseDocument() della web app più le correzioni di refine.dart.

import 'receipt_parser.dart';
import 'refine.dart';

class Analysis {
  final ParsedDocument parsed;
  final String supplier;
  final double? amount;
  final double? deductible;
  final String note;

  /// Testo dello scontrino POS usato (allegato a parte o trovato di traverso nella foto), già corretto.
  final String? posText;
  const Analysis(this.parsed, this.supplier, this.amount, this.deductible, this.note, this.posText);
}

String _it(double v) => v.toStringAsFixed(2).replaceFirst('.', ',');

/// [text]: testo della foto. [posText]: testo di uno scontrino POS (foto a parte o letto di traverso).
Analysis analyze(String text, {List<String> known = const [], int? year, String? forcedType, String? posText}) {
  String? pos = posText;
  final p0 = pos == null ? null : parsePos(pos);
  if (pos != null && p0 == null) pos = null; // non è uno scontrino del POS
  if (pos != null && p0 != null) {
    // importo del POS letto male (8 al posto di 0…): si confronta con gli importi del documento
    final base = parseDocument(text, known: known, year: year, forcedType: forcedType);
    final share = patientShare(base.lines, base.amount);
    final fixed = fixPosAmount(p0.amount, [
      ...base.alts.map((a) => a.amount),
      if (share != null) share,
    ]);
    if (fixed != p0.amount) {
      final a = p0.amount.toStringAsFixed(2);
      pos = pos.replaceAll(a.replaceFirst('.', ','), _it(fixed)).replaceAll(a, _it(fixed));
    }
  }
  final p = parseDocument(text, known: known, year: year, forcedType: forcedType, posText: pos);
  final supplier = refineSupplier(text.split('\n'), p.supplier);
  var ded = p.deductible;
  var note = p.dedNote;
  final share = patientShare(p.lines, p.amount);
  if (share != null && p.pos == null && (ded == null || (p.amount != null && (ded - p.amount!).abs() < 0.005))) {
    ded = share;
    note = 'Quota a carico del paziente: ${_it(share)} EUR. Il resto l’ha pagato l’assicurazione o l’ente '
        'e non è detraibile.';
  } else if (p.pos != null && pos != posText) {
    note = '$note (importo dello scontrino POS confrontato con quelli del documento)'.trim();
  }
  if (p.pos != null && posText != null && note.isNotEmpty && !note.contains('POS')) {
    note = 'Scontrino POS trovato nella foto. $note';
  }
  return Analysis(p, supplier, p.amount, ded, note, p.pos == null ? null : pos);
}
