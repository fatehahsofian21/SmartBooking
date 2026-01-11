import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:smartbooking/DriTrip.dart'; 
import 'dart:convert'; 
import 'dart:typed_data'; 
import 'package:url_launcher/url_launcher.dart'; 
import 'package:flutter/foundation.dart' show kIsWeb; 
import 'package:share_plus/share_plus.dart'; 
import 'dart:io' if (dart.library.html) 'dart:typed_data'; 
import 'package:path_provider/path_provider.dart' if (dart.library.html) 'package:path_provider/path_provider.dart';
import 'package:firebase_auth/firebase_auth.dart'; // Import for current driver UID
// REMOVED: import 'package:flutter_rating_bar/flutter_rating_bar.dart';

// --- Brand Guideline Colors ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);
const Color kApprovedColor = kPrimaryColor; 
const Color kRejectColor = Color(0xFFdc3545);
const Color kPending = Color(0xFFF39F21);
const Color kWarning = Color(0xFFA82525);
const Color kPrimaryDarkColor = Color.fromARGB(255, 24, 42, 94);
const Color kBorder = Color(0xFFCFD6DE);
const Color kCompletedColor = Color(0xFF28a745); 


Color _statusColor(String status) {
  switch (status.toUpperCase()) {
    case 'APPROVED':
    case 'ASSIGNED':
      return kApprovedColor; 
    case 'COMPLETED':
    case 'COMPLETE': 
      return kCompletedColor; 
    case 'ONGOING': // Status when a trip has physically started.
      return kPrimaryColor;
    case 'REJECTED':
      return kRejectColor; 
    case 'PENDING':
      return kPending; 
    default:
      return Colors.grey;
  }
}

enum CallOption { requester, admin }
enum DocumentType { image, pdf, other, none }

// MODIFIED: Data model for Admin contact details, focusing on callable and display number
class AdminContact {
  final String name;
  final String callableNumber; // The number to dial (Office No)
  final String displayDetail;  // The string to display in the subtitle (e.g., "Office No: [num]")

  AdminContact({required this.name, required this.callableNumber, required this.displayDetail});
}

class DriverActions {
  // REMOVED: static const String adminPhoneNumber = '0322221111';

  static Future<void> callNumber(String phoneNumber) async {
    final String cleanNumber = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), ''); 
    final Uri launchUri = Uri(scheme: 'tel', path: cleanNumber);
    
    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri);
    } else {
      debugPrint('Could not launch $phoneNumber');
    }
  }

  static Future<void> callRequester(String phoneNumber) async {
    debugPrint('Attempted to call Requester at $phoneNumber.');
    await callNumber(phoneNumber);
  }

  // MODIFIED: Fetch admin list, determine best number for calling and display, and return the list
  static Future<List<AdminContact>> getAdminContacts() async {
      List<AdminContact> admins = [];
      try {
        final snapshot = await FirebaseFirestore.instance
            .collection('user')
            .where('role', isEqualTo: 'approval') // Changed from 'admin' to 'approval' based on image
            .get();
        
        for (var doc in snapshot.docs) {
          final data = doc.data();
          // Safely get values, converting any type (int/double) to String
          final name = data['name']?.toString() ?? 'Admin';
          final officeNo = data['officeNo']?.toString() ?? '';
          final phone = data['phoneNumber']?.toString() ?? ''; 
          
          String finalCallableNumber = '';
          String finalDisplayDetail = '';

          // Apply the user's logic: "take the office no number if doont jave take phone number"
          if (officeNo.isNotEmpty && officeNo != 'N/A' && officeNo != '-') {
              // Admin has Office No, use it as the primary contact
              finalCallableNumber = officeNo;
              finalDisplayDetail = 'Office No: $officeNo';
          } else if (phone.isNotEmpty && phone != 'N/A' && phone != '-') {
              // Admin does NOT have Office No, use Mobile No as the fallback contact
              finalCallableNumber = phone;
              finalDisplayDetail = 'Mobile No: $phone';
          } else {
              // No usable number for this admin, skip
              continue;
          }

          admins.add(AdminContact(name: name, callableNumber: finalCallableNumber, displayDetail: finalDisplayDetail));
        }
      } catch (e) {
        debugPrint('Error fetching admin contacts: $e');
      }
      return admins;
  }

  // MODIFIED: Show dialog to choose an admin to call
  static Future<void> callAdmin(BuildContext context) async {
    final admins = await getAdminContacts();
    
    if (admins.isEmpty) {
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No admin contact information available.')));
      return;
    }
    
    // Show dialog to choose an admin to call
    // ignore: use_build_context_synchronously
    await showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Call Administrator'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: admins.length,
              itemBuilder: (context, index) {
                final admin = admins[index];
                
                return ListTile(
                  title: Text(admin.name),
                  // Display the determined office or mobile number
                  subtitle: Text(admin.displayDetail), 
                  trailing: const Icon(Icons.call, color: kApprovedColor),
                  onTap: () {
                    Navigator.pop(dialogContext); // Close dialog
                    callNumber(admin.callableNumber);
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel', style: TextStyle(color: kRejectColor)),
            ),
          ],
        );
      },
    );
    
    debugPrint('Attempted to call Admin.');
  }
}

