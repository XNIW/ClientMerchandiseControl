# Verifiche TASK-054

## Verifica del 26 dicembre 2026

[Comandi, ambito e risultati dei percorsi cliente](verifica-client-2026-12-26.md).
Le prove native distinguono la ricostruzione dei provider dal riavvio del processo.

## CI eb0 e fix QUALITY-RR-01 — snapshot prima della nuova PRhead

[Capsula terminale eb0](next-integration/client-cart-tracking-ci-eb0dc221.json):
CI38320490620,4SUCCESS/3FAIL e16 annotation ispezionate. Quality1241/1FAIL/1SKIP,
format409/0 e analyze0; performance NOT_RUN dopo il FAIL. Android journal/restart
e corpus93body/driver/137Flutter+4OS PASS; release unsigned Android12/iOS89 PASS.
Visual iOS prepare124/cleanup1 FAIL,0PNG e quiescenza non provata; journal iOS
ready/app avviata/PID23663 ma publisher seed SDK FAIL, recover NOT_RUN, cleanup
process/log/owner PASS separati. Nessun trasferimento dai tentativi storici.
[Fix e associazione hosted](next-integration/client-cart-tracking-quality-fix-host.json):
ec40596+formatter21a,497PASS/1SKIP/analyze0,14test governance compresi; review
distinta source/focused. CA-05/T-05 resta da qualificare con Quality canonico sul
nuovo head PR; i successivi Checks saranno letti con SHA e ricevuta propri.

## Addendum carrello e tracking — checkpoint12ottobre

Il [dossier corrente](CLIENT_TASK054_CART_TRACKING_ADDENDUM.md) e il
[ledger37run](next-integration/client-cart-tracking-host-run-ledger.json) governano
questo delta. Le sezioni sotto mantengono fonte/data/esito storici.

| CA / test | Comando e revisione | Risultato / limite |
|---|---|---|
| CA-05/T-05 Quality | CI38309453984/app07649: format409/0, analyze0, coverage1242/1SKIP, performance11 | PASS/exit0 host, nessuna acceptance TEST |
| Add/outcome e journal checkout | focused38308535239/695+preparation076,483PASS/1SKIP; RED/GREEN immutabili | PASS host/source distinta; R13/R14 autenticati NOT_RUN |
| Guest restart Android | GCR38309453440/07649,4152→4363,stessoAPK/UID | PASS storage/UI/cleanup, due processi reali |
| Journal indirizzi Android | CI38309453984/07649,file terminale,4289→4396 | PASS native storage/restart/cleanup; ordine journal distinto |
| iOS visual | CI38309453984/07649,93body+driver,2golden,1smoke | PASS esecuzione; FAIL corpus133/137,4OS separati; fix fixture153+formatterec ripristina137Android; nuovo iOS1fb probe124/BLOCKED |
| Android visual | 4b/38316402128,93body+driver,137Flutter+4OS,prebuilt/installhashidentici | PASS/exit0 ecleanup; vecchi076connect/153sdkZIP FAIL preservati |
| GCR/readiness iOS | inventory124,environmentmismatch2 e descriptor diagnostico7a85 storici | PASS native guest v2; v1hosttrueFAIL124/dyld preservato; v2 4b/38315958950:19700→21193/14checks/ownercleanupPASS |
| Pixel tracking4locale×2tema×200% | 16frame host originali revisionati, fonte16f | PASS scoped; 18frame native076 QA parziale, matrice native/AT/Google BLOCKED |
| Release Android/iOS | CI38309453984/07649 unsigned,12signature/89validatorfixture | PASS unsigned; signing/distribuzione NOT_RUN |
| R17 reale e funzionalità avanzate | metadata RPC/feed+RLSflags, ricerca configurazioni bounded e proposta owner | BLOCKED Google/ordine/producer; route/ETA/background NOT_RUN |


## Provenance

Client base `493c2c9bc73c2788e97d4141a4fe01216dc8a39a`, candidato sul branch
`codex/client-functional-audit`; Admin SQL `fe4907adc51ff842720e1c7eb36aa05e0fa53cb8`.
Gli hash del revision set e le ricevute Git/CI finali sono nel README di evidence.
Ambiente host: Mac Apple M3 Max arm64, macOS 27.0 build26A428, Flutter 3.44.8
`058e0af2c2`, Dart 3.12.2. Test flutter_test/debug, dataset sintetici versionati;
benchmark host senza rete business. I risultati non sono misure release su telefono.

Log completi fuori Git, anche conservati in `~/.codex/outputs/client-functional-audit/evidence/`; nessuna credenziale o dato
cliente in evidence. Exit0 TAP è accettato soltanto dopo conteggio e assenza `not ok`.

## Registro locale

