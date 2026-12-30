# TASK-054 · Preflight del pilota e verifica TEST del 30 dicembre 2026

Base Client `0f461f81357019afe1526cec3d7952676018a5b3`, sorgenti Admin
`9f5deeed79df18a766f05affd56a7709e158cd64`. REVIEW / BLOCKED.
Nessuna scrittura sul TEST condiviso. La versione Admin in esecuzione
resta da identificare.

## R13–R14 · Ricevute e sorgenti

Prima del fix, nei test con trasporto simulato il runner accettava anche
una ricevuta non emessa dal processo appena eseguito. A parità di commit,
una modifica ai sorgenti durante la build arrivava al controllo del bundle.
Il runner confronta ora l'unica emissione del validatore con il file privato,
il tipo di controllo, la finestra temporale, i metadati della connessione e
le impronte di manifest, configurazione e sorgenti. Le fasi `prepare`,
`run` e `verify` richiedono controlli nuovi di identità e schema.
Dopo la build il runner ricontrolla i sorgenti Dart, i supporti del pilota
e `pubspec.lock` prima di installare. La revoca sull'installazione originale
resta disponibile a parità di manifest, configurazione e commit. Conservare i casi già iniziati e i loro journal.

| Verifica | Esito | Perimetro |
|---|---|---|
| `python3 -B scripts/test-ordine-test.py` | PASS 15, exit 0 | Regressioni su emissione, tempo, alterazioni, fasi e revoca |
| `python3 -B scripts/test-backend-compatibility.py` | PASS 30, exit 0 | Validatore e profili, senza autenticazione remota |
| `python3 -B scripts/check-backend-compatibility.py --source-only` | PASS 57 RPC, exit 0 | Contratto e sorgenti |
| Riesame tecnico indipendente | APPROVED | Due reviewer, corretto e riesaminato il rilievo P2 sui sorgenti. Profili diretto e pooler con processi simulati |

## R01 · Contratto e dati

- Controllo del profilo locale BLOCKED, exit 2. Manca la voce privata del
  ruolo readonly. Login, identità PostgreSQL, seconda sessione indipendente
  e controllo ufficiale live NOT_RUN.
- Metadati del connettore TEST delle 05:51 UTC e confronto con
  `scripts/check-backend-compatibility.py --snapshot` FAIL, exit 1.
  Conformi 32/57 RPC, 1/2 indici e 13/17 revisioni canoniche su 208.
  Mancano tra l'altro `customer_checkout_quote_create_v2` e
  `customer_notification_events_safe_dedup_idx`. Alle 06:03 UTC erano
  invariati il digest dei 100 oggetti osservati e le due unità 140F.
  I tre cron di promozioni, preventivi e hold erano attivi ogni minuto.
  Nessuna equivalenza acquisita. La verifica dei 162 oggetti dopo
  riconciliazione resta da eseguire sul target.
- TASK-032, replica locale effimera con 217 migrazioni e dati sintetici.
  Due cicli dello script Admin originale restituiscono successo ma lasciano
  quattro notifiche senza ordine sullo schema completo, due di conferma e due
  di pagamento. In un terzo ciclo la pulizia fallita viene ignorata, exit 0
  con ordine residuo. Questo riproduce il meccanismo. La provenienza delle
  due righe storiche sul TEST con schema diverso richiede conferma separata.
  Preservare entrambe. Nessun delta applicabile sulla sola correlazione.

## R01, R07, R23 · Negozio guest

Lettura remota con adapter Client senza cache alle 06:03 UTC, PASS exit 0.
Quattro prodotti a catalogo, due in evidenza e un risultato per `cafe`.
Coerenti ID, prezzo, versione e immagine fra elenco, ricerca, Home e
dettaglio per il prodotto verificato. WebP e digest validi. Zero offerte e
zero risultati disponibili scontati. La lettura anonima delle 05:49 UTC
ha restituito zero punti, zone e slot. Preparazione del negozio FAIL, exit 1. Occorrono una promozione attiva
e le due modalità prenotabili. I sei smoke Android/iOS restano NOT_RUN
in questo ciclo. I [sei FAIL precedenti](controllo-2026-12-29.md) sono
ancora pertinenti. Nessun caso autenticato avviato.

Restano validi i limiti della [matrice del pilota](pilota-2026-12-28.md).
Riprendere dall'identità readonly e dalla verifica delle relazioni.
Tenere distinti consenso sulle equivalenze, trattamento dei dati,
ripristino e finestra operatore. Il pilota richiede il gate ufficiale
superato, fixture isolate e login Google sul dispositivo dedicato.
