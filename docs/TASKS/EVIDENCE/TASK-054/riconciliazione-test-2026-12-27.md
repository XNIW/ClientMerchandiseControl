# TASK-054 — Riconciliazione TEST e prove cliente del 27 dicembre 2026

**Rilascio BLOCKED.** Base Client `2c7a30f312b0ee3bc24aa0e7245720c3603d563a`,
Admin pulito in sola lettura `9f5deeed79df18a766f05affd56a7709e158cd64`.
Resta valida la [verifica precedente](verifica-client-2026-12-27.md) per
i percorsi invariati. Le dieci prove precedenti restano separate. Nessuna
scrittura su TEST condiviso. Nessun aggiornamento di impronte o versioni
storiche. Nessun deploy.

## R01, CA-01 e T-01 — Registro, schema e sovrapposizione con TASK-140F

| Osservazione | RPC | Indici | Versioni richieste | Totale | Esito |
|---|---:|---:|---:|---:|---|
| Snapshot fornito, 07:37 UTC | 32/57 | 1/2 | 13/17 | 208 | FAIL |
| Connettore TEST, 08:34, 09:16, 10:17 e 11:10 UTC | 32/57 | 1/2 | 13/17 | 208 | FAIL |
| Replica isolata con entrambe le unità 140F, prima | 32/57 | 1/2 | 13/17 | 166 | FAIL |
| Replica dopo la correzione in avanti | 57/57 | 2/2 | 13/17 | 167 | FAIL sul registro |
| Stack locale canonico | 57/57 | 2/2 | 17/17 | 217 | PASS |

Il JSON era nel messaggio. I campi trascritti per il validatore coincidono
con la SELECT di `--emit-sql` per tutte le 208 versioni, tutte le proprietà
delle 32 RPC e la definizione dell'indice. Controllo ripetibile fuori Git
con `python3 -B "$P/sql/confronta_allegato.py"`, incluse le sovrapposizioni.
`python3 -B scripts/check-backend-compatibility.py
--source-only` exit 0. Le 17 impronte delle sorgenti Admin coincidono.
`--snapshot` sul JSON e sulle letture dà exit 1 con 25 missing_rpc, 4 missing_migration,
1 missing_index. Lo schema condiviso manca di `customer_checkout_quote_create_v2`
prima di `customer_order_create_v2`. `--connection-only` exit 2, TLS raggiunto
e password readonly assente. `--live` BLOCKED. Il connettore non qualifica il
ruolo del servizio. `b10fac6` distingue gli stadi senza riportare stderr.

| Revisione Admin | Differenza dal TEST | Trattamento nella replica |
|---|---|---|
| 20260823023037 | 21 RPC, compresi contesto e preventivo | Parti mancanti, oggetti 140F mantenuti |
| 20260823150000 | 2 RPC assistenza | Righe idonee e creazione |
| 20260928200000 | customer_notification_events_safe_dedup_idx | Direttamente la definizione finale, indice per hold mantenuto |
| 20261008151018 | 2 RPC indirizzi | Intent e riconciliazione v3 dopo v2 |

Lo statement registrato come `20261015190210` corrisponde alla sorgente
140F `20261015184051` per SHA-256. Acquisito anche `20261014205635`.
Le otto tabelle, i dieci indici espliciti e le nove routine comuni sono
presenti e compatibili. Confrontati anche proprietari, ACL, RLS, policy,
trigger, dipendenze, vincoli e bucket. Il catalogo selezionato coincide
fra TEST e replica iniziale per 100 oggetti e fra replica corretta e
canonico per 162. Le ACL Storage condivise sono più restrittive. Il
comportamento staff del 140F viene conservato. I 9 helper sono stati
confrontati separatamente. La replica rappresenta le dipendenze interessate
e non riproduce le altre modifiche del database condiviso.

