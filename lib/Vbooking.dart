import 'dart:async';
import 'dart:convert';
import 'dart:io'; 
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart'; 

// Imports for Document Picking
import 'package:image_picker/image_picker.dart'; 
import 'package:file_picker/file_picker.dart'; 
import 'package:cloud_firestore/cloud_firestore.dart'; 
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart'; 

// Fix Note: We need to import the target screen to navigate directly.
import 'dashboard2.dart'; 

// --- Brand Guideline Colors ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);

// --- IMPORTANT: REPLACE WITH YOUR API KEY ---
const String kGoogleMapsApiKey = 'AIzaSyCARTrKnNBreG5gSj6ObaatLEaxZ9a0rek';

class VBookingPage extends StatefulWidget {
  final String? preSelectedPlate;
  const VBookingPage({super.key, this.preSelectedPlate});

  @override
  State<VBookingPage> createState() => _VBookingPageState();
}

class _VBookingPageState extends State<VBookingPage> {
  final List<Map<String, String>> _availableVehicles = [
    {'plate': 'BNM7729', 'type': 'Car', 'model': 'Toyota Alphard'},
    {'plate': 'VNH6542', 'type': 'Car', 'model': 'Toyota Camry'}, 
    {'plate': 'WWJ6735', 'type': 'Van', 'model': 'Toyota Hiace'}, 
    {'plate': 'BRU4484', 'type': 'Van', 'model': 'Nissan Urvan'}, 
    {'plate': 'ABC4567', 'type': 'Bus', 'model': 'Hino S\'elega'}, 
  ];

  final Map<String, int> _baseCapacityByType = const {
    'Car': 7, 
    'Van': 14, 
    'Bus': 44, 
  };

  String? _selectedVehicleType;
  final TextEditingController _pickupLocationController = TextEditingController();
  final TextEditingController _returnLocationController = TextEditingController();
  final TextEditingController _destinationController = TextEditingController();
  final TextEditingController _paxController = TextEditingController();

  DateTime? _pickupDateTime;
  DateTime? _returnDateTime;
  bool _sameLocation = false;
  int _pax = 1;
  bool _requireDriver = false;
  
  // CHANGED: We now store the Base64 string with the type prefix
  String? _uploadedDocName; 
  String? _base64DocString; 
  String? _purpose;

  LatLng? _pickupCoords;
  LatLng? _destinationCoords;
  String? _estimatedKm; 

  String? _selectedVehicleTypeName() {
    if (_selectedVehicleType == null) return null;
    final v = _availableVehicles.firstWhere(
      (e) => (e['plate'] ?? '') == _selectedVehicleType,
      orElse: () => const {},
    );
    return v['type'];
  }

  int _baseCapacityForSelected() {
    final type = _selectedVehicleTypeName();
    if (type == null) return 1;
    return _baseCapacityByType[type] ?? 1;
  }

  int _effectiveMaxPax() {
    final base = _baseCapacityForSelected();
    final max = _requireDriver ? (base - 1) : base;
    return max.clamp(1, base);
  }