| Verifica / comando | Atteso | Osservato | Esito / exit |
|---|---|---|---|
| `scripts/check.sh` con Flutter `--no-version-check` | gate completi | source contract, security, governance, architecture, localizzazione, metadata e release source PASS; primo analyze segnala2 braces, corrette | FAIL / 1 iniziale, non presentato come gate completo PASS |
| `dart format --output=none --set-exit-if-changed .` | zero differenze | 344 file,0 cambiamenti dopo formatter | PASS / 0 |
| `flutter --no-version-check analyze --no-pub` finale | zero issues | No issues found | PASS / 0 |
| `flutter test --coverage --exclude-tags performance` | tutta la suite | 843 PASS,2 golden FAIL sul candidato6353c9b:6 px checkout e18 px tracking su macOS 27 | FAIL / 1; golden non aggiornati |
| due test `--name golden` con tutti i sorgenti runtime ripristinati temporaneamente da HEAD base, poi restituiti al candidato | distinguere regressione | stessi2 fallimenti, stessi conteggi pixel | FAIL / 1 baseline; limite locale confermato |
| suite funzionale `--no-pub --coverage --exclude-tags performance --name '^(?!golden)'` | comportamento non visuale |840/840 PASS prima dell'ultima regressione purge-cache | PASS / 0, non sostituisce golden |
| delivery_context + customer_notifications + after_sales sul candidato finale | race, revoca, dispose, errori repository |39/39 PASS; include purge cache fallito con errore autorizzazione ancora visibile | PASS / 0 |
| `CMC_TASK034_REPEAT_COUNT=5 bash scripts/test-task034-resilience-repeat.sh` | race canoniche ripetibili |5×14=70 PASS | PASS / 0 |
| `flutter test --tags performance --concurrency=1` | budget invariati |10/10 PASS prima/dopo | PASS / 0 |
| `check-backend-compatibility.py --source-only` |55 consumer allineati |55/55, runtime NOT_RUN | PASS / 0 |
| `test-backend-compatibility.py` | rifiuto drift e artifact non coerente |11 test, incluse varianti signature/grant/body/history e3 ABI mancanti/diverse/duplicate | PASS / 0 |
| `bash scripts/test-governance-release-train.sh` dopo il fix della fixture storica | fixture TASK-040 indipendente da nuovi task bloccati | 101/101 fixture PASS; prima falliva dopo il commit dello stato BLOCKED di TASK-054 | PASS / 0 locale; nuova CI da verificare |
| fixture firma Android e preflight | firma valida distinta da upload-ready | run36462598679: vecchia aspettativa FAIL, preflight reale respinge correttamente runtime config assente; fixture aggiornata conserva gli abusi e pretende rifiuto/nessuna ricevuta upload | sintassi PASS / 0; artifact locale NOT_RUN, ricevuta CI finale separata |
| gate snapshot SQL isolato |55 firme/grants/body corrispondenti |PASS scope=snapshot_only | PASS / 0, history ricostruzione non ricevuta CLI |
| gate snapshot metadata staging | rilevare incompatibilità reale |23 missing_rpc,2 missing_migration | FAIL / 1; runtime non compatibile |
| gate `--live` senza connessione autorizzata | niente falso PASS |prerequisite=CMC_BACKEND_PGSERVICE_and_artifact_config | BLOCKED / 2 |
| Admin foundation `node --test tests/foundation/client-commerce-journey-v1.test.mjs` |8 contratti/superfici |8/8 PASS | PASS / 0 |
| Admin typegen completo isolato + `npm run typecheck` |schema-wide allineato |incompatibilità nullability in più domini | FAIL / 2; P3 non chiuso |
| Admin candidate additivo commerce + `npm run typecheck` |nessun cast nuovo, tipi mancanti aggiunti |typecheck completo PASS nella copia isolata | PASS / 0; integrazione NOT_RUN |
| `git apply --check` patch Admin sul checkout canonico readonly |patch applicabile |nessun errore | PASS / 0; nessuna scrittura Admin |
| Android debug build |APK development |primo tentativo interrotto143 durante download Gradle 9.1.0; mirror ufficiale timeout28 dopo90s/3,1MiB di221MiB | BLOCKED toolchain locale, nuova CI da verificare |
| iOS simulator debug build |app compilata |Xcode 27 rifiuta target minimo14.0; build canonica exit1 | FAIL / 1 locale |
| smoke shell Android/iOS |avvio e interazione effettivi |iOS: app_shell_smoke_test PASS / 0, interazione reale; Android bloccato dal toolchain | PASS iOS diagnostico / BLOCKED Android |
| release AAB/APK/iOS unsigned |artifact e preflight distinti |eseguiti dai job CI del commit della PR; nessuna build firmata o upload | NOT_RUN locale; esito remoto nella ricevuta finale |
| fisico, signing/store upload, payment/refund/push reale |collaudo reale autorizzato |prerequisiti/mandato assenti | BLOCKED o NOT_RUN per scope, nessun PASS |

`--no-version-check` evita il git fetch automatico del SDK Flutter installato;
versione/lockfile restano invariati. Due primi pub-get sono stati interrotti sui soli
processi della run; pub-get offline con enforce-lockfile poi PASS. Nessun upgrade.
I primi test parallelizzati hanno conflitto sul build-hook sqlite; rieseguiti seriali
con `--no-pub`. I tentativi di harness falliti non sono conteggiati come PASS.

