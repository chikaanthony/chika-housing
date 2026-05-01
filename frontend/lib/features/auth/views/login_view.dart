import 'package:flutter/material.dart';

class LoginView extends StatefulWidget {
  const LoginView({super.key});

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  String _selectedRole = 'Tenant';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        title: Text("Celebrity Housing", style: TextStyle(color: Colors.blue[900], fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Create your account", style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.black87)),
            const SizedBox(height: 8),
            Text("Join Nigeria's most trusted housing network.", style: TextStyle(color: Colors.grey[600])),
            const SizedBox(height: 32),

            // Role Selection (Upwork Style)
            Row(
              children: [
                _roleCard("Tenant", Icons.person_search),
                const SizedBox(width: 16),
                _roleCard("Landlord", Icons.home_work),
              ],
            ),
            const SizedBox(height: 32),

            TextFormField(
              controller: _emailController,
              decoration: InputDecoration(
                labelText: "Work Email",
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _passwordController,
              obscureText: true,
              decoration: InputDecoration(
                labelText: "Password (8 or more characters)",
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(height: 32),

            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue[800],
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                ),
                onPressed: () {
                  // TODO: implement registration logic
                },
                child: const Text("Create my account", style: TextStyle(color: Colors.white, fontSize: 16)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _roleCard(String role, IconData icon) {
    bool isSelected = _selectedRole == role;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedRole = role),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: Border.all(color: isSelected ? Colors.blue[800]! : Colors.grey[300]!, width: 2),
            borderRadius: BorderRadius.circular(12),
            color: isSelected ? Colors.blue[50] : Colors.white,
          ),
          child: Column(
            children: [
              Icon(icon, color: isSelected ? Colors.blue[800] : Colors.grey),
              const SizedBox(height: 8),
              Text(role, style: TextStyle(fontWeight: FontWeight.bold, color: isSelected ? Colors.blue[800] : Colors.grey)),
            ],
          ),
        ),
      ),
    );
  }
}