  void _ensurePaxWithinLimit() {
    final max = _effectiveMaxPax();
    if (_pax > max) {
      setState(() {
        _pax = max;
        _paxController.text = _pax.toString();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Pax adjusted to $max (max allowed for current vehicle/driver).')),
      );
    }
  }

  Future<void> _calculateDistance() async {
    if (_pickupCoords == null || _destinationCoords == null) {
      setState(() => _estimatedKm = null);
      return;
    }
    setState(() => _estimatedKm = 'Calculating...');

    final String origins = '${_pickupCoords!.latitude},${_pickupCoords!.longitude}';
    final String destinations = '${_destinationCoords!.latitude},${_destinationCoords!.longitude}';

    final url = Uri.parse(
      'https://maps.googleapis.com/maps/api/distancematrix/json?units=metric&origins=$origins&destinations=$destinations&key=$kGoogleMapsApiKey',
    );

    try {
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final jsonResp = json.decode(response.body);
        final status = jsonResp['status'];

        if (status == 'OK') {
          final elements = jsonResp['rows'][0]['elements'][0];
          final elementStatus = elements['status'];

          if (elementStatus == 'OK') {
            final distanceText = elements['distance']['text']; 
            if (mounted) {
              setState(() => _estimatedKm = distanceText);
            }
          } else {
            if (mounted) {
              setState(() => _estimatedKm = 'Distance not available.');
            }
          }
        } else {
          if (mounted) {
            setState(() => _estimatedKm = 'Error: $status');
          }
        }
      } else {
        if (mounted) {
          setState(() => _estimatedKm = 'HTTP Error: ${response.statusCode}');
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _estimatedKm = 'Network or API error.');
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _paxController.text = _pax.toString();
    if (widget.preSelectedPlate != null) {
      final plateExists = _availableVehicles.any((v) => v['plate'] == widget.preSelectedPlate);
      if (plateExists) {
        _selectedVehicleType = widget.preSelectedPlate;
        _ensurePaxWithinLimit();
      }
    }
  }

  @override
  void dispose() {
    _pickupLocationController.dispose();
    _returnLocationController.dispose();
    _destinationController.dispose();
    _paxController.dispose();
    super.dispose();
  }

  // =========================================================================
  // Document Processing
  // =========================================================================

  Future<void> _pickAndProcessDocument() async {
    final source = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Select Document Source'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Take Picture'),
              onTap: () => Navigator.of(ctx).pop('camera'),
            ),
            ListTile(
              leading: const Icon(Icons.image),
              title: const Text('Select from Gallery'),
              onTap: () => Navigator.of(ctx).pop('gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.file_copy),
              title: const Text('Select File (PDF/Doc)'),
              onTap: () => Navigator.of(ctx).pop('file'),
            ),
          ],
        ),
      ),
    );

    if (source == null) return; 

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(child: CircularProgressIndicator(color: kPrimaryColor)),
    );
    
    File? file;
    String? fileName;
    String fileTypePrefix = ''; // This will store data:image/..., data:application/pdf..., etc.

    try {
      if (source == 'camera' || source == 'gallery') {
        final picker = ImagePicker();
        final XFile? xFile = await picker.pickImage(
          source: (source == 'camera' ? ImageSource.camera : ImageSource.gallery),
          imageQuality: 25, 
          maxWidth: 800,
        );

        if (xFile != null) {
          file = File(xFile.path);
          fileName = xFile.name;
          // Determine generic image type
          fileTypePrefix = 'data:image/jpeg;base64,'; 
        }
      } else if (source == 'file') {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          // Added doc and docx to allowed extensions
          allowedExtensions: ['pdf', 'jpg', 'png', 'doc', 'docx'], 
        );

        if (result != null && result.files.single.path != null) {
          file = File(result.files.single.path!);
          fileName = result.files.single.name;
          
          // Logic to name the format based on extension
          String ext = result.files.single.extension?.toLowerCase() ?? '';
          
          if (ext == 'pdf') {
            fileTypePrefix = 'data:application/pdf;base64,';
          } else if (['doc', 'docx'].contains(ext)) {
            fileTypePrefix = 'data:application/msword;base64,'; // Standard mime for doc
          } else if (['jpg', 'jpeg', 'png'].contains(ext)) {
            fileTypePrefix = 'data:image/jpeg;base64,';
          } else {
            // Fallback
            fileTypePrefix = 'data:application/octet-stream;base64,';
          }
        }
      }

      if (file != null) {
        // CHECK SIZE: Firestore limit is 1MB. 
        // Base64 increases size by ~33%. Safe limit is around 700KB (0.7MB).
        final int sizeInBytes = await file.length();
        final double sizeInMb = sizeInBytes / (1024 * 1024);

        if (sizeInMb > 0.7) { 
           throw 'File is too large (${sizeInMb.toStringAsFixed(2)} MB). Please use a file smaller than 700KB.';
        }

        final bytes = await file.readAsBytes();
        final rawBase64 = base64Encode(bytes);
        
        // Combine Prefix + Base64
        final finalString = '$fileTypePrefix$rawBase64';

        if (!mounted) return;
        Navigator.of(context).pop(); 

        setState(() {
          _uploadedDocName = fileName;
          _base64DocString = finalString; 
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Document "$fileName" attached successfully!'))
        );
      } else {
        if (!mounted) return;
        Navigator.of(context).pop(); 
      }
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop(); 
      print('Pick/Convert Error: ${e.toString()}'); 
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: ${e.toString()}'), backgroundColor: Colors.red)
      );
      setState(() {
        _uploadedDocName = null;
        _base64DocString = null;
      });
    }
  }

  // =========================================================================
  // NEW: Profile Fetching Logic
  // =========================================================================

  Future<Map<String, dynamic>> _fetchUserProfile() async {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    if (currentUserId == null) {
      throw Exception('User not logged in or authenticated.');
    }

    final docSnapshot = await FirebaseFirestore.instance
        .collection('user')
        .doc(currentUserId)
        .get();

    if (docSnapshot.exists) {
      return docSnapshot.data() ?? {};
    }
    return {};
  }


  // =========================================================================
  // Booking Submission - FIX APPLIED HERE
  // =========================================================================
  Future<String> _generateBookingId(DateTime bookingDate) async {
    final String yearShort = DateFormat('yy').format(bookingDate);
    final String idPrefix = 'V$yearShort'; 
    final counterRef = FirebaseFirestore.instance.collection('counters').doc(idPrefix);
    
    int currentCount = 0;

    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final snapshot = await transaction.get(counterRef);
      if (snapshot.exists) {
        final data = snapshot.data();
        if (data != null) {
           currentCount = (data['count'] ?? 0) as int;
        }
      }
      currentCount++;
      transaction.set(counterRef, {'count': currentCount}, SetOptions(merge: true));
    });

    final idSuffix = currentCount.toString().padLeft(6, '0');
    return '$idPrefix$idSuffix'; 
  }

  Future<void> _onBookingSubmitted() async {
    final String currentUserId = FirebaseAuth.instance.currentUser?.uid ?? 'guest_user_id'; 
    
    // Re-show loading for the actual submission
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(child: CircularProgressIndicator(color: kPrimaryColor)),
    );


    try {
      final bookingId = await _generateBookingId(_pickupDateTime!);
      final vehicle = _availableVehicles.firstWhere(
          (v) => (v['plate'] ?? '') == _selectedVehicleType,
          orElse: () => const {},
      );

      final bookingData = {
        'bookingId': bookingId,
        'userId': currentUserId, 
        'vehiclePlate': _selectedVehicleType,
        'vehicleModel': vehicle['model'],
        'vehicleType': vehicle['type'],
        'pickupDateTime': _pickupDateTime!.toIso8601String(),
        'returnDateTime': _returnDateTime!.toIso8601String(),
        'pickupLocation': _pickupLocationController.text,
        'returnLocation': _sameLocation ? _pickupLocationController.text : _returnLocationController.text,
        'destination': _destinationController.text,
        'estimatedKm': _estimatedKm, 
        'pax': _pax,
        'requireDriver': _requireDriver,
        'purpose': _purpose,
        'uploadedDocumentName': _uploadedDocName,
        'uploadedDocumentBase64': _base64DocString, 
        'status': 'Pending',
        'timestamp': FieldValue.serverTimestamp(),
      };

      // 1. Save booking to user's personal booking history (Existing logic)
      await FirebaseFirestore.instance
          .collection('user') 
          .doc(currentUserId) 
          .collection('bookings') 
          .doc(bookingId) 
          .set(bookingData);

      // 2. Save a copy to the approval_status collection for approval tracking (Requested fix)
      await FirebaseFirestore.instance
          .collection('approval_status') 
          .doc(bookingId) 
          .set(bookingData); 
          
      if (!mounted) return;
      Navigator.of(context).pop(); // Pop the loading dialog successfully

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.green.shade100,
          title: const Text('Booking Submitted'),
          content: Text('Your booking request has been successfully submitted with ID: $bookingId'),
          actions: [
            TextButton(
              onPressed: () {
                // FIX: Navigate using MaterialPageRoute to bypass missing routes table definition.
                // 1. Pop the success dialog (ctx)
                Navigator.of(ctx).pop(); 
                
                // 2. Navigate to Dashboard2Screen and clear the entire navigation stack (context)
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const Dashboard2Screen()), 
                  (route) => false,
                );
              },
              child: const Text('OK', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    } catch (e) {
        if (!mounted) return;
        Navigator.of(context).pop(); // Pop the loading dialog on error
        
        String errorMessage = e.toString();
        if (errorMessage.contains('maximum size')) {
          errorMessage = "The document is too large to save. Please try a smaller file.";
        } else if (errorMessage.contains('authenticated')) {
          errorMessage = "You must be logged in to submit a booking.";
        }

        showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
                backgroundColor: Colors.red.shade100,
                title: const Text('Booking Failed'),
                content: Text('Error: $errorMessage'),
                actions: [
                    TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('OK', style: TextStyle(color: Colors.red)),
                    ),
                ],
            ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final typeName = _selectedVehicleTypeName();
    final effMax = _effectiveMaxPax();
    final withDriverNote = _requireDriver ? ' (driver counted)' : '';

    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kPrimaryColor,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Vehicle Booking', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 6.0),
              const Text('Select Vehicle *', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12.0),
              DropdownButtonFormField<String>(
                initialValue: _selectedVehicleType,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10.0)),
                ),
                hint: const Text('Select vehicle'),
                items: _availableVehicles.map((v) {
                  final model = v['model'] ?? '${v['type']}';
                  final plate = v['plate'] ?? '';
                  return DropdownMenuItem(value: plate, child: Text('$model ($plate)'));
                }).toList(),
                onChanged: (s) {
                  setState(() {
                    _selectedVehicleType = s;
                    _ensurePaxWithinLimit();
                  });
                },
              ),
              const SizedBox(height: 16.0),
              _buildDateTimeSelection(),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(children: [
                      const Text('Pax *:', style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(width: 8),
                      _buildPaxControl(),
                  ]),
                  Row(children: [
                      const Text('Require Driver', style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(width: 8),
                      Switch(
                        value: _requireDriver,
                        onChanged: (v) {
                          setState(() {
                            _requireDriver = v;
                            _ensurePaxWithinLimit();
                          });
                        },
                        activeThumbColor: kPrimaryColor,
                      ),
                  ]),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                (typeName == null) ? 'Select a vehicle to see capacity.' : 'Max pax for $typeName$withDriverNote: $effMax',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 16),
              const Text('Destination *', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              TextField(
                controller: _destinationController,
                readOnly: true,
                onTap: () async {
                  final loc = await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MapPickerPage()));
                  if (loc != null && loc is Map<String, dynamic>) {
                    setState(() {
                       _destinationController.text = loc['address'] ?? '';
                       final lat = loc['lat'] as double?;
                       final lng = loc['lng'] as double?;
                       _destinationCoords = (lat != null && lng != null) ? LatLng(lat, lng) : null;
                       _calculateDistance();
                    });
                  }
                },
                decoration: InputDecoration(
                  hintText: 'Select on map',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10.0)),
                  suffixIcon: const Icon(Icons.map, color: kPrimaryColor),
                ),
              ),
              if (_estimatedKm != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Row(
                    children: [
                      const Icon(Icons.route, color: Colors.black54, size: 16),
                      const SizedBox(width: 4),
                      Text(
                        'Est. Distance (Road): $_estimatedKm',
                        style: const TextStyle(fontSize: 14, color: Colors.black54, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: _buildLocationField('Pick-Up Location *', _pickupLocationController, enabled: true)),
                  const SizedBox(width: 8),
                  Expanded(child: _buildLocationField('Return Location *', _returnLocationController, enabled: !_sameLocation)),
                ],
              ),
              Row(
                children: [
                  Checkbox(
                    value: _sameLocation,
                    activeColor: kPrimaryColor,
                    onChanged: (v) {
                      setState(() {
                        _sameLocation = v ?? false;
                        if (_sameLocation) _returnLocationController.text = _pickupLocationController.text;
                      });
                    },
                  ),
                  const Text('Return location same as pickup'),
                ],
              ),
              const SizedBox(height: 12),
              _buildPurposeField(isRequired: true),
              const SizedBox(height: 16),
              const Text('Supported Document (optional)', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Row(
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor),
                    onPressed: _pickAndProcessDocument, // Calls the Base64 logic
                    icon: const Icon(Icons.attach_file, color: Colors.white),
                    label: const Text('Attach Document', style: TextStyle(color: Colors.white)),
                  ),
                  const SizedBox(width: 12),
                  if (_uploadedDocName != null) 
                    Expanded(
                      child: Text(
                        _uploadedDocName!, 
                        style: const TextStyle(color: Colors.black54),
                        overflow: TextOverflow.ellipsis,
                      )
                    ),
                  if (_uploadedDocName != null) 
                    IconButton( 
                      icon: const Icon(Icons.clear, color: Colors.red),
                      onPressed: () {
                        setState(() {
                          _uploadedDocName = null;
                          _base64DocString = null;
                        });
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Document removed.')));
                      },
                    ),
                ],
              ),
              const SizedBox(height: 22),
              _buildSubmitButton(),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================================
  // FIX APPLIED: Modified _buildSubmitButton to use showDialog for profile check errors
  // =========================================================================
  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      height: 50.0,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10.0))),
        onPressed: () async {
          // --- Basic Field Validation (Kept existing checks) ---
          if (_selectedVehicleType == null) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a vehicle')));
            return;
          }
          if (_pickupDateTime == null || _returnDateTime == null) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select dates')));
            return;
          }
          if (_pickupCoords == null) { 
             ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a Pick-Up Location')));
            return;
          }
          if (_destinationCoords == null) { 
             ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a Destination')));
            return;
          }
          if (_purpose == null || _purpose!.trim().isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter purpose')));
            return;
          }
          if (_pax > _effectiveMaxPax()) return;


          // --- START Profile Requirement Validation (New Logic) ---
          
          showDialog(
              context: context,
              barrierDismissible: false,
              builder: (ctx) => const Center(child: CircularProgressIndicator(color: kPrimaryColor)),
          );

          Map<String, dynamic> userProfile;
          try {
              userProfile = await _fetchUserProfile();
          } catch (e) {
              if (mounted) Navigator.of(context).pop(); // Dismiss loading
              // For cases where FirebaseAuth.currentUser is null
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Authentication error. Please log in again.'))); 
              return;
          }
          
          final String? phoneNumber = userProfile['phoneNumber'] as String?;
          // licenseImageBase64 is a long string, checking for key presence or non-empty string should be fine.
          final String? licenseImageBase64 = userProfile['licenseImageBase64'] as String?;
          
          bool validationFailed = false;
          String errorMessage = '';

          // 1. Check Phone Number (Required for ALL bookings)
          if (phoneNumber == null || phoneNumber.isEmpty) {
              errorMessage = 'Booking requires a phone number. Please complete your profile by updating your phone number.';
              validationFailed = true;
          } 
          
          // 2. Check License (Required ONLY if NO driver is required)
          if (!validationFailed && !_requireDriver) {
              if (licenseImageBase64 == null || licenseImageBase64.isEmpty) {
                 errorMessage = 'Self-drive requires a valid image license. Please complete your profile by uploading your image license.';
                 validationFailed = true;
              }
          }

          if (mounted) Navigator.of(context).pop(); // Dismiss loading

          if (validationFailed) {
              // --- FIX APPLIED HERE: Show error as a dialog instead of a SnackBar ---
              showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                      backgroundColor: Colors.red.shade100,
                      title: const Text('Validation Required'),
                      content: Text(errorMessage),
                      actions: [
                          TextButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              child: const Text('OK', style: TextStyle(color: Colors.red)),
                          ),
                      ],
                  ),
              );
              return;
          }
          
          // --- END Profile Requirement Validation ---

          // Proceed to submission only if all checks pass
          _onBookingSubmitted();
        },
        child: const Text('Submit Booking', style: TextStyle(color: Colors.white, fontSize: 18.0, fontWeight: FontWeight.bold)),
      ),
    );
  }

  // The rest of the helper methods remain the same...
  Widget _buildLocationField(String label, TextEditingController controller, {bool enabled = true}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          readOnly: true,
          enabled: enabled,
          onTap: enabled
              ? () async {
                  final loc = await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MapPickerPage()));
                  if (loc != null && loc is Map<String, dynamic>) {
                    setState(() {
                      controller.text = loc['address'] ?? '';
                      final lat = loc['lat'] as double?;
                      final lng = loc['lng'] as double?;
                      
                      if (controller == _pickupLocationController) {
                         _pickupCoords = (lat != null && lng != null) ? LatLng(lat, lng) : null;
                         if (_sameLocation) _returnLocationController.text = loc['address'] ?? '';
                         _calculateDistance(); 
                      } 
                    });
                  }
                }
              : null,
          decoration: InputDecoration(
            hintText: 'Select location',
            filled: true,
            fillColor: enabled ? Colors.white : Colors.grey.shade200,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10.0)),
            suffixIcon: Icon(Icons.location_on, color: enabled ? kPrimaryColor : Colors.grey),
          ),
        ),
      ],
    );
  }

  Widget _buildPaxControl() {
    return Container(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFDDDDDD)), color: Colors.white),
      child: Row(
        children: [
          IconButton(
            onPressed: () {
              setState(() {
                _pax = (_pax > 1) ? _pax - 1 : 1;
                _paxController.text = _pax.toString();
              });
            },
            icon: const Icon(Icons.remove, color: kPrimaryColor),
          ),
          SizedBox(
            width: 40,
            child: TextField(
              controller: _paxController,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (value) => setState(() => _pax = int.tryParse(value) ?? 1),
            ),
          ),
          IconButton(
            onPressed: () {
               if (_pax < _effectiveMaxPax()) {
                setState(() {
                   _pax = _pax + 1;
                   _paxController.text = _pax.toString();
                });
               }
            },
            icon: const Icon(Icons.add, color: kPrimaryColor),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDateTime({required bool isPickup}) async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null) return;

    final time = await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (time == null) return;

    final dt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() {
      if (isPickup) {
        _pickupDateTime = dt;
      } else {
        _returnDateTime = dt;
      }
    });
  }

  Widget _buildDateTimeSelection() {
    return Column(
      children: [
        _buildDateTimePickerField(isPickup: true, dateTime: _pickupDateTime, label: 'Pick-Up Date & Time'),
        const SizedBox(height: 10.0),
        _buildDateTimePickerField(isPickup: false, dateTime: _returnDateTime, label: 'Return Date & Time'),
      ],
    );
  }

  Widget _buildDateTimePickerField({required bool isPickup, required DateTime? dateTime, required String label}) {
    return InkWell(
      onTap: () => _pickDateTime(isPickup: isPickup),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 16.0),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10.0), border: Border.all(color: const Color(0xFFDDDDDD))),
        child: Row(children: [
            const Icon(Icons.calendar_today, color: kPrimaryColor),
            const SizedBox(width: 12.0),
            Text(dateTime != null ? DateFormat('dd/MM/yyyy HH:mm').format(dateTime) : label)
        ]),
      ),
    );
  }

  Widget _buildPurposeField({bool isRequired = false}) {
    return TextField(
      maxLines: 3,
      decoration: InputDecoration(
        hintText: 'Purpose of Booking...',
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10.0)),
      ),
      onChanged: (value) => setState(() => _purpose = value),
    );
  }
}

