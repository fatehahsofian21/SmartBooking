import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart' show kIsWeb; 
import 'package:share_plus/share_plus.dart'; 

// Conditional imports for mobile/desktop
import 'dart:io' if (dart.library.html) 'dart:typed_data'; 
import 'package:path_provider/path_provider.dart' if (dart.library.html) 'package:path_provider.path_provider.dart';


// =========================================================
// 1. DATA MODELS & CONSTANTS
// =========================================================

class Booking {
  final String bookingId;
  final String userId;
  final String vehiclePlate;
  final String vehicleModel;
  final DateTime pickupDateTime;
  final DateTime returnDateTime;
  final String status;

  Booking({
    required this.bookingId,
    required this.userId,
    required this.vehiclePlate,
    required this.vehicleModel,
    required this.pickupDateTime,
    required this.returnDateTime,
    required this.status,
  });

  factory Booking.fromFirestore(Map<String, dynamic> data) {
    DateTime? parseDate(dynamic field) {
      if (field is Timestamp) return field.toDate();
      if (field is String && field.isNotEmpty) return DateTime.tryParse(field);
      return null;
    }

    return Booking(
      bookingId: data['docId'] ?? data['bookingId'] ?? 'N/A',
      userId: data['userId'] ?? 'N/A',
      vehiclePlate: data['vehiclePlate'] ?? 'N/A',
      vehicleModel: data['vehicleModel'] ?? 'N/A',
      pickupDateTime: parseDate(data['pickupDateTime']) ?? DateTime.now(),
      returnDateTime: parseDate(data['returnDateTime']) ?? DateTime.now(),
      status: (data['status'] as String? ?? 'PENDING').toUpperCase(),
    );
  }
}

class SuperBooking {
  final Booking booking;
  final String requesterName;
  final String requesterDepartment;

  SuperBooking({
    required this.booking,
    required this.requesterName,
    this.requesterDepartment = 'N/A',
  });
}

const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);
const Color kApprovedColor = Color(0xFF007DC5);
const Color kRejectColor = Color(0xFFdc3545);
const Color kPending = Color(0xFFF39F21);
const Color kWarning = Color(0xFFA82525);
const Color kPrimaryDarkColor = Color.fromARGB(255, 24, 42, 94); 
const Color kBorder = Color(0xFFCFD6DE);
const Color kCompletedColor = Color(0xFF28a745);

// FIX: Applied fix to handle both 'COMPLETE' (as seen in image) and 'COMPLETED'
Color _statusColor(String? status) {
  switch (status?.toUpperCase()) {
    case 'PENDING': return kPending;
    case 'ONGOING': return kPrimaryColor;
    case 'APPROVED': return kApprovedColor;
    case 'COMPLETE': // FIX APPLIED HERE
    case 'COMPLETED': return kCompletedColor; 
    case 'REJECTED': return kRejectColor;
    case 'HOLIDAY': return kWarning;
    default: return Colors.grey;
  }
}

String _formatTimeFromObject(DateTime? dt) {
  if (dt == null) return '';
  return DateFormat('hh:mm a').format(dt);
}

enum CallOption { admin, requester } 

class AppActions {
  static const String adminPhoneNumber = '0322221111';

  static Future<void> callNumber(String phoneNumber) async {
    // Ensures only digits and '+' are kept, handling common formats
    final String cleanNumber = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), ''); 
    final Uri launchUri = Uri(scheme: 'tel', path: cleanNumber);
    
    // The tel scheme navigates to the phone log and pastes the number
    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri);
    } else {
      debugPrint('Could not launch $phoneNumber');
    }
  }

  static Future<void> callAdmin() async {
    await callNumber(adminPhoneNumber);
  }
}

enum DocumentType { image, pdf, other, none }

// =========================================================
// 2. MAIN PAGE: AppBookingDetailPage
// =========================================================

class AppBookingDetailPage extends StatefulWidget {
  final Map<String, dynamic> bookingDetails;
  final String? sourcePage;
  final String userRole;

  const AppBookingDetailPage({
    super.key,
    required this.bookingDetails,
    this.sourcePage,
    this.userRole = 'approver', 
  });

  @override
  State<AppBookingDetailPage> createState() => _AppBookingDetailPageState();
}

class _AppBookingDetailPageState extends State<AppBookingDetailPage> {
  late final Map<String, dynamic> bookingData;
  
  String _requesterDisplayName = 'Loading...';
  String _requesterDepartment = 'Loading...';
  String? _requesterPhoneNumber; 

  final List<Map<String, String>> availableVehicles = [
    {'plate': 'BNM7729', 'type': 'Car', 'model': 'Toyota Alphard'}, 
    {'plate': 'VNH6542', 'type': 'Car', 'model': 'Toyota Camry'},   
    {'plate': 'WWJ6735', 'type': 'Van', 'model': 'Toyota Hiace'},   
    {'plate': 'BRU4484', 'type': 'Van', 'model': 'Nissan Urvan'},   
    {'plate': 'ABC4567', 'type': 'Bus', 'model': 'Hino S\'elega'},  
  ];

  
  // ADDED dynamic driver list and loading state
  List<Map<String, String>> _availableDrivers = [];
  bool _isLoadingDrivers = true;

  @override
  void initState() {
    super.initState();
    _parseBookingData();
    _fetchRequesterDetails();
    _fetchAvailableDrivers(); // ADDED: Fetch drivers
  }

