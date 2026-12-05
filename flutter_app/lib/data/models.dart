import '../core/parse/rules.g.dart';

/// Tipi di documento, come nella web app.
const docTypes = <String, String>{
  'scontrino': 'Scontrino / Ricevuta',
  'fattura': 'Fattura',
  'parcella': 'Parcella',
  'bolletta': 'Bolletta',
  'assicurazione': 'Assicurazione',
  'mutuo': 'Mutuo',
  'farmacia': 'Farmacia',
  'altro': 'Altro',
};

String regimeOf(String cat) => (CAT_META[cat] ?? CAT_META['ND']!).regime;

/// Ruoli in famiglia, come nella web app (servono al calcolo del 730).
const relLabels = <String, String>{
  '': 'Non indicato',
  'dich': 'Dichiarante',
  'con': 'Coniuge',
  'fig': 'Figlio',
  'alt': 'Altro familiare a carico',
  'nc': 'Non a carico',
};

class Person {
  final String name;
  final String cf;
  final String rel;

  /// Data di nascita (aaaa-mm-gg) se diversa da quella ricavata dal codice fiscale.
  final String birth;

  /// Disabilità accertata (art. 3 L. 104/92): conta per figli, coniuge e ascendenti a carico.
  final bool dis;

  /// Figli: 100 (a carico del dichiarante) o 50 (detrazione condivisa con l'altro genitore).
  final int quota;
  const Person(this.name, this.cf, {this.rel = '', this.birth = '', this.dis = false, this.quota = 100});

  /// Nome da mostrare: il nome se c'è, altrimenti le prime lettere del codice fiscale.
  String get label => name.isNotEmpty ? name : (cf.length >= 6 ? '${cf.substring(0, 6)}…' : cf);

  Person copyWith({String? name, String? rel, String? birth, bool? dis, int? quota}) => Person(name ?? this.name, cf,
      rel: rel ?? this.rel, birth: birth ?? this.birth, dis: dis ?? this.dis, quota: quota ?? this.quota);

  Map<String, Object?> toJson() => {
        'name': name,
        'cf': cf,
        if (rel.isNotEmpty) 'rel': rel,
        if (birth.isNotEmpty) 'birth': birth,
        if (dis) 'dis': true,
        if (quota == 50) 'quota': 50,
      };
  factory Person.fromJson(Map<String, Object?> j) => Person(j['name'] as String? ?? '', j['cf'] as String? ?? '',
      rel: j['rel'] as String? ?? '',
      birth: j['birth'] is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(j['birth'] as String)
          ? j['birth'] as String
          : '',
      dis: j['dis'] == true,
      quota: j['quota'] == 50 || j['quota'] == '50' ? 50 : 100);
}

/// Una spesa salvata nell'archivio.
class Expense {
  String id;
  DateTime createdAt;
  String date; // aaaa-mm-gg
  int fiscalYear;
  String type;
  String category;
  double amount; // totale del documento
  double? deductible; // importo detraibile/deducibile (se vuoto: il totale)
  double? nonDeductible;
  double refund; // rimborso da mutua o fondo sanitario
  bool refundAll;
  String cf;
  String supplier;
  String supplierVat;
  String summary;
  String note;
  String rawText;
  String? imageFile;
  String? posText;
  double? posAmount;

  Expense({
    required this.id,
    required this.createdAt,
    required this.date,
    required this.fiscalYear,
    this.type = 'scontrino',
    this.category = 'ND',
    this.amount = 0,
    this.deductible,
    this.nonDeductible,
    this.refund = 0,
    this.refundAll = false,
    this.cf = '',
    this.supplier = '',
    this.supplierVat = '',
    this.summary = '',
    this.note = '',
    this.rawText = '',
    this.imageFile,
    this.posText,
    this.posAmount,
  });

  /// Importo ammesso alla detrazione/deduzione, prima dei rimborsi.
  double get admitted => deductible ?? amount;

  /// Quota rimborsata da mutua o fondo (tutto l'ammesso se "rimborsato per intero").
  double get refunded => refundAll ? admitted : refund.clamp(0, admitted).toDouble();

  /// Quanto entra davvero nei totali del 730: ammesso meno la quota rimborsata.
  double get net => (admitted - refunded).clamp(0, double.infinity).toDouble();

  /// Parte del totale che non è detraibile né deducibile.
  double get notAdmitted => (amount - admitted).clamp(0, double.infinity).toDouble();

  Map<String, Object?> toJson() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'date': date,
        'fiscalYear': fiscalYear,
        'type': type,
        'category': category,
        'amount': amount,
        'deductible': deductible,
        'nonDeductible': nonDeductible,
        'refund': refund,
        'refundAll': refundAll,
        'cf': cf,
        'supplier': supplier,
        'supplierVat': supplierVat,
        'summary': summary,
        'note': note,
        'rawText': rawText,
        'imageFile': imageFile,
        'posText': posText,
        'posAmount': posAmount,
      };

  factory Expense.fromJson(Map<String, Object?> j) {
    double? d(Object? v) => v == null ? null : (v as num).toDouble();
    return Expense(
      id: j['id'] as String,
      createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
      date: j['date'] as String? ?? '',
      fiscalYear: (j['fiscalYear'] as num?)?.toInt() ?? DateTime.now().year,
      type: j['type'] as String? ?? 'scontrino',
      category: j['category'] as String? ?? 'ND',
      amount: d(j['amount']) ?? 0,
      deductible: d(j['deductible']),
      nonDeductible: d(j['nonDeductible']),
      refund: d(j['refund']) ?? 0,
      refundAll: j['refundAll'] as bool? ?? false,
      cf: j['cf'] as String? ?? '',
      supplier: j['supplier'] as String? ?? '',
      supplierVat: j['supplierVat'] as String? ?? '',
      summary: j['summary'] as String? ?? '',
      note: j['note'] as String? ?? '',
      rawText: j['rawText'] as String? ?? '',
      imageFile: j['imageFile'] as String?,
      posText: j['posText'] as String?,
      posAmount: d(j['posAmount']),
    );
  }
}