La prima CREATE TABLE della revisione storica alla riga 1463 confligge su
`customer_service_cases`, SQLSTATE 42P07, exit 3 in replica. Il candidato
privato verifica il registro, lo stato iniziale e finale, la finestra, i lock
e l'assenza di eventi da migrare. Privilegi alterati, errore deliberato dopo
il delta e seconda applicazione diretta sono stati respinti, exit 3.
Dopo rollback invariati una pratica, una recensione e tre ordini sintetici.
`migration up --local` ha registrato una sola nuova versione. Dopo rilettura
la ripetizione ha applicato zero modifiche, exit 0. Il validatore continua
a segnalare solo le quattro versioni. Il primo pgTAP della replica ha
rilevato un negozio sintetico ancora pubblico, 1.077/1.078. Disabilitata la
sola vetrina della sentinella, 24 suite PASS con 1.078 asserzioni e altre
12 staff su ciascuno stack. Controllati piano TAP, errori e skip.
Ripetizione integrale su una seconda replica nuova con
`python3 -B "$P/sql/replica_locale.py" "$AA"` dalla radice Client.
P è il pacchetto privato, AA il checkout Admin pulito indicato nel README.
Exit 0, stesso conflitto, deriva rifiutata, rollback, sentinelle integre,
zero applicazioni al secondo tentativo, 1.078 + 12 senza skip e doppio
controllo della rimozione. Il digest dopo il delta è identico al canonico.

**Decisione richiesta al responsabile backend.** Rispettare il piano Admin
`docs/TASKS/EVIDENCE/TASK-140F/release-20261015/plan.md`, righe 61–65.
Registrare soltanto la nuova unità realmente applicata. Valutare con review
se accettare come provenienza alternativa il digest degli statement 140F,
quello del delta e la prova oggetto per oggetto. Fino alla decisione resta
obbligatorio il registro 17/17. Nessun repair retroattivo. Per procedere
servono prova di ripristino DBA, finestra coordinata Admin/TASK-146, writer
approvato e quiescenza dei tre cron di promo, preventivi e hold. Ricontrollare
registro, eventi preesistenti e catalogo subito prima. In caso di risposta
incerta, rileggere registro e digest prima di qualunque retry. L'operatore
trova il pacchetto fuori Git sotto `~/.codex/outputs/task054-140f-20261227.*/`.

## R07, R10–R15, R20 e R24 — Correzioni e regressioni

- `3efce5f` e `56d24ad`. A fasce esaurite mancava un'azione. Ora
  «Actualizar horarios» ricarica una volta anche con doppio tap. Una fascia
  rifiutata in preventivo, conferma o invio viene scartata. La riprova dopo
  perdita di rete recupera la destinazione. Sei combinazioni più testo al 200%.
- `56aa0d9`. La prova pubblica funzionava con zero opzioni. Lo smoke
  dedicato richiede fasce e destinazioni selezionabili. Home confronta la
  stessa offerta attiva e il catalogo ritrova l'intestazione dopo lo scroll.
- `b0cb78f`. Target OAuth TEST distinto dal loopback. Il runner congela
  la configurazione, verifica le ricevute, il negozio e il processo,
  interrompe la prima risposta dopo il commit, controlla il journal e
  confronta i conteggi. Un logout con revoca pendente o un marker troncato
  impedisce la disinstallazione. Sei regressioni Python PASS. Avvio nativo
  con configurazione incompleta respinto su Android e iOS, prima dell'ordine.
- `137b05d`. «Café» restituiva il prodotto ma la UI Android segnalava un
  errore. Il parser scartava `images.version` prodotta da
  `admin_storefront_image_intent_v1`. Ora accetta anche `webp-` e 32 cifre
  esadecimali minuscole. Digest e regole sugli URL invariati. Rosso
  `invalid_payload_image_version` prima, 73 test Storefront PASS dopo.
- `380e512`. Un prezzo variato o una riga ritirata durante l'anteprima
  consentivano la scrittura alla prima pressione. Nuova lettura e consenso
  sui dati aggiornati. Un secondo tap prima del frame non vale come consenso.
  Risolto anche un overflow di 24 px a 320×568, testo 200%, es-CL.
  82 test ordini PASS. La RPC v1 non accetta la versione dell'anteprima.
  Una variazione tra la nuova lettura e la mutation richiede un controllo
  atomico lato Admin.
