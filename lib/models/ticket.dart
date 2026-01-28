import 'package:latlong2/latlong.dart';

enum TicketStatus {
  verifikasi,
  sedangDikerjakan,
  selesai,
}

class Ticket {
  final String id;
  final String ticketNumber;
  final String customerName;
  final String address;
  final String phone;
  final String issueDetail;
  final LatLng location;
  TicketStatus status;
  String? evidencePhoto;

  Ticket({
    required this.id,
    required this.ticketNumber,
    required this.customerName,
    required this.address,
    required this.phone,
    required this.issueDetail,
    required this.location,
    required this.status,
    this.evidencePhoto,
  });

  factory Ticket.fromJson(Map<String, dynamic> json) {
    TicketStatus status = TicketStatus.verifikasi;
    final statusStr = json['status']?.toString().toLowerCase();
    if (statusStr == 'sedang dikerjakan' || statusStr == 'on_process') {
      status = TicketStatus.sedangDikerjakan;
    } else if (statusStr == 'selesai' || statusStr == 'done') {
      status = TicketStatus.selesai;
    }

    return Ticket(
      id: json['id'].toString(),
      ticketNumber: json['ticket_number'] ?? json['no_ticket'] ?? json['nomor_tiket'] ?? '-',
      customerName: json['customer_name'] ?? json['nama_pelanggan'] ?? json['nama_pelapor'] ?? json['nama'] ?? 'Unknown',
      address: json['address'] ?? json['alamat'] ?? json['alamat_detail'] ?? '-',
      phone: json['phone'] ?? json['no_telepon'] ?? json['no_hp'] ?? '-',
      issueDetail: json['issue_detail'] ?? json['detail_masalah'] ?? json['isi_laporan'] ?? '-',
      location: LatLng(
        double.tryParse(json['latitude']?.toString() ?? '0') ?? 0,
        double.tryParse(json['longitude']?.toString() ?? '0') ?? 0,
      ),
      status: status,
      evidencePhoto: json['foto_bukti'],
    );
  }

  String get statusLabel {
    switch (status) {
      case TicketStatus.verifikasi:
        return 'Terverifikasi';
      case TicketStatus.sedangDikerjakan:
        return 'Sedang Dikerjakan';
      case TicketStatus.selesai:
        return 'Selesai';
    }
  }
}
