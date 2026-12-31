# TASK-054 · Scelta del ritiro e controllo TEST del 31 dicembre 2026

Base Client `cb20422a`, Admin `9f5deeed`. REVIEW / BLOCKED.

## CA-04 / T-04 · R06–R07

Il selettore proponeva anche punti con sole prenotazioni o senza posti.
Dopo una variazione della fascia potevano restare una spunta di conferma
e il vecchio orario. Tornando alla Home si poteva leggere di nuovo la
fascia 20–22 appena smentita. Riprodotti anche il refresh fallito, le
opzioni arrivate prima del contesto e il titolare presente solo alla
rilettura. Test falliti prima delle relative correzioni, exit 1.

La scelta richiede una fascia di ritiro per quel punto con fine successiva
all'ora server. Un ritiro in corso resta valido. L'avviso rimane in memoria
per la stessa selezione fino a nuova conferma. Nessuna scrittura automatica,
nessuna richiesta aggiuntiva dalla Home. Il cliente può aggiornare i posti
o scegliere un'altra fascia al checkout. Restano aperti il vincolo Admin
sui cambi di orario a parità di ID e il riordino atomico R20.

```sh
flutter test --no-pub --reporter expanded \
  test/features/checkout/customer_purchase_route_test.dart \
  test/features/delivery_context/delivery_context_screen_test.dart \
  test/features/cart/cart_screen_test.dart \
  --name 'Home ricorda|ritiro salvato|ritiro da riconfermare|ritiro senza punti|ritiro conserva|Home espone il rifiuto|carrello non annuncia|ritiro verifica le fasce'
```

PASS, 8 test host con fixture, exit 0. Due reviewer indipendenti hanno
riesaminato il diff dei nove file e le regressioni. APPROVED tecnico.

## CA-05 / T-05 · Verifica della correzione

`bash scripts/check.sh` PASS sulla versione applicativa finale, exit 0.
Flutter 3.44.8, 1.479 test, 5 × 14 casi di concorrenza, 12 test di
prestazioni, APK debug, 4 test Android senza skip e build iOS simulatore.
Xcode 27.3 con minimo 15.0 limitato al simulatore tramite xcconfig esterno.
Nessuna variazione al minimo del progetto.

Alla prima esecuzione nativa dei test mirati il carrello ha avviato una
richiesta al dominio segnaposto. Android FAIL, exit 1 per `SocketException`
tardiva. Dopo il controllo completo è cambiata soltanto la fixture Dart
del carrello per fornire anche readiness e RPC Home locali. Nessuna
asserzione rimossa. Analisi, formato e 16 test del file PASS, exit 0.
Riesame indipendente APPROVED sul supplemento.

Con un ingresso temporaneo di `integration_test` che registra i tre file
precedenti e lo stesso filtro, `flutter test --no-pub -d <device>`
PASS, 8/8 su emulatore Android API 35 e 8/8 su simulatore iOS 26.5, exit 0.
Installazioni di prova rimosse e dispositivi riportati allo stato iniziale.
Prove con fixture, distinte dagli smoke TEST e dai dispositivi fisici.

## CA-01–03 / T-01–03 · Compatibilità e accesso

- `python3 -B scripts/check-backend-compatibility.py --source-only` PASS,
  exit 0. Diagnosi su metadati TEST del 30 dicembre, 23:40 UTC,
  `--snapshot` FAIL, exit 1. Conformi 32/57 RPC, 1/2 indici e 13/17
  revisioni canoniche su 208 registrazioni. Mancano ancora il preventivo
  v2 e l'indice di deduplicazione. Nessuna equivalenza attivata.
- Confermati i digest delle due unità 140F e i 100 oggetti iniziali. Nessuna
  prova dei 162 finali. I tre cron restano attivi. Applicazione BLOCKED.
  Profilo locale BLOCKED, exit 2 prima della connessione per credenziale
  readonly assente. Identità, seconda lettura TASK-032 e gate live NOT_RUN.
  La patch preventiva resta applicabile in Admin. Nessun intervento sui dati.

## CA-06 / T-06 · Negozio pubblico e pilota

Letture dirette TEST del 30 dicembre, 23:38–23:48 UTC. PASS parità del
prodotto disponibile fra Home, catalogo, ricerca e dettaglio, 4.990 CLP,
versione 9 e tre WebP con digest verificati. FAIL preparazione, exit 1.
Un risultato per `cafe`, zero offerte e zero disponibili scontati, zero
punti, zone e fasce prenotabili. La sessione Admin presente non ha accesso
al negozio. Revisione servita da confermare.

Home, discovery e fasce TEST su Android e iOS NOT_RUN in questo ciclo.
I [fallimenti precedenti](controllo-2026-12-29.md) restano distinti.
Google risulta abilitato sul servizio. Servono configurazione autenticata,
associazioni HTTPS, account sintetici, accesso al browser di prova e
compatibilità live. Nessun manifest a scadenza, nessun invio o ordine TEST.