// FIX: Removed logic from here, as it's confusing and re-implemented dynamically in _calculateEffectiveFields
Map<String, dynamic> enrichBookingData(Map<String, dynamic> booking) {
  // Use non-null original locations as base
  final originalPickup = booking['pickupLocation'] ?? 'N/A';
  final originalDestination = booking['destination'] ?? 'N/A';
  final originalReturnLocation = booking['returnLocation'] ?? originalPickup; 

  final initialStatus = (booking['status'] ?? 'PENDING').toString().toUpperCase();

  return {
    ...booking,
    // Store original locations and times for easy retrieval in effective field calculation
    'originalPickupLocation': originalPickup, 
    'originalDestination': originalDestination,
    'originalReturnLocation': originalReturnLocation,
    'originalPickupDateTime': booking['pickupDateTime'],
    'originalReturnDateTime': booking['returnDateTime'],
    
    'rawPickupDate': booking['pickupDateTime'], 
    'requester': booking['requesterName'] ?? booking['requester'] ?? 'Loading...', 
    'requesterPhone': booking['requesterPhone'] ?? booking['phoneNumber'] ?? 'N/A',
    'approvalDateTime': booking['approvalDateTime'] ?? booking['approvedDateTime'],
    'approvedBy': booking['approverName'] ?? booking['approvedBy'], 
    'estimatedKm': booking['estimatedKm']?.toString() ?? 'N/A', // Ensure it's string
    'uploadedDocumentName': booking['uploadedDocumentName'] ?? booking['uploadedDocName'],
    'uploadedDocumentBase64': booking['uploadedDocumentBase64'],
    'department': booking['department'] ?? 'N/A',
    'model': booking['model'] ?? booking['vehicleModel'] ?? 'N/A',
    'plate': booking['plate'] ?? booking['vehiclePlate'] ?? 'N/A',
    'pax': booking['pax'] ?? 0,
    'purpose': booking['purpose'] ?? 'N/A',
    'rejectionReason': booking['rejectionReason'],
    'userId': booking['userId'] ?? booking['userID'],
    'bookingId': booking['bookingId'] ?? 'N/A',
    'assignedDriver': booking['assignedDriver'], // Ensure assignedDriver ID is preserved
    'status': (() {
      final rawStatus = initialStatus;
      if (rawStatus == 'ASSIGNED') return 'APPROVED';
      if (rawStatus == 'IN_PROGRESS') return 'ONGOING';
      return rawStatus;
    })(),
    // These initial effective fields will be overwritten in initState
    'effectivePickupLocation': originalPickup,
    'effectiveDestination': originalDestination,
    'effectivePickupDateTime': booking['pickupDateTime'], 
  };
}

class DriBookingDetailPage extends StatefulWidget {
  final Map<String, dynamic> bookingDetails;

  const DriBookingDetailPage({
    super.key,
    required this.bookingDetails,
  });

  @override
  State<DriBookingDetailPage> createState() => _DriBookingDetailPageState();
}

enum StartTripState {
  canStart,             
  lateWithConfirmation, 
  cannotStart,          
}

class _DriBookingDetailPageState extends State<DriBookingDetailPage> {
  late final Map<String, dynamic> bookingData;
  // FIX 1: New state variables for real-time status/location
  String _currentStatus = 'Loading...';
  String _effectivePickupLocation = 'Loading...';
  String _effectiveDestination = 'Loading...';
  dynamic _effectivePickupDateTimeRaw;
  
  // FIX: Use 'requester' from enriched data
  String _displayRequesterName = 'Loading...'; 
  String _estimatedKm = 'N/A';
  String? _uploadedDocName;
  String? _uploadedDocumentBase64;
  String? _requesterPhoneNumber; 
  
  static const Duration _maxLateTolerance = Duration(hours: 1); 
  bool _hasSubmittedDriverFeedback = false; 
  Map<String, dynamic>? _submittedFeedbackData; // ⭐️ To hold the submitted data
  bool _showFeedbackDetails = true; // ⭐️ Toggle state for show/hide, set to true by default for visibility

  // FIX 5: New Centralized logic to calculate effective fields based on a given status
  Map<String, dynamic> _calculateEffectiveFields(String newStatus, Map<String, dynamic> baseData) {
      final statusUpper = newStatus.toUpperCase();
      final isOngoing = (statusUpper == 'ONGOING');
      
      // Get the *Original* locations from the base data (the enriched booking document)
      final originalPickup = baseData['originalPickupLocation'] ?? 'N/A';
      final originalDestination = baseData['originalDestination'] ?? 'N/A';
      final originalReturnLocation = baseData['originalReturnLocation'] ?? originalPickup; // Return location is usually original pickup
      
      // Get the *Original* times
      final originalPickupTime = baseData['originalPickupDateTime'];
      final originalReturnTime = baseData['originalReturnDateTime'];


      return {
          'status': newStatus,
          // If ONGOING, the effective pickup is the original destination
          'effectivePickupLocation': isOngoing ? originalDestination : originalPickup,
          // If ONGOING, the effective destination is the original return location
          'effectiveDestination': isOngoing ? originalReturnLocation : originalDestination,
          // If ONGOING, the effective time is the original return time
          'effectivePickupDateTimeRaw': isOngoing ? originalReturnTime : originalPickupTime,
      };
  }

  @override
  void initState() {
    super.initState();
    bookingData = enrichBookingData(widget.bookingDetails); 
    
    // FIX 2: Initialize state variables with enriched data
    final initialStatus = (bookingData['status'] ?? 'N/A').toString().toUpperCase();
    final initialEffectiveFields = _calculateEffectiveFields(initialStatus, bookingData);
    
    _currentStatus = initialStatus;
    _effectivePickupLocation = initialEffectiveFields['effectivePickupLocation'];
    _effectiveDestination = initialEffectiveFields['effectiveDestination'];
    _effectivePickupDateTimeRaw = initialEffectiveFields['effectivePickupDateTimeRaw'];

    _estimatedKm = bookingData['estimatedKm']?.toString() ?? 'N/A';
    _uploadedDocName = bookingData['uploadedDocumentName'] ?? bookingData['uploadedDocName'] ?? 'N/A';
    _uploadedDocumentBase64 = bookingData['uploadedDocumentBase64'];
    
    // ---------------------------------------------------------------------
    // FIX: Core fix to ensure name/phone are fetched from the 'user' collection
    // ---------------------------------------------------------------------
    final userId = bookingData['userId'];

    if (userId != null && userId.toString().isNotEmpty) {
       _displayRequesterName = 'Loading...'; 
       _requesterPhoneNumber = null; 
       _fetchRequesterDetails(); 
    } else {
       _displayRequesterName = bookingData['requester'] ?? 'N/A';
       _requesterPhoneNumber = bookingData['requesterPhone'] ?? 'N/A';
    }
    // ---------------------------------------------------------------------
    // FIX END
    // ---------------------------------------------------------------------
    
    // Check for existing feedback/complaint by the driver
    if (_currentStatus == 'COMPLETED' || _currentStatus == 'COMPLETE') { 
       _checkExistingDriverFeedback();
    }
    
    // FIX 3: Fetch real-time status to override stale navigation data
    _fetchRealtimeTripStatus();
  }
  
