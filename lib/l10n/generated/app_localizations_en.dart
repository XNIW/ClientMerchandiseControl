// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get backendNotConfigured =>
      'Backend not configured: offline development mode.';

  @override
  String get backendChecking => 'Checking the store connection…';

  @override
  String get backendOffline =>
      'You\'re offline. You can keep browsing and try again.';

  @override
  String get backendUnavailable => 'The store is temporarily unavailable.';

  @override
  String get backendAuthenticationRequired =>
      'Sign in from Account to continue.';

  @override
  String get backendRetry => 'Try again';

  @override
  String storefrontCacheFresh(String date) {
    return 'Saved copy updated $date.';
  }

  @override
  String storefrontCacheStale(String date) {
    return 'Saved copy from $date. Prices and availability may have changed.';
  }

  @override
  String get storefrontCacheRefreshing => 'Updating in the background…';

  @override
  String get navigationHome => 'Home';

  @override
  String get navigationCatalog => 'Catalog';

  @override
  String get navigationOrders => 'Orders';

  @override
  String navigationCartBadge(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Cart, $count products',
      one: 'Cart, 1 product',
      zero: 'Cart, no products',
    );
    return '$_temp0';
  }

  @override
  String navigationOrdersBadge(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Orders, $count active orders',
      one: 'Orders, 1 active order',
      zero: 'Orders, no active orders',
    );
    return '$_temp0';
  }

  @override
  String get navigationCart => 'Cart';

  @override
  String get navigationAccount => 'Account';

  @override
  String get homeTitle => 'Home';

  @override
  String get homeFoundationMessage =>
      'You will soon be able to discover what\'s new at the store here.';

  @override
  String get catalogTitle => 'Catalog';

  @override
  String get catalogFoundationMessage =>
      'The catalog will be available here soon.';

  @override
  String get cartTitle => 'Cart';

  @override
  String get cartFoundationMessage =>
      'Your cart will be available when you can choose products.';

  @override
  String get accountTitle => 'Account';

  @override
  String get accountFoundationMessage =>
      'You can access your account when this feature is available.';

  @override
  String get homeWelcomeTitle => 'Everything is ready to start exploring';

  @override
  String get homeWelcomeMessage =>
      'Browse the store sections while we prepare the catalog.';

  @override
  String get homeSearchLabel => 'Search the store';

  @override
  String get homeSearchHint => 'What are you looking for?';

  @override
  String get homeSelectedStore => 'Selected store';

  @override
  String get homeDeliveryDestination => 'Delivery destination';

  @override
  String get homeStoreContextFallback => 'Availability confirmed by the store';

  @override
  String get homeActiveOrderTitle => 'Active order';

  @override
  String homeActiveOrderSemantics(String code, String status) {
    return 'Active order $code, status $status';
  }

  @override
  String get homeCategoriesTitle => 'Explore by category';

  @override
  String get homeCategoriesMessage =>
      'Categories will appear when the catalog is available.';

  @override
  String get homeExploreCategories => 'View categories';

  @override
  String get homeOffersTitle => 'Offers';

  @override
  String get homeOffersEmptyTitle => 'Offers, coming soon';

  @override
  String get homeOffersEmptyMessage =>
      'Real offers will appear here when they are available.';

  @override
  String get homeFeaturedTitle => 'Featured products';

  @override
  String get homeFeaturedEmptyTitle => 'Featured products, coming soon';

  @override
  String get homeFeaturedEmptyMessage =>
      'This section will show real products when the catalog is available.';

  @override
  String get homeExploreCatalog => 'Explore catalog';

  @override
  String get homeLoadingTitle => 'Loading the store';

  @override
  String get homeLoadingMessage =>
      'We are preparing categories, offers, and featured products.';

  @override
  String get homeLoadErrorTitle => 'We could not load the store';

  @override
  String get homeLoadErrorMessage => 'Check your connection and try again.';

  @override
  String get homeUnavailableTitle => 'The store is unavailable';

  @override
  String get homeUnavailableMessage =>
      'The public catalog is not available right now.';

  @override
  String get homeImageUnavailable => 'Image unavailable';

  @override
  String homePreviousPrice(String price) {
    return 'Previously $price';
  }

  @override
  String homeDiscountPercent(String percent) {
    return '$percent% off';
  }

  @override
  String get catalogSearchLabel => 'Search the catalog';

  @override
  String get catalogSearchHint => 'Search products or categories';

  @override
  String get catalogSearchMinimum => 'Enter at least 2 characters to search.';

  @override
  String get catalogClearSearch => 'Clear search';

  @override
  String get catalogFilterLabel => 'Filter';

  @override
  String get catalogSortLabel => 'Sort';

  @override
  String get catalogControlsUnavailable =>
      'Search, filters, and sorting will be available in the next step.';

  @override
  String get catalogFiltersLabel => 'Catalog filters';

  @override
  String catalogLoadedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count products loaded',
      one: '1 product loaded',
      zero: 'No products loaded',
    );
    return '$_temp0';
  }

  @override
  String get catalogShowFilters => 'Show filters';

  @override
  String get catalogHideFilters => 'Hide filters';

  @override
  String get catalogFiltersUnavailableDuringSearch =>
      'While searching, you can filter by category. Clear the search to use availability, discounts, or sorting.';

  @override
  String get catalogAvailabilityLabel => 'Availability';

  @override
  String get catalogAvailabilityAll => 'All';

  @override
  String get catalogAvailabilityAvailable => 'Available';

  @override
  String get catalogAvailabilityLowStock => 'Low stock';

  @override
  String get catalogAvailabilityUnavailable => 'Unavailable';

  @override
  String get catalogAvailabilityReservationOnly => 'Reservation only';

  @override
  String get catalogAvailabilityPickupOnly => 'Pickup only';

  @override
  String get catalogAvailabilityDeliveryOnly => 'Delivery only';

  @override
  String get catalogDiscountedOnly => 'Discounted only';

  @override
  String get catalogSortCatalog => 'Catalog order';

  @override
  String get catalogSortName => 'Name';

  @override
  String get catalogSortPriceAscending => 'Price: low to high';

  @override
  String get catalogSortPriceDescending => 'Price: high to low';

  @override
  String get catalogResetFilters => 'Reset filters';

  @override
  String get productDetailTitle => 'Product details';

  @override
  String get productDetailLoading => 'Loading product';

  @override
  String get productDetailUnavailableTitle => 'Product unavailable';

  @override
  String get productDetailUnavailableMessage =>
      'This product is not published or is no longer available.';

  @override
  String get productDetailOfflineTitle => 'You\'re offline';

  @override
  String get productDetailOfflineMessage =>
      'Connect to the internet to load the latest product details.';

  @override
  String get productDetailErrorTitle => 'We couldn\'t load the product';

  @override
  String get productDetailErrorMessage =>
      'Try again. No incomplete data was shown.';

  @override
  String get productDetailDescriptionLabel => 'Description';

  @override
  String get productDetailNoDescription =>
      'No public description is available.';

  @override
  String get productDetailCategoryLabel => 'Category';

  @override
  String get productDetailBrandLabel => 'Brand';

  @override
  String get productDetailPriceLabel => 'Price';

  @override
  String productDetailSavings(String amount) {
    return 'You save $amount';
  }

  @override
  String productDetailImagePosition(int current, int total) {
    return 'Image $current of $total';
  }

  @override
  String get productDetailAvailabilityLabel => 'Commercial availability';

  @override
  String get productDetailFulfillmentLabel => 'Purchase options';

  @override
  String get productDetailPickup => 'Store pickup';

  @override
  String get productDetailDelivery => 'Delivery';

  @override
  String get productDetailReservation => 'Reservation';

  @override
  String get productDetailPromotionLabel => 'Active promotion';

  @override
  String get catalogCategoriesLabel => 'Categories';

  @override
  String get catalogAllCategories => 'All';

  @override
  String get catalogLoadingMore => 'Loading more products';

  @override
  String get catalogLoadMoreError => 'We couldn\'t load more products';

  @override
  String get catalogConnectingTitle => 'Preparing the catalog';

  @override
  String get catalogConnectingMessage =>
      'We\'re checking whether the store is available.';

  @override
  String get catalogEmptyTitle => 'No published products';

  @override
  String get catalogEmptyMessage => 'Try another category or come back later.';

  @override
  String get catalogOfflineTitle => 'You\'re offline';

  @override
  String get catalogOfflineMessage =>
      'Check your connection and try again. The rest of the app remains available.';

  @override
  String get catalogUnavailableTitle => 'The store is unavailable';

  @override
  String get catalogUnavailableMessage =>
      'We can\'t prepare the public catalog right now.';

  @override
  String get catalogRetryTitle => 'We couldn\'t check the store';

  @override
  String get catalogRetryMessage =>
      'Try again. You can also keep exploring other sections.';

  @override
  String get cartEmptyTitle => 'Your cart is empty';

  @override
  String get cartEmptyMessage =>
      'When the catalog is available, you\'ll be able to add products here.';

  @override
  String get cartExploreCatalog => 'Explore catalog';

  @override
  String get accountGuestTitle => 'Your account';

  @override
  String get accountGuestBenefit =>
      'Sign in to use personal features. You can keep browsing without an account.';

  @override
  String get accountContinueWithGoogle => 'Continue with Google';

  @override
  String get accountGoogleComingSoon =>
      'Google sign-in will be available soon.';

  @override
  String get accountBrowseAsGuest => 'Keep browsing as a guest';

  @override
  String get accountAuthenticatedTitle => 'Signed in';

  @override
  String get accountNameFallback => 'Customer';

  @override
  String get accountEmailFallback => 'Email unavailable';

  @override
  String get accountSessionActive => 'Your session is active.';

  @override
  String get accountLogout => 'Sign out';

  @override
  String get accountPersonalSettingsTitle => 'Profile, addresses, and privacy';

  @override
  String get accountPersonalSettingsDescription =>
      'Manage your identity, language, addresses, and Storefront data.';

  @override
  String get accountNotificationsDescription =>
      'Choose how to receive real updates about your orders.';

  @override
  String get accountOpenSourceLicenses => 'Open-source licenses';

  @override
  String get accountOpenSourceLicensesDescription =>
      'Review licenses for software included with this app.';

  @override
  String get accountSigningInTitle => 'Opening secure sign-in';

  @override
  String get accountSigningInMessage =>
      'Complete sign-in in the browser, then return to the app.';

  @override
  String get accountCancelSignIn => 'Cancel sign-in';

  @override
  String get accountCancellingTitle => 'Cancelling sign-in';

  @override
  String get accountCancellingMessage =>
      'We\'re safely closing this sign-in attempt.';

  @override
  String get accountCancelledTitle => 'Sign-in cancelled';

  @override
  String get accountCancelledMessage =>
      'No changes were made to your account. You can try again.';

  @override
  String get accountRetry => 'Try again';

  @override
  String get accountAuthErrorTitle => 'We couldn\'t sign you in';

  @override
  String get accountConfigurationErrorTitle => 'Sign-in unavailable';

  @override
  String get accountSigningOut => 'Signing out…';

  @override
  String get accountAuthOffline => 'Check your connection and try again.';

  @override
  String get accountAuthProviderUnavailable =>
      'Google is temporarily unavailable. Try again later.';

  @override
  String get accountAuthBrowserLaunchFailed =>
      'We couldn\'t open the browser to continue.';

  @override
  String get accountAuthInvalidCallback =>
      'The sign-in return was invalid. Start a new attempt.';

  @override
  String get accountAuthSessionExpired =>
      'Your session ended. Sign in again whenever you\'re ready.';

  @override
  String get accountAuthSecureStorageUnavailable =>
      'This device can\'t protect the session securely.';

  @override
  String get accountAuthConfiguration =>
      'Google sign-in isn\'t configured for this environment.';

  @override
  String get accountAuthUnexpected =>
      'Something unexpected happened. You can try again.';

  @override
  String accountAvatarLabel(String name) {
    return 'Avatar for $name';
  }

  @override
  String get storefrontComingSoonLabel => 'Coming soon';

  @override
  String get favoritesTitle => 'Favorites';

  @override
  String get favoritesOpen => 'View favorites';

  @override
  String get favoritesEmptyTitle => 'No favorites yet';

  @override
  String get favoritesEmptyMessage =>
      'Save products to find them quickly, even when offline.';

  @override
  String get favoritesErrorTitle => 'We couldn\'t open your favorites';

  @override
  String get favoritesErrorMessage =>
      'Try again. Your selections stay on this device.';

  @override
  String get favoriteAdd => 'Add to favorites';

  @override
  String get favoriteRemove => 'Remove from favorites';

  @override
  String get favoriteAdded => 'Product added to favorites.';

  @override
  String get favoriteRemoved => 'Product removed from favorites.';

  @override
  String get favoriteUnavailableTitle => 'Product unavailable';

  @override
  String get favoriteUnavailableMessage =>
      'You can keep this favorite or remove it from the list.';

  @override
  String get productShare => 'Share product';

  @override
  String productShareText(String name, String uri) {
    return 'See $name in Merchandise Control:\n$uri';
  }

  @override
  String get productShareError => 'We couldn\'t open the sharing options.';

  @override
  String get customerAccountLoading => 'Loading your account data';

  @override
  String get customerAccountRetry => 'Try again';

  @override
  String get customerAccountOffline =>
      'You\'re offline. We kept the data already loaded; reconnect before saving changes.';

  @override
  String get customerAccountUnauthorized =>
      'Your session no longer allows this action. Sign in again.';

  @override
  String get customerAccountInvalid =>
      'Review the information you entered before continuing.';

  @override
  String get customerAccountConflict =>
      'This data changed elsewhere. Refresh and try again.';

  @override
  String get customerAccountTimeout =>
      'The action took too long. You can retry without duplicating it.';

  @override
  String get customerAccountUnavailable =>
      'Your account data is temporarily unavailable.';

  @override
  String get customerAccountUnexpected =>
      'We couldn\'t complete the action. Your changes are not shown as confirmed.';

  @override
  String get customerProfileTitle => 'Profile';

  @override
  String get customerProfileDescription =>
      'Choose how you appear and the language used by the app.';

  @override
  String get customerProfileNameLabel => 'Display name';

  @override
  String get customerProfileNameHint => 'Optional';

  @override
  String get customerProfileLanguageLabel => 'Language';

  @override
  String get customerProfileLanguageEsCl => 'Español (Chile)';

  @override
  String get customerProfileLanguageIt => 'Italiano';

  @override
  String get customerProfileLanguageEn => 'English';

  @override
  String get customerProfileLanguageZhHans => '简体中文';

  @override
  String get customerProfileSave => 'Save profile';

  @override
  String get customerProfileSaved => 'Profile saved.';

  @override
  String get customerProfileDeleted => 'Your public profile data was reset.';

  @override
  String get customerProfileResetTitle => 'Reset profile';

  @override
  String get customerProfileResetMessage =>
      'This removes your saved name, language, and profile consent. Your addresses and sign-in stay unchanged.';

  @override
  String get customerProfileResetAction => 'Reset';

  @override
  String get customerAddressesTitle => 'Addresses';

  @override
  String get customerAddressesDescription =>
      'Save postal details for later. Delivery availability is checked during checkout.';

  @override
  String get customerAddressesEmptyTitle => 'No addresses yet';

  @override
  String get customerAddressesEmptyMessage =>
      'Add an address whenever you want to prepare a delivery.';

  @override
  String get customerAddressAdd => 'Add address';

  @override
  String get customerAddressEdit => 'Edit address';

  @override
  String get customerAddressDeleteTitle => 'Delete address';

  @override
  String customerAddressDeleteMessage(String label) {
    return 'Delete the address “$label”?';
  }

  @override
  String get customerAddressDeleteAction => 'Delete';

  @override
  String get customerAddressSaved => 'Address saved.';

  @override
  String get customerAddressDeleted => 'Address deleted.';

  @override
  String get customerAddressDefault => 'Default';

  @override
  String get customerAddressSetDefault => 'Set as default';

  @override
  String get customerAddressDefaultChanged => 'Default address updated.';

  @override
  String get customerAddressLabel => 'Label';

  @override
  String get customerAddressRecipient => 'Recipient name';

  @override
  String get customerAddressPhone => 'Recipient phone (E.164)';

  @override
  String get deliveryContextTitle => 'Where would you like your order?';

  @override
  String get deliveryContextDelivery => 'Delivery';

  @override
  String get deliveryContextPickup => 'Pickup';

  @override
  String get deliveryContextCurrent => 'Current selection';

  @override
  String get deliveryContextUseLocation => 'Use my location';

  @override
  String get deliveryContextLocationRationaleTitle => 'Use your location once';

  @override
  String get deliveryContextLocationRationale =>
      'We will ask for permission after confirmation and take one reading only. It is not used in the background or for analytics.';

  @override
  String get deliveryContextLocationContinue => 'Continue';

  @override
  String get deliveryContextLocationUnavailable =>
      'Location is unavailable. You can search or enter the address manually.';

  @override
  String get deliveryContextSearch => 'Search address';

  @override
  String get deliveryContextSearchHint => 'Street, number, or area';

  @override
  String get deliveryContextSearchUnavailable =>
      'Provider search is not configured. Manual entry remains available.';

  @override
  String get deliveryContextSaved => 'Saved addresses';

  @override
  String get deliveryContextRecent => 'Recent addresses';

  @override
  String get deliveryContextAdd => 'Add address';

  @override
  String get deliveryContextSignInToSave => 'Sign in to save an address.';

  @override
  String get deliveryContextGuestCommune => 'Delivery commune';

  @override
  String get deliveryContextCheckArea => 'Check coverage';

  @override
  String get deliveryContextPickupPoints => 'Pickup points';

  @override
  String get deliveryContextSelect => 'Select';

  @override
  String get deliveryContextSelected => 'Selected';

  @override
  String get deliveryContextServiceable => 'Address is covered';

  @override
  String get deliveryContextUnsupported =>
      'Address is outside the delivery area';

  @override
  String get deliveryContextInvalid => 'Select a valid address or pickup point';

  @override
  String get deliveryContextTemporarilyUnavailable =>
      'No time window is currently available';

  @override
  String deliveryContextEstimatedFee(String fee) {
    return 'Estimated delivery: $fee';
  }

  @override
  String deliveryContextEarliestSlot(String slot) {
    return 'Earliest window: $slot';
  }

  @override
  String get deliveryContextOffline =>
      'Showing the saved context. It will be revalidated after reconnecting.';

  @override
  String get deliveryContextRetry => 'Retry';

  @override
  String get deliveryContextManualFallback =>
      'The address can also be entered and checked without a map.';

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String get notificationsAll => 'All';

  @override
  String get notificationsOrders => 'Orders';

  @override
  String get notificationsPayments => 'Payments';

  @override
  String get notificationsSupport => 'Support';

  @override
  String get notificationsMarkAllRead => 'Mark all as read';

  @override
  String get notificationsEmptyTitle => 'No notifications';

  @override
  String get notificationsEmptyMessage =>
      'Order, payment, and support updates will appear here.';

  @override
  String get notificationsOffline => 'Showing saved notifications offline.';

  @override
  String get notificationsLoadMore => 'Load more';

  @override
  String get notificationsUnread => 'Unread';

  @override
  String get notificationOrderTitle => 'Order update';

  @override
  String get notificationOrderBody => 'There is a new update for your order.';

  @override
  String get notificationPaymentTitle => 'Payment update';

  @override
  String get notificationPaymentBody =>
      'Your order payment status has changed.';

  @override
  String get notificationSupportTitle => 'Support update';

  @override
  String get notificationSupportBody =>
      'There is a new update for your request.';

  @override
  String get notificationSystemTitle => 'Store information';

  @override
  String get notificationSystemBody => 'There is an important store update.';

  @override
  String get customerAddressLine1 => 'Address';

  @override
  String get customerAddressLine2 =>
      'Apartment, office, or reference (optional)';

  @override
  String get customerAddressCommune => 'District or commune';

  @override
  String get customerAddressRegion => 'Region';

  @override
  String get customerAddressPostalCode => 'Postal code (optional)';

  @override
  String get customerAddressCountryCode => 'Country code';

  @override
  String get customerAddressInstructions => 'Delivery instructions (optional)';

  @override
  String customerAddressSemantics(
    String label,
    String address,
    String commune,
  ) {
    return 'Address $label: $address, $commune';
  }

  @override
  String get customerPrivacyTitle => 'Privacy and data';

  @override
  String get customerPrivacyDescription =>
      'You control consent and can view a copy of the Storefront data linked to your account.';

  @override
  String get customerPrivacyConsentTitle => 'Privacy consent';

  @override
  String get customerPrivacyConsentDescription =>
      'Record or withdraw acceptance of the current version. It is never enabled implicitly.';

  @override
  String get customerPrivacyConsentUpdated => 'Privacy preference updated.';

  @override
  String get customerDataExportAction => 'View my data export';

  @override
  String get customerDataExportTitle => 'Your Storefront data';

  @override
  String get customerDeletionTitle => 'Account deletion';

  @override
  String get customerDeletionDescription =>
      'You can submit a reviewable deletion request. The app does not erase your account immediately.';

  @override
  String get customerDeletionPending =>
      'Your request is pending and will be handled under the retention policy.';

  @override
  String get customerDeletionConfirmTitle => 'Request account deletion';

  @override
  String get customerDeletionConfirmMessage =>
      'The request will be recorded for review. Your session will stay open and data will not be erased immediately.';

  @override
  String get customerDeletionRequestAction => 'Request deletion';

  @override
  String get customerDeletionCancelAction => 'Cancel request';

  @override
  String get customerDeletionRequested => 'Deletion request recorded.';

  @override
  String get customerDeletionCancelled => 'Deletion request cancelled.';

  @override
  String get customerDialogCancel => 'Cancel';

  @override
  String get customerDialogSave => 'Save';

  @override
  String get customerDialogClose => 'Close';

  @override
  String get customerFieldRequired => 'This field is required.';

  @override
  String get customerFieldInvalid => 'Review this field\'s format and length.';

  @override
  String get customerNotificationsTitle => 'Notifications';

  @override
  String get customerNotificationsDescription =>
      'Choose whether to receive essential order and reservation updates. System permission is requested separately.';

  @override
  String get customerNotificationsLoading => 'Loading notification settings';

  @override
  String get customerNotificationsProviderUnavailable =>
      'Push notifications are not configured in this build. No token was registered and no permission was simulated.';

  @override
  String get customerNotificationsActive =>
      'Notifications are active and confirmed by the server.';

  @override
  String get customerNotificationsNotRequested =>
      'You have not chosen whether to receive notifications yet.';

  @override
  String get customerNotificationsDenied =>
      'You chose not to receive notifications. You can change this preference at any time.';

  @override
  String get customerNotificationsRevoked =>
      'Notifications are revoked for this installation.';

  @override
  String get customerNotificationsPending =>
      'The change is saved on this device but has not been confirmed by the server yet.';

  @override
  String get customerNotificationsOffline =>
      'We cannot confirm the change while you are offline. Retry when your connection returns.';

  @override
  String get customerNotificationsTimeout =>
      'The server took too long. You can retry without duplicating the idempotent operation.';

  @override
  String get customerNotificationsUnauthorized =>
      'Your session can no longer update notification settings.';

  @override
  String get customerNotificationsInvalid =>
      'The notification configuration is invalid.';

  @override
  String get customerNotificationsConflict =>
      'The idempotent operation does not match the earlier request. Refresh and retry.';

  @override
  String get customerNotificationsUnavailable =>
      'We could not update notifications. The change is not shown as confirmed.';

  @override
  String get customerNotificationsEnable => 'Enable';

  @override
  String get customerNotificationsNotNow => 'Not now';

  @override
  String get customerNotificationsRevoke => 'Revoke';

  @override
  String get customerNotificationsRetry => 'Retry';

  @override
  String reservationHoldCreateAction(int quantity) {
    return 'Reserve $quantity for 15 min';
  }

  @override
  String get reservationHoldSignInAction => 'Sign in to reserve';

  @override
  String get reservationHoldLoading =>
      'Confirming the reservation with the store';

  @override
  String get reservationHoldActive => 'Reservation active';

  @override
  String get reservationHoldExpiring => 'Reservation expiring soon';

  @override
  String reservationHoldRemaining(String time) {
    return '$time remaining';
  }

  @override
  String get reservationHoldExpired =>
      'The reservation expired and capacity returned to the store.';

  @override
  String get reservationHoldReleased => 'Reservation released.';

  @override
  String get reservationHoldConsumed =>
      'The reservation has already been used.';

  @override
  String get reservationHoldReleaseAction => 'Release reservation';

  @override
  String get reservationHoldRetryAction => 'Retry safely';

  @override
  String get reservationHoldDismissAction => 'Dismiss status';

  @override
  String get reservationHoldPendingRetry =>
      'The pending operation keeps the same idempotency key.';

  @override
  String get reservationHoldOfflineError =>
      'You are offline. A new reservation is not shown as confirmed.';

  @override
  String get reservationHoldTimeoutError =>
      'The result is ambiguous. Retry safely to learn the authoritative state.';

  @override
  String get reservationHoldUnauthorizedError =>
      'Sign in again to manage the reservation.';

  @override
  String get reservationHoldInvalidError =>
      'The reservation request is invalid.';

  @override
  String get reservationHoldConflictError =>
      'The idempotency key belongs to another request. Create the reservation again.';

  @override
  String get reservationHoldUnavailableError =>
      'The store can no longer reserve this quantity.';

  @override
  String get reservationHoldLimitError =>
      'You reached the active reservation limit.';

  @override
  String get reservationHoldNotFoundError =>
      'The reservation no longer exists or does not belong to this account.';

  @override
  String get reservationHoldUnexpectedError =>
      'We could not verify the reservation. Try again.';

  @override
  String get cartAddAction => 'Add to cart';

  @override
  String cartAddQuantityAction(int quantity) {
    return 'Add $quantity to cart';
  }

  @override
  String get cartAddedNotice => 'Product added to cart.';

  @override
  String get cartGuestSyncMessage =>
      'Your cart is saved on this device and works offline.';

  @override
  String get cartAccountSyncMessage =>
      'Your cart is linked to your account and validated with the store.';

  @override
  String cartIndicativeSubtotal(String price) {
    return 'Estimated subtotal: $price';
  }

  @override
  String cartConfirmedSubtotal(String price) {
    return 'Validated subtotal: $price';
  }

  @override
  String get cartRevalidateAction => 'Validate cart';

  @override
  String get cartEstimatedLabel => 'Estimated';

  @override
  String get cartValidatedLabel => 'Validated';

  @override
  String get cartRetryAction => 'Retry';

  @override
  String get cartClearAction => 'Clear cart';

  @override
  String get cartClearTitle => 'Clear the cart?';

  @override
  String get cartClearMessage => 'All products will be removed from this cart.';

  @override
  String get cartRemoveAction => 'Remove';

  @override
  String cartQuantityLabel(int quantity) {
    return 'Quantity: $quantity';
  }

  @override
  String get cartDecreaseQuantity => 'Decrease quantity';

  @override
  String get cartIncreaseQuantity => 'Increase quantity';

  @override
  String get cartGuestRejectedLine =>
      'This item was not added to your account. Remove it or add it again from the catalog.';

  @override
  String get cartUnavailableLine => 'This product is no longer available.';

  @override
  String get cartPriceChangedLine =>
      'The price changed. Review the current amount.';

  @override
  String get cartPromotionChangedLine =>
      'The promotion changed. Review the current amount.';

  @override
  String get cartMergedNotice =>
      'This device\'s cart was synced with your account.';

  @override
  String get cartPartialMergeNotice =>
      'Available products were synced; the others remain for your review.';

  @override
  String get cartRevalidatedNotice =>
      'Prices and availability validated by the store.';

  @override
  String get cartUpdatedNotice => 'Quantity updated.';

  @override
  String get cartRemovedNotice => 'Product removed from cart.';

  @override
  String get cartClearedNotice => 'Cart cleared.';

  @override
  String get cartOfflineError =>
      'You are offline. Your local cart is still available.';

  @override
  String get cartTimeoutError =>
      'The change is not confirmed. Retry from the cart. After restarting, check quantities before adding again.';

  @override
  String get cartUnauthorizedError => 'Sign in again to sync the cart.';

  @override
  String get cartConflictError =>
      'The cart changed elsewhere. Refresh and try again.';

  @override
  String get cartUnavailableError => 'We cannot update the cart right now.';

  @override
  String get cartInvalidError => 'The cart request is invalid.';

  @override
  String get cartLimitReached =>
      'The cart reached its maximum number of distinct products.';

  @override
  String get cartProductUnavailable => 'This product can no longer be added.';

  @override
  String get cartSignInAction => 'Sign in';

  @override
  String get cartPendingRetry => 'A pending operation can be retried safely.';

  @override
  String get cartPriceDisclaimer =>
      'Prices and availability will be confirmed again before the order is created.';

  @override
  String get cartChooseDelivery => 'Choose delivery';

  @override
  String get cartModifyContext => 'Change';

  @override
  String get cartSavingsLabel => 'Savings';

  @override
  String cartLineSemantics(String name, int quantity, String price) {
    return '$name, quantity $quantity, $price';
  }

  @override
  String get cartCheckoutAction => 'Go to checkout';

  @override
  String get cartSignInCheckoutAction => 'Sign in and continue';

  @override
  String get checkoutTitle => 'Checkout';

  @override
  String get checkoutStepMode => 'Method';

  @override
  String get checkoutStepDestination => 'Destination';

  @override
  String get checkoutStepSlot => 'Time slot';

  @override
  String get checkoutStepReview => 'Review';

  @override
  String get checkoutStepConfirmation => 'Confirmation';

  @override
  String checkoutStepProgress(int current, int total, String title) {
    return 'Step $current of $total: $title';
  }

  @override
  String get checkoutAuthTitle => 'Sign in to confirm';

  @override
  String get checkoutAuthMessage =>
      'You can browse and keep your cart without an account. We need your customer session to validate the address, prices, and availability.';

  @override
  String get checkoutContinueBrowsing => 'Back to cart';

  @override
  String get checkoutUnavailableTitle => 'Checkout unavailable';

  @override
  String get checkoutRetryAction => 'Retry safely';

  @override
  String get checkoutContinueAction => 'Continue';

  @override
  String get checkoutBackAction => 'Back';

  @override
  String get checkoutBackToCart => 'Back to cart';

  @override
  String get checkoutRestartAction => 'Start again';

  @override
  String get checkoutModeTitle =>
      'How would you like to receive your purchase?';

  @override
  String get checkoutModeMessage =>
      'Only methods configured and available for this store are shown.';

  @override
  String get checkoutModePickup => 'Pickup';

  @override
  String get checkoutModePickupDescription =>
      'Collect your purchase from an available pickup point.';

  @override
  String get checkoutModeReservation => 'Reservation';

  @override
  String get checkoutModeReservationDescription =>
      'Confirm an active reservation and collect it in store.';

  @override
  String get checkoutModeDelivery => 'Delivery';

  @override
  String get checkoutModeDeliveryDescription =>
      'Receive your purchase at an address within an active delivery zone.';

  @override
  String get checkoutDeliveryAddressTitle => 'Delivery address';

  @override
  String get checkoutDeliveryAddressMessage =>
      'The store validates the address, zone, and fee on the server.';

  @override
  String get checkoutNoAddresses =>
      'Add an address to your account before choosing delivery.';

  @override
  String get checkoutManageAddresses => 'Manage addresses';

  @override
  String get checkoutUnsupportedAddress => 'Outside available zones';

  @override
  String get checkoutPickupPointTitle => 'Pickup point';

  @override
  String get checkoutPickupPointMessage =>
      'Choose a public location available for this method.';

  @override
  String get checkoutSlotTitle => 'Available time slot';

  @override
  String get checkoutSlotMessage =>
      'Capacity is checked again when checkout is validated.';

  @override
  String get checkoutSelectedSlotNotice =>
      'Selected time. Check the final time in your order confirmation.';

  @override
  String get checkoutSlotName => 'Slot name';

  @override
  String get checkoutRefreshSlots => 'Refresh time slots';

  @override
  String get checkoutNoSlots =>
      'No time slots are available for this selection.';

  @override
  String get checkoutReviewTitle => 'Review your selection';

  @override
  String get checkoutReviewMessage =>
      'This total is still an estimate. The store will reread the cart, promotions, and availability.';

  @override
  String get checkoutPaymentTitle => 'Payment method';

  @override
  String get checkoutPaymentMessage =>
      'Choose a method enabled for this fulfilment option. The store will validate it again when the order is created.';

  @override
  String get checkoutPaymentPayAtPickup => 'Pay at pickup';

  @override
  String get checkoutPaymentPayAtPickupDescription =>
      'Pay in store when you collect or confirm the reservation.';

  @override
  String get checkoutPaymentCashOnDelivery => 'Cash on delivery';

  @override
  String get checkoutPaymentCashOnDeliveryDescription =>
      'Pay when the order arrives, only in enabled delivery zones.';

  @override
  String get checkoutPaymentOnline => 'Online payment';

  @override
  String get checkoutPaymentOnlineUnavailable =>
      'Not configured for Storefront v1.';

  @override
  String get checkoutPaymentScreenTitle => 'Payment';

  @override
  String get checkoutContinuePaymentAction => 'Continue to payment';

  @override
  String get checkoutConfirmOrderAction => 'Confirm order';

  @override
  String get checkoutContinueOnlineAction => 'Continue to payment';

  @override
  String get checkoutPaymentProcessing =>
      'We are checking the payment status. Do not start another charge.';

  @override
  String get checkoutViewOrderAction => 'View order';

  @override
  String get checkoutBackHomeAction => 'Back to Home';

  @override
  String get checkoutPaymentRequired =>
      'Select an available payment method to create the order.';

  @override
  String get checkoutPaymentUnavailable =>
      'No payment method is available for this fulfilment option.';

  @override
  String get checkoutPaymentMethodLabel => 'Payment method';

  @override
  String get checkoutPaymentStatusLabel => 'Payment status';

  @override
  String get checkoutPaymentStatusDueAtFulfillment =>
      'Due at delivery or pickup';

  @override
  String get checkoutPaymentStatusPendingProvider => 'Waiting for provider';

  @override
  String get checkoutPaymentStatusProcessing => 'Processing';

  @override
  String get checkoutPaymentStatusAuthorized => 'Authorized';

  @override
  String get checkoutPaymentStatusCollected => 'Collected';

  @override
  String get checkoutPaymentStatusFailed => 'Failed';

  @override
  String get checkoutPaymentStatusCancelled => 'Cancelled';

  @override
  String get checkoutPaymentStatusRefundPending => 'Refund pending';

  @override
  String get checkoutPaymentStatusRefundFailed => 'Refund failed';

  @override
  String get checkoutPaymentStatusRefunded => 'Refunded';

  @override
  String get checkoutServerValidationNotice =>
      'The server calculates prices, discounts, fees, and the total. The app does not send an authoritative total.';

  @override
  String get checkoutSubtotalLabel => 'Subtotal';

  @override
  String get checkoutDeliveryFeeLabel => 'Delivery fee';

  @override
  String get checkoutEstimatedTotalLabel => 'Estimated total';

  @override
  String get checkoutAuthoritativeTotalLabel => 'Validated total';

  @override
  String get checkoutValidateAction => 'Validate prices and availability';

  @override
  String get checkoutConfirmationTitle => 'Checkout confirmation';

  @override
  String get checkoutQuoteReadyMessage =>
      'The store validated this summary. Confirm it before it expires.';

  @override
  String get checkoutReviewChangesMessage =>
      'We detected changes. Review and explicitly accept them to continue.';

  @override
  String get checkoutConfirmedMessage => 'Summary confirmed by the store.';

  @override
  String get checkoutExpiredMessage =>
      'This summary expired. Validate it again before continuing.';

  @override
  String checkoutQuoteRemaining(String time) {
    return 'This summary expires in $time';
  }

  @override
  String get checkoutChangesTitle => 'Changes to review';

  @override
  String get checkoutConfirmAction => 'Confirm summary';

  @override
  String get checkoutAcceptChangesAction => 'Accept changes and confirm';

  @override
  String get checkoutOrderDeferredNotice =>
      'Before creating the order, the store will revalidate price, promotion, availability, and time slot.';

  @override
  String get checkoutCreateOrderAction => 'Create order';

  @override
  String get checkoutOrderReceiptTitle => 'Order confirmed';

  @override
  String get checkoutOrderReceiptMessage =>
      'We saved the order with the price and fulfillment method confirmed by the store.';

  @override
  String get checkoutOrderCodeLabel => 'Order code';

  @override
  String checkoutOrderCodeSemantics(String code) {
    return 'Order code $code';
  }

  @override
  String checkoutOrderConfirmedMessage(String code) {
    return 'Order $code confirmed.';
  }

  @override
  String get checkoutOrderStatusLabel => 'Status';

  @override
  String get checkoutOrderPlacedAtLabel => 'Created';

  @override
  String get checkoutOrderAuthoritativeNotice =>
      'The server calculated and confirmed this receipt total. The customer order is not a fiscal sale.';

  @override
  String get checkoutOrderConfirmedNotice =>
      'Order created and confirmed by the store.';

  @override
  String get checkoutContinueShoppingAction => 'Continue shopping';

  @override
  String get checkoutOrderStatusConfirmed => 'Confirmed';

  @override
  String get checkoutOrderStatusAccepted => 'Accepted';

  @override
  String get checkoutOrderStatusRejected => 'Rejected';

  @override
  String get checkoutOrderStatusPreparing => 'Preparing';

  @override
  String get checkoutOrderStatusReady => 'Ready';

  @override
  String get checkoutOrderStatusOutForDelivery => 'Out for delivery';

  @override
  String get checkoutOrderStatusCompleted => 'Completed';

  @override
  String get checkoutOrderStatusCancelled => 'Cancelled';

  @override
  String get checkoutRestoredNotice => 'Your checkout progress was restored.';

  @override
  String get checkoutQuoteChangedNotice =>
      'The store updated the summary. Review the changes.';

  @override
  String get checkoutConfirmedNotice => 'Checkout confirmed.';

  @override
  String get checkoutPriceChanged => 'A product price changed.';

  @override
  String get checkoutPromotionChanged => 'A promotion changed or ended.';

  @override
  String get checkoutProductUnavailable => 'A product is no longer available.';

  @override
  String get checkoutHoldRequired =>
      'This reservation requires an active hold.';

  @override
  String get checkoutOfflineError =>
      'You are offline. We keep your cart and progress, but cannot confirm a new checkout.';

  @override
  String get checkoutTimeoutError =>
      'The response was ambiguous. Retry with the same operation to retrieve the actual result.';

  @override
  String get checkoutUnauthorizedError =>
      'Your session can no longer confirm checkout. Sign in again.';

  @override
  String get checkoutInvalidError => 'The checkout selection is invalid.';

  @override
  String get checkoutUnavailableError =>
      'The store cannot offer checkout right now.';

  @override
  String get checkoutConflictError =>
      'This operation does not match the previous attempt. Start a new validation.';

  @override
  String get checkoutStaleCartError =>
      'The cart changed. We are refreshing it before validating again.';

  @override
  String get checkoutInvalidAddressError =>
      'The address does not exist or does not belong to this account.';

  @override
  String get checkoutUnsupportedZoneError =>
      'The address is outside the selected delivery zone.';

  @override
  String get checkoutSlotUnavailableError =>
      'The time slot or method is no longer available.';

  @override
  String get checkoutPaymentUnavailableError =>
      'The payment method is no longer available. Choose an enabled option and try again.';

  @override
  String get checkoutCartUnavailableError =>
      'Review the cart: it is empty or contains unavailable products.';

  @override
  String get checkoutExpiredError =>
      'The summary expired and must be validated again.';

  @override
  String get checkoutNotFoundError =>
      'The summary no longer exists or does not belong to this account.';

  @override
  String get checkoutUnexpectedError =>
      'We could not verify checkout. No inferred prices or confirmations are shown.';

  @override
  String get ordersAccountTitle => 'My orders';

  @override
  String get ordersAccountDescription =>
      'View status, details, pickup or delivery for your orders.';

  @override
  String get ordersAccountAction => 'View orders';

  @override
  String get ordersTitle => 'My orders';

  @override
  String get ordersFiltersLabel => 'Filter orders';

  @override
  String get ordersFilterAll => 'All';

  @override
  String get ordersFilterActive => 'Active';

  @override
  String get ordersFilterCompleted => 'Completed';

  @override
  String get ordersFilterCancelled => 'Cancelled';

  @override
  String get ordersFilterEmptyTitle => 'No orders in this status';

  @override
  String get ordersFilterEmptyMessage =>
      'Choose another filter or refresh to check for changes.';

  @override
  String get ordersActiveOrder => 'Active order';

  @override
  String get ordersRefreshTooltip => 'Refresh orders';

  @override
  String get ordersLoading => 'Loading your orders…';

  @override
  String get ordersOffline =>
      'You are offline. This is a read-only copy saved on this device.';

  @override
  String get ordersEmptyTitle => 'No orders yet';

  @override
  String get ordersEmptyMessage =>
      'After confirming a purchase, you can track it here.';

  @override
  String get ordersError => 'We could not load your orders.';

  @override
  String get ordersRetry => 'Try again';

  @override
  String get ordersLoadMore => 'Load more';

  @override
  String ordersItemCount(int count) {
    return '$count products';
  }

  @override
  String ordersCardSemantics(String code, String status, String total) {
    return 'Order $code, status $status, total $total.';
  }

  @override
  String ordersPlacedAt(String date) {
    return 'Created $date';
  }

  @override
  String ordersUpdatedAt(String date) {
    return 'Updated $date';
  }

  @override
  String ordersCachedAt(String date) {
    return 'Saved copy $date';
  }

  @override
  String get ordersTotalLabel => 'Total';

  @override
  String get ordersDetailTitle => 'Order details';

  @override
  String get ordersProductsTitle => 'Products';

  @override
  String get ordersFulfillmentTitle => 'Fulfillment and time';

  @override
  String get ordersTimelineTitle => 'Order status';

  @override
  String get ordersCancelAction => 'Cancel order';

  @override
  String get ordersCancelConfirmTitle => 'Cancel this order?';

  @override
  String get ordersCancelConfirmMessage =>
      'The store will recheck status and deadline before cancelling. This action does not create or void a fiscal sale.';

  @override
  String get ordersCancelSuccess =>
      'Order cancelled. Reserved availability was released.';

  @override
  String get ordersCancelNotAllowed => 'This order can no longer be cancelled.';

  @override
  String get ordersCancelVersionConflict =>
      'The status changed. Refresh the order before trying again.';

  @override
  String get ordersCancelAmbiguous =>
      'The response was ambiguous. We kept the same attempt so it can be checked safely when you retry.';

  @override
  String get ordersUnauthorized => 'Sign in again to view your orders.';

  @override
  String get ordersNotFound =>
      'This order does not exist in this store or does not belong to this account.';

  @override
  String get ordersUnexpected =>
      'We could not verify this order. The saved copy remains read-only.';

  @override
  String ordersCancellationDeadline(String date) {
    return 'You can cancel until $date';
  }

  @override
  String get ordersDetailRefresh => 'Refresh details';

  @override
  String get ordersBackToOrders => 'Back to my orders';

  @override
  String get deliveryTrackingTitle => 'Delivery tracking';

  @override
  String get deliveryTrackingLoading => 'Loading delivery updates…';

  @override
  String get deliveryTrackingUnavailable =>
      'Delivery tracking is not available right now. The order timeline remains current.';

  @override
  String get deliveryTrackingRetry => 'Refresh delivery status';

  @override
  String get deliveryTrackingModeStatusOnly => 'Status updates';

  @override
  String get deliveryTrackingModeExternalCarrier => 'External carrier';

  @override
  String get deliveryTrackingModeLiveCourier => 'Live courier';

  @override
  String deliveryTrackingWindow(String start, String end) {
    return 'Estimated, not guaranteed, delivery between $start and $end';
  }

  @override
  String deliveryTrackingLastUpdated(String date) {
    return 'Last location update $date';
  }

  @override
  String get deliveryTrackingLiveWaiting =>
      'Live location will appear after the courier starts the delivery.';

  @override
  String get deliveryTrackingFresh => 'Location is updating';

  @override
  String get deliveryTrackingStale => 'Location is not updating';

  @override
  String get deliveryTrackingEnded => 'Location sharing has ended';

  @override
  String deliveryTrackingCourierLabel(String label) {
    return 'Courier: $label';
  }

  @override
  String deliveryTrackingExternalCode(String code) {
    return 'Reference $code';
  }

  @override
  String get deliveryTrackingPollingFallback =>
      'Live updates are reconnecting. Delivery status is being checked periodically.';

  @override
  String get deliveryTrackingOfflineCached =>
      'Showing the latest encrypted copy saved on this device.';

  @override
  String deliveryTrackingMapSemantics(String status, String updated) {
    return 'Delivery map. $status. $updated';
  }

  @override
  String get deliveryTrackingMapRecenter => 'Recenter the delivery map';

  @override
  String get deliveryTrackingMapLoading => 'Loading the delivery map';

  @override
  String get deliveryTrackingMapStoreMarker => 'Store';

  @override
  String get deliveryTrackingMapDestinationMarker => 'Delivery destination';

  @override
  String get deliveryTrackingMapCourierMarker => 'Courier';

  @override
  String get deliveryTrackingFollowAction => 'Track delivery';

  @override
  String get deliveryTrackingInDeliveryIndicator => 'Delivery in progress';

  @override
  String get ordersReorderAction => 'Buy again';

  @override
  String get ordersReorderTitle => 'Buy items again';

  @override
  String get ordersReorderCurrentPrice => 'Current price';

  @override
  String get ordersReorderHistoricalPrice => 'Order price';

  @override
  String get ordersReorderUnavailable => 'Unavailable';

  @override
  String get ordersReorderApply => 'Add available items to cart';

  @override
  String get ordersReorderChanged =>
      'Review changes to prices or availability before adding items.';

  @override
  String get ordersReorderApplying => 'Updating your cart…';

  @override
  String get ordersReorderResultAdded => 'Items added';

  @override
  String get ordersReorderResultSkipped => 'Items not added';

  @override
  String get ordersReorderFailure =>
      'We couldn\'t verify this reorder. Try again.';

  @override
  String get ordersReorderOpenCart => 'Open cart';

  @override
  String get afterSalesTitle => 'After-sales support';

  @override
  String get afterSalesEmpty => 'You have no support requests.';

  @override
  String get afterSalesCreate => 'Request support';

  @override
  String get afterSalesTypeOrderProblem => 'Order problem';

  @override
  String get afterSalesTypeReturnRequest => 'Return request';

  @override
  String get afterSalesTypeRefundRequest => 'Refund request';

  @override
  String get afterSalesReasonDamaged => 'Damaged item';

  @override
  String get afterSalesReasonWrongItem => 'Wrong item';

  @override
  String get afterSalesReasonMissingItem => 'Missing item';

  @override
  String get afterSalesReasonQualityIssue => 'Quality issue';

  @override
  String get afterSalesReasonChangedMind => 'Changed my mind';

  @override
  String get afterSalesReasonDeliveryIssue => 'Delivery issue';

  @override
  String get afterSalesReasonOther => 'Other';

  @override
  String get afterSalesStatusSubmitted => 'Submitted';

  @override
  String get afterSalesStatusReviewing => 'Under review';

  @override
  String get afterSalesStatusApproved => 'Approved';

  @override
  String get afterSalesStatusRejected => 'Rejected';

  @override
  String get afterSalesStatusReturnRequired => 'Return required';

  @override
  String get afterSalesStatusReceived => 'Return received';

  @override
  String get afterSalesStatusRefundPending => 'Refund pending';

  @override
  String get afterSalesStatusRefunded => 'Refunded';

  @override
  String get afterSalesStatusClosed => 'Closed';

  @override
  String get afterSalesNote => 'Optional note';

  @override
  String get afterSalesItems => 'Affected items';

  @override
  String get afterSalesQuantity => 'Quantity';

  @override
  String get afterSalesSubmit => 'Submit request';

  @override
  String get afterSalesCancel => 'Cancel request';

  @override
  String get afterSalesTimeline => 'Timeline';

  @override
  String get afterSalesEvidence => 'Attached evidence';

  @override
  String get afterSalesEvidenceAttach => 'Attach images';

  @override
  String get afterSalesEvidenceHelp =>
      'Up to 3 JPG, PNG or WebP images. Evidence stays private.';

  @override
  String afterSalesEvidenceSelected(int count) {
    return '$count images selected';
  }

  @override
  String get afterSalesEvidencePickerFailure =>
      'We couldn\'t open your photo library.';

  @override
  String get afterSalesEvidenceUploadFailure =>
      'The request was created, but one or more images could not be uploaded.';

  @override
  String get afterSalesFailure =>
      'We couldn\'t complete this action. Try again.';

  @override
  String get afterSalesDestinationUnavailable =>
      'This support request is unavailable. You can view your other requests.';

  @override
  String get afterSalesBackToList => 'View support requests';

  @override
  String get afterSalesSelectItem => 'Select at least one item.';

  @override
  String get afterSalesCaseCode => 'Request';

  @override
  String get reviewsTitle => 'Reviews';

  @override
  String get reviewsVerified => 'Verified purchase';

  @override
  String reviewsCount(int count) {
    return '$count reviews';
  }

  @override
  String get searchHistoryLoadFailed => 'Recent searches could not be loaded.';

  @override
  String get searchHistorySaveFailed =>
      'Changes to recent searches could not be saved.';

  @override
  String get reviewsEligibleEmpty =>
      'You have no products waiting for a review.';

  @override
  String get reviewsMineEmpty => 'You haven’t submitted any reviews yet.';

  @override
  String get afterSalesNoEligibleItems =>
      'No items in this order are eligible for a new support request.';

  @override
  String get deliveryContextSelectionFailed =>
      'We couldn’t confirm your selection. Choose delivery or pickup again before continuing.';

  @override
  String get deliveryContextPickupLoadFailed =>
      'We couldn’t load the pickup locations.';

  @override
  String get checkoutCheckOrder => 'Check my order';

  @override
  String get checkoutOrderUncertain =>
      'We don’t know whether the store received your order. Check the result before placing another one.';

  @override
  String get checkoutViewReceipt => 'View confirmed order';

  @override
  String get reviewsEmpty => 'There are no published reviews yet.';

  @override
  String get reviewsLoadFailure => 'Reviews are unavailable right now.';

  @override
  String get reviewsLeave => 'Leave a review';

  @override
  String get reviewsToReview => 'To review';

  @override
  String get reviewsMine => 'My reviews';

  @override
  String get reviewsRating => 'Rating';

  @override
  String get reviewsComment => 'Optional comment';

  @override
  String get reviewsSubmit => 'Submit for moderation';

  @override
  String get reviewsEdit => 'Edit';

  @override
  String get reviewsWithdraw => 'Withdraw';

  @override
  String get reviewsStatusPending => 'Under moderation';

  @override
  String get reviewsStatusPublished => 'Published';

  @override
  String get reviewsStatusRejected => 'Rejected';

  @override
  String get reviewsStatusWithdrawn => 'Withdrawn';

  @override
  String get reviewsSubmitSuccess => 'Review submitted for moderation.';

  @override
  String get reviewsFailure => 'We couldn\'t complete this action.';

  @override
  String get reviewsLoadMore => 'Load more reviews';

  @override
  String get reviewsAlreadySubmitted => 'Review already submitted';

  @override
  String get searchHistoryTitle => 'Recent searches';

  @override
  String get searchHistoryClearAll => 'Clear all';

  @override
  String get searchHistoryRemove => 'Remove search';

  @override
  String get searchSuggestionsTitle => 'Suggestions';

  @override
  String get searchSuggestionProduct => 'Product';

  @override
  String get searchSuggestionCategory => 'Category';

  @override
  String get searchSuggestionBrand => 'Brand';

  @override
  String get deliveryContextPinHint =>
      'Drag the pin or tap the map to confirm the location.';

  @override
  String get deliveryAddressAttribution =>
      '© OpenStreetMap contributors · ODbL\nhttps://www.openstreetmap.org/copyright';

  @override
  String get afterSalesReason => 'Reason';

  @override
  String get notificationsUnreadOnly => 'Unread only';

  @override
  String get notificationsUnreadPartialEmptyTitle =>
      'No unread notifications among those shown';

  @override
  String get notificationsUnreadEmptyTitle => 'No unread notifications';

  @override
  String get notificationsUnreadPageHint =>
      'Load earlier notifications to check for more unread updates.';

  @override
  String get notificationsUnreadCachedEmptyMessage =>
      'Reconnect to check for more unread notifications.';

  @override
  String get notificationsUnreadEmptyMessage =>
      'You have read all the notifications shown.';

  @override
  String get notificationsUpdateFailed =>
      'Notifications could not be updated. Try again.';

  @override
  String get customerAddressUnknown =>
      'Save unconfirmed. Check before editing.';

  @override
  String get customerAddressJournalUnavailable =>
      'We cannot read the recovery information saved on this device. You can view your account; adding addresses is paused. Retry to recover access without deleting data.';

  @override
  String get customerAddressVerify => 'Check save';

  @override
  String get customerAddressCloseEditor => 'Close';

  @override
  String get customerAddressSending =>
      'Saving. Closing the editor does not cancel the save.';

  @override
  String get reviewsSaving => 'Saving…';

  @override
  String get notificationsRead => 'Read';

  @override
  String get notificationsOpenOrder => 'Open order';

  @override
  String get notificationsOpenSupport => 'Open support case';

  @override
  String get notificationsOpenProduct => 'Open product';

  @override
  String get notificationsStayInInbox => 'Stay in notifications';

  @override
  String get afterSalesCaseOpened =>
      'Case opened. You can complete attachments here.';

  @override
  String get afterSalesEvidenceConfirmed => 'Received; awaiting review';

  @override
  String get afterSalesEvidenceSafe => 'Verified';

  @override
  String get afterSalesEvidenceRejected => 'Rejected';

  @override
  String get afterSalesEvidencePending => 'To complete';

  @override
  String get afterSalesEvidenceUploading => 'Uploading attachments…';

  @override
  String get afterSalesEvidenceAmbiguous =>
      'Result needs verification. Retry to check the same attachment.';

  @override
  String get afterSalesEvidenceFileUnavailable =>
      'Local file unavailable. Select it again.';

  @override
  String get afterSalesEvidenceRetry => 'Complete attachments';

  @override
  String get afterSalesEvidenceReplace => 'Select again';

  @override
  String get afterSalesEvidenceReopenHelp =>
      'Received attachments remain when reopening. After restarting the app, select missing files again.';

  @override
  String get afterSalesCreating => 'Opening case…';

  @override
  String get afterSalesEvidenceInvalid =>
      'Unsupported file or too large. Select another.';

  @override
  String get cartLocalSavedNotice => 'Saved in this device’s cart.';

  @override
  String get cartPendingConfirmationNotice =>
      'The change is not confirmed. Retry from the cart. After restarting, check quantities before adding again.';

  @override
  String get deliveryTrackingEtaUnavailable =>
      'The store has not provided an estimated delivery window yet.';

  @override
  String get deliveryTrackingEtaExpired =>
      'The previous estimated window has ended. Awaiting an update from the store.';

  @override
  String get deliveryTrackingMapExpand => 'Expand the delivery map';

  @override
  String get deliveryTrackingMapCollapse => 'Collapse the delivery map';

  @override
  String get deliveryTrackingMapUnavailable =>
      'The map is unavailable. You can follow the delivery status here.';

  @override
  String get deliveryTrackingMapRetry => 'Retry the map';

  @override
  String get deliveryTrackingCacheCleanupFailed =>
      'Could not remove the saved position. It remains hidden; retry the update.';
}
