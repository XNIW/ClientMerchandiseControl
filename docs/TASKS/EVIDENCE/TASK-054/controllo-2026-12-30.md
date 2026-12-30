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

## R07 · Rifiuto del preventivo v2

Su Supabase locale con 217 migrazioni Admin, la RPC reale ha assegnato
l'ultima capacità ad A (preventivo di 1.100 CLP). A B ha restituito
`temporarilyUnavailable`, poi `unsupported` con il punto disabilitato.
Un solo preventivo e zero ordini. La transazione di prova è stata annullata.

Il Client classificava entrambi come errori inattesi. Ora distingue i due
esiti solo nella risposta minima della creazione v2. Permette di cambiare
fascia o destinazione e impedisce di riutilizzare la destinazione respinta
alla riapertura. Per sbloccarla occorre una scelta successiva comprovata
da `selectedAt`, anche se la versione del contesto riparte da 1.
Le letture autenticate di contesti salvati prive dell'istante valido sono
rifiutate. La preview continua a funzionare senza questo campo.

`flutter test --no-pub --reporter expanded test/features/checkout/ test/features/delivery_context/`
PASS, 228 test, exit 0 dopo riproduzione su parser e schermate in spagnolo.
Il manifest cambia le due impronte dei consumer. Invariati RPC e registro.
Solo le bozze con un rifiuto pendente usano la riga v6. Un downgrade al
lettore precedente rende il contenitore v5 con tali righe illeggibile
fino al superamento del rifiuto nella versione aggiornata. Conservare il
journal. Il vincolo Admin per il cambio di orario a parità di slot resta
separato. Non è stato applicato alcun aggiornamento SQL condiviso.

Riesame indipendente del diff dei 12 file e dei log, APPROVED tecnico
da due reviewer dopo le correzioni. Review integrata BLOCKED.