  // FIX 4: Updated function to fetch real-time status
  Future<void> _fetchRealtimeTripStatus() async {
      final String? bookingId = bookingData['bookingId'];
      if (bookingId == null || bookingId == 'N/A') return;
      
      try {
        final doc = await FirebaseFirestore.instance.collection('trip_status').doc(bookingId).get();
        if (doc.exists && mounted) {
            final data = doc.data();
            final String newStatus = (data?['status'] ?? _currentStatus).toString().toUpperCase();
            
            // Only update if the new status is APPROVED, ONGOING, or COMPLETED
            if (['APPROVED', 'ASSIGNED', 'ONGOING', 'COMPLETED', 'COMPLETE'].contains(newStatus)) {
                
                // Re-run the effective fields calculation based on the *original* booking data
                // and the *real-time* status fetched from trip_status.
                final updatedFields = _calculateEffectiveFields(newStatus, bookingData);

                setState(() {
                    _currentStatus = newStatus;
                    _effectivePickupLocation = updatedFields['effectivePickupLocation'];
                    _effectiveDestination = updatedFields['effectiveDestination'];
                    _effectivePickupDateTimeRaw = updatedFields['effectivePickupDateTimeRaw'];
                });

                // Also update bookingData for subsequent logic checks (like _getStartTripState)
                bookingData['status'] = newStatus; 
                bookingData['effectivePickupDateTime'] = updatedFields['effectivePickupDateTimeRaw'];
            }
        }
      } catch (e) {
        debugPrint('Error fetching realtime status: $e');
      }
  }

  // ⭐️ MODIFIED FUNCTION: Check and store submitted feedback ⭐️
  Future<void> _checkExistingDriverFeedback() async {
     final String? bookingId = bookingData['bookingId'];
     final User? currentUser = FirebaseAuth.instance.currentUser;

     if (bookingId == null || currentUser == null) return;
     
     try {
       final doc = await FirebaseFirestore.instance
           .collection('driver_feedback_complaint') // Check the new collection
           .doc(bookingId)
           .get();
        
        if (mounted) {
          setState(() {
            final data = doc.data();
            // Check for driver's UID within the document's structure if it exists
            if (doc.exists && (data?['driverId'] == currentUser.uid)) {
                _hasSubmittedDriverFeedback = true;
                _submittedFeedbackData = data; // Store the data
                _showFeedbackDetails = true;
            } else {
                _hasSubmittedDriverFeedback = false;
                _submittedFeedbackData = null;
            }
          });
        }
     } catch (e) {
        debugPrint('Error checking driver feedback: $e');
     }
  }

  // =========================================================================
  // FINAL FIX: MODIFIED Method to sync status update to all Firestore locations
  // =========================================================================
  Future<void> _syncStatusToFirestore(String newStatus) async {
    // This is the user's UID (Requester ID)
    final String? userId = bookingData['userId']; 
    // This is the global booking ID
    final String? bookingId = bookingData['bookingId'];
    // This is the document ID for the booking within the requester's and driver's subcollections
    final String? personalDocId = widget.bookingDetails['docId']; 
    // This is the driver's document ID (Staff ID) in the /user collection
    final String? assignedDriverId = bookingData['assignedDriver'];

    if (userId == null || bookingId == null || bookingId == 'N/A' || personalDocId == null || assignedDriverId == null) {
      debugPrint('Sync Error: Missing critical IDs. Aborting sync.');
      return;
    }

    try {
      WriteBatch batch = FirebaseFirestore.instance.batch();

      // 1. Update the global trip_status collection 
      DocumentReference globalRef = FirebaseFirestore.instance.collection('trip_status').doc(bookingId);
      if ((await globalRef.get()).exists) {
        batch.update(globalRef, {'status': newStatus, 'statusTimestamp': FieldValue.serverTimestamp()});
      }

      // 2. Update the user's personal 'bookings' collection (Requester's View - REQUIRED)
      DocumentReference userBookingRef = FirebaseFirestore.instance.collection('user').doc(userId).collection('bookings').doc(personalDocId);
      // It is assumed the requester's doc ID is the UID (or known key)
      if ((await userBookingRef.get()).exists) { 
         batch.update(userBookingRef, {'status': newStatus});
      } else {
         debugPrint('WARNING: Requester bookings doc not found. Path: /user/$userId/bookings/$personalDocId');
      }
      
      // 3. Update the driver's assigned_trip subcollection (Driver's View - REQUIRED)
      DocumentReference driverRef = FirebaseFirestore.instance.collection('user').doc(assignedDriverId).collection('assigned_trip').doc(personalDocId);
      if ((await driverRef.get()).exists) {
          batch.update(driverRef, {'status': newStatus}); 
      } else {
          debugPrint('WARNING: Driver assigned_trip doc not found. Path: /user/$assignedDriverId/assigned_trip/$personalDocId');
      }

      // 4. Update the approval_status collection (Admin/Approval View - REQUIRED)
      DocumentReference approvalRef = FirebaseFirestore.instance.collection('approval_status').doc(bookingId);
      if ((await approvalRef.get()).exists) {
         batch.update(approvalRef, {'status': newStatus, 'statusTimestamp': FieldValue.serverTimestamp()});
      } else {
          debugPrint('WARNING: Approval_status doc not found. Path: /approval_status/$bookingId');
      }


      await batch.commit();
      
      if (mounted) {
        // Recalculate and update local state after successful batch commit
        final updatedFields = _calculateEffectiveFields(newStatus, bookingData);
        setState(() {
          _currentStatus = newStatus; 
          _effectivePickupLocation = updatedFields['effectivePickupLocation'];
          _effectiveDestination = updatedFields['effectiveDestination'];
          _effectivePickupDateTimeRaw = updatedFields['effectivePickupDateTimeRaw'];
          bookingData['status'] = newStatus;
          bookingData['effectivePickupDateTime'] = updatedFields['effectivePickupDateTimeRaw'];
        });
      }
      debugPrint('Firestore Sync Success: $newStatus');
    } catch (e) {
      debugPrint('Firestore Sync Failure: $e');
    }
  }

