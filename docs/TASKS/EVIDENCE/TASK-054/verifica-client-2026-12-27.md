# TASK-054 — Verifica del Client, 27 dicembre 2026

**Rilascio BLOCKED.** Base `9eb302c4afc6434d282da94d71032990463a5567`.
Candidato degli acquisti `c63ee4c7e0a8bd22d0ce1fd77eba030642a3d034`.
Admin in sola lettura `9f5deeed79df18a766f05affd56a7709e158cd64`.
Il vincolo della PR 29 è storico. Il mandato del 27 dicembre autorizza i cicli
FIX e REVIEW, il push ordinario su main e la verifica GitHub. Nessun deploy.

## Che cosa cambia per chi acquista

- `94ef784`, `97570c6` e `4e609b2`. Su TEST lo SHA del contenuto
  corrispondeva alla variante detail. Con card e thumb la foto non appariva.
  L'app usa la variante verificabile con cache e decodifica limitata.
  Nel primo percorso autenticato su stack locale, «Café» restituiva dal server
  «cafe». Il controllo scartava una risposta valida. Ora confronta la chiave
  normalizzata, mantenendo il rifiuto delle risposte estranee.
- `db9e1da`, `688fd8c` e `376b4d7`. Un ACK perso al login poteva
  trasferire le righe ad altri account. Il journal SQLite conserva proprietario,
  negozio, versione e chiave. Il recupero rilegge il carrello attuale. Una riga
  rifiutata con 99 unità consentiva di aggiungerne 98 premendo meno.
  Ora si può rimuoverla o riaggiungerla dal catalogo. Il primo accesso offline
  conserva le righe sul dispositivo e invita a riprovare. All'uscita dall'errore
  il test misura un solo merge. Allineati es-CL, it, en e cinese semplificato.
- `9262a21`, `6543cf8`, `d0e730e`, `23278a2` e `688fd8c`. Carrello vuoto,
  rientro e cambio negozio non inviano automaticamente un altro ordine.
  «Verificar mi pedido» recupera lo stesso tentativo. Un ID noto viene riletto.
  Dopo un replay idempotente l'ID viene salvato prima della lettura autorevole.
  Nessun avviso di preventivo scaduto mentre si attende. Un conflitto definitivo
  porta a Ordini e blocca altri invii nel controller corrente. Dopo
  il riavvio il journal richiede di nuovo una verifica esplicita con la
  stessa chiave. La sessione resta valida cambiando negozio.
- `20818c6`. L'indicazione visiva e accessibile «Repartidor en vivo» richiede
  consegna in corso e posizione fresca. Anche senza eventi il timer toglie
  l'indicazione e il marker. Il cliente conserva stato, cronologia e azione.
- `4906dd6`. Due processi con store nativo verificano la revoca anche quando
  la rimozione dalla cache fallisce. La conferma server è necessaria nella
  nuova sessione. Nella stessa sessione offline si conserva il dato confermato.

## CA-01–03 / T-01–03 e CA-O1–2 / T-O1–2

`git fetch origin`, `git worktree list`, `gh pr list` e controllo job per SHA.
Sette worktree preservati. I due file preesistenti di `supabase/.temp/` non
sono parte dei commit. Nessuna PR aperta alla partenza.

`python3 -B scripts/check-backend-compatibility.py --source-only` PASS 57 RPC.
Alle 55 storiche si aggiungono `customer_address_create_v3` e
`customer_address_create_reconcile_v3`. Verificati typegen, migrazioni,
firme, grants e definizioni rispetto al riferimento `f16c5f4f`. Nessun
aggiornamento delle impronte necessario. `--emit-sql` sullo stack effimero
e `--snapshot` PASS 57 RPC. Con 217 migrazioni di Admin, 24 file pgTAP
transazionali, 1078 asserzioni superate in `storefront*.sql`,
`customer_address_create_intent_v3.sql` e `client_commerce_journey_v1.sql`.
Nessuna migrazione su ambiente condiviso.

TEST guest usa la copia ignorata `config/app_config.task054.local.json` in
modalità 0600. Staging, slug sintetico verificato, Google disattivato e
callback `https://clientmerchandisecontrol.invalid/auth-callback/`.
Il guest non può autenticarsi. Sono presenti 207 voci nel registro di TEST,
senza 4 delle 17 attese dal controllo, `20260823023037`, `20260823150000`,
`20260928200000`, `20261008151018`. Il registro da solo non prova quali
funzioni siano installate. `--connection-only` exit 2, connessione
readonly BLOCKED, schema e `--live` NOT_RUN. Richiesta al responsabile
database la credenziale readonly per il servizio locale approvato. Ripetere
dalla radice con CA e PGSERVICEFILE locali, ricevuta in directory privata.

