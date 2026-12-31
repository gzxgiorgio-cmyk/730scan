// GENERATO da tool/gen_rules.js a partire dalla web app 730scan (index.html). Non modificare a mano.
// ignore_for_file: constant_identifier_names

final CF_RE = RegExp(r'''^[A-Z]{6}[0-9LMNPQRSTUV]{2}[A-Z][0-9LMNPQRSTUV]{2}[A-Z][0-9LMNPQRSTUV]{3}[A-Z]$''');
final DATE_RE = RegExp(r'''(?<!\d)(\d{1,2})\s*[\/\-.]\s*(\d{1,2})\s*[\/\-.]\s*(\d{4}|\d{2})(?!\d)''');
final DATE_TXT_RE = RegExp(
  r'''(?<!\d)(\d{1,2})\s*(?:°|º)?\s+(gennaio|febbraio|marzo|aprile|maggio|giugno|luglio|agosto|settembre|ottobre|novembre|dicembre|gen|feb|mar|apr|mag|giu|lug|ago|set|ott|nov|dic)\.?,?\s+(\d{4})(?!\d)''',
  caseSensitive: false,
);
final DATE_POS_STRONG = RegExp(
  r'''data\s*(di\s*|del\s*|dell.?\s*)?(emissione|documento|fattura|pagamento|versamento|valuta|operazione|quietanza|ricevuta|incasso|bonifico|addebito|contabil\w*|registrazione|ricezione)|emess[oa]\s*(il|in\s*data)|pagat[oa]\s*il|versat[oa]\s*il|rilasciat[oa]\s*il|in\s*data\s*odierna|luogo\s*e\s*data|data\s*e\s*luogo|attestazione\s*del''',
);
final DATE_NEG = RegExp(
  r'''sottoscri|stipul|decorrenz|\beffetto\b|scadenz|\bscad\b|nascit|\bnat[oa]\b|validit|rinnov|periodo|competenza|entro\s*il|prossim|termine|adesione|iscrizione|data\s*di\s*inizio|\binizio\b|\bdal\b|\bfino\s*al\b|data\s*contratto|contratto\s*(n|del)|polizza\s*(n|del)|\bdecorre\b|\bvalido\b|riferimento|anno\s*di''',
);
final AMT_RE = RegExp(r'''(?<![\d.,])(\d{1,3}(?:\.\d{3})+,\d{2}|\d+,\d{2}|\d+\.\d{2})(?!\d)''');
final AMT_EXCLUDE = RegExp(
  r'''capitale\s*soc|cap\.?\s*soc|\biban\b|\brea\b|reg\.?\s*imprese|\bpec\b|c\/c|conto\s*corrente''',
);
final BOLLO_CTX = RegExp(r'''bollo|superior|supera\b|limite|soglia|virtual|assolt|se\s*l.?importo''');
final INV_NEG = RegExp(
  r'''imponibil|\biva\b|imposta|cassa|prestazion|compens|onorari|ritenut|rivalsa|contributo|acconto|sconto|aliquota|bollo|esente|netto''',
);
final MED_WORDS = RegExp(
  r'''farmac|parafarmac|\baic\b|medicinal|ticket|sanitari|\bdott\.?(ssa)?\b|medico|medica|visita|specialist|ambulator|poliambulator|clinica|ospedal|degenza|ricover|interven|laborator|analisi|esame|radiograf|ecograf|risonanza|\btac\b|\bmoc\b|elettrocardio|fisioterap|riabilitaz|osteopat|psicolog|psicoter|odontoiatr|dentist|igiene\s*orale|ortodon|implant|oculist|ottic|occhial|\blenti\b|audiopro|apparecch.*acust|protesi|ortopedic|cardiolog|dermatolog|ginecolog|pediatr|oncolog|neurolog|ortoped|urolog|logoped|podolog|dietolog|nutrizionist|tampone|vaccin|siringh|cerott|termometro|misuratore|dispositivo\s*medico|marcatura\s*ce|tessera\s*sanitaria''',
);
final VET_STRONG = RegExp(
  r'''veterinar|med\.?\s*vet\b|\bdvm\b|clinica\s*vet|ambulatorio\s*vet|pet\s*(shop|clinic)|\bvet\b''',
);
final VET_SPECIES = RegExp(
  r'''\b(cane|cani|cagnolin\w*|gatto|gatti|gattin\w*|cucciol\w*|felin\w*|canin\w*|equin\w*|cavall\w*|coniglio|criceto|furetto|tartaruga|pappagall\w*)\b''',
);
final VET_TERMS = RegExp(
  r'''microchip|sterilizzaz|castrazion|antiparassitar|filaria|leishmani|profilassi|libretto\s*sanitario|anagrafe\s*(canina|felina)|tolettatur|toelettatur|detartrasi\s*(cane|gatto)|\bpet\b|razza\b|\bpaziente\s*:?\s*[a-z]+\s*\((cane|gatto)''',
);
final SUP_SKIP = RegExp(
  r'''^(fattura|scontrino|ricevuta|documento|doc\.?\s*commerciale|copia|cliente|spett|destinatario|data\b|n\.|numero|cod|codice|totale|importo|descrizione|prestazion|pagamento|arrivederci|grazie|tel|fax|www|http|e-?mail|pec|iban|via\b|viale|piazza|corso|c\.?f\b|p\.?\s*iva|partita)''',
  caseSensitive: false,
);
final SUP_HINT = RegExp(
  r'''\b(s\.?r\.?l|s\.?p\.?a|s\.?n\.?c|s\.?a\.?s|s\.?s\.?|soc\.?|societ|studio|dott|dr\.?|prof|farmacia|parafarmacia|ottica|clinica|centro|ambulatorio|poliambulatorio|laborator|ospedale|istituto|inail|assicurazion|scuola|universit|banca|comune|asl|ausl|ats|massagg\w*|fisioterap\w*|osteopat\w*|dentist\w*|odontoiatr\w*|psicolog\w*|veterinar\w*|infermier\w*|logoped\w*|podolog\w*|ostetric\w*|nutrizionist\w*|medico|chirurg\w*)\b''',
  caseSensitive: false,
);
final CUSTOMER_START = RegExp(
  r'''^(spett\.?le|spettabile|destinatario|cliente|intestat\w*|fatturato\s*a|sig\.?\b|signor\w*|paziente)\b''',
  caseSensitive: false,
);
final ADDR_LINE = RegExp(
  r'''^(via|viale|v\.le|piazza|p\.zza|corso|largo|loc\.|localit|strada|vicolo|tel|cell|fax|e-?mail|pec|www|c\.?\s*f\b|p\.?\s*iva|partita|iban|cod\.?\s*fisc)|\b\d{5}\b|@|www\.|\btel\b|\bcell\b''',
  caseSensitive: false,
);
final NAME_SHORT_OK = RegExp(
  r'''^(di|da|de|e|ed|del|dei|la|il|lo|le|al|&|dr|dt|st|sn|sa|ss|c|f|g|m|s|a|b|d)\.?$''',
  caseSensitive: false,
);
final SUM_KEY = RegExp(
  r'''prestazion|visita|controllo|seduta|sedute|terapia|trattamento|esame|analisi|ecograf|radiograf|risonanza|intervento|farmac|medicin|occhial|lenti|montatura|protesi|igiene|otturaz|devitaliz|premio|polizza|assicuraz|retta|iscrizione|quota|canone|contribut|inail|rata|interessi|abbonament|lavori|fornitura|consulenza|ticket|massagg|fisio|osteopat|riflessolog|linfodrenag|ciclo|podolog|logoped|psicolog|toelettat|vaccin|sterilizz|castraz|detartrasi|ablazione|chirurg|ortodon|impiant''',
  caseSensitive: false,
);
final SUM_NOISE = RegExp(
  r'''totale|\biva\b|imponibil|bollo|cassa|ritenuta|pagament|resto|contant|carta|\bpos\b|\bdata\b|\bn\.\s*\d|\bcod\b|\bcf\b|p\.?\s*iva|\bvia\b|\btel\b|iban|arrivederci|grazie|esente|importo|spett|cliente|netto|acconto|sconto|aliquota|scadenza|riepilogo|rivalsa|contributo\s*integr|\benpa\w*|\binps\b''',
  caseSensitive: false,
);
final SUM_START = RegExp(
  r'''^(descrizione|oggetto|causale|dettaglio|prestazion[ei]\s*(eseguit\w*|resa|sanitari\w*)?)\b\s*[:\-]?\s*''',
  caseSensitive: false,
);
final SUM_END = RegExp(
  r'''imponibil|totale|cassa|\biva\b|bollo|contributo|ritenut|riepilogo|rivalsa|scadenza|modalit|iban|pagament|enpa|inps''',
  caseSensitive: false,
);
final LBL_I = RegExp(r'''imponibil|compens|onorari|corrispettiv''');
final LBL_C = RegExp(
  r'''cassa|enpap\w*|enpam|enpav|enpapi|rivalsa|contributo\s*(integr\w*|cassa|previd\w*)|integrativ\w*|\bcpa\b|previdenz\w*''',
);
final POS_SIGNAL = RegExp(
  r'''\bpos\b|pagamento|carta|\bvisa\b|mastercard|maestro|bancomat|pagobancomat|contactless|\bstan\b|terminal|approvat|\bnexi\b|sumup|transazion|autorizzaz|\baid\b|\bmerchant\b|\bcircuito\b|\bcopia\s*cliente\b|\bapproved\b''',
  caseSensitive: false,
);