## Suite SQL isolate

Tutte usano `supabase/tests/<nome>.sql` canonico Admin con
`psql -v ON_ERROR_STOP=1 -At`, fixture sintetiche e rollback dei test.

| Suite | Assertion | Esito / exit |
|---|---:|---|
| client_commerce_journey_v1 | 55 | PASS / 0 |
| storefront_delivery_tracking_v1 | 60 | PASS / 0 |
| storefront_v1_admin_images | 43 | PASS / 0 |
| storefront_v1_admin_orders | 34 | PASS / 0 |
| storefront_v1_admin_promotions | 23 | PASS / 0 |
| storefront_v1_admin_publications | 56 | PASS / 0 |
| storefront_v1_catalog_performance | 3 | PASS / 0 |
| storefront_v1_catalog_projection | 48 | PASS / 0 |
| storefront_v1_checkout_fulfillment | 57 | PASS / 0 |
| storefront_v1_customer_cart | 98 | PASS / 0 |
| storefront_v1_customer_devices | 58 | PASS / 0 |
| storefront_v1_customer_order_history | 30 | PASS / 0 |
| storefront_v1_customer_orders | 35 | PASS / 0 |
| storefront_v1_customer_payments | 37 | PASS / 0 |
| storefront_v1_customer_profiles_addresses | 64 | PASS / 0 |
| storefront_v1_customer_timezone | 13 | PASS / 0 |
| storefront_v1_milestone4_e2e | 40 | PASS / 0 |
| storefront_v1_order_notifications | 40 | PASS / 0 |
| storefront_v1_pos_order_handoff | 40 | PASS / 0 |
| storefront_v1_public_api | 53 | PASS / 0 |
| storefront_v1_public_availability | 44 | PASS / 0 |
| storefront_v1_reservation_holds | 54 | PASS / 0 |
| storefront_v1_schema_rls | 49 | PASS / 0 |

Totale: **1.034 assertion,23 suite**. Seed e bootstrap corretti sono descritti nel
[piano backend](backend-reconciliation.md); nessun test SQL sullo staging.

## Performance prima/dopo

Baseline runtime493c2c9 ripristinata temporaneamente nei quattro file modificati:
`git diff 493c2c9 --name-only -- lib` vuoto durante la misura; harness prestazionali
invariati. Candidato runtime6353c9b ripristinato prima della seconda misura.
Questa coppia finale sostituisce le misure esplorative precedenti del worktree.
5 warm-up e30 campioni per i benchmark che riportano percentili; identici harness,
dataset e budget TASK-019/034/037. Host condiviso con altri processi di sviluppo:
variazione osservata, nessun miglioramento attribuito arbitrariamente al fix.
Valori tripli p50/p95/p99 in microsecondi, salvo dove indicato.

| Metrica/dataset | Prima | Dopo | Controllo |
|---|---:|---:|---|
| Home cache |266/417/424 |224/337/348 |1 cache read,1 live fetch fake |
| Catalogo small1000 |843/1537/8903 |871/1613/6822 |250 categorie |
| Search small1000 |1041/1487/1702 |1031/1112/1163 |SQLite locale |
| Catalogo medium10000 |614/896/959 |581/767/770 |cursore bounded |
| Search medium10000 |3283/3606/3616 |2578/3585/4673 |SQLite locale |
| Catalogo extreme25000 |696/830/866 |593/728/956 |budget canonico PASS |
| Search extreme25000 |7623/8236/8268 |5544/6784/7316 |budget canonico PASS |
| Open/write cache small, ms |774/104 |494/86 |una misura setup per run |
| Open/write medium, ms |2/298 |1/274 |una misura setup per run |
| Open/write extreme, ms |1/618 |1/610 |una misura setup per run |
| Decode image1024→480 |8738/9176/9543 |8553/8729/8850 |dimensione decode bounded |
| Tracking publication |299/507/561 |289/516/525 |1 RPC/1subscription |
| Catalog append24 |285/448/525 |254/507/527 |36 richieste complessive |
| Detail render |52502/64742/70714 |39878/53209/53289 |1 RPC/navigation |
| Checkout navigation |12697/19020/19235 |11621/14689/15361 |0read extra/navigation |
| Guest cart100 read |461/801/878 |479/805/839 |SQLite |
| Guest cart100 mutation |697/1014/2358 |755/1018/2611 |SQLite |
| Order cache50 write |708/1096/1782 |588/1097/1757 |17105 byte |
| Order cache50 read |911/1668/2211 |801/1586/2384 |bounded |
| Order selector500 |90/186/453 |84/176/317 |derivazione locale |

Launch reale, primo contenuto da rete staging, memoria dispositivo release, rete reale,
query live sotto carico: NOT_RUN, distinti dagli smoke development e dalle query SQL
isolate. Nessun budget aumentato, nessun refactor prestazionale senza difetto misurato.

## E2E originali, matrice preservata