```sh
export CMC_BACKEND_PGSERVICE=cmc_task054_test_readonly
export PGSERVICEFILE="$HOME/.codex/outputs/task054-completion-20261008/pg_service.test.conf"
export PGSSLROOTCERT="$HOME/.codex/outputs/task054-activation-20261008/access/certs/supabase-ca-2021.crt"
dir=$(mktemp -d)
config=config/app_config.task054.local.json
python3 -B scripts/check-backend-compatibility.py --connection-only --app-config "$config" &&
python3 -B scripts/check-backend-compatibility.py --live --app-config "$config" --receipt "$dir/compat.json"
```

## CA-04 / T-04 e CA-O3–4 / T-O3–4 — Acquisto e arresto del processo

`integration_test/customer_order_server_test.dart` e `scripts/ordine_locale/`.
Android API 35 arm64 e iPhone 15 Pro Max simulato iOS 26.1. Solo debug locale
su loopback, GoTrue con password sintetica, readiness di prova, repository e
RPC reali. Home → catalogo → Café → dettaglio → carrello → due unità →
checkout → pagamento → conferma → elenco → dettaglio. Sessione nel supporto
sicuro della piattaforma e draft del Client. Ogni caso ha due clienti e
due negozi nuovi. Controllo host con PostgreSQL indipendente dalla UI.

| Caso su ciascuna piattaforma | Alias iOS / Android | Esito osservato |
|---|---|---|
| Doppio tap | 4 / 10 | PASS, una chiamata, una ricevuta. Stessa chiave e metodo diverso restituiscono `idempotency_conflict`. |
| Interruzione prima dell'invio | 3 / 9 | PASS, zero ordini prima della trasmissione. Primo commit solo alla riprova esplicita. |
| Timeout dopo il commit | 2 / 7 | PASS, risposta riuscita trattenuta e verificata prima del timeout, poi replay idempotente e lettura per ID. |
| Arresto ritiro | 5 / 6 | PASS, arresto entro 875 / 1039 ms. Offline, accesso B e ritorno ad A, negozio T e ritorno a S prima del gesto. |
| Arresto contrassegno | 1 / 8 | PASS, arresto entro 1102 / 794 ms. Ripresa offline e poi online. Verificati anche indirizzo, zona e slot. |

Sui casi di arresto il primo processo non riceve la risposta. Il limite
superiore misurato comprende il tempo dal primo invoke fino alla scrittura
del commit più il tempo host da prima del rilascio della richiesta fino alla
terminazione verificata. Il secondo PID deve essere diverso. Un invio extra
lascia una traccia persistente che invalida la prova. Prima del gesto
esplicito il nuovo processo non invia. L'interfaccia offline espone
«Verificar mi pedido». Il replay di `customer_order_create_v2` mantiene
chiave, preventivo, versione attesa e metodo. Il draft deve conservare
anche la versione carrello. Verificati `idempotent=true` e stesso ID.

| Fase per singolo ordine | Ordini / righe | Quote / hold consumati | Uso slot | Conferma / outbox | Pagamento / tentativo / payment_due | pos_sales |
|---|---|---|---|---|---|---|
| Prima del percorso | 0 / 0 | 0 / 0 | 0 | 0 / 0 | 0 / 0 / 0 | 0 |
| Prima di trasmettere | 0 / 0 | 0 / 0 | 1 | 0 / 0 | 0 / 0 / 0 | 0 |
| Commit | 1 / 1 | 1 / 1 | 1 | 1 / 1 | 1 / 1 / 1 | 0 |
| Offline dopo arresto, dove applicabile | 1 / 1 | 1 / 1 | 1 | 1 / 1 | 1 / 1 / 1 | 0 |
| Dopo verifica e replay, dove applicabile | 1 / 1 | 1 / 1 | 1 | 1 / 1 | 1 / 1 / 1 | 0 |

