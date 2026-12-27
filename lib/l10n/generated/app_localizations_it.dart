// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Italian (`it`).
class AppLocalizationsIt extends AppLocalizations {
  AppLocalizationsIt([String locale = 'it']) : super(locale);

  @override
  String get backendNotConfigured =>
      'Backend non configurato: modalità development offline.';

  @override
  String get backendChecking => 'Verifica della connessione al negozio…';

  @override
  String get backendOffline =>
      'Connessione assente. Puoi continuare a esplorare e riprovare.';

  @override
  String get backendUnavailable => 'Il negozio non è disponibile al momento.';

  @override
  String get backendAuthenticationRequired =>
      'Accedi da Account per continuare.';

  @override
  String get backendRetry => 'Riprova';

  @override
  String storefrontCacheFresh(String date) {
    return 'Copia salvata aggiornata il $date.';
  }

  @override
  String storefrontCacheStale(String date) {
    return 'Copia salvata del $date. Prezzi e disponibilità potrebbero essere cambiati.';
  }

  @override
  String get storefrontCacheRefreshing => 'Aggiornamento in background…';

  @override
  String get navigationHome => 'Home';

  @override
  String get navigationCatalog => 'Catalogo';

  @override
  String get navigationOrders => 'Ordini';

  @override
  String navigationCartBadge(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Carrello, $count prodotti',
      one: 'Carrello, 1 prodotto',
      zero: 'Carrello, nessun prodotto',
    );
    return '$_temp0';
  }

  @override
  String navigationOrdersBadge(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ordini, $count ordini attivi',
      one: 'Ordini, 1 ordine attivo',
      zero: 'Ordini, nessun ordine attivo',
    );
    return '$_temp0';
  }

  @override
  String get navigationCart => 'Carrello';

  @override
  String get navigationAccount => 'Account';

  @override
  String get homeTitle => 'Home';

  @override
  String get homeFoundationMessage =>
      'Presto potrai scoprire qui le novità del negozio.';

  @override
  String get catalogTitle => 'Catalogo';

  @override
  String get catalogFoundationMessage =>
      'Il catalogo sarà presto disponibile qui.';

  @override
  String get cartTitle => 'Carrello';

  @override
  String get cartFoundationMessage =>
      'Il carrello sarà disponibile quando potrai scegliere i prodotti.';

  @override
  String get accountTitle => 'Account';

  @override
  String get accountFoundationMessage =>
      'Potrai accedere al tuo account quando questa funzione sarà disponibile.';

  @override
  String get homeWelcomeTitle => 'Tutto pronto per iniziare a esplorare';

  @override
  String get homeWelcomeMessage =>
      'Scopri le sezioni del negozio mentre prepariamo il catalogo.';

  @override
  String get homeSearchLabel => 'Cerca nel negozio';

  @override
  String get homeSearchHint => 'Cosa stai cercando?';

  @override
  String get homeSelectedStore => 'Negozio selezionato';

  @override
  String get homeDeliveryDestination => 'Destinazione di consegna';

  @override
  String get homeStoreContextFallback => 'Disponibilità confermata dal negozio';

  @override
  String get homeActiveOrderTitle => 'Ordine attivo';

  @override
  String homeActiveOrderSemantics(String code, String status) {
    return 'Ordine attivo $code, stato $status';
  }

  @override
  String get homeCategoriesTitle => 'Esplora per categoria';

  @override
  String get homeCategoriesMessage =>
      'Le categorie appariranno quando il catalogo sarà disponibile.';

  @override
  String get homeExploreCategories => 'Vedi categorie';

  @override
  String get homeOffersTitle => 'Offerte';

  @override
  String get homeOffersEmptyTitle => 'Offerte, prossimamente';

  @override
  String get homeOffersEmptyMessage =>
      'Qui mostreremo offerte reali quando saranno disponibili.';

  @override
  String get homeFeaturedTitle => 'Prodotti in evidenza';

  @override
  String get homeFeaturedEmptyTitle => 'In evidenza, prossimamente';

  @override
  String get homeFeaturedEmptyMessage =>
      'Questa sezione mostrerà prodotti reali quando il catalogo sarà disponibile.';

  @override
  String get homeExploreCatalog => 'Esplora catalogo';

  @override
  String get homeLoadingTitle => 'Caricamento del negozio';

  @override
  String get homeLoadingMessage =>
      'Stiamo preparando categorie, offerte e prodotti in evidenza.';

  @override
  String get homeLoadErrorTitle => 'Non è stato possibile caricare il negozio';

  @override
  String get homeLoadErrorMessage => 'Controlla la connessione e riprova.';

  @override
  String get homeUnavailableTitle => 'Il negozio non è disponibile';

  @override
  String get homeUnavailableMessage =>
      'Il catalogo pubblico non è disponibile in questo momento.';

  @override
  String get homeImageUnavailable => 'Immagine non disponibile';

  @override
  String homePreviousPrice(String price) {
    return 'Prima $price';
  }

  @override
  String homeDiscountPercent(String percent) {
    return 'Sconto del $percent%';
  }

  @override
  String get catalogSearchLabel => 'Cerca nel catalogo';

  @override
  String get catalogSearchHint => 'Cerca prodotti o categorie';

  @override
  String get catalogSearchMinimum =>
      'Inserisci almeno 2 caratteri per cercare.';

  @override
  String get catalogClearSearch => 'Cancella ricerca';

  @override
  String get catalogFilterLabel => 'Filtra';

  @override
  String get catalogSortLabel => 'Ordina';

  @override
  String get catalogControlsUnavailable =>
      'Ricerca, filtri e ordinamento saranno disponibili nel prossimo passaggio.';

  @override
  String get catalogFiltersLabel => 'Filtri del catalogo';

  @override
  String catalogLoadedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count prodotti caricati',
      one: '1 prodotto caricato',
      zero: 'Nessun prodotto caricato',
    );
    return '$_temp0';
  }

  @override
  String get catalogShowFilters => 'Mostra filtri';

  @override
  String get catalogHideFilters => 'Nascondi filtri';

  @override
  String get catalogFiltersUnavailableDuringSearch =>
      'Durante la ricerca puoi filtrare per categoria. Cancella la ricerca per usare disponibilità, sconti o ordinamento.';

  @override
  String get catalogAvailabilityLabel => 'Disponibilità';

  @override
  String get catalogAvailabilityAll => 'Tutta';

  @override
  String get catalogAvailabilityAvailable => 'Disponibile';

  @override
  String get catalogAvailabilityLowStock => 'Poche unità';

  @override
  String get catalogAvailabilityUnavailable => 'Non disponibile';

  @override
  String get catalogAvailabilityReservationOnly => 'Solo prenotazione';

  @override
  String get catalogAvailabilityPickupOnly => 'Solo ritiro';

  @override
  String get catalogAvailabilityDeliveryOnly => 'Solo consegna';

  @override
  String get catalogDiscountedOnly => 'Solo con sconto';

  @override
  String get catalogSortCatalog => 'Ordine del catalogo';

  @override
  String get catalogSortName => 'Nome';

  @override
  String get catalogSortPriceAscending => 'Prezzo: dal più basso';

  @override
  String get catalogSortPriceDescending => 'Prezzo: dal più alto';

  @override
  String get catalogResetFilters => 'Reimposta filtri';

  @override
  String get productDetailTitle => 'Dettaglio prodotto';

  @override
  String get productDetailLoading => 'Caricamento prodotto';

  @override
  String get productDetailUnavailableTitle => 'Prodotto non disponibile';

  @override
  String get productDetailUnavailableMessage =>
      'Questo prodotto non è pubblicato o non è più disponibile.';

  @override
  String get productDetailOfflineTitle => 'Sei offline';

  @override
  String get productDetailOfflineMessage =>
      'Connettiti a internet per caricare il dettaglio aggiornato.';

  @override
  String get productDetailErrorTitle =>
      'Non è stato possibile caricare il prodotto';

  @override
  String get productDetailErrorMessage =>
      'Riprova. Non sono stati mostrati dati incompleti.';

  @override
  String get productDetailDescriptionLabel => 'Descrizione';

  @override
  String get productDetailNoDescription =>
      'Non è disponibile una descrizione pubblica.';

  @override
  String get productDetailCategoryLabel => 'Categoria';

  @override
  String get productDetailBrandLabel => 'Marca';

  @override
  String get productDetailPriceLabel => 'Prezzo';

  @override
  String productDetailSavings(String amount) {
    return 'Risparmi $amount';
  }

  @override
  String productDetailImagePosition(int current, int total) {
    return 'Immagine $current di $total';
  }

  @override
  String get productDetailAvailabilityLabel => 'Disponibilità commerciale';

  @override
  String get productDetailFulfillmentLabel => 'Opzioni di acquisto';

  @override
  String get productDetailPickup => 'Ritiro in negozio';

  @override
  String get productDetailDelivery => 'Consegna';

  @override
  String get productDetailReservation => 'Prenotazione';

  @override
  String get productDetailPromotionLabel => 'Promozione attiva';

  @override
  String get catalogCategoriesLabel => 'Categorie';

  @override
  String get catalogAllCategories => 'Tutti';

  @override
  String get catalogLoadingMore => 'Caricamento di altri prodotti';

  @override
  String get catalogLoadMoreError =>
      'Non è stato possibile caricare altri prodotti';

  @override
  String get catalogConnectingTitle => 'Preparazione del catalogo';

  @override
  String get catalogConnectingMessage =>
      'Stiamo verificando se il negozio è disponibile.';

  @override
  String get catalogEmptyTitle => 'Nessun prodotto pubblicato';

  @override
  String get catalogEmptyMessage =>
      'Prova un\'altra categoria o torna più tardi.';

  @override
  String get catalogOfflineTitle => 'Sei offline';

  @override
  String get catalogOfflineMessage =>
      'Controlla la connessione e riprova. Il resto dell\'app rimane disponibile.';

  @override
  String get catalogUnavailableTitle => 'Il negozio non è disponibile';

  @override
  String get catalogUnavailableMessage =>
      'Al momento non possiamo preparare il catalogo pubblico.';

  @override
  String get catalogRetryTitle => 'Non è stato possibile verificare il negozio';

  @override
  String get catalogRetryMessage =>
      'Riprova. Puoi anche continuare a esplorare le altre sezioni.';

  @override
  String get cartEmptyTitle => 'Il carrello è vuoto';

  @override
  String get cartEmptyMessage =>
      'Quando il catalogo sarà disponibile, potrai aggiungere qui i prodotti.';

  @override
  String get cartExploreCatalog => 'Esplora catalogo';

  @override
  String get accountGuestTitle => 'Il tuo account';

  @override
  String get accountGuestBenefit =>
      'Accedi per usare le funzioni personali. Puoi continuare a esplorare senza account.';

  @override
  String get accountContinueWithGoogle => 'Continua con Google';

  @override
  String get accountGoogleComingSoon =>
      'L\'accesso con Google sarà disponibile prossimamente.';

  @override
  String get accountBrowseAsGuest => 'Continua come ospite';

  @override
  String get accountAuthenticatedTitle => 'Accesso effettuato';

  @override
  String get accountNameFallback => 'Cliente';

  @override
  String get accountEmailFallback => 'Email non disponibile';

  @override
  String get accountSessionActive => 'La sessione è attiva.';

  @override
  String get accountLogout => 'Esci';

  @override
  String get accountPersonalSettingsTitle => 'Profilo, indirizzi e privacy';

  @override
  String get accountPersonalSettingsDescription =>
      'Gestisci identità, lingua, indirizzi e dati Storefront.';

  @override
  String get accountNotificationsDescription =>
      'Scegli come ricevere aggiornamenti reali sugli ordini.';

  @override
  String get accountOpenSourceLicenses => 'Licenze open source';

  @override
  String get accountOpenSourceLicensesDescription =>
      'Consulta le licenze del software incluso in questa app.';

  @override
  String get accountSigningInTitle => 'Apertura dell\'accesso sicuro';

  @override
  String get accountSigningInMessage =>
      'Completa l\'accesso nel browser e torna all\'app.';

  @override
  String get accountCancelSignIn => 'Annulla accesso';

  @override
  String get accountCancellingTitle => 'Annullamento dell\'accesso';

  @override
  String get accountCancellingMessage =>
      'Stiamo chiudendo in sicurezza questo tentativo di accesso.';

  @override
  String get accountCancelledTitle => 'Accesso annullato';

  @override
  String get accountCancelledMessage =>
      'Il tuo account non è stato modificato. Puoi riprovare.';

  @override
  String get accountRetry => 'Riprova';

  @override
  String get accountAuthErrorTitle => 'Accesso non riuscito';

  @override
  String get accountConfigurationErrorTitle => 'Accesso non disponibile';

  @override
  String get accountSigningOut => 'Uscita in corso…';

  @override
  String get accountAuthOffline => 'Controlla la connessione e riprova.';

  @override
  String get accountAuthProviderUnavailable =>
      'Google non è disponibile al momento. Riprova più tardi.';

  @override
  String get accountAuthBrowserLaunchFailed =>
      'Non è stato possibile aprire il browser.';

  @override
  String get accountAuthInvalidCallback =>
      'Il ritorno di accesso non era valido. Avvia un nuovo tentativo.';

  @override
  String get accountAuthSessionExpired =>
      'La sessione è terminata. Puoi accedere di nuovo.';

  @override
  String get accountAuthSecureStorageUnavailable =>
      'Questo dispositivo non può proteggere la sessione in modo sicuro.';

  @override
  String get accountAuthConfiguration =>
      'L\'accesso Google non è configurato per questo ambiente.';

  @override
  String get accountAuthUnexpected =>
      'Si è verificato un problema inatteso. Puoi riprovare.';

  @override
  String accountAvatarLabel(String name) {
    return 'Avatar di $name';
  }

  @override
  String get storefrontComingSoonLabel => 'Prossimamente';

  @override
  String get favoritesTitle => 'Preferiti';

  @override
  String get favoritesOpen => 'Vedi preferiti';

  @override
  String get favoritesEmptyTitle => 'Non hai ancora preferiti';

  @override
  String get favoritesEmptyMessage =>
      'Salva i prodotti per ritrovarli rapidamente, anche offline.';

  @override
  String get favoritesErrorTitle => 'Impossibile aprire i preferiti';

  @override
  String get favoritesErrorMessage =>
      'Riprova. Le selezioni restano su questo dispositivo.';

  @override
  String get favoriteAdd => 'Aggiungi ai preferiti';

  @override
  String get favoriteRemove => 'Rimuovi dai preferiti';

  @override
  String get favoriteAdded => 'Prodotto aggiunto ai preferiti.';

  @override
  String get favoriteRemoved => 'Prodotto rimosso dai preferiti.';

  @override
  String get favoriteUnavailableTitle => 'Prodotto non disponibile';

  @override
  String get favoriteUnavailableMessage =>
      'Puoi conservare questo preferito o rimuoverlo dalla lista.';

  @override
  String get productShare => 'Condividi prodotto';

  @override
  String productShareText(String name, String uri) {
    return 'Guarda $name su Merchandise Control:\n$uri';
  }

  @override
  String get productShareError =>
      'Impossibile aprire le opzioni di condivisione.';

  @override
  String get customerAccountLoading => 'Caricamento dei dati dell\'account';

  @override
  String get customerAccountRetry => 'Riprova';

  @override
  String get customerAccountOffline =>
      'Sei offline. I dati già caricati restano visibili; riconnettiti prima di salvare modifiche.';

  @override
  String get customerAccountUnauthorized =>
      'La sessione non consente più questa operazione. Accedi di nuovo.';

  @override
  String get customerAccountInvalid =>
      'Controlla i dati inseriti prima di continuare.';

  @override
  String get customerAccountConflict =>
      'I dati sono cambiati altrove. Aggiorna e riprova.';

  @override
  String get customerAccountTimeout =>
      'L\'operazione ha impiegato troppo tempo. Puoi riprovare senza duplicarla.';

  @override
  String get customerAccountUnavailable =>
      'I dati dell\'account non sono disponibili al momento.';

  @override
  String get customerAccountUnexpected =>
      'Impossibile completare l\'operazione. Le modifiche non vengono mostrate come confermate.';

  @override
  String get customerProfileTitle => 'Profilo';

  @override
  String get customerProfileDescription =>
      'Scegli come apparire e la lingua usata dall\'app.';

  @override
  String get customerProfileNameLabel => 'Nome visualizzato';

  @override
  String get customerProfileNameHint => 'Facoltativo';

  @override
  String get customerProfileLanguageLabel => 'Lingua';

  @override
  String get customerProfileLanguageEsCl => 'Español (Chile)';

  @override
  String get customerProfileLanguageIt => 'Italiano';

  @override
  String get customerProfileLanguageEn => 'English';

  @override
  String get customerProfileLanguageZhHans => '简体中文';

  @override
  String get customerProfileSave => 'Salva profilo';

  @override
  String get customerProfileSaved => 'Profilo salvato.';

  @override
  String get customerProfileDeleted =>
      'I dati pubblici del profilo sono stati reimpostati.';

  @override
  String get customerProfileResetTitle => 'Reimposta profilo';

  @override
  String get customerProfileResetMessage =>
      'Verranno rimossi nome, lingua e consenso salvati nel profilo. Indirizzi e accesso resteranno invariati.';

  @override
  String get customerProfileResetAction => 'Reimposta';

  @override
  String get customerAddressesTitle => 'Indirizzi';

  @override
  String get customerAddressesDescription =>
      'Salva i dati postali per usarli in seguito. La disponibilità della consegna viene verificata al checkout.';

  @override
  String get customerAddressesEmptyTitle => 'Nessun indirizzo salvato';

  @override
  String get customerAddressesEmptyMessage =>
      'Aggiungi un indirizzo quando vuoi preparare una consegna.';

  @override
  String get customerAddressAdd => 'Aggiungi indirizzo';

  @override
  String get customerAddressEdit => 'Modifica indirizzo';

  @override
  String get customerAddressDeleteTitle => 'Elimina indirizzo';

  @override
  String customerAddressDeleteMessage(String label) {
    return 'Eliminare l\'indirizzo “$label”?';
  }

  @override
  String get customerAddressDeleteAction => 'Elimina';

  @override
  String get customerAddressSaved => 'Indirizzo salvato.';

  @override
  String get customerAddressDeleted => 'Indirizzo eliminato.';

  @override
  String get customerAddressDefault => 'Predefinito';

  @override
  String get customerAddressSetDefault => 'Imposta come predefinito';

  @override
  String get customerAddressDefaultChanged =>
      'Indirizzo predefinito aggiornato.';

  @override
  String get customerAddressLabel => 'Etichetta';

  @override
  String get customerAddressRecipient => 'Nome del destinatario';

  @override
  String get customerAddressPhone => 'Telefono del destinatario (E.164)';

  @override
  String get deliveryContextTitle => 'Dove vuoi ricevere l’ordine?';

  @override
  String get deliveryContextDelivery => 'Consegna';

  @override
  String get deliveryContextPickup => 'Ritiro';

  @override
  String get deliveryContextCurrent => 'Selezione attuale';

  @override
  String get deliveryContextUseLocation => 'Usa la mia posizione';

  @override
  String get deliveryContextLocationRationaleTitle =>
      'Usa la posizione una sola volta';

  @override
  String get deliveryContextLocationRationale =>
      'Chiederemo il permesso dopo la conferma ed effettueremo una sola lettura. Nessun uso in background o per analytics.';

  @override
  String get deliveryContextLocationContinue => 'Continua';

  @override
  String get deliveryContextLocationUnavailable =>
      'La posizione non è disponibile. Puoi cercare o inserire manualmente l’indirizzo.';

  @override
  String get deliveryContextSearch => 'Cerca indirizzo';

  @override
  String get deliveryContextSearchHint => 'Via, numero o zona';

  @override
  String get deliveryContextSearchUnavailable =>
      'La ricerca del provider non è configurata. L’inserimento manuale resta disponibile.';

  @override
  String get deliveryContextSaved => 'Indirizzi salvati';

  @override
  String get deliveryContextRecent => 'Indirizzi recenti';

  @override
  String get deliveryContextAdd => 'Aggiungi indirizzo';

  @override
  String get deliveryContextSignInToSave => 'Accedi per salvare un indirizzo.';

  @override
  String get deliveryContextGuestCommune => 'Comune di consegna';

  @override
  String get deliveryContextCheckArea => 'Verifica copertura';

  @override
  String get deliveryContextPickupPoints => 'Punti di ritiro';

  @override
  String get deliveryContextSelect => 'Seleziona';

  @override
  String get deliveryContextSelected => 'Selezionato';

  @override
  String get deliveryContextServiceable => 'Indirizzo coperto';

  @override
  String get deliveryContextUnsupported => 'Indirizzo non coperto';

  @override
  String get deliveryContextInvalid => 'Seleziona un indirizzo o punto valido';

  @override
  String get deliveryContextTemporarilyUnavailable =>
      'Nessuna fascia disponibile al momento';

  @override
  String deliveryContextEstimatedFee(String fee) {
    return 'Consegna stimata: $fee';
  }

  @override
  String deliveryContextEarliestSlot(String slot) {
    return 'Prima fascia: $slot';
  }

  @override
  String get deliveryContextOffline =>
      'Contesto salvato visualizzato. Sarà rivalidato alla riconnessione.';

  @override
  String get deliveryContextRetry => 'Riprova';

  @override
  String get deliveryContextManualFallback =>
      'L’indirizzo può essere inserito e verificato anche senza mappa.';

  @override
  String get notificationsTitle => 'Notifiche';

  @override
  String get notificationsAll => 'Tutte';

  @override
  String get notificationsOrders => 'Ordini';

  @override
  String get notificationsPayments => 'Pagamenti';

  @override
  String get notificationsSupport => 'Assistenza';

  @override
  String get notificationsMarkAllRead => 'Segna tutte come lette';

  @override
  String get notificationsEmptyTitle => 'Nessuna notifica';

  @override
  String get notificationsEmptyMessage =>
      'Gli aggiornamenti su ordini, pagamenti e assistenza appariranno qui.';

  @override
  String get notificationsOffline => 'Notifiche salvate mostrate offline.';

  @override
  String get notificationsLoadMore => 'Carica altro';

  @override
  String get notificationsUnread => 'Non letta';

  @override
  String get notificationOrderTitle => 'Aggiornamento ordine';

  @override
  String get notificationOrderBody =>
      'È disponibile un nuovo aggiornamento sul tuo ordine.';

  @override
  String get notificationPaymentTitle => 'Aggiornamento pagamento';

  @override
  String get notificationPaymentBody =>
      'Lo stato di pagamento dell’ordine è cambiato.';

  @override
  String get notificationSupportTitle => 'Aggiornamento assistenza';

  @override
  String get notificationSupportBody =>
      'È disponibile un nuovo aggiornamento sulla richiesta.';

  @override
  String get notificationSystemTitle => 'Informazioni negozio';

  @override
  String get notificationSystemBody =>
      'È disponibile un aggiornamento importante del negozio.';

  @override
  String get customerAddressLine1 => 'Indirizzo';

  @override
  String get customerAddressLine2 =>
      'Interno, ufficio o riferimento (facoltativo)';

  @override
  String get customerAddressCommune => 'Comune';

  @override
  String get customerAddressRegion => 'Regione';

  @override
  String get customerAddressPostalCode => 'Codice postale (facoltativo)';

  @override
  String get customerAddressCountryCode => 'Codice paese';

  @override
  String get customerAddressInstructions =>
      'Istruzioni di consegna (facoltative)';

  @override
  String customerAddressSemantics(
    String label,
    String address,
    String commune,
  ) {
    return 'Indirizzo $label: $address, $commune';
  }

  @override
  String get customerPrivacyTitle => 'Privacy e dati';

  @override
  String get customerPrivacyDescription =>
      'Gestisci il consenso e consulta una copia dei dati Storefront associati al tuo account.';

  @override
  String get customerPrivacyConsentTitle => 'Consenso privacy';

  @override
  String get customerPrivacyConsentDescription =>
      'Registra o revoca l\'accettazione della versione attuale. Non viene mai attivato implicitamente.';

  @override
  String get customerPrivacyConsentUpdated => 'Preferenza privacy aggiornata.';

  @override
  String get customerDataExportAction =>
      'Visualizza l\'esportazione dei miei dati';

  @override
  String get customerDataExportTitle => 'I tuoi dati Storefront';

  @override
  String get customerDeletionTitle => 'Eliminazione account';

  @override
  String get customerDeletionDescription =>
      'Puoi inviare una richiesta di eliminazione verificabile. L\'app non cancella subito l\'account.';

  @override
  String get customerDeletionPending =>
      'La richiesta è in attesa e verrà gestita secondo la politica di conservazione.';

  @override
  String get customerDeletionConfirmTitle => 'Richiedi eliminazione account';

  @override
  String get customerDeletionConfirmMessage =>
      'La richiesta verrà registrata per la revisione. La sessione resterà aperta e i dati non saranno eliminati subito.';

  @override
  String get customerDeletionRequestAction => 'Richiedi eliminazione';

  @override
  String get customerDeletionCancelAction => 'Annulla richiesta';

  @override
  String get customerDeletionRequested =>
      'Richiesta di eliminazione registrata.';

  @override
  String get customerDeletionCancelled =>
      'Richiesta di eliminazione annullata.';

  @override
  String get customerDialogCancel => 'Annulla';

  @override
  String get customerDialogSave => 'Salva';

  @override
  String get customerDialogClose => 'Chiudi';

  @override
  String get customerFieldRequired => 'Campo obbligatorio.';

  @override
  String get customerFieldInvalid => 'Controlla formato e lunghezza del campo.';

  @override
  String get customerNotificationsTitle => 'Notifiche';

  @override
  String get customerNotificationsDescription =>
      'Scegli se ricevere aggiornamenti essenziali su ordini e prenotazioni. Il permesso di sistema viene richiesto separatamente.';

  @override
  String get customerNotificationsLoading =>
      'Caricamento delle impostazioni di notifica';

  @override
  String get customerNotificationsProviderUnavailable =>
      'Le notifiche push non sono configurate in questa build. Nessun token è stato registrato e nessun permesso è stato simulato.';

  @override
  String get customerNotificationsActive =>
      'Notifiche attive e confermate dal server.';

  @override
  String get customerNotificationsNotRequested =>
      'Non hai ancora scelto se ricevere notifiche.';

  @override
  String get customerNotificationsDenied =>
      'Hai scelto di non ricevere notifiche. Puoi cambiare preferenza in qualsiasi momento.';

  @override
  String get customerNotificationsRevoked =>
      'Le notifiche sono revocate per questa installazione.';

  @override
  String get customerNotificationsPending =>
      'La modifica è salvata sul dispositivo, ma non è ancora confermata dal server.';

  @override
  String get customerNotificationsOffline =>
      'Non possiamo confermare la modifica mentre sei offline. Riprova quando torna la connessione.';

  @override
  String get customerNotificationsTimeout =>
      'Il server ha impiegato troppo tempo. Puoi riprovare senza duplicare l’operazione idempotente.';

  @override
  String get customerNotificationsUnauthorized =>
      'La sessione non consente più di aggiornare le notifiche.';

  @override
  String get customerNotificationsInvalid =>
      'La configurazione delle notifiche non è valida.';

  @override
  String get customerNotificationsConflict =>
      'L’operazione idempotente non corrisponde alla richiesta precedente. Aggiorna e riprova.';

  @override
  String get customerNotificationsUnavailable =>
      'Non è stato possibile aggiornare le notifiche. La modifica non risulta confermata.';

  @override
  String get customerNotificationsEnable => 'Attiva';

  @override
  String get customerNotificationsNotNow => 'Non ora';

  @override
  String get customerNotificationsRevoke => 'Revoca';

  @override
  String get customerNotificationsRetry => 'Riprova';

  @override
  String reservationHoldCreateAction(int quantity) {
    return 'Prenota $quantity per 15 min';
  }

  @override
  String get reservationHoldSignInAction => 'Accedi per prenotare';

  @override
  String get reservationHoldLoading =>
      'Conferma della prenotazione con il negozio';

  @override
  String get reservationHoldActive => 'Prenotazione attiva';

  @override
  String get reservationHoldExpiring => 'La prenotazione scade a breve';

  @override
  String reservationHoldRemaining(String time) {
    return 'Restano $time';
  }

  @override
  String get reservationHoldExpired =>
      'La prenotazione è scaduta e la disponibilità è tornata al negozio.';

  @override
  String get reservationHoldReleased => 'Prenotazione rilasciata.';

  @override
  String get reservationHoldConsumed =>
      'La prenotazione è già stata utilizzata.';

  @override
  String get reservationHoldReleaseAction => 'Rilascia prenotazione';

  @override
  String get reservationHoldRetryAction => 'Riprova in sicurezza';

  @override
  String get reservationHoldDismissAction => 'Chiudi stato';

  @override
  String get reservationHoldPendingRetry =>
      'L’operazione pendente conserva la stessa chiave idempotente.';

  @override
  String get reservationHoldOfflineError =>
      'Sei offline. Una nuova prenotazione non viene mostrata come confermata.';

  @override
  String get reservationHoldTimeoutError =>
      'L’esito è ambiguo. Riprova in sicurezza per conoscere lo stato autorevole.';

  @override
  String get reservationHoldUnauthorizedError =>
      'Accedi di nuovo per gestire la prenotazione.';

  @override
  String get reservationHoldInvalidError =>
      'La richiesta di prenotazione non è valida.';

  @override
  String get reservationHoldConflictError =>
      'La chiave idempotente appartiene a un’altra richiesta. Crea nuovamente la prenotazione.';

  @override
  String get reservationHoldUnavailableError =>
      'Il negozio non può più prenotare questa quantità.';

  @override
  String get reservationHoldLimitError =>
      'Hai raggiunto il limite di prenotazioni attive.';

  @override
  String get reservationHoldNotFoundError =>
      'La prenotazione non esiste più o non appartiene a questo account.';

  @override
  String get reservationHoldUnexpectedError =>
      'Non è stato possibile verificare la prenotazione. Riprova.';

  @override
  String get cartAddAction => 'Aggiungi al carrello';

  @override
  String cartAddQuantityAction(int quantity) {
    return 'Aggiungi $quantity al carrello';
  }

  @override
  String get cartAddedNotice => 'Prodotto aggiunto al carrello.';

  @override
  String get cartGuestSyncMessage =>
      'Il carrello è salvato su questo dispositivo e funziona offline.';

  @override
  String get cartAccountSyncMessage =>
      'Il carrello è associato al tuo account e validato con il negozio.';

  @override
  String cartIndicativeSubtotal(String price) {
    return 'Subtotale stimato: $price';
  }

  @override
  String cartConfirmedSubtotal(String price) {
    return 'Subtotale validato: $price';
  }

  @override
  String get cartRevalidateAction => 'Valida carrello';

  @override
  String get cartEstimatedLabel => 'Stimato';

  @override
  String get cartValidatedLabel => 'Validato';

  @override
  String get cartRetryAction => 'Riprova';

  @override
  String get cartClearAction => 'Svuota carrello';

  @override
  String get cartClearTitle => 'Svuotare il carrello?';

  @override
  String get cartClearMessage =>
      'Tutti i prodotti verranno rimossi da questo carrello.';

  @override
  String get cartRemoveAction => 'Rimuovi';

  @override
  String cartQuantityLabel(int quantity) {
    return 'Quantità: $quantity';
  }

  @override
  String get cartDecreaseQuantity => 'Riduci quantità';

  @override
  String get cartIncreaseQuantity => 'Aumenta quantità';

  @override
  String get cartGuestRejectedLine =>
      'Questo articolo non è stato aggiunto al tuo account. Puoi rimuoverlo o aggiungerlo di nuovo dal catalogo.';

  @override
  String get cartUnavailableLine => 'Questo prodotto non è più disponibile.';

  @override
  String get cartPriceChangedLine =>
      'Il prezzo è cambiato. Controlla il valore attuale.';

  @override
  String get cartPromotionChangedLine =>
      'La promozione è cambiata. Controlla il valore attuale.';

  @override
  String get cartMergedNotice =>
      'Il carrello del dispositivo è stato sincronizzato con l’account.';

  @override
  String get cartPartialMergeNotice =>
      'I prodotti disponibili sono stati sincronizzati; gli altri restano visibili per la verifica.';

  @override
  String get cartRevalidatedNotice =>
      'Prezzi e disponibilità validati dal negozio.';

  @override
  String get cartUpdatedNotice => 'Quantità aggiornata.';

  @override
  String get cartRemovedNotice => 'Prodotto rimosso dal carrello.';

  @override
  String get cartClearedNotice => 'Carrello svuotato.';

  @override
  String get cartOfflineError =>
      'Sei offline. Il carrello locale resta disponibile.';

  @override
  String get cartTimeoutError =>
      'La modifica non è confermata. Riprova dal carrello. Dopo un riavvio, verifica le quantità prima di aggiungere di nuovo.';

  @override
  String get cartUnauthorizedError =>
      'Accedi di nuovo per sincronizzare il carrello.';

  @override
  String get cartConflictError =>
      'Il carrello è cambiato altrove. Aggiorna e riprova.';

  @override
  String get cartUnavailableError =>
      'Non possiamo aggiornare il carrello in questo momento.';

  @override
  String get cartInvalidError => 'La richiesta del carrello non è valida.';

  @override
  String get cartLimitReached =>
      'Il carrello ha raggiunto il numero massimo di prodotti distinti.';

  @override
  String get cartProductUnavailable =>
      'Questo prodotto non può più essere aggiunto.';

  @override
  String get cartSignInAction => 'Accedi';

  @override
  String get cartPendingRetry =>
      'Un’operazione in sospeso può essere ripetuta in sicurezza.';

  @override
  String get cartPriceDisclaimer =>
      'Prezzi e disponibilità saranno confermati di nuovo prima della creazione dell’ordine.';

  @override
  String get cartChooseDelivery => 'Scegli consegna';

  @override
  String get cartModifyContext => 'Modifica';

  @override
  String get cartSavingsLabel => 'Risparmio';

  @override
  String cartLineSemantics(String name, int quantity, String price) {
    return '$name, quantità $quantity, $price';
  }

  @override
  String get cartCheckoutAction => 'Vai al checkout';

  @override
  String get cartSignInCheckoutAction => 'Accedi e continua';

  @override
  String get checkoutTitle => 'Checkout';

  @override
  String get checkoutStepMode => 'Modalità';

  @override
  String get checkoutStepDestination => 'Destinazione';

  @override
  String get checkoutStepSlot => 'Fascia oraria';

  @override
  String get checkoutStepReview => 'Riepilogo';

  @override
  String get checkoutStepConfirmation => 'Conferma';

  @override
  String checkoutStepProgress(int current, int total, String title) {
    return 'Passaggio $current di $total: $title';
  }

  @override
  String get checkoutAuthTitle => 'Accedi per confermare';

  @override
  String get checkoutAuthMessage =>
      'Puoi esplorare e conservare il carrello senza un account. Per validare indirizzo, prezzi e disponibilità serve la tua sessione cliente.';

  @override
  String get checkoutContinueBrowsing => 'Torna al carrello';

  @override
  String get checkoutUnavailableTitle => 'Checkout non disponibile';

  @override
  String get checkoutRetryAction => 'Riprova in sicurezza';

  @override
  String get checkoutContinueAction => 'Continua';

  @override
  String get checkoutBackAction => 'Indietro';

  @override
  String get checkoutBackToCart => 'Torna al carrello';

  @override
  String get checkoutRestartAction => 'Ricomincia';

  @override
  String get checkoutModeTitle => 'Come vuoi ricevere il tuo acquisto?';

  @override
  String get checkoutModeMessage =>
      'Mostriamo solo le modalità configurate e disponibili per questo negozio.';

  @override
  String get checkoutModePickup => 'Ritiro';

  @override
  String get checkoutModePickupDescription =>
      'Ritira l’acquisto presso un punto disponibile.';

  @override
  String get checkoutModeReservation => 'Prenotazione';

  @override
  String get checkoutModeReservationDescription =>
      'Conferma una prenotazione attiva e ritirala in negozio.';

  @override
  String get checkoutModeDelivery => 'Consegna';

  @override
  String get checkoutModeDeliveryDescription =>
      'Ricevi l’acquisto a un indirizzo in una zona di consegna attiva.';

  @override
  String get checkoutDeliveryAddressTitle => 'Indirizzo di consegna';

  @override
  String get checkoutDeliveryAddressMessage =>
      'Il negozio valida sul server indirizzo, zona e tariffa.';

  @override
  String get checkoutNoAddresses =>
      'Aggiungi un indirizzo al tuo account prima di scegliere la consegna.';

  @override
  String get checkoutManageAddresses => 'Gestisci indirizzi';

  @override
  String get checkoutUnsupportedAddress => 'Fuori dalle zone disponibili';

  @override
  String get checkoutPickupPointTitle => 'Punto di ritiro';

  @override
  String get checkoutPickupPointMessage =>
      'Scegli una sede pubblica disponibile per questa modalità.';

  @override
  String get checkoutSlotTitle => 'Fascia oraria disponibile';

  @override
  String get checkoutSlotMessage =>
      'La capacità viene verificata di nuovo durante la validazione del checkout.';

  @override
  String get checkoutSelectedSlotNotice =>
      'Fascia selezionata. Controlla l’orario definitivo nella conferma dell’ordine.';

  @override
  String get checkoutSlotName => 'Nome della fascia';

  @override
  String get checkoutRefreshSlots => 'Aggiorna fasce orarie';

  @override
  String get checkoutNoSlots =>
      'Non ci sono più fasce disponibili per questa selezione.';

  @override
  String get checkoutReviewTitle => 'Controlla la selezione';

  @override
  String get checkoutReviewMessage =>
      'Questo totale è ancora stimato. Il negozio rileggerà carrello, promozioni e disponibilità.';

  @override
  String get checkoutPaymentTitle => 'Metodo di pagamento';

  @override
  String get checkoutPaymentMessage =>
      'Scegli un metodo disponibile per questa modalità. Il negozio lo verificherà di nuovo alla creazione dell\'ordine.';

  @override
  String get checkoutPaymentPayAtPickup => 'Paga al ritiro';

  @override
  String get checkoutPaymentPayAtPickupDescription =>
      'Paga in negozio al ritiro o alla conferma della prenotazione.';

  @override
  String get checkoutPaymentCashOnDelivery => 'Pagamento alla consegna';

  @override
  String get checkoutPaymentCashOnDeliveryDescription =>
      'Paga alla ricezione dell\'ordine, solo nelle zone abilitate.';

  @override
  String get checkoutPaymentOnline => 'Pagamento online';

  @override
  String get checkoutPaymentOnlineUnavailable =>
      'Non configurato per Storefront v1.';

  @override
  String get checkoutPaymentScreenTitle => 'Pagamento';

  @override
  String get checkoutContinuePaymentAction => 'Vai al pagamento';

  @override
  String get checkoutConfirmOrderAction => 'Conferma ordine';

  @override
  String get checkoutContinueOnlineAction => 'Continua al pagamento';

  @override
  String get checkoutPaymentProcessing =>
      'Stiamo verificando lo stato del pagamento. Non avviare un secondo addebito.';

  @override
  String get checkoutViewOrderAction => 'Vedi ordine';

  @override
  String get checkoutBackHomeAction => 'Torna alla Home';

  @override
  String get checkoutPaymentRequired =>
      'Seleziona un metodo di pagamento disponibile per creare l\'ordine.';

  @override
  String get checkoutPaymentUnavailable =>
      'Nessun metodo di pagamento è disponibile per questa modalità.';

  @override
  String get checkoutPaymentMethodLabel => 'Metodo di pagamento';

  @override
  String get checkoutPaymentStatusLabel => 'Stato pagamento';

  @override
  String get checkoutPaymentStatusDueAtFulfillment =>
      'Da pagare alla consegna o al ritiro';

  @override
  String get checkoutPaymentStatusPendingProvider => 'In attesa del provider';

  @override
  String get checkoutPaymentStatusProcessing => 'In elaborazione';

  @override
  String get checkoutPaymentStatusAuthorized => 'Autorizzato';

  @override
  String get checkoutPaymentStatusCollected => 'Incassato';

  @override
  String get checkoutPaymentStatusFailed => 'Non riuscito';

  @override
  String get checkoutPaymentStatusCancelled => 'Annullato';

  @override
  String get checkoutPaymentStatusRefundPending => 'Rimborso in attesa';

  @override
  String get checkoutPaymentStatusRefundFailed => 'Rimborso non riuscito';

  @override
  String get checkoutPaymentStatusRefunded => 'Rimborsato';

  @override
  String get checkoutServerValidationNotice =>
      'Il server calcola prezzi, sconti, tariffa e totale. L’app non invia un totale autorevole.';

  @override
  String get checkoutSubtotalLabel => 'Subtotale';

  @override
  String get checkoutDeliveryFeeLabel => 'Tariffa di consegna';

  @override
  String get checkoutEstimatedTotalLabel => 'Totale stimato';

  @override
  String get checkoutAuthoritativeTotalLabel => 'Totale validato';

  @override
  String get checkoutValidateAction => 'Valida prezzi e disponibilità';

  @override
  String get checkoutConfirmationTitle => 'Conferma checkout';

  @override
  String get checkoutQuoteReadyMessage =>
      'Il negozio ha validato questo riepilogo. Confermalo prima della scadenza.';

  @override
  String get checkoutReviewChangesMessage =>
      'Sono state rilevate modifiche. Controllale e accettale esplicitamente per continuare.';

  @override
  String get checkoutConfirmedMessage => 'Riepilogo confermato dal negozio.';

  @override
  String get checkoutExpiredMessage =>
      'Questo riepilogo è scaduto. Validalo di nuovo prima di continuare.';

  @override
  String checkoutQuoteRemaining(String time) {
    return 'Questo riepilogo scade tra $time';
  }

  @override
  String get checkoutChangesTitle => 'Modifiche da controllare';

  @override
  String get checkoutConfirmAction => 'Conferma riepilogo';

  @override
  String get checkoutAcceptChangesAction => 'Accetta le modifiche e conferma';

  @override
  String get checkoutOrderDeferredNotice =>
      'Prima di creare l’ordine, il negozio rivaliderà prezzo, promozione, disponibilità e fascia oraria.';

  @override
  String get checkoutCreateOrderAction => 'Crea ordine';

  @override
  String get checkoutOrderReceiptTitle => 'Ordine confermato';

  @override
  String get checkoutOrderReceiptMessage =>
      'Abbiamo salvato l’ordine con prezzo e modalità confermati dal negozio.';

  @override
  String get checkoutOrderCodeLabel => 'Codice ordine';

  @override
  String checkoutOrderCodeSemantics(String code) {
    return 'Codice ordine $code';
  }

  @override
  String checkoutOrderConfirmedMessage(String code) {
    return 'Ordine $code confermato.';
  }

  @override
  String get checkoutOrderStatusLabel => 'Stato';

  @override
  String get checkoutOrderPlacedAtLabel => 'Creato';

  @override
  String get checkoutOrderAuthoritativeNotice =>
      'Il server ha calcolato e confermato il totale di questa ricevuta. L’ordine cliente non è una vendita fiscale.';

  @override
  String get checkoutOrderConfirmedNotice =>
      'Ordine creato e confermato dal negozio.';

  @override
  String get checkoutContinueShoppingAction => 'Continua gli acquisti';

  @override
  String get checkoutOrderStatusConfirmed => 'Confermato';

  @override
  String get checkoutOrderStatusAccepted => 'Accettato';

  @override
  String get checkoutOrderStatusRejected => 'Rifiutato';

  @override
  String get checkoutOrderStatusPreparing => 'In preparazione';

  @override
  String get checkoutOrderStatusReady => 'Pronto';

  @override
  String get checkoutOrderStatusOutForDelivery => 'In consegna';

  @override
  String get checkoutOrderStatusCompleted => 'Completato';

  @override
  String get checkoutOrderStatusCancelled => 'Annullato';

  @override
  String get checkoutRestoredNotice =>
      'Il tuo avanzamento nel checkout è stato ripristinato.';

  @override
  String get checkoutQuoteChangedNotice =>
      'Il negozio ha aggiornato il riepilogo. Controlla le modifiche.';

  @override
  String get checkoutConfirmedNotice => 'Checkout confermato.';

  @override
  String get checkoutPriceChanged => 'Il prezzo di un prodotto è cambiato.';

  @override
  String get checkoutPromotionChanged =>
      'Una promozione è cambiata o terminata.';

  @override
  String get checkoutProductUnavailable => 'Un prodotto non è più disponibile.';

  @override
  String get checkoutHoldRequired =>
      'Questa prenotazione richiede una disponibilità riservata attiva.';

  @override
  String get checkoutOfflineError =>
      'Sei offline. Conserviamo carrello e avanzamento, ma non confermiamo un nuovo checkout.';

  @override
  String get checkoutTimeoutError =>
      'La risposta è ambigua. Riprova con la stessa operazione per recuperare il risultato effettivo.';

  @override
  String get checkoutUnauthorizedError =>
      'La sessione non consente più di confermare il checkout. Accedi di nuovo.';

  @override
  String get checkoutInvalidError => 'La selezione del checkout non è valida.';

  @override
  String get checkoutUnavailableError =>
      'Il negozio non può offrire il checkout in questo momento.';

  @override
  String get checkoutConflictError =>
      'Questa operazione non corrisponde al tentativo precedente. Avvia una nuova validazione.';

  @override
  String get checkoutStaleCartError =>
      'Il carrello è cambiato. Lo aggiorniamo prima di validare di nuovo.';

  @override
  String get checkoutInvalidAddressError =>
      'L’indirizzo non esiste o non appartiene a questo account.';

  @override
  String get checkoutUnsupportedZoneError =>
      'L’indirizzo è fuori dalla zona di consegna selezionata.';

  @override
  String get checkoutSlotUnavailableError =>
      'La fascia oraria o la modalità non sono più disponibili.';

  @override
  String get checkoutPaymentUnavailableError =>
      'Il metodo di pagamento non è più disponibile. Scegli un\'opzione abilitata e riprova.';

  @override
  String get checkoutCartUnavailableError =>
      'Controlla il carrello: è vuoto o contiene prodotti non disponibili.';

  @override
  String get checkoutExpiredError =>
      'Il riepilogo è scaduto e deve essere validato di nuovo.';

  @override
  String get checkoutNotFoundError =>
      'Il riepilogo non esiste più o non appartiene a questo account.';

  @override
  String get checkoutUnexpectedError =>
      'Non è stato possibile verificare il checkout. Non mostriamo prezzi o conferme dedotte.';

  @override
  String get ordersAccountTitle => 'I miei ordini';

  @override
  String get ordersAccountDescription =>
      'Consulta stati, dettagli e ritiri o consegne dei tuoi ordini.';

  @override
  String get ordersAccountAction => 'Vedi ordini';

  @override
  String get ordersTitle => 'I miei ordini';

  @override
  String get ordersFiltersLabel => 'Filtra ordini';

  @override
  String get ordersFilterAll => 'Tutti';

  @override
  String get ordersFilterActive => 'Attivi';

  @override
  String get ordersFilterCompleted => 'Completati';

  @override
  String get ordersFilterCancelled => 'Cancellati';

  @override
  String get ordersFilterEmptyTitle => 'Nessun ordine in questo stato';

  @override
  String get ordersFilterEmptyMessage =>
      'Scegli un altro filtro o aggiorna per verificare le modifiche.';

  @override
  String get ordersActiveOrder => 'Ordine attivo';

  @override
  String get ordersRefreshTooltip => 'Aggiorna ordini';

  @override
  String get ordersLoading => 'Caricamento ordini…';

  @override
  String get ordersOffline =>
      'Sei offline. Mostriamo una copia in sola lettura salvata su questo dispositivo.';

  @override
  String get ordersEmptyTitle => 'Non hai ancora ordini';

  @override
  String get ordersEmptyMessage =>
      'Dopo aver confermato un acquisto potrai seguirlo da qui.';

  @override
  String get ordersError => 'Non è stato possibile caricare gli ordini.';

  @override
  String get ordersRetry => 'Riprova';

  @override
  String get ordersLoadMore => 'Carica altro';

  @override
  String ordersItemCount(int count) {
    return '$count prodotti';
  }

  @override
  String ordersCardSemantics(String code, String status, String total) {
    return 'Ordine $code, stato $status, totale $total.';
  }

  @override
  String ordersPlacedAt(String date) {
    return 'Creato $date';
  }

  @override
  String ordersUpdatedAt(String date) {
    return 'Aggiornato $date';
  }

  @override
  String ordersCachedAt(String date) {
    return 'Copia salvata $date';
  }

  @override
  String get ordersTotalLabel => 'Totale';

  @override
  String get ordersDetailTitle => 'Dettaglio ordine';

  @override
  String get ordersProductsTitle => 'Prodotti';

  @override
  String get ordersFulfillmentTitle => 'Modalità e fascia';

  @override
  String get ordersTimelineTitle => 'Stato dell’ordine';

  @override
  String get ordersCancelAction => 'Annulla ordine';

  @override
  String get ordersCancelConfirmTitle => 'Annullare questo ordine?';

  @override
  String get ordersCancelConfirmMessage =>
      'Il negozio verificherà nuovamente stato e termine prima di annullare. Questa azione non crea né annulla una vendita fiscale.';

  @override
  String get ordersCancelSuccess =>
      'Ordine annullato. La disponibilità riservata è stata liberata.';

  @override
  String get ordersCancelNotAllowed =>
      'Questo ordine non può più essere annullato.';

  @override
  String get ordersCancelVersionConflict =>
      'Lo stato è cambiato. Aggiorna l’ordine prima di riprovare.';

  @override
  String get ordersCancelAmbiguous =>
      'La risposta è ambigua. Conserviamo lo stesso tentativo per verificarlo in sicurezza al prossimo retry.';

  @override
  String get ordersUnauthorized =>
      'Accedi di nuovo per consultare i tuoi ordini.';

  @override
  String get ordersNotFound =>
      'L’ordine non esiste in questo negozio o non appartiene a questo account.';

  @override
  String get ordersUnexpected =>
      'Non è stato possibile verificare l’ordine. La copia salvata resta in sola lettura.';

  @override
  String ordersCancellationDeadline(String date) {
    return 'Puoi annullare entro $date';
  }

  @override
  String get ordersDetailRefresh => 'Aggiorna dettaglio';

  @override
  String get ordersBackToOrders => 'Torna ai miei ordini';

  @override
  String get deliveryTrackingTitle => 'Monitoraggio della consegna';

  @override
  String get deliveryTrackingLoading =>
      'Caricamento degli aggiornamenti sulla consegna…';

  @override
  String get deliveryTrackingUnavailable =>
      'Il monitoraggio della consegna non è disponibile in questo momento. La cronologia dell’ordine resta aggiornata.';

  @override
  String get deliveryTrackingRetry => 'Aggiorna lo stato della consegna';

  @override
  String get deliveryTrackingModeStatusOnly => 'Aggiornamenti di stato';

  @override
  String get deliveryTrackingModeExternalCarrier => 'Vettore esterno';

  @override
  String get deliveryTrackingModeLiveCourier => 'Corriere in tempo reale';

  @override
  String deliveryTrackingWindow(String start, String end) {
    return 'Consegna stimata, non garantita, tra $start e $end';
  }

  @override
  String deliveryTrackingLastUpdated(String date) {
    return 'Ultimo aggiornamento della posizione: $date';
  }

  @override
  String get deliveryTrackingLiveWaiting =>
      'La posizione in tempo reale apparirà quando il corriere avvierà la consegna.';

  @override
  String get deliveryTrackingFresh => 'La posizione si sta aggiornando';

  @override
  String get deliveryTrackingStale => 'La posizione non si sta aggiornando';

  @override
  String get deliveryTrackingEnded =>
      'La condivisione della posizione è terminata';

  @override
  String deliveryTrackingCourierLabel(String label) {
    return 'Corriere: $label';
  }

  @override
  String deliveryTrackingExternalCode(String code) {
    return 'Riferimento $code';
  }

  @override
  String get deliveryTrackingPollingFallback =>
      'Gli aggiornamenti in tempo reale si stanno riconnettendo. Lo stato della consegna viene verificato periodicamente.';

  @override
  String get deliveryTrackingOfflineCached =>
      'È mostrata l’ultima copia cifrata salvata su questo dispositivo.';

  @override
  String deliveryTrackingMapSemantics(String status, String updated) {
    return 'Mappa della consegna. $status. $updated';
  }

  @override
  String get deliveryTrackingMapRecenter => 'Ricentra la mappa della consegna';

  @override
  String get deliveryTrackingMapLoading =>
      'Caricamento della mappa della consegna';

  @override
  String get deliveryTrackingMapStoreMarker => 'Negozio';

  @override
  String get deliveryTrackingMapDestinationMarker =>
      'Destinazione della consegna';

  @override
  String get deliveryTrackingMapCourierMarker => 'Corriere';

  @override
  String get deliveryTrackingFollowAction => 'Segui consegna';

  @override
  String get deliveryTrackingInDeliveryIndicator => 'Consegna in corso';

  @override
  String get ordersReorderAction => 'Riacquista';

  @override
  String get ordersReorderTitle => 'Riacquista articoli';

  @override
  String get ordersReorderCurrentPrice => 'Prezzo attuale';

  @override
  String get ordersReorderHistoricalPrice => 'Prezzo dell’ordine';

  @override
  String get ordersReorderUnavailable => 'Non disponibile';

  @override
  String get ordersReorderApply => 'Aggiungi disponibili al carrello';

  @override
  String get ordersReorderChanged =>
      'Controlla le variazioni di prezzo o disponibilità prima di aggiungere i prodotti.';

  @override
  String get ordersReorderApplying => 'Aggiornamento del carrello…';

  @override
  String get ordersReorderResultAdded => 'Articoli aggiunti';

  @override
  String get ordersReorderResultSkipped => 'Articoli non aggiunti';

  @override
  String get ordersReorderFailure =>
      'Non è stato possibile verificare il riacquisto. Riprova.';

  @override
  String get ordersReorderOpenCart => 'Apri carrello';

  @override
  String get afterSalesTitle => 'Assistenza post-vendita';

  @override
  String get afterSalesEmpty => 'Non hai richieste di assistenza.';

  @override
  String get afterSalesCreate => 'Richiedi assistenza';

  @override
  String get afterSalesTypeOrderProblem => 'Problema con l’ordine';

  @override
  String get afterSalesTypeReturnRequest => 'Richiesta di reso';

  @override
  String get afterSalesTypeRefundRequest => 'Richiesta di rimborso';

  @override
  String get afterSalesReasonDamaged => 'Articolo danneggiato';

  @override
  String get afterSalesReasonWrongItem => 'Articolo errato';

  @override
  String get afterSalesReasonMissingItem => 'Articolo mancante';

  @override
  String get afterSalesReasonQualityIssue => 'Problema di qualità';

  @override
  String get afterSalesReasonChangedMind => 'Ho cambiato idea';

  @override
  String get afterSalesReasonDeliveryIssue => 'Problema di consegna';

  @override
  String get afterSalesReasonOther => 'Altro';

  @override
  String get afterSalesStatusSubmitted => 'Inviata';

  @override
  String get afterSalesStatusReviewing => 'In revisione';

  @override
  String get afterSalesStatusApproved => 'Approvata';

  @override
  String get afterSalesStatusRejected => 'Rifiutata';

  @override
  String get afterSalesStatusReturnRequired => 'Reso richiesto';

  @override
  String get afterSalesStatusReceived => 'Reso ricevuto';

  @override
  String get afterSalesStatusRefundPending => 'Rimborso in attesa';

  @override
  String get afterSalesStatusRefunded => 'Rimborsata';

  @override
  String get afterSalesStatusClosed => 'Chiusa';

  @override
  String get afterSalesNote => 'Nota facoltativa';

  @override
  String get afterSalesItems => 'Articoli interessati';

  @override
  String get afterSalesQuantity => 'Quantità';

  @override
  String get afterSalesSubmit => 'Invia richiesta';

  @override
  String get afterSalesCancel => 'Annulla richiesta';

  @override
  String get afterSalesTimeline => 'Cronologia';

  @override
  String get afterSalesEvidence => 'Prove allegate';

  @override
  String get afterSalesEvidenceAttach => 'Allega immagini';

  @override
  String get afterSalesEvidenceHelp =>
      'Fino a 3 immagini JPG, PNG o WebP. Le prove restano private.';

  @override
  String afterSalesEvidenceSelected(int count) {
    return '$count immagini selezionate';
  }

  @override
  String get afterSalesEvidencePickerFailure =>
      'Impossibile aprire la libreria foto.';

  @override
  String get afterSalesEvidenceUploadFailure =>
      'La richiesta è stata creata, ma una o più immagini non sono state caricate.';

  @override
  String get afterSalesFailure =>
      'Non è stato possibile completare l’operazione. Riprova.';

  @override
  String get afterSalesDestinationUnavailable =>
      'Questa richiesta di assistenza non è disponibile. Puoi consultare le altre richieste.';

  @override
  String get afterSalesBackToList => 'Vai alle richieste';

  @override
  String get afterSalesSelectItem => 'Seleziona almeno un articolo.';

  @override
  String get afterSalesCaseCode => 'Richiesta';

  @override
  String get reviewsTitle => 'Recensioni';

  @override
  String get reviewsVerified => 'Acquisto verificato';

  @override
  String reviewsCount(int count) {
    return '$count recensioni';
  }

  @override
  String get searchHistoryLoadFailed =>
      'Non è stato possibile caricare le ricerche recenti.';

  @override
  String get searchHistorySaveFailed =>
      'Non è stato possibile salvare le modifiche alle ricerche recenti.';

  @override
  String get reviewsEligibleEmpty => 'Non hai prodotti da recensire.';

  @override
  String get reviewsMineEmpty => 'Non hai ancora inviato recensioni.';

  @override
  String get afterSalesNoEligibleItems =>
      'Nessun articolo di questo ordine è disponibile per una nuova richiesta di assistenza.';

  @override
  String get deliveryContextSelectionFailed =>
      'Non è stato possibile confermare la scelta. Seleziona di nuovo la consegna o il ritiro prima di continuare.';

  @override
  String get deliveryContextPickupLoadFailed =>
      'Non è stato possibile caricare i punti di ritiro.';

  @override
  String get checkoutCheckOrder => 'Verifica il mio ordine';

  @override
  String get checkoutOrderUncertain =>
      'Non sappiamo se il negozio ha ricevuto il tuo ordine. Verifica l’esito prima di farne un altro.';

  @override
  String get checkoutViewReceipt => 'Vedi ordine confermato';

  @override
  String get reviewsEmpty => 'Non ci sono ancora recensioni pubblicate.';

  @override
  String get reviewsLoadFailure =>
      'Le recensioni non sono disponibili in questo momento.';

  @override
  String get reviewsLeave => 'Lascia una recensione';

  @override
  String get reviewsToReview => 'Da recensire';

  @override
  String get reviewsMine => 'Le mie recensioni';

  @override
  String get reviewsRating => 'Valutazione';

  @override
  String get reviewsComment => 'Commento facoltativo';

  @override
  String get reviewsSubmit => 'Invia per moderazione';

  @override
  String get reviewsEdit => 'Modifica';

  @override
  String get reviewsWithdraw => 'Ritira';

  @override
  String get reviewsStatusPending => 'In moderazione';

  @override
  String get reviewsStatusPublished => 'Pubblicata';

  @override
  String get reviewsStatusRejected => 'Rifiutata';

  @override
  String get reviewsStatusWithdrawn => 'Ritirata';

  @override
  String get reviewsSubmitSuccess => 'Recensione inviata per la moderazione.';

  @override
  String get reviewsFailure => 'Non è stato possibile completare l’operazione.';

  @override
  String get reviewsLoadMore => 'Carica altre recensioni';

  @override
  String get reviewsAlreadySubmitted => 'Recensione già inviata';

  @override
  String get searchHistoryTitle => 'Ricerche recenti';

  @override
  String get searchHistoryClearAll => 'Cancella tutte';

  @override
  String get searchHistoryRemove => 'Rimuovi ricerca';

  @override
  String get searchSuggestionsTitle => 'Suggerimenti';

  @override
  String get searchSuggestionProduct => 'Prodotto';

  @override
  String get searchSuggestionCategory => 'Categoria';

  @override
  String get searchSuggestionBrand => 'Marca';

  @override
  String get deliveryContextPinHint =>
      'Trascina il segnaposto o tocca la mappa per confermare la posizione.';

  @override
  String get deliveryAddressAttribution =>
      '© OpenStreetMap contributors · ODbL\nhttps://www.openstreetmap.org/copyright';

  @override
  String get afterSalesReason => 'Motivo';

  @override
  String get notificationsUnreadOnly => 'Solo non lette';

  @override
  String get notificationsUnreadPartialEmptyTitle =>
      'Nessuna non letta tra le notifiche mostrate';

  @override
  String get notificationsUnreadEmptyTitle => 'Nessuna notifica non letta';

  @override
  String get notificationsUnreadPageHint =>
      'Puoi cercare altre notifiche non lette caricando quelle precedenti.';

  @override
  String get notificationsUnreadCachedEmptyMessage =>
      'Riconnettiti per verificare se ci sono altre notifiche non lette.';

  @override
  String get notificationsUnreadEmptyMessage =>
      'Hai letto tutte le notifiche mostrate.';

  @override
  String get notificationsUpdateFailed =>
      'Non è stato possibile aggiornare le notifiche. Riprova.';

  @override
  String get customerAddressUnknown =>
      'Esito da verificare. Verifica prima di modificare.';

  @override
  String get customerAddressJournalUnavailable =>
      'Non riusciamo a leggere le informazioni di recupero salvate sul dispositivo. Puoi consultare il tuo account; la creazione di indirizzi è sospesa. Riprova per recuperare l’accesso senza cancellare dati.';

  @override
  String get customerAddressVerify => 'Verifica';

  @override
  String get customerAddressCloseEditor => 'Chiudi';

  @override
  String get customerAddressSending =>
      'Salvataggio in corso. Chiudere non lo annulla.';

  @override
  String get reviewsSaving => 'Salvataggio in corso…';

  @override
  String get notificationsRead => 'Letta';

  @override
  String get notificationsOpenOrder => 'Apri ordine';

  @override
  String get notificationsOpenSupport => 'Apri pratica di assistenza';

  @override
  String get notificationsOpenProduct => 'Apri prodotto';

  @override
  String get notificationsStayInInbox => 'Resta nelle notifiche';

  @override
  String get afterSalesCaseOpened =>
      'Pratica aperta. Puoi completare gli allegati qui.';

  @override
  String get afterSalesEvidenceConfirmed => 'Ricevuto; in attesa di verifica';

  @override
  String get afterSalesEvidenceSafe => 'Verificato';

  @override
  String get afterSalesEvidenceRejected => 'Rifiutato';

  @override
  String get afterSalesEvidencePending => 'Da completare';

  @override
  String get afterSalesEvidenceUploading => 'Caricamento allegati…';

  @override
  String get afterSalesEvidenceAmbiguous =>
      'Esito da verificare. Riprova per controllare lo stesso allegato.';

  @override
  String get afterSalesEvidenceFileUnavailable =>
      'File locale non disponibile. Selezionalo di nuovo.';

  @override
  String get afterSalesEvidenceRetry => 'Completa allegati';

  @override
  String get afterSalesEvidenceReplace => 'Seleziona di nuovo';

  @override
  String get afterSalesEvidenceReopenHelp =>
      'Alla riapertura restano gli allegati ricevuti. Dopo il riavvio dell’app, seleziona di nuovo i file mancanti.';

  @override
  String get afterSalesCreating => 'Apertura della pratica…';

  @override
  String get afterSalesEvidenceInvalid =>
      'File non supportato o troppo grande. Selezionane un altro.';

  @override
  String get cartLocalSavedNotice =>
      'Salvato nel carrello di questo dispositivo.';

  @override
  String get cartPendingConfirmationNotice =>
      'La modifica non è confermata. Riprova dal carrello. Dopo un riavvio, verifica le quantità prima di aggiungere di nuovo.';

  @override
  String get deliveryTrackingEtaUnavailable =>
      'Il negozio non ha ancora comunicato una finestra stimata.';

  @override
  String get deliveryTrackingEtaExpired =>
      'La finestra stimata precedente è terminata. Attendiamo un aggiornamento dal negozio.';

  @override
  String get deliveryTrackingMapExpand => 'Espandi la mappa della consegna';

  @override
  String get deliveryTrackingMapCollapse => 'Riduci la mappa della consegna';

  @override
  String get deliveryTrackingMapUnavailable =>
      'La mappa non è disponibile. Puoi seguire lo stato della consegna qui.';

  @override
  String get deliveryTrackingMapRetry => 'Riprova la mappa';

  @override
  String get deliveryTrackingCacheCleanupFailed =>
      'Non è stato possibile rimuovere la posizione salvata. Rimane nascosta; riprova l’aggiornamento.';
}
