import 'package:flutter/material.dart';
import '../services/api_service.dart';
import 'login_screen.dart';
import '../models/user.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _isLoading = true;
  User? _user;
  bool _isEditing = false;
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _usernameController;
  late TextEditingController _passwordController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _usernameController = TextEditingController();
    _passwordController = TextEditingController();
    _loadProfile();
  }
  
  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    setState(() => _isLoading = true);
    final user = await ApiService().getProfile();
    if (mounted) {
      setState(() {
        _user = user;
        _isLoading = false;
        if (user != null) {
            _nameController.text = user.name;
            _usernameController.text = user.username;
        }
      });
    }
  }

  Future<void> _updateProfile() async {
      if (!_formKey.currentState!.validate()) return;
      
      setState(() => _isLoading = true);
      
      final updatedUser = await ApiService().updateProfile(
          _nameController.text, 
          _usernameController.text, 
          _passwordController.text.isEmpty ? null : _passwordController.text
      );
      
      if (mounted) {
          setState(() {
              _isLoading = false;
              _isEditing = false;
              _passwordController.clear(); 
              if (updatedUser != null) {
                  _user = updatedUser;
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Profil berhasil diperbarui')),
                  );
              } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Gagal memperbarui profil')),
                  );
              }
          });
      }
  }

  Future<void> _logout() async {
    await ApiService().logout();
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profil Teknisi'),
        actions: [
          if (!_isEditing)
              IconButton(
                icon: const Icon(Icons.edit),
                onPressed: () {
                    setState(() {
                        _isEditing = true;
                    });
                },
              ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              const CircleAvatar(
                radius: 50,
                backgroundColor: Colors.blue,
                child: Icon(Icons.person, size: 50, color: Colors.white),
              ),
              const SizedBox(height: 24),
              
              TextFormField(
                  controller: _nameController,
                  enabled: _isEditing,
                  decoration: const InputDecoration(
                      labelText: 'Nama Lengkap',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.badge),
                  ),
                  validator: (val) => val == null || val.isEmpty ? 'Nama wajib diisi' : null,
              ),
              const SizedBox(height: 16),
              
              TextFormField(
                  controller: _usernameController,
                  enabled: _isEditing,
                  decoration: const InputDecoration(
                      labelText: 'Username',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.person),
                  ),
                  validator: (val) => val == null || val.length < 3 ? 'Username min 3 karakter' : null,
              ),
              const SizedBox(height: 16),
              
              if (_isEditing)
                  TextFormField(
                      controller: _passwordController,
                      obscureText: true,
                      decoration: const InputDecoration(
                          labelText: 'Password Baru (Opsional)',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.lock),
                          helperText: 'Kosongkan jika tidak ingin mengganti',
                      ),
                      validator: (val) => (val != null && val.isNotEmpty && val.length < 6) ? 'Password min 6 karakter' : null,
                  ),
              
              if (_isEditing) const SizedBox(height: 24),
              
              if (_isEditing)
                  Row(
                      children: [
                          Expanded(
                              child: OutlinedButton(
                                  onPressed: () {
                                      setState(() {
                                          _isEditing = false;
                                          // Reset fields
                                          if (_user != null) {
                                              _nameController.text = _user!.name;
                                              _usernameController.text = _user!.username;
                                          }
                                      });
                                  },
                                  child: const Text('Batal'),
                              ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                              child: ElevatedButton(
                                  onPressed: _updateProfile,
                                  child: const Text('Simpan'),
                              ),
                          ),
                      ],
                  ),

              const SizedBox(height: 32),
              if (!_isEditing) ...[
                  _buildInfoCard('ID Pengguna', _user?.id ?? '-'),
                  _buildInfoCard('Role', _user?.role ?? '-'),
                  _buildInfoCard('Kantor', _user?.office ?? 'Tidak Tersedia'),
              ]
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoCard(String title, String value) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: ListTile(
        title: Text(title, style: const TextStyle(color: Colors.grey)),
        subtitle: Text(value, style: const TextStyle(fontSize: 18)),
      ),
    );
  }
}
