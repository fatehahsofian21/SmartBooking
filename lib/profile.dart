// profile.dart

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// --- Brand Guideline Colors (Re-defined for standalone page) ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5); 

// =========================================================
// ProfileScreen
// =========================================================

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  // Initial states will be set by fetched data
  String _userName = 'Loading...';
  String _userDepartment = 'Loading...';
  String _userEmail = 'Loading...';
  String? _userPhoneNumber; 

  final _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _departmentController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _fetchUserData();
  }

  /// Helper function to convert an email address (e.g., john.doe@example.com) 
  /// into a display name (e.g., John Doe).
  String _displayNameFromEmail(String email) {
    if (email.isEmpty || !email.contains('@')) {
      return 'User';
    }

    // 1. Get the part before '@'
    String localPart = email.split('@')[0];

    // 2. Replace common separators (., _, -) with a space
    String spacedString = localPart.replaceAll(RegExp(r'[._-]'), ' ');

    // 3. Split by space, capitalize each word, and rejoin
    String displayName = spacedString.split(' ')
        .map((word) {
          if (word.isEmpty) return '';
          // Ensure the first letter of the word is capitalized
          return word.isNotEmpty ? word[0].toUpperCase() + word.substring(1).toLowerCase() : '';
        })
        .where((word) => word.isNotEmpty) // Remove empty strings from mapping
        .join(' ');
        
    // Fallback if derivation results in an empty string
    if (displayName.isEmpty) {
      return localPart.toUpperCase();
    }

    return displayName;
  }

  // Logic for fetching read-only data (Perkeso/Auth) and the editable phone number (Firestore)
  void _fetchUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() {
        _isLoading = false;
        _userName = 'Error: Not Logged In';
      });
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final userDoc = await FirebaseFirestore.instance.collection('user').doc(user.uid).get();
      final data = userDoc.data();

      // **IMPORTANT: Set non-editable fields here, likely from your integrated database logic**
      final fetchedEmail = user.email ?? 'N/A'; // Email comes from Firebase Auth
      final String derivedName = _displayNameFromEmail(fetchedEmail);

      // Use name from Firestore if available, otherwise derive from email (replacing the hardcoded name)
      final fetchedName = data?['name'] ?? derivedName; 
      
      final fetchedDept = data?['department'] ?? 'Bahagian Strategi dan Transformasi & ICT';

      // Fetch the phone number ONLY from the Firestore document tied to the user.uid
      setState(() {
        _userName = fetchedName;
        _userDepartment = fetchedDept;
        _userEmail = fetchedEmail;
        _userPhoneNumber = data?['phoneNumber']; 
      });

      // Update controllers for display
      _nameController.text = _userName;
      _departmentController.text = _userDepartment;
      _emailController.text = _userEmail;
      // If phoneNumber is null (first login), the field is empty, ready for update
      _phoneController.text = _userPhoneNumber ?? ''; 

    } catch (e) {
      print('Error fetching user data: $e');
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to load profile data.')),
      );
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  // Logic for updating the phone number field in Firestore
  void _updateProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    // Check if user is logged in AND form is valid
    if (user == null || !_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final newPhoneNumber = _phoneController.text.trim();
    
    try {
      // Update the 'phoneNumber' field in the user's document using their UID
      // This links the phone number to the logged-in user (email via Auth)
      await FirebaseFirestore.instance.collection('user').doc(user.uid).set({
        'phoneNumber': newPhoneNumber,
        // Using .set with SetOptions(merge: true) is safer than .update
      }, SetOptions(merge: true));

      // Update local state on success
      setState(() {
        _userPhoneNumber = newPhoneNumber;
      });

      // Show success message
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Phone number updated successfully!'),
          backgroundColor: Colors.green,
        ),
      );

    } catch (e) {
      print('Error updating phone number: $e');
      // Show error message
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to update phone number. Check console for details.'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  // Helper Widget for information rows (UNCHANGED)
  Widget _buildInfoField({
    required TextEditingController controller,
    required String label,
    required bool isEditable,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: TextFormField(
        controller: controller,
        readOnly: !isEditable, 
        keyboardType: keyboardType,
        validator: validator,
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: isEditable ? const Icon(Icons.edit, color: kPrimaryColor) : null,
          border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
          enabledBorder: OutlineInputBorder(
            borderRadius: const BorderRadius.all(Radius.circular(10)),
            borderSide: BorderSide(color: isEditable ? kPrimaryColor : Colors.grey.shade300, width: 1),
          ),
          filled: !isEditable,
          fillColor: isEditable ? Colors.white : Colors.grey.shade100,
        ),
        style: TextStyle(color: isEditable ? Colors.black87 : Colors.grey.shade700, fontWeight: FontWeight.w500),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        title: const Text('My Profile', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: kPrimaryColor,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: kPrimaryColor))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  // Profile Header Area (Similar to Dashboard)
                  Center(
                    child: Column(
                      children: [
                        const CircleAvatar(
                          radius: 50,
                          backgroundColor: Colors.white,
                          backgroundImage: AssetImage('assets/profile.png'), 
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _userName, 
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black87),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _userDepartment, 
                          style: TextStyle(fontSize: 16, color: Colors.grey[700]),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 30),
                      ],
                    ),
                  ),

                  // Profile Form
                  Form(
                    key: _formKey,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(15),
                        boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.2), blurRadius: 10, offset: const Offset(0, 4))],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Personal Information',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kPrimaryColor),
                          ),
                          const Divider(height: 25),

                          // Name (Read-only)
                          _buildInfoField(
                            controller: _nameController,
                            label: 'Name',
                            isEditable: false,
                          ),

                          // Department (Read-only)
                          _buildInfoField(
                            controller: _departmentController,
                            label: 'Department',
                            isEditable: false,
                          ),

                          // Email (Read-only)
                          _buildInfoField(
                            controller: _emailController,
                            label: 'Email',
                            isEditable: false,
                            keyboardType: TextInputType.emailAddress,
                          ),

                          // Phone Number (Editable and saved to Firebase)
                          _buildInfoField(
                            controller: _phoneController,
                            label: 'Phone Number',
                            isEditable: true,
                            keyboardType: TextInputType.phone,
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Please enter your phone number.';
                              }
                              // Simple check for phone number format (optional)
                              if (!RegExp(r'^[0-9+ ]+$').hasMatch(value)) {
                                return 'Enter a valid phone number.';
                              }
                              return null;
                            },
                          ),
                          
                          const SizedBox(height: 20),

                          // Update Button
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _isLoading ? null : _updateProfile,
                              icon: _isLoading 
                                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
                                  : const Icon(Icons.save, color: Colors.white),
                              label: Text(
                                _isLoading ? 'Saving...' : 'Update Phone Number',
                                style: const TextStyle(fontSize: 16, color: Colors.white),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: kPrimaryColor,
                                padding: const EdgeInsets.symmetric(vertical: 15),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}