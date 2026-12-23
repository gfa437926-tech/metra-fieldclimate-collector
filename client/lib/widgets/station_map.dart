import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';

const _mapTileUrl = String.fromEnvironment(
  'FIELDCLIMATE_MAP_TILE_URL',
  defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
);

/// Interactive map of FieldClimate stations.
///
/// Map tiles are fetched only for the viewport currently being viewed.
/// OpenStreetMap attribution is always visible and default tile caching is kept.
class StationMap extends StatelessWidget {
  const StationMap({
    super.key,
    required this.stations,
    required this.selectedStationId,
    required this.onStationSelected,
  });

  final List<Station> stations;
  final String? selectedStationId;
  final ValueChanged<String> onStationSelected;

  List<Station> get _locatedStations => stations.where((station) {
        final latitude = station.latitude;
        final longitude = station.longitude;
        return latitude != null &&
            longitude != null &&
            latitude.isFinite &&
            longitude.isFinite &&
            latitude >= -90 &&
            latitude <= 90 &&
            longitude >= -180 &&
            longitude <= 180;
      }).toList();

  @override
  Widget build(BuildContext context) {
    final located = _locatedStations;
    if (located.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.map_outlined),
                  SizedBox(width: 8),
                  Text('خريطة المحطات', style: TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 12),
              const Text('لا توجد إحداثيات صحيحة للمحطات المحفوظة حتى الآن.'),
              Text(
                'عدد المحطات: ${stations.length}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
    }

    final coordinates = located
        .map((station) => LatLng(station.latitude!, station.longitude!))
        .toList(growable: false);
    final initialCenter = coordinates.first;
    final initialFit = coordinates.length > 1
        ? CameraFit.coordinates(
            coordinates: coordinates,
            padding: const EdgeInsets.all(48),
            maxZoom: 12,
          )
        : null;

    final markers = located.map((station) {
      final selected = station.id == selectedStationId;
      return Marker(
        point: LatLng(station.latitude!, station.longitude!),
        width: 142,
        height: 66,
        alignment: Alignment.topCenter,
        child: GestureDetector(
          onTap: () => onStationSelected(station.id),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                constraints: const BoxConstraints(maxWidth: 142),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: selected
                      ? Theme.of(context).colorScheme.primary
                      : Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected
                        ? Theme.of(context).colorScheme.primary
                        : const Color(0xffafc8bf),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  station.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : const Color(0xff18382f),
                  ),
                ),
              ),
              Icon(
                Icons.location_on,
                size: selected ? 34 : 30,
                color: selected
                    ? Theme.of(context).colorScheme.primary
                    : const Color(0xff0b8970),
              ),
            ],
          ),
        ),
      );
    }).toList(growable: false);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: true,
        leading: const Icon(Icons.map_outlined),
        title: const Text('خريطة المحطات'),
        subtitle: Text('المحطات ذات الإحداثيات: ${located.length} من ${stations.length}'),
        children: [
          SizedBox(
            height: 330,
            child: FlutterMap(
              options: MapOptions(
                initialCenter: initialCenter,
                initialZoom: coordinates.length > 1 ? 5 : 7,
                initialCameraFit: initialFit,
                minZoom: 2,
                maxZoom: 18,
              ),
              children: [
                TileLayer(
                  urlTemplate: _mapTileUrl,
                  userAgentPackageName: 'app.fieldclimate.fieldclimate_app',
                ),
                MarkerLayer(markers: markers),
                SimpleAttributionLayer.singleLink(
                  text: '© OpenStreetMap contributors',
                  alignment: Alignment.bottomRight,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
            child: Row(
              children: [
                const Icon(Icons.touch_app_outlined, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'اضغط على اسم المحطة أو علامتها لاختيارها وعرض قراءاتها.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
