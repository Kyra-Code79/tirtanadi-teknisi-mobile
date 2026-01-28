import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user.dart';
import '../models/ticket.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  static const String baseUrl = 'https://magang.fauziahnovia.com/api';
  User? _currentUser;
  User? get currentUser => _currentUser;

  // Helper to get headers
  Future<Map<String, String>> _getHeaders() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('user_id') ?? '';
    return {
      'Accept': 'application/json',
      'X-User-ID': userId,
    };
  }

  Future<bool> login(String username, String password) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/login'),
        body: {
          'username': username,
          'password': password,
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        // Assuming the API returns the user object directly or inside 'data'
        // Adjust based on actual response: { "user": {...}, "token": "..." } or just User JSON
        // Based on "X-User-ID - ID USer Login (Contoh 3)", we need to save the ID.
        
        final userData = data['data'] ?? data; // Fallback
        _currentUser = User.fromJson(userData);
        
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_id', _currentUser!.id.toString());
        await prefs.setString('user_name', _currentUser!.name);
        await prefs.setString('user_username', _currentUser!.username);
        await prefs.setString('user_email', _currentUser!.email);
        if (_currentUser!.office != null) {
            await prefs.setString('user_office', _currentUser!.office!);
        }
        
        return true;
      }
      return false;
    } catch (e) {
      print('Login Error: $e');
      return false;
    }
  }

  Future<void> logout() async {
    try {
        await http.get(Uri.parse('$baseUrl/auth/logout'), headers: await _getHeaders());
    } catch (e) {
        print('Logout error: $e');
    } finally {
        _currentUser = null;
        final prefs = await SharedPreferences.getInstance();
        await prefs.clear();
    }
  }

  Future<List<Ticket>> getTickets() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/teknisi/tickets'),
        headers: await _getHeaders(),
      );

      if (response.statusCode == 200) {
        print('API RAW RESPONSE (Tickets): ${response.body}');
        final data = jsonDecode(response.body);
        final List<dynamic> ticketList = data['data'] ?? [];
        print('Ticket List Length: ${ticketList.length}');
        return ticketList.map((json) {
           print('Processing ticket JSON: $json'); 
           return Ticket.fromJson(json);
        }).toList();
      } else {
        print('API Error: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      print('Get Tickets Error: $e');
    }
    return [];
  }

  // Dashboard usually returns summary + list, but user requested specific "Dashboard" endpoint
  // "Di Dashboard, Navbar Atas, Nama Teknisi, Hero nya, Leaflet Js, Dibawah leaflet, Ada Top 3 Terbaru"
  // If the Dashboard API returns Top 3, we use that. 
  Future<Map<String, dynamic>> getDashboardData() async {
      try {
          final response = await http.get(
              Uri.parse('$baseUrl/teknisi/dashboard'),
              headers: await _getHeaders(),
          );
          
          if (response.statusCode == 200) {
              return jsonDecode(response.body);
          }
      } catch (e) {
          print('Dashboard Error: $e');
      }
      return {};
  }

  Future<List<Ticket>> getTop3Tickets() async {
    // If dashboard API provides it, extract from there, otherwise fetch all and take 3
    final dashboardData = await getDashboardData();
    if (dashboardData.containsKey('latest_tickets')) { // Assuming key
         final List<dynamic> list = dashboardData['latest_tickets'];
         return list.map((json) => Ticket.fromJson(json)).toList();
    }
    
    // Fallback: Fetch all tickets
    final all = await getTickets();
    return all.take(3).toList();
  }

  Future<User?> getProfile() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/teknisi/profile'),
        headers: await _getHeaders(),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final userData = data['data'];
        final user = User.fromJson(userData);
        _currentUser = user; // Update cache
        return user;
      } else {
        print('Get Profile Error: ${response.statusCode}');
      }
    } catch (e) {
      print('Profile Error: $e');
    }
    return _currentUser;
  }

  Future<User?> updateProfile(String name, String username, String? password) async {
    try {
      final body = {
        'nama_lengkap': name,
        'username': username,
      };
      if (password != null && password.isNotEmpty) {
        body['password'] = password;
      }

      final response = await http.post(
        Uri.parse('$baseUrl/teknisi/update_profile'),
        headers: await _getHeaders(),
        body: body,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final userData = data['data'];
        
        // Update local session if needed
        final user = User.fromJson(userData);
        _currentUser = user; // Update singleton cache
        
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_name', user.name); 
        await prefs.setString('user_username', user.username); 
        // Note: we might need to store username too if we used it, but currently we store user_name (display name)
        
        return user;
      } else {
        print('Update Profile Error: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      print('Update Profile Exception: $e');
    }
    return null;
  }

  Future<bool> startWork(String ticketId) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/teknisi/start-work/$ticketId'),
        headers: await _getHeaders(),
      );
      return response.statusCode == 200;
    } catch (e) {
      print('Start Work Error: $e');
      return false;
    }
  }

  Future<bool> completeWork(String ticketId, File photo, String description) async {
    try {
      final headers = await _getHeaders();
      var request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/teknisi/complete-work/$ticketId'),
      );
      
      request.headers.addAll(headers);
      request.fields['keterangan'] = description;
      request.files.add(await http.MultipartFile.fromPath('foto', photo.path));

      final response = await request.send();
      return response.statusCode == 200;
    } catch (e) {
      print('Complete Work Error: $e');
      return false;
    }
  }
  
  Future<void> loadSession() async {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getString('user_id');
      if (id != null) {
          _currentUser = User(
              id: id, 
              name: prefs.getString('user_name') ?? 'Teknisi',
              username: prefs.getString('user_username') ?? '', // We need to save this too
              email: prefs.getString('user_email') ?? '',
              role: 'teknisi',
              office: prefs.getString('user_office'),
          );
      }
  }
}