  // ADDED: Method to fetch drivers from Firestore
  Future<void> _fetchAvailableDrivers() async {
    if (!mounted) return;
    try {
      final QuerySnapshot driverSnapshot = await FirebaseFirestore.instance
          .collection('user')
          // Query for users with role 'driver' or 'driver_a'
          .where('role', whereIn: ['driver', 'driver_a']) 
          .get();

      final List<Map<String, String>> drivers = [];
      for (var doc in driverSnapshot.docs) {
        final data = doc.data() as Map<String, dynamic>;
        drivers.add({
          'id': doc.id,
          // Use 'name' field for display, fall back to a shortened ID
          'name': data['name'] ?? 'Driver ${doc.id.substring(0, 6)}', 
        });
      }

      if (mounted) {
        setState(() {
          _availableDrivers = drivers;
          _isLoadingDrivers = false;
        });
      }
    } catch (e) {
      debugPrint("Error fetching available drivers: $e");
      if (mounted) {
        setState(() {
          _isLoadingDrivers = false;
        });
      }
    }
  }


  Future<void> _fetchRequesterDetails() async {
    final String userId = bookingData['userId'] ?? '';
    
    if (userId.isEmpty || userId == 'N/A') {
      setState(() {
        _requesterDisplayName = 'Unknown User';
        _requesterDepartment = 'N/A';
        _requesterPhoneNumber = null; 
      });
      return;
    }

    try {
      DocumentSnapshot userDoc = await FirebaseFirestore.instance
          .collection('user') 
          .doc(userId)
          .get();

      if (userDoc.exists) {
        final data = userDoc.data() as Map<String, dynamic>;
        setState(() {
          _requesterDisplayName = data['name'] ?? userId; 
          _requesterDepartment = data['department'] ?? 'N/A'; 
          _requesterPhoneNumber = data['phoneNumber']; 
        });
      } else {
        setState(() {
          _requesterDisplayName = 'User Not Found ($userId)'; 
          _requesterDepartment = 'N/A';
          _requesterPhoneNumber = null; 
        });
      }
    } catch (e) {
      debugPrint("Error fetching user details: $e");
      setState(() {
        _requesterDisplayName = userId;
        _requesterDepartment = 'Error loading';
        _requesterPhoneNumber = null; 
      });
    }
  }

  void _parseBookingData() {
    final raw = widget.bookingDetails;

    String formatDate(dynamic val) {
      if (val == null) return 'N/A';
      DateTime? dt;
      if (val is Timestamp) dt = val.toDate();
      if (val is String) dt = DateTime.tryParse(val);
      
      if (dt != null) {
        return DateFormat('dd MMM yyyy (E) • hh:mm a').format(dt);
      }
      return val.toString();
    }

    String resolvedStatus = (raw['status'] as String? ?? 'PENDING').toUpperCase();
    final bool isApprovedOrAssigned = resolvedStatus == 'APPROVED';

    bookingData = {
      'bookingId': raw['docId'] ?? raw['bookingId'] ?? 'N/A',
      'userId': raw['userId'] ?? '', 
      
      'model': raw['vehicleModel'] ?? 'N/A',
      'plate': raw['vehiclePlate'] ?? 'N/A',
      
      'pickupDate': formatDate(raw['pickupDateTime'] ?? raw['timestamp']),
      'returnDate': formatDate(raw['returnDateTime']),
      
      'destination': raw['destination'] ?? 'N/A',
      'pickupLocation': raw['pickupLocation'] ?? 'N/A',
      'returnLocation': raw['returnLocation'] ?? 'N/A',
      'pax': raw['pax'] ?? 0,
      'requireDriver': raw['requireDriver'] ?? false,
      'purpose': raw['purpose'] ?? 'N/A',
      
      'estimatedKm': raw['estimatedKm'] ?? 'N/A', 
      'uploadedDocName': raw['uploadedDocumentName'] ?? raw['uploadedDocName'] ?? 'N/A',
      'uploadedDocumentBase64': raw['uploadedDocumentBase64'], 
      
      'status': resolvedStatus,
      'driverName': raw['assignedDriver'] ?? (isApprovedOrAssigned ? 'N/A' : null),
      'rejectionReason': raw['rejectionReason'],
      'approvedBy': raw['approvedBy'] ?? (isApprovedOrAssigned ? 'N/A' : null),
      'approvalDateTime': formatDate(raw['approvalDateTime']),
    };
  }