- `a8d606a`. Prezzo precedente e corrente del riordino leggibili
  separatamente. La prima prova iOS a 200% forzava una densità incompatibile
  con gli inset del simulatore. Conservata la densità reale e verificata
  una superficie logica di 320×568. 14/14 casi fasce e riordino per sistema.
- `afd96e3`. P2 del pilota. Una fixture scaduta dopo il login poteva
  rimuovere la sessione prima della revoca. Il logout del controller opera
  solo sul soggetto verificato, confrontato con account e SDK. Se manca
  rete il journal conserva la revoca. 20 test Flutter e 6 Python, exit 0.
- `24f6c7b`. La scelta di consegna aggiorna last_selected_at, il trigger
  incrementa la versione. Riprodotto su PostgREST il conflitto e in UI
  l'uso della versione 7 al posto della 8. L'editor rilegge l'account dopo
  selezione e riconciliazione, scarta la versione superata anche su errore
  e dà accesso alla riprova. Due P2 di re-review riprodotti in rosso e
  risolti. 316 test Flutter e 408 con cart nella review indipendente, exit 0.
  Una modifica concorrente mentre l'editor è già aperto può ricevere un
  conflitto esplicito, senza sovrascrittura.
- `17d2d06`. Durante una build Xcode un gate ha misurato p95 di ricerca
  locale a 22.011 µs su 25.000 prodotti, oltre i 15.000 ammessi, exit 1.
  EXPLAIN conferma un ordinamento temporaneo. A parità di dataset e host,
  piano precedente 7.381 µs, indice con nome e ID 5.465 µs, con anche testo
  normalizzato 1.527 µs. Quest'ultimo usa 28.012.544 byte contro 24.866.816.
  Tre ulteriori prove dell'indice scelto danno 1.825, 1.408 e 1.480 µs.
  Soglie e schema locale v5 invariati. Con database pieno riprodotto anche
  l'errore nel processo Drift in background. Ora in entrambi i modi resta
  utilizzabile il piano precedente e si preservano carrello e journal.
  11/11 test di riapertura, exit 0. La review ha segnalato un P3 per filtri
  molto selettivi. Nel solo SQL sintetico con 250 categorie e offset 48,
  p95 da 0,105 a 5,4 ms. Le 40 pagine confrontate restano identiche.

## R01, R04–R09, R12, R19 e R23 — Altre prove del 27 dicembre

- Due letture native TEST guest. Readiness, vetrina in evidenza, catalogo,
  dettaglio prodotto, preferiti, cache offline e opzioni pubbliche PASS su
  entrambe le piattaforme. Tre prove funzionali FAIL su ciascuna, exit 1.
  Home senza offerte, ricerca «cafe» riuscita ma filtro sconti disponibili
  vuoto, selezione checkout senza punto, zona e fascia. Nessun allentamento
  degli assert. Target in `integration_test/` con suffisso
  `_live_smoke_test.dart`, inclusi `storefront_discovery`,
  `storefront_home` e `customer_checkout_slots`.
- PostgREST locale, comandi e prove nel pacchetto privato. `account.py`
  conferma creazione indirizzo v3, default, risposta persa, riconciliazione,
  modifica, conflitto e tombstone. Cambio di contesto da un altro client
  rifiutato con versione superata. Token simulati su entrambe le piattaforme
  ruotati e revocati A → B, tre link carrello del titolare e nove tentativi
  fuori scope. Anche la sola registrazione sintetica rimasta durante la
  diagnosi è stata revocata due volte con la stessa chiave, zero token.
- `holds.py` verifica il singolo vincitore, scadenza, rilascio, secondo
  hold e notifiche. `stale.py` verifica due invii con cart_version_conflict
  e due con expired, prima idempotent=false poi true. Zero ordini, utilizzi
  dello slot, hold, pagamenti e POS. Prezzo da 1.990 a 2.100 CLP, quantità
  due, stock a zero, indisponibilità e rimozione dell'ultima riga.
