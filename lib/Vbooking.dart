import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart'; 

// --- NEW IMPORTS for Firebase and Date Formatting ---
import 'package:cloud_firestore/cloud_firestore.dart'; 
import 'package:firebase_auth/firebase_auth.dart'; // ADDED for getting UID
import 'package:intl/intl.dart'; 
// --- END NEW IMPORTS ---

// --- Brand Guideline Colors (Refined) ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);

// --- IMPORTANT: REPLACE WITH YOUR API KEY ---
// WARNING: Replace this placeholder key with your actual Google Maps API Key.
const String kGoogleMapsApiKey = 'AIzaSyCARTrKnNBreG5gSj6ObaatLEaxZ9a0rek';

class VBookingPage extends StatefulWidget {
  // --- CHANGE: Add preSelectedPlate parameter to receive plate from Dashboard2Screen ---
  final String? preSelectedPlate;

  const VBookingPage({super.key, this.preSelectedPlate});

  @override
  State<VBookingPage> createState() => _VBookingPageState();
}

class _VBookingPageState extends State<VBookingPage> {
  // --- CHANGE: Updated vehicle data to match Dashboard2Screen's data for selection ---
  final List<Map<String, String>> _availableVehicles = [
    // plate, type, model fields are necessary for VBookingPage logic
    {'plate': 'BNM7729', 'type': 'Car', 'model': 'Toyota Alphard'}, // 7 Seater
    {'plate': 'VNH6542', 'type': 'Car', 'model': 'Toyota Camry'}, // 5 Seater
    {'plate': 'WWJ6735', 'type': 'Van', 'model': 'Toyota Hiace'}, // 10 Seater
    {'plate': 'BRU4484', 'type': 'Van', 'model': 'Nissan Urvan'}, // 14 Seater
    {'plate': 'ABC4567', 'type': 'Bus', 'model': 'Hino S\'elega'}, // 44 Seater
  ];