  void _onCallOptionSelected(BuildContext context, CallOption result) {
    if (result == CallOption.admin) {
      AppActions.callAdmin();
    } else if (result == CallOption.requester) {
      final String? number = _requesterPhoneNumber;
      if (number != null && number.isNotEmpty) {
        AppActions.callNumber(number);
      } else {
        // Show an error message if the number is not available
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Requester did not insert a phone number yet.'),
          backgroundColor: kWarning,
        ));
      }
    }
  }
  
  // =========================================================
  // LOGIC: DOCUMENT ACTIONS (Download functionality fixed)
  // =========================================================

  DocumentType _getDocumentType(String? docName) {
    if (docName == null || docName.isEmpty || docName == 'N/A') return DocumentType.none;
    final name = docName.toLowerCase();
    
    if (name.endsWith('.pdf')) return DocumentType.pdf;
    if (name.endsWith('.jpg') || name.endsWith('.jpeg') || name.endsWith('.png')) return DocumentType.image;
    
    return DocumentType.other;
  }
  
  // FIX: Implements download from Base64 data for both web and mobile
  Future<void> _downloadDocumentDirectly(BuildContext context, String docName, String? base64Data) async {
    Navigator.of(context).pop(); // Close the dialog
    
    if (base64Data == null || base64Data.isEmpty) {
       ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error: Document data is missing for download.')));
       return;
    }
    
    String cleanedBase64Data = base64Data.contains(',') ? base64Data.split(',').last : base64Data;
    Uint8List bytes;
    try {
      bytes = base64Decode(cleanedBase64Data);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error decoding document data. Cannot download.')));
      return;
    }

    try {
      if (kIsWeb) {
        // Web platform: Use a data URI with url_launcher (simplest cross-platform method)
        final String mimeType = base64Data.split(':').first.replaceAll('data:', '');
        final href = 'data:$mimeType;base64,$cleanedBase64Data';
        
        final Uri launchUri = Uri.parse(href);
        if (await canLaunchUrl(launchUri)) {
          // Launch mode is set to externalApplication to prompt browser download/view
          await launchUrl(launchUri, mode: LaunchMode.externalApplication); 
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Download for $docName initiated in browser.')));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to launch download link in browser.')));
        }
        
      } else {
        // Mobile/Desktop platform: Save to the temporary directory and prompt share
        final directory = await getTemporaryDirectory();
        final filePath = '${directory.path}/$docName';
        final file = File(filePath);
        await file.writeAsBytes(bytes);

        // Use share_plus to open the file and let the user save/share it permanently
        await Share.shareXFiles(
          [XFile(filePath)],
          text: 'Sharing document: $docName',
        );

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$docName saved temporarily. Check your share dialog to save it permanently.'),
            backgroundColor: kApprovedColor,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      debugPrint('File download error: $e');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to download document: $e')));
    }
  }

  // Pop-up dialog to show document content (image preview) or options (PDF/other)
  Future<void> _showDocumentContentDialog(BuildContext context, String docName, String? base64Data) async {
    final docType = _getDocumentType(docName);
    
    Widget contentWidget;
    
    if (docType == DocumentType.image && base64Data != null && base64Data.isNotEmpty) {
      String cleanedBase64Data = base64Data.contains(',') ? base64Data.split(',').last : base64Data;
      try {
        final bytes = base64Decode(cleanedBase64Data);
        contentWidget = SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Image Preview (as uploaded):', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Image.memory(
                bytes,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => const Text('Could not display image (Corrupt data).', style: TextStyle(color: kRejectColor)),
              ),
            ],
          ),
        );
      } catch (e) {
        contentWidget = const Text('Error: Could not decode image data.', style: TextStyle(color: kRejectColor));
      }
    } else if (docType != DocumentType.none) {
      contentWidget = Text('File Type: ${docType.name.toUpperCase()}. Viewing file directly is not supported without external packages.\n\nUse the "Download" button to save it to your device.', 
          style: const TextStyle(color: kPrimaryDarkColor));
    } else {
       contentWidget = const Text('No document data available.', style: TextStyle(color: kWarning));
    }

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(docName),
          content: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
            child: contentWidget,
          ),
          actions: [
            // Exit Button (Requested: next to download)
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Exit'),
            ),
            
            // Download Button (Requested)
            TextButton.icon(
              icon: const Icon(Icons.download, color: kApprovedColor),
              label: const Text('Download'),
              onPressed: () => _downloadDocumentDirectly(dialogContext, docName, base64Data),
            ),
          ],
        );
      },
    );
  }


  // =========================================================
  // LOGIC: APPROVAL / REJECTION DIALOGS (FIXES CONFIRMED)
  // =========================================================

  Future<void> _showRejectDialog() async {
    final TextEditingController reasonController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Reject Booking'),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: reasonController,
              autofocus: true,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Reason for Rejection',
                hintText: 'e.g., Vehicle unavailable',
                border: OutlineInputBorder(),
              ),
              validator: (value) => (value == null || value.trim().isEmpty) ? 'Reason cannot be empty.' : null,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: kRejectColor),
              onPressed: () async {
                if (formKey.currentState!.validate()) {
                  try {
                    String bookingId = bookingData['bookingId'];
                    String userId = bookingData['userId'];

                    if (userId.isEmpty) throw "User ID missing";
                    
                    // Fields for update
                    Map<String, dynamic> rejectUpdateData = {
                          'status': 'REJECTED',
                          'rejectionReason': reasonController.text,
                          'rejectedBy': FirebaseAuth.instance.currentUser?.uid ?? 'Admin',
                          'rejectionDateTime': FieldValue.serverTimestamp(),
                    };

                    // 1. Update the original user booking
                    await FirebaseFirestore.instance
                        .collection('user')
                        .doc(userId)
                        .collection('bookings')
                        .doc(bookingId)
                        .update(rejectUpdateData);
                    
                    // 2. Update the document in the central approval_status collection (CONFIRMED FIX)
                    await FirebaseFirestore.instance
                        .collection('approval_status')
                        .doc(bookingId) // Assuming bookingId is the Doc ID
                        .update(rejectUpdateData);

                    if (mounted) {
                      Navigator.pop(dialogContext);
                      _showConfirmationDialog(
                        title: 'Booking Rejected',
                        content: 'The booking has been successfully rejected.',
                      );
                    }
                  } catch (e) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
                  }
                }
              },
              child: const Text('Submit Rejection', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showApproveDialog() async {
    // FIX START: Declare requireDriver
    final bool requireDriver = bookingData['requireDriver'] == true;
    
    if (requireDriver && _isLoadingDrivers) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Drivers are still loading... Please wait.')));
      return;
    }
    
    final formKey = GlobalKey<FormState>();
    final carChangeReasonController = TextEditingController();
    final noDriverReasonController = TextEditingController();

    final String requestedPlate = bookingData['plate'] ?? '';
    
    String? initialSelectedPlate;
    try {
      final match = availableVehicles.firstWhere(
        (v) => v['plate']?.replaceAll(' ', '').toUpperCase() == requestedPlate.replaceAll(' ', '').toUpperCase(),
        orElse: () => {},
      );
      if (match.isNotEmpty) {
        initialSelectedPlate = match['plate'];
      }
    } catch (_) {}

    String? selectedDriverId; 
    
    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            String? selectedPlate = initialSelectedPlate;

            return AlertDialog(
              title: const Text('Approve & Assign'),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // --- Vehicle Selection ---
                      DropdownButtonFormField<String>(
                        decoration: const InputDecoration(
                          labelText: 'Select a Vehicle',
                          border: OutlineInputBorder(),
                          suffixIcon: Icon(Icons.directions_car_filled),
                        ),
                        initialValue: selectedPlate,
                        items: availableVehicles.map((v) {
                          return DropdownMenuItem(
                            value: v['plate'],
                            child: Text('${v['model']} (${v['plate']})'),
                          );
                        }).toList(),
                        onChanged: (value) {
                          initialSelectedPlate = value;
                          setState(() => selectedPlate = value);
                        },
                        validator: (value) => value == null ? 'Please select a vehicle.' : null,
                      ),
                      
                      const SizedBox(height: 10),

                      // --- Reason for change (optional) ---
                      if (selectedPlate != null && 
                          bookingData['plate'] != 'N/A' && 
                          selectedPlate != bookingData['plate'])
                        TextFormField(
                          controller: carChangeReasonController,
                          decoration: const InputDecoration(
                            labelText: 'Reason for Vehicle Change',
                            border: OutlineInputBorder(),
                          ),
                          maxLines: 2,
                        ),
                        
                      const SizedBox(height: 20),
                      
                      // FIX START: Conditional rendering of Driver Selection
                      if (requireDriver) ...[
                        // --- Driver Selection (Updated to use _availableDrivers) ---
                        DropdownButtonFormField<String>(
                          isExpanded: true, 
                          decoration: const InputDecoration(
                            labelText: 'Select a Driver',
                            border: OutlineInputBorder(),
                            suffixIcon: Icon(Icons.person_pin),
                          ),
                          initialValue: selectedDriverId,
                          items: [
                            ..._availableDrivers.map((d) => DropdownMenuItem(
                                value: d['id'], 
                                child: Text('${d['name']} (${d['id']!.substring(0, 6)}...)', overflow: TextOverflow.ellipsis, maxLines: 1) // Display name and short ID
                            )),
                            const DropdownMenuItem(value: 'NO_DRIVER', child: Text('No Driver')),
                          ],
                          onChanged: (value) => setState(() => selectedDriverId = value),
                          validator: (value) => value == null ? 'Please select a driver option.' : null,
                        ),
                        
                        // --- Reason for No Driver (Conditional) ---
                        if (selectedDriverId == 'NO_DRIVER') ...[
                          const SizedBox(height: 10), 
                          TextFormField(
                            controller: noDriverReasonController,
                            decoration: const InputDecoration(
                              labelText: 'Reason for No Driver',
                              border: OutlineInputBorder(),
                              helperText: 'Why is no driver approved?'
                            ),
                            validator: (value) => value == null || value.trim().isEmpty ? 'Reason required.' : null,
                            maxLines: 2,
                          ),
                        ],
                      ],
                      // FIX END: Conditional rendering of Driver Selection
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: kApprovedColor),
                  onPressed: () async {
                    // Skip driver validation if driver is not required, otherwise validate everything
                    bool shouldProceed = formKey.currentState!.validate();
                    
                    if (!requireDriver) {
                      // If no driver is required, only vehicle selection must be valid.
                      // Since selectedDriverId is null, we need to manually check vehicle/reason validation here 
                      // if we were not using a global key, but since we are, formKey.currentState!.validate() is sufficient 
                      // as the driver validator is conditionally hidden.
                      if(formKey.currentState!.validate()){ 
                         shouldProceed = true; 
                      } else {
                         shouldProceed = false;
                      }
                    }

                    if (shouldProceed) {
                      try {
                        final vehicleObj = availableVehicles.firstWhere((v) => v['plate'] == initialSelectedPlate);
                        
                        String bookingId = bookingData['bookingId'];
                        String userId = bookingData['userId'];

                        if (userId.isEmpty) throw "User ID missing";
                        
                        // FIX START: Adjusted logic for driver assignment based on requireDriver flag
                        String assignedDriverValue;
                        bool isDriverAssigned = false; 

                        if (!requireDriver) {
                           assignedDriverValue = 'No Driver Required';
                        } else if (selectedDriverId == 'NO_DRIVER') {
                           assignedDriverValue = 'No Driver';
                        } else {
                           // Driver is required and a driver is selected
                           assignedDriverValue = selectedDriverId!;
                           isDriverAssigned = true;
                        }
                        
                        // FIX: Always set the main booking status to 'APPROVED'
                        const String finalStatus = 'APPROVED';

                        Map<String, dynamic> updateData = {
                          'status': finalStatus, // FIXED: Now always 'APPROVED'
                          'vehiclePlate': vehicleObj['plate'],
                          'vehicleModel': vehicleObj['model'],
                          'approvedBy': FirebaseAuth.instance.currentUser?.uid ?? 'Admin',
                          'approvalDateTime': FieldValue.serverTimestamp(),
                          'assignedDriver': assignedDriverValue,
                        };
                        
                        if (carChangeReasonController.text.isNotEmpty) {
                            updateData['vehicleChangeReason'] = carChangeReasonController.text;
                        }
                        
                        // Handle noDriverReason field cleanup/set
                        if (requireDriver && selectedDriverId == 'NO_DRIVER') {
                            updateData['noDriverReason'] = noDriverReasonController.text;
                        } else {
                             // Delete if driver is assigned OR not required
                             updateData['noDriverReason'] = FieldValue.delete();
                        }
                        // FIX END: Adjusted logic for driver assignment based on requireDriver flag


                        // 1. Update the original user booking
                        await FirebaseFirestore.instance
                            .collection('user')
                            .doc(userId)
                            .collection('bookings')
                            .doc(bookingId)
                            .update(updateData);

                        // 2. Update the document in the central approval_status collection (CONFIRMED FIX)
                        await FirebaseFirestore.instance
                            .collection('approval_status')
                            .doc(bookingId) // Assuming bookingId is the Doc ID
                            .update(updateData); 
                            
                        // 3. Create document in the driver's assigned_trip subcollection 
                        if (isDriverAssigned) {
                            // 3a. Create a base map from the original details and remove non-Firestore-safe fields
                            Map<String, dynamic> assignedTripData = Map.from(widget.bookingDetails);
                            
                            // *** CORE FIX APPLIED HERE: Remove fields added by _convertBookingDocToMap in AppDash/ApprovalPage ***
                            assignedTripData.remove('icon');
                            assignedTripData.remove('title');
                            assignedTripData.remove('subtitle1');
                            assignedTripData.remove('subtitle2');
                            assignedTripData.remove('requester');
                            assignedTripData.remove('department');
                            assignedTripData.remove('model');
                            assignedTripData.remove('plate');
                            assignedTripData.remove('pickupDate');
                            assignedTripData.remove('returnDate');
                            assignedTripData.remove('pickupDateTimeObject'); 
                            
                            // 3b. Apply the approval/assignment updates, but filter out FieldValue.delete()
                            Map<String, dynamic> updatesForDriver = Map.from(updateData);
                            updatesForDriver.removeWhere((key, value) => value == FieldValue.delete());

                            // 3c. Merge the filtered updates
                            assignedTripData.addAll(updatesForDriver);
                            
                            // 3d. Ensure the status for the driver is explicitly APPROVED
                            assignedTripData['status'] = 'APPROVED'; 
                            assignedTripData['bookingId'] = bookingId; 
                            
                            await FirebaseFirestore.instance
                                .collection('user')
                                .doc(assignedDriverValue) // Use assignedDriverValue which holds the driver ID
                                .collection('assigned_trip')
                                .doc(bookingId) 
                                .set(assignedTripData); 
                        }
                        // END OF LOGIC


                        if (mounted) {
                          Navigator.pop(dialogContext);
                          _showConfirmationDialog(
                            title: 'Booking Approved',
                            content: 'Booking has been approved successfully.', 
                          );
                        }

                      } catch (e) {
                         debugPrint('Error approving: $e'); 
                         ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error approving: $e')));
                      }
                    }
                  },
                  child: const Text('Approve', style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          }
        );
      },
    );
  }
  
  Future<void> _showConfirmationDialog({required String title, required String content}) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              // Pop the detail page, returning to the list (AppDash/ApprovalPage)
              Navigator.pop(context); 
            },
            child: const Text('OK'),
          )
        ],
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    if (widget.userRole == 'driver') {
        return const Scaffold(body: Center(child: Text("Access Denied")));
    }
    
    final String currentStatus = (bookingData['status']?.toUpperCase() ?? 'PENDING');
    final bool showApprovalInfo = (currentStatus == 'APPROVED' || currentStatus == 'COMPLETED');
    final bool showAssignedDriver = currentStatus != 'PENDING' && (bookingData['driverName'] != null && bookingData['driverName'] != 'N/A');

    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kPrimaryColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Booking Details', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
            // RESTORED: Calendar icon now opens the SuperCalendarDialogWidget
            IconButton(
              icon: const Icon(Icons.calendar_month_outlined, color: Colors.white),
              onPressed: () => showDialog(
                context: context,
                builder: (context) => const Dialog(
                  insetPadding: EdgeInsets.all(16),
                  // Using the SuperCalendarDialogWidget here
                  child: SuperCalendarDialogWidget(), 
                ),
              ),
            ),
        ],
      ),
      
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 20.0),
                  child: _buildApproverHeader(bookingData['pickupDate'], bookingData['status']),
                ),
              ),
              Container( 
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 3))
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showApprovalInfo) 
                      _buildApprovedByInfoRow(bookingData['approvedBy'], bookingData['approvalDateTime']),
                    
                    _buildInfoRow('Booking ID', bookingData['bookingId']),
                    _buildInfoRow('Requester', _requesterDisplayName),
                    _buildInfoRow('Department', _requesterDepartment),

                    _buildEditableInfoRow('Vehicle Type (Plate Number)', bookingData['model'], bookingData['plate']),
                    
                    _buildInfoRow('Pick-Up Date & Time', bookingData['pickupDate']),
                    _buildInfoRow('Return Date & Time', bookingData['returnDate']),
                    
                    _buildInfoRow('Number of Pax', bookingData['pax'].toString()),

                    _buildInfoRow('Require Driver', (bookingData['requireDriver'] == true) ? 'Yes' : 'No'),
                    
                    _buildInfoRow('Destination', bookingData['destination']),
                    _buildInfoRow('Pick-Up Location', bookingData['pickupLocation']),
                    _buildInfoRow('Return Location', bookingData['returnLocation']),
                    
                    _buildInfoRow('Estimated KM', bookingData['estimatedKm']), 
                    
                    _buildInfoRow('Purpose of Booking', bookingData['purpose']),
                    
                    // The document section now triggers the pop-up dialog
                    _buildDownloadableInfoRow('Supported Document', bookingData['uploadedDocName'], bookingData['uploadedDocumentBase64']),
                    
                    if (showAssignedDriver)
                      _buildInfoRow('Approved Driver', bookingData['driverName']),
                    
                    _buildHighlightedInfoRow('Reason for Rejection', bookingData['rejectionReason'], kRejectColor),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(16.0),
        child: _buildApproverActionButtons(),
      ),
    );
  }

  Widget _buildApproverHeader(String? pickupDate, String? status) {
    final dateParts = (pickupDate ?? 'N/A • N/A').split('•');
    final date = dateParts[0].trim();
    final time = dateParts.length > 1 ? dateParts[1].trim() : '';
    
    final String currentStatus = (status?.toUpperCase() ?? 'N/A');
    final Color statusColor = _statusColor(currentStatus);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(date, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: kPrimaryColor)),
                const SizedBox(height: 4),
                Text(time, style: TextStyle(fontSize: 16, color: Colors.grey[700])),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(currentStatus, style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 8),
              _buildPhoneIconButton(),
            ],
          ),
        ],
      ),
    );
  }

  // FIXED: Phone icon color is kPrimaryColor and fixed null safety issue.
  Widget _buildPhoneIconButton() {
    final String? phoneNumber = _requesterPhoneNumber;
    final bool hasRequesterNumber = phoneNumber != null && phoneNumber.trim().isNotEmpty;
    // FIX APPLIED HERE: Use the local non-nullable variable 'phoneNumber' for the true branch
    final String requesterNumberDisplay = hasRequesterNumber ? phoneNumber : 'N/A (Not set)';
    
    return PopupMenuButton<CallOption>(
      onSelected: (result) => _onCallOptionSelected(context, result),
      itemBuilder: (BuildContext context) => <PopupMenuEntry<CallOption>>[
        // Requester's Phone Number
        PopupMenuItem<CallOption>(
          value: CallOption.requester,
          child: ListTile(
            leading: const Icon(Icons.person),
            title: const Text('Call Requester'),
            // Display number or N/A with appropriate color
            subtitle: Text(
              requesterNumberDisplay, 
              style: TextStyle(color: hasRequesterNumber ? kPrimaryColor : kRejectColor)
            ),
            // Add a call icon on the right if number is present
            trailing: hasRequesterNumber ? const Icon(Icons.call, color: kApprovedColor) : null,
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ),
        
        const PopupMenuDivider(), 

        // Admin Phone Number (Existing)
        PopupMenuItem<CallOption>(
          value: CallOption.admin,
          child: ListTile(
            leading: const Icon(Icons.support_agent, color: kRejectColor),
            title: const Text('Call Admin'),
            subtitle: const Text(AppActions.adminPhoneNumber),
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ),
      ],
      offset: const Offset(-20, 50), 
      child: Container(
        padding: const EdgeInsets.all(8),
        // Icon color is always kPrimaryColor as an admin number is always available
        child: const Icon(Icons.phone_rounded, color: kPrimaryColor, size: 24),
      ),
    );
  }

  Widget _buildEditableInfoRow(String title, String? model, String? plate) {
    final String value = '${model ?? 'N/A'} (${plate ?? 'N/A'})';
    return _buildBaseInfoRow(title, value);
  }

  Widget _buildInfoRow(String title, String? value) {
    if (value == null || value == 'N/A' || value.trim().isEmpty) {
      if(title != 'Department' && title != 'Requester') return const SizedBox.shrink();
    }
    return _buildBaseInfoRow(title, value ?? 'N/A');
  }

  Widget _buildBaseInfoRow(String title, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 16, color: Color(0xFF2E3A59))),
          const Divider(height: 16),
        ],
      ),
    );
  }
  
  // MODIFIED: Takes base64Data and triggers the pop-up dialog
  Widget _buildDownloadableInfoRow(String title, String? docName, String? base64Data) {
    if (docName == null || docName == 'N/A' || docName.trim().isEmpty) {
      return _buildInfoRow(title, 'No Document Uploaded');
    }
    
    // Determine icon based on document presence/type for visual cue
    IconData icon = Icons.description;
    if (_getDocumentType(docName) == DocumentType.image) icon = Icons.image;
    if (_getDocumentType(docName) == DocumentType.pdf) icon = Icons.picture_as_pdf;
    
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
          const SizedBox(height: 4),
          InkWell(
            // When the user taps the document name, show the action dialog
            onTap: () => _showDocumentContentDialog(context, docName, base64Data), 
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: kPrimaryColor, size: 20),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    docName,
                    style: const TextStyle(fontSize: 16, color: kPrimaryColor, decoration: TextDecoration.underline, fontWeight: FontWeight.w500),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.open_in_new, color: kPrimaryColor, size: 18), 
              ],
            ),
          ),
          const Divider(height: 16),
        ],
      ),
    );
  }

  Widget _buildHighlightedInfoRow(String title, String? value, Color textColor) {
    if (value == null || value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontSize: 16, color: textColor, fontWeight: FontWeight.w500)),
          const Divider(height: 16),
        ],
      ),
    );
  }
  
  Widget _buildApprovedByInfoRow(String? approvedBy, String? approvalDateTime) {
    if (approvedBy == null || approvedBy.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: kApprovedColor.withOpacity(0.05),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: kApprovedColor.withOpacity(0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('APPROVAL DETAILS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: kApprovedColor)),
            const Divider(height: 12, color: Colors.transparent),
            Text('Approved by: $approvedBy', style: const TextStyle(fontSize: 15, color: kApprovedColor)),
            const SizedBox(height: 4),
            Text('Date: ${approvalDateTime ?? 'N/A'}', style: const TextStyle(fontSize: 15, color: kApprovedColor)),
          ],
        ),
      ),
    );
  }

  Widget _buildApproverActionButtons() {
    final String currentStatus = (bookingData['status']?.toUpperCase() ?? 'PENDING');
    
    if (currentStatus == 'PENDING') {
      // Driver selection is only disabled if driver is required AND drivers are loading
      final bool disableApprove = (bookingData['requireDriver'] == true) && _isLoadingDrivers;

      return Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              icon: const Icon(Icons.check_circle, size: 18),
              label: const Text('Approve'),
              onPressed: disableApprove ? null : _showApproveDialog, // Disable if conditions met
              style: ElevatedButton.styleFrom(
                backgroundColor: kApprovedColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: ElevatedButton.icon(
              icon: const Icon(Icons.cancel, size: 18),
              label: const Text('Reject'),
              onPressed: _showRejectDialog,
              style: ElevatedButton.styleFrom(
                backgroundColor: kRejectColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      );
    }
    
    return const SizedBox.shrink();
  }
}

// =========================================================
// 3. SUPER CALENDAR WIDGET (Included for completeness)
// =========================================================

class SuperCalendarDialogWidget extends StatefulWidget {
  const SuperCalendarDialogWidget({super.key});

  @override
  State<SuperCalendarDialogWidget> createState() => _SuperCalendarDialogWidgetState();
}

class _SuperCalendarDialogWidgetState extends State<SuperCalendarDialogWidget> {
  final PageController _pageController = PageController(initialPage: 120);
  final DateTime _baseMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  static const _monthNames = <String>[
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  Map<int, List<SuperBooking>> _bookingsByDaySuper = {}; 
  List<SuperBooking>? _bookingsForSelectedDateSuper;
  DateTime? _selectedDateSuper;
  bool _isLoadingSuper = true; 

  @override
  void initState() {
    super.initState();
    _fetchSuperBookings(_monthForPage(_pageController.initialPage));
  }

  DateTime _monthForPage(int page) => DateTime(_baseMonth.year, _baseMonth.month + (page - 120), 1);

  // MODIFIED: Filtered to only show 'APPROVED' or 'ASSIGNED' bookings
  Future<void> _fetchSuperBookings(DateTime month) async {
    if (!mounted) return;
    setState(() => _isLoadingSuper = true);

    try {
      // Fetch all bookings across all users for the calendar view
      final snapshot = await FirebaseFirestore.instance
          .collectionGroup('bookings')
          .get(); 

      final newBookingsByDay = <int, List<SuperBooking>>{};
      final userIds = <String>{};
      final validDocs = <QueryDocumentSnapshot<Map<String, dynamic>>>[];

      for (var doc in snapshot.docs) {
        final data = doc.data();
        dynamic pDate = data['pickupDateTime'];
        DateTime? dt;
        if(pDate is Timestamp) dt = pDate.toDate();
        if(pDate is String) dt = DateTime.tryParse(pDate);

        if (dt == null || dt.month != month.month || dt.year != month.year) continue;

        final status = (data['status'] as String? ?? 'PENDING').toUpperCase();
        
        // Filter to include only 'APPROVED' bookings
        if (status != 'APPROVED') continue;

        validDocs.add(doc);
        final uid = data['userId'] as String?;
        if (uid != null && uid.isNotEmpty) userIds.add(uid);
      }

      Map<String, dynamic> userDetails = {};
      if (userIds.isNotEmpty) {
        // Firestore 'in' query supports up to 10 items, so chunking is necessary
        final chunks = userIds.toList();
        for (var i = 0; i < chunks.length; i += 10) {
           final end = (i + 10 < chunks.length) ? i + 10 : chunks.length;
           final subList = chunks.sublist(i, end);
           
           final userSnap = await FirebaseFirestore.instance
              .collection('user')
              .where(FieldPath.documentId, whereIn: subList)
              .get();
           
           for (var uDoc in userSnap.docs) {
             userDetails[uDoc.id] = uDoc.data();
           }
        }
      }

      for (var doc in validDocs) {
        final booking = Booking.fromFirestore(doc.data());
        final userData = userDetails[booking.userId];
        
        final superB = SuperBooking(
          booking: booking,
          requesterName: userData?['name'] ?? booking.userId,
          requesterDepartment: userData?['department'] ?? 'N/A',
        );

        final day = booking.pickupDateTime.day;
        newBookingsByDay.putIfAbsent(day, () => []).add(superB);
      }
      
      if (mounted) {
        setState(() {
          _bookingsByDaySuper = newBookingsByDay;
          _isLoadingSuper = false;
          _selectedDateSuper = null;
          _bookingsForSelectedDateSuper = null;
        });
      }

    } catch (e) {
      debugPrint("Error fetching super calendar: $e");
      if (mounted) setState(() => _isLoadingSuper = false);
    }
  }

  void _onDateTappedSuper(DateTime month, int day) {
    setState(() {
      _selectedDateSuper = DateTime(month.year, month.month, day);
      _bookingsForSelectedDateSuper = _bookingsByDaySuper[day];
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      constraints: BoxConstraints(
         maxHeight: MediaQuery.of(context).size.height * 0.8,
      ),
      decoration: BoxDecoration(
        color: kBackgroundColor,
        borderRadius: BorderRadius.circular(18),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min, 
          children: [
              SizedBox(
                height: 380, // Grid height
                child: PageView.builder(
                  controller: _pageController,
                  onPageChanged: (page) => _fetchSuperBookings(_monthForPage(page)),
                  itemBuilder: (context, page) {
                    final month = _monthForPage(page);
                    return Column(
                      children: [
                        _monthHeader(month),
                        const SizedBox(height: 8),
                        _weekHeader(),
                        const SizedBox(height: 8),
                        Expanded(child: _monthGridSuper(month)),
                      ],
                    );
                  },
                ),
              ),
              const Divider(),
              _buildSuperCalendarDetails(),
          ],
        ),
      ),
    );
  }

  Widget _monthHeader(DateTime month) {
    final title = '${_monthNames[month.month - 1]} ${month.year}';
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: kPrimaryColor), onPressed: () => _pageController.previousPage(duration: const Duration(milliseconds: 200), curve: Curves.easeOut)),
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: kPrimaryDarkColor)),
        IconButton(icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18, color: kPrimaryColor), onPressed: () => _pageController.nextPage(duration: const Duration(milliseconds: 200), curve: Curves.easeOut)),
      ],
    );
  }

  Widget _weekHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: ['Sun','Mon','Tue','Wed','Thu','Fri','Sat'].map((d) => 
        Text(d, style: const TextStyle(color: Color(0xFF8B97A6), fontWeight: FontWeight.bold, fontSize: 13))).toList(),
    );
  }

  Widget _monthGridSuper(DateTime month) {
    if (_isLoadingSuper) return const Center(child: CircularProgressIndicator(color: kPrimaryColor));

    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    final firstWeekday = DateTime(month.year, month.month, 1).weekday % 7;
    final totalCells = ((firstWeekday + daysInMonth + 6) ~/ 7) * 7;

    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      itemCount: totalCells,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, crossAxisSpacing: 8, mainAxisSpacing: 8),
      itemBuilder: (_, i) {
        final day = i - firstWeekday + 1;
        if (day < 1 || day > daysInMonth) return const SizedBox();

        final isSelected = _selectedDateSuper?.day == day && _selectedDateSuper?.month == month.month;
        final bookings = _bookingsByDaySuper[day];
        final hasBookings = bookings != null && bookings.isNotEmpty;

        Color borderColor = kBorder;
        double borderWidth = 1.0;

        if (hasBookings) {
            // Since we only fetch APPROVED or ASSIGNED bookings, the day will always be marked with a blue border.
            borderColor = kPrimaryColor;
            borderWidth = 2.0;
        }
        if (isSelected) {
            borderColor = kPrimaryColor;
            borderWidth = 2.0;
        }

        return GestureDetector(
          onTap: () => _onDateTappedSuper(month, day),
          child: Container(
            decoration: BoxDecoration(
                color: isSelected ? kPrimaryColor : Colors.transparent, 
                borderRadius: BorderRadius.circular(8), 
                border: Border.all(color: borderColor, width: borderWidth)
            ),
            alignment: Alignment.center,
            child: Text('$day', style: TextStyle(color: isSelected ? Colors.white : kPrimaryDarkColor, fontWeight: FontWeight.w700)),
          ),
        );
      },
    );
  }

  Widget _buildSuperCalendarDetails() {
    if (_selectedDateSuper == null) {
      return const Padding(padding: EdgeInsets.all(16.0), child: Center(child: Text("Select a date to see bookings", style: TextStyle(color: Colors.grey))));
    }
    
    final bookings = _bookingsForSelectedDateSuper;
    
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Column(
        children: [
          Text(DateFormat('dd MMM yyyy').format(_selectedDateSuper!), style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimaryDarkColor, fontSize: 16)),
          const SizedBox(height: 10),
          if (bookings != null && bookings.isNotEmpty) ...bookings.map((sb) {
            final b = sb.booking;
            return Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: kBorder)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(b.vehiclePlate, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: kPrimaryDarkColor)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        // Status color is now correctly green for APPROVED, as fixed in _statusColor
                        decoration: BoxDecoration(color: _statusColor(b.status), borderRadius: BorderRadius.circular(12)), 
                        child: Text(b.status, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                    ],
                  ),
                  const Divider(height: 16),
                  _buildDetailRow(Icons.person_outline, 'Req:', '${sb.requesterName} (${sb.requesterDepartment})'),
                  _buildDetailRow(Icons.directions_car_outlined, 'Vehicle:', b.vehicleModel),
                  _buildDetailRow(Icons.access_time, 'Time:', '${_formatTimeFromObject(b.pickupDateTime)} - ${_formatTimeFromObject(b.returnDateTime)}'),
                ], 
              ),
            );
          })
          else const Text('No bookings for this date', style: TextStyle(color: Colors.black54)),
        ],
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Colors.grey[700]),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                text: '$title ',
                style: TextStyle(color: Colors.grey[700], fontWeight: FontWeight.bold),
                children: [TextSpan(text: value, style: const TextStyle(color: kPrimaryDarkColor, fontWeight: FontWeight.normal))],
              ),
            ),
          ),
        ],
      ),
    );
  }
}