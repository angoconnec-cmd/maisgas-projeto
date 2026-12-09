import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mais_gas/core/geo/google_maps_links.dart';

void main() {
  test('exploration uses only a public Namibe place and no API key', () {
    final url = GoogleMapsLinks.explore;
    expect(url.scheme, 'https');
    expect(url.host, 'www.google.com');
    expect(url.path, '/maps/search/');
    expect(url.queryParameters, {
      'api': '1',
      'query': 'Moçâmedes, Namibe, Angola',
    });
  });

  test('consultation preserves the web origin and strips private URL data', () {
    final base = Uri.parse('https://preview.example/pedido?id=private#secret');
    expect(
      GoogleMapsLinks.consultationPage(web: true, base: base).toString(),
      'https://preview.example/consultar-mapa.html',
    );
    expect(
      GoogleMapsLinks.consultationPage(web: false, base: base).toString(),
      'https://maisgas-projeto.vercel.app/consultar-mapa.html',
    );
  });

  test('directions share only an explicit permitted destination', () {
    final url = GoogleMapsLinks.directions(const LatLng(-15.1961, 12.1522))!;
    expect(url.host, 'www.google.com');
    expect(url.path, '/maps/dir/');
    expect(url.queryParameters, {
      'api': '1',
      'destination': '-15.1961,12.1522',
    });
    expect(GoogleMapsLinks.directions(null), isNull);
    expect(GoogleMapsLinks.directions(const LatLng(-8.83, 13.25)), isNull);
    expect(GoogleMapsLinks.directions(const LatLng(double.nan, 12.15)), isNull);
  });
}