La cronologia versionata Client/Admin conserva gli identificatori E2E-01…25 e l'esito
BLOCKED, ma non le descrizioni originali dei25 scenari. Ricerca nei task, evidence e
storia Git non le ha recuperate; richiesta la fonte all'utente. Non sono state inventate
etichette o sostituiti questi scenari con smoke più facili. Quanto segue aggiorna la
classificazione operativa lasciando immutata la tabella storica nel task.

Per ogni riga: Client base493c2c9/candidato presente branch; Adminfe4907ad; backend
staging condiviso; piattaforma Android/iOS prevista ma non esercitata; fixture originale
non recuperata/non creata; atteso=criterio originale da recuperare;
osservato=23 RPC assenti e prova non avviata. Evidence: metadata reconciliation, fonte
storica TASK-054 e TASK-157 Admin. Owner sblocco: utente/backend owner + reviewer.

| ID originale | Stato | Impedimento |
|---|---|---|
| E2E-01 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-02 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-03 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-04 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-05 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-06 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-07 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-08 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-09 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-10 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-11 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-12 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-13 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-14 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-15 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-16 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-17 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-18 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-19 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-20 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-21 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-22 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-23 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-24 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |
| E2E-25 | BLOCKED | fonte scenario originale + migration/mandato staging + login reale |

Le regressioni R01–R12 e il caso storage di R03 sono aggiunte autonome della run,
con atteso/osservato nella matrice finding. Non vengono rinominate E2E-01…25.

## Smoke iOS del candidato finale6353c9b

Comando effettivo: `XCODE_XCCONFIG_FILE=/tmp/cmc-functional-audit/ios-simulator-audit.xcconfig flutter --no-version-check test --no-pub integration_test/app_shell_smoke_test.dart -d EA223A82-1F51-40E7-9B2E-441686CA193A --reporter expanded`.
Il file xcconfig locale imposta soltanto `IPHONEOS_DEPLOYMENT_TARGET=15.0`: Xcode 27
rifiuta14.0, mentre il deployment target versionato e il preflight release rimangono14.0.
Nessuna elevazione del minimo supportato nel prodotto. Questa deviazione rende lo smoke
una verifica diagnostica del runtime development, non un PASS della build canonica.

Prima build simulator63,1 s su447d2a8; ripetizione finale6353c9b: build21,3s; test11s,1/1 PASS, exit0. Simulator dedicato iPhone17/iOS 27:
cold launch, cinque destinazioni, back/tab state, light/dark, text scale200%,
portrait/landscape, semantics/target touch e assenza di dati commerciali fittizi.
Supabase non inizializzato nel development non configurato. Nessun login/business live.
Warning: google_maps_flutter_ios non supporta ancora Swift Package Manager; CocoaPods
usato dal progetto. Nessun aggiornamento plugin o modifica del target per aggirare gate.

Controllo aggiuntivo del candidato447d2a8: due nuove prove con preview e read/refresh
completati in ordine invertito riproducono loading permanente. Corretto il coordinamento
fra lettura e preview;39/39 focused e analyzer PASS sul fix successivo. La prova red
appartiene al candidato447d2a8, non alla baseline493c2c9.

Il SQL emesso dal gate è stato eseguito anche attraverso il connector readonly sul
ref autorizzato:32 RPC/145 migration lette realmente, snapshot gate FAIL / 1 con23+2
assenze. Non è stato usato un pg_service privilegiato né fatto un apply.

I risultati finali della CI sono separati dai limiti locali: il confronto SHA, job,
step e annotation viene eseguito dopo la conclusione delle run e riportato nell'handoff.
Il checkout resta BLOCKED/EXECUTION; un job di build verde non abilita E2E o distribuzione.

## Ripresa operativa — candidato successivo a0990c80

Nuove prove locali, Flutter3.44.8/Dart3.12.2/macOS27.0, stesso host/dataset/budget.
Non sostituiscono le ricevute storiche sopra:

| Gate | Risultato effettivo |
|---|---|
| Race account/order/search: test prima del fix |20PASS/3FAIL, exit1 |
| Stessi test dopo fix |23PASS, exit0 |
| Config/auth/address mirati |112PASS, exit0 |
| Provider Photon/editor |12PASS, exit0 |
| Due golden checkout/tracking, compare reale |2PASS, exit0; nuove sole baseline OS27 dopo ispezione6/18pixel; baseline precedenti preservate |
| Analyze finale |PASS nessun issue, exit0 |
| Full suite locale |856PASS/1FAIL, exit1: governance attendeva macos-latest; ora richiede macos26 e DEVELOPER_DIR Xcode26.6 esatto |
| Regressione governance iOS dopo correzione |12PASS, exit0; full suite nuovo candidato affidata alla CI |
| Benchmark canonici invariati |10PASS, exit0; nessuna accelerazione rivendicata |
| Resilience |5×14=70PASS, exit0 |
| Android debug |build PASS, exit0, nessun cambio Gradle; distribuzione verificata SHA256 |
| Android smoke integration shell |PASS1, exit0, avvio/installazione/interazione su CMC_Task054_API35/emulator5558, API35 arm64; guest development |
| Python backend receipt |12PASS, exit0; target/commit/config/time vincolati, ricevuta non riusabile per upload |
| Python entitlement native |3PASS, exit0; staging host esatto/invalidi/OFF |
| Admin verify Node22.23.3 |PASS lint/typegen/tsc/security/build, exit0 |
| Admin foundation con POS readonly origin/main |1031PASS/2skip, exit0; primo run1023PASS/2FAIL/8skip per file assenti sul checkout POS dirty, intatto |
| SQL isolato cmc_verified |23suite/1035assert PASS, exit0 e zero not ok; nuovo test hold incluso |
| Schema fresco staging ripristinato cmc_recovery |journey55 e tracking60PASS; test immagini fallisce per seed bucket assente nella copia schema-only, nessuna regressione dedotta |
| Inverse schema fresco/reapply |catalogo schema/ACL identico, exit0; cleanup bucket via Storage API NON provato, recupero completo BLOCKED |