  // --- CHANGE: Updated base capacity to match the max pax in Dashboard2Screen data ---
  final Map<String, int> _baseCapacityByType = const {
    'Car': 7, // Max pax in car list (Alphard)
    'Van': 14, // Max pax in van list (Urvan)
    'Bus': 44, // Max pax in bus list (Hino)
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
  String? _uploadedDocName;
  String? _purpose;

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

  @override
  void initState() {
    super.initState();
    _paxController.text = _pax.toString();
    // --- CHANGE: Pre-select the vehicle if a plate is passed ---
    if (widget.preSelectedPlate != null) {
      final plateExists = _availableVehicles.any((v) => v['plate'] == widget.preSelectedPlate);
      if (plateExists) {
        _selectedVehicleType = widget.preSelectedPlate;
        _ensurePaxWithinLimit(); // Ensure pax is within limit for the newly selected vehicle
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

  // -------------------------------------------------------------------
  // --- Firestore Logic for Generating Sequential Booking ID ---
  // -------------------------------------------------------------------
  Future<String> _generateBookingId(DateTime bookingDate) async {
    // Format the date to get the yyyymm prefix
    final idPrefix = DateFormat('yyyyMM').format(bookingDate); // e.g., '202511'

    // Get a reference to the counter document for this month/year in a 'counters' collection
    final counterRef = FirebaseFirestore.instance.collection('counters').doc(idPrefix);

    int currentCount = 0;

    // Use a Firestore Transaction to safely read, increment, and write the counter
    // This prevents race conditions if multiple users book at the same time.
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      final snapshot = await transaction.get(counterRef);
      
      if (snapshot.exists) {
        // Counter exists, get the current count
        currentCount = (snapshot.data()?['count'] ?? 0) as int;
      }
      
      // Increment the counter
      currentCount++;

      // Update the counter document in the transaction
      transaction.set(counterRef, {'count': currentCount});
    });

    // Format the count to a 4-digit string (e.g., 1 -> '0001', 123 -> '0123')
    final idSuffix = currentCount.toString().padLeft(4, '0');

    return '$idPrefix$idSuffix'; // Final format: 'yyyymmxxxx'
  }


  // -------------------------------------------------------------------
  // --- FIXED: _onBookingSubmitted to save data and navigate ---
  // -------------------------------------------------------------------
  Future<void> _onBookingSubmitted() async {
    // 1. Get the authenticated user ID. Fallback for unauthenticated users.
    final String currentUserId = FirebaseAuth.instance.currentUser?.uid ?? 'guest_user_id'; 

    // Show a progress indicator while processing
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(child: CircularProgressIndicator(color: kPrimaryColor)),
    );

    try {
      // 2. Generate the unique booking ID based on the pickup date
      final bookingId = await _generateBookingId(_pickupDateTime!);

      // Get vehicle details
      final vehicle = _availableVehicles.firstWhere(
          (v) => (v['plate'] ?? '') == _selectedVehicleType,
          orElse: () => const {},
      );

      // 3. Prepare the booking data
      final bookingData = {
        'bookingId': bookingId, // The primary key
        'userId': currentUserId, // Link to the user/list of users
        'vehiclePlate': _selectedVehicleType,
        'vehicleModel': vehicle['model'],
        'vehicleType': vehicle['type'],
        'pickupDateTime': _pickupDateTime!.toIso8601String(),
        'returnDateTime': _returnDateTime!.toIso8601String(),
        'pickupLocation': _pickupLocationController.text,
        'returnLocation': _sameLocation ? _pickupLocationController.text : _returnLocationController.text,
        'destination': _destinationController.text,
        'pax': _pax,
        'requireDriver': _requireDriver,
        'purpose': _purpose,
        'uploadedDocument': _uploadedDocName,
        'status': 'Pending', // Initial status
        'timestamp': FieldValue.serverTimestamp(), // Firestore server timestamp for creation
      };

      // 4. Write to Firestore in the nested collection: user/[userId]/bookings/[bookingId]
      await FirebaseFirestore.instance
          .collection('user') 
          .doc(currentUserId) 
          .collection('bookings') 
          .doc(bookingId) 
          .set(bookingData);

      // Dismiss loading dialog
      Navigator.of(context).pop();

      // Show success dialog
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.green.shade100,
          title: const Text('Booking Submitted'),
          content: Text('Your booking request has been successfully submitted with ID: $bookingId'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop(); // Dismiss the AlertDialog
                // FIXED: Navigate back to the dashboard ('/dashboard') and remove all other routes
                Navigator.of(context).pushNamedAndRemoveUntil('/dashboard', (route) => false); 
              },
              child: const Text('OK', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    } catch (e) {
        // Dismiss loading dialog
        Navigator.of(context).pop();

        // Show error dialog
        showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
                backgroundColor: Colors.red.shade100,
                title: const Text('Booking Failed'),
                content: Text('An error occurred while submitting your booking: ${e.toString()}'),
                actions: [
                    TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('OK', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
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
        title: const Text(
          'Vehicle Booking',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 6.0),
              const Text(
                'Select Vehicle *',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 12.0),
              DropdownButtonFormField<String>(
                // Use _selectedVehicleType to show the pre-selected value
                initialValue: _selectedVehicleType,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10.0)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
                  Row(
                    children: [
                      const Text('Pax *:', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black87)),
                      const SizedBox(width: 8),
                      _buildPaxControl(),
                    ],
                  ),
                  Row(
                    children: [
                      const Text('Require Driver', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black87)),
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
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                (typeName == null)
                    ? 'Select a vehicle to see capacity.'
                    : 'Max pax for $typeName$withDriverNote: $effMax',
                style: const TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 16),
              const Text('Destination *', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black87)),
              const SizedBox(height: 8),
              TextField(
                controller: _destinationController,
                readOnly: true,
                onTap: () async {
                  // Real map picker navigation
                  final loc = await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MapPickerPage()));
                  if (loc != null && loc is Map<String, dynamic>) {
                    setState(() => _destinationController.text = loc['address'] ?? '');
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
                        if (_sameLocation) {
                          _returnLocationController.text = _pickupLocationController.text;
                        }
                      });
                    },
                  ),
                  const Text('Return location same as pickup', style: TextStyle(color: Colors.black87)),
                ],
              ),
              const SizedBox(height: 12),
              _buildPurposeField(isRequired: true),
              const SizedBox(height: 16),
              const Text('Supported Document (optional)', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black87)),
              const SizedBox(height: 8),
              Row(
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor),
                    onPressed: () async {
                      final source = await showModalBottomSheet<String?>(context: context, builder: (ctx) {
                        return SafeArea(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ListTile(
                                leading: const Icon(Icons.insert_drive_file),
                                title: const Text('Files (PDF)'),
                                onTap: () => Navigator.of(ctx).pop('files'),
                              ),
                              ListTile(
                                leading: const Icon(Icons.photo_library),
                                title: const Text('Photos'),
                                onTap: () => Navigator.of(ctx).pop('photos'),
                              ),
                              ListTile(
                                leading: const Icon(Icons.close),
                                title: const Text('Cancel'),
                                onTap: () => Navigator.of(ctx).pop(null),
                              ),
                            ],
                          ),
                        );
                      });

                      if (source == 'files') {
                        final pdf = await showDialog<String?>(context: context, builder: (ctx) {
                          return SimpleDialog(
                            title: const Text('Select PDF'),
                            children: [
                              SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'surat_kebenaran.pdf'), child: const Text('surat_kebenaran.pdf')),
                              SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'approval_letter.pdf'), child: const Text('approval_letter.pdf')),
                              SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'travel_request.pdf'), child: const Text('travel_request.pdf')),
                              SimpleDialogOption(onPressed: () => Navigator.pop(ctx, null), child: const Text('Cancel')),
                            ],
                          );
                        });
                        if (pdf != null) setState(() => _uploadedDocName = pdf);
                      } else if (source == 'photos') {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please choose a PDF from Files (not photos)')));
                      }
                    },
                    icon: const Icon(Icons.upload_file, color: Colors.white),
                    label: const Text('Upload Document', style: TextStyle(color: Colors.white)),
                  ),
                  const SizedBox(width: 12),
                  if (_uploadedDocName != null) Expanded(child: Text(_uploadedDocName!, style: const TextStyle(color: Colors.black54))),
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

  // NOTE: This now only calls the updated _onBookingSubmitted which handles Firebase logic
  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      height: 50.0,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: kPrimaryColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10.0),
          ),
        ),
        onPressed: () {
          if (_selectedVehicleType == null) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a vehicle')));
            return;
          }
          if (_pickupDateTime == null || _returnDateTime == null) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select pickup and return date/time')));
            return;
          }
          if (_purpose == null || _purpose!.trim().isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter the purpose of booking')));
            return;
          }
          final effMax = _effectiveMaxPax();
          if (_pax > effMax) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Pax exceeds limit ($effMax). Please reduce pax or change vehicle/driver.')),
            );
            return;
          }
          if (_pax < 1) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Pax must be at least 1.')),
            );
            return;
          }
          // All validation passed, proceed to submission (which now includes Firebase)
          _onBookingSubmitted();
        },
        child: const Text(
          'Submit Booking',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18.0,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildLocationField(String label, TextEditingController controller, {bool enabled = true}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.black87)),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          readOnly: true,
          enabled: enabled,
          onTap: enabled
              ? () async {
                  // Real map picker navigation
                  final loc = await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MapPickerPage()));
                  if (loc != null && loc is Map<String, dynamic>) {
                    setState(() {
                      controller.text = loc['address'] ?? '';
                      if (_sameLocation) _returnLocationController.text = loc['address'] ?? '';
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
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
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
            visualDensity: VisualDensity.compact,
          ),
          SizedBox(
            width: 40,
            child: TextField(
              controller: _paxController,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              onChanged: (value) {
                setState(() {
                  _pax = int.tryParse(value) ?? 1;
                });
              },
            ),
          ),
          IconButton(
            onPressed: () {
              final max = _effectiveMaxPax();
              if (_pax >= max) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Max pax reached ($max).')),
                );
                return;
              }
              setState(() {
                _pax = _pax + 1;
                _paxController.text = _pax.toString();
              });
            },
            icon: const Icon(Icons.add, color: kPrimaryColor),
            visualDensity: VisualDensity.compact,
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
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(primary: kPrimaryColor),
          ),
          child: child!,
        );
      },
    );
    if (date == null) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(primary: kPrimaryColor),
          ),
          child: child!,
        );
      },
    );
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

  String _formatDateTime(DateTime dt) {
    return '${dt.day}/${dt.month}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Widget _buildDateTimeSelection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Pick-Up & Return Date & Time *', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.black87)),
        const SizedBox(height: 8.0),
        _buildDateTimePickerField(
          isPickup: true,
          dateTime: _pickupDateTime,
          label: 'Pick-Up Date & Time',
        ),
        const SizedBox(height: 10.0),
        _buildDateTimePickerField(
          isPickup: false,
          dateTime: _returnDateTime,
          label: 'Return Date & Time',
        ),
      ],
    );
  }

  Widget _buildDateTimePickerField({required bool isPickup, required DateTime? dateTime, required String label}) {
    return InkWell(
      onTap: () => _pickDateTime(isPickup: isPickup),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 16.0),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10.0), border: Border.all(color: const Color(0xFFDDDDDD))),
        child: Row(
          children: [
            const Icon(Icons.calendar_today, color: kPrimaryColor),
            const SizedBox(width: 12.0),
            Text(
              dateTime != null ? _formatDateTime(dateTime) : label,
              style: TextStyle(color: dateTime != null ? Colors.black87 : Colors.grey.shade600),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildPurposeField({bool isRequired = false}) {
    final label = isRequired ? 'Purpose of Booking *' : 'Purpose of Booking (optional)';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 8.0),
        TextField(
          maxLines: 3,
          decoration: InputDecoration(
            hintText: 'Enter purpose (e.g. official meeting, site visit)',
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10.0),
              borderSide: const BorderSide(color: Color(0xFFDDDDDD)),
            ),
          ),
          onChanged: (value) {
            setState(() {
              _purpose = value;
            });
          },
        ),
      ],
    );
  }
}