Il preventivo occupa già lo slot. Prezzo 1.990 CLP × 2, totale 3.980 CLP
al ritiro e 6.970 CLP con consegna a 2.990 CLP. Pagamento
`due_at_fulfillment`. Verifiche indipendenti di ID, codice, stato e importi
su `customer_order_read_v2`, `customer_order_list_v1`,
`customer_order_detail_v1` e `admin_customer_orders_read_v1` con ruolo
sintetico. B e T non vedono l'ordine. Il passaggio POS è coperto separatamente
dalle 40 asserzioni SQL transazionali, senza vendita operativa.

I dieci ordini sopra sono il campione finale riletto anche dopo le prove di
conflitto. Lo stack ha contenuto in tutto 46 ordini incluse prove preliminari
ed esecuzioni escluse, 46 tentativi, zero vendite e zero hold attivi alla
chiusura. Esclusi, fra gli altri, timeout infrastrutturali e una prova iOS
fallita al termine per attivazione tardiva della semantica. Il target ora
attende il primo frame iOS prima della misura e pubblica il risultato solo
dopo il teardown. Revocate 104 identità di prova con HTTP 204, zero sessioni
residue. Verificata due volte l'assenza di app, reverse e risorse Docker
proprie dopo la pulizia. Gli audit append-only sono rimasti intatti fino alla
rimozione dell'intero stack effimero. Nessuna scrittura su TEST condiviso.

### Ripetizione sul Mac di qualifica

La ricevuta sanitizzata e il bootstrap Docker specifico del Mac sono in
`build/task054/ordine-locale-27/`, ignorato. Occorrono Docker locale,
CLI Supabase 2.109.0, checkout Admin pulito allo SHA indicato, Python con
requests, dispositivi dedicati avviati e senza Client. Usare un AVD privato
`CMC054R` oppure un simulatore privato `CMC054-*`. Impostare solo il relativo
`CMC_ANDROID_SERIAL` o `CMC_SIM_ID`. Con Xcode 27.3 per la sola build
simulatore impostare `XCODE_XCCONFIG_FILE` sul file locale `sim.xcconfig`.
Il comando seguente usa una nuova directory privata, un namespace per
caso e il solo gateway 127.0.0.1 sulla porta 58371.

```sh
export CMC_RUN_DIR="$(mktemp -d)"
op="$PWD/build/task054/ordine-locale-27/ordine.sh"
"$op" prepare
"$op" build android
"$op" case cut android
"$op" stop
```

La modalità `case` esegue `seed`, `recover`, `verify` e due `cleanup`.
Si possono usare le stesse fasi separatamente con il namespace di seed.
Casi `cut`, `delivery`, `before`, `timeout`, `double`. Piattaforme
`android` e `ios`. Ogni installazione appartiene alla sola prova. Eseguire
cleanup prima dello stop. Eliminare i manifest privati dopo il controllo
dei conteggi. Il bootstrap non accetta un endpoint remoto. Per qualificare
TEST serve un nuovo percorso autorizzato con PKCE, lettura conteggi
indipendente e pulizia tracciata secondo il [protocollo R](acceptance-revision.md).

## CA-04–06 / T-04–06 e CA-O3–7 / T-O3–7 — Matrice R

A e I indicano emulatore Android e simulatore iOS. I risultati parziali
identificano la superficie verificata. La colonna R applica l'intera
[acceptance](acceptance-revision.md), incluse le precondizioni di TEST.
Le prove host provengono dai test Flutter Client. SQL indica lo stack
locale Admin. Per le righe bloccate manca almeno l'asserzione indicata.

