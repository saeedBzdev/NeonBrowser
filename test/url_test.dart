import 'package:flutter_test/flutter_test.dart';
import 'package:neon_browser/main.dart';

void main() {
  final ddg = SearchEngine.byId('ddg');

  test('bare domains become https URLs (HTTPS by default)', () {
    expect(resolveInput('example.com', ddg), 'https://example.com');
    expect(resolveInput('news.bbc.co.uk/path?q=1', ddg),
        'https://news.bbc.co.uk/path?q=1');
  });

  test('explicit schemes are kept', () {
    expect(resolveInput('http://example.com', ddg), 'http://example.com');
    expect(resolveInput('https://a.b', ddg), 'https://a.b');
  });

  test('local addresses stay http', () {
    expect(resolveInput('192.168.1.1', ddg), 'http://192.168.1.1');
    expect(resolveInput('localhost:8080', ddg), 'http://localhost:8080');
  });

  test('anything else is a search with the chosen engine', () {
    expect(resolveInput('flutter glass ui', ddg),
        'https://duckduckgo.com/?q=flutter+glass+ui');
    expect(resolveInput('سلام دنیا', SearchEngine.byId('brave')),
        startsWith('https://search.brave.com/search?q='));
    expect(resolveInput('hello', SearchEngine.byId('google')),
        'https://www.google.com/search?q=hello');
  });

  test('display host strips www', () {
    expect(displayHost('https://www.example.com/a'), 'example.com');
  });
}
