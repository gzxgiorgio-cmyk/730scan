import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/data/learn.dart';
import 'package:scan730/data/models.dart';

Expense doc(String id, {String cat = 'E1', String summary = 'Prestazione', String cf = '', int day = 1}) => Expense(
      id: id,
      createdAt: DateTime(2026, 3, day),
      date: '2026-03-0$day',
      fiscalYear: 2026,
      type: 'fattura',
      category: cat,
      amount: 100,
      supplier: 'Studio Medico Esempio',
      supplierVat: '12345678903',
      summary: summary,
      cf: cf,
    );

void main() {
  test('la correzione fatta per un fornitore torna la volta dopo, se la lettura ripete lo stesso errore', () {
    final first = doc('a', summary: 'Pagina 1 di 2');
    applyLearning(first, const []);
    expect(first.proposed['summary'], 'Pagina 1 di 2');
    first.summary = 'Visita specialistica'; // corretta dall'utente
    final next = doc('b', summary: 'Pagina 1 di 2', day: 5);
    expect(applyLearning(next, [first]), ['summary']);
    expect(next.summary, 'Visita specialistica');
    expect(next.proposed['summary'], 'Pagina 1 di 2');
  });

  test('se la lettura trova una descrizione diversa, la memoria non la tocca', () {
    final first = doc('a', summary: 'Pagina 1 di 2');
    applyLearning(first, const []);
    first.summary = 'Visita specialistica';
    final next = doc('b', summary: 'Ecografia addome', day: 5);
    expect(applyLearning(next, [first]), isEmpty);
    expect(next.summary, 'Ecografia addome');
  });

  test('rigo non trovato: si usa quello dell\'ultimo documento dello stesso fornitore', () {
    final old = doc('a', cat: 'E1');
    final next = doc('b', cat: 'ND', day: 5);
    expect(applyLearning(next, [old]), ['category']);
    expect(next.category, 'E1');
  });

  test('statistiche: campi giusti e memoria confermata', () {
    final a = doc('a', summary: 'Pagina 1 di 2');
    applyLearning(a, const []);
    a.summary = 'Visita';
    final b = doc('b', summary: 'Pagina 1 di 2', day: 5);
    applyLearning(b, [a]);
    final st = readStats([a, b]);
    expect(st.docs, 2);
    expect(st.fields['summary'], (1, 2));
    expect(st.fields['amount'], (2, 2));
    expect(st.perfect, 1);
    expect((st.learnedOk, st.learnedTot), (1, 1));
  });

  test('proposta e memoria passano dal JSON', () {
    final a = doc('a');
    applyLearning(a, const []);
    a.learned = {'category': 'E1'};
    final back = Expense.fromJson(a.toJson());
    expect(back.proposed, a.proposed);
    expect(back.learned, {'category': 'E1'});
  });
}
