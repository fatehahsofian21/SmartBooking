import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:smartbooking/DriTrip.dart'; 
import 'DriHistory.dart'; // Ensure this file exists
// import 'DriTrip.dart'; // Ensure this file exists (already imported at the top)
import 'dart:convert'; 
import 'dart:typed_data'; 
import 'package:url_launcher/url_launcher.dart'; 
import 'package:flutter/foundation.dart' show kIsWeb; 
import 'package:share_plus/share_plus.dart'; 
import 'dart:io' if (dart.library.html) 'dart:typed_data'; 
import 'package:path_provider/path_provider.dart' if (dart.library.html) 'package:path_provider/path_provider.dart';


// --- Brand Guideline Colors ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);
// FIX 1: Standardize all 'APPROVED' to blue
const Color kApproveColor = kPrimaryColor; // Changed from green to blue
const Color kRejectColor = Color(0xFFdc3545);
const Color kPending = Color(0xFFF39F21);
const Color kWarning = Color(0xFFA82525);
const Color kPrimaryDarkColor = Color.fromARGB(255, 24, 42, 94);
const Color kBorder = Color(0xFFCFD6DE);
const Color kCompletedColor = Color(0xFF28a745); 

// FIX 2: Centralized helper function to determine status color
Color _statusColor(String status) {
  switch (status.toUpperCase()) {
    case 'APPROVED':
      return kApproveColor; 
    case 'COMPLETED':
    case 'COMPLETE': // Added 'COMPLETE' to match requested status update
      return kCompletedColor; 
    case 'ONGOING':
      return kPrimaryColor;
    case 'REJECTED':
      return kRejectColor; 
    case 'PENDING':
      return kPending; 
    case 'IN_PROGRESS':
      return kWarning; 
    default:
      return Colors.grey;
  }
}

enum CallOption { requester, admin }
enum DocumentType { image, pdf, other, none }

class DriverActions {
  static const String adminPhoneNumber = '0322221111';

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

  static Future<void> callAdmin() async {
    debugPrint('Attempted to call Admin ($adminPhoneNumber).');
    await callNumber(adminPhoneNumber);
  }
}

