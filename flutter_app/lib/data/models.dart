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
  'alt': 'Genitore o nonno a carico',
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

  /// Reddito complessivo per anno ('2026' → euro): oltre 2.840,51 (4.000 per i figli fino a 24 anni) non è a carico.
  final Map<String, double> inc;

  /// Genitori e nonni: a carico solo se convivono con il dichiarante.
  final bool conv;
  const Person(this.name, this.cf,
      {this.rel = '', this.birth = '', this.dis = false, this.quota = 100, this.inc = const {}, this.conv = true});

  double? incomeIn(int year) => inc['$year'];

  /// Nome da mostrare: il nome se c'è, altrimenti le prime lettere del codice fiscale.
  String get label => name.isNotEmpty ? name : (cf.length >= 6 ? '${cf.substring(0, 6)}…' : cf);

  Person copyWith(
          {String? name, String? rel, String? birth, bool? dis, int? quota, Map<String, double>? inc, bool? conv}) =>
      Person(name ?? this.name, cf,
          rel: rel ?? this.rel,
          birth: birth ?? this.birth,
          dis: dis ?? this.dis,
          quota: quota ?? this.quota,
          inc: inc ?? this.inc,
          conv: conv ?? this.conv);

  Map<String, Object?> toJson() => {
        'name': name,
        'cf': cf,
        if (rel.isNotEmpty) 'rel': rel,
        if (birth.isNotEmpty) 'birth': birth,
        if (dis) 'dis': true,
        if (quota == 50) 'quota': 50,
        if (inc.isNotEmpty) 'inc': inc,
        if (!conv) 'conv': false,
      };
  factory Person.fromJson(Map<String, Object?> j) => Person(j['name'] as String? ?? '', j['cf'] as String? ?? '',
      rel: j['rel'] as String? ?? '',
      birth: j['birth'] is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(j['birth'] as String)
          ? j['birth'] as String
          : '',
      dis: j['dis'] == true,
      quota: j['quota'] == 50 || j['quota'] == '50' ? 50 : 100,
      inc: incomesFromJson(j['inc']),
      conv: j['conv'] != false);

  /// Redditi per anno letti da un JSON (anni di 4 cifre, importi da 0 a 10 milioni).
  static Map<String, double> incomesFromJson(Object? v) {
    if (v is! Map) return const {};
    final out = <String, double>{};
    for (final e in v.entries) {
      final k = '${e.key}';
      final n = e.value is num ? (e.value as num).toDouble() : double.tryParse('${e.value}');
      if (RegExp(r'^\d{4}$').hasMatch(k) && n != null && n.isFinite && n >= 0 && n < 1e7) out[k] = n;
    }
    return out;
  }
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

  /// Come è stata pagata: '' non indicato, 'tracc' carta, bancomat o bonifico, 'cont' contanti.
  String pay;

  /// Proposta della lettura al momento della scansione (vuota per i documenti scritti a mano o vecchi).
  Map<String, String> proposed;

  /// Campi riproposti dalla memoria dei fornitori, con il valore proposto.
  Map<String, String> learned;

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
    this.pay = '',
    Map<String, String>? proposed,
    Map<String, String>? learned,
  })  : proposed = proposed ?? {},
        learned = learned ?? {};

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
        if (pay.isNotEmpty) 'pay': pay,
        if (proposed.isNotEmpty) 'proposed': proposed,
        if (learned.isNotEmpty) 'learned': learned,
      };

  /// Mappa di testi da JSON (proposta della lettura, memoria): solo chiavi note, testi corti.
  static Map<String, String> fieldsFromJson(Object? v) {
    if (v is! Map) return {};
    const keys = ['date', 'amount', 'cf', 'supplier', 'supplierVat', 'category', 'type', 'summary', 'pay'];
    return {
      for (final en in v.entries)
        if (keys.contains(en.key) && en.value is String)
          en.key as String:
              (en.value as String).length > 300 ? (en.value as String).substring(0, 300) : en.value as String
    };
  }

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
      pay: payValue(j['pay']),
      proposed: fieldsFromJson(j['proposed']),
      learned: fieldsFromJson(j['learned']),
    );
  }
}

