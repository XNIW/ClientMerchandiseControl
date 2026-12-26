# TASK-054 — Percorsi cliente del 26 dicembre 2026

Il primo blocco riprodotto nella spesa era il messaggio «Cantidad actualizada»
sopra il pulsante di checkout. Corretto quello, la conferma del preventivo
copriva il passaggio al pagamento. Dopo il pagamento la cronologia già caricata
dalla Home indicava ancora «Aún no tienes pedidos». Il test ora tocca le azioni
visibili e apre il dettaglio dello stesso ordine. Usa il router e le schermate
del Client, sessione e risposte Storefront sintetiche, spagnolo del Cile.

## Base, decisione e perimetro

- Base aggiornata con `git fetch origin`, `6dce903308afbfe26717b882c5eff840f5c00001`,
  PR [#35](https://github.com/XNIW/ClientMerchandiseControl/pull/35) già integrata.
  Nessuna PR aperta. Su questo repository main consente il push ordinario.
- [CI push iniziale](https://github.com/XNIW/ClientMerchandiseControl/actions/runs/50339120851)
  con sette job riusciti. Nel [job iOS](https://github.com/XNIW/ClientMerchandiseControl/actions/runs/50339120851/job/155308016984)
  il passaggio `Verify synthetic Keychain journal across two iOS processes`
  è stato eseguito con successo, comprese le verifiche di ripristino e pulizia.
  Riguarda gli indirizzi. Il vecchio HOLD sulla PR 29 e la diagnosi di ottobre
  sono storici. Restano aperti i gate del servizio TEST e della distribuzione.
- Checkpoint locali `986c0e4` (ricerca e azioni cliente), `ec33378` (ordini e
  tracking), `1202f98` (carrello, checkout e percorso dal router).
  Nessuna modifica ad Admin, SQL, credenziali, soglie, firme o produzione.

## Riproduzioni e copertura R01–R30

Gli esiti in questa tabella riguardano il comportamento osservato con fixture.
Le condizioni end-to-end della [matrice R](acceptance-revision.md) restano valide.

| Percorso e ingresso | Riproduzione e cambiamento osservabile | Verifica |
|---|---|---|
| R01, R23 · Home → Catalogo → prodotto | La categoria a catalogo freddo veniva ignorata. Il negozio precedente poteva restare visibile. La categoria attende i dati e il cambio negozio scarta lo stato vecchio. | Home e Catalogo, test router e ricerca |
| R23 · Ricerca, dettaglio, preferiti | Invio durante la ricerca ripeteva la richiesta. Ora riusa quella in corso. Cronologia illeggibile o non salvabile segnalata con riprova. Uscita dal dettaglio aperto con link e preferiti accessibili dal catalogo anche da ospite. | Catalogo lento, cronologia malformata, preferiti, link |
| R02–03, R25 · Account e callback | Il login avviato da checkout poteva riaprire un intento Ordini precedente. Una conferma di svuotamento aperta su A poteva agire su B. Il router rispetta la spesa in corso e il dialogo scarta stato o identità cambiati. | Callback, cambio A/B, intervallo A/B/A, carrello |
| R04–07, R26 · Home o carrello → consegna e ritiro | Una selezione fallita lasciava valida la destinazione precedente. La scelta non confermata è segnalata e si può riprovare senza ricreare l’indirizzo. I punti di ritiro sono caricati quando richiesti e un errore ha una riprova distinta dall’elenco vuoto. | Contesto consegna, editor indirizzo, passaggio dall’indirizzo al checkout |
| R08–09 · Carrello | Due tocchi rapidi da 2 producevano 3 e 3. La coda ora calcola 3 e 4. Il totale sale a 4.800 CLP. Ultima riga, cambio prezzo, indisponibilità e rilettura in errore sono distinti. | Carrello, SQLite e merge con servizio sintetico |
| R10–11, R15 · Checkout → pagamento | I messaggi coprivano le azioni. Il nuovo feedback lascia i pulsanti raggiungibili. Un preventivo scaduto o riferito a un’altra destinazione non è più riutilizzabile. Nessun costo di consegna su prenotazione. Errore profilo riprovabile. | Preventivo, pagamento al ritiro e ricevuta da 2.400 CLP. Anche consegna con pagamento alla consegna nelle prove host |
| R13–14 · Invio, doppio tap e ripartenza | Un errore dopo il commit poteva riabilitare un nuovo invio. L’intento rimane associato alla stessa chiave fino all’esito esplicito. Dal carrello anche vuoto, offline o senza destinazione valida si può verificare l’esito. Scadenza durante il recupero gestita senza aprire passi privi di opzioni. | Eccezione dopo accettazione, rete persa prima, retry con sessione scaduta, risposta scaduta, journal di processo |
| R16–17 · Ordini → dettaglio e consegna | Cronologia vuota dopo la spesa e timeline arretrata durante la sottoscrizione. La conferma aggiorna l’elenco, una versione più recente innesca la rilettura del dettaglio. Un evento vecchio non riapre un annullamento. Senza chiavi restano stato, finestra se disponibile e aggiornamento manuale. | Callback di sottoscrizione della PR 35, pausa e ripresa simulate, evento tardivo, dati obsoleti, mappa disattivata |
| R18–20, R28 · Campanella, inbox e riordino | Il login ospite aperto da link aveva un’uscita incompleta. Ora si può tornare alla navigazione. Verifiche su titolo al 200%, lettura, filtri, destinazioni e conferma delle differenze di riordino. | Router e widget. Nessun invio push al sistema operativo |
| R21 · Account o ordine → assistenza | L’errore di lettura poteva sembrare assenza di righe. Sono distinti ordine non disponibile, errore con riprova e righe non idonee. Il form rifiuta negozio e quantità incompatibili. | Assistenza, destinazione assente e cambio ordine |
| R22 · Account → recensioni | Tab vuote senza aggiornamento e recupero dopo errore. Si può rileggere anche a lista vuota senza inviare di nuovo una recensione. | Lettura, invio, modifica e riprova su fixture |
| R12, R24, R27, R29–30 | Concorrenza reale degli hold, le due origini operative, pagamento online, firma e distribuzione conservano i requisiti originari. | Solo le prove Client descritte sotto sono incluse |

## R03-DC — Riapertura della destinazione e cambio di account

Riproduzione sul primo batch pubblicato in `e66a1fc3`. Dopo una revoca con
cancellazione locale fallita, la riapertura di A mostrava «Current selection»
prima di ricevere una nuova risposta. Nel cambio rapido A → B → A la prima
prova sul controller ha evidenziato anche una lettura dello stato durante
la sua inizializzazione. La Home con AuthController reale conservava «Tienda
Centro» e, dopo la sola invalidazione della scelta, suggeriva ancora
«Casa · Santiago» come se il cliente l'avesse selezionata.

La nuova sessione attende la conferma del servizio. Durante l'attesa o dopo
un errore si può aprire il selettore e riprovare. Carrello e checkout non
ricevono il valore precedente. Un refresh offline nella stessa sessione
conserva la destinazione già confermata e la Home avvisa che è in cache.
Un supporto non scrivibile non offre garanzia di cancellazione fisica.
La riapertura dopo revoca è simulata ricreando il container con lo stesso
store in errore. È distinta dall'interruzione di processo del checkout.

- `flutter test --no-pub -r expanded test/features/{delivery_context,home,cart,checkout} test/features/account/account_dialog_scope_test.dart`
  ha superato 291 test con exit 0. Le tre regressioni del ciclo di vita, la
  riapertura e il giro dalla Home fallivano prima dei relativi interventi.
- Re-review indipendente del finding, 29 test sul ciclo di vita e due sulle
  schermate eseguiti di nuovo con exit 0. Il risultato non attesta R03 o R25
  su account TEST.
- La prima esecuzione iOS di `auth_callback_flow_test.dart` è fallita durante
  l'accesso a Supabase da una fixture incompleta. Ora i repository delle
  schermate correlate sono sintetici. Restano reali router e AuthController.
- Sul [primo workflow separato del carrello ospite](https://github.com/XNIW/ClientMerchandiseControl/actions/runs/52018622212)
  Android ha superato il riavvio. Su iOS `simctl list runtimes` ha superato
  il limite di 30 secondi, exit 124 nella preparazione. Il test iOS non è
  partito. Nessuna variazione al limite o al runner. Il journal indirizzi
  è un test diverso.

### Verifica successiva a R03-DC

Codice `26bf70c` e isolamento del test di autenticazione in `f5f4d3a`.
Le prove hanno usato lo stesso emulatore Android 15 API 35 in modalità
sola lettura e l'iPhone 15 Pro Max simulato su iOS 26.1 con la configurazione
locale descritta sotto.

| Comando o prova | Android | iOS |
|---|---|---|
| `flutter test --no-pub -r expanded integration_test/customer_purchase_route_test.dart integration_test/auth_callback_flow_test.dart -d <device>` | PASS 18/18, exit 0 | PASS 18/18, exit 0 |
| Home → selettore durante A → B → A, rientro offline e nuova lettura, oltre ai 15 casi del primo batch | PASS | PASS |
| Callback sintetico, sessione ripristinata, logout e callback invalido | PASS | PASS |
| Ripetizione dell'interruzione in volo sul codice aggiornato, nuova sessione di prova e stessa procedura indicata sotto | PASS, PID 10606 → 10889, exit 0 | PASS, PID 37441 → 39373, exit 0 |

Il primo tentativo Android ha rilevato un errore della nuova fixture di
riapertura e due errori conseguenti nel binding dei test. La prova ora
controlla la richiesta effettiva e simula il fallimento nel repository.
Verifica esattamente due letture, prima e dopo la riprova, e l'esito
offline. L'intero gruppo è stato ripetuto senza saltare test.

Prima di questo controllo sono passate anche le quattro prove di
`customer_device_flow_test.dart`, `customer_reservation_hold_flow_test.dart`
e `customer_delivery_tracking_flow_test.dart` in `integration_test` su entrambe
le piattaforme. La prima invocazione iOS comprendeva anche il callback in
errore, quindi l'esito di quell'invocazione aggregata è FAIL. Le quattro
prove riguardano il consenso e la rotazione del token simulati, la prenotazione
e il rilascio, il timeout, la scadenza e l'adattatore della mappa sintetico.

Nella [CI intermedia](https://github.com/XNIW/ClientMerchandiseControl/actions/runs/52018612625)
il job visivo Android ha registrato i 93 test riusciti, poi ADB è andato
offline durante il trasferimento. Quattro fotogrammi OS esaminati per
indirizzi, ricerca, recensioni e assistenza con tastiera, archivio Flutter
incompleto, job FAIL. Il job visivo iOS non ha ottenuto un runner, zero
passaggi, NOT_RUN. Nelle ricevute del journal indirizzi i processi erano
4187 → 4312 su Android e 19173 → 19919 su iOS. Entrambi hanno registrato
lettura dopo il riavvio e pulizia PASS, backend NOT_RUN. Le verifiche
della revisione successiva restano distinte.

### Ripetizione dei controlli del repository

Il controllo completo `bash scripts/check.sh` con l'impostazione locale
del simulatore ha superato i gate preliminari, poi ha rilevato quattro
errori di test su 1.380 ed è uscito con codice 1. Dopo l'eliminazione della
lettura iniziale da disco, due fixture del router usavano il vero repository
di consegna senza inizializzare Supabase. Ora il callback checkout e i link
delle notifiche ricevono il repository di prova con cache isolata. Nessun
cambio agli assert, ai servizi dell'app o ai requisiti OAuth. Ripetizione
`flutter test --no-pub -r expanded test/app/router` con 10/10 ed exit 0.

Il 27 dicembre, ora di Roma, le fixture corrette sono in `b35e4c1`. I gate
sono stati ripresi dal formato fino alle build con gli stessi comandi di
`scripts/check.sh`. Le fasi già superate prima del FAIL restano separate.

| Gate dopo la correzione | Esito |
|---|---|
| Compatibilità sorgente, sicurezza, architettura e governance | PASS, exit 0, 57 RPC, 1.173 file tracciati. Nel primo passaggio anche 61+7 fixture di sicurezza, 101 di governance e 21 di architettura. |
| Formato, `flutter analyze` e `flutter test --coverage --exclude-tags performance` | PASS, exit 0, 421 file invariati, zero rilievi, 1.380 test macOS senza skip. |
| `CMC_TASK034_REPEAT_COUNT=5 bash scripts/test-task034-resilience-repeat.sh` e `flutter test --tags performance --concurrency=1` | PASS, exit 0, 14 casi per cinque ripetizioni e 11 test di prestazioni. |
| `flutter build apk --debug`, Gradle `:app:testDebugUnitTest`, `flutter build ios --simulator --debug` | PASS, exit 0. Gradle ha riusato il risultato UP-TO-DATE. Simulatore con target locale 15.0 come sotto. |

## Verifiche ripetibili

La procedura seguente è riservata a un dispositivo di prova disponibile con
sandbox Client dedicato, senza dati utente. Per ogni piattaforma usare un nuovo
identificatore. Si richiedono exit 0 e le due righe `CHECKOUT_PROCESS`, prima
`seed` e poi `recover` con riferimento al primo PID e un secondo PID diverso.

```sh
target=integration_test/customer_purchase_route_test.dart
flutter test --no-pub -r expanded "$target" -d "$device"
run=$(uuidgen | tr '[:upper:]' '[:lower:]' | tr -d '-')
flutter test --no-pub -r expanded "$target" -d "$device" --no-uninstall --dart-define=CMC_CHECKOUT_RUN_ID="$run"
flutter test --no-pub -r expanded "$target" -d "$device" --no-uninstall --dart-define=CMC_CHECKOUT_RUN_ID="$run"
```

La prova fra processi usa la serializzazione di `SharedPreferencesCheckoutDraftStore`
e preferenze native con prefisso isolato per esecuzione. Il primo processo perde
la risposta dopo l’accettazione sintetica. Il secondo legge il journal prima di
inviare, richiede un gesto esplicito, confronta chiave, preventivo, versione,
metodo e versione del carrello, apre ricevuta ed elenco e verifica la rimozione
delle sole chiavi della prova. La deduplicazione sul server resta da verificare.

### Interruzione prima della risposta

Oltre al riavvio dopo l’errore, è stato terminato il processo di prova mentre
la risposta era ancora sospesa. Per riprodurre questo caso partire da un
dispositivo dedicato senza il pacchetto Client e da un identificatore nuovo.
Usare `flutter build apk --debug` o `flutter build ios --simulator --debug`
con `--target=integration_test/customer_purchase_route_test.dart`,
`--dart-define=CMC_CHECKOUT_RUN_ID=$run` e
`--dart-define=CMC_CHECKOUT_INTERRUPT=true`. Installare e avviare il target.
Attendere in Application Support il file `task054.checkout.$run.inflight`
con il PID appena avviato. La fixture lo scrive dopo il salvataggio del journal
e l’accettazione sintetica, prima di consegnare la risposta.

Verificare l’identità del processo sul dispositivo selezionato. Terminare solo
quell’app con `adb shell am force-stop` o `xcrun simctl terminate`. Eseguire il
test sullo stesso dispositivo con lo stesso identificatore e senza il flag
di interruzione. Il risultato richiede una riga `recover` con il PID terminato,
un PID differente e il successo terminale del test. Il secondo processo
controlla anche che B non possa vedere l’intento di A e che il ritorno ad A
permetta la verifica. Non è stato eseguito alcun reset del dispositivo.

| Ambiente | Primo processo | Secondo processo | Esito |
|---|---|---|---|
| Android 15 API 35, emulatore, dopo risposta persa | 9395 | 9560 | PASS, due invocazioni exit 0 |
| iOS 26.1, simulatore iPhone 15 Pro Max, dopo risposta persa | 91796 | 94932 | PASS, due invocazioni exit 0 |
| Android 15, interruzione in volo | 10756 | 11064 | PASS, marker verificato, stop intenzionale e recupero exit 0 |
| iOS 26.1, interruzione in volo | 44041 | 46316 | PASS, marker verificato, stop intenzionale e recupero exit 0 |

Il primo avvio iOS standard ha dato FAIL in compilazione. Xcode 27.3 rifiuta i
target 13/14 dei Pod e del progetto. Le prove locali riuscite hanno usato
`XCODE_XCCONFIG_FILE` temporaneo con la sola impostazione
`IPHONEOS_DEPLOYMENT_TARGET[sdk=iphonesimulator*] = 15.0`.
Il progetto, la CI, i target di rilascio e le tolleranze sono invariati.
Avvisi locali su Swift Package Manager per `google_maps_flutter_ios` e
sull’accesso nativo Java di Gradle.

## Catalogo e ricerca

Emulatore Android 15, debug, stesso AVD e stessa fixture, 25 articoli (24+1),
latenza 600 ms, ricerca «café» seguita da Invio durante la prima richiesta.
Il test `registerNativeCatalogJourney` è stato eseguito separatamente a freddo
anche su una copia temporanea dei sorgenti iniziali. Sulla base falliva
l’asserzione di una singola richiesta, con due esecuzioni effettive.
I numeri sono osservazioni singole e comprendono scheduling e rendering.

| Misura | Base 6dce9033 | Client corretto |
|---|---:|---:|
| Primo prodotto utile dal tap | 1.029 ms | 1.009 ms |
| Risultato dopo inserimento | 1.351 ms | 986 ms |
| Chiamate ricerca | 2 | 1 |
| Pagine caricate incluso il ritorno | 2 | 2 |
| Spostamento al ritorno | 0 px | 0 px |

Con orologio Flutter controllato a 390×844 il primo contenuto richiede 600 ms
in entrambi i casi e la ricerca passa da 1.050 a 900 ms. Nessuna conclusione
sulla rete reale o sulle prestazioni in release. Il problema riproducibile
era la richiesta duplicata, senza perdita di posizione o caricamento integrale.

## Verifica del codice integrato

Primo batch di codice e prove del Client fino a `2eb466e7cd35efeeabc8c36b9fd8ac797aeb92ae`.
Gli altri checkpoint sono `cc68f9b` per la scelta della destinazione,
`b8a6e77` per l’avvio con sessione e `0366154` per la ricevuta con carrello offline.
Il successivo intervento R03-DC ha una verifica separata.

| Prova | Android 15 API 35 | iOS 26.1 simulato |
|---|---|---|
| `flutter test --no-pub -r expanded integration_test/customer_purchase_route_test.dart -d <device>` | PASS 15/15, exit 0 | PASS 15/15, exit 0 con il target locale indicato |
| Nove scenari dal router, compresi doppio tap, errore carrello, timeout, scadenze e cambio account | PASS | PASS |
| Catalogo lento, aggiornamento manuale, sottoscrizione e ripresa della consegna | PASS | PASS |
| Timeout dopo il salvataggio di B e riprova del ritiro offline | PASS | PASS |

Le prove usano il metodo di pagamento previsto alla consegna o al ritiro.
Non è stato tentato un addebito. Nessuna coordinata o ETA è derivata dal
Client. La sospensione e la ripresa nel test tracking sono eventi del binding
Flutter, separate dall’interruzione del processo dell’app del test checkout.
Il simulatore iPhone 15 Pro Max è stato riportato allo stato spento. Terminata
la sola istanza in sola lettura avviata per Android. Nessun dispositivo azzerato.

## Matrice dei controlli del primo batch

| Criterio e prova | Comando o riscontro | Risultato circoscritto |
|---|---|---|
| CA-01 / T-01 | `git fetch origin`, `git worktree list`, `gh pr list`, `gh run view 50339120851`, job, step e annotazioni | PASS, exit 0. Branch main pubblico senza protezione. Le due voci locali non tracciate in `supabase/.temp/` sono preesistenti e non incluse. |
| CA-02 / T-02, CA-O1 / T-O1 | `python3 -B scripts/check-backend-compatibility.py --source-only` | PASS, exit 0, 57 RPC. Aggiornata solo l’impronta del consumer della cronologia di ricerca per la lettura delle preferenze. Contratto live NOT_RUN per configurazione incompleta. |
| CA-03 / T-03, CA-O2 / T-O2 | SQL, migrazioni e typegen Admin | NOT_RUN, mandato limitato al Client. |
| CA-04 / T-04, CA-O3–4 / T-O3–4 | `flutter test --no-pub -r expanded test/features/{cart,checkout} test/app/router/checkout_auth_callback_router_test.dart` | PASS, exit 0, 197 al checkpoint. In seguito il caso di carrello offline dopo conferma è passato insieme alle altre 10 prove di acquisto e recupero. |
| CA-04 / T-04, CA-O4 / T-O4 | `flutter test --no-pub -r expanded test/features/delivery_context test/features/checkout/customer_delivery_address_journey_test.dart` | PASS, exit 0, 63. Controllati timeout, riapertura dello store simulato, revoca e due refresh offline, errori di cache e risposta di altro owner o shop. Il riavvio a freddo dopo revoca con cancellazione del disco fallita resta NOT_RUN. |
| CA-04 / T-04 | `flutter test --no-pub -r expanded test/app/router test/features/{account/account_dialog_scope,cart/cart_screen}_test.dart` | PASS, exit 0, 33. La prima suite generale aveva due FAIL per accesso a `GoRouter.state` prima del primo match. Riletta l’URI iniziale quando la lista è vuota. Isolato SQLite in memoria nei test senza disattivare gli avvisi Drift. |
| CA-05 / T-05, CA-O5–6 / T-O5–6 | `flutter test --coverage --exclude-tags performance` | PASS, exit 0, 1.375 test su macOS, nessuno saltato. Formato 421 file invariati, analisi senza rilievi. Test negativi di sicurezza 61/61, positivi 7/7, governance 101/101, architettura 21/21. |
| CA-05 / T-05 | `CMC_TASK034_REPEAT_COUNT=5 bash scripts/test-task034-resilience-repeat.sh` e `flutter test --tags performance --concurrency=1` | PASS, exit 0, 14 casi di concorrenza per cinque esecuzioni e 11 test di prestazioni. |
| CA-05 / T-05, CA-O5 / T-O5 | `XCODE_XCCONFIG_FILE=<override-locale> bash scripts/check.sh` | PASS, exit 0. APK debug, Gradle `:app:testDebugUnitTest` con 4 test eseguiti e zero errori o skip, build debug per simulatore iOS. Avviso di deprecazione Kotlin nei plugin. Verifica locale eseguita durante il consolidamento, CI sul commit finale distinta. |
| CA-06 / T-06, CA-O6–7 / T-O6–7 | Review in sola lettura, [residui](residuals.md) e matrice R | BLOCKED per l’acceptance integrata. PR 35 già unita nella base. La pubblicazione del batch si verifica sui job associati allo SHA finale, distinto dalla base. |

Le stringhe modificate sono allineate in spagnolo, italiano, inglese e cinese
semplificato, con il file di fallback previsto dal progetto. I confronti golden
e le prove compatte al 200% conservano i riferimenti e le tolleranze esistenti.
Per i controlli hosted usare `git rev-parse origin/main` dopo il fetch e
`gh run list --commit <sha>`, quindi verificare SHA, job, step e annotazioni.
Gli esiti hosted del nuovo SHA al momento del commit documentale sono NOT_RUN. Le ricevute
successive sono nei [controlli del Client](https://github.com/XNIW/ClientMerchandiseControl/actions/workflows/ci.yml?query=branch%3Amain).