// MapPickerPage class remains exactly the same
class MapPickerPage extends StatefulWidget {
  const MapPickerPage({super.key});

  @override
  State<MapPickerPage> createState() => _MapPickerPageState();
}

class _MapPickerPageState extends State<MapPickerPage> {
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, String>> _predictions = [];
  GoogleMapController? _mapController;
  Marker? _selectedMarker;
  String? _selectedAddress;
  Timer? _debounce;
  String? _sessionToken;

  bool _isLoading = false;
  
  static const LatLng _initialCenter = LatLng(3.1576, 101.7122); 

  @override
  void initState() {
    super.initState();
    _sessionToken = DateTime.now().millisecondsSinceEpoch.toString();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _getCurrentLocationAndSetMarker() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    if (permission == LocationPermission.deniedForever) return;

    try {
      final Position position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      final userLocation = LatLng(position.latitude, position.longitude);
      
      if (!mounted) return;
      
      _mapController?.animateCamera(CameraUpdate.newLatLngZoom(userLocation, 16.0));
      await _reverseGeocode(userLocation);
    } catch (e) {
      // ignore error
    }
  }

  Future<void> _searchPlaces(String input) async {
    if (input.trim().length < 2) {
      setState(() => _predictions = []);
      return;
    }
    setState(() => _isLoading = true);

    try {
      final biasLat = _selectedMarker?.position.latitude ?? _initialCenter.latitude;
      final biasLng = _selectedMarker?.position.longitude ?? _initialCenter.longitude;
      final locationBias = 'circle:20000@$biasLat,$biasLng'; 
      
      final url = Uri.parse(
          'https://maps.googleapis.com/maps/api/place/autocomplete/json?input=${Uri.encodeQueryComponent(input)}&key=$kGoogleMapsApiKey&sessiontoken=$_sessionToken&locationbias=${Uri.encodeQueryComponent(locationBias)}&components=country:MY');
      
      final resp = await http.get(url);
      if (resp.statusCode == 200) {
        final jsonResp = json.decode(resp.body) as Map<String, dynamic>;
        if (jsonResp['status'] == 'OK') {
          final preds = (jsonResp['predictions'] as List<dynamic>?) ?? [];
          setState(() {
            _predictions = preds.map((p) {
              final s = p as Map<String, dynamic>;
              return {
                'description': s['description'] as String,
                'place_id': s['place_id'] as String,
              };
            }).toList();
          });
        }
      }
    } catch (e) {
      // handle error
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _selectPrediction(Map<String, String> pred) async {
    final placeId = pred['place_id'];
    if (placeId == null) return;
    
    setState(() {
      _predictions = [];
      _searchController.text = pred['description']!;
      FocusScope.of(context).unfocus();
    });

    final currentSessionToken = _sessionToken;
    _sessionToken = DateTime.now().millisecondsSinceEpoch.toString();

    final url = Uri.parse('https://maps.googleapis.com/maps/api/place/details/json?place_id=$placeId&key=$kGoogleMapsApiKey&sessiontoken=$currentSessionToken');
    
    try {
      final resp = await http.get(url);
      if (resp.statusCode == 200) {
        final jsonResp = json.decode(resp.body) as Map<String, dynamic>;
        final result = jsonResp['result'] as Map<String, dynamic>;
        final location = result['geometry']['location'];
        final lat = location['lat'];
        final lng = location['lng'];
        final pos = LatLng(lat, lng);

        _mapController?.animateCamera(CameraUpdate.newLatLngZoom(pos, 16));
        
        await _reverseGeocode(pos); 
      }
    } catch (e) {
      // handle error
    }
  }

  Future<void> _reverseGeocode(LatLng pos) async {
    final url = Uri.parse('https://maps.googleapis.com/maps/api/geocode/json?latlng=${pos.latitude},${pos.longitude}&key=$kGoogleMapsApiKey');
    try {
      final resp = await http.get(url);
      if (resp.statusCode == 200) {
        final jsonResp = json.decode(resp.body);
        final results = jsonResp['results'] as List;
        if (results.isNotEmpty) {
          final address = results.first['formatted_address'];
          if (!mounted) return;
          setState(() {
            _selectedAddress = address;
            _searchController.text = address; 
            _selectedMarker = Marker(
              markerId: const MarkerId('selected'),
              position: pos,
              icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
            );
          });
        }
      }
    } catch (e) {
      // handle error
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pick Location', style: TextStyle(color: Colors.white)),
        backgroundColor: kPrimaryColor,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search places...',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10.0)),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _predictions = []);
                  },
                ),
              ),
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 500), () => _searchPlaces(v));
              },
            ),
          ),
          
          Expanded(
            child: Stack(
              children: [
                GoogleMap(
                  initialCameraPosition: const CameraPosition(target: _initialCenter, zoom: 12),
                  onMapCreated: (controller) {
                    _mapController = controller;
                    _getCurrentLocationAndSetMarker();
                  },
                  markers: _selectedMarker != null ? {_selectedMarker!} : {},
                  myLocationEnabled: true,
                  myLocationButtonEnabled: true,
                  onTap: (latlng) async {
                     setState(() => _predictions = []);
                     _mapController?.animateCamera(CameraUpdate.newLatLng(latlng));
                     await _reverseGeocode(latlng);
                  },
                ),

                if (_predictions.isNotEmpty)
                  Container(
                    color: Colors.white.withOpacity(0.95), 
                    child: ListView.separated(
                      itemCount: _predictions.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (ctx, i) {
                        final p = _predictions[i];
                        return ListTile(
                          leading: const Icon(Icons.location_on, color: kPrimaryColor),
                          title: Text(p['description'] ?? ''),
                          onTap: () => _selectPrediction(p),
                        );
                      },
                    ),
                  ),
                  
                 if (_isLoading)
                   const Center(child: CircularProgressIndicator()),
              ],
            ),
          ),
          
          if (_selectedAddress != null)
            Container(
              padding: const EdgeInsets.all(16.0),
              color: Colors.white,
              child: Row(
                children: [
                  Expanded(child: Text(_selectedAddress!, maxLines: 2)),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor),
                    onPressed: () => Navigator.of(context).pop({
                      'address': _selectedAddress, 
                      'lat': _selectedMarker?.position.latitude, 
                      'lng': _selectedMarker?.position.longitude
                    }),
                    child: const Text('Select', style: TextStyle(color: Colors.white)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}