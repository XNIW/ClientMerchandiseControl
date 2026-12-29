# TASK-054 — Verifica Storefront del 29 dicembre

Base Client `8cbfb216`, sorgenti Admin `9f5deeed`. Integra la
[matrice del pilota](pilota-2026-12-28.md). Review integrata BLOCKED.

## R01, R07, R13–14 e R23 su TEST condiviso

- PASS per il solo controllo sorgenti con
  `python3 -B scripts/check-backend-compatibility.py --source-only` (0).
  FAIL sullo snapshot ottenuto dal connettore readonly con la query
  `--emit-sql` e verificato con `--snapshot` (1). Alle 00:01 UTC erano
  presenti 32/57 RPC, 1/2 indici, 13/17 revisioni su 208 registrazioni.
  Manca ancora `customer_checkout_quote_create_v2`. Le due unità 140F
  corrispondono alla base osservata. Nessuna equivalenza acquisita.
- Due eventi di stato distinti, zero corrispondenze con ordini ed eventi
  sorgente anche in una nuova transazione di sola lettura con scansioni
  sequenziali e senza filtraggio RLS. Le cinque chiavi esterne risultano
  validate. Conservare i dati e verificare indipendentemente i riferimenti.
  Accesso via servizio PostgreSQL BLOCKED prima del login (2, credenziale
  locale assente), controllo ufficiale `--live` NOT_RUN. Nessun intervento
  su registro, dati o cron. Il delta per zero notifiche è inapplicabile.
- Il repository Dart guest ha ottenuto quattro prodotti, una risposta di
  ricerca e un dettaglio con ID, prezzo, versione e digest WebP coerenti (0).
  FAIL per la preparazione del negozio (1). Due prodotti in evidenza,
  nessuna offerta o sconto, nessun punto, zona o slot. Nessun invio al
  TEST condiviso. Conteggi prima, commit e replay NOT_RUN.

## Nuove prove native

Emulatore Android API 35 in sola lettura e iPhone 17 Pro Max simulato
con iOS 26.1. Installazione guest separata, OAuth e Maps disattivati.
Prove indipendenti via `flutter test --no-pub -d "$device"
--dart-define-from-file="$G" "integration_test/${target}_test.dart"`
con configurazione privata guest. I singoli esiti sono identici sui due
sistemi. Le prove con provider simulato sono distinte dalle letture TEST.

| Target | Esito Android e iOS | Riscontro |
|---|---|---|
| storefront_featured_live_smoke | PASS (0) | Immagini e prodotti in evidenza |
| storefront_home_live_smoke | FAIL (1) | Offerte vuote |
| storefront_discovery_live_smoke | FAIL (1) | Ricerca eseguita, disponibilità e sconti insieme senza prodotti, risposta remota |
| customer_checkout_slots_live_smoke | FAIL (1) | 0 punti, zone e slot. Android 695 ms, iOS 450 ms |
| storefront_catalog_live_smoke | PASS (0) | Immagine, filtro categoria e prodotti della categoria |
| storefront_product_detail_live_smoke | PASS (0) | Prodotto pubblicato e indisponibilità senza esporre ID |
| storefront_favorites_live_smoke | PASS (0) | Salvataggio, chiusura, riapertura nello stesso processo e rimozione |
| backend_readiness_smoke | PASS (0) | Health e navigazione guest |
| customer_device_flow | PASS (0) | Consenso, rotazione e revoca solo con fixture |

Il primo controllo di rilascio Android (1) ha visto ancora la voce ADB
dopo l'uscita del processo. Due successive verifiche (0) confermano
assenza del seriale, porte e AVD liberi. Su iOS il controllo preliminare
ha protetto un'installazione esistente sul simulatore principale. Usato
il secondo simulatore libero e verificata la dismissione dell'app di prova.

Gate locali di `scripts/check.sh` eseguiti in sequenza, suddivisi per
isolare le build in una cartella temporanea con sorgenti verificati.
Host PASS (0), 1.463 test ordinari, cinque serie di 14 prove di resilienza
e 12 di prestazione. Su 25.000 prodotti e 250 categorie la ricerca
selettiva nella cache ha p95 di 1.516 µs. APK debug e quattro test nativi
Android PASS (0). Debug iOS simulatore PASS (0) con Xcode 27.3 e override
15.0 solo per il simulatore. Minimo di progetto invariato. Avvisi su Java
8 obsoleto, Kotlin e supporto SwiftPM del plugin Maps.

## R09, R23 e R28 sul Client

Su Home, catalogo e dettaglio un errore HTTP poteva essere mostrato come
ritiro. Il dettaglio riproduce 403, 404 per RPC mancante, 429 e 503 con
il trasporto di prova. Ora si può riprovare. Resta distinta la risposta
esplicita di indisponibilità del dominio. Otto regressioni riprodotte (1).

Gli smoke attendono la risposta remota anche se la cache ha già popolato
la schermata. La prova dei preferiti attende il salvataggio, chiude il
database temporaneo e lo riapre senza toccare quello dell'utente. La
prova R28 controlla il consenso con provider simulato. APNs e FCM NOT_RUN.

Prove host PASS, 75 test (0). Comando dalla radice con dipendenze disponibili.

```bash
flutter test --no-pub --reporter expanded --concurrency=2 \
  test/features/product_detail/presentation/product_detail_screen_test.dart \
  test/features/catalog/application/catalog_controller_test.dart \
  test/features/home/application/home_controller_test.dart \
  test/features/storefront/cache/storefront_cache_controller_test.dart \
  test/features/favorites/favorites_screen_test.dart \
  test/features/product_detail/application/product_detail_controller_test.dart \
  test/features/storefront/data/supabase_storefront_repository_test.dart
```

Due avvisi Drift nel test di isolamento dei preferiti. La fixture conserva
aperto il database in memoria mentre lo smoke apre e riapre il file
temporaneo separato. La prova verifica che il preferito preesistente
conservi identificativo e data anche dopo l'errore simulato di riapertura.

Due riesami tecnici indipendenti sul diff Client, APPROVED dopo i fix.
Per riprendere servono la verifica readonly, una decisione sulla provenienza,
il riscontro sui dati, ripristino dimostrato e finestra autorizzata, quindi
negozi sintetici e login Google con callback verificato.
