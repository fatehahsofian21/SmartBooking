// profile.dart

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart'; // For Gallery/Camera
import 'package:file_picker/file_picker.dart'; // For File (PDF/DOC)
import 'dart:convert'; // For base64 encoding/decoding
import 'dart:typed_data'; // For Uint8List
import 'package:intl/intl.dart'; // For date formatting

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
  String? _userLicenseBase64; 
  DateTime? _licenseExpiryDate; // Expiry date state
  String? _licenseFileName; // To show file name if not image

  // --- ADDED FIELDS ---
  String? _noStaff;
  String? _jawatan;

  // State for Driver Role and Rating
  String? _userRole; 
  double _driverAverageRating = 5.0; // Defaults to 5.0 as requested
  int _totalReviews = 0; 

  final _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _departmentController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _licenseExpiryController = TextEditingController(); 

  // --- ADDED CONTROLLERS ---
  final TextEditingController _noStaffController = TextEditingController();
  final TextEditingController _jawatanController = TextEditingController();
  
  bool _isLoading = false;
  final ImagePicker _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _fetchUserData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _departmentController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _licenseExpiryController.dispose();
    // --- DISPOSE ADDED CONTROLLERS ---
    _noStaffController.dispose();
    _jawatanController.dispose();
    super.dispose();
  }

  String _displayNameFromEmail(String email) {
    if (email.isEmpty || !email.contains('@')) {
      return 'User';
    }

    String localPart = email.split('@')[0];
    String spacedString = localPart.replaceAll(RegExp(r'[._-]'), ' ');

    String displayName = spacedString.split(' ')
        .map((word) {
          if (word.isEmpty) return '';
          return word.isNotEmpty ? word[0].toUpperCase() + word.substring(1).toLowerCase() : '';
        })
        .where((word) => word.isNotEmpty) 
        .join(' ');
        
    if (displayName.isEmpty) {
      return localPart.toUpperCase();
    }

    return displayName;
  }

  // ⭐️ NEW FUNCTION: Fetch and Calculate Driver Rating ⭐️
  Future<void> _fetchDriverRating() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _userRole != 'driver') {
      return; // Only fetch rating for drivers
    }

    try {
      // 1. Query the feedback_complaint collection for the current driver's ID
      final snapshot = await FirebaseFirestore.instance
          .collection('feedback_complaint')
          .where('driverId', isEqualTo: user.uid)
          .get();

      double totalRating = 0;
      int count = 0;

      // 2. Aggregate the ratings
      for (var doc in snapshot.docs) {
        final feedbackData = doc.data()['feedback'] as Map<String, dynamic>?;
        
        if (feedbackData != null) {
          final rating = (feedbackData['rating'] is num) ? feedbackData['rating'].toDouble() : null;
          
          if (rating != null && rating >= 1.0 && rating <= 5.0) {
            totalRating += rating;
            count++;
          }
        }
      }

      double newAverage = 5.0; // Defaults to 5.0
      if (count > 0) {
        newAverage = totalRating / count;
      }
      
      // 3. Update the Firestore user document with the new aggregate data
      await FirebaseFirestore.instance.collection('user').doc(user.uid).set(
        {
          'averageRating': newAverage,
          'totalReviews': count,
        },
        SetOptions(merge: true)
      );

      // 4. Update the local state
      if (mounted) {
        setState(() {
          _driverAverageRating = newAverage;
          _totalReviews = count;
        });
      }

    } catch (e) {
      print('Error fetching driver rating: $e');
      // If error occurs, keep the default 5.0 rating (or previously fetched rating)
    }
  }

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

      final fetchedEmail = user.email ?? 'N/A';
      final String derivedName = _displayNameFromEmail(fetchedEmail);
      final fetchedName = data?['name'] ?? derivedName; 
      
      // UPDATED: fetch using 'departmentName', 'noStaff', and 'jawatan' from Firestore
      final fetchedDept = data?['departmentName'] ?? 'N/A';
      final fetchedNoStaff = data?['noStaff'] ?? 'N/A';
      final fetchedJawatan = data?['jawatan'] ?? 'N/A';
      
      // Fetch user role
      final fetchedRole = data?['role']; 

      // Fetch license data
      final Timestamp? expiryTimestamp = data?['licenseExpiryDate'];
      final DateTime? fetchedExpiryDate = expiryTimestamp?.toDate();
      final String? fetchedLicenseName = data?['licenseFileName'];

      // Fetch driver rating data from user document (will be overwritten if _fetchDriverRating runs)
      final double fetchedAverageRating = (data?['averageRating'] is num) 
          ? data!['averageRating'].toDouble() 
          : 5.0; // Default to 5.0 locally if not found
      final int fetchedTotalReviews = (data?['totalReviews'] is num) 
          ? data!['totalReviews'].toInt() 
          : 0;


      setState(() {
        _userName = fetchedName;
        _userDepartment = fetchedDept;
        _noStaff = fetchedNoStaff;
        _jawatan = fetchedJawatan;
        _userEmail = fetchedEmail;
        _userPhoneNumber = data?['phoneNumber']; 
        _userLicenseBase64 = data?['licenseImageBase64']; 
        _licenseExpiryDate = fetchedExpiryDate; 
        _licenseFileName = fetchedLicenseName;
        // NEW STATE UPDATES
        _userRole = fetchedRole; 
        _driverAverageRating = fetchedAverageRating;
        _totalReviews = fetchedTotalReviews;
      });

      // Update controllers for display
      _nameController.text = _userName;
      _departmentController.text = _userDepartment;
      _noStaffController.text = _noStaff ?? '';
      _jawatanController.text = _jawatan ?? '';
      _emailController.text = _userEmail;
      _phoneController.text = _userPhoneNumber ?? ''; 
      
      // Update Expiry Date Controller
      if (_licenseExpiryDate != null) {
        _licenseExpiryController.text = DateFormat('dd MMM yyyy').format(_licenseExpiryDate!);
      }
      
      // Fetch the current calculated rating only if the user is a driver 
      if (_userRole == 'driver') {
        await _fetchDriverRating();
      }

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

  /// Function to pick an image/file and encode it to Base64
  Future<void> _handleFileSelection(ImageSource? imageSource, {bool isFilePicker = false}) async {
    if (_isLoading) return; 

    setState(() { _isLoading = true; });
    XFile? pickedImage;
    PlatformFile? pickedFile;
    Uint8List? fileBytes;
    String fileName = 'License Document';

    try {
      if (imageSource != null) {
        // Image Picker (Camera or Gallery)
        pickedImage = await _imagePicker.pickImage(source: imageSource, imageQuality: 50);
        if (pickedImage != null) {
          fileBytes = await pickedImage.readAsBytes();
          fileName = pickedImage.name;
        }
      } else if (isFilePicker) {
        // File Picker (PDF, DOC, etc.)
        FilePickerResult? result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf', 'doc', 'docx'],
        );

        if (result != null && result.files.single.bytes != null) {
          pickedFile = result.files.single;
          fileBytes = pickedFile.bytes;
          fileName = pickedFile.name;
        }
      }

      if (fileBytes != null) {
        // Base64 encode the bytes into a string
        final String base64Data = base64Encode(fileBytes);
        
        setState(() {
          _userLicenseBase64 = base64Data;
          _licenseFileName = fileName;
        });

        // ignore: use_build_context_synchronously
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$fileName selected. Press "Update Profile" to save.')),
        );
      }
    } catch (e) {
      print('Error picking/encoding file: $e');
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to process file.')),
      );
    } finally {
      setState(() { _isLoading = false; });
    }
  }

  /// Shows dialog for selecting the license source
  void _showSourceSelectionDialog() {
    showModalBottomSheet(
      context: context,
      builder: (BuildContext bc) {
        return SafeArea(
          child: Wrap(
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text('Gallery (Image)'),
                onTap: () {
                  Navigator.of(context).pop();
                  _handleFileSelection(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: const Text('Camera (Image)'),
                onTap: () {
                  Navigator.of(context).pop();
                  _handleFileSelection(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.insert_drive_file),
                title: const Text('File (PDF/DOC/Image)'),
                onTap: () {
                  Navigator.of(context).pop();
                  _handleFileSelection(null, isFilePicker: true);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  // UPDATED: Function to display enlarged image view using Dialog with fixed header and height
  void _showImageEnlarged(Uint8List imageBytes, String title) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          insetPadding: const EdgeInsets.all(20),
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.75, 
              maxWidth: MediaQuery.of(context).size.width * 0.9,
            ),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), // Padding adjusted for header
            child: Column(
              mainAxisSize: MainAxisSize.min, 
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header (Title and Close Button) - Using Row/Spacer for proper alignment
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Title
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12.0), // Adds vertical padding around the title
                        child: Text(
                          title,
                          style: const TextStyle(color: Colors.black87, fontSize: 16, fontWeight: FontWeight.bold),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    // Close Button
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.black, size: 24),
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Close',
                    ),
                  ],
                ),
                const Divider(height: 1, thickness: 1), // Separator line for a cleaner look
                const SizedBox(height: 16),
                
                // Image/InteractiveViewer (takes remaining space)
                Flexible( 
                  child: Center(
                    child: InteractiveViewer(
                      panEnabled: true,
                      boundaryMargin: const EdgeInsets.all(20),
                      minScale: 0.5,
                      maxScale: 4,
                      child: Image.memory(
                        imageBytes,
                        fit: BoxFit.contain,
                        width: double.infinity, 
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }


  // NEW: Function to display non-image file info
  void _showFileView(String fileName) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('File Information'),
        content: Text('File Name: $fileName\n\nThis is a non-image file type. The file is saved as a base64 string. Viewing the content would require a dedicated viewer for the specific format (e.g., PDF viewer).'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close', style: TextStyle(color: kPrimaryColor)),
          ),
        ],
      ),
    );
  }

  // NEW: Function to delete the license image/file
  void _deleteLicenseImage() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _userLicenseBase64 == null) return;

    // Show confirmation dialog
    bool confirm = await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm Deletion'),
        content: const Text('Are you sure you want to delete the uploaded license file? This action will remove it permanently from your profile.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel', style: TextStyle(color: kPrimaryColor)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    ) ?? false;

    if (!confirm) return;

    setState(() { _isLoading = true; });

    try {
      // Delete fields from Firestore
      await FirebaseFirestore.instance.collection('user').doc(user.uid).update({
        'licenseImageBase64': FieldValue.delete(),
        'licenseFileName': FieldValue.delete(),
        'licenseExpiryDate': FieldValue.delete(), // Also delete the expiry date
      });

      // Clear local state
      setState(() {
        _userLicenseBase64 = null;
        _licenseFileName = null;
        _licenseExpiryDate = null;
        _licenseExpiryController.text = ''; // Clear controller too
      });

      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('License file deleted successfully.'), 
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      print('Error deleting license file: $e');
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to delete license file.'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() { _isLoading = false; });
    }
  }


  // FIX APPLIED HERE: Logic for updating the profile fields in Firestore is modified.
  // License/Expiry date is only required and saved if a license file is attached.
  void _updateProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    // Check if user is logged in AND phone number is valid
    if (user == null || !_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final newPhoneNumber = _phoneController.text.trim();
    
    try {
      // 1. Base update data: Phone Number (guaranteed valid by formKey)
      Map<String, dynamic> updateData = {
        'phoneNumber': newPhoneNumber,
      };

      // 2. Conditional License Update Logic:
      bool licenseAttached = _userLicenseBase64 != null;
      
      if (licenseAttached) {
        // If a file is attached (new or existing), a valid expiry date is mandatory.
        if (_licenseExpiryDate == null) {
            if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('A license file is attached. Please select the expiry date to save the license.'),
                        backgroundColor: Colors.red,
                    ),
                );
            }
            if (mounted) setState(() { _isLoading = false; });
            return;
        }

        // Check if the expiry date is in the past (before today's startOfDay)
        if (_licenseExpiryDate!.isBefore(DateTime.now().startOfDay)) {
            if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('License date is expired. Cannot save license data.'),
                        backgroundColor: Colors.red,
                    ),
                );
            }
            if (mounted) setState(() { _isLoading = false; });
            return; 
        }

        // Both file and valid date are present: Save all license fields.
        updateData['licenseImageBase64'] = _userLicenseBase64;
        updateData['licenseFileName'] = _licenseFileName;
        updateData['licenseExpiryDate'] = Timestamp.fromDate(_licenseExpiryDate!);

      }
      // If licenseAttached is false, only 'phoneNumber' is in updateData, 
      // which allows saving the phone number only.
      
      // Save data to Firestore (SetOptions(merge: true) is key)
      await FirebaseFirestore.instance.collection('user').doc(user.uid).set(
        updateData, 
        SetOptions(merge: true)
      );
      
      // RE-FETCH RATING: Since an update occurred, ensure the rating calculation is run again for local state consistency.
      if (_userRole == 'driver') {
        await _fetchDriverRating(); 
      }

      // Show success message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('Profile updated successfully!'), 
                backgroundColor: Colors.green,
            ),
        );
      }

    } catch (e) {
      print('Error updating profile: $e');
      // Show error message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('Failed to update profile. Check console for details.'),
                backgroundColor: Colors.red,
            ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }
  
  // Helper Widget for information rows (UNCHANGED)
  Widget _buildInfoField({
    required TextEditingController controller,
    required String label,
    required bool isEditable,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
    void Function()? onTap, 
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: TextFormField(
        controller: controller,
        readOnly: !isEditable || onTap != null,
        keyboardType: keyboardType,
        validator: validator,
        onTap: onTap, 
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: isEditable 
              ? (onTap != null ? const Icon(Icons.calendar_today, color: kPrimaryColor) : const Icon(Icons.edit, color: kPrimaryColor)) 
              : null,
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

  /// Date Picker Logic for Expiry Date
  Future<void> _selectExpiryDate(BuildContext context) async {
    final DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: _licenseExpiryDate ?? DateTime.now().add(const Duration(days: 365)),
      // Allows selecting past dates
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 20)), 
      lastDate: DateTime.now().add(const Duration(days: 365 * 10)), 
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(
              primary: kPrimaryColor,
              onPrimary: Colors.white,
              onSurface: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );

    if (pickedDate != null) {
      setState(() {
        _licenseExpiryDate = pickedDate;
        _licenseExpiryController.text = DateFormat('dd MMM yyyy').format(pickedDate);
      });
    }
  }


  /// Widget to display and manage the license image/file
  Widget _buildLicenseUploadField() {
    bool isImage = (_licenseFileName ?? '').toLowerCase().endsWith('.jpg') || 
                   (_licenseFileName ?? '').toLowerCase().endsWith('.jpeg') || 
                   (_licenseFileName ?? '').toLowerCase().endsWith('.png');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'License/File Upload',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kPrimaryColor),
        ),
        const Divider(height: 25),
        
        // Display Image/File Placeholder (with GestureDetector and Delete Button)
        Center(
          child: Stack(
            alignment: Alignment.topRight,
            children: [
              GestureDetector( // <--- Added GestureDetector for click-to-view
                onTap: _userLicenseBase64 != null
                    ? () {
                        if (isImage) {
                          try {
                            final bytes = base64Decode(_userLicenseBase64!);
                            _showImageEnlarged(bytes, _licenseFileName ?? 'License Image');
                          } catch (e) {
                            print('Error decoding image for view: $e');
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Failed to view image.')),
                            );
                          }
                        } else if (_userLicenseBase64 != null) {
                          _showFileView(_licenseFileName ?? 'License Document');
                        }
                      }
                    : null,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 15),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  width: double.infinity,
                  height: 150,
                  child: _userLicenseBase64 != null
                      ? (isImage
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.memory(
                                base64Decode(_userLicenseBase64!),
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) => 
                                    const Center(child: Text('Image Load Error')),
                              ),
                            )
                          : Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.insert_drive_file, size: 40, color: kPrimaryColor),
                                  const SizedBox(height: 8),
                                  Text(
                                    _licenseFileName ?? 'Document Uploaded',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold),
                                  ),
                                  const Text('File saved as Base64 string.'),
                                  const Text('Tap to view file info.', style: TextStyle(fontSize: 12, color: Colors.grey)), // Added hint
                                ],
                              ),
                            )
                        )
                      : Center(
                          child: Text(
                            'No License File Uploaded (Optional)', // Added optional hint
                            style: TextStyle(color: Colors.grey.shade500),
                          ),
                        ),
                ),
              ),
              // Delete Button (appears only if a license is uploaded)
              if (_userLicenseBase64 != null)
                Positioned(
                  top: 5,
                  right: 5,
                  child: IconButton(
                    icon: const Icon(Icons.delete_forever, color: Colors.red, size: 30),
                    onPressed: _isLoading ? null : _deleteLicenseImage, // Call the delete function
                    tooltip: 'Delete License File',
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withOpacity(0.8),
                      shape: const CircleBorder(),
                    )
                  ),
                ),
            ],
          ),
        ),

        // Upload Button
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _isLoading ? null : _showSourceSelectionDialog,
            icon: const Icon(Icons.upload_file),
            label: Text(
              _userLicenseBase64 == null ? 'Upload License File' : 'Change License File',
              style: const TextStyle(fontSize: 16),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: kPrimaryColor,
              side: const BorderSide(color: kPrimaryColor),
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  // ⭐️ MODIFIED: Widget to display the Driver's Accumulated Rating (Stars + Numeric) ⭐️
  Widget _buildDriverRating() {
    // Only show this section if the user role is 'driver'
    if (_userRole != 'driver') {
      return const SizedBox.shrink();
    }
    
    // Function to build the row of stars
    Widget buildStarRating() {
      final int maxStars = 5;
      final double rating = _driverAverageRating;
      final List<Widget> stars = [];
      
      // Calculate full stars
      int fullStars = rating.floor();
      // Check for half star (if decimal is 0.25 to 0.74, show half star)
      bool hasHalfStar = (rating - fullStars) >= 0.25 && (rating - fullStars) < 0.75;
      // Calculate empty stars
      int emptyStars = maxStars - fullStars - (hasHalfStar ? 1 : 0);
      
      // Add full stars
      for (int i = 0; i < fullStars; i++) {
        stars.add(const Icon(Icons.star, color: Colors.amber, size: 30));
      }
      // Add half star
      if (hasHalfStar) {
        stars.add(const Icon(Icons.star_half, color: Colors.amber, size: 30));
      }
      // Add empty stars
      for (int i = 0; i < emptyStars; i++) {
        stars.add(Icon(Icons.star_border, color: Colors.amber.shade200, size: 30));
      }

      return Row(mainAxisAlignment: MainAxisAlignment.center, children: stars);
    }

    return Padding( 
      padding: const EdgeInsets.only(bottom: 20.0), 
      child: Center(
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                buildStarRating(),
                const SizedBox(width: 8),
                // ⭐️ FIX APPLIED HERE: Display numeric rating (e.g., (5.0)) ⭐️
                Text(
                  '(${_driverAverageRating.toStringAsFixed(1)})',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    // Determine the name to display in the header
    String headerDisplayName;
    if (_userName == 'Loading...') {
      // If loading, show the generic 'User' or 'Driver' depending on fetched role/state
      headerDisplayName = (_userRole != null) 
          ? _userRole!.substring(0, 1).toUpperCase() + _userRole!.substring(1) // Capitalize role
          : 'User'; // Fallback
    } else {
      // If name is fetched, just show the name.
      headerDisplayName = _userName;
    }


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
                  // Profile Header Area (UPDATED: Name only)
                  Center(
                    child: Column(
                      children: [
                        const CircleAvatar(
                          radius: 50,
                          backgroundColor: Colors.white,
                          backgroundImage: AssetImage('assets/profile.png'), // <<< PROFILE IMAGE
                        ),
                        const SizedBox(height: 5), // REDUCED SPACE
                        Text(
                          // Display Name only (no role in parentheses)
                          headerDisplayName,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black87),
                        ),
                        const SizedBox(height: 5), // REDUCED SPACE (Spacing before the rating)
                      ],
                    ),
                  ),
                  // END Profile Header Area
                  
                  // Driver Rating Widget (Now just stars)
                  _buildDriverRating(), // This widget itself has a bottom padding of 20.0

                  // Profile Form
                  Form(
                    key: _formKey,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(15),
                        // FIX: Corrected typo from boxBoxShadow to boxShadow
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

                          // ADDED: Staff No (Read-only as it is administrative)
                          _buildInfoField(controller: _noStaffController, label: 'Staff No.', isEditable: false),

                          // ADDED: Position / Jawatan (Read-only as it is administrative)
                          _buildInfoField(controller: _jawatanController, label: 'Position (Jawatan)', isEditable: false),

                          // Department (Read-only)
                          _buildInfoField(controller: _departmentController, label: 'Department', isEditable: false),

                          // Email (Read-only)
                          _buildInfoField(controller: _emailController, label: 'Email', isEditable: false, keyboardType: TextInputType.emailAddress),

                          // Phone Number (Editable)
                          _buildInfoField(
                            controller: _phoneController,
                            label: 'Phone Number ',
                            isEditable: true,
                            keyboardType: TextInputType.phone,
                            validator: (value) => (value == null || value.isEmpty) ? 'Please enter your phone number.' : null,
                          ),
                          
                          const SizedBox(height: 20),
                          
                          // License Expiry Date (Editable with DatePicker)
                          _buildInfoField(
                            controller: _licenseExpiryController,
                            label: 'License Expiry Date',
                            isEditable: true,
                            onTap: () => _selectExpiryDate(context), // Date Picker on tap
                            validator: null, 
                          ),

                          const SizedBox(height: 20),

                          // License Upload Field
                          _buildLicenseUploadField(),
                          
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
                                _isLoading ? 'Saving...' : 'Update Profile', 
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

// Helper extension for clean date validation
extension DateOnly on DateTime {
  DateTime get startOfDay => DateTime(year, month, day);
}