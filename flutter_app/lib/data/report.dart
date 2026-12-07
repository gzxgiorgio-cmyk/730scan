import '../core/parse/rules.g.dart';
import 'models.dart';

/// Somma e numero di documenti.
class Tally {
  double sum = 0;
  int count = 0;
  void add(double v) {
    sum += v;
    count++;
  }
}

/// Riepilogo di un anno (ed eventualmente di una persona), con gli stessi conti della web app:
/// importo ammesso meno rimborsi per i righi detraibili e deducibili.
class YearReport {
  final List<Expense> docs;
  final Map<String, Tally> det = {}; // rigo → netto
  final Map<String, Tally> ded = {};
  final Map<String, Map<String, Tally>> byPerson = {}; // cf → rigo → netto

  /// Righi detraibili e deducibili insieme (per la riga del totale).
  Map<String, Tally> get byCategory => {...det, ...ded};
  double detTotal = 0, dedTotal = 0, spent = 0, notAdmitted = 0, refunded = 0, toClassify = 0, refundedDet = 0;

  /// [cat]: solo un rigo; [total]: somma il totale speso invece dell'importo ammesso (netto dei rimborsi).
  YearReport(Iterable<Expense> all, {required int year, String? cf, String? cat, bool total = false})
      : docs = all
            .where((e) => e.fiscalYear == year && (cf == null || e.cf == cf) && (cat == null || e.category == cat))
            .toList() {
    double v(Expense e) => total ? e.amount : e.net;
    for (final e in docs) {
      spent += e.amount;
      notAdmitted += e.notAdmitted;
      refunded += e.refunded;
      final reg = regimeOf(e.category);
      if (reg == 'none') {
        toClassify += e.amount;
        continue;
      }
      final m = reg == 'det' ? det : ded;
      m.putIfAbsent(e.category, Tally.new).add(v(e));
      if (reg == 'det') {
        detTotal += v(e);
        refundedDet += e.refunded;
      } else {
        dedTotal += v(e);
      }
      byPerson.putIfAbsent(e.cf, () => {}).putIfAbsent(e.category, Tally.new).add(v(e));
    }
  }

  /// Righi nell'ordine del modello 730.
  static List<MapEntry<String, Tally>> ordered(Map<String, Tally> m) => [
        for (final k in CAT_META.keys)
          if (m.containsKey(k)) MapEntry(k, m[k]!)
      ];

  double personTotal(String cf) => (byPerson[cf] ?? {}).values.fold(0.0, (a, t) => a + t.sum);
}

/// "E8-29" → "E8 c.29", come nelle etichette della web app.
String shortCat(String c) => c
    .replaceFirstMapped(RegExp(r'^E8-(\d+)$'), (m) => 'E8 c.${m[1]}')
    .replaceFirstMapped(RegExp(r'^E26-(\d+)$'), (m) => 'E26 c.${m[1]}')
    .replaceFirst(RegExp(r'^E41$'), 'E41-E43');

/// Nome breve del rigo, senza codice: "Spese sanitarie".
String catName(String c) => (CAT_META[c]?.label ?? c).replaceFirst(RegExp(r'^.*? - '), '');
