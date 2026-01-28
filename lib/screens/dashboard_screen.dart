import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import '../models/ticket.dart';
import '../models/user.dart';
import '../services/api_service.dart';
import '../services/route_service.dart';
import '../widgets/ticket_card.dart';
import 'ticket_list_screen.dart';
import 'login_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  User? _currentUser;
  List<Ticket> _topTickets = [];
  List<Ticket> _allTickets = [];
  bool _isLoading = true;

  // Routing State
  List<LatLng> _routePoints = [];
  double? _distanceKm;
  double? _durationMin;
  bool _isRouteLoading = false;
  LatLng? _activeTargetLocation;
  LatLng? _currentTechnicianLocation;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    if (ApiService().currentUser == null) {
        await ApiService().loadSession();
    }
    final user = ApiService().currentUser;
    
    setState(() => _currentUser = user);

    try {
        // Fetch Dashboard Data (Active Task + New Assignments)
        final dashboardData = await ApiService().getDashboardData();
        
        List<Ticket> newAssignments = [];
        Ticket? activeTask;

        if (dashboardData.containsKey('data')) {
            final data = dashboardData['data'];
            
            // Parse New Assignments
            if (data['new_assignments'] != null) {
                final list = data['new_assignments'] as List;
                newAssignments = list.map((json) => Ticket.fromJson(json)).toList();
            }

            // Parse Active Task
            if (data['active_task'] != null) {
                activeTask = Ticket.fromJson(data['active_task']);
            }
        } else {
             // Fallback if API structure is different or error
             final tickets = await ApiService().getTickets();
             newAssignments = tickets.where((t) => t.status == TicketStatus.verifikasi).take(3).toList();
             try {
                // Find any ticket that is 'sedang dikerjakan'
                activeTask = tickets.firstWhere((t) => t.status == TicketStatus.sedangDikerjakan);
             } catch (e) {
                activeTask = null;
             }
        }

        if (mounted) {
            setState(() {
                // Ensure Active Task is at the top of the list
                List<Ticket> displayList = [];
                if (activeTask != null) {
                    displayList.add(activeTask);
                }
                displayList.addAll(newAssignments);
                
                _topTickets = displayList;
                
                _allTickets = [...displayList]; 
                
                _isLoading = false;
            });

            // Auto-Route if Active Task exists
            if (activeTask != null) {
                _calculateRoute(activeTask, useCurrentLocation: true);
            }
        }
    } catch (e) {
        print('Dashboard Load Error: $e');
        if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _calculateRoute(Ticket ticket, {bool useCurrentLocation = false}) async {
    if (_isRouteLoading) return;
    
    // Tirtanadi Pusat Coordinates (Default)
    LatLng startLocation = const LatLng(3.5714, 98.6833);

    setState(() {
        _isRouteLoading = true;
        _activeTargetLocation = ticket.location;
        _routePoints = []; 
        _distanceKm = null;
    });

    try {
        if (useCurrentLocation) {
             LocationPermission permission = await Geolocator.checkPermission();
             if (permission == LocationPermission.denied) {
                 permission = await Geolocator.requestPermission();
             }
             
             if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
                 final position = await Geolocator.getCurrentPosition();
                 startLocation = LatLng(position.latitude, position.longitude);
                 if (mounted) setState(() => _currentTechnicianLocation = startLocation);
             }
        } else {
             // Not using current location -> maybe reset technician location or keep it?
             // If manual route from office, we might not want to show technician marker if irrelevant, 
             // but user wants "Blue Point Penanda Teknisi". 
             // Let's always try to fetch current location if possible, or just set it when useCurrentLocation is true.
             // If useCurrentLocation is false, we are routing from Office.
             if (mounted) setState(() => _currentTechnicianLocation = null);
        }

        final end = ticket.location;
        
        final routeData = await RouteService().getRoute(startLocation, end);

        if (mounted && routeData != null) {
            setState(() {
                _routePoints = routeData.points;
                _distanceKm = routeData.distanceKm;
                _durationMin = routeData.durationMinutes;
            });
        }
    } catch (e) {
        print('Dashboard Route Error: $e');
        if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Gagal mengambil rute.')),
            );
        }
    } finally {
        if (mounted) setState(() => _isRouteLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard Teknisi'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh Data',
            onPressed: () {
              setState(() {
                _isLoading = true;
              });
              _loadData();
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Leaflet Map with Routing
                  SizedBox(
                    height: 350, // Slightly taller
                    child: Stack(
                      children: [
                        FlutterMap(
                          options: MapOptions(
                            initialCenter: _activeTargetLocation ?? _currentTechnicianLocation ?? const LatLng(3.5952, 98.6722), 
                            initialZoom: _activeTargetLocation != null ? 14 : 13,
                          ),
                          children: [
                            TileLayer(
                              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'com.example.teknisi_mobile',
                            ),
                            // Route Line
                            if (_routePoints.isNotEmpty)
                                PolylineLayer(
                                    polylines: [
                                        Polyline(
                                            points: _routePoints,
                                            strokeWidth: 5.0,
                                            color: Colors.blueAccent,
                                        ),
                                    ],
                                ),
                            // Markers
                            MarkerLayer(
                              markers: [
                                  // Technician Location (Blue)
                                  if (_currentTechnicianLocation != null)
                                      Marker(
                                          point: _currentTechnicianLocation!,
                                          width: 60,
                                          height: 60,
                                          child: const Column(
                                              children: [
                                                  Icon(Icons.person_pin_circle, color: Colors.blue, size: 40),
                                                  Text('Anda', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, backgroundColor: Colors.white)),
                                              ],
                                          ),
                                      ),

                                  // Base Markers (In Progress Tasks) - Changed to Orange to differentiate
                                  ..._allTickets
                                    .where((ticket) => ticket.status == TicketStatus.sedangDikerjakan && ticket.location != _activeTargetLocation)
                                    .map((ticket) {
                                      return Marker(
                                        point: ticket.location,
                                        width: 40,
                                        height: 40,
                                        child: const Icon(
                                          Icons.assignment,
                                          color: Colors.orange, 
                                          size: 30,
                                        ),
                                      );
                                  }),
                                  
                                  // Active Target Marker (Green)
                                  if (_activeTargetLocation != null)
                                      Marker(
                                          point: _activeTargetLocation!,
                                          width: 50,
                                          height: 50,
                                          child: const Icon(Icons.location_on, color: Colors.green, size: 50),
                                      ),
                                      
                                  // Office Marker (Purple)
                                  Marker(
                                      point: const LatLng(3.5714, 98.6833),
                                      width: 50,
                                      height: 50,
                                      child: const Column(
                                        children: [
                                          Icon(Icons.business, color: Colors.purple, size: 30),
                                          Text('Kantor', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, backgroundColor: Colors.white)),
                                        ],
                                      ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                        
                        // Loading Indicator
                        if (_isRouteLoading)
                            const Center(
                                child: CircularProgressIndicator(),
                            ),

                        // ETA Card
                        if (_distanceKm != null && !_isRouteLoading)
                           Positioned(
                             top: 16,
                             left: 16,
                             right: 16,
                             child: Card(
                               elevation: 6,
                               color: Colors.white,
                               shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                               child: Padding(
                                 padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                 child: Row(
                                   mainAxisAlignment: MainAxisAlignment.spaceAround,
                                   children: [
                                     Row(
                                       children: [
                                         const Icon(Icons.directions, color: Colors.blue),
                                         const SizedBox(width: 8),
                                         Text('${_distanceKm!.toStringAsFixed(1)} km', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                       ],
                                     ),
                                     Container(width: 1, height: 24, color: Colors.grey.shade300),
                                     Row(
                                       children: [
                                         const Icon(Icons.timer, color: Colors.orange),
                                         const SizedBox(width: 8),
                                         Text('${_durationMin!.toStringAsFixed(0)} mnt', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                       ],
                                     ),
                                   ],
                                 ),
                               ),
                             ),
                           ),
                      ],
                    ),
                  ),

                  // LEGEND SECTION
                  Container(
                      padding: const EdgeInsets.all(12),
                      color: Colors.grey.shade100,
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                              _buildLegendItem(Icons.person_pin_circle, Colors.blue, 'Teknisi'),
                              _buildLegendItem(Icons.location_on, Colors.green, 'Pelanggan'),
                              _buildLegendItem(Icons.business, Colors.purple, 'Kantor'),
                          ],
                      ),
                  ),

                  // Ticket Section Header
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Tugas Terbaru',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const TicketListScreen(),
                              ),
                            );
                          },
                          child: const Text('Selengkapnya'),
                        ),
                      ],
                    ),
                  ),

                  // Top 3 Tickets
                  ..._topTickets.map((ticket) => TicketCard(
                      ticket: ticket,
                      onLocationTap: () => _calculateRoute(ticket, useCurrentLocation: true),
                  )),
                   
                  const SizedBox(height: 20),
                ],
              ),
            ),
    );
  }

  Widget _buildLegendItem(IconData icon, Color color, String label) {
      return Row(
          children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 4),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12)),
          ],
      );
  }
}

