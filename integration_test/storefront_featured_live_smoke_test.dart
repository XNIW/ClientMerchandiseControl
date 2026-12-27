import 'storefront_home_live_smoke_test.dart' as home;

// La scadenza della promozione non impedisce di verificare le immagini.
// Lo smoke storico continua a richiedere un'offerta attiva.
void main() => home.registerHomeSmoke(requirePromotion: false);
