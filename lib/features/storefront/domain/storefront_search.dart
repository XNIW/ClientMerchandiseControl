/// La RPC storefront_search_v1 restituisce lower(unaccent(query)).
/// La cache e il controllo della risposta condividono le regole per es-CL.
String normalizeStorefrontSearch(String value) {
  const replacements = <String, String>{
    'á': 'a',
    'à': 'a',
    'ä': 'a',
    'â': 'a',
    'ã': 'a',
    'é': 'e',
    'è': 'e',
    'ë': 'e',
    'ê': 'e',
    'í': 'i',
    'ì': 'i',
    'ï': 'i',
    'î': 'i',
    'ó': 'o',
    'ò': 'o',
    'ö': 'o',
    'ô': 'o',
    'õ': 'o',
    'ú': 'u',
    'ù': 'u',
    'ü': 'u',
    'û': 'u',
    'ñ': 'n',
    'ç': 'c',
  };
  final collapsed = value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[\u0300-\u036f]'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
  final result = StringBuffer();
  for (final rune in collapsed.runes) {
    final character = String.fromCharCode(rune);
    result.write(replacements[character] ?? character);
  }
  return result.toString();
}
