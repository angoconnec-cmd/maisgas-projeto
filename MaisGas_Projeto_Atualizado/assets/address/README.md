# Index de ruas do +Gás

`namibe.json.gz` e `luanda.json.gz` são índices de vias públicas derivados de
© [contribuidores do OpenStreetMap](https://www.openstreetmap.org/copyright),
sob [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/).
Fonte: [extracto de Angola da Geofabrik](https://download.geofabrik.de/africa/angola.html).
A extracção foi feita em 2026-12-08 com `scripts/build-address-index.py`.

Cada segmento contém o índice do nome, latitude e longitude dos dois
extremos, em unidades de 0,00001 grau. Inclui vias mapeadas com nome
nas áreas urbanas indicadas no script, não números de porta.
A correspondência não envia a localização a um serviço externo.

## Recorte provincial do mapa
O contorno aproximado é uma simplificação da geometria pública de Namibe
(AO-NAM, [geoBoundaries gbOpen AGO ADM1, referência 2021, U.S. Census Bureau](https://www.geoboundaries.org/data/snapshots/1c423398df24ddf6e730b116567d2181c9782778d0459c3f3b76ca2f9f12b6bc/gbOpen/AGO/ADM1/geoBoundaries-AGO-ADM1.geojson)).
O recorte é cartográfico, não define os bairros onde o serviço está activo.
Para regenerar: `python scripts/build-namibe-boundary.py geoBoundaries-AGO-ADM1.geojson`
(com Shapely 2), depois formatar o ficheiro Dart gerado.

`namibe-overview.json` inclui vias principais e localidades de Namibe
a partir do extracto da Geofabrik indicado acima (© OpenStreetMap, ODbL 1.0).
Serve a vista provincial, sem pedidos de mosaicos de mapa a essa escala.
É gerado com `python scripts/build-namibe-overview.py angola.osm.pbf geoBoundaries-AGO-ADM1.geojson`
(com osmium e Shapely 2).
