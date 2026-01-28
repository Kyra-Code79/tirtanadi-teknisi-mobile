import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class RouteData {
  final List<LatLng> points;
  final double distanceKm;
  final double durationMinutes;

  RouteData({
    required this.points,
    required this.distanceKm,
    required this.durationMinutes,
  });
}

class RouteService {
  // Free OSRM Public Server
  static const String _baseUrl = 'http://router.project-osrm.org/route/v1/driving';

  Future<RouteData?> getRoute(LatLng start, LatLng end) async {
    try {
      final url = '$_baseUrl/${start.longitude},${start.latitude};${end.longitude},${end.latitude}?overview=full&geometries=geojson';
      
      final response = await http.get(Uri.parse(url));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        
        if (data['routes'] == null || (data['routes'] as List).isEmpty) {
            return null;
        }

        final route = data['routes'][0];
        final geometry = route['geometry'];
        final coordinates = geometry['coordinates'] as List;
        
        // Parse Coordinates [lon, lat] -> LatLng(lat, lon)
        final points = coordinates.map((coord) {
          return LatLng(coord[1].toDouble(), coord[0].toDouble());
        }).toList();

        final distance = (route['distance'] as num).toDouble() / 1000; // Meters to Km
        final duration = (route['duration'] as num).toDouble() / 60; // Seconds to Minutes

        return RouteData(
          points: points,
          distanceKm: distance,
          durationMinutes: duration,
        );
      }
    } catch (e) {
      print('Route Error: $e');
    }
    return null;
  }
}
