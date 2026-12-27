import 'package:client_merchandise_control/features/storefront/data/storefront_catalog_dto.dart';
import 'package:client_merchandise_control/features/storefront/data/storefront_home_dto.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_failure.dart';
import 'package:client_merchandise_control/features/storefront/domain/storefront_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../storefront_test_fixture.dart';

void main() {
  test(
    'la stessa versione WebP di Admin attraversa Home, ricerca e dettaglio',
    () {
      const version = 'webp-123456789abc4def8123456789abcdef';
      final home = validStorefrontHomePayload();
      final page = validStorefrontCatalogPayload();
      final search = validStorefrontSearchPayload();
      final detail = validStorefrontProductDetailPayload();
      for (final item in [
        (home['offers'] as List).single,
        (page['items'] as List).first,
        (search['items'] as List).first,
        detail['item'],
      ]) {
        ((item as Map)['images'] as Map)['version'] = version;
      }
      expect(
        StorefrontHomeDto.decode(home).offers.single.images?.version,
        version,
      );
      expect(
        StorefrontCatalogDto.decodeCatalog(page).items.first.images?.version,
        version,
      );
      expect(
        StorefrontCatalogDto.decodeSearch(search).items.first.images?.version,
        version,
      );
      expect(
        StorefrontCatalogDto.decodeProductDetail(detail).images?.version,
        version,
      );
    },
  );

  test('rifiuta versioni WebP non emesse dal contratto', () {
    for (final version in [
      'webp-123456789abc4def8123456789abcde',
      'webp-123456789abc4def8123456789abcdef0',
      'webp-123456789abc4def8123456789abcdeg',
      'webp-12345678-9abc-4def-8123-456789abcdef',
      'webp-123456789abc4def8123456789abcdef/extra',
    ]) {
      final detail = validStorefrontProductDetailPayload();
      ((detail['item'] as Map)['images'] as Map)['version'] = version;
      expect(
        () => StorefrontCatalogDto.decodeProductDetail(detail),
        throwsA(isA<StorefrontFailure>()),
      );
    }
  });

  test('decodifica categorie e pagina catalogo versionate', () {
    final categories = StorefrontCatalogDto.decodeCategories(
      validStorefrontCategoriesPayload(),
    );
    final catalog = StorefrontCatalogDto.decodeCatalog(
      validStorefrontCatalogPayload(),
    );

    expect(categories.catalogVersion, 7);
    expect(categories.categories.single.slug, 'bebidas');
    expect(categories.nextCursor, validStorefrontCursor);
    expect(catalog.catalogVersion, 7);
    expect(catalog.items, hasLength(2));
    expect(catalog.sort, StorefrontCatalogSort.catalog);
    expect(catalog.nextCursor, validStorefrontCursor);
  });

  test('decodifica ricerca versionata senza esporre relevanceScore', () {
    final search = StorefrontCatalogDto.decodeSearch(
      validStorefrontSearchPayload(),
    );

    expect(search.catalogVersion, 7);
    expect(search.query, 'cafe');
    expect(search.items, hasLength(2));
    expect(search.nextCursor, validStorefrontCursor);
  });

  test('decodifica dettaglio prodotto con catalog version coerente', () {
    final detail = StorefrontCatalogDto.decodeProductDetail(
      validStorefrontProductDetailPayload(),
    );

    expect(detail.id, '50000000-0000-4000-8000-000000000001');
    expect(detail.name, 'Café destacado');
    expect(detail.catalogVersion, 7);
    expect(detail.images?.detail.path, contains('detail-a.webp'));
  });

  test('dettaglio rifiuta extra, item assente e versione incoerente', () {
    final extra = validStorefrontProductDetailPayload()..['inventory'] = true;
    final missing = validStorefrontProductDetailPayload()..remove('item');
    final mismatch = validStorefrontProductDetailPayload();
    (mismatch['item'] as Map)['catalogVersion'] = 8;

    for (final payload in [extra, missing, mismatch]) {
      expect(
        () => StorefrontCatalogDto.decodeProductDetail(payload),
        throwsA(
          isA<StorefrontFailure>().having(
            (failure) => failure.kind,
            'kind',
            StorefrontFailureKind.invalidPayload,
          ),
        ),
      );
    }
  });

  test('rifiuta shape, query, score e duplicati invalidi nella ricerca', () {
    final extra = validStorefrontSearchPayload()..['inventory'] = true;
    final shortQuery = validStorefrontSearchPayload(query: 'x');
    final missingScore = validStorefrontSearchPayload();
    ((missingScore['items'] as List).first as Map).remove('relevanceScore');
    final invalidScore = validStorefrontSearchPayload();
    ((invalidScore['items'] as List).first as Map)['relevanceScore'] = -1;
    final duplicate = validStorefrontSearchPayload();
    final items = List<Object?>.from(duplicate['items'] as List);
    items.add(Map<String, Object?>.from(items.first as Map));
    duplicate['items'] = items;

    for (final payload in [
      extra,
      shortQuery,
      missingScore,
      invalidScore,
      duplicate,
    ]) {
      expect(
        () => StorefrontCatalogDto.decodeSearch(payload),
        throwsA(
          isA<StorefrontFailure>().having(
            (failure) => failure.kind,
            'kind',
            StorefrontFailureKind.invalidPayload,
          ),
        ),
      );
    }
  });

  test('rifiuta cursor, duplicati, campi extra e versione item incoerente', () {
    final invalidCursor = validStorefrontCatalogPayload()
      ..['nextCursor'] = 'not_base64';
    final duplicate = validStorefrontCatalogPayload();
    final items = duplicate['items'] as List;
    items.add(Map<String, Object?>.from(items.first as Map));
    final extra = validStorefrontCategoriesPayload()..['inventory'] = true;
    final versionMismatch = validStorefrontCatalogPayload();
    ((versionMismatch['items'] as List).first as Map)['catalogVersion'] = 8;

    for (final payload in [invalidCursor, duplicate, extra, versionMismatch]) {
      expect(
        () => payload.containsKey('categories')
            ? StorefrontCatalogDto.decodeCategories(payload)
            : StorefrontCatalogDto.decodeCatalog(payload),
        throwsA(
          isA<StorefrontFailure>().having(
            (failure) => failure.kind,
            'kind',
            StorefrontFailureKind.invalidPayload,
          ),
        ),
      );
    }
  });

  test(
    'classifica catalog_changed e unavailable senza accettazione parziale',
    () {
      for (final entry in const [
        ('catalog_changed', StorefrontFailureKind.catalogChanged),
        ('unavailable', StorefrontFailureKind.unavailable),
      ]) {
        expect(
          () => StorefrontCatalogDto.decodeCatalog({
            'status': entry.$1,
            'apiVersion': 'storefront.v1',
          }),
          throwsA(
            isA<StorefrontFailure>().having(
              (failure) => failure.kind,
              'kind',
              entry.$2,
            ),
          ),
        );
      }
    },
  );
}