/// Modi di pagamento, come nella web app.
const payLabels = {'': 'Non indicato', 'tracc': 'Carta, bancomat o bonifico', 'cont': 'Contanti'};

String payValue(Object? v) => v == 'tracc' || v == 'cont' ? v as String : '';

final _publicSsn = RegExp(
    r'\b(asl|asst|ats|ausl|ulss|asp|asur|azienda (ospedaliera|sanitaria|socio)|ospedal\w*|irccs|policlinico|sistema sanitario|servizio sanitario|ssn|ticket)\b',
    caseSensitive: false);

/// Vero se per questa spesa la detrazione richiede il pagamento tracciabile (legge 160/2019, commi 679-680):
/// tutte le detrazioni al 19% tranne farmaci, dispositivi medici e prestazioni di strutture pubbliche o accreditate.
bool needsTraceable(Expense e) => needsTraceableFor(e.category, e.type, '${e.supplier} ${e.summary}');

bool needsTraceableFor(String category, String type, String text) {
  if (regimeOf(category) != 'det') return false;
  if (const ['E41', 'E57'].contains(category)) return false; // bonus casa: bonifico parlante, regola a parte
  if (category == 'E1') {
    // farmaci e dispositivi medici (farmacie, parafarmacie, ottici, articoli sanitari) e strutture pubbliche
    if (type == 'farmacia') return false;
    if (_publicSsn.hasMatch(text) || _drugsDevices.hasMatch(text)) return false;
  }
  return true;
}

final _drugsDevices = RegExp(
    r'\b(farmaci\w*|parafarmac\w*|ottic[aoi]\w*|articoli sanitari|dispositiv\w* medic\w*|ortopedia)\b',
    caseSensitive: false);

/// Problemi da controllare su un documento, in breve (per l'elenco, il report e il PDF).
List<String> docIssues(Expense e) => [
      if (needsTraceable(e) && e.pay == 'cont') 'Pagata in contanti',
      if (needsTraceable(e) && e.pay.isEmpty) 'Pagamento da indicare',
      if (cfWarning(e.category, e.cf) != null) 'Senza codice fiscale',
    ];

/// Avviso sul pagamento, o null se non serve.
String? payWarning(String category, String type, String text, String pay) {
  if (!needsTraceableFor(category, type, text)) return null;
  if (pay == 'cont') {
    return 'Pagata in contanti: per questa spesa la detrazione spetta solo con carta, bancomat o bonifico. '
        'Fanno eccezione farmaci, dispositivi medici e strutture pubbliche o convenzionate.';
  }
  if (pay.isEmpty) return 'Per questa spesa la detrazione richiede il pagamento tracciabile: indica come hai pagato.';
  return null;
}

/// Avviso per gli scontrini senza codice fiscale: senza, farmaci e spese sanitarie non sono detraibili.
String? cfWarning(String category, String cf) => category == 'E1' && cf.isEmpty
    ? 'Senza codice fiscale sullo scontrino la spesa sanitaria non è detraibile: chiedi lo scontrino «parlante» '
        'o la fattura con il codice fiscale di chi ha pagato.'
    : null;

/// Modo di pagamento letto dal documento: carta o bonifico se ci sono lo scontrino POS o le parole tipiche,
/// contanti se è scritto. '' se non si capisce.
String guessPayment(String text, {bool pos = false}) {
  // «Pagamento contante 0,00» (anche letto «009») vuol dire che in contanti non si è pagato nulla
  final t = text.toLowerCase().replaceAll(RegExp(r'\b(contanti|contante)\s*0[.,]?0[09]\b'), ' ');
  if (RegExp(r'\b(contanti|contante|cash)\b').hasMatch(t) &&
      !RegExp(r'\b(bancomat|carta|pos|bonifico|visa|mastercard|maestro|pagobancomat|satispay)\b').hasMatch(t)) {
    return 'cont';
  }
  if (pos ||
      RegExp(r'\b(bancomat|pagobancomat|carta di credito|carta di debito|pagamento elettronico|pag\. elettronico|pos|bonifico|visa|mastercard|maestro|v pay|satispay|amex)\b')
          .hasMatch(t)) {
    return 'tracc';
  }
  return '';
}
