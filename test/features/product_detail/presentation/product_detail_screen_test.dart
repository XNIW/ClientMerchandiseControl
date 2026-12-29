import 'dart:async';

import 'package:client_merchandise_control/app/router/app_routes.dart';
import 'package:client_merchandise_control/app/theme/app_theme.dart';
import 'package:client_merchandise_control/core/backend/backend_health_service.dart';
import 'package:client_merchandise_control/core/backend/backend_readiness_controller.dart';
import 'package:client_merchandise_control/core/backend/backend_readiness_repository.dart';
import 'package:client_merchandise_control/core/backend/backend_readiness_state.dart';
import 'package:client_merchandise_control/core/config/app_config.dart';
import 'package:client_merchandise_control/features/account/application/customer_account_providers.dart';
import 'package:client_merchandise_control/features/cart/application/cart_controller.dart';
import 'package:client_merchandise_control/features/cart/application/cart_providers.dart';
import 'package:client_merchandise_control/features/cart/domain/cart_models.dart';
import 'package:client_merchandise_control/features/cart/domain/cart_repository.dart';
import 'package:client_merchandise_control/features/home/presentation/storefront_product_card.dart';
import 'package:client_merchandise_control/features/product_detail/presentation/product_detail_screen.dart';
import 'package:client_merchandise_control/features/storefront/application/storefront_providers.dart';
import 'package:client_merchandise_control/features/storefront/cache/storefront_cache_repository.dart';
import 'package:client_merchandise_control/features/storefront/data/http_storefront_rpc_invoker.dart';
import 'package:client_merchandise_control/features/storefront/data/supabase_storefront_repository.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_failure.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_models.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_repository.dart';
import 'package:client_merchandise_control/features/storefront/presentation/storefront_product_metadata.dart';
import 'package:client_merchandise_control/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../storefront/storefront_test_fixture.dart';

const _publicationId = '50000000-0000-4000-8000-000000000001';

