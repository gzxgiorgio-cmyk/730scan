// Misura della lettura e memoria dei fornitori.
//
// Quando un documento viene letto si salva la proposta della lettura ([Expense.proposed]): confrontandola con
// quello che l'utente salva si sa quanto la lettura ci azzecca, campo per campo, e quali correzioni fa l'utente.
// Le correzioni fatte per un fornitore (stessa partita IVA o stesso nome) vengono riproposte la volta dopo,
// quando la lettura ripete lo stesso errore. Tutto resta sul dispositivo. Stessa logica della web app.
import '../core/parse/receipt_parser.dart' show cfValid;
import 'models.dart';

/// Campi proposti dalla lettura e confrontati con quelli salvati.
const readFields = ['date', 'amount', 'cf', 'supplier', 'supplierVat', 'category', 'type', 'summary', 'pay'];

const readFieldLabels = {
  'date': 'Data',
  'amount': 'Totale',
  'cf': 'Persona (codice fiscale)',
  'supplier': 'Fornitore',
  'supplierVat': 'Partita IVA',
  'category': 'Rigo del 730',
  'type': 'Tipo di documento',
  'summary': 'Descrizione',
  'pay': 'Pagato con',
};

/// Campi che la memoria dei fornitori può riproporre.
const learnFields = ['category', 'type', 'summary', 'cf', 'pay', 'supplier'];

String fieldOf(Expense e, String f) => switch (f) {
      'date' => e.date,
      'amount' => e.amount.toStringAsFixed(2),
      'cf' => e.cf,
      'supplier' => e.supplier,
      'supplierVat' => e.supplierVat,
      'category' => e.category,
      'type' => e.type,
      'summary' => e.summary,
      'pay' => e.pay,
      _ => '',
    };

void _setField(Expense e, String f, String v) {
  switch (f) {
    case 'cf':
      e.cf = v;
    case 'supplier':
      e.supplier = v;
    case 'category':
      e.category = v;
    case 'type':
      e.type = v;
    case 'summary':
      e.summary = v;
    case 'pay':
      e.pay = payValue(v);
  }
}

/// Confronto tollerante: maiuscole, spazi e punteggiatura non contano.
String normField(String v) => v.toLowerCase().replaceAll(RegExp(r'[^a-z0-9àèéìòù]+'), ' ').trim();

bool sameField(String a, String b) => normField(a) == normField(b);

Map<String, String> snapshotOf(Expense e) => {for (final f in readFields) f: fieldOf(e, f)};

String _supplierKey(Expense e) {
  final vat = e.supplierVat.replaceAll(RegExp(r'\D'), '');
  if (vat.length == 11) return 'iva:$vat';
  final n = normField(e.supplier);
  return n.length >= 4 ? 'nome:$n' : '';
}

/// Documenti salvati dello stesso fornitore, dal più recente.
List<Expense> sameSupplier(Expense draft, Iterable<Expense> saved) {
  final k = _supplierKey(draft);
  if (k.isEmpty) return const [];
  return [
    for (final e in saved)
      if (e.id != draft.id && _supplierKey(e) == k) e
  ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
}

/// Fotografa la proposta della lettura e applica le correzioni già fatte per lo stesso fornitore.
/// Restituisce i campi cambiati (anche in [Expense.learned]).
List<String> applyLearning(Expense draft, Iterable<Expense> saved) {
  draft.proposed = snapshotOf(draft);
  draft.learned = {};
  final prior = sameSupplier(draft, saved);
  if (prior.isEmpty) return const [];
  for (final f in learnFields) {
    final now = fieldOf(draft, f);
    String? use;
    // 1) l'ultima correzione fatta su questo campo, se la lettura ha ripetuto lo stesso errore
    for (final p in prior) {
      final was = p.proposed[f];
      if (was == null || sameField(was, fieldOf(p, f))) continue;
      if (sameField(was, now)) use = fieldOf(p, f);
      break;
    }
    // 2) documenti senza storia delle correzioni: solo i casi in cui la lettura non ha trovato niente
    if (use == null && prior.length >= (f == 'category' ? 1 : 2)) {
      final last = fieldOf(prior.first, f);
      final allSame = prior.every((p) => fieldOf(p, f) == last);
      if (f == 'category' && now == 'ND' && last != 'ND' && last.isNotEmpty) use = last;
      if (f == 'cf' && now.isEmpty && last.isNotEmpty && allSame) use = last;
      if (f == 'pay' && now.isEmpty && last.isNotEmpty && allSame) use = last;
    }
    if (use != null && use != now && !(f == 'cf' && use.isNotEmpty && !cfValid(use))) {
      _setField(draft, f, use);
      draft.learned[f] = use;
    }
  }
  return draft.learned.keys.toList();
}

/// Quante volte la proposta era giusta, per campo, sui documenti letti.
class ReadStats {
  final int docs;
  final Map<String, (int ok, int tot)> fields;
  final int learnedOk, learnedTot;

  /// Documenti salvati senza nessuna correzione.
  final int perfect;
  const ReadStats(this.docs, this.fields, this.learnedOk, this.learnedTot, this.perfect);
}

ReadStats readStats(Iterable<Expense> xs) {
  var docs = 0, perfect = 0, lOk = 0, lTot = 0;
  final m = <String, (int, int)>{};
  for (final e in xs) {
    if (e.proposed.isEmpty) continue;
    docs++;
    var clean = true;
    for (final f in readFields) {
      final was = e.learned[f] ?? e.proposed[f];
      if (was == null) continue;
      if (f == 'pay' && !needsTraceable(e)) continue;
      final ok = sameField(was, fieldOf(e, f));
      if (!ok) clean = false;
      final (a, b) = m[f] ?? (0, 0);
      m[f] = (a + (ok ? 1 : 0), b + 1);
    }
    if (clean) perfect++;
    for (final en in e.learned.entries) {
      lTot++;
      if (sameField(en.value, fieldOf(e, en.key))) lOk++;
    }
  }
  return ReadStats(docs, m, lOk, lTot, perfect);
}