Comandi/log del nuovo giro: `/tmp/cmc-functional-audit/resume-*`,
`android-smoke-resume.log`, `admin-verify-node22.log`,
`admin-foundation-pos-reference.log`, `verified-resume-sql-results.json`.
I log completi restano fuori Git. Skip foundation riguardano gate opt-in esterni,
non sono conteggiati come PASS. La nuova matrice [acceptance R](acceptance-revision.md)
ha30 casi distinti e risultati end-to-end NOT_RUN fino alla review/esecuzione.

iOS prodotto resta14.0. CI usa macOS26/Xcode26.6 esplicito, SDK26.5 e un simulatore
iOS26 disponibile selezionato dal catalogo effettivo; fonte runner ufficiale
[macOS26 image](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-Readme.md).
Il job include confronto golden richiesto e smoke; Linux tracking ha skip esplicito.
Nessun override15.0 è presentato come gate canonico.


## Fix e re-review — runtime ecba981

- Root:69 test mirati delivery/inbox/aftersales/native PASS,13 backend PASS,
  4 entitlement PASS,analyze PASS e17 fixture architecture PASS, exit0.
  Prima del fix: suite denial11PASS/6FAIL; requisito indice12PASS/1FAIL.
- Reviewer Client in copia isolata:133 test Flutter e4 entitlement PASS,exit0.
- Reviewer backend:13backend+4entitlement,source55 e negative history/indici PASS;
  history locale positiva ricostruita in memoria e dichiarata sintetica.
- `flutter --no-version-check test --no-pub integration_test/app_shell_smoke_test.dart
  -d emulator-5558 --reporter expanded`:1PASS,exit0. API35 arm64 dedicato,
  build15,1s,installazione576ms,interazione15s. Guest development, nessun E2E commerce.
- Admin54e22e94 dopo merge main53e58013: `npm run typecheck` PASS/exit0 e
  `node --test tests/foundation/wechat-010-catalog-cursor.test.mjs
  tests/foundation/wechat-010-cloudflare-query.test.mjs`:7PASS/exit0, Node22.23.3.
  Reviewer ripete7test e tsc strict fixture autonomamente: PASS/exit0.
- Inventario device fresco: un iPhone iOS27 rilevato e una identità di firma locale;
  non risultano configurazione runtime, TeamID/fingerprint approvati associati al
  bundle o input TestFlight/Play nelle variabili dedicate. Nessuna installazione
  fisica tentata o certificazione dedotta dalla sola presenza di device/identità.

CI precedente Adminfb9546ca:36506913745 Verify+Database PASS e
36506913734 Cloudflare build PASS; gate staging e deploy SKIP. Annotation ispezionate:
warning Node20 deprecato nelle Actions preesistenti (runner usa Node24), notice futuro
ubuntu26; nessun errore. Non sono modificati workflow altrui per eliminare warning.


## Ripresa 2026-10-01 — CI e simulator smoke

CI36507927784 exact ecba981: quality866PASS/1skip e10benchmarkPASS;
Android debug/release e iOS release PASS. Simulator: due golden reali, build
e controllo security PASS; smoke avviato01:34:19Z, boot completato01:35:45Z,
seconda build conclusa01:39:18Z, poi timeout job01:58:15Z. Smoke BLOCKED,
nessuna asserzione osservata. Diagnosi readonly conferma che Flutter3.44.8
attende install/launch/VM senza limite complessivo.

Fix del runner: apre Simulator.app del DEVELOPER_DIR selezionato, mantiene
bootstatus e target14.0, usa --no-pub --verbose e limite900s con errore124;
termina solo il gruppo del comando creato e fa cleanup del device dedicato.
Nessun aumento del timeout CI o skip. Esito reale affidato alla nuova CI.

Admin PR117 d4fbf49ce merged6d5f3768 il29settembre: PR CI36508971907/916
e main36509391948/926 PASS per job applicabili, deploy e staging opt-in SKIP.
Mainf21339bb del1ottobre include6d5 e due migration WeChat, senza cambiare i
cinque file commerce. Nessuna activation production.

Dopo riavvio host, i log temporanei /tmp/cmc-functional-audit non sono più
disponibili; ricevute concise versionate e log GitHub restano le fonti storiche.
Non si ricostruiscono retroattivamente output mancanti. Container isolato
conserva database e history; prova recovery147 ancora incompleta.