class KwRule {
  final RegExp re;
  final int score;
  final String why;
  const KwRule(this.re, this.score, this.why);
}

final AMT_RULES = <KwRule>[
  KwRule(RegExp(r'''detraib|deducib'''), -1500, "riga detraibile (esclusa dal totale)"),
  KwRule(RegExp(r'''\btot(?:ale|\.)?\s*(?:doc|fatt|parc|notul)'''), 1200, "totale documento"),
  KwRule(RegExp(r'''totale\s*(imponibil|iva|imposta|cassa|prestazion|compens|onorari)'''), -600, "totale parziale"),
  KwRule(RegExp(r'''totale\s*complessiv'''), 650, "totale complessivo"),
  KwRule(RegExp(r'''\btotale\b|\btot\b\.?|\bimporto\s*totale'''), 500, "totale"),
  KwRule(RegExp(r'''importo\s*(pagato|dovuto)|\bdovuto\b'''), 380, "importo dovuto/pagato"),
  KwRule(RegExp(r'''\bpagato\b|\bpagamento\b'''), 250, "pagamento"),
  KwRule(RegExp(r'''carta|bancomat|\bpos\b|elettronic|credito|debito'''), 150, "pagamento elettronico"),
  KwRule(RegExp(r'''\bimporto\b|\blordo\b'''), 200, "importo"),
  KwRule(RegExp(r'''sub\s*totale|subtot'''), -800, "subtotale"),
  KwRule(RegExp(r'''\biva\b|imponibil|imposta|aliquota'''), -650, "IVA/imponibile"),
  KwRule(RegExp(r'''\bsconto\b|\bsc\.'''), -700, "sconto"),
  KwRule(RegExp(r'''\bresto\b|\bcambio\b'''), -900, "resto"),
  KwRule(RegExp(r'''(?<!pagamento\s)(?<!pagamento\s\s)contant'''), -450, "contanti"),
  KwRule(RegExp(r'''acconto|anticipo|caparra'''), -600, "acconto"),
  KwRule(RegExp(r'''\bquant|\bpz\b|\bpezzi\b|\bn\.?\s*art'''), -500, "quantità"),
  KwRule(RegExp(r'''prezzo\s*unit|\bx\s*\d'''), -500, "prezzo unitario"),
  KwRule(RegExp(r'''\bkg\b|\bgr\b|\bml\b|\blitri\b'''), -400, "unità di misura"),
  KwRule(RegExp(r'''ticket|buono|coperto'''), -300, "ticket/buono"),
  KwRule(RegExp(r'''punti|fidelity|card\s*n'''), -600, "punti/fidelity"),
  KwRule(RegExp(r'''arrotond'''), -500, "arrotondamento"),
];

