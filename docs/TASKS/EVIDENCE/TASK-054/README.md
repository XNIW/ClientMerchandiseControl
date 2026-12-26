# TASK-054 — Completamento operativo

Snapshot di handoff:
`BLOCKED / REVIEW / CODEX_REVIEW_BLOCKED`.

Il mandato successivo autorizza implementazione, review distinte, PR coordinate, merge
di sviluppo condizionato e apply staging dopo recovery/finestra. TASK-054 resta aperta.
Stato corrente nel [registro residui](residuals.md), prove nuove in
[validation](validation.md#ripresa-operativa--candidato-successivo-a0990c80),
[acceptance R01–R30](acceptance-revision.md), [recovery](backend-reconciliation.md).

## Ripresa del 26 dicembre 2026

[Percorsi, regressioni ed esiti](verifica-client-2026-12-26.md) su main.
La diagnosi di ottobre rimane qui come evidenza storica. L’ultima CI iniziale
su main ha eseguito il recupero Keychain iOS. I test di carrello e ordine
fra processi hanno prerequisiti e ricevute separati.

## Diagnostica postTest17ottobre — dopo CI6dc

CI39078074948 exact6dc,6jobPASS/1FAIL: iOSjournal seedFAIL1, terminal_gate/assertion
mask21, candidatepresent/postTestFailedtrue, recoverNOT_RUN e cleanupPASS. Il filtro
precedente dei soli runmanuali era incompleto; negativo e storico preservati.
Review SDKsource non dimostra guardbug: sentinellaFailure e bit1/16 non sono cause
indipendenti. Mancano le origini di registrazione postTestFailed. FAILv6 aggiunge
un campo finito, same-snapshot, niente raw/guardchange/SUCCESS/legacychange;
47purePythonGREEN dopoRED; review distinte cold538fd3f1/SDK1c876972
APPROVED soloSOURCE_PURE, un unico push/autoCI dopo il freeze.
Nuovi gateDart/native ancoraNOT_RUN, fixture e unsigned non diventano TEST.
[Capsula del delta](next-integration/client-posttest-origins-v6.json).

Capture6dc137Flutter+4OS perpiattaforma, review12+12frameAPPROVEDscoped; IME/AT e
interocorpus nonapprovati.93prepare124/cleanup2PASS,4f/cc0resourcecleanupFAIL e
finaleUNKNOWN storici; sourcetrace/CLI previsto, nessuna race oMacresource inferita.

## Checkpoint precedente — ripresa applicativa 17 ottobre

Due P2 CART-REFRESH-QUEUE-RR-01 e AS-QUERY-01 corretti con epoch FIFO e key
per ordine; source review cart658f285d/AS e49fdd9f APPROVED scoped.
RED9475319/run39076768104:508PASS/6FAIL/1SKIP → GREEN93ea7a8/run39077576033:
514PASS/1SKIP,analyze0,format406/0 e patch0B. Otto nuovi test PASS; setupFAIL e
harnessFAIL intermedi conservati. [Ricevuta](next-integration/client-resume-20261017-source-review.json).
Quality completa e unsigned finali richiedono i terminali exact-SHA nei Checks
PR29/ricevuta locale; al cutoff di questo documento non sono anticipati.

Il75 conserva journal38904203138 PASS scoped e visual38904198648 FAIL con
TERM/EPERM, app/liveNOT_RUN; discovery conclusa senza fonte lifecycle pertinente,
nessun retry invariato. Maps/TEST, R13/R14/R17/R24 e AT/IME/fisico restano aperti.
Mac tornato aMobile, nessun SDK/CUA/device/TEST Client locale. PR29 draft/HOLD.

## Terminali 516 e diagnosi corrente

Sul solo `516bb9e`, [Quality38893955534](https://github.com/XNIW/ClientMerchandiseControl/actions/runs/38893955534)
PASS:1252/1SKIP,+11performance,365Python,format411/0,analyze0.
[Visual38895852835](https://github.com/XNIW/ClientMerchandiseControl/actions/runs/38895852835)
FAIL124 readiness dopo boot0: query UUID BLOCKED3.409s/0B, ownership/STOP
attraversati; cleanupPASS, app/visualNOT_RUN.
[Journal38895857215](https://github.com/XNIW/ClientMerchandiseControl/actions/runs/38895857215)
FAIL1 recover dopo prepare e seed36545PASS; recover37155 terminal_gate/assertion
senza sottopredicati conservati. CleanupPASS non certifica clear/readback;
guard finale bundle/containerNOT_RUN. Nessuna causa app/Keychain dimostrata.

Capsule Quality58034f45/visualV2d6c8fa64/journala4ee9e22 e consolidamento37748031;
API/publisher/CRC verificati. KILL/EPERM non attraversato, worker/immagini distinti,
nessun A/B. FullCI7 NOT_RUN; dettagli nella validation e nel Fix del task.

Applicati6source: journal218b49a8/review4397c850 e live4fa45f1e/review9467c7d4,
APPROVED soltanto source/pure. V5mask95valori/64implica8, sette predicati e
bodyI/O invariati; live1s entro capture3s con copertura diversa,0righeUNKNOWN.
V1/finding statico e supporttestowner storico dichiarati nel task. Nuova
Quality/native exact-SHA NOT_RUN; budget300/30, guard, cap e STOP invariati.
GlobaleBLOCKED/CODEX_REVIEW_BLOCKED, PR29 draft/HOLD, root writer attivo.

## Candidato successivo ai terminali dd9c0b2

Quattro postimage source e sette documenti del writer. Fix KILL/EPERM
27ac8561 con review 7be308cb APPROVED source/pure/privacy: un wait proprio
2s, stesso EPERM/primary124/cleanupFAIL, nessun altro segnale o probe.
Resource-first dd199b8d con review b178343f APPROVED source/pure: la sola
query UUID già prevista precede ps, con ownership fresca e STOP; default,
Boot e journal passivo invariati. Query/cap/trigger/budget300/30 invariati.
Autore 80 tracer e 17 readiness PASS; reviewer 17 mirati PASS, con provenienze
distinte. Callback/parse non qualificano guest PID o sito d'attesa dai token.

Quality hosted sul futuro SHA e le due domande native motivate sono NOT_RUN;
solo dopo Quality PASS: visual resource-first, journal wait KILL/EPERM.
Review globale BLOCKED, CODEX_REVIEW_BLOCKED; PR29 draft e merge HOLD.
Nessuna nuova suite o scan duplicata sul WT a byte identici; gli ultimi gate
di governance e whitespace del writer saranno registrati nella ricevuta finale.

I terminali dd9 restano propri: Quality38887332867 PASS1252/1SKIP+
11performance/352Python, format411/0, analyze0; visual38889394269 e journal
38889397834 FAIL124 dopo bootstatus0. Leader HOST vivo, guest/app/fixture
non osservati. Cleanup visual PASS; journal FAIL, secondo resource PASS.
Capsule 3a6fb9c1/09dc2bca e tutti i negativi sono preservati. Nessun SDK Mac,
reset, nuovo accesso, SQL/deploy/merge/DONE. Maps e gate live distinti.

## Freeze diagnostico precedente ai run dd9


Re-review finale del freeze diagnostico b350aa96: 9 source e 7 documenti
verificati per hash; esito globale BLOCKED, CODEX_REVIEW_BLOCKED. Il composito
1ad30c7006ad conserva approval dc0d9927 solo source/pure/privacy: root 284
Python/12 suite e reviewer 51 test/176 casi, con provenienze distinte. Security
1157/zero/exit0 precede gli ultimi metadati di handoff; pin4, governance e
whitespace PASS da ricevute terminali. Nessun nuovo test, scan o SDK Mac.
Quality hosted format/analyze/fullhost sul futuro SHA e nuove domande native
restano NOT_RUN; soltanto dopo Quality PASS saranno eseguite sul medesimo
candidato visual reason/identity/reap e journal passivo/checkpoint. FullCI7
NOT_RUN, budget300/30 e guard invariati; nessuna acceptance nativa/live o causa
storica inferita. e77 conserva i propri PASS/FAIL, V1/RED/setupfail e cutoff
restano immutati. PR29 draft/HOLD; Maps/live e gli altri gate restano distinti.


Il paragrafo seguente conserva il piano di ripresa precedente all'applicazione.

## Ripresa diagnostica dopo terminali e77

Ripresa corrente16ottobre sul baseline e77 dopo tre run terminali: Quality
PASS1252/1SKIP+11performance, visualFAIL124/observerEPERM, journalFAIL124
readiness prima app/fixture. Nessun Simulator residuo attestato; quiescenza
observer non dimostrata, senza leak inferito. Il mandato continuativo è
riconfermato: diagnosi recuperabile source/pure e fix revisionati, poi nuove
prove hosted solo con ipotesi falsificabile. PrimoTERM/EPERM: conservare
motivo precleanup e wait; journal: trace passiva sul medesimo Popen senza
observer/sample. Budget300/30 e attestazioni invariati. Nessun SDK/device
Mac, reset, retry identico, nuovo accesso/deploy/merge o DONE. FullCI7e77
NOT_RUN, Maps/live e altri gate distinti; root unico writer, PR29draft/HOLD.

Il paragrafo seguente conserva il freeze precedente ai tre run e77.

## Fix successivo ai due run a2a

Candidato successivo ad a2a: fix IOS-BOOT-OBS-RR-02 dopo ESRCH e nuovo
failureOrigin journal body|terminal_gate, entrambi con due review distinte
APPROVED soltanto source/pure. Root: 12 suite Python, 248 PASS, exit0.
Quality hosted (format/analyze/full host) NOT_RUN al freeze; solo dopo PASS
una verifica ios-visual del cleanup corretto e una ios-address-journal del
nuovo discriminante, sul medesimo candidato e runner separati. FullCI7
nuovo head NOT_RUN; sei altri job SKIPPED per selector, nessun Androidrepeat.
I due run a2a sono terminali FAIL: bootstatus0/117.566s poi observercleanup2
con cleanupFAIL; journal seedPASS23482→recover23761 assertionFAIL e cleanup
PASS separato. Causa e sottoproba precise non qualificate; nessun PASS
trasferito o retry identico. Maps/live e gli altri gate restano distinti.

Il freeze seguente precede quelle due prove.

## Freeze composito revisionato

BOOTV2/1e21f62e e enumfixa8bdd372 source/pureAPPROVED, due reviewerboot
distinti;P2FalseInventory corretto prima apply/CI. Root12suite240puriPASS,
sourcepostimage esatti. Due nuove domande targeted iOSNOT_RUN;fullCI7nuovo
headNOT_RUN,nessunPASStrasferitod195. PianoJSONconserva V1/RED e receipt.

## Supplemento bootstatus owned

Nuova osservazione DURANTE bootstatus pendente,stesso300s/guard/cleanup/
sequenza; stacksoloPID e logCoreSimulatorUUID. Source/puretest/review prima
dell'unica nuova domanda visual, coordinata con domandaenumjournal separata.
EntrambeNOT_RUN, nessunAndroidrepeat o nuovoinputworkflow. Erratumimagevisual
V2de6c0746… mantieneV1 e non prova causalità.

## Risultati d195 e fix osservabilità journal

Canonical38862344656/d195 terminale5SUCCESS/2FAIL:Quality1252/1SKIP+11perf,
Androidvisual137+4,journalAndroid e releaseunsigned2PASS. iOSvisual fallisce
bootstatus300 prima readiness, journaliOSfallisce seed nativa dopo readiness;
cleanup negativo visual preservato, causalità seedUNKNOWN. IOS-JOURNAL-OBS-RR-01
conserva enum già validato nei diagnostics,45testpuriPASS/review distinta.
Nuova prova miratajournalNOT_RUN al freeze:non sostituiscefullCI7 sul nuovo
head e non trasferisce PASSd195. [Piano/receipt](next-integration/client-visual-diagnostic-plan-20261016.json).

## Diagnosi visual — 16 ottobre

Preflight38861373311/90f3807 PASS506/1SKIP,9nuovi unit inclusi,
format405/0/analyze0. Primo focused38860609181/c559 FAIL3lint preservato;
actualformatter e3lintfix revisionati. UnicaCI7job strumentata NOT_RUN al
freeze ordinario; receipt finale nel proprio run/SHA e Checks PR29.

QUALITY-RR-02 chiuso da re-review distinta su2e9/run38845283993:
1243PASS/1SKIP,11performance,14metadata,format409/0,analyze0. Due visual9d
restano FAIL con prossimi passi causali: osservazione VM/lifecycle Android e
processo owned/UUID iOS. [Piano](next-integration/client-visual-diagnostic-plan-20261016.json).
Test e review prima dell'unico esperimento per domanda, nessun SDK Mac o
indebolimento gate; Maps/live e tutti i FAIL precedenti restano distinti.

## Addendum carrello e tracking — mandato12ottobre

Aggiornamento CI PR29 eb0dc22: [QUALITY-RR-01 P2](next-integration/client-cart-tracking-quality-finding.json)
ha richiesto un fix del validatore del selettore hosted. 1241 PASS/1 FAIL/1 SKIP;
performance NOT_RUN dopo FAIL. [Fix source/focused](next-integration/client-cart-tracking-quality-fix-host.json):
497 PASS/1 SKIP/analyze0 e formatter esatto21a; review distinta scoped,
finding pending Quality canonico sul nuovo head PR. Snapshot prima di pubblicarlo:
i Checks successivi sono associati al loro SHA, senza anticiparne il risultato.
Il checkpoint sotto conserva il proprio SHA.
Nuovo Android journal/corpus137+4 PASS; journal iOS seed SDK FAIL dopo avvio,
visual iOS prepare/cleanup FAIL prima dell'app, senza ereditarne i cleanup storici.

[Dossier e matrice correnti](CLIENT_TASK054_CART_TRACKING_ADDENDUM.md): app07649,
source/widget re-review APPROVED scoped, integrata BLOCKED. Quality1242PASS/1SKIP
più11performance, release unsigned2PASS, guest e journal Android restartPASS.
CI0765SUCCESS/2FAIL; iOS body93/driverPASS ma completezza133/137FlutterFAIL.
Guest iOS4b e corpusAndroid137PASS; nuovi journal/corpus iOSBLOCKED nei tentativi
terminali1fb. Nessun SDK/UI Mac o claim Google/AT/TEST.
[Ledger37run](next-integration/client-cart-tracking-host-run-ledger.json) e
[review/digest](next-integration/client-cart-tracking-review-association.json)
conservano RED/GREEN e provenance. Mappa reale e gate esterni restano aperti.

## Checkpoint precedente — mandato12ottobre

Sorgente applicativo ba11b0f, PR29 draft: CI38279556447 terminale5PASS/2FAILjournal.
Quality1137/1SKIP+11performance; Android/iOS92fixture ciascuno,137FlutterPNG+4OS,
unsigned2PASS. Recensioni e recupero parziale nativi revisionati;54+4originali per
piattaforma ispezionati. QAfontcb9/38283244297:166PASS,4CJKhost leggibili; app/test/
native byte-identici a ba11. [Capsula](next-integration/client-recovery-validation-20261012.json)
e [rapporto corrente](CLIENT_TASK054_NEXT_INTEGRATION_RESULT.md) sono terminali.
LedgerTEST APIreadonly161/quattrocanonicheassenti; RPC/RLSattualeNOT_RUN.
Nativejournal, Auth/TEST/firma/R24/AT/profile restano aperti. Nessun SDK/UI Mac.

## Attivazione TEST — mandato8da5e50f, aggiornamento10ottobre

Il rollout POS esterno sourceacb3e4ac/PR133/run38083172469 è associato al Worker
fdfb3a7e servito100%; root non ha deployato. [Provenienza](next-integration/activation-external-worker-source.json)
e [readback](next-integration/activation-external-worker-readback.json).
MCP readonly20:49UTC riconcilia history158/tre aggiuntePOS; Client32/57,1/2,
quattro canoniche ancora assenti: deltaattesoPASS/schemaFAIL. [Lineage](next-integration/activation-external-worker-lineage.json).
Postapply atteso162 se invariato; recovery/profilo e vecchio piano upload/rollback
con pin22107a6f richiedono riconciliazione. Nessun nuovo GO/pin/APPROVED inferito.
Le fotografie9ottobre sotto mantengono i propri perimetri.

Il [rapporto corrente](CLIENT_TASK054_NEXT_INTEGRATION_RESULT.md) e la prima
sezione del [registro unico](residuals.md) prevalgono sulle fotografie storiche.
Candidato source composto `f513330`,26 file esatti rispetto alle review:
trasporto DB direct/session-pooler, diagnosi iOS Xcode26.5 e preflight TEST
esplicito dopo due P2 corretti. CI37867138429: due release unsignedPASS, Quality
cancellato dal budget20min; fix8fc7f8d Quality25min revisionato24controlliPASS,
run38001393798 terminalePASS23step,1095test/1SKIP+11performance e whitespace;
due release SKIPPED con riuso f513. Non è una build TEST autenticata.
Runner locale headless3f8d3d1: solo2script, review scoped17+9PASS e50test GREEN;
Quality8fc resta distinta dal nuovo delta.

Readback9ottobre22:55UTC:delta atteso PASS, schema32/57/1indice/history155 FAIL.
CA recuperata; readonlyPG NOT_RUN per endpoint/auth, distinto dal canale MCP
metadata postgres e dalla procedura PG operatore approvata R2 scoped per history
canonica; auth/TLS/apply remoti NOT_RUN, commit SQL/history separati. Nessun apply/cron/deploy. Worker readback9ottobre22:54UTC conferma22107a6f,
23 binding e MiniAuth/catalogON, canale Cloudflare disponibile.

iOS37863497939 terminale FAIL124 dopo boot e prima Flutter; cleanupPASS,
0PNG. Mac attuale Xcode27.0/runtime26.5 disponibile; GUI assente riprodotta
prima create, fix headless revisionato. Qualifica locale reale3f8: PreparePASS/runtime26.5 ma recensioneisolataFAIL
primaapp/SDK27min15 contro target14; cleanupPASS,6dipendentiNOT_RUN/0PNG.
Run68.059s entro35min suUUIDproprio dopo rilascioW/N, senzaGUI/targetN.
Serve superficie esistente compatibile con14; nessun requisito universale26.5.
R24 separato per origine, Auth reale, AT/profiling e firma Client restano aperti;
richiesta owner e file tecnici già preparati.

Review distinta corrente: **BLOCKED / CODEX_REVIEW_BLOCKED**, zero finding
aperti. Freeze R2:59file esatti,52copie,40controlli matrice e177di fedeltà PASS;
[verbale](next-integration/activation-integrated-rereview.md) e
[capsula](next-integration/activation-integrated-rereview.json). La fedeltà delle
prove non chiude i gate live. La trascrizione finale è un delta documentale
separato; nessun nuovo test applicativo, boot, SQL o CI.

## Checkpoint storico — candidato f326faa


CI37848510649 terminale5PASS/2FAILiOSpreapp. Quality1064PASS+1SKIP e11benchmark;
Android92fixture/137PNG+4OS e journalrestartPASS; unsignedAndroid/iOSPASS.
Reviewpixel77delta APPROVEDscoped,64riusi con limiti storici; badge risolto
negli8stati journal. iOS0PNG/0OSverificati, Keychain/smoke/visualNOT_RUN.
Backendreadback21:58 e Workerreadback22:13 confermano prerequisiti mancanti
e nessunapply/deploy/installClient. [Rapporto](CLIENT_TASK054_NEXT_INTEGRATION_RESULT.md),
[CI](next-integration/completion-ci-f326-assigned.json),
[pixel](next-integration/completion-ci-f326-android-pixel-review.md),
[iOS](next-integration/completion-ci-f326-ios.md).

La [re-review integrata distinta](next-integration/completion-integrated-rereview.md)
è conclusa BLOCKED:77 controlli autonomi PASS, rilievi editoriali chiusi,
nessun nuovo finding prodotto nel perimetro eseguito. CI iOS, TEST autenticato,
Worker aggiornato, R24 e distribuzione impediscono APPROVED/merge/DONE.

## Completamento successivo — 8 ottobre 2026

Il [rapporto corrente](CLIENT_TASK054_NEXT_INTEGRATION_RESULT.md#completamento-successivo--8-ottobre-2026)
e l'ultimo [overlay del registro unico](residuals.md#overlay-completamento-successivo--2026-10-08-mandato-fdab4373)
prevalgono sui checkpoint storici. Il checkpoint applicativo f9a61d5 integra journal
illeggibile e assistenza missing/retry, entrambi APPROVED SOURCE_CODE_ONLY dopo
regressioni RED. Nuova matrice host16casi PASS; fixture137 con sole24catture nuove.
Suite globale al checkpoint5a40488:1049PASS, formato e analyze PASS; 35/35gate locali PASS nella
[capsula finale](next-integration/completion-final-gates.json). CI43 terminale cinque job PASS, journal iOS prepareFAIL, smoke/visual job
CANCELLED30min con smokePASS e visual91PASS/1FAIL; nuovaCI dopo i fix R30.
Nuovo freeze applicativo16e4681; harness2327948 e preview7e→d4a7e97
approvati separatamente. [Preview/budget](next-integration/completion-ios-preview-budget.md)
e [review](next-integration/completion-ios-preview-budget-review.md).
CI37848510649 del composto terminale5PASS/2FAILpreapp; nessun PASS integrato dedotto.

[CI43 raccolta distinta](next-integration/completion-ci43-assigned.json),
[checkpoint iOS](next-integration/completion-ci43-ios-checkpoint.md),
[badge approvato](next-integration/completion-badge-source-review.md) e
[fix harness approvato](next-integration/completion-viewport-source-review.md)
conservano esiti e scope. NI054-41/42 restano nel registro unico; production
reviews invariato e causa esatta24px iOS non dimostrata.

[Recovery popolata](next-integration/completion-backend.json) e
[review distinta](next-integration/completion-backend-review.md) PASS locale;
readback TEST32/57RPC conformi,25assenti,quattro migration assenti,1/2indici,
history155. Service verify-full preparato dal coordinatore; TLS BLOCKED per
accesso protetto/trust/runner IPv6. Apply NOT_RUN, nessun cron pausato.
[Worker](next-integration/completion-worker.md) esatto qualificato in workerd e
packaging no-bundle PASS, review distinta APPROVED locale; versione TEST22107a6f
invariata, deploy NOT_RUN per backend/finestra. Config/fixture Client parziali
preparate fuori Git; pilot/account/callback/firma/canali assenti. Una sola richiesta
sui riferimenti protetti è pendente. R01–R30 e25E2E conservano ID e prove mancanti.

## Gate journal iOS aggiuntivo — 8 ottobre 2026

Il [gate iOS dedicato](next-integration/ios-journal-source-20261008.md) riusa la
fixture Android e mantiene app/entitlement invariati. Review distinta APPROVED
SOURCE_CODE_ONLY con 21 test e otto PoC e nove hash associati a e7b194c.
Il runtime journal resta NOT_RUN: nella CI hosted la preparazione fallisce
dopo il boot, prima della fixture; nessun difetto Keychain dedotto.

## Checkpoint precedente — 8 ottobre 2026, PR29 e7b194c

Il [rapporto corrente](CLIENT_TASK054_NEXT_INTEGRATION_RESULT.md#checkpoint-storico-precedente--8-ottobre-2026-pr29-e7b194c)
 e il [registro unico](residuals.md#overlay-completamento-operativo--2026-10-08)
 governano il candidato operativo. La [review sorgente distinta](next-integration/client-source-review-20261008.md)
 è APPROVED SOURCE_CODE_ONLY su bb538923 dopo re-review dei contratti;
 suite globale e CI sono gate separati.
 Il [backend corrente](next-integration/backend-operational-readiness-20261008.md)
 documenta history155, recovery scoped delle tre canoniche PASS e integrità
 preesistente FAIL. Il manifest nuovo ha57RPC: alle23 assenti sullo snapshot
 iniziale55 si aggiungono2RPCv3 e una migration additiva distinta non applicata.
 La [recovery corrente con delta v3](next-integration/backend-v3-recovery-20261008.md)
 è PASS nel clone con history 155→158→159→158→155 e ledger vuoto;
 l'integrità preesistente resta FAIL. Finestra writer/cron, TLS/config/pilot
 approvati e accettazione autenticata restano prerequisiti; nessun PASS live dedotto.

La CI `37817219242` su `62980d2` termina con cinque job PASS e smoke iOS
 FAIL: build e lancio riusciti, timeout in attesa della VM Service senza test.
 Android produce 113 PNG Flutter e quattro frame OS;
 [review pixel distinta](next-integration/native-visual-review-20261008.md)
 approvata sul campione critico di 27 immagini. iOS capture NOT_RUN.
 La [build Worker selettiva](next-integration/worker-selective-build-20261008.md)
 è PASS con 29 smoke locali, mentre il runtime TEST distribuito resta invariato.

La [CI finale](next-integration/ci-ios-journal-20261008.md) `37822118836`
su `e7b194c` termina con cinque job PASS e due FAIL nella preparazione/cleanup
iOS. Anche release iOS unsigned PASS. La
[review Android finale](next-integration/native-visual-association-e7b194c-20261008.md)
associa 109 PNG identici e ispeziona gli otto mutati senza finding. Il
[packaging Worker](next-integration/worker-selective-packaging-20261008.md)
è PASS locale con rete negata; upload/deploy e cinque reference runtime NOT_RUN.

Le sezioni del4/5ottobre e le risorse elencate sotto sono snapshot storici,
 inclusi147receipt/55RPC/c796. Non sostituiscono la readiness corrente.

## Prossima integrazione NI054 — 2026-10-04

Baseline main bfbfc0b6, PR28 già MERGED. Source NI054 e review scoped completate;
CI5 terminale nonverde, REVIEW/BLOCKED e PR29 draft. Evidence finale su branch
codex/task054-next-evidence-ci5, candidato c796526 immutabile nel worktree isolato;
registro unico residuals.md. Le ricevute sotto restano snapshot storici. Il risultato unico è
[CLIENT_TASK054_NEXT_INTEGRATION_RESULT.md](CLIENT_TASK054_NEXT_INTEGRATION_RESULT.md),
con snapshot storici, refresh5ottobre e gate del nuovo candidato distinti.

## Mandato funzionale e UX precedente

[CLIENT_TASK054_FUNCTIONAL_UX_OPERATIONAL_RESULT](functional-ux-operational-result.md)
è la ricevuta storica sulla main Client12f03c7 e Admin4532831b. Preflight di quel ciclo:
32/55RPC,1/2indici,history147; applyBLOCKED senza finestra/recoveryremota.
Correzioni UI, filtro non lette e mutazioni carrello completate; review del nuovo candidato e CI
sono separate dalle ricevute storiche. Le capability live restano NOT_RUN/BLOCKED.

## Snapshot storico PR27 — 2026-10-01

Revision set: Client runtime `ecba981c42bb80b125927478dc02c07210039407`,
Admin PR117 `d4fbf49ce274b7a97f7c34fa5519a0b8a088b9d5`, merged
con `6d5f3768bcc7e7bef2a5c539742cce0a99ef58ee`; main ora `f21339bb`.
C-01/C-02/C-03/B-04 chiusi tramite re-review distinta; nessun P0/P1/P2 aperto nel
delta verificato. Approvazione finale di integrazione in attesa delle CI applicabili.
Il fix del runner iOS4c3e71b è verificato: smoke reale1PASS/exit0,5casi watchdog
indipendenti PASS. Runtime prodotto ecba981 invariato; target iOS14 preservato.
Le ricevute CI/merge prodotte dopo questo freeze sono associate allo SHA esatto
nella [PR27](https://github.com/XNIW/ClientMerchandiseControl/pull/27) e nel rapporto
locale finale del mandato; nessuno stato live viene promosso per il solo merge.

| Livello | Stato | Evidence / limite |
|---|---|---|
| CODE | PASS verifiche concluse; CI finale NOT_RUN al freeze |4c3e71b:866 test PASS/1skip,10benchmark PASS,2golden macOS e smoke iOS1PASS; Android debug/release PASS; release iOS e ricevuta finale separati |
| BACKEND_RUNTIME | FAIL |metadata fresco32/55 RPC,1/2 indici richiesti,3 migration assenti; recovery locale combinata PASS; apply BLOCKED finestra writer |
| STAGING_E2E | NOT_RUN |nuova acceptance30casi revisionata come piano; nessuna fixture business condivisa creata |
| AUTH_LIVE | NOT_RUN |codice configurabile e testato; dominio/provider e associazioni native approvati assenti |
| ADDRESS_PROVIDER_LIVE | NOT_RUN |adapter Photon/map/GPS e fallback implementati; endpoint e chiavi approvati non configurati |
| PHYSICAL_DEVICES | NOT_RUN |iPhone rilevato, ma runtime/firma approvati per questo bundle non attestati; Android emulator smoke PASS |
| DISTRIBUTION | BLOCKED |preflight richiede runtime, firma/destinazione e backend compatibile; nessun upload |
| MAIN_INTEGRATION | PASS Admin; NOT_RUN Client al freeze |Admin117 merged6d5, CI PR/main PASS; Client27 merge condizionato a CI/review esatte, ricevuta finale nella PR |
| PRODUCTION | NOT_ACTIVATED |nessuna modifica o attivazione |

## Risorse registrate nel precedente snapshot

| Owner / risorsa | Controllo eseguito e azione minima | Configurazione e verifica successiva |
|---|---|---|
| Backend owner / recovery e finestra |dump schema fresco ripristinato, inverse/cataloghi/ACL/dati fixture e147receipt identici; Storage API stessoDB PASS; backups null/PITR false. Concordare finestra writer e ripetere preflight corrente |recovery-hash in operational-provenance.json; apply canonico3file solo dopo preflight, readback history/55RPC/2indici, RLS e fixture sintetiche owner/shop con cleanup |
| Backend/release owner / servizio readonly |gate live tentato, manca servizio approvato; predisporre connessione readonly TLS al ref autorizzato |CMC_BACKEND_PGSERVICE e config artifact esterna; check-backend-compatibility.py --live --app-config PATH; snapshot non abilita upload |
| Auth/domain owner / dominio |nessun dominio approvato nei riferimenti; indicare riferimento già autorizzato e associazioni esatte |AUTH_CALLBACK_VERIFIED_HOST e AUTH_REDIRECT_URI nel JSON staging esterno; allow-list Supabase TEST, assetlinks/AASA; R02/R03 cold/warm/login/logout/revoca |
| Address owner / endpoint e Maps |adapter implementati, nessun endpoint implicito; fornire solo riferimento al servizio approvato e chiavi native ristrette già disponibili |ADDRESS_PHOTON_ORIGIN/ADDRESS_PROVIDER_APPROVED/ADDRESS_SEARCH_ENABLED; ADDRESS_MAPS_ENABLED e probe nativo; ADR014 e R05/R26 |
| Mobile/release owner / firma e canale |inventario rileva iPhone e1identità, ma input dedicati assenti; associare configurazione approvata al bundle com.xniw.clientmerchandisecontrol senza creare nuove credenziali |IOS_EXPECTED_TEAM_ID,IOS_EXPECTED_SIGNING_CERT_SHA256,IOS_RELEASE_RUNTIME_CONFIG_PATH e riferimenti App Store Connect; equivalenti Android nel runbook. Preflight, ricevuta upload e smoke fisico restano prove distinte |

L'autorizzazione all'apply e al merge è già nel mandato: i limiti qui sono prerequisiti
tecnici o risorse esterne, non nuove richieste generiche di consenso. Il runbook
distribuzione attuale richiede inoltre un backend conforme; non si indebolisce il gate
per caricare un artifact. Online payment e push restano con adapter non configurati
secondo le decisioni precedenti; nessuna attivazione implicita.

## Registro storico del primo audit (superato dal mandato operativo)

## Stato operativo

| Livello | Stato | Evidence / limite |
|---|---|---|
| CODE | BLOCKED per acceptance completa |11 difetti corretti con regressioni;843 test PASS e2 golden FAIL,39 focused finali,70 race,10 benchmark PASS; due golden macOS 27 falliscono anche a baseline; review distinta da ottenere |
| BACKEND_RUNTIME | FAIL |staging32/55 RPC;23 mancanti; due migration assenti;1034 assertion SQL locali PASS |
| STAGING_E2E | BLOCKED |25 ID originali preservati; descrizioni originali non recuperate; apply/login/mandato specifico assenti |
| PHYSICAL_DEVICES | BLOCKED |nessuna installazione o smoke su telefono; fixture/account/dispositivi autorizzati necessari |
| DISTRIBUTION | BLOCKED |nessuna build firmata/upload; dominio/provider, backend compatibile e review mancanti |
| PRODUCTION | NOT_ACTIVATED |nessuna modifica o attivazione |

## Dipendenze esterne concrete

| Owner | Azione necessaria | Come verificare |
|---|---|---|
| Utente/backend owner |autorizzare esplicitamente le due migration hash-bound sul solo ref indicato, attestando backup/PITR e finestra |readback history,55 RPC,grants/RLS,fixture autorizzate e recovery secondo piano |
| Product/Auth owner |indicare dominio HTTPS posseduto/verificato e callback canonica; approvare configurazione Google/Supabase e associazioni native |App/Universal Links su cold/warm start,PKCE,logout/refresh sul vero provider |
| Product/address owner |decidere provider di ricerca/reverse/pin e condizioni di caching/quote, senza riutilizzare chiavi tracking |adapter reale + offline/GPS/permessi/zona non servita + fallback manuale |
| QA/product owner |recuperare la definizione originale E2E-01…25 |mapping a criteri originali senza sostituzioni |
| Reviewer distinto |revisionare Client/backend candidate e coordinare P3 Admin |finding riproducibili e re-review; niente approvazione dell'autore |
| Mobile/release owner |toolchain compatibile col deployment target iOS 14, Gradle 9.1 verificato, poi device/config/signing approvati |build canoniche,smoke emulatori e fisici separati,preflight e upload distinti |
| Admin writer/reviewer |integrare candidato typegen commerce dopo coordinamento con TASK-159 |typecheck/foundation/diff schema; restante drift schema-wide resta aperto |

Push reale e online payment/refund richiedono decisioni/configurazioni proprie;
ADR-012 abilita soltanto i due metodi offline, ADR-014 soltanto la mappa tracking.
Non si attivano provider o dashboard esterni in questa run.

## Git, CI e review

Branch `codex/client-functional-audit`; PR [27](https://github.com/XNIW/ClientMerchandiseControl/pull/27)
OPEN/DRAFT, nessun merge. Commit implementazione447d2a89ef37e175dfdd592507307bb528c12314;
fix finale6353c9bd02162cc858f0d1a2b9459c8ee92f48e2. Push confermato dal remote.
Le revisioni successive aggiornano evidence/governance e correggono la selezione
della fixture storica nel test di governance e l'aspettativa della fixture firma
Android rispetto al nuovo preflight; il runtime resta quello di6353c9b. Baseline493c2c9;
checkout originari e modifiche utente preservati. Database/emulatori creati per la run
sono stati fermati, senza eliminare altri ambienti o dati.

La CI valida cinque job sul commit della PR: Quality, Android debug, Android release
unsigned AAB/APK, iOS simulator, iOS release unsigned/archive e validator avversariali.
La run36459656662 di447d2a8 è stata cancellata dalla normale concurrency al push del fix;
non è un PASS del candidato. Le ricevute finali, con SHA/job/step/annotation, devono
corrispondere ai [check della PR](https://github.com/XNIW/ClientMerchandiseControl/pull/27/checks).
Nessuna CI precedente sostituisce i check del nuovo head; esito finale riportato
nell'handoff al termine delle run, senza alterare il revision set implementativo.

La run36461675459 ha rilevato una regressione nel harness di governance: cercando
l'ultima transizione BLOCKED selezionava TASK-054 al posto di TASK-040. La selezione
ora usa l'identità del task storico e ne verifica lo stato; 101/101 fixture locali
PASS dopo il fix. La CI finale deve includere questa correzione.

La run36462598679 ha poi rilevato un'aspettativa obsoleta della fixture Android:
firma e input Play sintetici validi non bastano più a emettere la ricevuta di upload.
Il preflight rifiutava correttamente ANDROID_RUNTIME_CONFIG_MISSING. La fixture ora
verifica firma v2-only/SIGNED, rifiuto esatto e assenza della ricevuta upload; conserva
tutti i casi avversariali precedenti. Sintassi shell PASS; prova artifact nella CI finale.

Review distinta NOT_RUN: nessun reviewer inventato né approvazione dell'autore.
Il task è BLOCKED in EXECUTION perché manca acceptance runtime e una review distinta;
non viene consegnato come review-ready e non passa a DONE. I prerequisiti sopra e le
due prove golden locali restano aperti anche se la CI di build risulta verde.

Evidence completa locale non versionata: `~/.codex/outputs/client-functional-audit/`.
Il manifest locale associa log sanitizzati ai file con SHA256; il candidato typegen
Admin rimane separato e non applicato. Nessun processo locale di verifica irrisolto.

Ricevuta unica del mandato corrente: [CLIENT_TASK054_NEXT_INTEGRATION_RESULT.md](CLIENT_TASK054_NEXT_INTEGRATION_RESULT.md).
