import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_it.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
    Locale('it'),
    Locale('zh'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
  ];

  /// Diagnóstico visible solo en builds debug de development sin backend configurado.
  ///
  /// In es, this message translates to:
  /// **'Backend no configurado: modo de desarrollo sin conexión.'**
  String get backendNotConfigured;

  /// No description provided for @backendChecking.
  ///
  /// In es, this message translates to:
  /// **'Comprobando la conexión de la tienda…'**
  String get backendChecking;

  /// No description provided for @backendOffline.
  ///
  /// In es, this message translates to:
  /// **'Sin conexión. Puedes seguir explorando y volver a intentarlo.'**
  String get backendOffline;

  /// No description provided for @backendUnavailable.
  ///
  /// In es, this message translates to:
  /// **'La tienda no está disponible por el momento.'**
  String get backendUnavailable;

  /// No description provided for @backendAuthenticationRequired.
  ///
  /// In es, this message translates to:
  /// **'Inicia sesión desde Cuenta para continuar.'**
  String get backendAuthenticationRequired;

  /// No description provided for @backendRetry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get backendRetry;

  /// No description provided for @storefrontCacheFresh.
  ///
  /// In es, this message translates to:
  /// **'Copia guardada actualizada el {date}.'**
  String storefrontCacheFresh(String date);

  /// No description provided for @storefrontCacheStale.
  ///
  /// In es, this message translates to:
  /// **'Copia guardada del {date}. Los precios y la disponibilidad pueden haber cambiado.'**
  String storefrontCacheStale(String date);

  /// No description provided for @storefrontCacheRefreshing.
  ///
  /// In es, this message translates to:
  /// **'Actualizando en segundo plano…'**
  String get storefrontCacheRefreshing;

  /// Etiqueta de la navegación hacia Inicio.
  ///
  /// In es, this message translates to:
  /// **'Inicio'**
  String get navigationHome;

  /// Etiqueta de la navegación hacia el catálogo.
  ///
  /// In es, this message translates to:
  /// **'Catálogo'**
  String get navigationCatalog;

  /// Etiqueta de la navegación hacia los pedidos del cliente.
  ///
  /// In es, this message translates to:
  /// **'Pedidos'**
  String get navigationOrders;

  /// No description provided for @navigationCartBadge.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, =0{Carrito, sin productos} =1{Carrito, 1 producto} other{Carrito, {count} productos}}'**
  String navigationCartBadge(int count);

  /// No description provided for @navigationOrdersBadge.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, =0{Pedidos, sin pedidos activos} =1{Pedidos, 1 pedido activo} other{Pedidos, {count} pedidos activos}}'**
  String navigationOrdersBadge(int count);

  /// Etiqueta de la navegación hacia el carrito.
  ///
  /// In es, this message translates to:
  /// **'Carrito'**
  String get navigationCart;

  /// Etiqueta de la navegación hacia la cuenta.
  ///
  /// In es, this message translates to:
  /// **'Cuenta'**
  String get navigationAccount;

  /// Título de la pantalla Inicio.
  ///
  /// In es, this message translates to:
  /// **'Inicio'**
  String get homeTitle;

  /// Estado temporal de Inicio mientras no hay contenido público.
  ///
  /// In es, this message translates to:
  /// **'Pronto podrás descubrir aquí las novedades de la tienda.'**
  String get homeFoundationMessage;

  /// Título de la pantalla Catálogo.
  ///
  /// In es, this message translates to:
  /// **'Catálogo'**
  String get catalogTitle;

  /// Estado temporal del catálogo antes de su conexión.
  ///
  /// In es, this message translates to:
  /// **'El catálogo estará disponible aquí próximamente.'**
  String get catalogFoundationMessage;

  /// Título de la pantalla Carrito.
  ///
  /// In es, this message translates to:
  /// **'Carrito'**
  String get cartTitle;

  /// Estado temporal del carrito antes de que existan productos.
  ///
  /// In es, this message translates to:
  /// **'Tu carrito estará disponible cuando puedas elegir productos.'**
  String get cartFoundationMessage;

  /// Título de la pantalla Cuenta.
  ///
  /// In es, this message translates to:
  /// **'Cuenta'**
  String get accountTitle;

  /// Estado temporal de la cuenta antes de habilitar el acceso.
  ///
  /// In es, this message translates to:
  /// **'Podrás acceder a tu cuenta cuando esta función esté disponible.'**
  String get accountFoundationMessage;

  /// Título de bienvenida de Inicio.
  ///
  /// In es, this message translates to:
  /// **'Todo listo para empezar a explorar'**
  String get homeWelcomeTitle;

  /// Mensaje de bienvenida honesto mientras el catálogo aún no contiene datos.
  ///
  /// In es, this message translates to:
  /// **'Recorre las secciones de la tienda mientras preparamos el catálogo.'**
  String get homeWelcomeMessage;

  /// Etiqueta accesible del acceso a búsqueda en Inicio.
  ///
  /// In es, this message translates to:
  /// **'Buscar en la tienda'**
  String get homeSearchLabel;

  /// Texto orientativo del acceso a búsqueda en Inicio.
  ///
  /// In es, this message translates to:
  /// **'¿Qué estás buscando?'**
  String get homeSearchHint;

  /// No description provided for @homeSelectedStore.
  ///
  /// In es, this message translates to:
  /// **'Tienda seleccionada'**
  String get homeSelectedStore;

  /// No description provided for @homeDeliveryDestination.
  ///
  /// In es, this message translates to:
  /// **'Destino de entrega'**
  String get homeDeliveryDestination;

  /// No description provided for @homeStoreContextFallback.
  ///
  /// In es, this message translates to:
  /// **'Disponibilidad confirmada por la tienda'**
  String get homeStoreContextFallback;

  /// No description provided for @homeActiveOrderTitle.
  ///
  /// In es, this message translates to:
  /// **'Pedido activo'**
  String get homeActiveOrderTitle;

  /// No description provided for @homeActiveOrderSemantics.
  ///
  /// In es, this message translates to:
  /// **'Pedido activo {code}, estado {status}'**
  String homeActiveOrderSemantics(String code, String status);

  /// Título de la sección de categorías de Inicio.
  ///
  /// In es, this message translates to:
  /// **'Explora por categoría'**
  String get homeCategoriesTitle;

  /// Estado vacío de categorías sin inventar contenido comercial.
  ///
  /// In es, this message translates to:
  /// **'Las categorías aparecerán cuando el catálogo esté disponible.'**
  String get homeCategoriesMessage;

  /// Acción para abrir la vista de categorías del catálogo.
  ///
  /// In es, this message translates to:
  /// **'Ver categorías'**
  String get homeExploreCategories;

  /// Título de la futura sección de ofertas.
  ///
  /// In es, this message translates to:
  /// **'Ofertas'**
  String get homeOffersTitle;

  /// Título del estado vacío de ofertas.
  ///
  /// In es, this message translates to:
  /// **'Ofertas, próximamente'**
  String get homeOffersEmptyTitle;

  /// Mensaje del estado vacío de ofertas, sin promociones ficticias.
  ///
  /// In es, this message translates to:
  /// **'Aquí mostraremos ofertas reales cuando estén disponibles.'**
  String get homeOffersEmptyMessage;

  /// Título de la futura sección de productos destacados.
  ///
  /// In es, this message translates to:
  /// **'Productos destacados'**
  String get homeFeaturedTitle;

  /// Título del estado vacío de productos destacados.
  ///
  /// In es, this message translates to:
  /// **'Destacados, próximamente'**
  String get homeFeaturedEmptyTitle;

  /// Mensaje del estado vacío de destacados, sin productos ficticios.
  ///
  /// In es, this message translates to:
  /// **'Esta sección mostrará productos reales cuando el catálogo esté disponible.'**
  String get homeFeaturedEmptyMessage;

  /// Acción principal para abrir el catálogo.
  ///
  /// In es, this message translates to:
  /// **'Explorar catálogo'**
  String get homeExploreCatalog;

  /// No description provided for @homeLoadingTitle.
  ///
  /// In es, this message translates to:
  /// **'Cargando la tienda'**
  String get homeLoadingTitle;

  /// No description provided for @homeLoadingMessage.
  ///
  /// In es, this message translates to:
  /// **'Estamos preparando categorías, ofertas y productos destacados.'**
  String get homeLoadingMessage;

  /// No description provided for @homeLoadErrorTitle.
  ///
  /// In es, this message translates to:
  /// **'No pudimos cargar la tienda'**
  String get homeLoadErrorTitle;

  /// No description provided for @homeLoadErrorMessage.
  ///
  /// In es, this message translates to:
  /// **'Comprueba tu conexión y vuelve a intentarlo.'**
  String get homeLoadErrorMessage;

  /// No description provided for @homeUnavailableTitle.
  ///
  /// In es, this message translates to:
  /// **'La tienda no está disponible'**
  String get homeUnavailableTitle;

  /// No description provided for @homeUnavailableMessage.
  ///
  /// In es, this message translates to:
  /// **'El catálogo público no está disponible por el momento.'**
  String get homeUnavailableMessage;

  /// No description provided for @homeImageUnavailable.
  ///
  /// In es, this message translates to:
  /// **'Imagen no disponible'**
  String get homeImageUnavailable;

  /// No description provided for @homePreviousPrice.
  ///
  /// In es, this message translates to:
  /// **'Antes {price}'**
  String homePreviousPrice(String price);

  /// No description provided for @homeDiscountPercent.
  ///
  /// In es, this message translates to:
  /// **'{percent}% de descuento'**
  String homeDiscountPercent(String percent);

  /// Etiqueta accesible del control de búsqueda del catálogo.
  ///
  /// In es, this message translates to:
  /// **'Buscar en el catálogo'**
  String get catalogSearchLabel;

  /// Texto orientativo del control de búsqueda del catálogo.
  ///
  /// In es, this message translates to:
  /// **'Busca productos o categorías'**
  String get catalogSearchHint;

  /// No description provided for @catalogSearchMinimum.
  ///
  /// In es, this message translates to:
  /// **'Escribe al menos 2 caracteres para buscar.'**
  String get catalogSearchMinimum;

  /// No description provided for @catalogClearSearch.
  ///
  /// In es, this message translates to:
  /// **'Borrar búsqueda'**
  String get catalogClearSearch;

  /// Etiqueta del futuro control de filtros.
  ///
  /// In es, this message translates to:
  /// **'Filtrar'**
  String get catalogFilterLabel;

  /// Etiqueta del futuro control de orden.
  ///
  /// In es, this message translates to:
  /// **'Ordenar'**
  String get catalogSortLabel;

  /// Explica por qué los controles futuros aún no están habilitados.
  ///
  /// In es, this message translates to:
  /// **'La búsqueda, los filtros y el orden estarán disponibles en el siguiente paso.'**
  String get catalogControlsUnavailable;

  /// No description provided for @catalogFiltersLabel.
  ///
  /// In es, this message translates to:
  /// **'Filtros del catálogo'**
  String get catalogFiltersLabel;

  /// No description provided for @catalogLoadedCount.
  ///
  /// In es, this message translates to:
  /// **'{count, plural, =0{No hay productos cargados} =1{1 producto cargado} other{{count} productos cargados}}'**
  String catalogLoadedCount(int count);

  /// No description provided for @catalogShowFilters.
  ///
  /// In es, this message translates to:
  /// **'Mostrar filtros'**
  String get catalogShowFilters;

  /// No description provided for @catalogHideFilters.
  ///
  /// In es, this message translates to:
  /// **'Ocultar filtros'**
  String get catalogHideFilters;

  /// No description provided for @catalogFiltersUnavailableDuringSearch.
  ///
  /// In es, this message translates to:
  /// **'Durante la búsqueda puedes filtrar por categoría. Borra la búsqueda para usar disponibilidad, descuentos u orden.'**
  String get catalogFiltersUnavailableDuringSearch;

  /// No description provided for @catalogAvailabilityLabel.
  ///
  /// In es, this message translates to:
  /// **'Disponibilidad'**
  String get catalogAvailabilityLabel;

  /// No description provided for @catalogAvailabilityAll.
  ///
  /// In es, this message translates to:
  /// **'Toda'**
  String get catalogAvailabilityAll;

  /// No description provided for @catalogAvailabilityAvailable.
  ///
  /// In es, this message translates to:
  /// **'Disponible'**
  String get catalogAvailabilityAvailable;

  /// No description provided for @catalogAvailabilityLowStock.
  ///
  /// In es, this message translates to:
  /// **'Pocas unidades'**
  String get catalogAvailabilityLowStock;

  /// No description provided for @catalogAvailabilityUnavailable.
  ///
  /// In es, this message translates to:
  /// **'No disponible'**
  String get catalogAvailabilityUnavailable;

  /// No description provided for @catalogAvailabilityReservationOnly.
  ///
  /// In es, this message translates to:
  /// **'Solo reserva'**
  String get catalogAvailabilityReservationOnly;

  /// No description provided for @catalogAvailabilityPickupOnly.
  ///
  /// In es, this message translates to:
  /// **'Solo retiro'**
  String get catalogAvailabilityPickupOnly;

  /// No description provided for @catalogAvailabilityDeliveryOnly.
  ///
  /// In es, this message translates to:
  /// **'Solo entrega'**
  String get catalogAvailabilityDeliveryOnly;

  /// No description provided for @catalogDiscountedOnly.
  ///
  /// In es, this message translates to:
  /// **'Solo con descuento'**
  String get catalogDiscountedOnly;

  /// No description provided for @catalogSortCatalog.
  ///
  /// In es, this message translates to:
  /// **'Orden del catálogo'**
  String get catalogSortCatalog;

  /// No description provided for @catalogSortName.
  ///
  /// In es, this message translates to:
  /// **'Nombre'**
  String get catalogSortName;

  /// No description provided for @catalogSortPriceAscending.
  ///
  /// In es, this message translates to:
  /// **'Precio: menor a mayor'**
  String get catalogSortPriceAscending;

  /// No description provided for @catalogSortPriceDescending.
  ///
  /// In es, this message translates to:
  /// **'Precio: mayor a menor'**
  String get catalogSortPriceDescending;

  /// No description provided for @catalogResetFilters.
  ///
  /// In es, this message translates to:
  /// **'Restablecer filtros'**
  String get catalogResetFilters;

  /// No description provided for @productDetailTitle.
  ///
  /// In es, this message translates to:
  /// **'Detalle del producto'**
  String get productDetailTitle;

  /// No description provided for @productDetailLoading.
  ///
  /// In es, this message translates to:
  /// **'Cargando el producto'**
  String get productDetailLoading;

  /// No description provided for @productDetailUnavailableTitle.
  ///
  /// In es, this message translates to:
  /// **'Producto no disponible'**
  String get productDetailUnavailableTitle;

  /// No description provided for @productDetailUnavailableMessage.
  ///
  /// In es, this message translates to:
  /// **'Este producto no está publicado o ya no está disponible.'**
  String get productDetailUnavailableMessage;

  /// No description provided for @productDetailOfflineTitle.
  ///
  /// In es, this message translates to:
  /// **'Estás sin conexión'**
  String get productDetailOfflineTitle;

  /// No description provided for @productDetailOfflineMessage.
  ///
  /// In es, this message translates to:
  /// **'Conéctate a internet para cargar el detalle actualizado.'**
  String get productDetailOfflineMessage;

  /// No description provided for @productDetailErrorTitle.
  ///
  /// In es, this message translates to:
  /// **'No pudimos cargar el producto'**
  String get productDetailErrorTitle;

  /// No description provided for @productDetailErrorMessage.
  ///
  /// In es, this message translates to:
  /// **'Inténtalo de nuevo. No se mostraron datos incompletos.'**
  String get productDetailErrorMessage;

  /// No description provided for @productDetailDescriptionLabel.
  ///
  /// In es, this message translates to:
  /// **'Descripción'**
  String get productDetailDescriptionLabel;

  /// No description provided for @productDetailNoDescription.
  ///
  /// In es, this message translates to:
  /// **'No hay una descripción pública disponible.'**
  String get productDetailNoDescription;

  /// No description provided for @productDetailCategoryLabel.
  ///
  /// In es, this message translates to:
  /// **'Categoría'**
  String get productDetailCategoryLabel;

  /// No description provided for @productDetailBrandLabel.
  ///
  /// In es, this message translates to:
  /// **'Marca'**
  String get productDetailBrandLabel;

  /// No description provided for @productDetailPriceLabel.
  ///
  /// In es, this message translates to:
  /// **'Precio'**
  String get productDetailPriceLabel;

  /// No description provided for @productDetailSavings.
  ///
  /// In es, this message translates to:
  /// **'Ahorras {amount}'**
  String productDetailSavings(String amount);

  /// No description provided for @productDetailImagePosition.
  ///
  /// In es, this message translates to:
  /// **'Imagen {current} de {total}'**
  String productDetailImagePosition(int current, int total);

  /// No description provided for @productDetailAvailabilityLabel.
  ///
  /// In es, this message translates to:
  /// **'Disponibilidad comercial'**
  String get productDetailAvailabilityLabel;

  /// No description provided for @productDetailFulfillmentLabel.
  ///
  /// In es, this message translates to:
  /// **'Opciones de compra'**
  String get productDetailFulfillmentLabel;

  /// No description provided for @productDetailPickup.
  ///
  /// In es, this message translates to:
  /// **'Retiro en tienda'**
  String get productDetailPickup;

  /// No description provided for @productDetailDelivery.
  ///
  /// In es, this message translates to:
  /// **'Entrega'**
  String get productDetailDelivery;

  /// No description provided for @productDetailReservation.
  ///
  /// In es, this message translates to:
  /// **'Reserva'**
  String get productDetailReservation;

  /// No description provided for @productDetailPromotionLabel.
  ///
  /// In es, this message translates to:
  /// **'Promoción activa'**
  String get productDetailPromotionLabel;

  /// Título accesible del selector de categorías públicas.
  ///
  /// In es, this message translates to:
  /// **'Categorías'**
  String get catalogCategoriesLabel;

  /// Opción del catálogo que elimina el filtro de categoría.
  ///
  /// In es, this message translates to:
  /// **'Todos'**
  String get catalogAllCategories;

  /// Estado accesible mientras se carga otra página keyset.
  ///
  /// In es, this message translates to:
  /// **'Cargando más productos'**
  String get catalogLoadingMore;

  /// Título del error incremental sin eliminar productos visibles.
  ///
  /// In es, this message translates to:
  /// **'No pudimos cargar más productos'**
  String get catalogLoadMoreError;

  /// Título del estado de conexión del catálogo.
  ///
  /// In es, this message translates to:
  /// **'Preparando el catálogo'**
  String get catalogConnectingTitle;

  /// Mensaje del estado de conexión del catálogo.
  ///
  /// In es, this message translates to:
  /// **'Estamos comprobando si la tienda está disponible.'**
  String get catalogConnectingMessage;

  /// Título del catálogo vacío.
  ///
  /// In es, this message translates to:
  /// **'No hay productos publicados'**
  String get catalogEmptyTitle;

  /// Mensaje del catálogo vacío.
  ///
  /// In es, this message translates to:
  /// **'Prueba otra categoría o vuelve más tarde.'**
  String get catalogEmptyMessage;

  /// Título del estado sin conexión del catálogo.
  ///
  /// In es, this message translates to:
  /// **'Estás sin conexión'**
  String get catalogOfflineTitle;

  /// Mensaje recuperable del catálogo sin conexión.
  ///
  /// In es, this message translates to:
  /// **'Comprueba tu conexión y vuelve a intentarlo. El resto de la app sigue disponible.'**
  String get catalogOfflineMessage;

  /// Título del estado de servicio no disponible.
  ///
  /// In es, this message translates to:
  /// **'La tienda no está disponible'**
  String get catalogUnavailableTitle;

  /// Mensaje temporal de servicio no disponible.
  ///
  /// In es, this message translates to:
  /// **'No podemos preparar el catálogo público por el momento.'**
  String get catalogUnavailableMessage;

  /// Título del estado de error recuperable.
  ///
  /// In es, this message translates to:
  /// **'No pudimos comprobar la tienda'**
  String get catalogRetryTitle;

  /// Mensaje del estado de error recuperable.
  ///
  /// In es, this message translates to:
  /// **'Inténtalo de nuevo. También puedes seguir explorando otras secciones.'**
  String get catalogRetryMessage;

  /// Título del carrito vacío.
  ///
  /// In es, this message translates to:
  /// **'Tu carrito está vacío'**
  String get cartEmptyTitle;

  /// Mensaje del carrito vacío sin prometer precios ni disponibilidad.
  ///
  /// In es, this message translates to:
  /// **'Cuando el catálogo esté disponible, podrás agregar productos aquí.'**
  String get cartEmptyMessage;

  /// Acción del carrito vacío para abrir el catálogo.
  ///
  /// In es, this message translates to:
  /// **'Explorar catálogo'**
  String get cartExploreCatalog;

  /// Título de Cuenta para una persona invitada.
  ///
  /// In es, this message translates to:
  /// **'Tu cuenta'**
  String get accountGuestTitle;

  /// Explica el beneficio del acceso sin bloquear la navegación invitada.
  ///
  /// In es, this message translates to:
  /// **'Inicia sesión para acceder a funciones personales. Puedes seguir explorando sin una cuenta.'**
  String get accountGuestBenefit;

  /// Acción de autenticación con Google.
  ///
  /// In es, this message translates to:
  /// **'Continuar con Google'**
  String get accountContinueWithGoogle;

  /// Aviso honesto cuando la autenticación aún no está habilitada.
  ///
  /// In es, this message translates to:
  /// **'El acceso con Google estará disponible próximamente.'**
  String get accountGoogleComingSoon;

  /// Acción para continuar la navegación pública sin iniciar sesión.
  ///
  /// In es, this message translates to:
  /// **'Seguir explorando como invitado'**
  String get accountBrowseAsGuest;

  /// Título de Cuenta para una sesión autenticada.
  ///
  /// In es, this message translates to:
  /// **'Sesión iniciada'**
  String get accountAuthenticatedTitle;

  /// Nombre seguro cuando el perfil autenticado no incluye uno.
  ///
  /// In es, this message translates to:
  /// **'Cliente'**
  String get accountNameFallback;

  /// Texto seguro cuando la sesión no incluye correo.
  ///
  /// In es, this message translates to:
  /// **'Correo no disponible'**
  String get accountEmailFallback;

  /// Confirmación breve de sesión autenticada.
  ///
  /// In es, this message translates to:
  /// **'Tu sesión está activa.'**
  String get accountSessionActive;

  /// Acción para cerrar la sesión.
  ///
  /// In es, this message translates to:
  /// **'Cerrar sesión'**
  String get accountLogout;

  /// No description provided for @accountPersonalSettingsTitle.
  ///
  /// In es, this message translates to:
  /// **'Perfil, direcciones y privacidad'**
  String get accountPersonalSettingsTitle;

  /// No description provided for @accountPersonalSettingsDescription.
  ///
  /// In es, this message translates to:
  /// **'Gestiona tu identidad, idioma, direcciones y datos Storefront.'**
  String get accountPersonalSettingsDescription;

  /// No description provided for @accountNotificationsDescription.
  ///
  /// In es, this message translates to:
  /// **'Elige cómo recibir novedades reales de tus pedidos.'**
  String get accountNotificationsDescription;

  /// No description provided for @accountOpenSourceLicenses.
  ///
  /// In es, this message translates to:
  /// **'Licencias de código abierto'**
  String get accountOpenSourceLicenses;

  /// No description provided for @accountOpenSourceLicensesDescription.
  ///
  /// In es, this message translates to:
  /// **'Consulta las licencias del software incluido en esta aplicación.'**
  String get accountOpenSourceLicensesDescription;

  /// Título mientras se inicia el acceso con Google.
  ///
  /// In es, this message translates to:
  /// **'Abriendo el acceso seguro'**
  String get accountSigningInTitle;

  /// Instrucción segura durante el flujo OAuth externo.
  ///
  /// In es, this message translates to:
  /// **'Completa el acceso en el navegador y vuelve a la aplicación.'**
  String get accountSigningInMessage;

  /// Acción para cancelar el flujo OAuth pendiente.
  ///
  /// In es, this message translates to:
  /// **'Cancelar acceso'**
  String get accountCancelSignIn;

  /// Título mientras se limpia un flujo OAuth cancelado.
  ///
  /// In es, this message translates to:
  /// **'Cancelando el acceso'**
  String get accountCancellingTitle;

  /// Mensaje durante la cancelación del flujo OAuth.
  ///
  /// In es, this message translates to:
  /// **'Estamos cerrando este intento de acceso de forma segura.'**
  String get accountCancellingMessage;

  /// Título de cancelación no crítica del acceso.
  ///
  /// In es, this message translates to:
  /// **'Acceso cancelado'**
  String get accountCancelledTitle;

  /// Mensaje de cancelación recuperable.
  ///
  /// In es, this message translates to:
  /// **'No se hizo ningún cambio en tu cuenta. Puedes intentarlo de nuevo.'**
  String get accountCancelledMessage;

  /// Acción manual para reintentar el acceso.
  ///
  /// In es, this message translates to:
  /// **'Intentar de nuevo'**
  String get accountRetry;

  /// Título genérico de error recuperable de autenticación.
  ///
  /// In es, this message translates to:
  /// **'No pudimos iniciar sesión'**
  String get accountAuthErrorTitle;

  /// Título de error de configuración o almacenamiento seguro.
  ///
  /// In es, this message translates to:
  /// **'Acceso no disponible'**
  String get accountConfigurationErrorTitle;

  /// Estado mientras se elimina la sesión local.
  ///
  /// In es, this message translates to:
  /// **'Cerrando sesión…'**
  String get accountSigningOut;

  /// Error de autenticación sin conexión.
  ///
  /// In es, this message translates to:
  /// **'Comprueba tu conexión y vuelve a intentarlo.'**
  String get accountAuthOffline;

  /// Error temporal del proveedor OAuth.
  ///
  /// In es, this message translates to:
  /// **'Google no está disponible por el momento. Inténtalo más tarde.'**
  String get accountAuthProviderUnavailable;

  /// Error al abrir el navegador externo.
  ///
  /// In es, this message translates to:
  /// **'No pudimos abrir el navegador para continuar.'**
  String get accountAuthBrowserLaunchFailed;

  /// Error seguro para un callback OAuth rechazado.
  ///
  /// In es, this message translates to:
  /// **'El retorno de acceso no era válido. Inicia un intento nuevo.'**
  String get accountAuthInvalidCallback;

  /// Aviso cuando una sesión expira o es revocada.
  ///
  /// In es, this message translates to:
  /// **'Tu sesión terminó. Inicia sesión de nuevo cuando quieras.'**
  String get accountAuthSessionExpired;

  /// Error cerrado de almacenamiento seguro.
  ///
  /// In es, this message translates to:
  /// **'Este dispositivo no puede proteger la sesión de forma segura.'**
  String get accountAuthSecureStorageUnavailable;

  /// Error seguro de configuración OAuth.
  ///
  /// In es, this message translates to:
  /// **'El acceso con Google no está configurado para este entorno.'**
  String get accountAuthConfiguration;

  /// Error de autenticación inesperado sin detalles técnicos.
  ///
  /// In es, this message translates to:
  /// **'Ocurrió un problema inesperado. Puedes intentarlo de nuevo.'**
  String get accountAuthUnexpected;

  /// Etiqueta accesible del avatar de la cuenta.
  ///
  /// In es, this message translates to:
  /// **'Avatar de {name}'**
  String accountAvatarLabel(String name);

  /// Etiqueta breve para funciones futuras no habilitadas.
  ///
  /// In es, this message translates to:
  /// **'Próximamente'**
  String get storefrontComingSoonLabel;

  /// No description provided for @favoritesTitle.
  ///
  /// In es, this message translates to:
  /// **'Favoritos'**
  String get favoritesTitle;

  /// No description provided for @favoritesOpen.
  ///
  /// In es, this message translates to:
  /// **'Ver favoritos'**
  String get favoritesOpen;

  /// No description provided for @favoritesEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Aún no tienes favoritos'**
  String get favoritesEmptyTitle;

  /// No description provided for @favoritesEmptyMessage.
  ///
  /// In es, this message translates to:
  /// **'Guarda productos para encontrarlos rápidamente, incluso sin conexión.'**
  String get favoritesEmptyMessage;

  /// No description provided for @favoritesErrorTitle.
  ///
  /// In es, this message translates to:
  /// **'No pudimos abrir tus favoritos'**
  String get favoritesErrorTitle;

  /// No description provided for @favoritesErrorMessage.
  ///
  /// In es, this message translates to:
  /// **'Vuelve a intentarlo. Tus selecciones permanecen en este dispositivo.'**
  String get favoritesErrorMessage;

  /// No description provided for @favoriteAdd.
  ///
  /// In es, this message translates to:
  /// **'Agregar a favoritos'**
  String get favoriteAdd;

  /// No description provided for @favoriteRemove.
  ///
  /// In es, this message translates to:
  /// **'Quitar de favoritos'**
  String get favoriteRemove;

  /// No description provided for @favoriteAdded.
  ///
  /// In es, this message translates to:
  /// **'Producto agregado a favoritos.'**
  String get favoriteAdded;

  /// No description provided for @favoriteRemoved.
  ///
  /// In es, this message translates to:
  /// **'Producto quitado de favoritos.'**
  String get favoriteRemoved;

  /// No description provided for @favoriteUnavailableTitle.
  ///
  /// In es, this message translates to:
  /// **'Producto no disponible'**
  String get favoriteUnavailableTitle;

  /// No description provided for @favoriteUnavailableMessage.
  ///
  /// In es, this message translates to:
  /// **'Puedes conservar este favorito o quitarlo de la lista.'**
  String get favoriteUnavailableMessage;

  /// No description provided for @productShare.
  ///
  /// In es, this message translates to:
  /// **'Compartir producto'**
  String get productShare;

  /// Texto público enviado al diálogo nativo de compartir.
  ///
  /// In es, this message translates to:
  /// **'Mira {name} en Merchandise Control:\n{uri}'**
  String productShareText(String name, String uri);

  /// No description provided for @productShareError.
  ///
  /// In es, this message translates to:
  /// **'No pudimos abrir las opciones para compartir.'**
  String get productShareError;

  /// No description provided for @customerAccountLoading.
  ///
  /// In es, this message translates to:
  /// **'Cargando tus datos de cuenta'**
  String get customerAccountLoading;

  /// No description provided for @customerAccountRetry.
  ///
  /// In es, this message translates to:
  /// **'Volver a intentar'**
  String get customerAccountRetry;

  /// No description provided for @customerAccountOffline.
  ///
  /// In es, this message translates to:
  /// **'Estás sin conexión. Conservamos los datos ya cargados; vuelve a intentar antes de guardar cambios.'**
  String get customerAccountOffline;

  /// No description provided for @customerAccountUnauthorized.
  ///
  /// In es, this message translates to:
  /// **'Tu sesión ya no permite esta operación. Vuelve a iniciar sesión.'**
  String get customerAccountUnauthorized;

  /// No description provided for @customerAccountInvalid.
  ///
  /// In es, this message translates to:
  /// **'Revisa los datos ingresados antes de continuar.'**
  String get customerAccountInvalid;

  /// No description provided for @customerAccountConflict.
  ///
  /// In es, this message translates to:
  /// **'Los datos cambiaron en otro lugar. Actualiza e inténtalo de nuevo.'**
  String get customerAccountConflict;

  /// No description provided for @customerAccountTimeout.
  ///
  /// In es, this message translates to:
  /// **'La operación tardó demasiado. Puedes reintentar sin duplicarla.'**
  String get customerAccountTimeout;

  /// No description provided for @customerAccountUnavailable.
  ///
  /// In es, this message translates to:
  /// **'Los datos de tu cuenta no están disponibles por el momento.'**
  String get customerAccountUnavailable;

  /// No description provided for @customerAccountUnexpected.
  ///
  /// In es, this message translates to:
  /// **'No pudimos completar la operación. Tus cambios no se muestran como confirmados.'**
  String get customerAccountUnexpected;

  /// No description provided for @customerProfileTitle.
  ///
  /// In es, this message translates to:
  /// **'Perfil'**
  String get customerProfileTitle;

  /// No description provided for @customerProfileDescription.
  ///
  /// In es, this message translates to:
  /// **'Elige cómo quieres aparecer y el idioma de la aplicación.'**
  String get customerProfileDescription;

  /// No description provided for @customerProfileNameLabel.
  ///
  /// In es, this message translates to:
  /// **'Nombre visible'**
  String get customerProfileNameLabel;

  /// No description provided for @customerProfileNameHint.
  ///
  /// In es, this message translates to:
  /// **'Opcional'**
  String get customerProfileNameHint;

  /// No description provided for @customerProfileLanguageLabel.
  ///
  /// In es, this message translates to:
  /// **'Idioma'**
  String get customerProfileLanguageLabel;

  /// No description provided for @customerProfileLanguageEsCl.
  ///
  /// In es, this message translates to:
  /// **'Español (Chile)'**
  String get customerProfileLanguageEsCl;

  /// No description provided for @customerProfileLanguageIt.
  ///
  /// In es, this message translates to:
  /// **'Italiano'**
  String get customerProfileLanguageIt;

  /// No description provided for @customerProfileLanguageEn.
  ///
  /// In es, this message translates to:
  /// **'English'**
  String get customerProfileLanguageEn;

  /// No description provided for @customerProfileLanguageZhHans.
  ///
  /// In es, this message translates to:
  /// **'简体中文'**
  String get customerProfileLanguageZhHans;

  /// No description provided for @customerProfileSave.
  ///
  /// In es, this message translates to:
  /// **'Guardar perfil'**
  String get customerProfileSave;

  /// No description provided for @customerProfileSaved.
  ///
  /// In es, this message translates to:
  /// **'Perfil guardado.'**
  String get customerProfileSaved;

  /// No description provided for @customerProfileDeleted.
  ///
  /// In es, this message translates to:
  /// **'Los datos públicos del perfil se restablecieron.'**
  String get customerProfileDeleted;

  /// No description provided for @customerProfileResetTitle.
  ///
  /// In es, this message translates to:
  /// **'Restablecer perfil'**
  String get customerProfileResetTitle;

  /// No description provided for @customerProfileResetMessage.
  ///
  /// In es, this message translates to:
  /// **'Se eliminarán el nombre, el idioma guardado y el consentimiento del perfil. Tus direcciones y tu acceso permanecerán sin cambios.'**
  String get customerProfileResetMessage;

  /// No description provided for @customerProfileResetAction.
  ///
  /// In es, this message translates to:
  /// **'Restablecer'**
  String get customerProfileResetAction;

  /// No description provided for @customerAddressesTitle.
  ///
  /// In es, this message translates to:
  /// **'Direcciones'**
  String get customerAddressesTitle;

  /// No description provided for @customerAddressesDescription.
  ///
  /// In es, this message translates to:
  /// **'Guarda datos postales para usarlos más adelante. La disponibilidad de entrega se valida en el checkout.'**
  String get customerAddressesDescription;

  /// No description provided for @customerAddressesEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Aún no tienes direcciones'**
  String get customerAddressesEmptyTitle;

  /// No description provided for @customerAddressesEmptyMessage.
  ///
  /// In es, this message translates to:
  /// **'Agrega una dirección cuando quieras preparar una entrega.'**
  String get customerAddressesEmptyMessage;

  /// No description provided for @customerAddressAdd.
  ///
  /// In es, this message translates to:
  /// **'Agregar dirección'**
  String get customerAddressAdd;

  /// No description provided for @customerAddressEdit.
  ///
  /// In es, this message translates to:
  /// **'Editar dirección'**
  String get customerAddressEdit;

  /// No description provided for @customerAddressDeleteTitle.
  ///
  /// In es, this message translates to:
  /// **'Eliminar dirección'**
  String get customerAddressDeleteTitle;

  /// No description provided for @customerAddressDeleteMessage.
  ///
  /// In es, this message translates to:
  /// **'¿Eliminar la dirección “{label}”?'**
  String customerAddressDeleteMessage(String label);

  /// No description provided for @customerAddressDeleteAction.
  ///
  /// In es, this message translates to:
  /// **'Eliminar'**
  String get customerAddressDeleteAction;

  /// No description provided for @customerAddressSaved.
  ///
  /// In es, this message translates to:
  /// **'Dirección guardada.'**
  String get customerAddressSaved;

  /// No description provided for @customerAddressDeleted.
  ///
  /// In es, this message translates to:
  /// **'Dirección eliminada.'**
  String get customerAddressDeleted;

  /// No description provided for @customerAddressDefault.
  ///
  /// In es, this message translates to:
  /// **'Predeterminada'**
  String get customerAddressDefault;

  /// No description provided for @customerAddressSetDefault.
  ///
  /// In es, this message translates to:
  /// **'Usar como predeterminada'**
  String get customerAddressSetDefault;

  /// No description provided for @customerAddressDefaultChanged.
  ///
  /// In es, this message translates to:
  /// **'Dirección predeterminada actualizada.'**
  String get customerAddressDefaultChanged;

  /// No description provided for @customerAddressLabel.
  ///
  /// In es, this message translates to:
  /// **'Etiqueta'**
  String get customerAddressLabel;

  /// No description provided for @customerAddressRecipient.
  ///
  /// In es, this message translates to:
  /// **'Nombre de quien recibe'**
  String get customerAddressRecipient;

  /// No description provided for @customerAddressPhone.
  ///
  /// In es, this message translates to:
  /// **'Teléfono del destinatario (E.164)'**
  String get customerAddressPhone;

  /// No description provided for @deliveryContextTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Dónde quieres recibir tu pedido?'**
  String get deliveryContextTitle;

  /// No description provided for @deliveryContextDelivery.
  ///
  /// In es, this message translates to:
  /// **'Entrega'**
  String get deliveryContextDelivery;

  /// No description provided for @deliveryContextPickup.
  ///
  /// In es, this message translates to:
  /// **'Retiro'**
  String get deliveryContextPickup;

  /// No description provided for @deliveryContextCurrent.
  ///
  /// In es, this message translates to:
  /// **'Selección actual'**
  String get deliveryContextCurrent;

  /// No description provided for @deliveryContextUseLocation.
  ///
  /// In es, this message translates to:
  /// **'Usar mi ubicación'**
  String get deliveryContextUseLocation;

  /// No description provided for @deliveryContextLocationRationaleTitle.
  ///
  /// In es, this message translates to:
  /// **'Usar tu ubicación una vez'**
  String get deliveryContextLocationRationaleTitle;

  /// No description provided for @deliveryContextLocationRationale.
  ///
  /// In es, this message translates to:
  /// **'Pediremos permiso después de tu confirmación y haremos una sola lectura. No se usa en segundo plano ni para analítica.'**
  String get deliveryContextLocationRationale;

  /// No description provided for @deliveryContextLocationContinue.
  ///
  /// In es, this message translates to:
  /// **'Continuar'**
  String get deliveryContextLocationContinue;

  /// No description provided for @deliveryContextLocationUnavailable.
  ///
  /// In es, this message translates to:
  /// **'La ubicación no está disponible. Puedes buscar o ingresar la dirección manualmente.'**
  String get deliveryContextLocationUnavailable;

  /// No description provided for @deliveryContextSearch.
  ///
  /// In es, this message translates to:
  /// **'Buscar dirección'**
  String get deliveryContextSearch;

  /// No description provided for @deliveryContextSearchHint.
  ///
  /// In es, this message translates to:
  /// **'Calle, número o sector'**
  String get deliveryContextSearchHint;

  /// No description provided for @deliveryContextSearchUnavailable.
  ///
  /// In es, this message translates to:
  /// **'La búsqueda del proveedor no está configurada. El ingreso manual sigue disponible.'**
  String get deliveryContextSearchUnavailable;

  /// No description provided for @deliveryContextSaved.
  ///
  /// In es, this message translates to:
  /// **'Direcciones guardadas'**
  String get deliveryContextSaved;

  /// No description provided for @deliveryContextRecent.
  ///
  /// In es, this message translates to:
  /// **'Direcciones recientes'**
  String get deliveryContextRecent;

  /// No description provided for @deliveryContextAdd.
  ///
  /// In es, this message translates to:
  /// **'Agregar dirección'**
  String get deliveryContextAdd;

  /// No description provided for @deliveryContextSignInToSave.
  ///
  /// In es, this message translates to:
  /// **'Inicia sesión para guardar una dirección.'**
  String get deliveryContextSignInToSave;

  /// No description provided for @deliveryContextGuestCommune.
  ///
  /// In es, this message translates to:
  /// **'Comuna de entrega'**
  String get deliveryContextGuestCommune;

  /// No description provided for @deliveryContextCheckArea.
  ///
  /// In es, this message translates to:
  /// **'Comprobar cobertura'**
  String get deliveryContextCheckArea;

  /// No description provided for @deliveryContextPickupPoints.
  ///
  /// In es, this message translates to:
  /// **'Puntos de retiro'**
  String get deliveryContextPickupPoints;

  /// No description provided for @deliveryContextSelect.
  ///
  /// In es, this message translates to:
  /// **'Seleccionar'**
  String get deliveryContextSelect;

  /// No description provided for @deliveryContextSelected.
  ///
  /// In es, this message translates to:
  /// **'Seleccionado'**
  String get deliveryContextSelected;

  /// No description provided for @deliveryContextServiceable.
  ///
  /// In es, this message translates to:
  /// **'Dirección con cobertura'**
  String get deliveryContextServiceable;

  /// No description provided for @deliveryContextUnsupported.
  ///
  /// In es, this message translates to:
  /// **'Dirección fuera de cobertura'**
  String get deliveryContextUnsupported;

  /// No description provided for @deliveryContextInvalid.
  ///
  /// In es, this message translates to:
  /// **'Selecciona una dirección o punto válido'**
  String get deliveryContextInvalid;

  /// No description provided for @deliveryContextTemporarilyUnavailable.
  ///
  /// In es, this message translates to:
  /// **'No hay una franja disponible por ahora'**
  String get deliveryContextTemporarilyUnavailable;

  /// No description provided for @deliveryContextEstimatedFee.
  ///
  /// In es, this message translates to:
  /// **'Entrega estimada: {fee}'**
  String deliveryContextEstimatedFee(String fee);

  /// No description provided for @deliveryContextEarliestSlot.
  ///
  /// In es, this message translates to:
  /// **'Primera franja: {slot}'**
  String deliveryContextEarliestSlot(String slot);

  /// No description provided for @deliveryContextOffline.
  ///
  /// In es, this message translates to:
  /// **'Mostrando el contexto guardado. Se volverá a validar al reconectar.'**
  String get deliveryContextOffline;

  /// No description provided for @deliveryContextRetry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get deliveryContextRetry;

  /// No description provided for @deliveryContextManualFallback.
  ///
  /// In es, this message translates to:
  /// **'La dirección también se puede ingresar y revisar sin mapa.'**
  String get deliveryContextManualFallback;

  /// No description provided for @notificationsTitle.
  ///
  /// In es, this message translates to:
  /// **'Notificaciones'**
  String get notificationsTitle;

  /// No description provided for @notificationsAll.
  ///
  /// In es, this message translates to:
  /// **'Todas'**
  String get notificationsAll;

  /// No description provided for @notificationsOrders.
  ///
  /// In es, this message translates to:
  /// **'Pedidos'**
  String get notificationsOrders;

  /// No description provided for @notificationsPayments.
  ///
  /// In es, this message translates to:
  /// **'Pagos'**
  String get notificationsPayments;

  /// No description provided for @notificationsSupport.
  ///
  /// In es, this message translates to:
  /// **'Asistencia'**
  String get notificationsSupport;

  /// No description provided for @notificationsMarkAllRead.
  ///
  /// In es, this message translates to:
  /// **'Marcar todo como leído'**
  String get notificationsMarkAllRead;

  /// No description provided for @notificationsEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'No hay notificaciones'**
  String get notificationsEmptyTitle;

  /// No description provided for @notificationsEmptyMessage.
  ///
  /// In es, this message translates to:
  /// **'Las actualizaciones de pedidos, pagos y asistencia aparecerán aquí.'**
  String get notificationsEmptyMessage;

  /// No description provided for @notificationsOffline.
  ///
  /// In es, this message translates to:
  /// **'Mostrando notificaciones guardadas sin conexión.'**
  String get notificationsOffline;

  /// No description provided for @notificationsLoadMore.
  ///
  /// In es, this message translates to:
  /// **'Cargar más'**
  String get notificationsLoadMore;

  /// No description provided for @notificationsUnread.
  ///
  /// In es, this message translates to:
  /// **'No leída'**
  String get notificationsUnread;

  /// No description provided for @notificationOrderTitle.
  ///
  /// In es, this message translates to:
  /// **'Actualización del pedido'**
  String get notificationOrderTitle;

  /// No description provided for @notificationOrderBody.
  ///
  /// In es, this message translates to:
  /// **'Hay una nueva actualización de tu pedido.'**
  String get notificationOrderBody;

  /// No description provided for @notificationPaymentTitle.
  ///
  /// In es, this message translates to:
  /// **'Actualización del pago'**
  String get notificationPaymentTitle;

  /// No description provided for @notificationPaymentBody.
  ///
  /// In es, this message translates to:
  /// **'Cambió el estado de pago de tu pedido.'**
  String get notificationPaymentBody;

  /// No description provided for @notificationSupportTitle.
  ///
  /// In es, this message translates to:
  /// **'Actualización de asistencia'**
  String get notificationSupportTitle;

  /// No description provided for @notificationSupportBody.
  ///
  /// In es, this message translates to:
  /// **'Hay una nueva actualización de tu solicitud.'**
  String get notificationSupportBody;

  /// No description provided for @notificationSystemTitle.
  ///
  /// In es, this message translates to:
  /// **'Información de la tienda'**
  String get notificationSystemTitle;

  /// No description provided for @notificationSystemBody.
  ///
  /// In es, this message translates to:
  /// **'Hay una actualización importante de la tienda.'**
  String get notificationSystemBody;

  /// No description provided for @customerAddressLine1.
  ///
  /// In es, this message translates to:
  /// **'Dirección'**
  String get customerAddressLine1;

  /// No description provided for @customerAddressLine2.
  ///
  /// In es, this message translates to:
  /// **'Depto., oficina u otra referencia (opcional)'**
  String get customerAddressLine2;

  /// No description provided for @customerAddressCommune.
  ///
  /// In es, this message translates to:
  /// **'Comuna'**
  String get customerAddressCommune;

  /// No description provided for @customerAddressRegion.
  ///
  /// In es, this message translates to:
  /// **'Región'**
  String get customerAddressRegion;

  /// No description provided for @customerAddressPostalCode.
  ///
  /// In es, this message translates to:
  /// **'Código postal (opcional)'**
  String get customerAddressPostalCode;

  /// No description provided for @customerAddressCountryCode.
  ///
  /// In es, this message translates to:
  /// **'Código de país'**
  String get customerAddressCountryCode;

  /// No description provided for @customerAddressInstructions.
  ///
  /// In es, this message translates to:
  /// **'Indicaciones de entrega (opcional)'**
  String get customerAddressInstructions;

  /// No description provided for @customerAddressSemantics.
  ///
  /// In es, this message translates to:
  /// **'Dirección {label}: {address}, {commune}'**
  String customerAddressSemantics(String label, String address, String commune);

  /// No description provided for @customerPrivacyTitle.
  ///
  /// In es, this message translates to:
  /// **'Privacidad y datos'**
  String get customerPrivacyTitle;

  /// No description provided for @customerPrivacyDescription.
  ///
  /// In es, this message translates to:
  /// **'Tú decides el consentimiento y puedes consultar una copia de los datos Storefront asociados a tu cuenta.'**
  String get customerPrivacyDescription;

  /// No description provided for @customerPrivacyConsentTitle.
  ///
  /// In es, this message translates to:
  /// **'Consentimiento de privacidad'**
  String get customerPrivacyConsentTitle;

  /// No description provided for @customerPrivacyConsentDescription.
  ///
  /// In es, this message translates to:
  /// **'Registra o revoca tu aceptación de la versión vigente. No se activa de forma implícita.'**
  String get customerPrivacyConsentDescription;

  /// No description provided for @customerPrivacyConsentUpdated.
  ///
  /// In es, this message translates to:
  /// **'Preferencia de privacidad actualizada.'**
  String get customerPrivacyConsentUpdated;

  /// No description provided for @customerDataExportAction.
  ///
  /// In es, this message translates to:
  /// **'Ver mi exportación de datos'**
  String get customerDataExportAction;

  /// No description provided for @customerDataExportTitle.
  ///
  /// In es, this message translates to:
  /// **'Tus datos Storefront'**
  String get customerDataExportTitle;

  /// No description provided for @customerDeletionTitle.
  ///
  /// In es, this message translates to:
  /// **'Eliminación de cuenta'**
  String get customerDeletionTitle;

  /// No description provided for @customerDeletionDescription.
  ///
  /// In es, this message translates to:
  /// **'Puedes solicitar una eliminación revisable. La app no borra tu cuenta de inmediato.'**
  String get customerDeletionDescription;

  /// No description provided for @customerDeletionPending.
  ///
  /// In es, this message translates to:
  /// **'Tu solicitud está pendiente y será procesada según la política de retención.'**
  String get customerDeletionPending;

  /// No description provided for @customerDeletionConfirmTitle.
  ///
  /// In es, this message translates to:
  /// **'Solicitar eliminación de cuenta'**
  String get customerDeletionConfirmTitle;

  /// No description provided for @customerDeletionConfirmMessage.
  ///
  /// In es, this message translates to:
  /// **'La solicitud se registrará para revisión. No se cerrará tu sesión ni se borrarán datos de inmediato.'**
  String get customerDeletionConfirmMessage;

  /// No description provided for @customerDeletionRequestAction.
  ///
  /// In es, this message translates to:
  /// **'Solicitar eliminación'**
  String get customerDeletionRequestAction;

  /// No description provided for @customerDeletionCancelAction.
  ///
  /// In es, this message translates to:
  /// **'Cancelar solicitud'**
  String get customerDeletionCancelAction;

  /// No description provided for @customerDeletionRequested.
  ///
  /// In es, this message translates to:
  /// **'Solicitud de eliminación registrada.'**
  String get customerDeletionRequested;

  /// No description provided for @customerDeletionCancelled.
  ///
  /// In es, this message translates to:
  /// **'Solicitud de eliminación cancelada.'**
  String get customerDeletionCancelled;

  /// No description provided for @customerDialogCancel.
  ///
  /// In es, this message translates to:
  /// **'Cancelar'**
  String get customerDialogCancel;

  /// No description provided for @customerDialogSave.
  ///
  /// In es, this message translates to:
  /// **'Guardar'**
  String get customerDialogSave;

  /// No description provided for @customerDialogClose.
  ///
  /// In es, this message translates to:
  /// **'Cerrar'**
  String get customerDialogClose;

  /// No description provided for @customerFieldRequired.
  ///
  /// In es, this message translates to:
  /// **'Este campo es obligatorio.'**
  String get customerFieldRequired;

  /// No description provided for @customerFieldInvalid.
  ///
  /// In es, this message translates to:
  /// **'Revisa el formato y la longitud de este campo.'**
  String get customerFieldInvalid;

  /// No description provided for @customerNotificationsTitle.
  ///
  /// In es, this message translates to:
  /// **'Notificaciones'**
  String get customerNotificationsTitle;

  /// No description provided for @customerNotificationsDescription.
  ///
  /// In es, this message translates to:
  /// **'Elige si quieres recibir novedades esenciales sobre pedidos y reservas. El permiso del sistema se solicita por separado.'**
  String get customerNotificationsDescription;

  /// No description provided for @customerNotificationsLoading.
  ///
  /// In es, this message translates to:
  /// **'Cargando la configuración de notificaciones'**
  String get customerNotificationsLoading;

  /// No description provided for @customerNotificationsProviderUnavailable.
  ///
  /// In es, this message translates to:
  /// **'Las notificaciones push no están configuradas en esta compilación. No se registró ningún token ni se activó un permiso ficticio.'**
  String get customerNotificationsProviderUnavailable;

  /// No description provided for @customerNotificationsActive.
  ///
  /// In es, this message translates to:
  /// **'Notificaciones activas y confirmadas por el servidor.'**
  String get customerNotificationsActive;

  /// No description provided for @customerNotificationsNotRequested.
  ///
  /// In es, this message translates to:
  /// **'Todavía no elegiste si quieres recibir notificaciones.'**
  String get customerNotificationsNotRequested;

  /// No description provided for @customerNotificationsDenied.
  ///
  /// In es, this message translates to:
  /// **'Elegiste no recibir notificaciones. Puedes cambiar esta preferencia cuando quieras.'**
  String get customerNotificationsDenied;

  /// No description provided for @customerNotificationsRevoked.
  ///
  /// In es, this message translates to:
  /// **'Las notificaciones están revocadas para esta instalación.'**
  String get customerNotificationsRevoked;

  /// No description provided for @customerNotificationsPending.
  ///
  /// In es, this message translates to:
  /// **'El cambio está guardado en este dispositivo, pero aún no fue confirmado por el servidor.'**
  String get customerNotificationsPending;

  /// No description provided for @customerNotificationsOffline.
  ///
  /// In es, this message translates to:
  /// **'No pudimos confirmar el cambio porque estás sin conexión. Reintenta cuando recuperes la red.'**
  String get customerNotificationsOffline;

  /// No description provided for @customerNotificationsTimeout.
  ///
  /// In es, this message translates to:
  /// **'El servidor tardó demasiado. Reintenta: la misma operación idempotente no se duplicará.'**
  String get customerNotificationsTimeout;

  /// No description provided for @customerNotificationsUnauthorized.
  ///
  /// In es, this message translates to:
  /// **'La sesión ya no permite actualizar las notificaciones.'**
  String get customerNotificationsUnauthorized;

  /// No description provided for @customerNotificationsInvalid.
  ///
  /// In es, this message translates to:
  /// **'La configuración de notificaciones no es válida.'**
  String get customerNotificationsInvalid;

  /// No description provided for @customerNotificationsConflict.
  ///
  /// In es, this message translates to:
  /// **'La operación idempotente no coincide con la solicitud anterior. Actualiza y vuelve a intentar.'**
  String get customerNotificationsConflict;

  /// No description provided for @customerNotificationsUnavailable.
  ///
  /// In es, this message translates to:
  /// **'No pudimos actualizar las notificaciones. El cambio no se muestra como confirmado.'**
  String get customerNotificationsUnavailable;

  /// No description provided for @customerNotificationsEnable.
  ///
  /// In es, this message translates to:
  /// **'Activar'**
  String get customerNotificationsEnable;

  /// No description provided for @customerNotificationsNotNow.
  ///
  /// In es, this message translates to:
  /// **'Ahora no'**
  String get customerNotificationsNotNow;

  /// No description provided for @customerNotificationsRevoke.
  ///
  /// In es, this message translates to:
  /// **'Revocar'**
  String get customerNotificationsRevoke;

  /// No description provided for @customerNotificationsRetry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get customerNotificationsRetry;

  /// No description provided for @reservationHoldCreateAction.
  ///
  /// In es, this message translates to:
  /// **'Reservar {quantity} por 15 min'**
  String reservationHoldCreateAction(int quantity);

  /// No description provided for @reservationHoldSignInAction.
  ///
  /// In es, this message translates to:
  /// **'Inicia sesión para reservar'**
  String get reservationHoldSignInAction;

  /// No description provided for @reservationHoldLoading.
  ///
  /// In es, this message translates to:
  /// **'Confirmando la reserva con la tienda'**
  String get reservationHoldLoading;

  /// No description provided for @reservationHoldActive.
  ///
  /// In es, this message translates to:
  /// **'Reserva activa'**
  String get reservationHoldActive;

  /// No description provided for @reservationHoldExpiring.
  ///
  /// In es, this message translates to:
  /// **'La reserva vence pronto'**
  String get reservationHoldExpiring;

  /// No description provided for @reservationHoldRemaining.
  ///
  /// In es, this message translates to:
  /// **'Quedan {time}'**
  String reservationHoldRemaining(String time);

  /// No description provided for @reservationHoldExpired.
  ///
  /// In es, this message translates to:
  /// **'La reserva venció y la capacidad volvió a la tienda.'**
  String get reservationHoldExpired;

  /// No description provided for @reservationHoldReleased.
  ///
  /// In es, this message translates to:
  /// **'Reserva liberada.'**
  String get reservationHoldReleased;

  /// No description provided for @reservationHoldConsumed.
  ///
  /// In es, this message translates to:
  /// **'La reserva ya fue utilizada.'**
  String get reservationHoldConsumed;

  /// No description provided for @reservationHoldReleaseAction.
  ///
  /// In es, this message translates to:
  /// **'Liberar reserva'**
  String get reservationHoldReleaseAction;

  /// No description provided for @reservationHoldRetryAction.
  ///
  /// In es, this message translates to:
  /// **'Reintentar de forma segura'**
  String get reservationHoldRetryAction;

  /// No description provided for @reservationHoldDismissAction.
  ///
  /// In es, this message translates to:
  /// **'Cerrar estado'**
  String get reservationHoldDismissAction;

  /// No description provided for @reservationHoldPendingRetry.
  ///
  /// In es, this message translates to:
  /// **'La operación pendiente conserva la misma clave idempotente.'**
  String get reservationHoldPendingRetry;

  /// No description provided for @reservationHoldOfflineError.
  ///
  /// In es, this message translates to:
  /// **'Estás sin conexión. No mostramos una reserva nueva como confirmada.'**
  String get reservationHoldOfflineError;

  /// No description provided for @reservationHoldTimeoutError.
  ///
  /// In es, this message translates to:
  /// **'La respuesta fue ambigua. Reintenta de forma segura para conocer el estado real.'**
  String get reservationHoldTimeoutError;

  /// No description provided for @reservationHoldUnauthorizedError.
  ///
  /// In es, this message translates to:
  /// **'Inicia sesión nuevamente para administrar la reserva.'**
  String get reservationHoldUnauthorizedError;

  /// No description provided for @reservationHoldInvalidError.
  ///
  /// In es, this message translates to:
  /// **'La solicitud de reserva no es válida.'**
  String get reservationHoldInvalidError;

  /// No description provided for @reservationHoldConflictError.
  ///
  /// In es, this message translates to:
  /// **'La clave idempotente pertenece a otra solicitud. Vuelve a crear la reserva.'**
  String get reservationHoldConflictError;

  /// No description provided for @reservationHoldUnavailableError.
  ///
  /// In es, this message translates to:
  /// **'La tienda ya no puede reservar esta cantidad.'**
  String get reservationHoldUnavailableError;

  /// No description provided for @reservationHoldLimitError.
  ///
  /// In es, this message translates to:
  /// **'Alcanzaste el límite de reservas activas.'**
  String get reservationHoldLimitError;

  /// No description provided for @reservationHoldNotFoundError.
  ///
  /// In es, this message translates to:
  /// **'La reserva ya no existe o no pertenece a esta cuenta.'**
  String get reservationHoldNotFoundError;

  /// No description provided for @reservationHoldUnexpectedError.
  ///
  /// In es, this message translates to:
  /// **'No pudimos verificar la reserva. Inténtalo nuevamente.'**
  String get reservationHoldUnexpectedError;

  /// No description provided for @cartAddAction.
  ///
  /// In es, this message translates to:
  /// **'Agregar al carrito'**
  String get cartAddAction;

  /// No description provided for @cartAddQuantityAction.
  ///
  /// In es, this message translates to:
  /// **'Agregar {quantity} al carrito'**
  String cartAddQuantityAction(int quantity);

  /// No description provided for @cartAddedNotice.
  ///
  /// In es, this message translates to:
  /// **'Producto agregado al carrito.'**
  String get cartAddedNotice;

  /// No description provided for @cartGuestSyncMessage.
  ///
  /// In es, this message translates to:
  /// **'Tu carrito se guarda en este dispositivo y funciona sin conexión.'**
  String get cartGuestSyncMessage;

  /// No description provided for @cartAccountSyncMessage.
  ///
  /// In es, this message translates to:
  /// **'Tu carrito está asociado a tu cuenta y se valida con la tienda.'**
  String get cartAccountSyncMessage;

  /// No description provided for @cartIndicativeSubtotal.
  ///
  /// In es, this message translates to:
  /// **'Subtotal estimado: {price}'**
  String cartIndicativeSubtotal(String price);

  /// No description provided for @cartConfirmedSubtotal.
  ///
  /// In es, this message translates to:
  /// **'Subtotal validado: {price}'**
  String cartConfirmedSubtotal(String price);

  /// No description provided for @cartRevalidateAction.
  ///
  /// In es, this message translates to:
  /// **'Validar carrito'**
  String get cartRevalidateAction;

  /// No description provided for @cartEstimatedLabel.
  ///
  /// In es, this message translates to:
  /// **'Estimado'**
  String get cartEstimatedLabel;

  /// No description provided for @cartValidatedLabel.
  ///
  /// In es, this message translates to:
  /// **'Validado'**
  String get cartValidatedLabel;

  /// No description provided for @cartRetryAction.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get cartRetryAction;

  /// No description provided for @cartClearAction.
  ///
  /// In es, this message translates to:
  /// **'Vaciar carrito'**
  String get cartClearAction;

  /// No description provided for @cartClearTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Vaciar el carrito?'**
  String get cartClearTitle;

  /// No description provided for @cartClearMessage.
  ///
  /// In es, this message translates to:
  /// **'Se eliminarán todos los productos de este carrito.'**
  String get cartClearMessage;

  /// No description provided for @cartRemoveAction.
  ///
  /// In es, this message translates to:
  /// **'Eliminar'**
  String get cartRemoveAction;

  /// No description provided for @cartQuantityLabel.
  ///
  /// In es, this message translates to:
  /// **'Cantidad: {quantity}'**
  String cartQuantityLabel(int quantity);

  /// No description provided for @cartDecreaseQuantity.
  ///
  /// In es, this message translates to:
  /// **'Reducir cantidad'**
  String get cartDecreaseQuantity;

  /// No description provided for @cartIncreaseQuantity.
  ///
  /// In es, this message translates to:
  /// **'Aumentar cantidad'**
  String get cartIncreaseQuantity;

  /// No description provided for @cartGuestRejectedLine.
  ///
  /// In es, this message translates to:
  /// **'No se agregó a tu cuenta. Puedes quitarlo o volver a agregarlo desde el catálogo.'**
  String get cartGuestRejectedLine;

  /// No description provided for @cartUnavailableLine.
  ///
  /// In es, this message translates to:
  /// **'Este producto ya no está disponible.'**
  String get cartUnavailableLine;

  /// No description provided for @cartPriceChangedLine.
  ///
  /// In es, this message translates to:
  /// **'El precio cambió. Revisa el valor actual.'**
  String get cartPriceChangedLine;

  /// No description provided for @cartPromotionChangedLine.
  ///
  /// In es, this message translates to:
  /// **'La promoción cambió. Revisa el valor actual.'**
  String get cartPromotionChangedLine;

  /// No description provided for @cartMergedNotice.
  ///
  /// In es, this message translates to:
  /// **'El carrito de este dispositivo se sincronizó con tu cuenta.'**
  String get cartMergedNotice;

  /// No description provided for @cartPartialMergeNotice.
  ///
  /// In es, this message translates to:
  /// **'Sincronizamos los productos disponibles; conserva los demás para que puedas revisarlos.'**
  String get cartPartialMergeNotice;

  /// No description provided for @cartRevalidatedNotice.
  ///
  /// In es, this message translates to:
  /// **'Precios y disponibilidad validados por la tienda.'**
  String get cartRevalidatedNotice;

  /// No description provided for @cartUpdatedNotice.
  ///
  /// In es, this message translates to:
  /// **'Cantidad actualizada.'**
  String get cartUpdatedNotice;

  /// No description provided for @cartRemovedNotice.
  ///
  /// In es, this message translates to:
  /// **'Producto eliminado del carrito.'**
  String get cartRemovedNotice;

  /// No description provided for @cartClearedNotice.
  ///
  /// In es, this message translates to:
  /// **'Carrito vaciado.'**
  String get cartClearedNotice;

  /// No description provided for @cartOfflineError.
  ///
  /// In es, this message translates to:
  /// **'Estás sin conexión. Tu carrito local sigue disponible.'**
  String get cartOfflineError;

  /// No description provided for @cartTimeoutError.
  ///
  /// In es, this message translates to:
  /// **'El cambio no está confirmado. Reintenta desde el carrito. Si reinicias, revisa las cantidades antes de volver a agregar.'**
  String get cartTimeoutError;

  /// No description provided for @cartUnauthorizedError.
  ///
  /// In es, this message translates to:
  /// **'Inicia sesión nuevamente para sincronizar el carrito.'**
  String get cartUnauthorizedError;

  /// No description provided for @cartConflictError.
  ///
  /// In es, this message translates to:
  /// **'El carrito cambió en otro lugar. Actualiza y vuelve a intentarlo.'**
  String get cartConflictError;

  /// No description provided for @cartUnavailableError.
  ///
  /// In es, this message translates to:
  /// **'No pudimos actualizar el carrito por el momento.'**
  String get cartUnavailableError;

  /// No description provided for @cartInvalidError.
  ///
  /// In es, this message translates to:
  /// **'La solicitud del carrito no es válida.'**
  String get cartInvalidError;

  /// No description provided for @cartLimitReached.
  ///
  /// In es, this message translates to:
  /// **'El carrito alcanzó el máximo de productos distintos.'**
  String get cartLimitReached;

  /// No description provided for @cartProductUnavailable.
  ///
  /// In es, this message translates to:
  /// **'El producto ya no se puede agregar.'**
  String get cartProductUnavailable;

  /// No description provided for @cartSignInAction.
  ///
  /// In es, this message translates to:
  /// **'Iniciar sesión'**
  String get cartSignInAction;

  /// No description provided for @cartPendingRetry.
  ///
  /// In es, this message translates to:
  /// **'Hay una operación pendiente que puede reintentarse de forma segura.'**
  String get cartPendingRetry;

  /// No description provided for @cartPriceDisclaimer.
  ///
  /// In es, this message translates to:
  /// **'Los precios y la disponibilidad se confirmarán nuevamente antes de crear el pedido.'**
  String get cartPriceDisclaimer;

  /// No description provided for @cartChooseDelivery.
  ///
  /// In es, this message translates to:
  /// **'Elegir entrega'**
  String get cartChooseDelivery;

  /// No description provided for @cartModifyContext.
  ///
  /// In es, this message translates to:
  /// **'Modificar'**
  String get cartModifyContext;

  /// No description provided for @cartSavingsLabel.
  ///
  /// In es, this message translates to:
  /// **'Ahorro'**
  String get cartSavingsLabel;

  /// No description provided for @cartLineSemantics.
  ///
  /// In es, this message translates to:
  /// **'{name}, cantidad {quantity}, {price}'**
  String cartLineSemantics(String name, int quantity, String price);

  /// No description provided for @cartCheckoutAction.
  ///
  /// In es, this message translates to:
  /// **'Ir al checkout'**
  String get cartCheckoutAction;

  /// No description provided for @cartSignInCheckoutAction.
  ///
  /// In es, this message translates to:
  /// **'Inicia sesión y continúa'**
  String get cartSignInCheckoutAction;

  /// No description provided for @checkoutTitle.
  ///
  /// In es, this message translates to:
  /// **'Checkout'**
  String get checkoutTitle;

  /// No description provided for @checkoutStepMode.
  ///
  /// In es, this message translates to:
  /// **'Modalidad'**
  String get checkoutStepMode;

  /// No description provided for @checkoutStepDestination.
  ///
  /// In es, this message translates to:
  /// **'Destino'**
  String get checkoutStepDestination;

  /// No description provided for @checkoutStepSlot.
  ///
  /// In es, this message translates to:
  /// **'Horario'**
  String get checkoutStepSlot;

  /// No description provided for @checkoutStepReview.
  ///
  /// In es, this message translates to:
  /// **'Resumen'**
  String get checkoutStepReview;

  /// No description provided for @checkoutStepConfirmation.
  ///
  /// In es, this message translates to:
  /// **'Confirmación'**
  String get checkoutStepConfirmation;

  /// No description provided for @checkoutStepProgress.
  ///
  /// In es, this message translates to:
  /// **'Paso {current} de {total}: {title}'**
  String checkoutStepProgress(int current, int total, String title);

  /// No description provided for @checkoutAuthTitle.
  ///
  /// In es, this message translates to:
  /// **'Inicia sesión para confirmar'**
  String get checkoutAuthTitle;

  /// No description provided for @checkoutAuthMessage.
  ///
  /// In es, this message translates to:
  /// **'Puedes explorar y conservar el carrito sin una cuenta. Para validar dirección, precios y disponibilidad necesitamos tu sesión de cliente.'**
  String get checkoutAuthMessage;

  /// No description provided for @checkoutContinueBrowsing.
  ///
  /// In es, this message translates to:
  /// **'Volver al carrito'**
  String get checkoutContinueBrowsing;

  /// No description provided for @checkoutUnavailableTitle.
  ///
  /// In es, this message translates to:
  /// **'Checkout no disponible'**
  String get checkoutUnavailableTitle;

  /// No description provided for @checkoutRetryAction.
  ///
  /// In es, this message translates to:
  /// **'Reintentar de forma segura'**
  String get checkoutRetryAction;

  /// No description provided for @checkoutContinueAction.
  ///
  /// In es, this message translates to:
  /// **'Continuar'**
  String get checkoutContinueAction;

  /// No description provided for @checkoutBackAction.
  ///
  /// In es, this message translates to:
  /// **'Atrás'**
  String get checkoutBackAction;

  /// No description provided for @checkoutBackToCart.
  ///
  /// In es, this message translates to:
  /// **'Volver al carrito'**
  String get checkoutBackToCart;

  /// No description provided for @checkoutRestartAction.
  ///
  /// In es, this message translates to:
  /// **'Comenzar de nuevo'**
  String get checkoutRestartAction;

  /// No description provided for @checkoutModeTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Cómo quieres recibir tu compra?'**
  String get checkoutModeTitle;

  /// No description provided for @checkoutModeMessage.
  ///
  /// In es, this message translates to:
  /// **'Solo mostramos modalidades configuradas y disponibles en la tienda.'**
  String get checkoutModeMessage;

  /// No description provided for @checkoutModePickup.
  ///
  /// In es, this message translates to:
  /// **'Retiro'**
  String get checkoutModePickup;

  /// No description provided for @checkoutModePickupDescription.
  ///
  /// In es, this message translates to:
  /// **'Retira tu compra en un punto habilitado.'**
  String get checkoutModePickupDescription;

  /// No description provided for @checkoutModeReservation.
  ///
  /// In es, this message translates to:
  /// **'Reserva'**
  String get checkoutModeReservation;

  /// No description provided for @checkoutModeReservationDescription.
  ///
  /// In es, this message translates to:
  /// **'Confirma una reserva vigente y retírala en tienda.'**
  String get checkoutModeReservationDescription;

  /// No description provided for @checkoutModeDelivery.
  ///
  /// In es, this message translates to:
  /// **'Entrega'**
  String get checkoutModeDelivery;

  /// No description provided for @checkoutModeDeliveryDescription.
  ///
  /// In es, this message translates to:
  /// **'Recibe la compra en una dirección dentro de la zona activa.'**
  String get checkoutModeDeliveryDescription;

  /// No description provided for @checkoutDeliveryAddressTitle.
  ///
  /// In es, this message translates to:
  /// **'Dirección de entrega'**
  String get checkoutDeliveryAddressTitle;

  /// No description provided for @checkoutDeliveryAddressMessage.
  ///
  /// In es, this message translates to:
  /// **'La tienda validará la dirección, la zona y la tarifa en el servidor.'**
  String get checkoutDeliveryAddressMessage;

  /// No description provided for @checkoutNoAddresses.
  ///
  /// In es, this message translates to:
  /// **'Agrega una dirección a tu cuenta antes de elegir entrega.'**
  String get checkoutNoAddresses;

  /// No description provided for @checkoutManageAddresses.
  ///
  /// In es, this message translates to:
  /// **'Gestionar direcciones'**
  String get checkoutManageAddresses;

  /// No description provided for @checkoutUnsupportedAddress.
  ///
  /// In es, this message translates to:
  /// **'Fuera de las zonas disponibles'**
  String get checkoutUnsupportedAddress;

  /// No description provided for @checkoutPickupPointTitle.
  ///
  /// In es, this message translates to:
  /// **'Punto de retiro'**
  String get checkoutPickupPointTitle;

  /// No description provided for @checkoutPickupPointMessage.
  ///
  /// In es, this message translates to:
  /// **'Elige una sede pública disponible para esta modalidad.'**
  String get checkoutPickupPointMessage;

  /// No description provided for @checkoutSlotTitle.
  ///
  /// In es, this message translates to:
  /// **'Horario disponible'**
  String get checkoutSlotTitle;

  /// No description provided for @checkoutSlotMessage.
  ///
  /// In es, this message translates to:
  /// **'La capacidad se confirma nuevamente al validar el checkout.'**
  String get checkoutSlotMessage;

  /// No description provided for @checkoutSelectedSlotNotice.
  ///
  /// In es, this message translates to:
  /// **'Horario elegido. Verifica la franja definitiva en la confirmación del pedido.'**
  String get checkoutSelectedSlotNotice;

  /// No description provided for @checkoutSlotName.
  ///
  /// In es, this message translates to:
  /// **'Nombre de la franja'**
  String get checkoutSlotName;

  /// No description provided for @checkoutRefreshSlots.
  ///
  /// In es, this message translates to:
  /// **'Actualizar horarios'**
  String get checkoutRefreshSlots;

  /// No description provided for @checkoutNoSlots.
  ///
  /// In es, this message translates to:
  /// **'Ya no hay horarios disponibles para esta selección.'**
  String get checkoutNoSlots;

  /// No description provided for @checkoutReviewTitle.
  ///
  /// In es, this message translates to:
  /// **'Revisa tu selección'**
  String get checkoutReviewTitle;

  /// No description provided for @checkoutReviewMessage.
  ///
  /// In es, this message translates to:
  /// **'Este total todavía es estimado. La tienda volverá a leer el carrito, las promociones y la disponibilidad.'**
  String get checkoutReviewMessage;

  /// No description provided for @checkoutPaymentTitle.
  ///
  /// In es, this message translates to:
  /// **'Método de pago'**
  String get checkoutPaymentTitle;

  /// No description provided for @checkoutPaymentMessage.
  ///
  /// In es, this message translates to:
  /// **'Elige un método habilitado para esta modalidad. La tienda lo validará nuevamente al crear el pedido.'**
  String get checkoutPaymentMessage;

  /// No description provided for @checkoutPaymentPayAtPickup.
  ///
  /// In es, this message translates to:
  /// **'Pagar al retirar'**
  String get checkoutPaymentPayAtPickup;

  /// No description provided for @checkoutPaymentPayAtPickupDescription.
  ///
  /// In es, this message translates to:
  /// **'Paga en la tienda cuando retires o confirmes la reserva.'**
  String get checkoutPaymentPayAtPickupDescription;

  /// No description provided for @checkoutPaymentCashOnDelivery.
  ///
  /// In es, this message translates to:
  /// **'Pago contra entrega'**
  String get checkoutPaymentCashOnDelivery;

  /// No description provided for @checkoutPaymentCashOnDeliveryDescription.
  ///
  /// In es, this message translates to:
  /// **'Paga al recibir el pedido, solo en zonas habilitadas.'**
  String get checkoutPaymentCashOnDeliveryDescription;

  /// No description provided for @checkoutPaymentOnline.
  ///
  /// In es, this message translates to:
  /// **'Pago en línea'**
  String get checkoutPaymentOnline;

  /// No description provided for @checkoutPaymentOnlineUnavailable.
  ///
  /// In es, this message translates to:
  /// **'No configurado para Storefront v1.'**
  String get checkoutPaymentOnlineUnavailable;

  /// No description provided for @checkoutPaymentScreenTitle.
  ///
  /// In es, this message translates to:
  /// **'Pago'**
  String get checkoutPaymentScreenTitle;

  /// No description provided for @checkoutContinuePaymentAction.
  ///
  /// In es, this message translates to:
  /// **'Ir al pago'**
  String get checkoutContinuePaymentAction;

  /// No description provided for @checkoutConfirmOrderAction.
  ///
  /// In es, this message translates to:
  /// **'Confirmar pedido'**
  String get checkoutConfirmOrderAction;

  /// No description provided for @checkoutContinueOnlineAction.
  ///
  /// In es, this message translates to:
  /// **'Continuar al pago'**
  String get checkoutContinueOnlineAction;

  /// No description provided for @checkoutPaymentProcessing.
  ///
  /// In es, this message translates to:
  /// **'Estamos comprobando el estado del pago. No inicies otro cobro.'**
  String get checkoutPaymentProcessing;

  /// No description provided for @checkoutViewOrderAction.
  ///
  /// In es, this message translates to:
  /// **'Ver pedido'**
  String get checkoutViewOrderAction;

  /// No description provided for @checkoutBackHomeAction.
  ///
  /// In es, this message translates to:
  /// **'Volver al inicio'**
  String get checkoutBackHomeAction;

  /// No description provided for @checkoutPaymentRequired.
  ///
  /// In es, this message translates to:
  /// **'Selecciona un método de pago disponible para crear el pedido.'**
  String get checkoutPaymentRequired;

  /// No description provided for @checkoutPaymentUnavailable.
  ///
  /// In es, this message translates to:
  /// **'No hay un método de pago disponible para esta modalidad.'**
  String get checkoutPaymentUnavailable;

  /// No description provided for @checkoutPaymentMethodLabel.
  ///
  /// In es, this message translates to:
  /// **'Método de pago'**
  String get checkoutPaymentMethodLabel;

  /// No description provided for @checkoutPaymentStatusLabel.
  ///
  /// In es, this message translates to:
  /// **'Estado del pago'**
  String get checkoutPaymentStatusLabel;

  /// No description provided for @checkoutPaymentStatusDueAtFulfillment.
  ///
  /// In es, this message translates to:
  /// **'Pendiente al momento de la entrega o retiro'**
  String get checkoutPaymentStatusDueAtFulfillment;

  /// No description provided for @checkoutPaymentStatusPendingProvider.
  ///
  /// In es, this message translates to:
  /// **'Pendiente del proveedor'**
  String get checkoutPaymentStatusPendingProvider;

  /// No description provided for @checkoutPaymentStatusProcessing.
  ///
  /// In es, this message translates to:
  /// **'Procesando'**
  String get checkoutPaymentStatusProcessing;

  /// No description provided for @checkoutPaymentStatusAuthorized.
  ///
  /// In es, this message translates to:
  /// **'Autorizado'**
  String get checkoutPaymentStatusAuthorized;

  /// No description provided for @checkoutPaymentStatusCollected.
  ///
  /// In es, this message translates to:
  /// **'Cobrado'**
  String get checkoutPaymentStatusCollected;

  /// No description provided for @checkoutPaymentStatusFailed.
  ///
  /// In es, this message translates to:
  /// **'Fallido'**
  String get checkoutPaymentStatusFailed;

  /// No description provided for @checkoutPaymentStatusCancelled.
  ///
  /// In es, this message translates to:
  /// **'Cancelado'**
  String get checkoutPaymentStatusCancelled;

  /// No description provided for @checkoutPaymentStatusRefundPending.
  ///
  /// In es, this message translates to:
  /// **'Reembolso pendiente'**
  String get checkoutPaymentStatusRefundPending;

  /// No description provided for @checkoutPaymentStatusRefundFailed.
  ///
  /// In es, this message translates to:
  /// **'Error de reembolso'**
  String get checkoutPaymentStatusRefundFailed;

  /// No description provided for @checkoutPaymentStatusRefunded.
  ///
  /// In es, this message translates to:
  /// **'Reembolsado'**
  String get checkoutPaymentStatusRefunded;

  /// No description provided for @checkoutServerValidationNotice.
  ///
  /// In es, this message translates to:
  /// **'El servidor calculará precios, descuentos, tarifa y total. La app no envía un total autorizado.'**
  String get checkoutServerValidationNotice;

  /// No description provided for @checkoutSubtotalLabel.
  ///
  /// In es, this message translates to:
  /// **'Subtotal'**
  String get checkoutSubtotalLabel;

  /// No description provided for @checkoutDeliveryFeeLabel.
  ///
  /// In es, this message translates to:
  /// **'Tarifa de entrega'**
  String get checkoutDeliveryFeeLabel;

  /// No description provided for @checkoutEstimatedTotalLabel.
  ///
  /// In es, this message translates to:
  /// **'Total estimado'**
  String get checkoutEstimatedTotalLabel;

  /// No description provided for @checkoutAuthoritativeTotalLabel.
  ///
  /// In es, this message translates to:
  /// **'Total validado'**
  String get checkoutAuthoritativeTotalLabel;

  /// No description provided for @checkoutValidateAction.
  ///
  /// In es, this message translates to:
  /// **'Validar precios y disponibilidad'**
  String get checkoutValidateAction;

  /// No description provided for @checkoutConfirmationTitle.
  ///
  /// In es, this message translates to:
  /// **'Confirmación del checkout'**
  String get checkoutConfirmationTitle;

  /// No description provided for @checkoutQuoteReadyMessage.
  ///
  /// In es, this message translates to:
  /// **'La tienda validó este resumen. Confírmalo antes de que venza.'**
  String get checkoutQuoteReadyMessage;

  /// No description provided for @checkoutReviewChangesMessage.
  ///
  /// In es, this message translates to:
  /// **'Detectamos cambios. Revísalos y acéptalos explícitamente para continuar.'**
  String get checkoutReviewChangesMessage;

  /// No description provided for @checkoutConfirmedMessage.
  ///
  /// In es, this message translates to:
  /// **'Resumen confirmado por la tienda.'**
  String get checkoutConfirmedMessage;

  /// No description provided for @checkoutExpiredMessage.
  ///
  /// In es, this message translates to:
  /// **'Este resumen venció. Vuelve a validar antes de continuar.'**
  String get checkoutExpiredMessage;

  /// No description provided for @checkoutQuoteRemaining.
  ///
  /// In es, this message translates to:
  /// **'Este resumen vence en {time}'**
  String checkoutQuoteRemaining(String time);

  /// No description provided for @checkoutChangesTitle.
  ///
  /// In es, this message translates to:
  /// **'Cambios que debes revisar'**
  String get checkoutChangesTitle;

  /// No description provided for @checkoutConfirmAction.
  ///
  /// In es, this message translates to:
  /// **'Confirmar resumen'**
  String get checkoutConfirmAction;

  /// No description provided for @checkoutAcceptChangesAction.
  ///
  /// In es, this message translates to:
  /// **'Aceptar cambios y confirmar'**
  String get checkoutAcceptChangesAction;

  /// No description provided for @checkoutOrderDeferredNotice.
  ///
  /// In es, this message translates to:
  /// **'Antes de crear el pedido, la tienda volverá a validar precio, promoción, disponibilidad y horario.'**
  String get checkoutOrderDeferredNotice;

  /// No description provided for @checkoutCreateOrderAction.
  ///
  /// In es, this message translates to:
  /// **'Crear pedido'**
  String get checkoutCreateOrderAction;

  /// No description provided for @checkoutOrderReceiptTitle.
  ///
  /// In es, this message translates to:
  /// **'Pedido confirmado'**
  String get checkoutOrderReceiptTitle;

  /// No description provided for @checkoutOrderReceiptMessage.
  ///
  /// In es, this message translates to:
  /// **'Guardamos el pedido con el precio y la modalidad confirmados por la tienda.'**
  String get checkoutOrderReceiptMessage;

  /// No description provided for @checkoutOrderCodeLabel.
  ///
  /// In es, this message translates to:
  /// **'Código de pedido'**
  String get checkoutOrderCodeLabel;

  /// No description provided for @checkoutOrderCodeSemantics.
  ///
  /// In es, this message translates to:
  /// **'Código de pedido {code}'**
  String checkoutOrderCodeSemantics(String code);

  /// No description provided for @checkoutOrderConfirmedMessage.
  ///
  /// In es, this message translates to:
  /// **'Pedido {code} confirmado.'**
  String checkoutOrderConfirmedMessage(String code);

  /// No description provided for @checkoutOrderStatusLabel.
  ///
  /// In es, this message translates to:
  /// **'Estado'**
  String get checkoutOrderStatusLabel;

  /// No description provided for @checkoutOrderPlacedAtLabel.
  ///
  /// In es, this message translates to:
  /// **'Creado'**
  String get checkoutOrderPlacedAtLabel;

  /// No description provided for @checkoutOrderAuthoritativeNotice.
  ///
  /// In es, this message translates to:
  /// **'El total de este comprobante fue calculado y confirmado por el servidor. El pedido no es una venta fiscal.'**
  String get checkoutOrderAuthoritativeNotice;

  /// No description provided for @checkoutOrderConfirmedNotice.
  ///
  /// In es, this message translates to:
  /// **'Pedido creado y confirmado por la tienda.'**
  String get checkoutOrderConfirmedNotice;

  /// No description provided for @checkoutContinueShoppingAction.
  ///
  /// In es, this message translates to:
  /// **'Seguir comprando'**
  String get checkoutContinueShoppingAction;

  /// No description provided for @checkoutOrderStatusConfirmed.
  ///
  /// In es, this message translates to:
  /// **'Confirmado'**
  String get checkoutOrderStatusConfirmed;

  /// No description provided for @checkoutOrderStatusAccepted.
  ///
  /// In es, this message translates to:
  /// **'Aceptado'**
  String get checkoutOrderStatusAccepted;

  /// No description provided for @checkoutOrderStatusRejected.
  ///
  /// In es, this message translates to:
  /// **'Rechazado'**
  String get checkoutOrderStatusRejected;

  /// No description provided for @checkoutOrderStatusPreparing.
  ///
  /// In es, this message translates to:
  /// **'En preparación'**
  String get checkoutOrderStatusPreparing;

  /// No description provided for @checkoutOrderStatusReady.
  ///
  /// In es, this message translates to:
  /// **'Listo'**
  String get checkoutOrderStatusReady;

  /// No description provided for @checkoutOrderStatusOutForDelivery.
  ///
  /// In es, this message translates to:
  /// **'En reparto'**
  String get checkoutOrderStatusOutForDelivery;

  /// No description provided for @checkoutOrderStatusCompleted.
  ///
  /// In es, this message translates to:
  /// **'Completado'**
  String get checkoutOrderStatusCompleted;

  /// No description provided for @checkoutOrderStatusCancelled.
  ///
  /// In es, this message translates to:
  /// **'Cancelado'**
  String get checkoutOrderStatusCancelled;

  /// No description provided for @checkoutRestoredNotice.
  ///
  /// In es, this message translates to:
  /// **'Restauramos tu progreso de checkout.'**
  String get checkoutRestoredNotice;

  /// No description provided for @checkoutQuoteChangedNotice.
  ///
  /// In es, this message translates to:
  /// **'La tienda actualizó el resumen. Revisa los cambios.'**
  String get checkoutQuoteChangedNotice;

  /// No description provided for @checkoutConfirmedNotice.
  ///
  /// In es, this message translates to:
  /// **'Checkout confirmado.'**
  String get checkoutConfirmedNotice;

  /// No description provided for @checkoutPriceChanged.
  ///
  /// In es, this message translates to:
  /// **'Cambió el precio de un producto.'**
  String get checkoutPriceChanged;

  /// No description provided for @checkoutPromotionChanged.
  ///
  /// In es, this message translates to:
  /// **'Cambió o terminó una promoción.'**
  String get checkoutPromotionChanged;

  /// No description provided for @checkoutProductUnavailable.
  ///
  /// In es, this message translates to:
  /// **'Un producto ya no está disponible.'**
  String get checkoutProductUnavailable;

  /// No description provided for @checkoutHoldRequired.
  ///
  /// In es, this message translates to:
  /// **'Esta reserva necesita una retención vigente.'**
  String get checkoutHoldRequired;

  /// No description provided for @checkoutOfflineError.
  ///
  /// In es, this message translates to:
  /// **'Estás sin conexión. Conservamos tu carrito y tu progreso, pero no confirmamos un checkout nuevo.'**
  String get checkoutOfflineError;

  /// No description provided for @checkoutTimeoutError.
  ///
  /// In es, this message translates to:
  /// **'La respuesta fue ambigua. Reintenta con la misma operación para conocer el resultado real.'**
  String get checkoutTimeoutError;

  /// No description provided for @checkoutUnauthorizedError.
  ///
  /// In es, this message translates to:
  /// **'Tu sesión ya no permite confirmar el checkout. Inicia sesión nuevamente.'**
  String get checkoutUnauthorizedError;

  /// No description provided for @checkoutInvalidError.
  ///
  /// In es, this message translates to:
  /// **'La selección del checkout no es válida.'**
  String get checkoutInvalidError;

  /// No description provided for @checkoutUnavailableError.
  ///
  /// In es, this message translates to:
  /// **'La tienda no puede ofrecer checkout por el momento.'**
  String get checkoutUnavailableError;

  /// No description provided for @checkoutConflictError.
  ///
  /// In es, this message translates to:
  /// **'Esta operación no coincide con el intento anterior. Inicia una validación nueva.'**
  String get checkoutConflictError;

  /// No description provided for @checkoutStaleCartError.
  ///
  /// In es, this message translates to:
  /// **'El carrito cambió. Lo estamos actualizando antes de volver a validar.'**
  String get checkoutStaleCartError;

  /// No description provided for @checkoutInvalidAddressError.
  ///
  /// In es, this message translates to:
  /// **'La dirección no existe o no pertenece a esta cuenta.'**
  String get checkoutInvalidAddressError;

  /// No description provided for @checkoutUnsupportedZoneError.
  ///
  /// In es, this message translates to:
  /// **'La dirección quedó fuera de la zona de entrega seleccionada.'**
  String get checkoutUnsupportedZoneError;

  /// No description provided for @checkoutSlotUnavailableError.
  ///
  /// In es, this message translates to:
  /// **'El horario o la modalidad ya no están disponibles.'**
  String get checkoutSlotUnavailableError;

  /// No description provided for @checkoutPaymentUnavailableError.
  ///
  /// In es, this message translates to:
  /// **'El método de pago ya no está disponible. Elige una opción habilitada y vuelve a intentarlo.'**
  String get checkoutPaymentUnavailableError;

  /// No description provided for @checkoutCartUnavailableError.
  ///
  /// In es, this message translates to:
  /// **'Revisa el carrito: está vacío o contiene productos no disponibles.'**
  String get checkoutCartUnavailableError;

  /// No description provided for @checkoutExpiredError.
  ///
  /// In es, this message translates to:
  /// **'El resumen venció y debe validarse nuevamente.'**
  String get checkoutExpiredError;

  /// No description provided for @checkoutNotFoundError.
  ///
  /// In es, this message translates to:
  /// **'El resumen ya no existe o no pertenece a esta cuenta.'**
  String get checkoutNotFoundError;

  /// No description provided for @checkoutUnexpectedError.
  ///
  /// In es, this message translates to:
  /// **'No pudimos verificar el checkout. No mostramos precios ni confirmaciones inferidas.'**
  String get checkoutUnexpectedError;

  /// No description provided for @ordersAccountTitle.
  ///
  /// In es, this message translates to:
  /// **'Mis pedidos'**
  String get ordersAccountTitle;

  /// No description provided for @ordersAccountDescription.
  ///
  /// In es, this message translates to:
  /// **'Consulta estados, detalles y retiros o entregas de tus pedidos.'**
  String get ordersAccountDescription;

  /// No description provided for @ordersAccountAction.
  ///
  /// In es, this message translates to:
  /// **'Ver pedidos'**
  String get ordersAccountAction;

  /// No description provided for @ordersTitle.
  ///
  /// In es, this message translates to:
  /// **'Mis pedidos'**
  String get ordersTitle;

  /// No description provided for @ordersFiltersLabel.
  ///
  /// In es, this message translates to:
  /// **'Filtrar pedidos'**
  String get ordersFiltersLabel;

  /// No description provided for @ordersFilterAll.
  ///
  /// In es, this message translates to:
  /// **'Todos'**
  String get ordersFilterAll;

  /// No description provided for @ordersFilterActive.
  ///
  /// In es, this message translates to:
  /// **'Activos'**
  String get ordersFilterActive;

  /// No description provided for @ordersFilterCompleted.
  ///
  /// In es, this message translates to:
  /// **'Completados'**
  String get ordersFilterCompleted;

  /// No description provided for @ordersFilterCancelled.
  ///
  /// In es, this message translates to:
  /// **'Cancelados'**
  String get ordersFilterCancelled;

  /// No description provided for @ordersFilterEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'No hay pedidos en este estado'**
  String get ordersFilterEmptyTitle;

  /// No description provided for @ordersFilterEmptyMessage.
  ///
  /// In es, this message translates to:
  /// **'Elige otro filtro o actualiza para comprobar cambios.'**
  String get ordersFilterEmptyMessage;

  /// No description provided for @ordersActiveOrder.
  ///
  /// In es, this message translates to:
  /// **'Pedido activo'**
  String get ordersActiveOrder;

  /// No description provided for @ordersRefreshTooltip.
  ///
  /// In es, this message translates to:
  /// **'Actualizar pedidos'**
  String get ordersRefreshTooltip;

  /// No description provided for @ordersLoading.
  ///
  /// In es, this message translates to:
  /// **'Cargando tus pedidos…'**
  String get ordersLoading;

  /// No description provided for @ordersOffline.
  ///
  /// In es, this message translates to:
  /// **'Sin conexión. Mostramos una copia de solo lectura guardada en este dispositivo.'**
  String get ordersOffline;

  /// No description provided for @ordersEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Aún no tienes pedidos'**
  String get ordersEmptyTitle;

  /// No description provided for @ordersEmptyMessage.
  ///
  /// In es, this message translates to:
  /// **'Cuando confirmes una compra, podrás seguirla desde aquí.'**
  String get ordersEmptyMessage;

  /// No description provided for @ordersError.
  ///
  /// In es, this message translates to:
  /// **'No pudimos cargar los pedidos.'**
  String get ordersError;

  /// No description provided for @ordersRetry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get ordersRetry;

  /// No description provided for @ordersLoadMore.
  ///
  /// In es, this message translates to:
  /// **'Cargar más'**
  String get ordersLoadMore;

  /// No description provided for @ordersItemCount.
  ///
  /// In es, this message translates to:
  /// **'{count} productos'**
  String ordersItemCount(int count);

  /// No description provided for @ordersCardSemantics.
  ///
  /// In es, this message translates to:
  /// **'Pedido {code}, estado {status}, total {total}.'**
  String ordersCardSemantics(String code, String status, String total);

  /// No description provided for @ordersPlacedAt.
  ///
  /// In es, this message translates to:
  /// **'Creado {date}'**
  String ordersPlacedAt(String date);

  /// No description provided for @ordersUpdatedAt.
  ///
  /// In es, this message translates to:
  /// **'Actualizado {date}'**
  String ordersUpdatedAt(String date);

  /// No description provided for @ordersCachedAt.
  ///
  /// In es, this message translates to:
  /// **'Copia guardada {date}'**
  String ordersCachedAt(String date);

  /// No description provided for @ordersTotalLabel.
  ///
  /// In es, this message translates to:
  /// **'Total'**
  String get ordersTotalLabel;

  /// No description provided for @ordersDetailTitle.
  ///
  /// In es, this message translates to:
  /// **'Detalle del pedido'**
  String get ordersDetailTitle;

  /// No description provided for @ordersProductsTitle.
  ///
  /// In es, this message translates to:
  /// **'Productos'**
  String get ordersProductsTitle;

  /// No description provided for @ordersFulfillmentTitle.
  ///
  /// In es, this message translates to:
  /// **'Modalidad y horario'**
  String get ordersFulfillmentTitle;

  /// No description provided for @ordersTimelineTitle.
  ///
  /// In es, this message translates to:
  /// **'Estado del pedido'**
  String get ordersTimelineTitle;

  /// No description provided for @ordersCancelAction.
  ///
  /// In es, this message translates to:
  /// **'Cancelar pedido'**
  String get ordersCancelAction;

  /// No description provided for @ordersCancelConfirmTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Cancelar este pedido?'**
  String get ordersCancelConfirmTitle;

  /// No description provided for @ordersCancelConfirmMessage.
  ///
  /// In es, this message translates to:
  /// **'La tienda validará nuevamente el estado y el plazo antes de cancelar. Esta acción no crea ni anula una venta fiscal.'**
  String get ordersCancelConfirmMessage;

  /// No description provided for @ordersCancelSuccess.
  ///
  /// In es, this message translates to:
  /// **'Pedido cancelado. Liberamos la disponibilidad reservada.'**
  String get ordersCancelSuccess;

  /// No description provided for @ordersCancelNotAllowed.
  ///
  /// In es, this message translates to:
  /// **'Este pedido ya no admite cancelación.'**
  String get ordersCancelNotAllowed;

  /// No description provided for @ordersCancelVersionConflict.
  ///
  /// In es, this message translates to:
  /// **'El estado cambió. Actualiza el pedido antes de volver a intentarlo.'**
  String get ordersCancelVersionConflict;

  /// No description provided for @ordersCancelAmbiguous.
  ///
  /// In es, this message translates to:
  /// **'La respuesta fue ambigua. Conservamos el mismo intento para consultarlo de forma segura al reintentar.'**
  String get ordersCancelAmbiguous;

  /// No description provided for @ordersUnauthorized.
  ///
  /// In es, this message translates to:
  /// **'Inicia sesión nuevamente para consultar tus pedidos.'**
  String get ordersUnauthorized;

  /// No description provided for @ordersNotFound.
  ///
  /// In es, this message translates to:
  /// **'El pedido no existe en esta tienda o no pertenece a esta cuenta.'**
  String get ordersNotFound;

  /// No description provided for @ordersUnexpected.
  ///
  /// In es, this message translates to:
  /// **'No pudimos verificar el pedido. La copia guardada permanece en modo de solo lectura.'**
  String get ordersUnexpected;

  /// No description provided for @ordersCancellationDeadline.
  ///
  /// In es, this message translates to:
  /// **'Puedes cancelar hasta {date}'**
  String ordersCancellationDeadline(String date);

  /// No description provided for @ordersDetailRefresh.
  ///
  /// In es, this message translates to:
  /// **'Actualizar detalle'**
  String get ordersDetailRefresh;

  /// No description provided for @ordersBackToOrders.
  ///
  /// In es, this message translates to:
  /// **'Volver a mis pedidos'**
  String get ordersBackToOrders;

  /// No description provided for @deliveryTrackingTitle.
  ///
  /// In es, this message translates to:
  /// **'Seguimiento de la entrega'**
  String get deliveryTrackingTitle;

  /// No description provided for @deliveryTrackingLoading.
  ///
  /// In es, this message translates to:
  /// **'Cargando novedades de la entrega…'**
  String get deliveryTrackingLoading;

  /// No description provided for @deliveryTrackingUnavailable.
  ///
  /// In es, this message translates to:
  /// **'El seguimiento de la entrega no está disponible en este momento. La cronología del pedido sigue vigente.'**
  String get deliveryTrackingUnavailable;

  /// No description provided for @deliveryTrackingRetry.
  ///
  /// In es, this message translates to:
  /// **'Actualizar estado de entrega'**
  String get deliveryTrackingRetry;

  /// No description provided for @deliveryTrackingModeStatusOnly.
  ///
  /// In es, this message translates to:
  /// **'Actualizaciones de estado'**
  String get deliveryTrackingModeStatusOnly;

  /// No description provided for @deliveryTrackingModeExternalCarrier.
  ///
  /// In es, this message translates to:
  /// **'Empresa de transporte externa'**
  String get deliveryTrackingModeExternalCarrier;

  /// No description provided for @deliveryTrackingModeLiveCourier.
  ///
  /// In es, this message translates to:
  /// **'Repartidor en vivo'**
  String get deliveryTrackingModeLiveCourier;

  /// No description provided for @deliveryTrackingWindow.
  ///
  /// In es, this message translates to:
  /// **'Entrega estimada, no garantizada, entre {start} y {end}'**
  String deliveryTrackingWindow(String start, String end);

  /// No description provided for @deliveryTrackingLastUpdated.
  ///
  /// In es, this message translates to:
  /// **'Última actualización de ubicación: {date}'**
  String deliveryTrackingLastUpdated(String date);

  /// No description provided for @deliveryTrackingLiveWaiting.
  ///
  /// In es, this message translates to:
  /// **'La ubicación en vivo aparecerá cuando el repartidor inicie la entrega.'**
  String get deliveryTrackingLiveWaiting;

  /// No description provided for @deliveryTrackingFresh.
  ///
  /// In es, this message translates to:
  /// **'La ubicación se está actualizando'**
  String get deliveryTrackingFresh;

  /// No description provided for @deliveryTrackingStale.
  ///
  /// In es, this message translates to:
  /// **'La ubicación no se está actualizando'**
  String get deliveryTrackingStale;

  /// No description provided for @deliveryTrackingEnded.
  ///
  /// In es, this message translates to:
  /// **'La ubicación dejó de compartirse'**
  String get deliveryTrackingEnded;

  /// No description provided for @deliveryTrackingCourierLabel.
  ///
  /// In es, this message translates to:
  /// **'Repartidor: {label}'**
  String deliveryTrackingCourierLabel(String label);

  /// No description provided for @deliveryTrackingExternalCode.
  ///
  /// In es, this message translates to:
  /// **'Referencia {code}'**
  String deliveryTrackingExternalCode(String code);

  /// No description provided for @deliveryTrackingPollingFallback.
  ///
  /// In es, this message translates to:
  /// **'Las actualizaciones en vivo se están reconectando. Revisamos periódicamente el estado de la entrega.'**
  String get deliveryTrackingPollingFallback;

  /// No description provided for @deliveryTrackingOfflineCached.
  ///
  /// In es, this message translates to:
  /// **'Mostramos la última copia cifrada guardada en este dispositivo.'**
  String get deliveryTrackingOfflineCached;

  /// No description provided for @deliveryTrackingMapSemantics.
  ///
  /// In es, this message translates to:
  /// **'Mapa de la entrega. {status}. {updated}'**
  String deliveryTrackingMapSemantics(String status, String updated);

  /// No description provided for @deliveryTrackingMapRecenter.
  ///
  /// In es, this message translates to:
  /// **'Volver a centrar el mapa de la entrega'**
  String get deliveryTrackingMapRecenter;

  /// No description provided for @deliveryTrackingMapLoading.
  ///
  /// In es, this message translates to:
  /// **'Cargando el mapa de la entrega'**
  String get deliveryTrackingMapLoading;

  /// No description provided for @deliveryTrackingMapStoreMarker.
  ///
  /// In es, this message translates to:
  /// **'Tienda'**
  String get deliveryTrackingMapStoreMarker;

  /// No description provided for @deliveryTrackingMapDestinationMarker.
  ///
  /// In es, this message translates to:
  /// **'Destino de entrega'**
  String get deliveryTrackingMapDestinationMarker;

  /// No description provided for @deliveryTrackingMapCourierMarker.
  ///
  /// In es, this message translates to:
  /// **'Repartidor'**
  String get deliveryTrackingMapCourierMarker;

  /// No description provided for @deliveryTrackingFollowAction.
  ///
  /// In es, this message translates to:
  /// **'Seguir entrega'**
  String get deliveryTrackingFollowAction;

  /// No description provided for @deliveryTrackingInDeliveryIndicator.
  ///
  /// In es, this message translates to:
  /// **'Entrega en curso'**
  String get deliveryTrackingInDeliveryIndicator;

  /// No description provided for @ordersReorderAction.
  ///
  /// In es, this message translates to:
  /// **'Volver a comprar'**
  String get ordersReorderAction;

  /// No description provided for @ordersReorderTitle.
  ///
  /// In es, this message translates to:
  /// **'Volver a comprar artículos'**
  String get ordersReorderTitle;

  /// No description provided for @ordersReorderCurrentPrice.
  ///
  /// In es, this message translates to:
  /// **'Precio actual'**
  String get ordersReorderCurrentPrice;

  /// No description provided for @ordersReorderHistoricalPrice.
  ///
  /// In es, this message translates to:
  /// **'Precio del pedido'**
  String get ordersReorderHistoricalPrice;

  /// No description provided for @ordersReorderUnavailable.
  ///
  /// In es, this message translates to:
  /// **'No disponible'**
  String get ordersReorderUnavailable;

  /// No description provided for @ordersReorderApply.
  ///
  /// In es, this message translates to:
  /// **'Agregar disponibles al carro'**
  String get ordersReorderApply;

  /// No description provided for @ordersReorderChanged.
  ///
  /// In es, this message translates to:
  /// **'Revisa los cambios de precio o disponibilidad antes de agregar los productos.'**
  String get ordersReorderChanged;

  /// No description provided for @ordersReorderApplying.
  ///
  /// In es, this message translates to:
  /// **'Actualizando el carro…'**
  String get ordersReorderApplying;

  /// No description provided for @ordersReorderResultAdded.
  ///
  /// In es, this message translates to:
  /// **'Artículos agregados'**
  String get ordersReorderResultAdded;

  /// No description provided for @ordersReorderResultSkipped.
  ///
  /// In es, this message translates to:
  /// **'Artículos no agregados'**
  String get ordersReorderResultSkipped;

  /// No description provided for @ordersReorderFailure.
  ///
  /// In es, this message translates to:
  /// **'No pudimos verificar esta recompra. Intenta nuevamente.'**
  String get ordersReorderFailure;

  /// No description provided for @ordersReorderOpenCart.
  ///
  /// In es, this message translates to:
  /// **'Abrir carro'**
  String get ordersReorderOpenCart;

  /// No description provided for @afterSalesTitle.
  ///
  /// In es, this message translates to:
  /// **'Asistencia posventa'**
  String get afterSalesTitle;

  /// No description provided for @afterSalesEmpty.
  ///
  /// In es, this message translates to:
  /// **'No tienes solicitudes de asistencia.'**
  String get afterSalesEmpty;

  /// No description provided for @afterSalesCreate.
  ///
  /// In es, this message translates to:
  /// **'Solicitar asistencia'**
  String get afterSalesCreate;

  /// No description provided for @afterSalesTypeOrderProblem.
  ///
  /// In es, this message translates to:
  /// **'Problema con el pedido'**
  String get afterSalesTypeOrderProblem;

  /// No description provided for @afterSalesTypeReturnRequest.
  ///
  /// In es, this message translates to:
  /// **'Solicitud de devolución'**
  String get afterSalesTypeReturnRequest;

  /// No description provided for @afterSalesTypeRefundRequest.
  ///
  /// In es, this message translates to:
  /// **'Solicitud de reembolso'**
  String get afterSalesTypeRefundRequest;

  /// No description provided for @afterSalesReasonDamaged.
  ///
  /// In es, this message translates to:
  /// **'Artículo dañado'**
  String get afterSalesReasonDamaged;

  /// No description provided for @afterSalesReasonWrongItem.
  ///
  /// In es, this message translates to:
  /// **'Artículo incorrecto'**
  String get afterSalesReasonWrongItem;

  /// No description provided for @afterSalesReasonMissingItem.
  ///
  /// In es, this message translates to:
  /// **'Artículo faltante'**
  String get afterSalesReasonMissingItem;

  /// No description provided for @afterSalesReasonQualityIssue.
  ///
  /// In es, this message translates to:
  /// **'Problema de calidad'**
  String get afterSalesReasonQualityIssue;

  /// No description provided for @afterSalesReasonChangedMind.
  ///
  /// In es, this message translates to:
  /// **'Cambié de opinión'**
  String get afterSalesReasonChangedMind;

  /// No description provided for @afterSalesReasonDeliveryIssue.
  ///
  /// In es, this message translates to:
  /// **'Problema de entrega'**
  String get afterSalesReasonDeliveryIssue;

  /// No description provided for @afterSalesReasonOther.
  ///
  /// In es, this message translates to:
  /// **'Otro'**
  String get afterSalesReasonOther;

  /// No description provided for @afterSalesStatusSubmitted.
  ///
  /// In es, this message translates to:
  /// **'Enviada'**
  String get afterSalesStatusSubmitted;

  /// No description provided for @afterSalesStatusReviewing.
  ///
  /// In es, this message translates to:
  /// **'En revisión'**
  String get afterSalesStatusReviewing;

  /// No description provided for @afterSalesStatusApproved.
  ///
  /// In es, this message translates to:
  /// **'Aprobada'**
  String get afterSalesStatusApproved;

  /// No description provided for @afterSalesStatusRejected.
  ///
  /// In es, this message translates to:
  /// **'Rechazada'**
  String get afterSalesStatusRejected;

  /// No description provided for @afterSalesStatusReturnRequired.
  ///
  /// In es, this message translates to:
  /// **'Devolución requerida'**
  String get afterSalesStatusReturnRequired;

  /// No description provided for @afterSalesStatusReceived.
  ///
  /// In es, this message translates to:
  /// **'Devolución recibida'**
  String get afterSalesStatusReceived;

  /// No description provided for @afterSalesStatusRefundPending.
  ///
  /// In es, this message translates to:
  /// **'Reembolso pendiente'**
  String get afterSalesStatusRefundPending;

  /// No description provided for @afterSalesStatusRefunded.
  ///
  /// In es, this message translates to:
  /// **'Reembolsada'**
  String get afterSalesStatusRefunded;

  /// No description provided for @afterSalesStatusClosed.
  ///
  /// In es, this message translates to:
  /// **'Cerrada'**
  String get afterSalesStatusClosed;

  /// No description provided for @afterSalesNote.
  ///
  /// In es, this message translates to:
  /// **'Nota opcional'**
  String get afterSalesNote;

  /// No description provided for @afterSalesItems.
  ///
  /// In es, this message translates to:
  /// **'Artículos afectados'**
  String get afterSalesItems;

  /// No description provided for @afterSalesQuantity.
  ///
  /// In es, this message translates to:
  /// **'Cantidad'**
  String get afterSalesQuantity;

  /// No description provided for @afterSalesSubmit.
  ///
  /// In es, this message translates to:
  /// **'Enviar solicitud'**
  String get afterSalesSubmit;

  /// No description provided for @afterSalesCancel.
  ///
  /// In es, this message translates to:
  /// **'Cancelar solicitud'**
  String get afterSalesCancel;

  /// No description provided for @afterSalesTimeline.
  ///
  /// In es, this message translates to:
  /// **'Cronología'**
  String get afterSalesTimeline;

  /// No description provided for @afterSalesEvidence.
  ///
  /// In es, this message translates to:
  /// **'Pruebas adjuntas'**
  String get afterSalesEvidence;

  /// No description provided for @afterSalesEvidenceAttach.
  ///
  /// In es, this message translates to:
  /// **'Adjuntar imágenes'**
  String get afterSalesEvidenceAttach;

  /// No description provided for @afterSalesEvidenceHelp.
  ///
  /// In es, this message translates to:
  /// **'Hasta 3 imágenes JPG, PNG o WebP. Las pruebas se mantienen privadas.'**
  String get afterSalesEvidenceHelp;

  /// No description provided for @afterSalesEvidenceSelected.
  ///
  /// In es, this message translates to:
  /// **'{count} imágenes seleccionadas'**
  String afterSalesEvidenceSelected(int count);

  /// No description provided for @afterSalesEvidencePickerFailure.
  ///
  /// In es, this message translates to:
  /// **'No pudimos abrir tu biblioteca de fotos.'**
  String get afterSalesEvidencePickerFailure;

  /// No description provided for @afterSalesEvidenceUploadFailure.
  ///
  /// In es, this message translates to:
  /// **'La solicitud fue creada, pero no se pudieron cargar una o más imágenes.'**
  String get afterSalesEvidenceUploadFailure;

  /// No description provided for @afterSalesFailure.
  ///
  /// In es, this message translates to:
  /// **'No pudimos completar esta acción. Intenta nuevamente.'**
  String get afterSalesFailure;

  /// No description provided for @afterSalesDestinationUnavailable.
  ///
  /// In es, this message translates to:
  /// **'Esta solicitud de asistencia no está disponible. Puedes consultar las demás solicitudes.'**
  String get afterSalesDestinationUnavailable;

  /// No description provided for @afterSalesBackToList.
  ///
  /// In es, this message translates to:
  /// **'Ir a las solicitudes'**
  String get afterSalesBackToList;

  /// No description provided for @afterSalesSelectItem.
  ///
  /// In es, this message translates to:
  /// **'Selecciona al menos un artículo.'**
  String get afterSalesSelectItem;

  /// No description provided for @afterSalesCaseCode.
  ///
  /// In es, this message translates to:
  /// **'Solicitud'**
  String get afterSalesCaseCode;

  /// No description provided for @reviewsTitle.
  ///
  /// In es, this message translates to:
  /// **'Reseñas'**
  String get reviewsTitle;

  /// No description provided for @reviewsVerified.
  ///
  /// In es, this message translates to:
  /// **'Compra verificada'**
  String get reviewsVerified;

  /// No description provided for @reviewsCount.
  ///
  /// In es, this message translates to:
  /// **'{count} reseñas'**
  String reviewsCount(int count);

  /// No description provided for @searchHistoryLoadFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudieron cargar las búsquedas recientes.'**
  String get searchHistoryLoadFailed;

  /// No description provided for @searchHistorySaveFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudieron guardar los cambios en las búsquedas recientes.'**
  String get searchHistorySaveFailed;

  /// No description provided for @reviewsEligibleEmpty.
  ///
  /// In es, this message translates to:
  /// **'No tienes productos pendientes de reseñar.'**
  String get reviewsEligibleEmpty;

  /// No description provided for @reviewsMineEmpty.
  ///
  /// In es, this message translates to:
  /// **'Aún no has enviado reseñas.'**
  String get reviewsMineEmpty;

  /// No description provided for @afterSalesNoEligibleItems.
  ///
  /// In es, this message translates to:
  /// **'Ningún artículo de este pedido está disponible para una nueva solicitud de asistencia.'**
  String get afterSalesNoEligibleItems;

  /// No description provided for @deliveryContextSelectionFailed.
  ///
  /// In es, this message translates to:
  /// **'No pudimos confirmar la selección. Vuelve a elegir la entrega o el retiro antes de continuar.'**
  String get deliveryContextSelectionFailed;

  /// No description provided for @deliveryContextPickupLoadFailed.
  ///
  /// In es, this message translates to:
  /// **'No pudimos cargar los puntos de retiro.'**
  String get deliveryContextPickupLoadFailed;

  /// No description provided for @checkoutCheckOrder.
  ///
  /// In es, this message translates to:
  /// **'Verificar mi pedido'**
  String get checkoutCheckOrder;

  /// No description provided for @checkoutOrderUncertain.
  ///
  /// In es, this message translates to:
  /// **'No sabemos si la tienda recibió tu pedido. Verifica el resultado antes de hacer otro.'**
  String get checkoutOrderUncertain;

  /// No description provided for @checkoutViewReceipt.
  ///
  /// In es, this message translates to:
  /// **'Ver pedido confirmado'**
  String get checkoutViewReceipt;

  /// No description provided for @reviewsEmpty.
  ///
  /// In es, this message translates to:
  /// **'Todavía no hay reseñas publicadas.'**
  String get reviewsEmpty;

  /// No description provided for @reviewsLoadFailure.
  ///
  /// In es, this message translates to:
  /// **'Las reseñas no están disponibles en este momento.'**
  String get reviewsLoadFailure;

  /// No description provided for @reviewsLeave.
  ///
  /// In es, this message translates to:
  /// **'Dejar una reseña'**
  String get reviewsLeave;

  /// No description provided for @reviewsToReview.
  ///
  /// In es, this message translates to:
  /// **'Por reseñar'**
  String get reviewsToReview;

  /// No description provided for @reviewsMine.
  ///
  /// In es, this message translates to:
  /// **'Mis reseñas'**
  String get reviewsMine;

  /// No description provided for @reviewsRating.
  ///
  /// In es, this message translates to:
  /// **'Calificación'**
  String get reviewsRating;

  /// No description provided for @reviewsComment.
  ///
  /// In es, this message translates to:
  /// **'Comentario opcional'**
  String get reviewsComment;

  /// No description provided for @reviewsSubmit.
  ///
  /// In es, this message translates to:
  /// **'Enviar a moderación'**
  String get reviewsSubmit;

  /// No description provided for @reviewsEdit.
  ///
  /// In es, this message translates to:
  /// **'Editar'**
  String get reviewsEdit;

  /// No description provided for @reviewsWithdraw.
  ///
  /// In es, this message translates to:
  /// **'Retirar'**
  String get reviewsWithdraw;

  /// No description provided for @reviewsStatusPending.
  ///
  /// In es, this message translates to:
  /// **'En moderación'**
  String get reviewsStatusPending;

  /// No description provided for @reviewsStatusPublished.
  ///
  /// In es, this message translates to:
  /// **'Publicada'**
  String get reviewsStatusPublished;

  /// No description provided for @reviewsStatusRejected.
  ///
  /// In es, this message translates to:
  /// **'Rechazada'**
  String get reviewsStatusRejected;

  /// No description provided for @reviewsStatusWithdrawn.
  ///
  /// In es, this message translates to:
  /// **'Retirada'**
  String get reviewsStatusWithdrawn;

  /// No description provided for @reviewsSubmitSuccess.
  ///
  /// In es, this message translates to:
  /// **'Reseña enviada a moderación.'**
  String get reviewsSubmitSuccess;

  /// No description provided for @reviewsFailure.
  ///
  /// In es, this message translates to:
  /// **'No pudimos completar esta acción.'**
  String get reviewsFailure;

  /// No description provided for @reviewsLoadMore.
  ///
  /// In es, this message translates to:
  /// **'Cargar más reseñas'**
  String get reviewsLoadMore;

  /// No description provided for @reviewsAlreadySubmitted.
  ///
  /// In es, this message translates to:
  /// **'Reseña ya enviada'**
  String get reviewsAlreadySubmitted;

  /// No description provided for @searchHistoryTitle.
  ///
  /// In es, this message translates to:
  /// **'Búsquedas recientes'**
  String get searchHistoryTitle;

  /// No description provided for @searchHistoryClearAll.
  ///
  /// In es, this message translates to:
  /// **'Borrar todas'**
  String get searchHistoryClearAll;

  /// No description provided for @searchHistoryRemove.
  ///
  /// In es, this message translates to:
  /// **'Eliminar búsqueda'**
  String get searchHistoryRemove;

  /// No description provided for @searchSuggestionsTitle.
  ///
  /// In es, this message translates to:
  /// **'Sugerencias'**
  String get searchSuggestionsTitle;

  /// No description provided for @searchSuggestionProduct.
  ///
  /// In es, this message translates to:
  /// **'Producto'**
  String get searchSuggestionProduct;

  /// No description provided for @searchSuggestionCategory.
  ///
  /// In es, this message translates to:
  /// **'Categoría'**
  String get searchSuggestionCategory;

  /// No description provided for @searchSuggestionBrand.
  ///
  /// In es, this message translates to:
  /// **'Marca'**
  String get searchSuggestionBrand;

  /// No description provided for @deliveryContextPinHint.
  ///
  /// In es, this message translates to:
  /// **'Arrastra el marcador o toca el mapa para confirmar la ubicación.'**
  String get deliveryContextPinHint;

  /// No description provided for @deliveryAddressAttribution.
  ///
  /// In es, this message translates to:
  /// **'© OpenStreetMap contributors · ODbL\nhttps://www.openstreetmap.org/copyright'**
  String get deliveryAddressAttribution;

  /// No description provided for @afterSalesReason.
  ///
  /// In es, this message translates to:
  /// **'Motivo'**
  String get afterSalesReason;

  /// No description provided for @notificationsUnreadOnly.
  ///
  /// In es, this message translates to:
  /// **'Solo no leídas'**
  String get notificationsUnreadOnly;

  /// No description provided for @notificationsUnreadPartialEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'No hay no leídas entre las notificaciones mostradas'**
  String get notificationsUnreadPartialEmptyTitle;

  /// No description provided for @notificationsUnreadEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'No hay notificaciones sin leer'**
  String get notificationsUnreadEmptyTitle;

  /// No description provided for @notificationsUnreadPageHint.
  ///
  /// In es, this message translates to:
  /// **'Puedes buscar más notificaciones sin leer cargando las anteriores.'**
  String get notificationsUnreadPageHint;

  /// No description provided for @notificationsUnreadCachedEmptyMessage.
  ///
  /// In es, this message translates to:
  /// **'Vuelve a conectarte para comprobar si hay más notificaciones sin leer.'**
  String get notificationsUnreadCachedEmptyMessage;

  /// No description provided for @notificationsUnreadEmptyMessage.
  ///
  /// In es, this message translates to:
  /// **'Has leído todas las notificaciones mostradas.'**
  String get notificationsUnreadEmptyMessage;

  /// No description provided for @notificationsUpdateFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudieron actualizar las notificaciones. Inténtalo de nuevo.'**
  String get notificationsUpdateFailed;

  /// No description provided for @customerAddressUnknown.
  ///
  /// In es, this message translates to:
  /// **'Resultado por verificar. Verifica antes de editar.'**
  String get customerAddressUnknown;

  /// No description provided for @customerAddressJournalUnavailable.
  ///
  /// In es, this message translates to:
  /// **'No podemos leer la información de recuperación guardada en este dispositivo. Puedes consultar tu cuenta; añadir direcciones está en pausa. Vuelve a intentar para recuperar el acceso sin borrar datos.'**
  String get customerAddressJournalUnavailable;

  /// No description provided for @customerAddressVerify.
  ///
  /// In es, this message translates to:
  /// **'Verificar'**
  String get customerAddressVerify;

  /// No description provided for @customerAddressCloseEditor.
  ///
  /// In es, this message translates to:
  /// **'Cerrar'**
  String get customerAddressCloseEditor;

  /// No description provided for @customerAddressSending.
  ///
  /// In es, this message translates to:
  /// **'Guardando. Cerrar el editor no cancela el guardado.'**
  String get customerAddressSending;

  /// No description provided for @reviewsSaving.
  ///
  /// In es, this message translates to:
  /// **'Guardando…'**
  String get reviewsSaving;

  /// No description provided for @notificationsRead.
  ///
  /// In es, this message translates to:
  /// **'Leída'**
  String get notificationsRead;

  /// No description provided for @notificationsOpenOrder.
  ///
  /// In es, this message translates to:
  /// **'Abrir pedido'**
  String get notificationsOpenOrder;

  /// No description provided for @notificationsOpenSupport.
  ///
  /// In es, this message translates to:
  /// **'Abrir solicitud de asistencia'**
  String get notificationsOpenSupport;

  /// No description provided for @notificationsOpenProduct.
  ///
  /// In es, this message translates to:
  /// **'Abrir producto'**
  String get notificationsOpenProduct;

  /// No description provided for @notificationsStayInInbox.
  ///
  /// In es, this message translates to:
  /// **'Permanecer en notificaciones'**
  String get notificationsStayInInbox;

  /// No description provided for @afterSalesCaseOpened.
  ///
  /// In es, this message translates to:
  /// **'Solicitud abierta. Puedes completar los adjuntos aquí.'**
  String get afterSalesCaseOpened;

  /// No description provided for @afterSalesEvidenceConfirmed.
  ///
  /// In es, this message translates to:
  /// **'Recibido; pendiente de revisión'**
  String get afterSalesEvidenceConfirmed;

  /// No description provided for @afterSalesEvidenceSafe.
  ///
  /// In es, this message translates to:
  /// **'Verificado'**
  String get afterSalesEvidenceSafe;

  /// No description provided for @afterSalesEvidenceRejected.
  ///
  /// In es, this message translates to:
  /// **'Rechazado'**
  String get afterSalesEvidenceRejected;

  /// No description provided for @afterSalesEvidencePending.
  ///
  /// In es, this message translates to:
  /// **'Por completar'**
  String get afterSalesEvidencePending;

  /// No description provided for @afterSalesEvidenceUploading.
  ///
  /// In es, this message translates to:
  /// **'Cargando adjuntos…'**
  String get afterSalesEvidenceUploading;

  /// No description provided for @afterSalesEvidenceAmbiguous.
  ///
  /// In es, this message translates to:
  /// **'Resultado por verificar. Reintenta para comprobar el mismo adjunto.'**
  String get afterSalesEvidenceAmbiguous;

  /// No description provided for @afterSalesEvidenceFileUnavailable.
  ///
  /// In es, this message translates to:
  /// **'Archivo local no disponible. Selecciónalo de nuevo.'**
  String get afterSalesEvidenceFileUnavailable;

  /// No description provided for @afterSalesEvidenceRetry.
  ///
  /// In es, this message translates to:
  /// **'Completar adjuntos'**
  String get afterSalesEvidenceRetry;

  /// No description provided for @afterSalesEvidenceReplace.
  ///
  /// In es, this message translates to:
  /// **'Seleccionar de nuevo'**
  String get afterSalesEvidenceReplace;

  /// No description provided for @afterSalesEvidenceReopenHelp.
  ///
  /// In es, this message translates to:
  /// **'Al reabrir, se conservan los adjuntos recibidos. Tras reiniciar la app, selecciona de nuevo los archivos que faltan.'**
  String get afterSalesEvidenceReopenHelp;

  /// No description provided for @afterSalesCreating.
  ///
  /// In es, this message translates to:
  /// **'Abriendo solicitud…'**
  String get afterSalesCreating;

  /// No description provided for @afterSalesEvidenceInvalid.
  ///
  /// In es, this message translates to:
  /// **'Archivo no compatible o demasiado grande. Selecciona otro.'**
  String get afterSalesEvidenceInvalid;

  /// No description provided for @cartLocalSavedNotice.
  ///
  /// In es, this message translates to:
  /// **'Guardado en el carrito de este dispositivo.'**
  String get cartLocalSavedNotice;

  /// No description provided for @cartPendingConfirmationNotice.
  ///
  /// In es, this message translates to:
  /// **'El cambio no está confirmado. Reintenta desde el carrito. Si reinicias, revisa las cantidades antes de volver a agregar.'**
  String get cartPendingConfirmationNotice;

  /// No description provided for @deliveryTrackingEtaUnavailable.
  ///
  /// In es, this message translates to:
  /// **'La tienda aún no informó una ventana estimada.'**
  String get deliveryTrackingEtaUnavailable;

  /// No description provided for @deliveryTrackingEtaExpired.
  ///
  /// In es, this message translates to:
  /// **'La ventana estimada anterior terminó. Esperamos una actualización de la tienda.'**
  String get deliveryTrackingEtaExpired;

  /// No description provided for @deliveryTrackingMapExpand.
  ///
  /// In es, this message translates to:
  /// **'Ampliar el mapa de la entrega'**
  String get deliveryTrackingMapExpand;

  /// No description provided for @deliveryTrackingMapCollapse.
  ///
  /// In es, this message translates to:
  /// **'Reducir el mapa de la entrega'**
  String get deliveryTrackingMapCollapse;

  /// No description provided for @deliveryTrackingMapUnavailable.
  ///
  /// In es, this message translates to:
  /// **'El mapa no está disponible. Puedes seguir el estado de la entrega aquí.'**
  String get deliveryTrackingMapUnavailable;

  /// No description provided for @deliveryTrackingMapRetry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar el mapa'**
  String get deliveryTrackingMapRetry;

  /// No description provided for @deliveryTrackingCacheCleanupFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudo quitar la ubicación guardada. Sigue oculta; reintenta la actualización.'**
  String get deliveryTrackingCacheCleanupFailed;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es', 'it', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+script codes are specified.
  switch (locale.languageCode) {
    case 'zh':
      {
        switch (locale.scriptCode) {
          case 'Hans':
            return AppLocalizationsZhHans();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'it':
      return AppLocalizationsIt();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