| Caso | Prova effettiva | R | Prima verifica da completare e responsabile |
|---|---|---|---|
| R01 | PASS guest TEST A/I per readiness, prodotti in evidenza e catalogo. FAIL Home con offerta obbligatoria. | FAIL | Admin deve rendere disponibile un'offerta sintetica attiva e il DBA deve confermare le 57 RPC live. |
| R02 | PASS host e A/I per callback, annullamento e ripristino sintetico. | BLOCKED | Identity deve associare il dominio HTTPS verificato, PKCE e identità A/B a entrambi i binding. |
| R03 | PASS due processi A/I con revoca simulata e purge fallito. Cambio A/B/A su server locale. | BLOCKED | Identity deve revocare la sessione TEST in volo e ripetere a freddo. |
| R04 | PASS host CRUD, default, conflitto e SQL profili/indirizzi e intent v3. | BLOCKED | QA deve confrontare indirizzo e default di A dopo rientro TEST. |
| R05 | PASS host ricerca, resolve, pin e risposte tardive. | BLOCKED | Team geocoding deve fornire un endpoint TEST per ricerca e reverse con quota autorizzata. |
| R06 | PASS scelta ritiro e protezione dopo timeout sulla UI A/I. Contesto salvato da RPC locale. | BLOCKED | QA deve cambiare contesto in due sessioni TEST e verificare la versione. |
| R07 | PASS SQL e A/I per costo, zona e slot sul server locale. In TEST 0 punti, 0 zone e 0 slot. | BLOCKED | Admin deve predisporre punto, zona e slot disponibili. |
| R08 | PASS host journal per account e negozio, retry ACK perso, rifiuto e primo login offline. | BLOCKED | QA deve unire il guest con A e ripetere con B dopo riavvio su TEST. |
| R09 | PASS host quantità rapide, ultima riga, prezzo variato, disponibilità e SQL carrello. | BLOCKED | Admin deve cambiare prezzo e disponibilità fra carrello e preventivo TEST. |
| R10 | PASS A/I locale con pagamento al ritiro e singolo consumo. | BLOCKED | QA deve ripetere con A e negozio S autorizzati in TEST e conteggi DBA. |
| R11 | PASS A/I locale in contrassegno con snapshot indirizzo e zona. | BLOCKED | QA deve modificare l'indirizzo dopo la conferma in TEST e confrontare lo snapshot. |
| R12 | PASS locale su ultima unità, due owner concorrenti, un solo successo, rilascio ripetuto e scadenza 1/0. Tre hold, tre avvisi, deduplica 1/0, zero attivi. | BLOCKED | Admin e QA devono verificare i worker effettivi e due Client su TEST. |
| R13 | PASS UI, RPC, lettura Admin e conteggi locali. | BLOCKED | DBA e QA devono ripetere perdita post-commit e conflitto in TEST con osservazione indipendente. |
| R14 | PASS A/I su due PID, offline e replay locale, ID noto coperto anche su host. | BLOCKED | Identity e QA devono ripetere riavvio, scadenza e revoca con PKCE TEST. |
| R15 | PASS pagamento alla consegna e al ritiro, online indisponibile, 37 asserzioni SQL pagamenti. | BLOCKED | Admin deve fornire le opzioni effettive e lo stato server in TEST. |
| R16 | PASS A/I su lista/dettaglio locale e fixture join, resume, evento vecchio e aggiornamento manuale. SQL cronologia e cancellazione. | BLOCKED | Operatore TEST deve cambiare stato durante la sottoscrizione reale e verificare annullamento unico. |
| R17 | PASS host su freschezza, timer, fine ordine, cache e semantica al 200%. PASS A/I testuale. | BLOCKED | Maps e fulfillment devono fornire chiavi TEST ristrette, flag e ordine assegnato con eventi su `storefront_order_tracking_v1`. |
| R18 | PASS inbox locale con due pagine da una voce, badge 2/1/0, filtri, negazione B/T e zero invii. | BLOCKED | QA deve aprire in TEST la destinazione di una notifica reale del proprietario. |
| R19 | PASS host e A/I consenso, rotazione simulata e controllo proprietario, 58 asserzioni SQL device. | BLOCKED | Team mobile deve associare provider e token TEST al device dedicato. |
| R20 | PASS host e SQL per anteprima prezzo, riga ritirata, conferma parziale e replay. | BLOCKED | Admin deve variare il catalogo dopo un ordine A in TEST e osservare il riordino. |
| R21 | PASS host e SQL per righe idonee, ticket privato, limiti e RBAC. | BLOCKED | Supporto TEST deve aprire l'evidence privata e verificare il diniego cross-shop. |
| R22 | PASS host e SQL acquisto verificato, moderazione con audit, aggregato pubblico. | BLOCKED | Moderatore TEST deve pubblicare e rileggere una recensione di A e verificare il diniego a B. |
| R23 | PASS host per ricerca, debounce, cache, categorie e link. PASS catalogo guest TEST A/I. | BLOCKED | QA deve ripetere con catalogo TEST voluminoso e link dal sistema. |
| R24 | PASS SQL proiezione, autorizzazioni e immagini. PASS lettura pubblica A/I della stessa fixture TEST. | BLOCKED | Operatori Android/iOS e Admin devono produrre due serie distinte di creazione, aggiornamento immagine e ritiro. |
| R25 | PASS host e A/I su contesto revocato, cold start e riprova. | BLOCKED | QA deve combinare rete, revoca e cambio utenza su TEST. |
| R26 | PASS host GPS negato o impreciso, ingresso manuale e fallback con throttling. | BLOCKED | QA deve esercitare i permessi OS e il provider 429 sul dispositivo. |
| R27 | NOT_RUN pagamento online. Il parser accetta solo `onlineConfiguration=not_configured`. | BLOCKED | Pagamenti deve approvare contratto sandbox, annullamento, ritorno e webhook idempotente con esito server. |
| R28 | NOT_RUN consegna push. `customerPushTokenProvider` resta non configurato, inbox verificata separatamente. | BLOCKED | Mobile deve predisporre APNs/FCM TEST, binding, consenso e device per cold/warm, rotazione e logout. |
| R29 | PASS controlli sorgente. NOT_RUN installazione da canale firmato. | BLOCKED | Release deve fornire identità, profili, entitlement e canale interno già autorizzati dopo i gate. |
| R30 | PASS smoke shell A/I, guest e golden macOS. FAIL build simulator standard locale su Xcode 27.3 per deployment target dei pod. | BLOCKED | Release deve verificare la toolchain standard e QA deve usare tastiera, VoiceOver e TalkBack fisici. |

