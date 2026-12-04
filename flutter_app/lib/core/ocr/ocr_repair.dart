// Correzioni mirate al testo letto dall'OCR, prima del riconoscimento dei campi.
// Toccano solo errori tipici del modello sugli scontrini (lettere al posto delle cifre negli importi,
// spazi persi, virgola dei decimali persa) e sono state misurate con tool/ocr_bench.dart:
// sul testo corretto non cambiano il risultato (vedi test/ocr_repair_test.dart).

final _letterDigitGlue = RegExp(r'([A-Za-zÀ-ù]{3,})(?=\d)');
final _keywords = RegExp(
  r'(totale|complessivo|importo|pagato|pagati|pagamento|interessi|versamenti|contanti|imponibile|elettronico|corrisposto)',
  caseSensitive: false,
);
final _amountKw = RegExp(
  r'total|importo|pagat|pagament|dovuto|contant|euro|\beur\b|imponibil|versament|netto',
  caseSensitive: false,
);

String _fixDigitsLook(String l) {
  var s = l;
  // o/O/D/e al posto dello zero nei decimali: "18,4o" "35o,00" "4.45o,o0"
  for (var k = 0; k < 2; k++) {
    s = s.replaceAllMapped(
      RegExp(r'(\d[.,]\d?)[oOeD](?![A-Za-z])'),
      (m) => '${m[1]}0',
    );
    s = s.replaceAllMapped(
      RegExp(r'(\d[.,])[oOD](?=\d|\b)'),
      (m) => '${m[1]}0',
    );
    s = s.replaceAllMapped(RegExp(r'(?<=\d)[oO](?=\d*[.,]\d)'), (_) => '0');
  }
  // S, l, I in mezzo alle cifre
  s = s.replaceAllMapped(RegExp(r'(?<=\d)S(?=\d)'), (_) => '5');
  s = s.replaceAllMapped(RegExp(r'(?<=\d)[lI](?=\d)'), (_) => '1');
  // migliaia e decimali entrambi col punto: "4.880.00" → "4.880,00"
  s = s.replaceAllMapped(
    RegExp(r'(?<![\d.,])(\d{1,3}(?:\.\d{3})+)\.(\d{2})(?!\d)'),
    (m) => '${m[1]},${m[2]}',
  );
  return s;
}

String _splitGlued(String l) {
  // "Totaledocumento" → "Totale documento", "TOTALECOMPLESSIVO" → "TOTALE COMPLESSIVO"
  var s = l.replaceAllMapped(_keywords, (m) {
    final st = m.start, en = m.end;
    // "SUBTOTALE" resta unito: per il riconoscimento è un subtotale, non il totale
    final sub = st >= 3 && l.substring(st - 3, st).toLowerCase() == 'sub';
    final before = st > 0 && !sub && RegExp(r'[A-Za-zÀ-ù]').hasMatch(l[st - 1]) ? ' ' : '';
    final after = en < l.length && RegExp(r'[A-Za-zÀ-ù]').hasMatch(l[en]) ? ' ' : '';
    return '$before${m[0]}$after';
  });
  // parola attaccata al numero: "COMPLESSIVO18,40" → "COMPLESSIVO 18,40" (codici fiscali e P.IVA restano leggibili:
  // il riconoscimento li cerca togliendo gli spazi)
  s = s.replaceAllMapped(_letterDigitGlue, (m) => '${m[1]} ');
  return s;
}

String _restoreComma(String l) {
  // riga di totale che finisce con un intero di almeno 4 cifre senza virgola: "TOTALE 45000" → "TOTALE 450,00".
  // Con 3 cifre ("300") è ambiguo (3,00? 30,00 con uno zero perso?) e si lascia com'è.
  if (!_amountKw.hasMatch(l)) return l;
  if (RegExp(r'\d[.,]\d{2}(?!\d)').hasMatch(l)) return l;
  return l.replaceFirstMapped(
    RegExp(r'(?<![\d.,/:\-])(\d{2,4})(\d{2})\s*$'),
    (m) => '${m[1]},${m[2]}',
  );
}

/// Corregge il testo riga per riga.
String repairOcrText(String text) => text.split('\n').map((l) {
      var s = _splitGlued(l);
      s = _fixDigitsLook(s);
      s = _restoreComma(s);
      return s.replaceAll(RegExp(r' {2,}'), '  ').trimRight();
    }).join('\n');