- `volume.py` verifica carrello server con un pezzo, merge a due e replay
  a due con B vuoto. Tre letture di catalogo e tre ricerche, 100 pagine da
  24 prodotti per ciascuna. 2.400 ID distinti e ordine stabile. Prima pagina
  in 491/4/4 ms catalogo e 20/24/23 ms ricerca sul loopback. Exit 0.
- `flutter test --no-pub -d "$device" integration_test/customer_purchase_route_test.dart`
  sulla fixture con latenza. Primo contenuto in 747/707/707 ms su Android,
  685/699/679 su iOS. Cinque richieste, 120/2.400 righe e scarto dopo il
  dettaglio di zero pixel. Prova di rete lenta, una query, due pagine e
  scarto zero. Tracking e aggiornamento alla sottoscrizione con sorgente
  simulata. Android 24/24 prima dei due casi aggiunti, iOS 26/26 dopo.
  Le quattro nuove prove sono incluse nel gruppo da 16/16 su ciascuna
  piattaforma con callback simulato, account, carrello, checkout, hold,
  dispositivi, tracking e annullamento. Eseguire il comando
  `python3 -B "$P/locale/superfici.py" "$device"` dal Client indicando
  il pacchetto privato P e il dispositivo di prova, exit 0.

## CA-04, T-04, CA-O3–4 e T-O3–4 — Acquisto e conteggi

Android API 35 e iPhone 15 Pro Max simulato iOS 26.1, debug locale.
GoTrue e PostgREST locali. `integration_test/customer_order_server_test.dart`
e `scripts/ordine_locale/` usano solo loopback. Sono state provate separatamente
la serie con fixture ordinaria e quella con immagine e promozione Admin.
Nella seconda, stesso ID, prezzo e versione 4 fra Home, offerte e dettaglio,
tre varianti WebP rilette da Storage, 2.290 → 1.990 CLP, pagamento revisione
0 → 1, ritiro e consegna abilitati dopo la configurazione di punto, zona e
fasce. L'origine HTTPS sintetica delle immagini non certifica il rendering
da rete nativo. Il cliente percorre Home, catalogo, ricerca, dettaglio,
due pezzi, preventivo, conferma, cronologia e dettaglio ordine. Controlli
incrociati di ricevuta, read, list, detail, B, T, Admin e POS.

| Per ciascun ordine | Ordini / righe | Quote / hold consumati | Slot occupato | Conferma / outbox | Dovuto / tentativo / payment_due | POS |
|---|---|---|---|---|---|---|
| Avvio | 0/0 | 0/0 | 0 | 0/0 | 0/0/0 | 0 |
| Prima dell'invio | 0/0 | 0/0 | 1 | 0/0 | 0/0/0 | 0 |
| Commit | 1/1 | 1/1 | 1 | 1/1 | 1/1/1 | 0 |
| Fine o replay | 1/1 | 1/1 | 1 | 1/1 | 1/1/1 | 0 |

Il controllo indipendente precede lo sblocco o l'arresto. L'ordine costa
3.980 CLP al ritiro e 6.970 CLP con consegna a 2.990. Lo slot già riservato
non viene consumato due volte. Replay con chiave, versione carrello, preventivo,
versione preventivo e metodo invariati, stesso ordine e idempotent=true
dopo commit. Il metodo discordante dà conflitto. L'ID noto usa read.
Sono esclusi dai conteggi gli avvii di diagnosi e un'ulteriore esecuzione
con timeout al logout, ripetuta su un nuovo namespace. Le prove successive
sul ciclo di vita avvengono dopo la verifica della ricevuta.

| Caso | Android, ordine mascherato | iOS, ordine mascherato |
|---|---|---|
| Prima dell'invio | 44fe62c6e | 794af66f8 |
| Doppio tap | 3daf1472c | e9ee24645 |
| Timeout dopo il commit | ecb79edb7 | 679933a67 |
| Arresto ritiro, offline e altro PID | 2ea245344, ≤1.073 ms | 608f55adc, ≤1.409 ms |
| Arresto consegna, offline e altro PID | 3f1a6d197, ≤1.121 ms | 2472ef9a8, ≤906 ms |