// --- RESTORED Map Picker Page for Google Maps Integration ---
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
  String? _errorMessage;

  // State variable for the current location suggestion
  String? _currentLocationSuggestion;

  static const LatLng _initialCenter = LatLng(3.1576, 101.7122); // Fallback center (Kuala Lumpur, MY)

  @override
  void initState() {
    super.initState();
    // Unique session token for Places Autocomplete/Details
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
    if (!serviceEnabled && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Location services are disabled.')));
      return;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Location permissions were denied.')));
        return;
      }
    }

    if (permission == LocationPermission.deniedForever && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Location permissions are permanently denied.')));
      return;
    }

    try {
      final Position position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      final userLocation = LatLng(position.latitude, position.longitude);

      _mapController?.animateCamera(CameraUpdate.newLatLngZoom(userLocation, 16.0));
      
      // Reverse geocode to get the address and set it as a suggestion
      await _reverseGeocode(userLocation, updateSearchText: false);

    } catch (e) {
      if (mounted) {
        // Fallback to initial center if location fails
        _mapController?.animateCamera(CameraUpdate.newLatLngZoom(_initialCenter, 12.0));
        // NOTE: The error message you saw is likely here.
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not get location. Showing default map view. Error: $e')));
      }
    }
  }

  // FIXED: Added region=my parameter for stronger Malaysia bias.
  Future<void> _searchPlaces(String input) async {
    if (input.trim().length < 2) {
      setState(() => _predictions = []);
      return;
    }
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      // Use current map center/marker as location bias for better local results
      final biasLat = _selectedMarker?.position.latitude ?? _initialCenter.latitude;
      final biasLng = _selectedMarker?.position.longitude ?? _initialCenter.longitude;
      final locationBias = 'circle:20000@$biasLat,$biasLng'; // 20km radius bias
      
      // Google Places Autocomplete API call
      final url = Uri.parse(
          'https://maps.googleapis.com/maps/api/place/autocomplete/json?input=${Uri.encodeQueryComponent(input)}&key=$kGoogleMapsApiKey&sessiontoken=$_sessionToken&locationbias=${Uri.encodeQueryComponent(locationBias)}&components=country:MY&region=my'); // <<< FIXED HERE
      final resp = await http.get(url).timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final jsonResp = json.decode(resp.body) as Map<String, dynamic>;
        final status = jsonResp['status'] as String?;
        if (status == 'OK') {
          final preds = (jsonResp['predictions'] as List<dynamic>?) ?? [];
          setState(() {
            _predictions = preds.map((p) {
              final s = p as Map<String, dynamic>;
              final structured = s['structured_formatting'] as Map<String, dynamic>?;
              final primary = structured?['main_text'] as String? ?? (s['description'] as String? ?? '');
              final secondary = structured?['secondary_text'] as String? ?? '';
              return {'description': s['description'] as String? ?? primary, 'place_id': s['place_id'] as String? ?? '', 'primary': primary, 'secondary': secondary};
            }).toList();
            if (_predictions.isEmpty) _errorMessage = 'No results found.';
          });
        } else {
          _errorMessage = jsonResp['error_message'] ?? 'Error fetching places: $status';
        }
      } else {
        _errorMessage = 'Server error. Please try again.';
      }
    } catch (e) {
      _errorMessage = 'Could not connect. Please check your network.';
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _selectPrediction(Map<String, String> pred) async {
    final placeId = pred['place_id'];
    if (placeId == null || placeId.isEmpty) return;
    
    // Invalidate the old session token and generate a new one
    final currentSessionToken = _sessionToken;
    _sessionToken = DateTime.now().millisecondsSinceEpoch.toString();

    // Get Place Details
    final url = Uri.parse('https://maps.googleapis.com/maps/api/place/details/json?place_id=$placeId&key=$kGoogleMapsApiKey&sessiontoken=$currentSessionToken');
    try {
      final resp = await http.get(url);
      if (resp.statusCode != 200) return;
      final jsonResp = json.decode(resp.body) as Map<String, dynamic>;
      final result = jsonResp['result'] as Map<String, dynamic>?;
      if (result == null) return;
      final geometry = result['geometry'] as Map<String, dynamic>?;
      final location = geometry?['location'] as Map<String, dynamic>?;
      final lat = (location?['lat'] as num?)?.toDouble() ?? _initialCenter.latitude;
      final lng = (location?['lng'] as num?)?.toDouble() ?? _initialCenter.longitude;
      final formatted = result['formatted_address'] as String? ?? pred['description']!;
      final pos = LatLng(lat, lng);

      // Move camera and set marker
      _mapController?.animateCamera(CameraUpdate.newLatLngZoom(pos, 16));
      await _reverseGeocode(pos); // Reverse geocode to confirm address and update marker/address state
      
      // Update search text and clear predictions
      setState(() {
        _searchController.text = formatted;
        _predictions = [];
      });

    } catch (e) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error fetching place details: $e')));
    }
  }

  // Reverse geocoding: LatLng -> Address
  Future<void> _reverseGeocode(LatLng pos, {bool updateSearchText = true}) async {
    final url = Uri.parse('https://maps.googleapis.com/maps/api/geocode/json?latlng=${pos.latitude},${pos.longitude}&key=$kGoogleMapsApiKey');
    final resp = await http.get(url);
    if (resp.statusCode != 200) return;
    final jsonResp = json.decode(resp.body) as Map<String, dynamic>?;
    final results = (jsonResp?['results'] as List<dynamic>?) ?? [];
    if (results.isEmpty) return;
    final formatted = results.first['formatted_address'] as String? ?? '';
    setState(() {
      _selectedMarker = Marker(
        markerId: const MarkerId('selected'),
        position: pos,
        infoWindow: InfoWindow(title: formatted),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
      );

      _selectedAddress = formatted; // Always update the selected address
      _predictions = [];

      if (updateSearchText) {
        _searchController.text = formatted;
        _currentLocationSuggestion = null; // Hide suggestion once a selection is made
      } else {
        // This is the initial load from user's current location, set the suggestion text
        _currentLocationSuggestion = formatted;
      }
    });
  }

  Widget _buildBody() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_errorMessage != null) return Center(child: Padding(padding: const EdgeInsets.all(20.0), child: Text(_errorMessage!, textAlign: TextAlign.center, style: TextStyle(color: Colors.red.shade700))));
    
    // Show search predictions if user is typing
    if (_predictions.isNotEmpty) {
      return ListView.separated(
        itemCount: _predictions.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (ctx, i) {
          final p = _predictions[i];
          return ListTile(
            leading: const Icon(Icons.location_on_outlined, color: kPrimaryColor),
            title: Text(p['primary'] ?? p['description'] ?? ''),
            subtitle: (p['secondary'] != null && (p['secondary'] ?? '').isNotEmpty) ? Text(p['secondary']!) : null,
            onTap: () => _selectPrediction(p),
          );
        },
      );
    }
    
    // Default view is the map
    return GoogleMap(
      initialCameraPosition: const CameraPosition(target: _initialCenter, zoom: 12),
      onMapCreated: (GoogleMapController controller) {
        _mapController = controller;
        // This automatically detects user location and sets the initial suggestion
        _getCurrentLocationAndSetMarker(); 
      },
      markers: _selectedMarker != null ? {_selectedMarker!} : {},
      myLocationEnabled: true,
      myLocationButtonEnabled: true,
      onTap: (latlng) async {
        // On map tap, reverse geocode and update marker/address
        await _reverseGeocode(latlng);
        _mapController?.animateCamera(CameraUpdate.newLatLngZoom(latlng, 16));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pick Location', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: kPrimaryColor,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: TextField(
              controller: _searchController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Search places...',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10.0)),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _predictions = [];
                            _errorMessage = null;
                            // When cleared, if a marker is present, re-show the location suggestion
                            if (_selectedAddress != null) {
                               _currentLocationSuggestion = _selectedAddress;
                            }
                          });
                        },
                      )
                    : null,
              ),
              onChanged: (v) {
                // When user starts typing, hide the current location suggestion
                if (_currentLocationSuggestion != null) {
                  setState(() {
                    _currentLocationSuggestion = null;
                  });
                }
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), () => _searchPlaces(v));
              },
            ),
          ),

          // Current Location Suggestion Widget (only visible on initial load for pickup/return)
          if (_currentLocationSuggestion != null && _predictions.isEmpty && _searchController.text.isEmpty)
            Material(
              elevation: 2,
              child: ListTile(
                leading: const Icon(Icons.my_location, color: kPrimaryColor),
                title: const Text('Use current location', style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(_currentLocationSuggestion!, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () {
                  // When tapped, populate the search bar and hide the suggestion
                  setState(() {
                    _searchController.text = _currentLocationSuggestion!;
                    _currentLocationSuggestion = null; // Hide the suggestion
                    // Since _selectedMarker is already set to current location in initState, 
                    // we just update the text and can select the address.
                  });
                },
              ),
            ),
            
          Expanded(child: _buildBody()),
          
          // Selection footer
          if (_selectedAddress != null)
            Container(
              padding: const EdgeInsets.all(12.0),
              decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 8, offset: const Offset(0, -2))]),
              child: Row(
                children: [
                  const Icon(Icons.location_on, color: kPrimaryColor),
                  const SizedBox(width: 12),
                  Expanded(child: Text(_selectedAddress!, maxLines: 2, overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor),
                    onPressed: () => Navigator.of(context).pop({'address': _selectedAddress, 'lat': _selectedMarker?.position.latitude, 'lng': _selectedMarker?.position.longitude}),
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