final INV_KEYS = <KwRule>[
  KwRule(RegExp(r'''\btot(?:ale|\.)?\s*(?:doc|fatt|parc|notul)'''), 1000, "totale documento"),
  KwRule(
    RegExp(r'''netto\s*(?:corrisposto|incassato|percepito|da\s*corrispondere|in\s*fattura)|totale\s*netto'''),
    950,
    "netto corrisposto (ultima riga)",
  ),
  KwRule(RegExp(r'''totale\s*complessiv|totale\s*generale|importo\s*totale|totale\s*eur'''), 900, "totale complessivo"),
  KwRule(RegExp(r'''da\s*pagare|importo\s*dovuto|totale\s*dovuto'''), 700, "totale da pagare"),
  KwRule(RegExp(r'''netto\s*a\s*pagare'''), 600, "netto a pagare"),
  KwRule(RegExp(r'''(?:^|[\s|:*])totale\b'''), 400, "totale"),
];

class CatRule {
  final String cat;
  final int score;
  final RegExp re;
  const CatRule(this.cat, this.score, this.re);
}

final CAT_RULES = <CatRule>[
  CatRule(
    "E27",
    10,
    RegExp(
      r'''fondo\s*pensione|previdenza\s*(complementare|integrativa)|\bpip\b|piano\s*individuale\s*pensionistic|\bpepp\b|\bcovip\b|forma\s*pensionistica|fondo\s*pensione\s*(aperto|negoziale)|posizione\s*individuale|\b(cometa|fonchim|fondoposte|previdenza\s*cooperativa|laborfonds|pegaso|priamo|fopen|fondapi|previambiente|alifond|solidariet\w*\s*veneto|perseo\s*sirio|eurofer|fondenel|fondo\s*fonte\b|arca\s*previdenza|byblos|espero|astri|fondosanita|fideuram\s*vita\s*pip|allianz\s*previdenza|unipol\s*previdenza)\b''',
    ),
  ),
  CatRule(
    "E27",
    4,
    RegExp(r'''contribut\w*\s*(a\s*carico\s*)?(dell.?\s*)?(aderente|lavoratore)|quota\s*tfr|\btfr\b|aderente\b'''),
  ),
  CatRule(
    "E28",
    6,
    RegExp(
      r'''prima\s*occupazione|primo\s*impiego|primo\s*lavoro|dopo\s*il\s*1\s*gennaio\s*2007|iscritt\w*\s*dopo\s*il\s*2007''',
    ),
  ),
  CatRule(
    "E30",
    6,
    RegExp(
      r'''familiar\w*\s*a\s*carico|a\s*favore\s*del\s*(figlio|coniuge|familiare)|per\s*conto\s*del\s*(figlio|familiare)''',
    ),
  ),
  CatRule(
    "E22",
    8,
    RegExp(
      r'''assegno\s*(periodico\s*)?(di\s*mantenimento\s*)?(al\s*)?coniuge|assegno\s*divorzile|alimenti\s*al\s*coniuge''',
    ),
  ),
  CatRule(
    "E24",
    7,
    RegExp(
      r'''istituzion\w*\s*religios|chiesa\s*cattolica|otto\s*per\s*mille|diocesi|parrocchia|comunit\w*\s*(ebraic|valdes|buddhist|islamic)''',
    ),
  ),
  CatRule(
    "E36",
    3,
    RegExp(
      r'''\bonlus\b|terzo\s*settore|organizzazion\w*\s*di\s*volontariato|associazion\w*\s*di\s*promozione\s*sociale|erogazion\w*\s*liberal\w*''',
    ),
  ),
  CatRule("E8-76", 4, RegExp(r'''organizzazion\w*\s*di\s*volontariato|\bodv\b|\bets\b''')),
  CatRule("E8-61", 5, RegExp(r'''\bonlus\b|terzo\s*settore|erogazion\w*\s*liberal\w*''')),
  CatRule(
    "E26-6",
    7,
    RegExp(r'''fondo\s*integrativo\s*(del\s*)?ssn|fondi\s*integrativi\s*del\s*servizio\s*sanitario'''),
  ),
  CatRule("E26-7", 7, RegExp(r'''\bong\b|organizzazion\w*\s*non\s*governativ''')),
  CatRule(
    "E8-17",
    8,
    RegExp(r'''intermediazione\s*immobiliare|agenzia\s*immobiliare|provvigione\s*(immobiliare|agenzia)'''),
  ),
  CatRule("E8-18", 8, RegExp(r'''student\w*\s*fuori\s*sede|locazione\s*(per\s*)?student''')),
  CatRule("E8-44", 8, RegExp(r'''\bdsa\b|disturbi\s*specifici\s*(dell.?\s*)?apprendimento''')),
  CatRule(
    "E8-31",
    6,
    RegExp(
      r'''erogazion\w*\s*liberal\w*.*(scuol|istitut)|contributo\s*volontario\s*scuol|ampliamento\s*(dell.?)?\s*offerta\s*formativa''',
    ),
  ),
  CatRule("E8-21", 6, RegExp(r'''societ\w*\s*sportiv\w*\s*dilettant|\basd\b|\bssd\b''')),
  CatRule(
    "E21",
    8,
    RegExp(
      r'''casalinghe|casalinga|infortuni\s*domestic|lavoro\s*domestic.*inail|inail.*domestic|assicurazione\s*(obbligatoria\s*)?(contro\s*gli\s*)?infortuni\s*(in\s*ambito\s*)?domestic''',
    ),
  ),
  CatRule("E21", 3, RegExp(r'''\binail\b''')),
  CatRule(
    "E21",
    3,
    RegExp(
      r'''contributi\s*(previdenzial|obbligator|inps)|gestione\s*separata|riscatto|contribut\w*\s*volontar|ricongiunzion''',
    ),
  ),
  CatRule(
    "E23",
    8,
    RegExp(
      r'''colf|badante|addett\w*\s*ai\s*servizi\s*domestic|lavorator\w*\s*domestic|collaborator\w*\s*familiar|baby[\s-]?sitter|contribut\w*.*domestic''',
    ),
  ),
  CatRule(
    "E26-13",
    7,
    RegExp(
      r'''fondo\s*sanitario|casse?\s*(di\s*)?assistenza|cassa\s*mutua|mutua\s*integrativ|\bfasi\b|\bfasdac\b|\bmetasalute\b|\bsanarcom\b''',
    ),
  ),
  CatRule(
    "E8-36",
    6,
    RegExp(
      r'''assicurazion\w*.*(vita|infortun|morte|invalidit)|polizza\s*(vita|infortun|morte)|premio.*(vita|infortun)''',
    ),
  ),
  CatRule("E8-36", 2, RegExp(r'''assicurazion|\bpolizza\b|\bpremio\b''')),
  CatRule(
    "ND",
    6,
    RegExp(
      r'''\brca\b|r\.?c\.?\s*auto|responsabilit\w*\s*civile|incendio|furto|assicurazione\s*(auto|casa|abitazione|moto)|kasko''',
    ),
  ),
  CatRule("E7", 7, RegExp(r'''\bmutuo\b|interessi\s*passivi|quota\s*interessi''')),
  CatRule(
    "E57",
    8,
    RegExp(
      r'''bonus\s*mobili|\bmobili\b|arredament|arredo|elettrodomestic|cucina\s*componibile|materass|divano|armadi''',
    ),
  ),
  CatRule(
    "E41",
    7,
    RegExp(r'''ristrutturaz|bonus\s*casa|ecobonus|sismabonus|manutenzione\s*straordinaria|recupero\s*edilizi'''),
  ),
  CatRule("E8-15", 7, RegExp(r'''assistenza\s*personale|non\s*autosufficien''')),
  CatRule(
    "E8-12",
    6,
    RegExp(
      r'''scuola|\bretta\b|iscrizione|\bmensa\b|istituto\s*(comprensivo|scolastic)|asilo(?!\s*nido)|doposcuola|gita\s*scolastic''',
    ),
  ),
  CatRule("E8-13", 8, RegExp(r'''universit|ateneo|politecnico|tasse\s*universitarie''')),
  CatRule("E8-14", 8, RegExp(r'''funebr|onoranze|cremazion|sepoltura|pompe\s*funebri''')),
  CatRule(
    "E8-16",
    6,
    RegExp(r'''palestra|piscina|scuola\s*(calcio|nuoto|danza)|societ\w*\s*sportiv|attivit\w*\s*sportiv'''),
  ),
  CatRule("E8-29", 6, RegExp(r'''animali|toelettatur|mangime''')),
  CatRule(
    "E8-29",
    5,
    RegExp(r'''clinica\s*(per\s*)?animali|ambulatorio\s*animali|animali\s*domestic|animali\s*da\s*compagnia'''),
  ),
  CatRule("E8-33", 8, RegExp(r'''asilo\s*nido|\bnido\b|micronido''')),
  CatRule(
    "E8-40",
    7,
    RegExp(
      r'''abbonament\w*.*(trasporto|treno|autobus|metro|bus|tpl)|trenitalia|\batm\b|\batac\b|\bgtt\b|trasporto\s*pubblico''',
    ),
  ),
  CatRule(
    "E1",
    7,
    RegExp(
      r'''operazione\s*esente.*art\.?\s*10.*n\.?\s*18|esente\s*iva\s*art\.?\s*10\s*n?\.?\s*18|art\.?\s*10.*n\.?\s*18''',
    ),
  ),
  CatRule(
    "E1",
    5,
    RegExp(
      r'''prestazion\w*\s*sanitari|spesa\s*sanitari|documento\s*commerciale.*(sanitari|farmac)|sistema\s*tessera\s*sanitaria''',
    ),
  ),
];

