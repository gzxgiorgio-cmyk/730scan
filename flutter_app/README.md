# 730 Scan, versione Flutter

Seconda versione di 730 Scan, per **Android** e **Windows**, accanto alla web app che resta nella radice del
repository. Fa le stesse cose della web app: legge gli scontrini con l'OCR sul dispositivo, riconosce i campi e li
archivia in locale. Non usa server e non manda dati in rete.

## Cosa c'è in questo primo passo

- **Archivio**: spese per anno di competenza, con i totali detraibili (al netto dei rimborsi) e deducibili.
- **Nuovo documento**: si scatta una foto (Android) o si apre un'immagine (Windows), poi l'OCR la legge.
- **Verifica dei dati**, con tutti i campi della web app:
  - data e anno di competenza, più le altre date trovate nel documento;
  - totale, importo detraibile, **non detraibile**, rimborso da mutua o fondo, casella "rimborsato per intero";
  - importi trovati nel documento, da toccare per usarli;
  - persona, tipologia, "Rileggi importi", rigo del 730 con le avvertenze;
  - fornitore, P.IVA, sunto, scontrino POS allegato, note, testo letto con le righe usate evidenziate.
- **Persone note**: servono a riconoscere il codice fiscale anche quando l'OCR ne sbaglia qualche carattere.

Non ci sono ancora: report, export PDF, confronto con il precompilato, simulazione del 730 e backup.
Arrivano nei passi successivi.

## Come funziona

| Parte | File | Note |
|---|---|---|
| Riconoscimento dei campi | `lib/core/parse/` | Port in Dart di `parseDocument()` della web app. Dà gli stessi risultati su 3.040 testi di prova (`test/parser_parity_test.dart`). Le regole sono generate dal JavaScript originale (`tool/gen_rules.js`). |
| OCR | `lib/core/ocr/` | Stessi modelli PaddleOCR (`assets/models`), eseguiti in modo nativo con ONNX Runtime tramite `dart:ffi` (`ort_ffi.dart`), in un isolate separato. |
| Archivio | `lib/data/` | Un file JSON e le foto nella cartella documenti dell'app. |
| Schermate | `lib/ui/` | Su PC la verifica dei dati si dispone su due colonne. |

### Precisione dell'OCR

Rispetto alla web app, la versione Flutter aggiunge due cose:

1. **Rilettura delle righe incerte**: se la fiducia è sotto 0,9, la riga viene riletta con un ritaglio più alto e
   anche capovolta, e si tiene la lettura migliore.
2. **Correzione mirata del testo** (`ocr_repair.dart`): "o" al posto dello zero negli importi, parole attaccate ai
   numeri, virgola dei decimali persa negli importi a 4 o più cifre. Sul testo già corretto non cambia nulla
   (`test/ocr_repair_test.dart`).

Misure fatte con `tool/ocr_bench.dart` (importo riconosciuto esatto):

| Prova | Impostazioni web app | Versione Flutter |
|---|---|---|
| 71 documenti reali (scontrini di farmacia, fatture, avvisi PagoPA) | 98,6% | **100%** |
| 120 scontrini sintetici, foto facili, medie e difficili | 74% | **90%** |

Su un processore a 2 core la lettura richiede circa 1–2 secondi per documento. Le foto girate di lato vengono
raddrizzate in automatico.

## Scaricare l'app

A ogni modifica del ramo `flutter`, GitHub compila l'app (`.github/workflows/flutter_app.yml`) e pubblica i file
nella release **"App Flutter (ultima versione)"** del repository:

- `730scan-android.apk`: da installare sul telefono, consentendo l'installazione da origini sconosciute;
- `730scan-windows.zip`: da estrarre, poi si avvia `scan730.exe`.

## Compilare in proprio

Serve Flutter stabile. Da questa cartella:

```bash
bash tool/setup_platforms.sh   # cartelle android/linux/windows e libreria ONNX Runtime (su Windows: da Git Bash)
flutter run                    # oppure: flutter build apk / flutter build windows
flutter test
```

Gli strumenti in `tool/` servono a confrontare questa versione con la web app: `run_js.js` e `diff_check.dart` per
il riconoscimento dei campi, `ocr_bench.dart` e `repair_apply.dart` per le misure dell'OCR.