Alias ricavati dal digest degli UUID sintetici. Tutti i dieci casi con
promozione PASS, disinstallazione e secondo controllo per ogni caso.
Zero acquisti su TEST condiviso. I contatori condivisi non sono osservati.

Su `17d2d06`, prima del solo cambio di import Drift, ripetuta la consegna in
contrassegno con promozione, perdita della risposta, arresto, altro PID e
recupero esplicito offline → online. Android `d4afd8d9f` entro 1.160 ms,
iOS `9c47473d9` entro 1.067 ms. Identici contatori, importi e pulizia.
Su entrambe le piattaforme PASS riapertura cache TEST e riconnessione,
trasporto guest verso Home in 540 e 712 ms. Resta FAIL l'offerta assente.

Nella sessione sono stati verificati con esito positivo 32 preventivi
distinti arrivati fino all'ordine, 20 nelle due serie ordinarie e 12 con
immagine e promozione, inclusi 14 arresti. Il totale nella base effimera
prima dello stop era 33, incluso il caso diagnostico con errore di logout
escluso dai PASS. Zero POS, token di prova, hold o preventivi attivi.
Le due basi isolate sono state rimosse e il controllo ripetuto ha
confermato la pulizia. Le dieci prove della sessione precedente non sono
incluse. Comandi, hash e conteggi sono nel pacchetto fuori Git.

## Matrice incrementale R01–R30

A e I indicano emulatore Android e simulatore iOS. I riferimenti alla
[matrice di base](verifica-client-2026-12-27.md) conservano il perimetro
delle prove disponibili su `2c7a30f3`. La colonna TEST riguarda il
requisito completo, compresi i prerequisiti di servizio e di distribuzione.

| R | Prova locale o parziale | TEST | Ripresa |
|---|---|---|---|
| 01 | PASS stack canonico, guest A/I readiness e catalogo | FAIL | DBA schema e Admin promo attiva, Home ora ha zero offerte |
| 02 | PASS callback simulato di base | BLOCKED | Identity deve associare dominio, PKCE e identità A/B |
| 03 | PASS revoca sintetica e cold start A/I, ripetuti su f2e5ed8 | BLOCKED | Revoca reale e riavvio del medesimo account |
| 04 | PASS intent v3, scelta, versione e CRUD locali | BLOCKED | Rilettura indirizzo e default dopo login |
| 05 | PASS ricerca e pin simulati | BLOCKED | Geocoder TEST e consenso GPS |
| 06 | PASS contesto e due modalità A/I locali | BLOCKED | Confrontare contesto salvato da due Client TEST |
| 07 | PASS gestione fasce, costo locale e cambio giorno nel fuso negozio A/I | FAIL | Admin deve configurare punto, zona e slot, oggi 0/0/0 |
| 08 | PASS merge PostgREST e riavvio nativo guest, inclusa nuova sequenza iOS locale | BLOCKED | Merge autenticato con perdita ACK |
| 09 | PASS carrello e variazioni di pubblicazione locali | BLOCKED | Variare stock e prezzo in TEST |
| 10 | PASS ritiro A/I locale | BLOCKED | Pilota before, pagamento al ritiro e lettura Admin |
| 11 | PASS contrassegno A/I locale | BLOCKED | Consegna TEST e immutabilità indirizzo |
| 12 | PASS due clienti simultanei, 1 successo, 1 indisponibile, scadenza 1/0, 3 hold, 3 notifiche, 0 attivi | BLOCKED | Due Client e worker TEST |
| 13 | PASS tabella ordini | BLOCKED | Mutazioni TEST e osservatore indipendente |
| 14 | PASS quattro arresti reali nella serie con sconto, più due ripetizioni A/I | BLOCKED | Stessa installazione TEST, sessione scaduta e riavvio |
| 15 | PASS 2 pagamenti differiti, online disabilitato | BLOCKED | Opzioni TEST autenticate con revisioni |
| 16 | PASS A/I locale cronologia, stati Admin, annullamento, join e ritardi simulati | BLOCKED | Realtime su TEST durante subscribe |
| 17 | PASS RPC locale assegnazione, indisponibile, fresca, obsoleta dopo 120 s, fresca, annullata senza posizione | BLOCKED | Maps ristrette, sessione corriere e feed TEST |
| 18 | PASS due pagine da 1, filtri, badge 9/8/0, B/T isolati | BLOCKED | Destinazioni e cursori TEST |
| 19 | PASS rotazione sintetica, revoca e 3 link autorizzati su 12 | BLOCKED | Provider, consenso e dispositivo |
| 20 | PASS UI A/I e host, RPC locale 1.990 → 2.490, doppio apply con quantità finale 2, ritiro dalla vendita | BLOCKED | Ripetere su TEST e verificare versione atomica |
| 21 | PASS capacità assistenza 2 → 1, allegato privato A, B negato, merchant bloccato in pending_scan, chiusura | BLOCKED | Scanner e supporto TEST |
| 22 | PASS prima non idoneo, acquisto completato, moderazione, duplicato inerte e una recensione pubblica | BLOCKED | Moderatore TEST |
| 23 | PASS catalogo guest A/I, 2.400 prodotti locali, scarto 0. FAIL filtro offerte TEST | BLOCKED | Pagine e link su dataset TEST |
| 24 | PASS sorgente sintetica SQL, nuova immagine, digest e versione 6 → 7, ricerca e ritiro | BLOCKED | Origini operative Android/iOS e Admin servito |
| 25 | PASS rete e recupero A/I locali | BLOCKED | Revoca e riconnessione su TEST |
| 26 | PASS risposte simulate e inserimento manuale di base | BLOCKED | GPS fisico e geocoder controllabile |
| 27 | NOT_RUN pagamento online | BLOCKED | Contratto sandbox e webhook approvati |
| 28 | NOT_RUN APNs/FCM | BLOCKED | Provider mobile, rotazione e consegna reale |
| 29 | PASS validatori sorgente, NOT_RUN canale interno | BLOCKED | Firma, profili e installazione autoritativa |
| 30 | PASS debug A/I e golden macOS. FAIL build standard locale 27.3 di base, 15.0 solo simulatore | BLOCKED | Xcode 26.6 locale e dispositivi con tecnologie assistive |

