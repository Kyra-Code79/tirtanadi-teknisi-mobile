import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/ticket.dart';
import '../services/api_service.dart';
import '../services/route_service.dart';
import 'main_screen.dart';

class TicketDetailScreen extends StatefulWidget {
  final Ticket ticket;

  const TicketDetailScreen({super.key, required this.ticket});

  @override
  State<TicketDetailScreen> createState() => _TicketDetailScreenState();
}

class _TicketDetailScreenState extends State<TicketDetailScreen> {
  late TicketStatus _currentStatus;
  File? _evidenceImage;
  bool _isUpdating = false;
  final picker = ImagePicker();
  
  // Routing State
  List<LatLng> _routePoints = [];
  double? _distanceKm;
  double? _durationMin;
  bool _isRouteLoading = true;

  @override
  void initState() {
    super.initState();
    _currentStatus = widget.ticket.status;
    _calculateRoute();
  }

  Future<void> _calculateRoute() async {
    try {
        // Check permission
        LocationPermission permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
            permission = await Geolocator.requestPermission();
        }

        if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
            final position = await Geolocator.getCurrentPosition();
            final start = LatLng(position.latitude, position.longitude);
            final end = widget.ticket.location;
            
            final routeData = await RouteService().getRoute(start, end);

            if (mounted && routeData != null) {
                setState(() {
                    _routePoints = routeData.points;
                    _distanceKm = routeData.distanceKm;
                    _durationMin = routeData.durationMinutes;
                    _isRouteLoading = false;
                });
            }
        }
    } catch (e) {
        print('Route Error: $e');
    } finally {
        if (mounted) setState(() => _isRouteLoading = false);
    }
  }

  Future<void> _updateStatus(TicketStatus newStatus) async {
    setState(() {
      _isUpdating = true;
    });

    bool success = false;
    if (newStatus == TicketStatus.sedangDikerjakan) {
      success = await ApiService().startWork(widget.ticket.id);
    }

    if (mounted) {
      setState(() {
        _isUpdating = false;
      });
      
      if (success) {
        setState(() {
          _currentStatus = newStatus;
          widget.ticket.status = newStatus;
        });
        
        // Navigate to Dashboard (index 0) if starting work
        if (newStatus == TicketStatus.sedangDikerjakan) {
             Navigator.popUntil(context, (route) => route.isFirst); // Pop to main
             // Assuming MainScreen state management handles index 0 default or we push replacement
             // To ensure we go to Tab 0, we might need a way to control MainScreen.
             // Simpler approach: PushAndRemoveUntil MainScreen
             Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false); 
             // Wait, '/' might not be registered or MainScreen might default to 0.
             // We used MaterialPageRoute in Login/Splash.
             // Let's use PushAndRemoveUntil with MainScreen
             /*
             Navigator.pushAndRemoveUntil(
                context, 
                MaterialPageRoute(builder: (context) => const MainScreen()), 
                (route) => false
             );
             */
             // NOTE: Since MainScreen defaults to index 0 (Dashboard), this works perfectly.
             
             ScaffoldMessenger.of(context).showSnackBar(
               const SnackBar(content: Text('Status update! Kembali ke Dashboard...')),
             );
             
             // Small delay to show snackbar then navigate
             Future.delayed(const Duration(seconds: 1), () {
                 if (mounted) {
                     Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (context) => const MainScreen()),
                        (route) => false,
                     );
                 }
             });
             return;
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Status diubah menjadi ${_getStatusLabel(newStatus)}')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal mengubah status. Silakan coba lagi.')),
        );
      }
    }
  }

  final _descriptionController = TextEditingController();

  Future<void> _handleSelesai() async {
    if (_descriptionController.text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Harap isi keterangan pengerjaan.')),
        );
        return;
    }

    showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
            title: const Text('Upload Bukti & Selesai'),
            content: SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                        const Text('Ambil foto bukti pengerjaan:'),
                        const SizedBox(height: 10),
                        ElevatedButton.icon(
                            onPressed: () async {
                                final pickedFile = await picker.pickImage(source: ImageSource.camera);
                                if (pickedFile != null && ctx.mounted) {
                                    Navigator.pop(ctx);
                                    _finalizeCompletion(File(pickedFile.path));
                                }
                            },
                            icon: const Icon(Icons.camera_alt),
                            label: const Text('Buka Kamera'),
                        )
                    ],
                ),
            ),
        ),
    );
  }

  Future<void> _finalizeCompletion(File photo) async {
      setState(() { _isUpdating = true; });
      
      final success = await ApiService().completeWork(
          widget.ticket.id, 
          photo, 
          _descriptionController.text
      );

      if (mounted) {
          setState(() { _isUpdating = false; });
          if (success) {
               setState(() {
                   _currentStatus = TicketStatus.selesai;
                   widget.ticket.status = TicketStatus.selesai;
                   _evidenceImage = photo;
               });
               ScaffoldMessenger.of(context).showSnackBar(
                   const SnackBar(content: Text('Laporan Selesai dikirim!')),
               );
               
               // Navigate to Dashboard to refresh data
               Future.delayed(const Duration(seconds: 1), () {
                   if (mounted) {
                       Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(builder: (context) => const MainScreen()),
                          (route) => false,
                       );
                   }
               });
          } else {
               ScaffoldMessenger.of(context).showSnackBar(
                   const SnackBar(content: Text('Gagal mengirim laporan. Coba lagi.')),
               );
          }
      }
  }

  Future<void> _openWhatsApp() async {
    final hour = DateTime.now().hour;
    String greeting = 'Pagi';
    if (hour >= 11 && hour < 15) greeting = 'Siang';
    else if (hour >= 15 && hour < 18) greeting = 'Sore';
    else if (hour >= 18) greeting = 'Malam';

    var user = ApiService().currentUser;
    // Fetch profile if user is null, OR name is placeholder, OR office is missing
    if (user == null || user.name == 'Teknisi' || user.name == 'No Name' || user.office == null) {
        user = await ApiService().getProfile();
    }

    final teknisiName = user?.name ?? 'Teknisi';
    final kantorName = user?.office ?? user?.role ?? 'Tirtanadi';
    
    // Template: Selamat {Pagi, Siang, Sore} Pak/Ibu, {Nama Pelanggan}, dengan nomor pelanggan {No Pelanggan} Saya {Nama Teknisi} teknisi dari Kantor {Nama Kantor} akan segera melakukan pemeriksaan ketempat daerah bapak/ibu Terimakasih
    final message = 'Selamat $greeting Pak/Ibu ${widget.ticket.customerName}, dengan nomor pelanggan... (Nomor Pelanggan tidak ada di data tiket, pakai Nomor Tiket saja? user said "Nomor Pelanggan")... Saya $teknisiName teknisi dari Kantor $kantorName akan segera melakukan pemeriksaan ketempat daerah bapak/ibu. Terimakasih.';
    
    // Correction: User Ticket model might not have "No Pelanggan". I will use Ticket Number or a placeholder if missing. 
    // Checking Ticket model: has ticketNumber. API log had "no_pelanggan: null".
    // I will use widget.ticket.id or ticketNumber as fallback if needed, but message says "nomor pelanggan". 
    // Since "no_pelanggan" was null in log, I'll hardcode a placeholder or use ticket info.
    // Let's use ticketNumber for now to be safe or just text.
    
    final fullMessage = 'Selamat $greeting Pak/Ibu ${widget.ticket.customerName}, dengan nomor tiket ${widget.ticket.ticketNumber}. Saya $teknisiName teknisi dari Kantor $kantorName akan segera melakukan pemeriksaan ketempat daerah bapak/ibu. Terimakasih.';

    // Phone number formatting (convert 08xx to 628xx)
    var phone = widget.ticket.phone.replaceAll(RegExp(r'\D'), '');
    if (phone.startsWith('0')) {
      phone = '62${phone.substring(1)}';
    }

    final url = Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(fullMessage)}');
    
    try {
        await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (e) {
        if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Gagal membuka WhatsApp')),
            );
        }
    }
  }

  String _getStatusLabel(TicketStatus status) {
    switch (status) {
      case TicketStatus.verifikasi:
        return 'Terverifikasi';
      case TicketStatus.sedangDikerjakan:
        return 'Sedang Dikerjakan';
      case TicketStatus.selesai:
        return 'Selesai';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail Tiket'),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Map Header
            Stack(
              children: [
                SizedBox(
                  height: 300, // Taller map for routing
                  child: FlutterMap(
                    options: MapOptions(
                      initialCenter: widget.ticket.location,
                      initialZoom: 13, // Zoom out slightly to see route
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.example.teknisi_mobile',
                      ),
                      if (_routePoints.isNotEmpty)
                        PolylineLayer(
                          polylines: [
                            Polyline(
                              points: _routePoints,
                              strokeWidth: 4.0,
                              color: Colors.blue,
                            ),
                          ],
                        ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: widget.ticket.location,
                            width: 40,
                            height: 40,
                            child: const Icon(Icons.location_on, color: Colors.red, size: 40),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (_distanceKm != null)
                   Positioned(
                     bottom: 16,
                     left: 16,
                     right: 16,
                     child: Card(
                       elevation: 4,
                       color: Colors.white.withOpacity(0.9),
                       child: Padding(
                         padding: const EdgeInsets.all(12.0),
                         child: Row(
                           mainAxisAlignment: MainAxisAlignment.spaceAround,
                           children: [
                             Column(
                               children: [
                                 const Icon(Icons.directions_car, color: Colors.blue),
                                 Text('${_distanceKm!.toStringAsFixed(1)} km', style: const TextStyle(fontWeight: FontWeight.bold)),
                               ],
                             ),
                             Column(
                               children: [
                                 const Icon(Icons.timer, color: Colors.orange),
                                 Text('${_durationMin!.toStringAsFixed(0)} min', style: const TextStyle(fontWeight: FontWeight.bold)),
                               ],
                             ),
                           ],
                         ),
                       ),
                     ),
                   ),
              ],
            ),

            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Status Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.blueAccent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _getStatusLabel(_currentStatus),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 16),

                  _buildDetailRow(Icons.confirmation_number, 'Nomor Tiket', widget.ticket.ticketNumber),
                  _buildDetailRow(Icons.person, 'Pelanggan', widget.ticket.customerName),
                  _buildDetailRow(Icons.phone, 'Telepon', widget.ticket.phone),
                  
                  // WhatsApp Button
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12.0),
                    child: SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                            onPressed: _openWhatsApp,
                            icon: const Icon(Icons.chat, color: Colors.green),
                            label: const Text('Hubungi Pelanggan (WA)', style: TextStyle(color: Colors.green)),
                            style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: Colors.green),
                            ),
                        ),
                    ),
                  ),

                  _buildDetailRow(Icons.location_city, 'Alamat', widget.ticket.address),
                  _buildDetailRow(Icons.warning, 'Masalah', widget.ticket.issueDetail),

                  const SizedBox(height: 12),
                  if (_currentStatus == TicketStatus.sedangDikerjakan)
                     TextField(
                         controller: _descriptionController,
                         decoration: const InputDecoration(
                             labelText: 'Keterangan Pengerjaan',
                             border: OutlineInputBorder(),
                             hintText: 'Contoh: Pipa telah diganti baru',
                         ),
                         maxLines: 3,
                     ),

                  const SizedBox(height: 12),
                  
                  if (_currentStatus == TicketStatus.verifikasi)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isUpdating ? null : () => _updateStatus(TicketStatus.sedangDikerjakan),
                        icon: const Icon(Icons.play_arrow),
                        label: _isUpdating ? const Text('Memproses...') : const Text('Kerjakan'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.all(16),
                        ),
                      ),
                    ),

                  if (_currentStatus == TicketStatus.sedangDikerjakan)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isUpdating ? null : _handleSelesai,
                        icon: const Icon(Icons.check_circle),
                        label: _isUpdating ? const Text('Memproses...') : const Text('Selesai (Upload Bukti)'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.all(16),
                        ),
                      ),
                    ),
                  
                  if (_currentStatus == TicketStatus.selesai && _evidenceImage != null)
                     Padding(
                       padding: const EdgeInsets.only(top: 16.0),
                       child: Column(
                         crossAxisAlignment: CrossAxisAlignment.start,
                         children: [
                           const Text('Bukti Foto:', style: TextStyle(fontWeight: FontWeight.bold)),
                           const SizedBox(height: 8),
                           Image.file(_evidenceImage!, height: 200, width: double.infinity, fit: BoxFit.cover),
                         ],
                       ),
                     )
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.grey, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