void main() {
  testWidgets(
    'mostra soltanto dati pubblici, prezzo e fulfillment commerciale',
    (tester) async {
      final repository = _DetailRepository(product: _detailProduct());
      await tester.pumpWidget(_detailApp(repository: repository));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('product-detail-content')),
        findsOneWidget,
      );
      expect(find.text('Café público'), findsOneWidget);
      expect(find.text('Descripción cliente'), findsOneWidget);
      expect(find.text('Marca pública'), findsOneWidget);
      expect(find.text(r'$1.200'), findsOneWidget);
      expect(find.text(r'Antes $1.500'), findsOneWidget);
      expect(find.text('20% de descuento'), findsOneWidget);
      expect(find.text('Oferta vigente'), findsOneWidget);
      expect(find.text('Disponible'), findsOneWidget);
      expect(find.text('Retiro en tienda'), findsOneWidget);
      expect(find.text('Entrega'), findsOneWidget);
      expect(find.text('Reserva'), findsOneWidget);
      expect(find.textContaining('supplier'), findsNothing);
      expect(find.textContaining('inventory'), findsNothing);
      expect(find.textContaining(_publicationId), findsNothing);
      expect(repository.calls.single, _publicationId);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tap Add to cart salva nello scope guest e comunica il successo locale',
    (tester) async {
      final guest = _DetailGuestCartStore();
      await tester.pumpWidget(
        _detailApp(
          repository: _DetailRepository(product: _detailProduct()),
          guestCartStore: guest,
        ),
      );
      await tester.pumpAndSettle();

      final addToCart = find.byKey(ValueKey('add-to-cart-$_publicationId'));
      final context = tester.element(addToCart);
      final l10n = AppLocalizations.of(context);
      final container = ProviderScope.containerOf(context, listen: false);
      expect(container.read(customerAccountIdentityProvider), isNull);
      await tester.tap(addToCart);
      await tester.pumpAndSettle();

      expect(guest.setCalls, 1);
      expect(guest.lastProduct?.id, _publicationId);
      expect(guest.lastProduct?.name, 'Café público');
      final cart = container.read(cartControllerProvider);
      expect(cart.isAuthenticated, isFalse);
      expect(cart.hasPendingRetry, isFalse);
      expect(cart.busyPublicationIds, isEmpty);
      expect(cart.snapshot, isNotNull);
      final snapshot = cart.snapshot!;
      expect(snapshot.source, CartSource.guest);
      expect(snapshot.shopSlug, 'storefront-test');
      expect(snapshot.totalQuantity, 1);
      expect(snapshot.items, hasLength(1));
      expect(snapshot.items.single.publicationId, _publicationId);
      expect(snapshot.items.single.quantity, 1);
      expect(snapshot.items.single.isGuest, isTrue);
      expect(guest.snapshot.source, CartSource.guest);
      expect(guest.snapshot.shopSlug, snapshot.shopSlug);
      expect(guest.snapshot.totalQuantity, snapshot.totalQuantity);
      expect(find.text(l10n.cartLocalSavedNotice), findsOneWidget);
      expect(find.text(l10n.cartAddedNotice), findsNothing);
      expect(find.text(l10n.cartPendingConfirmationNotice), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('usa la variante detail pubblica con decode bounded', (
    tester,
  ) async {
    final repository = _DetailRepository(
      product: _detailProduct(withImage: true),
    );
    await tester.pumpWidget(_detailApp(repository: repository));
    await tester.pump();
    await tester.pump();

    final image = tester.widget<StorefrontProductImage>(
      find.byType(StorefrontProductImage),
    );
    expect(image.uri.toString(), contains('/storefront-product-images/'));
    expect(image.uri.toString(), endsWith('/detail.webp'));
    expect(image.cacheWidth, 1440);
    expect(image.sha256Digest, hasLength(64));
    expect(image.uri.toString(), isNot(contains('inventory')));

    await tester.pumpAndSettle();
    expect(
      find.byKey(
        ValueKey('storefront-detail-image-placeholder-$_publicationId'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('detail usa gallery, risparmio e due colonne su viewport ampio', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    await tester.pumpWidget(
      _detailApp(repository: _DetailRepository(product: _detailProduct())),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('product-detail-wide-layout')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('product-detail-compact-layout')),
      findsNothing,
    );
    expect(find.text('Imagen 1 de 1'), findsOneWidget);
    expect(find.text(r'Ahorras $300'), findsOneWidget);
    expect(find.text('Oferta vigente'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('route card apre il dettaglio e back torna alla lista', (
    tester,
  ) async {
    final repository = _DetailRepository(product: _detailProduct());
    final router = GoRouter(
      initialLocation: '/list',
      routes: [
        GoRoute(
          path: '/list',
          builder: (context, state) => Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: StorefrontProductCard(product: _detailProduct()),
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.productPattern,
          builder: (context, state) => ProductDetailScreen(
            publicationId: state.pathParameters['publicationId'] ?? '',
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(_routerApp(repository: repository, router: router));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(ValueKey('open-product-$_publicationId')));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, AppRoutes.productLocation(_publicationId));
    expect(find.byType(ProductDetailScreen), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/list');
    expect(find.byType(StorefrontProductCard), findsOneWidget);
  });

  testWidgets(
    'navigazione e render product detail rispettano budget e una RPC logica',
    (tester) async {
      final repository = _DetailRepository(product: _detailProduct());
      final router = GoRouter(
        initialLocation: '/list',
        routes: [
          GoRoute(
            path: '/list',
            builder: (context, state) => Scaffold(
              body: Center(
                child: SizedBox(
                  width: 320,
                  child: StorefrontProductCard(product: _detailProduct()),
                ),
              ),
            ),
          ),
          GoRoute(
            path: AppRoutes.productPattern,
            builder: (context, state) => ProductDetailScreen(
              publicationId: state.pathParameters['publicationId'] ?? '',
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        _routerApp(repository: repository, router: router),
      );
      await tester.pumpAndSettle();

      Future<int> openAndReturn() async {
        final callsBefore = repository.calls.length;
        final stopwatch = Stopwatch()..start();
        await tester.tap(find.byKey(ValueKey('open-product-$_publicationId')));
        await tester.pumpAndSettle();
        stopwatch.stop();
        expect(find.byType(ProductDetailScreen), findsOneWidget);
        expect(repository.calls, hasLength(callsBefore + 1));
        router.go('/list');
        await tester.pumpAndSettle();
        return stopwatch.elapsedMicroseconds;
      }

      for (var warmup = 0; warmup < 5; warmup++) {
        await openAndReturn();
      }
      final samples = <int>[];
      for (var sample = 0; sample < 30; sample++) {
        samples.add(await openAndReturn());
      }
      final p50 = _percentileMicros(samples, 0.50);
      final p95 = _percentileMicros(samples, 0.95);
      final p99 = _percentileMicros(samples, 0.99);
      debugPrint(
        'PRODUCT_DETAIL_RENDER_PERF environment=flutter_test_host '
        'warmup=5 samples=30 p50_us=$p50 p95_us=$p95 p99_us=$p99 '
        'rpc_per_navigation=1',
      );
      expect(p95, lessThan(250000));
      expect(tester.takeException(), isNull);
    },
    tags: const ['performance'],
  );

  testWidgets('ID route invalido è unavailable e non effettua RPC', (
    tester,
  ) async {
    final repository = _DetailRepository(product: _detailProduct());
    await tester.pumpWidget(
      _detailApp(repository: repository, publicationId: '../inventory'),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('product-detail-unavailable')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('share-product-$_publicationId')),
      findsNothing,
    );
    expect(repository.calls, isEmpty);
  });

  for (final status in [403, 404, 429, 503]) {
    testWidgets(
      'RPC $status offre riprova senza dichiarare il prodotto ritirato',
      (tester) async {
        var calls = 0;
        final repository = SupabaseStorefrontRepository(
          invoke: (function, parameters) async {
            expect(function, 'storefront_product_detail_v1');
            expect(parameters['p_publication_id'], _publicationId);
            if (++calls == 1) {
              throw StorefrontRpcResponseException(
                statusCode: status,
                code: status == 404 ? 'PGRST202' : 'error',
              );
            }
            return validStorefrontProductDetailPayload();
          },
        );
        await tester.pumpWidget(_detailApp(repository: repository));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('product-detail-failure')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('product-detail-unavailable')),
          findsNothing,
        );
        expect(
          find.byKey(ValueKey('add-to-cart-$_publicationId')),
          findsNothing,
        );
        expect(find.textContaining(_publicationId), findsNothing);
        expect(calls, 1);
        await tester.tap(find.byKey(const ValueKey('product-detail-retry')));
        await tester.pumpAndSettle();
        expect(find.text('Café destacado'), findsOneWidget);
        expect(calls, 2);
      },
    );
  }

  testWidgets(
    'unavailable esplicito non rivela il prodotto né offre un retry tecnico',
    (tester) async {
      final repository = SupabaseStorefrontRepository(
        invoke: (_, _) async => {
          'status': 'unavailable',
          'apiVersion': 'storefront.v1',
        },
      );
      await tester.pumpWidget(_detailApp(repository: repository));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('product-detail-unavailable')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('product-detail-retry')), findsNothing);
      expect(find.textContaining(_publicationId), findsNothing);
    },
  );

  testWidgets('timeout mostra retry e recupera senza dati parziali', (
    tester,
  ) async {
    final repository = _DetailRepository(
      product: _detailProduct(),
      failOnce: const StorefrontFailure(
        StorefrontFailureKind.timeout,
        code: 'request_timeout',
      ),
    );
    await tester.pumpWidget(_detailApp(repository: repository));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('product-detail-offline')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('share-product-$_publicationId')),
      findsNothing,
    );
    expect(find.text('Café público'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('product-detail-retry')));
    await tester.pumpAndSettle();

    expect(find.text('Café público'), findsOneWidget);
    expect(repository.calls, hasLength(2));
  });

  testWidgets('sei availability restano commerciali e localizzate', (
    tester,
  ) async {
    for (final availability in StorefrontAvailability.values) {
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.pumpWidget(
        _detailApp(
          repository: _DetailRepository(
            product: _detailProduct(availability: availability),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('product-detail-availability')),
        findsOneWidget,
        reason: availability.name,
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.data != null &&
              RegExp(r'\b\d+\s+unidades\b').hasMatch(widget.data!),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull, reason: availability.name);
    }
  });

  testWidgets('product card presenta tutti i sei stati senza stock preciso', (
    tester,
  ) async {
    for (final availability in StorefrontAvailability.values) {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body: Center(
                child: SizedBox(
                  width: 320,
                  child: StorefrontProductCard(
                    product: _detailProduct(availability: availability),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
      await tester.pumpWidget(
        _routerApp(
          repository: _DetailRepository(
            product: _detailProduct(availability: availability),
          ),
          router: router,
        ),
      );
      await tester.pumpAndSettle();

      final l10n = AppLocalizations.of(
        tester.element(find.byType(StorefrontProductCard)),
      );
      expect(
        find.text(storefrontAvailabilityLabel(l10n, availability)),
        findsOneWidget,
        reason: availability.name,
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.data != null &&
              RegExp(r'\b\d+\s+unidades\b').hasMatch(widget.data!),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull, reason: availability.name);
      router.dispose();
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets('rifluisce a 200% in compact landscape dark e quattro locale', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final locale in const [
      Locale('es', 'CL'),
      Locale('it'),
      Locale('en'),
      Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
    ]) {
      final guest = _DetailGuestCartStore();
      final localeTag = locale.toLanguageTag();
      await tester.binding.setSurfaceSize(const Size(568, 320));
      await tester.pumpWidget(
        _detailApp(
          repository: _DetailRepository(product: _detailProduct()),
          guestCartStore: guest,
          locale: locale,
          themeMode: ThemeMode.dark,
          textScaler: const TextScaler.linear(2),
        ),
      );
      await tester.pumpAndSettle();
      final content = find.byKey(const ValueKey('product-detail-content'));
      expect(
        tester.getSize(content).height,
        greaterThan(120),
        reason: localeTag,
      );
      expect(content.hitTestable(), findsOneWidget, reason: localeTag);
      final scrollable = find.descendant(
        of: content,
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(scrollable).position;
      final initialOffset = position.pixels;
      await tester.drag(content, const Offset(0, -250));
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(initialOffset), reason: localeTag);

      final increase = find.descendant(
        of: content,
        matching: find.byKey(const ValueKey('product-quantity-increase')),
      );
      final addToCart = find.descendant(
        of: content,
        matching: find.byKey(ValueKey('add-to-cart-$_publicationId')),
      );
      final reserve = find.descendant(
        of: content,
        matching: find.byKey(const ValueKey('reservation-hold-sign-in')),
      );
      for (final target in [increase, addToCart]) {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        expect(target.hitTestable(), findsOneWidget, reason: localeTag);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tester.ensureVisible(reserve);
      await tester.pumpAndSettle();
      expect(reserve.hitTestable(), findsOneWidget, reason: localeTag);
      expect(guest.snapshot.items.single.quantity, 2, reason: localeTag);
      expect(tester.takeException(), isNull, reason: localeTag);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  });

  testWidgets('conserva quantità e conferma carrello durante il reflow', (
    tester,
  ) async {
    final write = Completer<void>();
    final guest = _DetailGuestCartStore(beforeWrite: write.future);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(568, 700));
    await tester.pumpWidget(
      _detailApp(
        repository: _DetailRepository(product: _detailProduct()),
        guestCartStore: guest,
      ),
    );
    await tester.pumpAndSettle();

    final content = find.byKey(const ValueKey('product-detail-content'));
    final addToCart = find.byKey(ValueKey('add-to-cart-$_publicationId'));
    final inlineAddToCart = find.descendant(of: content, matching: addToCart);
    final l10n = AppLocalizations.of(tester.element(addToCart));
    expect(inlineAddToCart, findsNothing);
    await tester.tap(find.byKey(const ValueKey('product-quantity-increase')));
    await tester.pumpAndSettle();
    expect(find.text(l10n.cartAddQuantityAction(2)), findsOneWidget);

    await tester.tap(addToCart);
    await tester.pump();
    expect(guest.setCalls, 1);
    expect(guest.snapshot.items, isEmpty);

    await tester.binding.setSurfaceSize(const Size(568, 320));
    await tester.pump();
    expect(inlineAddToCart, findsOneWidget);
    expect(find.text(l10n.cartAddQuantityAction(2)), findsOneWidget);
    expect(find.text(l10n.cartLocalSavedNotice), findsNothing);

    write.complete();
    await tester.pumpAndSettle();
    expect(guest.snapshot.items.single.quantity, 2);
    expect(find.text(l10n.cartLocalSavedNotice), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

int _percentileMicros(List<int> values, double percentile) {
  final sorted = [...values]..sort();
  return sorted[((sorted.length - 1) * percentile).ceil()];
}

Widget _detailApp({
  required StorefrontRepository repository,
  GuestCartStore? guestCartStore,
  String publicationId = _publicationId,
  Locale locale = const Locale('es', 'CL'),
  ThemeMode themeMode = ThemeMode.light,
  TextScaler textScaler = TextScaler.noScaling,
}) => ProviderScope(
  overrides: _overrides(repository, guestCartStore: guestCartStore),
  child: MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: themeMode,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: textScaler),
      child: child!,
    ),
    home: ProductDetailScreen(publicationId: publicationId),
  ),
);

Widget _routerApp({
  required StorefrontRepository repository,
  required GoRouter router,
}) => ProviderScope(
  overrides: _overrides(repository),
  child: MaterialApp.router(
    routerConfig: router,
    locale: const Locale('es', 'CL'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: AppTheme.light(),
  ),
);

List<Override> _overrides(
  StorefrontRepository repository, {
  GuestCartStore? guestCartStore,
}) => [
  appConfigProvider.overrideWithValue(
    AppConfig.fromValues(
      appEnvironment: 'staging',
      supabaseUrl: 'https://staging.example.invalid',
      supabasePublishableKey: 'sb_publishable_staging',
      authRedirectUri: AppConfig.allowedAuthRedirectUri,
      googleAuthEnabled: 'false',
      storefrontShopSlug: 'storefront-test',
    ),
  ),
  backendReadinessRepositoryProvider.overrideWithValue(
    const _ReadyRepository(),
  ),
  storefrontRepositoryProvider.overrideWithValue(repository),
  storefrontCacheRepositoryProvider.overrideWithValue(
    const DisabledStorefrontCacheRepository(),
  ),
  customerAccountIdentityProvider.overrideWithValue(null),
  guestCartStoreProvider.overrideWithValue(
    guestCartStore ?? _DetailGuestCartStore(),
  ),
];

StorefrontProductSummary _detailProduct({
  StorefrontAvailability availability = StorefrontAvailability.available,
  bool withImage = false,
}) => StorefrontProductSummary(
  id: _publicationId,
  category: const StorefrontCategory(
    id: '40000000-0000-4000-8000-000000000001',
    slug: 'bebidas',
    name: 'Bebidas',
    sortRank: 1,
  ),
  name: 'Café público',
  description: 'Descripción cliente',
  brand: 'Marca pública',
  priceClp: 1200,
  compareAtPriceClp: 1500,
  discountBps: 2000,
  promotion: StorefrontPromotion(
    id: '70000000-0000-4000-8000-000000000001',
    name: 'Oferta vigente',
    startsAt: DateTime.utc(2026, 8, 1),
    endsAt: DateTime.utc(2026, 8, 3),
  ),
  featured: true,
  sortRank: 1,
  availability: availability,
  fulfillment: const StorefrontFulfillment(
    pickup: true,
    delivery: true,
    reservation: true,
  ),
  images: withImage
      ? StorefrontImageSet(
          version: '90000000-0000-4000-8000-000000000001',
          thumb: Uri.parse(
            'https://abcdefghijklmnopqrst.supabase.co/storage/v1/object/public/storefront-product-images/shops/test/thumb.webp',
          ),
          card: Uri.parse(
            'https://abcdefghijklmnopqrst.supabase.co/storage/v1/object/public/storefront-product-images/shops/test/card.webp',
          ),
          detail: Uri.parse(
            'https://abcdefghijklmnopqrst.supabase.co/storage/v1/object/public/storefront-product-images/shops/test/detail.webp',
          ),
          sha256:
              'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        )
      : null,
  catalogVersion: 7,
  publishedAt: DateTime.utc(2026, 8, 1),
  updatedAt: DateTime.utc(2026, 8, 1, 1),
);

final class _DetailGuestCartStore implements GuestCartStore {
  _DetailGuestCartStore({this.beforeWrite});

  final Future<void>? beforeWrite;
  CustomerCartSnapshot snapshot = CustomerCartSnapshot.empty(
    shopSlug: 'storefront-test',
    source: CartSource.guest,
  );
  int setCalls = 0;
  StorefrontProductSummary? lastProduct;

  @override
  Future<CustomerCartSnapshot> read({required String shopSlug}) async =>
      snapshot;

  @override
  Future<CustomerCartSnapshot> setProduct({
    required String shopSlug,
    required StorefrontProductSummary product,
    required int quantity,
  }) async {
    setCalls++;
    lastProduct = product;
    await beforeWrite;
    final line = CartLine(
      publicationId: product.id,
      publicName: product.name,
      quantity: quantity,
      priceClp: product.priceClp,
      snapshotPriceClp: product.priceClp,
      availability: product.availability,
      status: CartLineStatus.available,
      changeType: CartLineChangeType.none,
      isGuest: true,
    );
    snapshot = CustomerCartSnapshot(
      shopSlug: shopSlug,
      version: 0,
      items: [line],
      source: CartSource.guest,
      quoteStatus: CartQuoteStatus.indicative,
      requiresCustomerReview: false,
      subtotalClp: line.lineSubtotalClp,
      idempotent: true,
    );
    return snapshot;
  }

  @override
  Future<CustomerCartSnapshot> setQuantity({
    required String shopSlug,
    required String publicationId,
    required int quantity,
  }) async => snapshot;

  @override
  Future<CustomerCartSnapshot> remove({
    required String shopSlug,
    required String publicationId,
  }) async => snapshot;

  @override
  Future<CustomerCartSnapshot> clear({required String shopSlug}) async =>
      snapshot;

  @override
  Future<CustomerCartSnapshot> retainOnly({
    required String shopSlug,
    required Set<String> publicationIds,
  }) async => snapshot;
}

final class _DetailRepository extends HomeOnlyStorefrontRepository {
  _DetailRepository({required this.product, this.failOnce});

  final StorefrontProductSummary product;
  final StorefrontFailure? failOnce;
  final List<String> calls = [];

  @override
  Future<StorefrontProductSummary> fetchProductDetail({
    required String shopSlug,
    required String publicationId,
    required StorefrontRequestCancellation cancellation,
  }) async {
    calls.add(publicationId);
    if (failOnce != null && calls.length == 1) throw failOnce!;
    return product;
  }

  @override
  Future<StorefrontHomeData> fetchHome({
    required String shopSlug,
    required StorefrontRequestCancellation cancellation,
  }) => throw UnsupportedError('fetchHome is outside this test');
}

final class _ReadyRepository implements BackendReadinessRepository {
  const _ReadyRepository();

  @override
  BackendReadinessState get initialState => BackendReadinessState.ready;

  @override
  bool get canCheck => false;

  @override
  Future<BackendReadinessState> check({
    required BackendProbeCancellation cancellation,
  }) async => BackendReadinessState.ready;
}
