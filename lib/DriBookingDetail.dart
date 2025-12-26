import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:smartbooking/DriTrip.dart'; 
import 'DriHistory.dart'; 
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
      return kApprovedColor; 
    case 'COMPLETED':
    case 'COMPLETE': 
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

// ==========================================================
// FIX: Updated logic for effectivePickupLocation and effectiveDestination
// ==========================================================
Map<String, dynamic> enrichBookingData(Map<String, dynamic> booking) {
  // Use non-null original locations as base
  final originalPickup = booking['pickupLocation'] ?? 'N/A';
  final originalDestination = booking['destination'] ?? 'N/A';
  
  // returnLocation is usually the original pickupLocation, but we respect the field if set.
  final originalReturnLocation = booking['returnLocation'] ?? originalPickup; 

  return {
    ...booking,
    'rawPickupDate': booking['pickupDateTime'], 
    // FIX: Ensure 'requester' is initialized, even if it's 'Loading...'
    'requester': booking['requester'] ?? 'Loading...', 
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
    'destination': originalDestination, // Keep original value here
    'pickupLocation': originalPickup, // Keep original value here
    'returnLocation': originalReturnLocation, // Keep original value here
    'rawReturnDate': booking['returnDateTime'],
    
    // Effective Pickup Location: Swaps to Original Destination for ONGOING trip
    'effectivePickupLocation': (() {
      final st = (booking['status'] ?? '').toString().toUpperCase();
      if (st == 'ONGOING') {
        // Return Leg Pickup: The original destination
        return originalDestination;
      }
      // Outbound Leg Pickup: The original pickup location
      return originalPickup;
    })(),
    
    // Effective Destination: Swaps to Original Return Location for ONGOING trip
    'effectiveDestination': (() {
      final st = (booking['status'] ?? '').toString().toUpperCase();
      if (st == 'ONGOING') {
        // Return Leg Destination: The original return location (back to pickup spot)
        return originalReturnLocation;
      }
      // Outbound Leg Destination: The original destination
      return originalDestination;
    })(),
    
    // Effective Pickup Date/Time: Uses returnDateTime for ONGOING trip
    'effectivePickupDateTime': (() {
      final st = (booking['status'] ?? '').toString().toUpperCase();
      if (st == 'ONGOING') return booking['returnDateTime'] ?? booking['pickupDateTime'];
      return booking['pickupDateTime'];
    })(),
    
    'purpose': booking['purpose'] ?? 'N/A',
    'rejectionReason': booking['rejectionReason'],
    'userId': booking['userId'] ?? booking['userID'],
    'bookingId': booking['bookingId'] ?? 'N/A',
    'status': (() {
      final rawStatus = booking['status'] ?? 'APPROVED';
      if (rawStatus is String && rawStatus.toUpperCase() == 'ASSIGNED') return 'APPROVED';
      return rawStatus;
    })(),
    'pickupDateTime': booking['pickupDateTime'], 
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
  // FIX: Use 'requester' from enriched data
  String _displayRequesterName = 'Loading...'; 
  String _estimatedKm = 'N/A';
  String? _uploadedDocName;
  String? _uploadedDocumentBase64;
  String? _requesterPhoneNumber; 
  
  static const Duration _maxLateTolerance = Duration(hours: 1); 

  @override
  void initState() {
    super.initState();
    bookingData = enrichBookingData(widget.bookingDetails); 

    _estimatedKm = bookingData['estimatedKm']?.toString() ?? 'N/A';
    _uploadedDocName = bookingData['uploadedDocumentName'] ?? bookingData['uploadedDocName'] ?? 'N/A';
    _uploadedDocumentBase64 = bookingData['uploadedDocumentBase64'];
    _displayRequesterName = bookingData['requester']; // Initialize with enriched data

    if (_displayRequesterName.toUpperCase() == 'N/A' || _displayRequesterName == 'Loading...') {
      _fetchRequesterDetails(); 
    } else {
       // If requester name is already here, use the phone from enriched data
       _requesterPhoneNumber = bookingData['requesterPhone'];
    }
  }

  // =========================================================================
  // ADDED: Method to sync status update to both Firestore locations
  // =========================================================================
  Future<void> _syncStatusToFirestore(String newStatus) async {
    final String? userId = bookingData['userId'];
    final String? bookingId = bookingData['bookingId'];
    // We usually get the internal doc ID from the previous screen/snapshot
    final String? personalDocId = widget.bookingDetails['docId']; 

    if (userId == null || bookingId == null || bookingId == 'N/A') {
      debugPrint('Sync Error: Missing IDs');
      return;
    }

    try {
      WriteBatch batch = FirebaseFirestore.instance.batch();

      // 1. Update the global trip_status collection (if applicable)
      // This is generally where the main document lives for assigned trips
      DocumentReference globalRef = FirebaseFirestore.instance.collection('trip_status').doc(bookingId);
      // Check if it exists and update if security rules allow
      if ((await globalRef.get()).exists) {
        batch.update(globalRef, {'status': newStatus});
      }

      // 2. Update the user's personal 'bookings' collection (if personalDocId exists)
      // Note: Assuming a 'bookings' collection for the requester's own bookings
      if (personalDocId != null) {
        DocumentReference userBookingRef = FirebaseFirestore.instance.collection('user').doc(userId).collection('bookings').doc(personalDocId);
        // Check if it exists and update
        if ((await userBookingRef.get()).exists) {
           batch.update(userBookingRef, {'status': newStatus});
        }
      }
      
      // 3. Update the driver's assigned_trip collection (where it was fetched from in DriDash)
      final String? assignedDriverId = bookingData['assignedDriver'];
      // The trip might have come from the assigned_trip list, so we update it here
      if (personalDocId != null && assignedDriverId != null && assignedDriverId.isNotEmpty) {
           DocumentReference driverRef = FirebaseFirestore.instance.collection('user').doc(assignedDriverId).collection('assigned_trip').doc(personalDocId);
           batch.update(driverRef, {'status': newStatus});
      }

      await batch.commit();
      
      if (mounted) {
        setState(() {
          bookingData['status'] = newStatus;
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
    final status = (bookingData['status']?.toString().toUpperCase() ?? '');
    final rawData = status == 'ONGOING' ? bookingData['rawReturnDate'] ?? bookingData['returnDateTime'] : bookingData['rawPickupDate'] ?? bookingData['pickupDateTime'];
    debugPrint('[DATE PARSING] Raw Data: $rawData');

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
    final currentStatus = (bookingData['status']?.toUpperCase() ?? 'N/A');
    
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
                const TextSpan(text: ' late for the scheduled trip.\n\nAre you sure you want to start navigation now?'),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel', style: TextStyle(color: kRejectColor)),
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
            TextButton(
              child: const Text('Start Trip', style: TextStyle(color: kApprovedColor, fontWeight: FontWeight.bold)),
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                // SYNC TO FIRESTORE
                await _syncStatusToFirestore('IN_PROGRESS');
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
    final currentStatus = (bookingData['status']?.toUpperCase() ?? 'N/A');
    final pickupDateTime = _getPickupDateTime();
    
    if (currentStatus != 'APPROVED' && currentStatus != 'ONGOING' && currentStatus != 'ASSIGNED') return 'Status is $currentStatus. Trip must be APPROVED, ASSIGNED, or ONGOING.';
    if (pickupDateTime == null) return 'Error: Missing or invalid pickup date/time.';

    final now = DateTime.now();
    
    if (pickupDateTime.year != now.year || pickupDateTime.month != now.month || pickupDateTime.day != now.day) return 'Trip is not scheduled for today.';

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
              onPressed: () {
                Navigator.of(dialogContext).pop();
                DriverActions.callAdmin();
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

  // FIX: Fetch requester details from 'user' collection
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
          // Use 'name' or 'username' if available, otherwise the document ID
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
      if (mounted) setState(() => _displayRequesterName = userId);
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
                Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (context) => const DriHistoryPage()), (route) => false);
              },
              child: const Text('OK'),
            )
          ],
        ),
      );
    }
  }
  
  Widget _buildPhoneIconButton() {
    final String? requesterPhone = _requesterPhoneNumber;
    final String status = bookingData['status']?.toUpperCase() ?? 'N/A';
    final bool canCallRequester = (status == 'APPROVED' || status == 'IN_PROGRESS' || status == 'ASSIGNED' || status == 'ONGOING');
    return PopupMenuButton<CallOption>(
      onSelected: (result) => _onCallOptionSelected(context, result, requesterPhone ?? 'N/A'),
      itemBuilder: (context) => [
        PopupMenuItem(
          value: CallOption.requester,
          enabled: canCallRequester,
          child: ListTile(
            leading: Icon(Icons.person, color: canCallRequester ? kPrimaryColor : Colors.grey),
            title: const Text('Call Requester'),
            subtitle: Text(requesterPhone ?? 'N/A'),
            trailing: canCallRequester ? const Icon(Icons.call, color: kApprovedColor) : null,
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: CallOption.admin,
          child: ListTile(
            leading: const Icon(Icons.support_agent, color: kRejectColor),
            title: const Text('Call Admin'),
            subtitle: const Text(DriverActions.adminPhoneNumber),
            trailing: const Icon(Icons.call, color: kApprovedColor),
          ),
        ),
      ],
      child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.phone_rounded, color: kPrimaryColor)),
    );
  }

  Widget _buildDriverHeader(String? pickupDate, String? status) {
    final dateParts = (pickupDate ?? 'N/A • N/A').split('•');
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
              Text(dateParts.length > 1 ? dateParts[1].trim() : 'N/A', style: TextStyle(fontSize: 16, color: Colors.grey[700])),
            ]),
          ),
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(6)),
              child: Text(currentStatus, style: TextStyle(color: _statusColor(currentStatus), fontSize: 12, fontWeight: FontWeight.bold)),
            ),
            if (currentStatus == 'APPROVED' || currentStatus == 'IN_PROGRESS' || currentStatus == 'ONGOING' || currentStatus == 'ASSIGNED') _buildPhoneIconButton(),
          ]),
        ],
      ),
    );
  }
  
  Widget _buildDriverActionButtons() {
    final String currentStatus = (bookingData['status']?.toUpperCase() ?? 'N/A');
    if (currentStatus == 'APPROVED' || currentStatus == 'ONGOING' || currentStatus == 'ASSIGNED') {
      final state = _getStartTripState();
      VoidCallback onPressedAction;
      Color buttonColor = kPrimaryColor;
      
      if (state == StartTripState.canStart) {
        onPressedAction = () async {
          // SYNC TO FIRESTORE
          await _syncStatusToFirestore('IN_PROGRESS');
          if (mounted) {
             Navigator.push(context, MaterialPageRoute(builder: (context) => DriTripPage(tripDetails: bookingData)));
          }
        };
      } else if (state == StartTripState.lateWithConfirmation) {
        onPressedAction = () => _showLateStartConfirmationDialog(_calculateLateMinutes());
      } else { 
        onPressedAction = () => _showStartTripErrorDialog(_getStartTripErrorReason());
        buttonColor = Colors.grey.shade600; 
      }
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(currentStatus == 'ONGOING' ? 'Start Return Trip' : 'Start Trip'),
          onPressed: onPressedAction,
          style: ElevatedButton.styleFrom(backgroundColor: buttonColor, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
        ),
      ); 
    }
    if (currentStatus == 'IN_PROGRESS') {
       return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          icon: const Icon(Icons.event_available),
          label: const Text('Complete Trip'),
          onPressed: _handleCompletion,
          style: ElevatedButton.styleFrom(backgroundColor: kCompletedColor, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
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
          Text('Approved by: $approvedBy', style: const TextStyle(fontSize: 15, color: kApprovedColor, fontWeight: FontWeight.w500)),
          Text('Date/Time: ${approvalDateTime ?? 'N/A'}', style: const TextStyle(fontSize: 15, color: kApprovedColor, fontWeight: FontWeight.w500)),
        ]),
      ),
    );
  }

  Widget _buildInfoRow(String title, String? value) {
    if (value == null || value == 'N/A' || value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(fontSize: 16, color: Color(0xFF2E3A59))),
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

  @override
  Widget build(BuildContext context) {
    final String currentStatus = (bookingData['status']?.toUpperCase() ?? 'N/A'); 
    final String? pickupDateSafe = _formatTimestamp(bookingData['pickupDate']);
    final String? returnDateSafe = _formatTimestamp(bookingData['returnDate']);
    final String? approvalDateSafe = _formatTimestamp(bookingData['approvalDateTime']);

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
                if (bookingData['approvedBy'] != null) _buildApprovedByInfoRow(bookingData['approvedBy'], approvalDateSafe),
                _buildInfoRow('Booking ID', bookingData['bookingId']),
                _buildInfoRow('Requester', _displayRequesterName), // Requester Name added
                _buildInfoRow('Requester Phone', _requesterPhoneNumber), // Requester Phone added
                _buildInfoRow('Vehicle Type', bookingData['model']),
                _buildInfoRow('Plate Number', bookingData['plate']),
                _buildInfoRow('Pick-Up Date & Time', pickupDateSafe),
                _buildInfoRow('Return Date & Time', returnDateSafe),
                _buildInfoRow('Number of Pax', bookingData['pax']?.toString()),
                // Use the effective fields here for the displayed route
                _buildInfoRow('Pick-Up Location (Current)', bookingData['effectivePickupLocation']),
                _buildInfoRow('Destination (Current)', bookingData['effectiveDestination']),
                _buildInfoRow('Purpose', bookingData['purpose']),
                _buildInfoRow('Estimated KM', _estimatedKm),
                _buildDownloadableInfoRow('Supported Document', _uploadedDocName, _uploadedDocumentBase64),
              ]),
            ),
          ]),
        ),
      ),
      bottomNavigationBar: Padding(padding: const EdgeInsets.all(16.0), child: _buildDriverActionButtons()),
    );
  }
}