## CI della base e correzione

[CI della base](https://github.com/XNIW/ClientMerchandiseControl/actions/runs/52022343282)
5/7. Primo artifact Android 17941068920, 93 test e quattro frame OS eseguiti,
archivio troncato a 152.576 byte, ADB exit 255 e riattestazione impossibile
offline. Secondo artifact 17943415007, 62 PNG, probe della tastiera exit 255,
ACK fallito e servizio VM disconnesso. Processo e APK risultavano ancora
quelli previsti. Nessuna prova conclusiva di OOM. In `1039f99` il recupero
del trasporto offline rispetta la scadenza esistente. Dispositivo, APK, PID,
UID e archivio completo restano obbligatori. Un probe fallito o un ACK
mancante impediscono il successo. Nessuna modifica delle soglie pixel.

`python3 -B scripts/test-task054-android-runner.py` PASS 44, compresi
trasferimento troncato e identità cambiata. `dart scripts/test-task054-os-sync.dart`
PASS 15. Il journal iOS è stato cancellato senza runner assegnato in entrambi
i tentativi della base. Anche [guest](https://github.com/XNIW/ClientMerchandiseControl/actions/runs/52022342835)
ha Android PASS e iOS senza step in tre tentativi. Nessuna di queste
cancellazioni è una prova del recupero checkout. I risultati del push finale
sono conservati fuori Git in `build/task054/<sha8>/esito-ci.md`.

## Misure native e regressioni

`flutter test --no-pub -r expanded integration_test/customer_purchase_route_test.dart -d <device>`
include la ricerca, l'acquisto su fixture, gli stati incerti, la selezione
di consegna e il recupero del feed all'iscrizione e al foreground.
Per R23 il dataset sintetico offre 2.400 prodotti, ritardo 600 ms, pagine
keyset da 24. Il test raggiunge il prodotto 97, lo apre e torna indietro.

Prima di `84e90df`, il rimbalzo iOS poteva anticipare un'altra chiamata
prima di misurare il fondo aggiornato. In 3 prove su 3 si arrivava a
3 richieste dopo il primo gesto con più di 11.000 pixel ancora disponibili.
Dopo il fix, il controllo usa il layout completato e ignora le misure di
uno stato già sostituito. Le 46 prove host catalogo sono passate.

| Primo prodotto in ms, tre ripetizioni | Prima | Dopo | Pagine e posizione dopo il fix |
|---|---|---|---|
| iPhone 15 Pro Max, sola prova catalogo | 861 / 728 / 723 | 866 / 711 / 685 | 5 richieste distinte, 120 righe, scarto 0 |
| AVD API 35, suite acquisto | 723 / 713 / 697 | 748 / 736 / 698 | 5 richieste distinte, 120 righe, scarto 0 |

La suite completa iOS dopo il fix ha misurato anche 688 / 683 / 685 ms.
Il tempo varia con il carico della macchina, senza soglia di miglioramento.
La ricerca durante il caricamento effettua una sola richiesta. I risultati
misurano il rendering debug e la latenza sintetica.

Per gli smoke pubblici usare `flutter test -d <device> --no-pub --dart-define-from-file=config/app_config.task054.local.json integration_test/<target>_test.dart`.
Target `backend_readiness_smoke`, `storefront_featured_live_smoke`,
`storefront_catalog_live_smoke` e `customer_checkout_live_smoke` PASS
su A e I, con lettura opzioni rispettivamente in 666 e 1.256 ms.
`storefront_home_live_smoke` FAIL per zero offerte, mantenuta l'asserzione.
Per R03 usare `integration_test/delivery_context_restart_test.dart` due volte
con `--no-uninstall`, stesso `--dart-define=CMC_DELIVERY_RUN_ID=<32 hex>`
e `--dart-define=CMC_DELIVERY_PHASE=seed` poi `recover`. PASS A e I.

Esiti PASS con exit 0 per `flutter analyze --no-pub`, i 214 test
`flutter test --no-pub test/features/cart test/features/checkout --exclude-tags performance`,
le due prove `flutter test --plain-name golden test/features/checkout/presentation/checkout_screen_test.dart test/features/orders/presentation/customer_orders_screen_test.dart`
e le suite Python `test-guest-cart-process-restart`, `test-task054-ios-readiness`,
`test-task054-ios-descriptor-observation`, `test-task054-ios-descriptor-launchd`,
`test-task054-visual-prebuilt`, `test-task054-android-startup-diagnostics`
e `test-ios-shell-smoke-file` (102 casi). Le prove iOS locali richiedono
`IPHONEOS_DEPLOYMENT_TARGET[sdk=iphonesimulator*] = 15.0` nel solo xcconfig
temporaneo. Il minimo di progetto resta 14.0. Xcode segnala anche il plugin
Maps ancora su CocoaPods.


## Verifiche supplementari del candidato

Le 22 prove di `customer_purchase_route_test.dart` sono passate su entrambe
le piattaforme. Eseguiti su A e I anche i sei casi di `auth_callback_flow`,
`customer_reservation_hold_flow`, `customer_delivery_tracking_flow`,
`customer_device_flow` e `app_guest_flow` in un target locale aggregato.
Exit 0. I servizi sono simulati. Lo smoke guest cercava un testo sostituito.
Da `76e0254` verifica etichetta e destinazione nella stessa scheda, area
toccabile, azione semantica, scorrimento e ritorno dal catalogo.

Su iOS la prova nativa del carrello ha rilevato un handle di semantica
creato fra avvio e teardown. `823ed1c` attende il primo frame prima della
misura. Due ripetizioni complete con PID differenti, lettura nella UI
e cleanup PASS. Separatamente, journal indirizzi iOS su Keychain,
lettura da secondo processo e cleanup PASS. Nessuna di queste prove
sostituisce il test con processo interrotto dopo la creazione dell'ordine.

Su Android API 35 `bash scripts/test-task054-visual.sh --device <avd>`
con driver Flutter e cattura OS, revisione `84e90df`, exit 0. Passati
93 casi, verificati i 137 PNG Flutter e le 4 catture OS, SHA-256 e revisione.
I quattro probe di tastiera sono positivi. L'accettazione fisica resta
NOT_RUN. Il trasferimento completo tramite ADB del runner Linux è un
gate GitHub separato.

La prima esecuzione di `bash scripts/check.sh` ha registrato 1.403 test
Flutter riusciti e due errori. `0d279a6` ripristina il fallback spagnolo di
`zh`, mantenendo il cinese in `zh_Hans`. `1153c74` isola la dipendenza di
consegna nel test degli allegati durante il cambio negozio. La ripetizione
mirata ha superato 12 casi. I controlli delle firme richiedono gli
artifact release. Il primo tentativo locale Android senza AAB/APK ha
rifiutato l'input e non ha eseguito il test della firma v2.

Sull'AVD locale dedicato, `guest_cart_native_restart_test.dart` e
`address_creation_journal_native_test.dart` eseguiti con due build debug
separate. Per ciascuna installazione, scrittura, force-stop e lettura da
un PID diverso, con validazione delle ricevute tramite gli stessi controlli
Python della CI. Ripristino del carrello in UI, lettura journal, cleanup e
rimozione delle app PASS, exit 0. Backend NOT_RUN per entrambi.

Review finale indipendente sul diff `9eb302c4..76e0254` APPROVED per il
codice senza ulteriori P0/P1/P2 rilevati. Review integrata BLOCKED.


A `76e0254`, `flutter test --no-pub integration_test/app_shell_smoke_test.dart -d <device>`
PASS sia su emulatore sia su simulatore. Verificati tap, orientamento,
stato selezionato e semantica dei tab, senza backend. Anche
`python3 -B scripts/test-address-journal-native-file.py` PASS 59.

La nuova esecuzione del gate su Mac ha superato 361 test Python, 15
regressioni di sincronizzazione OS, 61 fixture security negative e 7
positive, 101 controlli di governance e 21 fixture architetturali negative.
Validatori sorgente Android e iOS per candidati unsigned superati. Dart
format su 427 file, analisi senza rilievi. Flutter con coverage 1.405 test,
5 ripetizioni da 14 casi concorrenti e 11 test performance, nessuno skip
nelle tre suite locali. La verifica live richiede il servizio readonly
indicato sopra e resta fuori da questo comando locale.

`bash scripts/check.sh` ripetuto fino alla fine, exit 0. Inclusi APK
debug, `:app:testDebugUnitTest` con 4 test, zero errori e zero skip,
e build debug iOS simulatore con il solo override locale sopra indicato.
Lockfile e localizzazioni generate invariati dopo il gate.

## Ripresa del trasporto Android dopo il primo push

Nella [CI di 5794dbc1](https://github.com/XNIW/ClientMerchandiseControl/actions/runs/52040466613)
il job Android 160907741290 ha completato le 93 prove Flutter e i quattro
ACK OS. Nell'artifact 17948282910 il TAR si ferma a 46.592 byte, exit 255.
Dopo lo stato offline, il seriale non era attestabile. L'emulatore era
attivo e il runner ha rifiutato il risultato. Il [workflow guest](https://github.com/XNIW/ClientMerchandiseControl/actions/runs/52040477614)
ha superato entrambi i job. Verificati anche i due journal indirizzi con
ricevute per processo e cleanup. Il primo push non costituisce un PASS CI.

`ef1fe0c` prepara il TAR in una directory 0700 dell'AVD usa e getta.
La shell restituisce esito, dimensione e digest. Il download binario usa
`adb pull -Z`. Dopo il controllo del TAR si verificano nuovamente AVD,
PID, UID e APK. Restano il limite condiviso di 25 secondi, un solo
recupero dopo un trasferimento certamente parziale, i digest di ciascun
PNG e i controlli OS. La rimozione dell'AVD elimina gli spool privati.

Prova su AVD dedicato API 35 arm64, APK di `5794dbc1` e nuovo trasporto.
Eseguiti build, driver con spool, controllo di fine test e trasferimento
tramite i metodi del runner con lifecycle locale. PASS 93 casi, 137 PNG
e 4 OS. Primo archivio completo di 17.977.344 byte. In una seconda raccolta
sullo stesso processo il solo host di prova ha tagliato il primo download
a 46.592 byte e iniettato exit 255. Rifiutato il parziale, riattestato il
processo e scaricato un TAR nuovo, con 137/137 PNG identici. Rimozione app
e AVD verificata. La perdita del collegamento in questa ripetizione è
simulata. La CI Linux x86_64 è la verifica separata del trasporto hosted.

PASS `python3 -B scripts/test-task054-android-runner.py` 46 test,
`dart scripts/test-task054-os-sync.dart` 15, prove prebuilt e avvio 9+11.
La prima ripetizione di check.sh ha rilevato una fixture non aggiornata in
`test-address-journal-android.py`. Corretto il modello di trasporto,
ripetuti tutti i 13 test con exit 0. Review indipendente e re-review dei
tre script APPROVED. Il rilascio rimane BLOCKED.

La CI di `5794dbc1` ha chiuso con 6 job su 7 riusciti. Build standard,
smoke, due golden, 137+4 immagini e 89 fixture release iOS superati.
Il job Quality Linux ha superato 1.404 test con lo skip dichiarato del
golden tracking, più 11 test performance. Nessuno step saltato nei due
workflow. Le prove macOS includono il confronto pixel escluso su Linux.

Su `ef1fe0c` ripetuto `bash scripts/check.sh` fino a exit 0. Superati
363 test Python, 1.405 test Flutter senza skip, cinque cicli di 14 casi
concorrenti, 11 test performance, APK debug, test Gradle e build debug
simulatore con l'override locale. Il diff successivo riguarda solo i
registri. I risultati hosted definitivi sono nella ricevuta locale per SHA.