  String? _formatTimestamp(dynamic item) {
    if (item == null) return null;
    
    DateTime? date;

    if (item is Timestamp) {
      date = item.toDate();
    } else if (item is String) {
      date = DateTime.tryParse(item);
    } 

    if (date != null) {
      String day = date.day.toString(); 
      String month = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][date.month - 1];
      String year = date.year.toString();
      String weekday = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'][date.weekday - 1];
      
      String timeStr = _formatTime(date); 
      
      return "$day $month $year ($weekday) • $timeStr";
    }

    return item.toString();
  }
  
  String _formatTime(DateTime dt) {
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, "0");
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $ampm';
  }

  // Helper to safely get DateTime for StartTripState calculation
  DateTime? _getPickupDateTime() {
    // FIX 5: Use the dynamic state variable
    final status = _currentStatus;
    final rawData = _effectivePickupDateTimeRaw; 
    debugPrint('[DATE PARSING] Raw Data: $rawData, Status: $status');

    if (rawData != null) {
      if (rawData is Timestamp) {
        return rawData.toDate(); 
      } else if (rawData is String) {
        final parsed = DateTime.tryParse(rawData);
        if (parsed != null) return parsed;
      }
      // If it's already a DateTime (though rare from Firestore)
      if (rawData is DateTime) return rawData;
    }
    
    return null;
  }
  
  StartTripState _getStartTripState() {
    // FIX 6: Use the dynamic state variable
    final currentStatus = _currentStatus;
    
    // ⭐️ FIX: Status check for starting trip now includes ONGOING ⭐️
    if (!(currentStatus == 'APPROVED' || currentStatus == 'ONGOING' || currentStatus == 'ASSIGNED')) {
      return StartTripState.cannotStart;
    }

    final pickupDateTime = _getPickupDateTime();
    if (pickupDateTime == null) {
      return StartTripState.cannotStart;
    }
    
    final now = DateTime.now();
    
    // Check if the scheduled time is for today
    if (pickupDateTime.year != now.year || pickupDateTime.month != now.month || pickupDateTime.day != now.day) {
      // Allow starting if the status is ONGOING (meaning the first leg was completed on a previous day)
      if (currentStatus == 'ONGOING') {
          return StartTripState.canStart;
      }
      return StartTripState.cannotStart;
    }
    
    // Check for late start (over 1 hour past scheduled time)
    final Duration timeDifference = now.difference(pickupDateTime);
    if (timeDifference > _maxLateTolerance) {
        return StartTripState.cannotStart;
    }

    // Trip is APPROVED/ASSIGNED (Outbound) or ONGOING (Return)
    if (now.isBefore(pickupDateTime)) {
      // It's before the scheduled time
      return StartTripState.canStart;
    } else {
      // It's past the scheduled time, but within the 1-hour late tolerance
      return StartTripState.lateWithConfirmation;
    }
  }
  
  int _calculateLateMinutes() {
    final pickupDateTime = _getPickupDateTime();
    if (pickupDateTime == null) return 0;
    final now = DateTime.now();
    final difference = now.difference(pickupDateTime);
    if (difference.isNegative) return 0;
    return difference.inMinutes.clamp(0, _maxLateTolerance.inMinutes);
  }

  void _showLateStartConfirmationDialog(int lateMinutes) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        const baseTextStyle = TextStyle(fontSize: 15, color: Colors.black);
        final boldTextStyle = baseTextStyle.copyWith(fontWeight: FontWeight.bold);
        // FIX 7: Use the dynamic state variable
        final currentStatus = _currentStatus;
        final isReturnTrip = currentStatus == 'ONGOING';

        final String minuteText = lateMinutes <= 0 
            ? 'less than a minute' 
            : (lateMinutes == 1 ? '1 minute' : '$lateMinutes minutes');

        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          title: Row( 
            children: const [
              Icon(Icons.info_outline, color: kWarning),
              SizedBox(width: 8),
              Expanded( 
                child: Text(
                  'Late Start Confirmation', 
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: RichText(
            text: TextSpan(
              style: baseTextStyle,
              children: <TextSpan>[
                const TextSpan(text: 'You are currently '),
                TextSpan(text: minuteText, style: boldTextStyle),
                TextSpan(text: ' late for the scheduled ${isReturnTrip ? 'return trip' : 'pickup'}.\n\nAre you sure you want to start navigation now?'),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel', style: TextStyle(color: kRejectColor)),
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
            TextButton(
              // FIX: Button label reflects the current action
              child: Text(isReturnTrip ? 'Start Return Trip' : 'Start Trip', style: const TextStyle(color: kApprovedColor, fontWeight: FontWeight.bold)),
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                // FIX: Removed premature status update. Just navigate. DriTripPage handles the status update.
                if (mounted) {
                   Navigator.push(context, MaterialPageRoute(builder: (context) => DriTripPage(tripDetails: bookingData)));
                }
              },
            ),
          ],
        );
      },
    );
  }

  String _getStartTripErrorReason() {
    // FIX 8: Use the dynamic state variable
    final currentStatus = _currentStatus;
    final pickupDateTime = _getPickupDateTime();
    
    // ⭐️ FIX: Status message updated to reflect ONGOING ⭐️
    if (currentStatus != 'APPROVED' && currentStatus != 'ONGOING' && currentStatus != 'ASSIGNED') return 'Status is $currentStatus. Trip must be APPROVED, ASSIGNED, or ONGOING.';
    if (pickupDateTime == null) return 'Error: Missing or invalid pickup date/time.';

    final now = DateTime.now();
    
    // FIX: Only check for today if status is not ONGOING
    if (currentStatus != 'ONGOING' && (pickupDateTime.year != now.year || pickupDateTime.month != now.month || pickupDateTime.day != now.day)) return 'Trip is not scheduled for today.';

    return 'Scheduled time was over 1 hour ago. Call admin for more.';
  }
  
  void _showStartTripErrorDialog(String reason) {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          title: Row( 
            children: const [
              Icon(Icons.warning_rounded, color: kRejectColor),
              SizedBox(width: 8),
              Expanded( 
                child: Text('Cannot Start Trip', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          content: Text('Reason: $reason\n\nPlease check the scheduled date/time.'),
          actions: <Widget>[
            TextButton(
              child: const Text('Call Admin', style: TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold)),
              // MODIFIED: Call the new DriverActions.callAdmin with context
              onPressed: () {
                Navigator.of(dialogContext).pop();
                DriverActions.callAdmin(context);
              },
            ),
            TextButton(
              child: const Text('OK', style: TextStyle(color: kRejectColor)),
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------------
  // *** FIXED FUNCTION ***
  // Follows AppBookingDetailPage logic to query by 'uid' field, not Doc ID.
  // ---------------------------------------------------------------------
  Future<void> _fetchRequesterDetails() async {
    final userId = bookingData['userId'];
    if (userId == null || userId.toString().isEmpty) {
      if (mounted) setState(() => _displayRequesterName = 'N/A');
      return;
    }
    try {
      // FIX: Use .where('uid', isEqualTo: userId) to correctly find the user document
      // when the document ID is a Staff ID (e.g., P01427) but userId is the Auth UID (e.g., Sxn26Vr...)
      final userQuery = await FirebaseFirestore.instance
          .collection('user')
          .where('uid', isEqualTo: userId) // Query the 'uid' field
          .limit(1)
          .get();
          
      if (userQuery.docs.isNotEmpty && mounted) {
        final data = userQuery.docs.first.data();
        setState(() {
          // Use 'name' or 'username' if available
          _displayRequesterName = data['name'] ?? data['username'] ?? userId;
          // Set the phone number from the user profile
          _requesterPhoneNumber = data['phoneNumber']; 
        });
      } else if (mounted) {
         setState(() {
            // User document missing, fall back to UID
            _displayRequesterName = userId;
            _requesterPhoneNumber = null;
         });
      }
    } catch (e) {
      debugPrint("Error fetching requester details: $e");
      // Fallback on error (display the UID)
      if (mounted) setState(() => _displayRequesterName = userId);
    }
  }
  // ---------------------------------------------------------------------
  // FIX END
  // ---------------------------------------------------------------------

  // ⭐️ MODIFIED FUNCTION: Submit driver's feedback/complaint - REMOVED RATING ⭐️
  Future<void> _submitDriverFeedback(String type, String comment) async {
    final String? bookingId = bookingData['bookingId'];
    final String? requesterId = bookingData['userId'];
    final User? driverUser = FirebaseAuth.instance.currentUser;

    if (bookingId == null || requesterId == null || driverUser == null) {
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cannot submit: Missing trip or user ID.')));
      return;
    }
    
    if (comment.trim().isEmpty) {
        // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a comment before submitting.')));
      return;
    }
    
    final submissionData = {
        'bookingId': bookingId,
        'driverId': driverUser.uid,
        'requesterId': requesterId,
        'comment': comment,
        'type': type.toUpperCase(), // 'FEEDBACK' or 'COMPLAINT'
        'submittedAt': FieldValue.serverTimestamp(),
        // REMOVED: 'rating' field
    };

    try {
      await FirebaseFirestore.instance
          .collection('driver_feedback_complaint') // New collection
          .doc(bookingId) // Use bookingId as document ID
          .set(submissionData, SetOptions(merge: true));

      if (mounted) {
        // Fetch the data back to get the final timestamp/other fields
        final doc = await FirebaseFirestore.instance.collection('driver_feedback_complaint').doc(bookingId).get();
        
        setState(() {
          _hasSubmittedDriverFeedback = true;
          _submittedFeedbackData = doc.data(); // Store the submitted data
          _showFeedbackDetails = true; // Show the details
        });
        
        // --- Snackbar message updated to reflect permanent display of card ---
        // ignore: use_build_context_synchronously
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$type submitted successfully! You can now view/update it below.')),
        );
      }
    } catch (e) {
      debugPrint('Error submitting driver $type: $e');
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to submit $type. Please try again.')),
      );
    }
  }
  
  // ⭐️ MODIFIED WIDGET: Driver feedback/complaint dialog - REMOVED RATING ⭐️
  void _showDriverFeedbackDialog() {
    final TextEditingController commentController = TextEditingController();
    String selectedType = 'Feedback'; 
    
    // If feedback already submitted, pre-fill the form (if desired)
    if (_hasSubmittedDriverFeedback && _submittedFeedbackData != null) {
      selectedType = (_submittedFeedbackData!['type'] as String?)?.toLowerCase() == 'complaint' ? 'Complaint' : 'Feedback';
      commentController.text = _submittedFeedbackData!['comment'] ?? '';
    }

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text('Driver $selectedType/Complaint'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Select Type:'),
                    Row(
                      children: [
                        Expanded(
                          child: RadioListTile<String>(
                            title: const Text('Feedback'),
                            value: 'Feedback',
                            groupValue: selectedType,
                            onChanged: (value) => setState(() => selectedType = value!),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                        Expanded(
                          child: RadioListTile<String>(
                            title: const Text('Complaint'),
                            value: 'Complaint',
                            groupValue: selectedType,
                            onChanged: (value) => setState(() => selectedType = value!),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: commentController,
                      minLines: 3,
                      maxLines: 5,
                      maxLength: 250,
                      decoration: InputDecoration(
                        labelText: 'Your Comment/Details (${_hasSubmittedDriverFeedback ? 'Updating' : 'Submitting'})',
                        border: const OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel', style: TextStyle(color: kRejectColor)),
                ),
                ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(dialogContext); // Close dialog
                    await _submitDriverFeedback(selectedType, commentController.text);
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor),
                  child: Text('Submit/Update $selectedType', style: const TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }
  
  DocumentType _getDocumentType(String? docName) {
    if (docName == null || docName.isEmpty || docName == 'N/A') return DocumentType.none;
    final name = docName.toLowerCase();
    if (name.endsWith('.pdf')) return DocumentType.pdf;
    if (name.endsWith('.jpg') || name.endsWith('.jpeg') || name.endsWith('.png')) return DocumentType.image;
    return DocumentType.other;
  }
  
  Future<void> _downloadDocumentDirectly(BuildContext context, String docName, String? base64Data) async {
    if (Navigator.canPop(context)) Navigator.of(context).pop(); 
    if (base64Data == null || base64Data.isEmpty) return;
    
    String cleanedBase64Data = base64Data.contains(',') ? base64Data.split(',').last : base64Data;
    Uint8List bytes = base64Decode(cleanedBase64Data);

    try {
      if (kIsWeb) {
        final String mimeType = base64Data.split(':').first.replaceAll('data:', '');
        final href = 'data:$mimeType;base64,$cleanedBase64Data';
        final Uri launchUri = Uri.parse(href);
        // ignore: use_build_context_synchronously
        if (await canLaunchUrl(launchUri)) await launchUrl(launchUri, mode: LaunchMode.externalApplication); 
      } else {
        final directory = await getTemporaryDirectory();
        final filePath = '${directory.path}/$docName';
        final file = File(filePath);
        await file.writeAsBytes(bytes);
        await Share.shareXFiles([XFile(filePath)], text: 'Sharing document: $docName');
      }
    } catch (e) {
      debugPrint('File error: $e');
    }
  }

  Future<void> _showDocumentContentDialog(BuildContext context, String docName, String? base64Data) async {
    final docType = _getDocumentType(docName);
    Widget contentWidget;
    
    if (docType == DocumentType.image && base64Data != null && base64Data.isNotEmpty) {
      String cleanedBase64Data = base64Data.contains(',') ? base64Data.split(',').last : base64Data;
      final bytes = base64Decode(cleanedBase64Data);
      contentWidget = SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Image Preview:', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Image.memory(bytes, fit: BoxFit.contain),
          ],
        ),
      );
    } else {
      contentWidget = const Text('Direct preview not supported. Use the Download button.');
    }

    // ignore: use_build_context_synchronously
    await showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(docName),
          content: contentWidget,
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Exit')),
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

  Future<void> _handleCompletion() async {
    // SYNC TO FIRESTORE
    await _syncStatusToFirestore('COMPLETED');

    if (mounted) {
      // After completion, check for existing driver feedback
      await _checkExistingDriverFeedback();
      
      // ignore: use_build_context_synchronously
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Booking Completed'),
          content: const Text('The booking has now been marked as completed. You can now submit your feedback/complaint.'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                // No navigation, let the user stay on this page to submit feedback
              },
              child: const Text('OK'),
            )
          ],
        ),
      );
    }
  }
  
  // ⭐️ NEW FUNCTION: Show the desired bottom call modal ⭐️
  void _showCallOptionsModal(BuildContext context, String requesterPhone, String requesterName) async {
    // FIX 9: Use the dynamic state variable
    final String status = _currentStatus;
    final bool canCallRequester = (status == 'APPROVED' || status == 'ONGOING' || status == 'ASSIGNED');
    
    // Fetch admin contacts first
    final admins = await DriverActions.getAdminContacts();

    // ignore: use_build_context_synchronously
    showModalBottomSheet(
        context: context,
        builder: (modalContext) {
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. Call Requester (Always visible, but tapable only when status allows)
                ListTile(
                  leading: const Icon(Icons.person),
                  title: const Text('Call Requester'),
                  subtitle: Text(requesterPhone.isNotEmpty && requesterPhone != 'N/A' ? requesterPhone : 'Phone No: N/A'),
                  trailing: Icon(Icons.call, color: canCallRequester ? kApprovedColor : Colors.grey),
                  onTap: canCallRequester ? () {
                    Navigator.pop(modalContext);
                    DriverActions.callRequester(requesterPhone);
                  } : null,
                ),
                
                // 2. Admin Contacts (From image, listing specific names like TENGKU MUHAMAD...)
                ...admins.map((admin) => ListTile(
                    leading: const Icon(Icons.support_agent),
                    title: Text(admin.name),
                    subtitle: Text(admin.displayDetail),
                    trailing: const Icon(Icons.call, color: kApprovedColor),
                    onTap: () {
                      Navigator.pop(modalContext);
                      DriverActions.callNumber(admin.callableNumber);
                    },
                )),

                // Add a simple padding/spacer if no admins were loaded
                if (admins.isEmpty) const Padding(
                    padding: EdgeInsets.only(bottom: 16.0),
                    child: Text('No admin contacts loaded.'),
                ),
              ],
            ),
          );
        },
    );
  }


  Widget _buildPhoneIconButton() {
    final String? requesterPhone = _requesterPhoneNumber;
    final String requesterName = _displayRequesterName;
    // FIX 10: Use the dynamic state variable
    final String status = _currentStatus;
    // ⭐️ FIX: Status check now uses ONGOING ⭐️
    final bool canCallRequester = (status == 'APPROVED' || status == 'ONGOING' || status == 'ASSIGNED');
    
    return IconButton(
      // Call the new modal sheet function
      onPressed: canCallRequester || bookingData['role']?.toUpperCase() == 'ADMIN' // Always allow if admin is viewing or if status allows requester call
          ? () => _showCallOptionsModal(context, requesterPhone ?? 'N/A', requesterName) 
          : null,
      icon: const Icon(Icons.phone_rounded, color: kPrimaryColor),
      padding: const EdgeInsets.all(8),
    );
  }

  Widget _buildDriverHeader(String? pickupDate, String? status) {
    final dateParts = (pickupDate ?? 'N/A • N/A').split('•');
    // FIX 11: Use the dynamic state variable
    final String currentStatus = status?.toUpperCase() ?? 'N/A';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade300)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(dateParts[0].trim(), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: kPrimaryColor)),
              const SizedBox(height: 4),
              // *** FIX APPLIED HERE: Replaced Colors.grey[700] with Colors.grey.shade700 ***
              Text(dateParts.length > 1 ? dateParts[1].trim() : 'N/A', style: TextStyle(fontSize: 16, color: Colors.grey.shade700)),
            ]),
          ),
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(6)),
              child: Text(currentStatus, style: TextStyle(color: _statusColor(currentStatus), fontSize: 12, fontWeight: FontWeight.bold)),
            ),
            // ⭐️ FIX: Status check now uses ONGOING ⭐️
            if (currentStatus == 'APPROVED' || currentStatus == 'ONGOING' || currentStatus == 'ASSIGNED') _buildPhoneIconButton(),
          ]),
        ],
      ),
    );
  }
  
  Widget _buildDriverActionButtons() {
    // FIX 12: Use the dynamic state variable
    final String currentStatus = _currentStatus;
    
    // 1. Buttons for READY TO START/RESUME (Only for APPROVED, ASSIGNED, ONGOING)
    if (currentStatus == 'APPROVED' || currentStatus == 'ONGOING' || currentStatus == 'ASSIGNED') {
      final state = _getStartTripState();
      VoidCallback onPressedAction;
      Color buttonColor = kPrimaryColor;
      
      // Determine the action for CAN START / LATE WITH CONFIRMATION
      if (state == StartTripState.canStart) {
        onPressedAction = () async {
          // Just navigate. DriTripPage handles the initial status update to enRouteToPickup/Start Trip.
          if (mounted) {
             Navigator.push(context, MaterialPageRoute(builder: (context) => DriTripPage(tripDetails: bookingData)));
          }
        };
      } else if (state == StartTripState.lateWithConfirmation) {
        // Show confirmation dialog, which then navigates
        onPressedAction = () => _showLateStartConfirmationDialog(_calculateLateMinutes());
      } else { // Cannot start (Too late or other error)
        onPressedAction = () => _showStartTripErrorDialog(_getStartTripErrorReason());
        buttonColor = Colors.grey.shade600; 
      }
      
      // The button label should reflect the current status correctly
      final buttonLabel = currentStatus == 'ONGOING' ? 'Start Return Trip' : 'Start Trip';

      // Show the Start/Resume Trip button
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(buttonLabel), // Correct label for ONGOING: "Start Return Trip"
          onPressed: onPressedAction,
          style: ElevatedButton.styleFrom(backgroundColor: buttonColor, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
        ),
      ); 
    }
    
    // 2. Button for COMPLETED status
    // ⭐️ FIX: Button is only visible if status is COMPLETED/COMPLETE and feedback HAS NOT been submitted ⭐️
    if ((currentStatus == 'COMPLETED' || currentStatus == 'COMPLETE') && !_hasSubmittedDriverFeedback) { 
       debugPrint('DEBUG: Status COMPLETED, Feedback button visible.');
       return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          icon: const Icon(Icons.rate_review),
          label: const Text('Submit Feedback/Complaint'), 
          onPressed: _showDriverFeedbackDialog,
          style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
        ),
      );
    }
    
    // If completed and feedback submitted, show 'View/Update Feedback' button
    if ((currentStatus == 'COMPLETED' || currentStatus == 'COMPLETE') && _hasSubmittedDriverFeedback) {
        final type = (_submittedFeedbackData?['type'] ?? 'Feedback').toString();
        return SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.edit_note),
              label: Text('View/Update Your $type'), 
              onPressed: _showDriverFeedbackDialog,
              style: ElevatedButton.styleFrom(
                backgroundColor: kCompletedColor, // A different color for 'Update'
                foregroundColor: Colors.white, 
                padding: const EdgeInsets.symmetric(vertical: 14)
              ),
            ),
        );
    }

    
    return const SizedBox.shrink();
  }
  
  Widget _buildApprovedByInfoRow(String? approvedBy, String? approvalDateTime) {
    if (approvedBy == null || approvedBy.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: kApprovedColor.withOpacity(0.05), borderRadius: BorderRadius.circular(8), border: Border.all(color: kApprovedColor.withOpacity(0.3))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('APPROVAL DETAILS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: kApprovedColor)),
          const Divider(height: 12, color: Colors.transparent),
          // 'approvedBy' now contains the name instead of the UID due to the fix in enrichBookingData
          Text('Approved by: $approvedBy', style: const TextStyle(fontSize: 15, color: kApprovedColor, fontWeight: FontWeight.w500)), 
          Text('Date/Time: ${approvalDateTime ?? 'N/A'}', style: const TextStyle(fontSize: 15, color: kApprovedColor, fontWeight: FontWeight.w500)),
        ]),
      ),
    );
  }

  Widget _buildInfoRow(String title, String? value) {
    // Show 'Loading...' if the name is being fetched
    final displayValue = value == 'Loading...' ? 'Loading...' : (value ?? 'N/A');
    if (displayValue == 'N/A' || displayValue.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
        const SizedBox(height: 4),
        Text(displayValue, style: const TextStyle(fontSize: 16, color: Color(0xFF2E3A59))),
        const Divider(height: 16),
      ]),
    );
  }
  
  Widget _buildDownloadableInfoRow(String title, String? docName, String? base64Data) {
    if (docName == null || docName == 'N/A' || docName.trim().isEmpty) return _buildInfoRow(title, 'No Document Uploaded');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
        const SizedBox(height: 4),
        InkWell(
          onTap: () => _showDocumentContentDialog(context, docName, base64Data), 
          child: Row(children: [
            const Icon(Icons.description, color: kPrimaryColor, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(docName, style: const TextStyle(fontSize: 16, color: kPrimaryColor, decoration: TextDecoration.underline))),
            const Icon(Icons.open_in_new, color: kPrimaryColor, size: 18), 
          ]),
        ),
        const Divider(height: 16),
      ]),
    );
  }

  // ⭐️ NEW: Helper for submitted detail rows ⭐️
  Widget _buildSubmittedDetailRow(String title, String value, [Color valueColor = const Color(0xFF2E3A59)]) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$title:', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(fontSize: 15, color: valueColor)),
        ],
      ),
    );
  }

  // ⭐️ MODIFIED WIDGET: Display submitted feedback/complaint - REMOVED RATING DISPLAY ⭐️
  Widget _buildSubmittedDriverFeedback() {
    if (!_hasSubmittedDriverFeedback || _submittedFeedbackData == null) {
      return const SizedBox.shrink();
    }
    
    final data = _submittedFeedbackData!;
    final type = (data['type'] ?? 'FEEDBACK').toString();
    final comment = data['comment'] ?? 'No comment provided.';
    // Convert 'submittedAt' to a readable format if it's a Timestamp
    final date = data['submittedAt'] is Timestamp 
        ? _formatTimestamp(data['submittedAt']) 
        : (data['submittedAt'] is String ? data['submittedAt'] : 'N/A');

    final color = type.toUpperCase() == 'COMPLAINT' ? kWarning : kPrimaryColor;
    
    return Container(
      margin: const EdgeInsets.only(top: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell( // Toggle button
            onTap: () {
              setState(() {
                _showFeedbackDetails = !_showFeedbackDetails;
              });
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Your Submitted ${type.toUpperCase()}', 
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)
                ),
                Icon(
                  _showFeedbackDetails ? Icons.expand_less : Icons.expand_more, 
                  color: color,
                  size: 24,
                ),
              ],
            ),
          ),
          
          if (_showFeedbackDetails) ...[
            const Divider(height: 20),
            // REMOVED: Rating display
            // _buildSubmittedDetailRow('Type', type, color), // Keeping Type visible for context
            _buildSubmittedDetailRow('Comment', comment),
            _buildSubmittedDetailRow('Submitted On', date ?? 'N/A'),
          ],
        ],
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    // FIX 13: Use the dynamic state variables
    final String currentStatus = _currentStatus; 
    final String? pickupDateSafe = _formatTimestamp(_effectivePickupDateTimeRaw);
    final String? returnDateSafe = _formatTimestamp(bookingData['originalReturnDateTime']);

    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kPrimaryColor,
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white), onPressed: () => Navigator.pop(context)),
        title: const Text('Trip Details', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(children: [
            _buildDriverHeader(pickupDateSafe, currentStatus),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8)]),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (bookingData['approvedBy'] != null) _buildApprovedByInfoRow(bookingData['approvedBy'], _formatTimestamp(bookingData['approvalDateTime'])),
                _buildInfoRow('Booking ID', bookingData['bookingId']),
                _buildInfoRow('Requester', _displayRequesterName), // Requester Name added
                _buildInfoRow('Requester Phone', _requesterPhoneNumber), // Requester Phone added
                _buildInfoRow('Vehicle Type', bookingData['model']),
                _buildInfoRow('Plate Number', bookingData['plate']),
                // FIX: This now correctly shows returnDateTime when ONGOING
                _buildInfoRow('Pick-Up Date & Time (Current)', pickupDateSafe),
                _buildInfoRow('Return Date & Time (Original)', returnDateSafe),
                _buildInfoRow('Number of Pax', bookingData['pax']?.toString()),
                // FIX: Use effective state variables for the current route
                _buildInfoRow('Pick-Up Location (Current)', _effectivePickupLocation),
                _buildInfoRow('Destination (Current)', _effectiveDestination),
                _buildInfoRow('Purpose', bookingData['purpose']),
                _buildInfoRow('Estimated KM', _estimatedKm),
                _buildDownloadableInfoRow('Supported Document', _uploadedDocName, _uploadedDocumentBase64),
              ]),
            ),
            
            // ⭐️ This is the submitted feedback/complaint section - NOW PERMANENT ⭐️
            if (currentStatus == 'COMPLETED' || currentStatus == 'COMPLETE') _buildSubmittedDriverFeedback(),
            
          ]),
        ),
      ),
      // ⭐️ The button appears at the bottom here ⭐️
      bottomNavigationBar: Padding(padding: const EdgeInsets.all(16.0), child: _buildDriverActionButtons()),
    );
  }
}