## Verifiche del fix runner — 4c3e71b

CI36914909098 exact4c3e71b: quality866PASS/1skip,10benchmarkPASS; duegolden
macOS26 confrontati realmente; Android debug/release PASS. Simulator iPhone17/
iOS26.5 con Xcode26.6, deployment target14.0: build149,3s; build integration167s;
install19:47:27Z,launch19:48:02Z, test shell19:48:16Z,17s/1PASS ed exit0
19:48:34Z. Aperta Simulator.app nel DEVELOPER_DIR selezionato. Questa run
chiude il timeout precedente; non stabilisce quale attesa fosse bloccata allora.

Reviewer distinto:5/5 prove reali del watchdog PASS (success0,errore7,timeout124,
figlio resistente aTERM,leader resistente aTERM); nessun processo vivo residuo.
Il finding sul figlio orfano è stato corretto prima del commit4c3e71b.

Recovery combinata nuova e re-review autonoma PASS, dettagli in
backend-reconciliation.md e operational-provenance.json. Nessun apply condiviso.
Le ricevute della CI sul freeze documentale e del merge successivo sono registrate
nella PR27 e nel rapporto finale locale dopo la loro conclusione; non si anticipa
un esito sullo SHA futuro.


## Fix diagnostico pre-app — ripresa 16 ottobre 2026

Baseline e77e108 e tre run terminali restano associati al proprio SHA:
Quality38874967013 PASS, visual38877119329 FAIL124/bootstatus e observerEPERM,
journal38877142210 FAIL124/readiness prima fixture; fullCI7e77 NOT_RUN.
Le capsule cc1981eb/9324ed6d/37f1b9d6 e aggregate3cf0217c sono immutate.

Tre nuovi freeze privati revisionati: observerV2/84e099c4, passivo904eb892,
checkpoint1248b45de181. Seconda review composita dc0d9927 APPROVED solo
source/pure/privacy:51test e176casi indipendenti PASS, nove postimage esatti.
Il writer applica esattamente composite1ad30c7006ad su9path; nessun cambio
lib/android/ios/config/deps/test_driver/test rispetto a e77. La sola fixture
Dart aggiunge metadatafailure/checkpoint; nessun valore/expect cambiato.

| CA / T | Comando/evidence | Esito al cutoff applicazione |
|---|---|---|
| CA-04 / T-04 | root12suitePython su9postimageesatti; receipt9ba375f6 | PASS284test/exit0, SDKMac0 |
| CA-04 / T-04 | reviewobserver1a012478, passivoc2771ff9, checkpoint44043986, composita dc0d9927 | PASS source/pure/privacy; globaleBLOCKED |
| CA-05 / T-05 | check-action-pins.sh / check-governance-state.sh / gitdiffcheck | PASS exit0; pin4workflow e faseFIX coerente |
| CA-05 / T-05 | check-client-security.sh / log89c49d8a | PASS1157file/zero/exit0 prima del handoff documentale; exactSHAhostedNOT_RUN |
| CA-05 / T-05 | format/analyze/fullhost sul futuro SHA | NOT_RUN; prima pubblicazione e Qualityhosted richieste |
| CA-06 / T-06 | nuova visual reason/identity/reap e journalpassiva+checkpoint | NOT_RUN; sourcequality/review prima, nessun retry identico |

IOS-OBS-LIFECYCLE-RR-01/P2 V1CHANGES_REQUIRED preservato; V2 distingue
last_operation/failed_operation per OGGETTOerrore propagato e conserva flow.
I repro RED/test/setupfail e fixprivati restano tracciabili; non sono FAIL
prodotto o cause dei runhosted storici. Un wait.25 dopo primoTERMEPERM non
cancella errore/cleanupFAIL né prova quiescenza gruppo; nessuna nuova sonda
alternativa dopo rifiuto. PGID/SID misurati distinti dai richiesti, UNKNOWN
se non osservabili. CAP2048metadata e privacy non esportano valori/raw.

Il passivo usa medesimoPopen/argv/budget300/30; os.getpgid/poll/I/O della
trace non sono temporalmente neutri. PIDhost, streamlocali aperti e pipe
possible non provano guestPID/EOF/writer/causa. FAILv4exact8 ha checkpoint
nullable delle5expectrecover, solo body/recover/assertion, senza promuovere
SUCCESSv2/FAILv2/v3 o earlyseed/terminalgate. NextQuality/nativi e Maps/live
restano distinti BLOCKED/NOT_RUN; nessun SDK/inputMac, reset, nuovo accesso,
SQL/deploy, guarddisabling/timeoutpadding, merge o DONE.


HandoffFix:16path(9source+7doc) a re-review distinta; CODEX_FIX_BLOCKED_TO_RE_REVIEW.
La fase source/pure è qualificata; formatter/analyze/Quality/newnative/fullCI7
sul candidato da pubblicare sono NOT_RUN. Checksecuritylocale1157/zero/exit0
precede gli ultimi soli metadati del handoff: nessuna attestazione del futuro
SHA prima della nuova Quality. Tutti i comandi locali sono terminali.