final TYPE_RULES = <String, List<RegExp>>{
  "farmacia": [
    RegExp(r'''farmaci'''),
    RegExp(r'''parafarmaci'''),
    RegExp(r'''\baic\b'''),
    RegExp(r'''\bricetta\b'''),
    RegExp(r'''medicinal'''),
    RegExp(r'''ticket\s*(ssn|sanitario)'''),
  ],
  "fattura": [
    RegExp(r'''\bfattura\b'''),
    RegExp(r'''\bfatt\.?\s*n'''),
    RegExp(r'''\bsdi\b'''),
    RegExp(r'''codice\s*destinatario'''),
    RegExp(r'''imposta\s*di\s*bollo|bollo\s*virtual'''),
    RegExp(r'''\btot(?:ale|\.)?\s*doc'''),
  ],
  "parcella": [
    RegExp(r'''\bparcella\b'''),
    RegExp(r'''cassa\s*(previdenz|nazional|forense)|contributo\s*(integrativ|cassa)|rivalsa|\bnotula\b'''),
    RegExp(r'''\bonorari'''),
    RegExp(r'''ritenuta'''),
    RegExp(r'''\bdott\.?(ssa)?\b'''),
    RegExp(r'''\bstudio\s*(medico|dentistico|associato)'''),
    RegExp(r'''prestazione\s*professionale'''),
  ],
  "bolletta": [
    RegExp(r'''\bbolletta\b'''),
    RegExp(r'''\bkwh\b'''),
    RegExp(r'''\bsmc\b'''),
    RegExp(r'''\bpod\b'''),
    RegExp(r'''\bpdr\b'''),
    RegExp(r'''utenza'''),
  ],
  "assicurazione": [
    RegExp(r'''\bpolizza\b'''),
    RegExp(r'''assicurazion'''),
    RegExp(r'''\bpremio\b'''),
    RegExp(r'''fondo\s*pensione|previdenza\s*complementare|\bcovip\b|\bpip\b|aderente'''),
  ],
  "mutuo": [RegExp(r'''\bmutuo\b'''), RegExp(r'''interessi\s*passivi''')],
};