## Gate e re-review

Su `f2e5ed8` usato l'export stabile di Drift dopo il rilievo di
`flutter analyze` sull'import sperimentale. R03 e R25 ripetuti su A/I
con `integration_test/delivery_context_restart_test.dart`, due processi
per piattaforma, medesima installazione, revoca simulata e cancellazione
fallita. Seed e recover 4/4, exit 0. Parametri nella verifica precedente.

`30250a8` esegue anche nel job Quality i sei casi Python di protezione
del pilota. Verifiche aggiuntive locali con exit 0 per il controllo dei
quattro workflow, 167 test Python incluso il pilota, 76/76 controlli
operativi, 10/10 esercitazioni e 15/15 casi del validatore di produzione.
Sono prove del validatore. Nessun contatto con produzione.

`bash scripts/check.sh` PASS, exit 0 sul codice di `f2e5ed8`, Flutter
3.44.8. Contratto sorgente, 369 test Python, 15 regressioni bridge OS,
governance 101/101, sicurezza, architettura, localizzazioni, formato e
analisi. Flutter Mac 1.433 senza skip, 5 × 14 resilienza e 11 prestazioni.
Su 25.000 prodotti p95 di ricerca 1.462 µs contro il limite di 15.000.
Build debug APK e iOS simulatore PASS. Solo su Xcode 27.3 usato il file
xcconfig temporaneo per il simulatore a 15.0, minimo di progetto 14.0
invariato. Resta l'avviso del plugin Maps senza supporto SwiftPM.
Gradle inizialmente UP-TO-DATE, poi `./gradlew :app:testDebugUnitTest
--rerun --no-daemon --offline` da android, exit 0, 4/4 senza skip.