/// STANDARDIZED: Enriches booking data to ensure all required fields are present
Map<String, dynamic> enrichBookingData(Map<String, dynamic> booking) {
  return {
    ...booking,
    // CRITICAL: rawPickupDate MUST be the raw pickupDateTime (Timestamp from Firebase)
    'rawPickupDate': booking['pickupDateTime'], // Direct from Firebase - NO formatted strings!
    'requester': booking['requester'] ?? 'N/A',
    'requesterPhone': booking['requesterPhone'] ?? booking['phoneNumber'] ?? 'N/A',
    'approvalDateTime': booking['approvalDateTime'] ?? booking['approvedDateTime'],
    'approvedBy': booking['approvedBy'],
    'estimatedKm': booking['estimatedKm'] ?? 'N/A',
    'uploadedDocumentName': booking['uploadedDocumentName'] ?? booking['uploadedDocName'],
    'uploadedDocumentBase64': booking['uploadedDocumentBase64'],
    'department': booking['department'] ?? 'N/A',
    'model': booking['model'] ?? booking['vehicleModel'] ?? 'N/A',
    'plate': booking['plate'] ?? booking['vehiclePlate'] ?? 'N/A',
    'pickupDate': booking['pickupDate'] ?? booking['pickupDateTime'],
    'returnDate': booking['returnDate'] ?? booking['returnDateTime'],
    'pax': booking['pax'] ?? 0,
    'destination': booking['destination'] ?? 'N/A',
    'pickupLocation': booking['pickupLocation'] ?? 'N/A',
    'returnLocation': booking['returnLocation'] ?? 'N/A',

    // Preserve raw return date for return-leg logic
    'rawReturnDate': booking['returnDateTime'],

    // Effective fields: when status is ONGOING (return pending), treat the
    // next trip's pickup as the original destination, and the next trip's
    // destination as the returnLocation. Also use returnDateTime as the
    // scheduled pickup for the return leg.
    'effectivePickupLocation': (() {
      final st = (booking['status'] ?? '').toString().toUpperCase();
      if (st == 'ONGOING') return booking['destination'] ?? booking['pickupLocation'] ?? 'N/A';
      return booking['pickupLocation'] ?? 'N/A';
    })(),
    'effectiveDestination': (() {
      final st = (booking['status'] ?? '').toString().toUpperCase();
      if (st == 'ONGOING') return booking['returnLocation'] ?? booking['destination'] ?? 'N/A';
      return booking['destination'] ?? 'N/A';
    })(),
    'effectivePickupDateTime': (() {
      final st = (booking['status'] ?? '').toString().toUpperCase();
      if (st == 'ONGOING') return booking['returnDateTime'] ?? booking['pickupDateTime'];
      return booking['pickupDateTime'];
    })(),
    'purpose': booking['purpose'] ?? 'N/A',
    'rejectionReason': booking['rejectionReason'],
    'userId': booking['userId'] ?? booking['userID'],
    'bookingId': booking['bookingId'] ?? 'N/A',
    // Standardize status: treat any 'ASSIGNED' as 'APPROVED' for driver-side logic
    'status': (() {
      final rawStatus = booking['status'] ?? 'APPROVED';
      if (rawStatus is String && rawStatus.toUpperCase() == 'ASSIGNED') return 'APPROVED';
      return rawStatus;
    })(),
    'pickupDateTime': booking['pickupDateTime'], // Always preserve original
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

// NEW: Enum for Start Trip State
enum StartTripState {
  canStart,             
  lateWithConfirmation, // Current time is past scheduled time but within _maxLateTolerance (1 hour).
  cannotStart,          // Current time is past _maxLateTolerance, wrong day, or wrong status.
}

class _DriBookingDetailPageState extends State<DriBookingDetailPage> {
  late final Map<String, dynamic> bookingData;
  String _displayRequesterName = 'Loading...'; 
  String _estimatedKm = 'N/A';
  String? _uploadedDocName;
  String? _uploadedDocumentBase64;
  String? _requesterPhoneNumber; 
  
  // CRITICAL: Maximum allowed lateness (1 hour)
  static const Duration _maxLateTolerance = Duration(hours: 1); 
  // ADDED: Assuming local timezone is GMT+8 (Malaysia/KL)
  static const int _targetTimeZoneOffsetHours = 8; 


  @override
  void initState() {
    super.initState();
    // STANDARDIZED: Enrich booking data to ensure all fields are present
    bookingData = enrichBookingData(widget.bookingDetails); 

    _estimatedKm = bookingData['estimatedKm']?.toString() ?? 'N/A';
    _uploadedDocName = bookingData['uploadedDocumentName'] ?? bookingData['uploadedDocName'] ?? 'N/A';
    _uploadedDocumentBase64 = bookingData['uploadedDocumentBase64'];

    if (bookingData['requester'] != null && 
        bookingData['requester'] != 'Loading...' && 
        bookingData['requester'] != '') {
      _displayRequesterName = bookingData['requester'];
      _requesterPhoneNumber = bookingData['requesterPhone'];
    } else {
      _fetchRequesterDetails(); 
    }
  }

  // --- Helper to fix Timestamp error and format date/time (Unchanged) ---
  String? _formatTimestamp(dynamic item) {
    if (item == null) return null;
    
    // FIX: Removed the check that returns a pre-formatted string.
    // This ensures the displayed time is always re-calculated from the 
    // raw data, aligning the UI with the start-trip logic (9:00 PM).
    /* 
    if (item is String) {
        if (item.contains('•') && item.contains(RegExp(r'[A-Za-z]{3}'))) {
            return item; 
        }
    }
    */
    
    DateTime? date;

    if (item is Timestamp) {
      date = item.toDate();
    } else if (item is String) {
      date = DateTime.tryParse(item);
    } 

    if (date != null) {
      // FIX: Ensure formatting uses the UTC time, then format it as if it were local time
      final formattedDate = date.toUtc().add(const Duration(hours: _targetTimeZoneOffsetHours));

      String day = formattedDate.day.toString(); 
      String month = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][formattedDate.month - 1];
      String year = formattedDate.year.toString();
      String weekday = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'][formattedDate.weekday - 1];
      
      String timeStr = _formatTime(formattedDate); 
      
      return "$day $month $year ($weekday) • $timeStr";
    }

    return item.toString();
  }
  
  // Reusable time formatter for consistency (Unchanged)
  String _formatTime(DateTime dt) {
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, "0");
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $ampm';
  }

  // =========================================================
  // LOGIC FOR START TRIP BUTTON CONTROL (TIMEZONE FIX)
  // =========================================================
  
  /// **CRITICAL FIX**: Returns the Pickup DateTime standardized to UTC.
  DateTime? _getPickupDateTimeUtc() {
    // If this booking is currently ONGOING (return trip pending), the
    // effective pickup for the return leg is stored as 'rawReturnDate'.
    final status = (bookingData['status']?.toString().toUpperCase() ?? '');
    final rawData = status == 'ONGOING' ? bookingData['rawReturnDate'] ?? bookingData['returnDateTime'] : bookingData['rawPickupDate'] ?? bookingData['pickupDateTime'];
    debugPrint('[DATE PARSING] Raw Data: $rawData');

    // 1. Try Timestamp or ISO String first
    if (rawData != null) {
      if (rawData is Timestamp) {
        debugPrint('[DATE PARSING] Type: Timestamp');
        // Standard Firebase Timestamp is usually UTC. Return as UTC.
        return rawData.toDate().toUtc(); 
      } else if (rawData is String) {
        debugPrint('[DATE PARSING] Type: String (Attempting ISO)');
        final parsed = DateTime.tryParse(rawData);
        if (parsed != null) return parsed.toUtc();
      }
    }
    
    // 2. Fallback to parsing display format string (e.g., "16 Dec 2025 (Tue) • 8:45 AM")
    try {
      final display = bookingData['pickupDate'];
      if (display is String && display.contains('•')) {
        debugPrint('[DATE PARSING] Type: String (Attempting Display Format)');
        // Manual parsing remains, but we must construct the DateTime as a UTC time
        // representing the time in the target timezone (GMT+8).
        
        final parts = display.split('•');
        final datePart = parts[0].trim();
        final timePart = parts[1].trim();

        final dateRegex = RegExp(r'(\d+)\s+([A-Za-z]+)\s+(\d{4})');
        final dateMatch = dateRegex.firstMatch(datePart);
        if (dateMatch == null || dateMatch.groupCount < 3) throw Exception('Date format mismatch');
        
        final day = int.parse(dateMatch.group(1)!);
        final monthStr = dateMatch.group(2)!;
        final year = int.parse(dateMatch.group(3)!);
        
        final monthMap = {
          'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6,
          'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12
        };
        final month = monthMap[monthStr] ?? 1;

        final timeTokens = timePart.split(' ');
        final hm = timeTokens[0].split(':');
        int hour = int.parse(hm[0]);
        final minute = int.parse(hm[1]);
        final ampm = timeTokens.length > 1 ? timeTokens[1].toUpperCase() : 'AM';
        if (ampm == 'PM' && hour < 12) hour += 12;
        if (ampm == 'AM' && hour == 12) hour = 0;

        // CRITICAL: Construct the DateTime in the target timezone (GMT+8), then convert it to UTC.
        final localDateTime = DateTime(year, month, day, hour, minute);
        final targetUtcTime = localDateTime.subtract(const Duration(hours: _targetTimeZoneOffsetHours)).toUtc();
        
        debugPrint('[DATE PARSING] Success UTC: $targetUtcTime');
        return targetUtcTime;
      }
    } catch (e) {
      debugPrint('CRITICAL ERROR: Pickup date display format parse failure: $e');
    }

    debugPrint('[DATE PARSING] Failure: Could not extract valid DateTime.');
    return null;
  }
  
  /// **FIXED METHOD**: Determines the exact state for starting the trip by comparing UTC times.
  StartTripState _getStartTripState() {
    final currentStatus = (bookingData['status']?.toUpperCase() ?? 'N/A');
    debugPrint('[TRIP STATE DEBUG] 1. Current Status: $currentStatus');
    
    // Allow starting when status is APPROVED (first leg) or ONGOING (return leg)
    if (!(currentStatus == 'APPROVED' || currentStatus == 'ONGOING')) {
      debugPrint('[TRIP STATE DEBUG] 2. Status check failed. Returning cannotStart.');
      return StartTripState.cannotStart;
    }

    // Use the effective pickup datetime (supports ONGOING -> returnDateTime)
    final pickupDateTimeUtc = _getPickupDateTimeUtc();
    if (pickupDateTimeUtc == null) {
      debugPrint('[TRIP STATE DEBUG] 2. Pickup DateTime is null. Returning cannotStart.');
      return StartTripState.cannotStart;
    }
    
    // Compare everything in UTC
    final nowUtc = DateTime.now().toUtc();
    
    // Calculate the intended local time of the booking (for date comparison only)
    final pickupLocalTarget = pickupDateTimeUtc.add(const Duration(hours: _targetTimeZoneOffsetHours));
    final nowLocalTarget = nowUtc.add(const Duration(hours: _targetTimeZoneOffsetHours));

    debugPrint('[TRIP STATE DEBUG] 3. Pickup UTC: $pickupDateTimeUtc');
    debugPrint('[TRIP STATE DEBUG] 4. Current UTC: $nowUtc');
    debugPrint('[TRIP STATE DEBUG] 5. Target Local Now: $nowLocalTarget');
    debugPrint('[TRIP STATE DEBUG] 6. Target Local Pickup: $pickupLocalTarget');


    // 1. Check if the booking date is TODAY in the target timezone
    final todayTarget = DateTime(nowLocalTarget.year, nowLocalTarget.month, nowLocalTarget.day);
    final pickupDateOnlyTarget = DateTime(pickupLocalTarget.year, pickupLocalTarget.month, pickupLocalTarget.day);

    if (pickupDateOnlyTarget != todayTarget) {
      debugPrint('[TRIP STATE DEBUG] 7. Date mismatch (Target Local). Returning cannotStart.');
      return StartTripState.cannotStart;
    }
    debugPrint('[TRIP STATE DEBUG] 7. Date match: $todayTarget');
    
    // 2. Check start window depending on status
    if (currentStatus == 'ONGOING') {
      // For return trips, show Start Trip only from 30 minutes before the scheduled return time (same day)
      final DateTime startWindowUtc = pickupDateTimeUtc.subtract(const Duration(minutes: 30));
      if (nowUtc.isBefore(startWindowUtc)) {
        debugPrint('[TRIP STATE DEBUG] 8. Return trip too early (before 30-min window). Returning cannotStart.');
        return StartTripState.cannotStart;
      }

      if (nowUtc.isBefore(pickupDateTimeUtc)) {
        final Duration timeToStart = pickupDateTimeUtc.difference(nowUtc);
        debugPrint('[TRIP STATE DEBUG] 8. Within 30-min window. Time to start: ${timeToStart.inMinutes} mins. Returning canStart.');
        return StartTripState.canStart;
      }
      // If past scheduled return time, fall through to lateness handling below
    } else {
      // APPROVED (first leg): allow starting any time before scheduled pickup
      if (nowUtc.isBefore(pickupDateTimeUtc)) {
        final Duration timeToStart = pickupDateTimeUtc.difference(nowUtc);
        debugPrint('[TRIP STATE DEBUG] 8. On Time/Early. Time to start: ${timeToStart.inMinutes} mins. Returning canStart.');
        return StartTripState.canStart;
      }
    }

    // 3. Trip time has passed (We are LATE). Check for lateness tolerance (<= 1 hour).
    final Duration timeDifference = nowUtc.difference(pickupDateTimeUtc);
    
    debugPrint('[TRIP STATE DEBUG] 8. Trip is late. Minutes late: ${timeDifference.inMinutes}');
    
    if (timeDifference <= _maxLateTolerance) {
        // Late but within 1 hour tolerance (0 minutes to 60 minutes late)
        debugPrint('[TRIP STATE DEBUG] 9. Within 1 hour tolerance. Returning lateWithConfirmation.');
        return StartTripState.lateWithConfirmation;
    }

    // 4. Too late (> 1 hour late).
    debugPrint('[TRIP STATE DEBUG] 9. More than 1 hour late. Returning cannotStart.');
    return StartTripState.cannotStart;
  }
  
  // Helper to calculate late minutes for the confirmation dialog
  int _calculateLateMinutes() {
    final pickupDateTimeUtc = _getPickupDateTimeUtc();
    if (pickupDateTimeUtc == null) return 0;
    final nowUtc = DateTime.now().toUtc();
    final difference = nowUtc.difference(pickupDateTimeUtc);
    if (difference.isNegative) return 0;
    final minutes = difference.inMinutes;
    // Cap to maximum tolerance minutes 
    return minutes.clamp(0, _maxLateTolerance.inMinutes);
  }

  // RETAINED: Show confirmation dialog for late start (<= 1 hour)
  void _showLateStartConfirmationDialog(int lateMinutes) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        const baseTextStyle = TextStyle(fontSize: 15, color: Colors.black);
        final boldTextStyle = baseTextStyle.copyWith(fontWeight: FontWeight.bold);

        final String minuteText;
        if (lateMinutes <= 0) {
          minuteText = 'less than a minute';
        } else if (lateMinutes == 1) {
          minuteText = '1 minute';
        } else {
          minuteText = '$lateMinutes minutes';
        }

        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          title: Row(
            children: [
              const Icon(Icons.info_outline, color: kWarning),
              const SizedBox(width: 8),
              Expanded(
                child: const Text('Late Start Confirmation', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          content: RichText(
            text: TextSpan(
              style: baseTextStyle,
              children: <TextSpan>[
                const TextSpan(text: 'You are currently '),
                TextSpan(text: minuteText, style: boldTextStyle),
                const TextSpan(text: ' late for the scheduled trip.\n\nAre you sure you want to start navigation now?'),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel', style: TextStyle(color: kRejectColor)),
              onPressed: () {
                Navigator.of(dialogContext).pop();
              },
            ),
            TextButton(
              child: const Text('Start Trip', style: TextStyle(color: kApproveColor, fontWeight: FontWeight.bold)),
              onPressed: () {
                Navigator.of(dialogContext).pop();
                
                // CRITICAL DIAGNOSIS: Try to navigate with logging
                try {
                   debugPrint('[CRASH DIAGNOSIS] Attempting navigation to DriTripPage (Confirmed Late).');
                   Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => DriTripPage(tripDetails: bookingData),
                      ),
                    );
                } catch (e, stack) {
                   debugPrint('[CRASH DIAGNOSIS] FATAL ERROR during or after Navigator.push: $e');
                   debugPrint('Stack Trace: $stack');
                   ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Navigation Failed. Check Console for "CRASH DIAGNOSIS" Error.')),
                   );
                }
              },
            ),
          ],
        );
      },
    );
  }

  // Helper to get the specific reason for NOT starting 
  String _getStartTripErrorReason() {
    final currentStatus = (bookingData['status']?.toUpperCase() ?? 'N/A');

    final pickupDateTimeUtc = _getPickupDateTimeUtc();
    if (pickupDateTimeUtc == null) return 'Error: Missing or invalid pickup date/time (Data Error).';

    final nowLocalTarget = DateTime.now().toUtc().add(const Duration(hours: _targetTimeZoneOffsetHours));
    final pickupLocalTarget = pickupDateTimeUtc.add(const Duration(hours: _targetTimeZoneOffsetHours));
    
    final todayTarget = DateTime(nowLocalTarget.year, nowLocalTarget.month, nowLocalTarget.day);
    final pickupDateOnlyTarget = DateTime(pickupLocalTarget.year, pickupLocalTarget.month, pickupLocalTarget.day);

    // Special message for ONGOING (return-leg) when driver attempts to start too early
    if (currentStatus == 'ONGOING') {
      if (pickupDateOnlyTarget != todayTarget) {
        final formattedDate = _formatTimestamp(pickupDateOnlyTarget);
        return 'Return trip is scheduled for ${formattedDate?.split('•').first.trim()}.';
      }
      final formattedTime = _formatTime(pickupLocalTarget);
      return 'The pickup time is at $formattedTime. You can start the return trip only 30 minutes before the scheduled time.';
    }

    // For other statuses require APPROVED
    if (currentStatus != 'APPROVED') {
      return 'Status is $currentStatus. Trip must be APPROVED.';
    }

    if (pickupDateOnlyTarget != todayTarget) {
      final formattedDate = _formatTimestamp(pickupDateOnlyTarget);
      return 'Trip is scheduled for ${formattedDate?.split('•').first.trim()}, not today.';
    }

    // This is the case where the trip is > 1 hour late
    final formattedTime = _formatTime(pickupLocalTarget); 
    return 'Scheduled time ($formattedTime) was over 1 hour ago. Call admin for more.';
  }
  
  // RETAINED: Show a modern AlertDialog for the error message (for > 1 hour late)
  void _showStartTripErrorDialog(String reason) {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          title: Row(
            children: [
              const Icon(Icons.warning_rounded, color: kRejectColor),
              const SizedBox(width: 8),
              Expanded(
                child: const Text('Cannot Start Trip', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          content: Text(
            // The reason will contain the 'Scheduled time was over 1 hour ago...' text
            'Reason: $reason\n\nPlease check the scheduled date/time. If this seems incorrect, kindly contact the admin.',
            style: const TextStyle(fontSize: 15),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Call Admin', style: TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold)),
              onPressed: () {
                Navigator.of(dialogContext).pop();
                DriverActions.callAdmin();
              },
            ),
            TextButton(
              child: const Text('OK', style: TextStyle(color: kRejectColor)),
              onPressed: () {
                Navigator.of(dialogContext).pop();
              },
            ),
          ],
        );
      },
    );
  }
  // =========================================================

  // --- Fetches User Details (Unchanged) ---
  Future<void> _fetchRequesterDetails() async {
    final userId = bookingData['userId'];

    if (userId == null || userId.toString().isEmpty) {
      if (mounted) setState(() => _displayRequesterName = 'N/A');
      return;
    }

    try {
      final doc = await FirebaseFirestore.instance.collection('user').doc(userId).get();
      
      if (doc.exists && mounted) {
        final data = doc.data();
        setState(() {
          _displayRequesterName = data?['name'] ?? data?['username'] ?? doc.id;
          _requesterPhoneNumber = data?['phoneNumber']; 
        });
      } else if (mounted) {
         setState(() {
            _displayRequesterName = userId;
            _requesterPhoneNumber = null;
         });
      }
    } catch (e) {
      debugPrint('Error fetching requester details: $e');
      if (mounted) {
         setState(() {
            _displayRequesterName = userId;
            _requesterPhoneNumber = null;
         });
      }
    }
  }

  void _onCallOptionSelected(BuildContext context, CallOption result, String requesterPhone) {
    switch (result) {
      case CallOption.requester:
        if (requesterPhone.isNotEmpty && requesterPhone != 'N/A') {
            DriverActions.callRequester(requesterPhone);
        } else {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Requester phone number is not available.')));
        }
        break;
      case CallOption.admin:
        DriverActions.callAdmin();
        break;
    }
  }
  
  // =========================================================
  // LOGIC: DOCUMENT ACTIONS (Unchanged)
  // =========================================================

  DocumentType _getDocumentType(String? docName) {
    if (docName == null || docName.isEmpty || docName == 'N/A') return DocumentType.none;
    final name = docName.toLowerCase();
    
    if (name.endsWith('.pdf')) return DocumentType.pdf;
    if (name.endsWith('.jpg') || name.endsWith('.jpeg') || name.endsWith('.png')) return DocumentType.image;
    
    return DocumentType.other;
  }
  
  Future<void> _downloadDocumentDirectly(BuildContext context, String docName, String? base64Data) async {
    if (Navigator.canPop(context)) Navigator.of(context).pop(); 
    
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
        // Web download logic (using data URI)
        final String mimeType = base64Data.split(':').first.replaceAll('data:', '');
        final href = 'data:$mimeType;base64,$cleanedBase64Data';
        
        final Uri launchUri = Uri.parse(href);
        if (await canLaunchUrl(launchUri)) {
          await launchUrl(launchUri, mode: LaunchMode.externalApplication); 
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Download for $docName initiated in browser.')));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to launch download link in browser.')));
        }
        
      } else {
        // Mobile/Desktop download and share logic
        final directory = await getTemporaryDirectory();
        final filePath = '${directory.path}/$docName';
        final file = File(filePath);
        await file.writeAsBytes(bytes);

        await Share.shareXFiles(
          [XFile(filePath)],
          text: 'Sharing document: $docName',
        );

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$docName saved temporarily. Check your share dialog to save it permanently.'),
            backgroundColor: kApproveColor, 
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      debugPrint('File download error: $e');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to download document: $e')));
    }
  }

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
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Exit'),
            ),
            
            TextButton.icon(
              icon: const Icon(Icons.download, color: kApproveColor), 
              label: const Text('Download'),
              onPressed: () => _downloadDocumentDirectly(dialogContext, docName, base64Data),
            ),
          ],
        );
      },
    );
  }

  // =========================================================
  // UI Helper Widgets 
  // =========================================================

  Future<void> _handleCompletion() async {
    // In a real application, you would update the Firebase status here
    
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Booking Completed'),
        content: const Text('The booking has now been marked as completed.'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              // Navigate to history page after completion
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (context) => const DriHistoryPage()),
                (route) => false,
              );
            },
            child: const Text('OK'),
          )
        ],
      ),
    );
  }
  
  Widget _buildPhoneIconButton() {
    final String? requesterPhone = _requesterPhoneNumber;
    final String status = bookingData['status']?.toUpperCase() ?? 'N/A';
    final bool canCallRequester = (status == 'APPROVED' || status == 'IN_PROGRESS');
    
    final String requesterNumberDisplay = requesterPhone ?? 'N/A (Not set)';
    final Color requesterColor = canCallRequester ? kPrimaryColor : Colors.grey.shade400; 

    return PopupMenuButton<CallOption>(
      onSelected: (result) => _onCallOptionSelected(context, result, requesterPhone ?? 'N/A'),
      itemBuilder: (BuildContext context) => <PopupMenuEntry<CallOption>>[
        // Requester's Phone Number
        PopupMenuItem<CallOption>(
          value: CallOption.requester,
          enabled: canCallRequester,
          child: ListTile(
            leading: Icon(Icons.person, color: canCallRequester ? kPrimaryColor : Colors.grey),
            title: const Text('Call Requester'),
            subtitle: Text(
              requesterNumberDisplay,
              style: TextStyle(color: requesterColor)
            ),
            trailing: canCallRequester ? const Icon(Icons.call, color: kApproveColor) : null, 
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
            subtitle: const Text(DriverActions.adminPhoneNumber),
            trailing: const Icon(Icons.call, color: kApproveColor), 
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ),
      ],
      offset: const Offset(-20, 50), 
      color: Colors.white,
      elevation: 8,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Icon(
          Icons.phone_rounded,
          color: canCallRequester ? kPrimaryColor : Colors.grey.shade400,
          size: 24,
        ),
      ),
    );
  }

  Widget _buildDriverHeader(String? pickupDate, String? status) {
    final dateParts = (pickupDate ?? 'N/A • N/A').split('•');
    final date = dateParts[0].trim();
    final time = dateParts.length > 1 ? dateParts[1].trim() : (dateParts[0].contains('N/A') ? 'N/A' : 'No Time');
    
    final String currentStatus = (status?.toUpperCase() ?? 'N/A');
    // FIX: Color logic now uses _statusColor which includes 'COMPLETE'
    final Color statusColor = _statusColor(currentStatus); 

    final bool showCallIcon = (currentStatus == 'APPROVED' || currentStatus == 'IN_PROGRESS');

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
                  color: Colors.grey.shade100, 
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(currentStatus, style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 8),
              if (showCallIcon) 
                  _buildPhoneIconButton(), 
            ],
          ),
        ],
      ),
    );
  }
  
  /// **CORE FIXED LOGIC**: Ensures the button is functional but performs the correct action.
  Widget _buildDriverActionButtons() {
    final String currentStatus = (bookingData['status']?.toUpperCase() ?? 'N/A');
    
    // Allow both the initial APPROVED pickup and ONGOING return-leg to show start controls
    if (currentStatus == 'APPROVED' || currentStatus == 'ONGOING') {
      
      final StartTripState startState = _getStartTripState();
      
      VoidCallback onPressedAction;
      Color buttonColor = kPrimaryColor; // Default color
      
      if (startState == StartTripState.canStart) {
        // 1. Normal start (on time or early): Navigate directly
        onPressedAction = () { 
          // CRITICAL DIAGNOSIS: Try to navigate with logging
          try {
             debugPrint('[CRASH DIAGNOSIS] Attempting navigation to DriTripPage (On Time).');
             Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => DriTripPage(tripDetails: bookingData),
                ),
              );
          } catch (e, stack) {
             debugPrint('[CRASH DIAGNOSIS] FATAL ERROR during or after Navigator.push: $e');
             debugPrint('Stack Trace: $stack');
             ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Navigation Failed. Check Console for "CRASH DIAGNOSIS" Error.')),
             );
          }
        };
      } else if (startState == StartTripState.lateWithConfirmation) {
        // 2. Late start (<= 1 hour): show confirmation dialog
        onPressedAction = () {
          final lateMinutes = _calculateLateMinutes();
          _showLateStartConfirmationDialog(lateMinutes);
        };
      } else { 
        // 3. Cannot start (> 1 hour late or wrong date/status): show error dialog.
        final String reason = _getStartTripErrorReason();
        onPressedAction = () {
          _showStartTripErrorDialog(reason);
        };
        // Visually grey out the button for the 'cannotStart' state
        buttonColor = Colors.grey.shade600; 
      }
      
      final String btnLabel = currentStatus == 'ONGOING' ? 'Start Return Trip' : 'Start Trip';

      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          icon: const Icon(Icons.play_arrow_rounded, size: 18),
          label: Text(btnLabel),
          onPressed: onPressedAction, // Always set to an action (either navigate, confirm, or show error)
          style: ElevatedButton.styleFrom(
            backgroundColor: buttonColor, // Use calculated color
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            // Use custom color for disabled-like appearance
          ),
        ),
      ); 
    }
    
    if (currentStatus == 'IN_PROGRESS') {
       return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          icon: const Icon(Icons.event_available, size: 18),
          label: const Text('Complete Trip'),
          onPressed: _handleCompletion,
          style: ElevatedButton.styleFrom(
            backgroundColor: kCompletedColor,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      );
    }
    
    return const SizedBox.shrink();
  }
  
  // FIX: Updated all kApproveColor references to the new blue color
  Widget _buildApprovedByInfoRow(String? approvedBy, String? approvalDateTime) {
    if (approvedBy == null || approvedBy.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    final String approvedText = 'Approved by: $approvedBy';
    final String dateTimeText = 'Date/Time: ${approvalDateTime ?? 'N/A'}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: kApproveColor.withOpacity(0.05), // Uses new blue kApproveColor
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: kApproveColor.withOpacity(0.3)), // Uses new blue kApproveColor
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('APPROVAL DETAILS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: kApproveColor)), // Uses new blue kApproveColor
            const Divider(height: 12, color: Colors.transparent),
            Row(
              children: [
                const Icon(Icons.person_pin, size: 18, color: kApproveColor), // Uses new blue kApproveColor
                const SizedBox(width: 8),
                Expanded(child: Text(approvedText, style: TextStyle(fontSize: 15, color: kApproveColor, fontWeight: FontWeight.w500))), // Uses new blue kApproveColor
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.access_time_filled, size: 18, color: kApproveColor), // Uses new blue kApproveColor
                const SizedBox(width: 8),
                Expanded(child: Text(dateTimeText, style: TextStyle(fontSize: 15, color: kApproveColor, fontWeight: FontWeight.w500))), // Uses new blue kApproveColor
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRequesterInfoRowAlwaysShow(String? requesterName, String? userId) {
    // Always show requester, use userId as fallback
    final displayName = (requesterName != null && requesterName.isNotEmpty && requesterName != 'Loading...' && requesterName != 'N/A')
        ? requesterName
        : (userId ?? 'N/A');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Requester', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
          const SizedBox(height: 4),
          Text(
            displayName,
            style: const TextStyle(fontSize: 16, color: Color(0xFF2E3A59), fontWeight: FontWeight.w500),
          ),
          const Divider(height: 16),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String title, String? value) {
    if (value == null || value == 'N/A' || value.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    
    bool isLoading = value == 'Loading...';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
          const SizedBox(height: 4),
          Text(
            value, 
            style: TextStyle(
              fontSize: 16, 
              color: isLoading ? Colors.grey : const Color(0xFF2E3A59),
              fontStyle: isLoading ? FontStyle.italic : FontStyle.normal
            )
          ),
          const Divider(height: 16),
        ],
      ),
    );
  }
  
  Widget _buildDownloadableInfoRow(String title, String? docName, String? base64Data) {
    if (docName == null || docName == 'N/A' || docName.trim().isEmpty) {
      return _buildInfoRow(title, 'No Document Uploaded');
    }
    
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
            onTap: () => _showDocumentContentDialog(context, docName, base64Data), 
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: kPrimaryColor, size: 20),
                const SizedBox(width: 8),
                Expanded(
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
    if (value == null || value.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF8B97A6))),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  fontSize: 16, color: textColor, fontWeight: FontWeight.w500)),
          const Divider(height: 16),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String currentStatus = (bookingData['status']?.toUpperCase() ?? 'N/A'); 
    final bool showApprovalInfo = bookingData['approvedBy'] != null;

    final String? pickupDateSafe = _formatTimestamp(bookingData['pickupDate']);
    final String? returnDateSafe = _formatTimestamp(bookingData['returnDate']);
    final String? approvalDateSafe = _formatTimestamp(bookingData['approvalDateTime']);

    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kPrimaryColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () {
            Navigator.pop(context); 
          },
        ),
        title: const Text('Trip Details', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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
                  child: _buildDriverHeader(pickupDateSafe, currentStatus),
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
                      _buildApprovedByInfoRow(
                        bookingData['approvedBy'], 
                        approvalDateSafe,
                      ),
                    
                    _buildInfoRow('Booking ID', bookingData['bookingId']),
                    _buildRequesterInfoRowAlwaysShow(_displayRequesterName, bookingData['userId']),
                    _buildInfoRow('Department', bookingData['department']),
                    _buildInfoRow('Vehicle Type', bookingData['model']),
                    _buildInfoRow('Plate Number', bookingData['plate']),
                    // Display the original booking times
                    _buildInfoRow('Pick-Up Date & Time', pickupDateSafe),
                    _buildInfoRow('Return Date & Time', returnDateSafe),
                    _buildInfoRow('Number of Pax', bookingData['pax']?.toString() ?? 'N/A'),
                    
                    // Display the effective locations, which adjust for ONGOING status
                    _buildInfoRow('Destination', bookingData['effectiveDestination'] ?? bookingData['destination']),
                    _buildInfoRow('Pick-Up Location', bookingData['effectivePickupLocation'] ?? bookingData['pickupLocation']),
                    _buildInfoRow('Return Location', bookingData['returnLocation']),
                    
                    _buildInfoRow('Purpose of Booking', bookingData['purpose']),
                    
                    _buildInfoRow('Estimated KM', _estimatedKm),

                    _buildDownloadableInfoRow('Supported Document', _uploadedDocName, _uploadedDocumentBase64),
                    
                    _buildHighlightedInfoRow('Reason for Rejection', bookingData['rejectionReason'], kRejectColor),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      // Action buttons will now correctly trigger late start logic or error dialog
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(16.0),
        child: _buildDriverActionButtons(), 
      ),
    );
  }
}