const MESI = <String, int>{
  "gennaio": 1,
  "febbraio": 2,
  "marzo": 3,
  "aprile": 4,
  "maggio": 5,
  "giugno": 6,
  "luglio": 7,
  "agosto": 8,
  "settembre": 9,
  "ottobre": 10,
  "novembre": 11,
  "dicembre": 12,
  "gen": 1,
  "feb": 2,
  "mar": 3,
  "apr": 4,
  "mag": 5,
  "giu": 6,
  "lug": 7,
  "ago": 8,
  "set": 9,
  "ott": 10,
  "nov": 11,
  "dic": 12,
};

const CF_ODD = <int>[1, 0, 5, 7, 9, 13, 15, 17, 19, 21, 2, 4, 18, 20, 11, 3, 6, 8, 12, 14, 16, 10, 22, 25, 24, 23];

class CatMeta {
  final String label;
  final String regime;
  final String group;
  final String hint;
  const CatMeta(this.label, this.regime, this.group, this.hint);
}

/// Righi del quadro E, nello stesso ordine della web app.
const CAT_META = <String, CatMeta>{
  "E1": CatMeta(
    "E1 - Spese sanitarie",
    "det",
    "Detrazione 19% (Sezione I)",
    "Franchigia di 129,11 EUR. Pagamento tracciabile, tranne farmaci, dispositivi medici e prestazioni di strutture pubbliche o convenzionate.",
  ),
  "E7": CatMeta(
    "E7 - Interessi mutuo abitazione principale",
    "det",
    "Detrazione 19% (Sezione I)",
    "Il codice da indicare (7, 48 o 57) dipende dall'anno di stipula del mutuo.",
  ),
  "E8-12": CatMeta(
    "E8-E10 cod. 12 - Istruzione non universitaria",
    "det",
    "Detrazione 19% (Sezione I)",
    "Fino a 1.000 EUR annui per alunno (dal 2025). Un rigo per ogni alunno.",
  ),
  "E8-13": CatMeta("E8-E10 cod. 13 - Istruzione universitaria", "det", "Detrazione 19% (Sezione I)", ""),
  "E8-14": CatMeta("E8-E10 cod. 14 - Spese funebri", "det", "Detrazione 19% (Sezione I)", ""),
  "E8-15": CatMeta("E8-E10 cod. 15 - Assistenza personale", "det", "Detrazione 19% (Sezione I)", ""),
  "E8-16": CatMeta("E8-E10 cod. 16 - Attività sportive dei ragazzi", "det", "Detrazione 19% (Sezione I)", ""),
  "E8-17": CatMeta("E8-E10 cod. 17 - Intermediazione immobiliare", "det", "Detrazione 19% (Sezione I)", ""),
  "E8-18": CatMeta("E8-E10 cod. 18 - Canoni locazione studenti fuori sede", "det", "Detrazione 19% (Sezione I)", ""),
  "E8-21": CatMeta(
    "E8-E10 cod. 21 - Erogazioni a società sportive dilettantistiche",
    "det",
    "Detrazione 19% (Sezione I)",
    "",
  ),
  "E8-29": CatMeta("E8-E10 cod. 29 - Spese veterinarie", "det", "Detrazione 19% (Sezione I)", ""),
  "E8-31": CatMeta("E8-E10 cod. 31 - Erogazioni a istituti scolastici", "det", "Detrazione 19% (Sezione I)", ""),
  "E8-33": CatMeta("E8-E10 cod. 33 - Asili nido", "det", "Detrazione 19% (Sezione I)", ""),
  "E8-36": CatMeta(
    "E8-E10 cod. 36 - Premi assicurazione vita e infortuni (stipulati entro il 2024)",
    "det",
    "Detrazione 19% (Sezione I)",
    "Per polizze stipulate nel 2025 le istruzioni indicano codici diversi (51-54): verifica.",
  ),
  "E8-38": CatMeta(
    "E8-E10 cod. 38 - Premi assicurazioni persone con disabilità grave (entro 2024)",
    "det",
    "Detrazione 19% (Sezione I)",
    "",
  ),
  "E8-39": CatMeta(
    "E8-E10 cod. 39 - Premi assicurazioni non autosufficienza (entro 2024)",
    "det",
    "Detrazione 19% (Sezione I)",
    "",
  ),
  "E8-40": CatMeta("E8-E10 cod. 40 - Abbonamenti trasporto pubblico", "det", "Detrazione 19% (Sezione I)", ""),
  "E8-43": CatMeta(
    "E8-E10 cod. 43 - Premi assicurazioni eventi calamitosi (entro 2024)",
    "det",
    "Detrazione 19% (Sezione I)",
    "",
  ),
  "E8-44": CatMeta("E8-E10 cod. 44 - Spese per studenti con DSA", "det", "Detrazione 19% (Sezione I)", ""),
  "E8-45": CatMeta(
    "E8-E10 cod. 45 - Conservatori e istituzioni musicali (5-18 anni)",
    "det",
    "Detrazione 19% (Sezione I)",
    "Fino a 1.000 EUR per ragazzo, solo con reddito complessivo fino a 36.000 EUR.",
  ),
  "E8-51": CatMeta(
    "E8-E10 cod. 51 - Premi assicurazione vita e infortuni (stipulati nel 2025)",
    "det",
    "Detrazione 19% (Sezione I)",
    "Per polizze stipulate nel 2025. Per polizze stipulate entro il 2024 il codice è 36.",
  ),
  "E8-52": CatMeta(
    "E8-E10 cod. 52 - Premi assicurazioni persone con disabilità grave (2025)",
    "det",
    "Detrazione 19% (Sezione I)",
    "",
  ),
  "E8-53": CatMeta(
    "E8-E10 cod. 53 - Premi assicurazioni non autosufficienza (2025)",
    "det",
    "Detrazione 19% (Sezione I)",
    "",
  ),
  "E8-54": CatMeta(
    "E8-E10 cod. 54 - Premi assicurazioni eventi calamitosi (2025)",
    "det",
    "Detrazione 19% (Sezione I)",
    "",
  ),
  "E8-61": CatMeta(
    "E8-E10 cod. 61 - Erogazioni a ONLUS (26%)",
    "det",
    "Detrazione 19% (Sezione I)",
    "In alternativa si può scegliere la deduzione al rigo E36.",
  ),
  "E8-62": CatMeta("E8-E10 cod. 62 - Erogazioni a partiti politici", "det", "Detrazione 19% (Sezione I)", ""),
  "E8-71": CatMeta("E8-E10 cod. 71 - Erogazioni a ONLUS e APS (30%)", "det", "Detrazione 19% (Sezione I)", ""),
  "E8-76": CatMeta(
    "E8-E10 cod. 76 - Erogazioni a organizzazioni di volontariato (35%)",
    "det",
    "Detrazione 19% (Sezione I)",
    "Detrazione 35% fino a 30.000 EUR.",
  ),
  "E21": CatMeta(
    "E21 - Contributi previdenziali e assicurazione casalinghe",
    "ded",
    "Deduzione dal reddito (Sezione II)",
    "Comprende il premio INAIL per le casalinghe. Non indicare importi già considerati dal datore di lavoro (CU).",
  ),
  "E22": CatMeta(
    "E22 - Assegno periodico al coniuge",
    "ded",
    "Deduzione dal reddito (Sezione II)",
    "Escluso il mantenimento dei figli.",
  ),
  "E23": CatMeta(
    "E23 - Contributi per addetti ai servizi domestici",
    "ded",
    "Deduzione dal reddito (Sezione II)",
    "Contributi versati per colf, badanti e baby-sitter.",
  ),
  "E24": CatMeta("E24 - Erogazioni a istituzioni religiose", "ded", "Deduzione dal reddito (Sezione II)", ""),
  "E25": CatMeta(
    "E25 - Spese mediche e assistenza per persone con disabilità",
    "ded",
    "Deduzione dal reddito (Sezione II)",
    "Si deducono dal reddito, non si detraggono. Confronta con il rigo E3.",
  ),
  "E26-6": CatMeta(
    "E26 cod. 6 - Contributi a fondi integrativi del SSN",
    "ded",
    "Deduzione dal reddito (Sezione II)",
    "",
  ),
  "E26-7": CatMeta("E26 cod. 7 - Donazioni alle ONG", "ded", "Deduzione dal reddito (Sezione II)", ""),
  "E26-13": CatMeta(
    "E26 cod. 13 - Casse di assistenza sanitaria",
    "ded",
    "Deduzione dal reddito (Sezione II)",
    "Contributi versati direttamente da lavoratori in quiescenza a casse di assistenza sanitaria (limite comune di 3.615,20 EUR con il cod. 6).",
  ),
  "E26-21": CatMeta("E26 cod. 21 - Altri oneri deducibili", "ded", "Deduzione dal reddito (Sezione II)", ""),
  "E27": CatMeta(
    "E27 - Previdenza complementare (fondi pensione, PIP, PEPP)",
    "ded",
    "Deduzione dal reddito (Sezione II)",
    "Limite 5.164,57 EUR fino al 2025 e 5.300 EUR dal 2026, comprensivo dei versamenti del datore. Se i contributi passano dal datore usa i punti 412 e 413 della CU; se hai versato direttamente al fondo indica l'importo versato.",
  ),
  "E28": CatMeta(
    "E28 - Previdenza complementare, lavoratori di prima occupazione dopo il 2007",
    "ded",
    "Deduzione dal reddito (Sezione II)",
    "Valido per chi ha il primo impiego dopo il 1° gennaio 2007.",
  ),
  "E30": CatMeta(
    "E30 - Previdenza complementare per familiari a carico",
    "ded",
    "Deduzione dal reddito (Sezione II)",
    "Contributi versati per un familiare a carico, per la parte che lui non ha dedotto.",
  ),
  "E36": CatMeta(
    "E36 - Erogazioni liberali a ONLUS e enti del terzo settore (deduzione)",
    "ded",
    "Deduzione dal reddito (Sezione II)",
    "In alternativa alla detrazione dei righi E8-E10.",
  ),
  "E41": CatMeta(
    "E41-E43 - Ristrutturazioni e bonus casa",
    "det",
    "Detrazioni edilizie (Sezione III-A)",
    "Servono anche i dati catastali nella sezione III-B.",
  ),
  "E57": CatMeta(
    "E57 - Bonus mobili ed elettrodomestici",
    "det",
    "Detrazioni edilizie (Sezione III-A)",
    "Solo con lavori di ristrutturazione iniziati dall'anno precedente. Pagamento tracciabile.",
  ),
  "ND": CatMeta("Da classificare", "none", "Da classificare", "Non viene sommata ai totali finché non scegli un rigo."),
};