### Re-review finale del freeze diagnostico - 2026-10-16

Review documentale e hash sul freeze Fix b350aa96: esito BLOCKED globale,
CODEX_REVIEW_BLOCKED. Nove source postimage coincidono con composite1ad30c7006ad
e approval dc0d9927 scoped; sette documenti di handoff verificati per hash.

| CA / T | Evidence letta, senza riesecuzione | Esito della re-review |
|---|---|---|
| CA-04 / T-04 | 9 postimage, 7 doc, source review dc0d9927; root284/12 e reviewer51/176 con provenienze separate | PASS source/pure/statico; globale BLOCKED |
| CA-05 / T-05 | Security log89c49d8a e ricevute pin4/governance Fix/whitespace | PASS exit0 ai cutoff dichiarati, nessun nuovo gate |
| CA-05 / T-05 | format/analyze/fullhost/Quality sul futuro SHA | NOT_RUN; richiesti dopo pubblicazione ordinaria |
| CA-06 / T-06 | nuove domande visual reason/identity/reap e journal passivo/checkpoint | NOT_RUN; solo dopo Quality PASS |

Security1157/zero/exit0 precede gli ultimi metadati di handoff, non attesta
il docpatch o futuro SHA. Il writer controlla governance/diff dopo apply;
nessun test/scan/API/SDK eseguito da questa re-review. FullCI7 NOT_RUN, Maps e
live BLOCKED distinti. Nessun PASS e77 trasferito, nessuna causa o quiescenza
inferita; V1/RED/setupfail, errata e sezioni storiche Fix/Review preservati.

`CODEX_REVIEW_BLOCKED`


## Terminali dd9c0b2 e successivo fix cleanup — 16 ottobre

Le tre ricette sono terminali sul solo
`dd9c0b2b56cc16478df85f79dc5242313c07160f`; non sono una CI canonica
con sette job e non trasferiscono PASS a revisioni successive.

| CA / T | Comando o run | Risultato e limite |
|---|---|---|
| CA-05 / T-05 | Quality `38887332867`, ricetta canonica equivalente di 19 step | PASS: 1252 test, 1 SKIP, 11 performance, 352 Python in 16 suite; format 411/0, analyze 0, security 1157/zero, governance coerente. Receipt `20239566`, exit 0 dai singoli step SUCCESS |
| CA-06 / T-06 | Visual iOS `38889394269` | FAIL: bootstatus EXIT0/126.850s, poi readiness 124; cleanup PASS. Smoke, app e visual NOT_RUN. Receipt `3a6fb9c1` |
| CA-06 / T-06 | Journal iOS `38889397834` | FAIL: bootstatus EXIT0/156.452s, poi readiness 124; cleanup FAIL, secondo resource cleanup PASS. Fixture, seed/recover/checkpoint NOT_RUN. Receipt V2 `09dc2bca` |
| CA-04 / T-04 | Repro e fix privato `IOS-OWNED-KILL-EPERM-RR-01` | PASS source/pure: autore RED 4 test/8 subcase FAIL exit 1, GREEN 4 PASS exit 0; reviewer distinto stessi RED/GREEN e 3 avversi PASS. Patch `27ac8561`, review `7be308cb`; nuovo hosted e native fix NOT_RUN |

Le trace mostrano i leader HOST 31261 e 5246 ancora attivi al poll del
timeout; non sono PID guest attestati. Popen separati 3.308/3.469s;
communicate 28.611/26.874s sui residui 28.408/26.151s. Non si deduce un
walltime totale di readiness entro 30s dal solo timeout passato a communicate.
Nessuna inherited-pipe o causa trasporto/guest dimostrata.

Visual: tre lifecycle finite, identità richieste e misurate coerenti, observer
quiescent espliciti. Sample boot e state readiness oltre il loro budget;
nessun frame o log UUID acquisito. EPERM/wait dopo EPERM NOT_TRAVERSED.
Journal: il KILL/EPERM salta il wait esplicito, riprodotto puro; lo stato
finale individuale del leader resta UNKNOWN e zombie_only del gruppo non
identifica il PID del membro. Il fix conserva lo stesso EPERM, primary 124 e
cleanup FAIL, tenta soltanto wait2; può aggiungere fino a 2s in quel ramo.

Artifact visual 8435B e journal 7128B: digest API e publisher, CRC e privacy
JSON/JSONL PASS. Nessun PNG, app o corpus nuovo. Immagini/worker distinti,
nessun A/B. I warning stdout Quality (2 drag/hit-test, 32 Drift) e lo SKIP
golden Linux restano espliciti, senza acceptance UX/database dal verde.
La V1 journal con sole linee checkout errate resta preservata; V2 corregge
39/124 senza cambiare gli esiti. Tutti i run e i collector sono terminali.