Review tecniche indipendenti e re-review APPROVED sui delta Client,
inclusi i fix di sessione, indirizzo, riordino, cache, import e job
Quality. Nessun P0/P1/P2 aperto sui diff esaminati. Il parere sul SQL
copre la replica. Non autorizza l'applicazione condivisa.

## R07 · Orari di ritiro e consegna

Sullo SHA intermedio `eee6155e` la [CI](https://github.com/XNIW/ClientMerchandiseControl/actions/runs/52093615777)
ha superato 7/7 al primo tentativo. Per il [carrello ospite](https://github.com/XNIW/ClientMerchandiseControl/actions/runs/52093630689)
Android PASS, iOS BLOCKED dopo tre tentativi senza runner assegnato,
zero step. La ricevuta è in `build/task054/eee6155e/esito-ci.md`.

Nel frame Android `07-checkout-slot.png` l'etichetta libera annunciava le
16–18, mentre gli istanti dello slot indicavano 00–02 nel fuso negozio.
Riprodotto anche su una fascia 23–01 che cambia giorno, exit 1 prima
della modifica. Su `8673ae5` Home, destinazione, carrello, checkout e
dettaglio usano gli estremi strutturati, con UTC esplicito se manca il
fuso. L'etichetta resta descrittiva. Data finale visibile se diversa.
«Hoy» dipende dal giorno del negozio. Quattro localizzazioni allineate.
Il preventivo restituisce solo `slotId`. Si distingue la scelta del cliente
dall'orario della ricevuta. Per vincolare gli orari già al preventivo
occorre uno snapshot o una versione dello slot nella RPC Admin.

`flutter test --no-pub test/features/checkout/presentation/checkout_screen_test.dart --plain-name 'la fascia usa'`
è la riproduzione minima. Nella re-review indipendente 94/94 test host,
inclusi i due golden invariati, analisi e diff PASS. Su emulatore Android
e simulatore iPhone 15 Pro Max, `python3 -B "$P/locale/fascia.py" "$device"`
PASS 41/41 ciascuno, exit 0. Fixture UI con riordino, acquisto e recupero.
I 32 ordini locali precedono questa modifica di presentazione.

`bash scripts/check.sh` ripetuto sul codice di `8673ae5`, exit 0.
369 test Python, 15 regressioni bridge OS, 101/101 governance, 21/21 casi
negativi di architettura, formato e analisi. Flutter Mac 1.434 senza skip,
5 × 14 resilienza, 11 prestazioni. Ricerca p95 1.355 µs su 25.000 righe.
APK debug, Gradle con test già aggiornati e iOS simulatore PASS con lo
stesso xcconfig circoscritto al simulatore su Xcode 27.3. La ricevuta del
push e del carrello ospite viene conservata separatamente sullo SHA finale.

## R08 · Preparazione del carrello ospite iOS

Su `6ab7bc0e` la [CI completa](https://github.com/XNIW/ClientMerchandiseControl/actions/runs/52101317542)
ha superato 7/7 al secondo tentativo. Nel primo le due build iOS erano
rimaste senza runner. Verificati 141 frame per sistema, la fascia corretta,
i due golden, i due journal e i validatori delle build senza firma.

[Carrello ospite](https://github.com/XNIW/ClientMerchandiseControl/actions/runs/52101333534)
1/2. Android PASS. Su iOS il tentativo 2 non ha avuto runner. I tentativi
1, 3, 4 e 5 hanno superato il boot e fallito la prima verifica di
`launchctl managerpid` prima dell'app, exit 124. Le quattro tracce sono
in `build/task054/6ab7bc0e/`. Risorse rimosse ogni volta. Nei tentativi
1 e 3 è scaduto anche il controllo dei processi e il cleanup resta FAIL.
Sul Mac lo stesso comando ha impiegato 0,517 s, riavvio nativo riuscito.
Nessuna attribuzione certa della causa al carico host.

`2ac7de5` sposta l'unica compilazione guest già prevista dopo il boot e
prima della richiesta a launchd. Non introduce attese, né aumenta il
budget di 30 s. Restano obbligatori i controlli launchd di preparazione
e consumo. Il secondo step richiede corrispondenza di UUID, revisione,
target e digest del bundle. Nessuna ricompilazione di ripiego.
Le altre preparazioni mantengono la sequenza originale.

`python3 -B scripts/test-guest-cart-process-restart.py` exit 1 prima
dell'implementazione e 20/20 dopo. Eseguiti anche i test di readiness,
descriptor, launchd, trace e ownership iOS. Totale 252 test, exit 0.
Due review tecniche indipendenti APPROVED, inclusi segnali 143 e 130
simulati con cleanup, senza installare l'app al fallimento della build.
Due prove native PASS sul Mac. Su `2ac7de5`, simulatore iOS 26.5,
Xcode 27.3 e override 15.0 solo simulatore. Boot 20,125 s, build
36,102 s, spawn 0,301 s. Verificati SHA del bundle installato, scrittura
nativa, due PID, stessa installazione, ripristino UI e pulizia controllata
due volte. Backend NOT_RUN. Comandi nel workflow e in `$P/locale/README.md`.

`bash scripts/check.sh` ripetuto su `2ac7de5`, exit 0. Flutter Mac
1.434 senza skip, 5 × 14 resilienza, 11 prestazioni, ricerca p95 1.498 µs
su 25.000 prodotti. APK e iOS simulatore PASS con lo stesso override locale.
La conferma hosted e i tentativi sono nella ricevuta locale dello SHA finale.

## Comandi di ripresa e limiti

Usare la [configurazione readonly](verifica-client-2026-12-27.md) in una
directory privata. Prima verificare il progetto e la connessione. Conservare
ricevute per revisione e fase. Nessuna chiave nel repository.

```sh
export CMC_BACKEND_PGSERVICE=cmc_task054_test_readonly
export PGSERVICEFILE="$HOME/.codex/outputs/task054-completion-20261008/pg_service.test.conf"
export PGSSLROOTCERT="$HOME/.codex/outputs/task054-activation-20261008/access/certs/supabase-ca-2021.crt"
config=config/app_config.task054.local.json
R=$(mktemp -d)
python3 -B scripts/check-backend-compatibility.py --connection-only --app-config "$config" --receipt "$R/identity.json" &&
python3 -B scripts/check-backend-compatibility.py --live --app-config "$config" --receipt "$R/compat.json"
flutter test -d "$device" --no-pub --dart-define-from-file="$config" integration_test/storefront_home_live_smoke_test.dart
flutter test -d "$device" --no-pub --dart-define-from-file="$config" integration_test/customer_checkout_slots_live_smoke_test.dart
```

Per l'acquisto autenticato usare il solo dominio attestato HTTPS e la build
debug dedicata. L'accesso Google e il consenso sono umani. I due negozi
devono appartenere al namespace univoco. La directory esterna a Git è 0700,
il manifest e la configurazione sono 0600. Campi e controlli in
`integration_test/support/staging_order_manifest.dart` e
`scripts/ordine_test.py`. Impostare `CMC_ANDROID_SERIAL` sul solo AVD
`CMC054TEST` oppure `CMC_SIM_ID` su un simulatore `CMC054-TEST-*`.
Ogni caso usa una nuova directory. Procedere prima con `before` per
piattaforma, poi `double`, `timeout`, `cut`, `delivery` dopo confronto
Admin. In caso di errore conservare installazione e journal.

```sh
for action in prepare run verify; do
  python3 -B scripts/ordine_test.py "$action" --manifest "$R/manifest.json" --config config/app_config.task054-auth.local.json || break
done
```

Dopo confronto con Admin e controllo delle revoche eseguire
`python3 -B scripts/ordine_test.py cleanup --manifest "$R/manifest.json"`.
Il comando rimuove solo l'installazione di prova identificata. Disattivazione
delle fixture server e doppio controllo residui spettano all'operatore con
manifest privato. Mantenere gli audit append-only. I ruoli devono poter
osservare le righe necessarie, altrimenti i conteggi restano BLOCKED.

La ricevuta CI finale va in `build/task054/<sha8>/esito-ci.md` fuori Git.
La review integrata resta BLOCKED finché mancano gate e prove condivise.