Il lavoro continua sul fix applicato ai due postimage verificati e sul piano
minimo per recuperare l'unica query CoreSimulator UUID già prevista prima
della probe ps. Fonte/pure e source non qualificano quei futuri gate.
Full CI7, Maps/TEST/Auth e gli altri gate restano distinti BLOCKED o NOT_RUN.


Successivo freeze source: resource-first `dd199b8d` applicato dopo review
indipendente `b178343f`, insieme al fix owner `27ac8561` già revisionato.
Una query UUID allo stesso milestone, prima di ps, con callback ownership
fresca e STOP su errore/rifiuto; stessi guard PID prima di sample. Parser e
cap, budget300/30, default/Boot/journal passivo invariati. Scopo limitato a
recuperare evidenza UUID, nessuna distinzione garantita trasporto/guest.
Autore tracer80/readiness17 PASS; reviewer13mirati+4avversi PASS. RED causale
isolato1/1FAIL senza errore API; setup mancanti preservati separatamente.
Quattro source e sette documenti del writer; nuova Quality/native exact-SHA
NOT_RUN. Review globale BLOCKED/CODEX_REVIEW_BLOCKED, PR29 draft/HOLD.


## Terminali 516 e nuove domande diagnostiche — 16 ottobre

| CA / T | Run o verifica | Risultato e limite |
|---|---|---|
| CA-05 / T-05 | Quality38893955534, 19step canonici equivalenti | PASS sul516:1252PASS/1SKIP,+11performance,365Python/16suite,format411/0,analyze0; receipt58034f45; stepcoreSUCCESS/exit0 |
| CA-06 / T-06 | Visual38895852835 | FAILexit124 dopo boot0/218.075s; queryUUID BLOCKED3.409s/0B, freshauth/query-first/STOP attraversati; cleanupPASS, smoke/visualNOT_RUN; capsuleV2d6c8fa64 |
| CA-06 / T-06 | Journal38895857215 | FAILexit1 recover dopo preparePASS e seed36545PASS/v2; recover37155 terminal_gate/assertion, sottopredicati non conservati; cleanupPASS, uguaglianza finaleNOT_RUN; capsulea4ee9e22 |
| CA-04 / T-04 | Nuovi metadata terminali e querylive | NOT_RUN sul futuroSHA; candidate private source/pure da revisionare, nessun dispatch identico |

Le capsule indipendenti qualificano digestAPI/publisher e CRC dei JSON/JSONL.
VisualV1 e relativa correzione BLOCKED/NOT_RUN sono preservati. Nessun evento
UUID/frame readiness qualificato e nessuna probe dopo STOP. Journal: assertion
è fallback con errorType nullo, non prova body completato, tutti i cinque check
PASS o difetto Keychain. Sei input terminali e versione raw non acquisiti;
checkpoint non attribuito. Cleanup PROCESS/LOG/SIMULATOR non certifica
clear/readback. KILL/EPERM non attraversato; immagini/worker diversi, nessun A/B.

Il consolidamento37748031 non chiude i FAIL storici o la causa corrente.
Budget300/30 e guard invariati; nessun SDK/device/input Mac o Asus. FullCI7,
Maps/TEST/Auth e altri gate distinti BLOCKED o NOT_RUN. Candidato futuro:
Quality reali prima di nuove domande native motivate, mai PASS inferiti.


## Freeze successivo a516 — metadata terminali e raccolta live

| CA / T | Verifica | Risultato e limite |
|---|---|---|
| CA-04 / T-04 | JournalV5 patch218b49a8/review4397c850 | PASS source/pure: RED1test/1FAIL exit1, reviewer39mirati+6avversi PASS exit0.95mask,64implica8; congiunto7/8expect/bodyI/O invariati. FindingstaticoP2chiuso solo sorgente; analyzeNOT_RUN |
| CA-04 / T-04 | Querylive patch4fa45f1e/review9467c7d4 | PASS source/pure: RED1/1FAIL/0error, reviewer12mirati+3avversi PASS exit0. Unica stream1s/capture3s, cap/ownership/STOP identici, nessun fallback; legacy/Boot/parser/cleanup invariati |
| CA-05 / T-05 | Nuova Quality exact-SHA | NOT_RUN al freeze: format/analyze/fullhost richiesti sul futuro commit, inclusi54owner/87tracer; la receipt Quality516 non viene trasferita |
| CA-06 / T-06 | Nuove domande native journalmask/livecollection | NOT_RUN al freeze, solo dopo QualityPASS sul medesimo candidato; fullCI7NOT_RUN |

Autorejournal39V2 e13/21soloV1, autorequery29: provenienze distinte dai reviewer,
non sommate. Source6postimage esatti, app/nativeconfig/deps/unitDart/test_driver
invariati. Supporttestowner della query è storico dbc129/50, non equivalenza54.
V1/finding/negativi harness preservati; nessun falsoFAILSDK dimostrato.
Live non equivale allo storico; rc0/cleanup è raccolta,0righe coverageUNKNOWN,
nonzero/rifiuto/errore STOP. Maschera non attribuisce causaKeychain/SDK.
`CODEX_REVIEW_BLOCKED`; PR29draft/HOLD, Maps/live distinti, rootwriterattivo.
