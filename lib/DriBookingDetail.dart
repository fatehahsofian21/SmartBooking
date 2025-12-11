import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; 
import 'DriHistory.dart'; 
import 'DriTrip.dart'; 
import 'dart:convert'; 
import 'dart:typed_data'; 
import 'package:url_launcher/url_launcher.dart'; 
import 'package:flutter/foundation.dart' show kIsWeb; 
import 'package:share_plus/share_plus.dart'; 
// Conditional imports for mobile/desktop file system access
import 'dart:io' if (dart.library.html) 'dart:typed_data'; 
import 'package:path_provider/path_provider.dart' if (dart.library.html) 'package:path_provider.path_provider.dart';


// --- Brand Guideline Colors ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);
const Color kApproveColor = Color(0xFF28a745); 
const Color kRejectColor = Color(0xFFdc3545);
const Color kPending = Color(0xFFF39F21);
const Color kWarning = Color(0xFFA82525);
const Color kPrimaryDarkColor = Color.fromARGB(255, 24, 42, 94);
const Color kBorder = Color(0xFFCFD6DE);
const Color kCompletedColor = Color(0xFF17a2b8); 

// Centralized helper function to determine status color
Color _statusColor(String status) {
  switch (status.toUpperCase()) {
    case 'ASSIGNED':
      return kPrimaryColor; // Assigned status typically uses primary color
    case 'APPROVED':
      return kApproveColor; 
    case 'COMPLETED':
      return kCompletedColor; 
    case 'REJECTED':
      return kRejectColor; 
    case 'PENDING':
      return kPending; 
    case 'IN_PROGRESS':
      return kWarning; // Use a warning color for ongoing trip
    default:
      return Colors.grey;
  }
}

enum CallOption { requester, admin }
enum DocumentType { image, pdf, other, none }

class DriverActions {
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

  static Future<void> callRequester(String phoneNumber) async {
    debugPrint('Attempted to call Requester at $phoneNumber.');
    await callNumber(phoneNumber);
  }

  static Future<void> callAdmin() async {
    debugPrint('Attempted to call Admin ($adminPhoneNumber).');
    await callNumber(adminPhoneNumber);
  }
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

class _DriBookingDetailPageState extends State<DriBookingDetailPage> {
  late final Map<String, dynamic> bookingData;
  String _displayRequesterName = 'Loading...'; 
  String _estimatedKm = 'N/A';
  String? _uploadedDocName;
  String? _uploadedDocumentBase64;
  String? _requesterPhoneNumber; 


  @override
  void initState() {
    super.initState();
    bookingData = widget.bookingDetails; 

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

  // --- Helper to fix Timestamp error and format date/time ---
  String? _formatTimestamp(dynamic item) {
    if (item == null) return null;
    
    DateTime? date;

    if (item is Timestamp) {
      date = item.toDate();
    } else if (item is String) {
      // FIX: Try to parse the string (like ISO 8601) into a DateTime object
      date = DateTime.tryParse(item);
    } 

    if (date != null) {
      // Format: D MMM yyyy (E) • hh:mm a matches the image: 26 Nov 2025 (Wed) • 12:00 PM
      String day = date.day.toString(); // Non-padded day number
      String month = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][date.month - 1];
      String year = date.year.toString();
      // Dart's weekday starts at 1 (Mon), so index 0 is Mon.
      String weekday = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'][date.weekday - 1];
      
      String timeStr = _formatTime(date); 
      
      return "$day $month $year ($weekday) • $timeStr";
    }

    // Fallback for unhandled types or unparseable strings
    return item.toString();
  }
  
  // Reusable time formatter for consistency
  String _formatTime(DateTime dt) {
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, "0");
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $ampm';
  }

  // =========================================================
  // LOGIC FOR START TRIP BUTTON CONTROL
  // =========================================================
  
  // Helper to safely get DateTime from dynamic input for comparison
  DateTime? _getPickupDateTime() {
    final item = bookingData['pickupDate'];
    if (item == null) return null;

    if (item is Timestamp) {
      return item.toDate();
    } else if (item is String) {
      // Try to parse the string (like ISO 8601) into a DateTime object
      return DateTime.tryParse(item);
    }
    return null;
  }

  // Logic to check if the trip is available to start (Today's date and not past time)
  bool _canStartTrip() {
    final currentStatus = (bookingData['status']?.toUpperCase() ?? 'N/A');
    if (currentStatus != 'ASSIGNED' && currentStatus != 'APPROVED') {
      return false;
    }

    final pickupDateTime = _getPickupDateTime();
    if (pickupDateTime == null) return false;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final pickupDateOnly = DateTime(pickupDateTime.year, pickupDateTime.month, pickupDateTime.day);

    // 1. Check if the booking date is TODAY
    if (pickupDateOnly != today) {
      return false;
    }
    
    // 2. Check if the booking time has passed (past time on today's date)
    // Using a small buffer (e.g., 5 minutes) to consider it "passed" 
    const Duration timeBuffer = Duration(minutes: 5); 
    if (pickupDateTime.add(timeBuffer).isBefore(now)) {
        return false;
    }

    return true;
  }

  // Helper to get the specific reason for not starting (for the error message)
  String _getStartTripErrorReason() {
    final currentStatus = (bookingData['status']?.toUpperCase() ?? 'N/A');
    if (currentStatus != 'ASSIGNED' && currentStatus != 'APPROVED') {
      return 'Status is $currentStatus. Trip must be ASSIGNED or APPROVED.';
    }

    final pickupDateTime = _getPickupDateTime();
    if (pickupDateTime == null) return 'Error: Missing or invalid pickup date/time.';

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final pickupDateOnly = DateTime(pickupDateTime.year, pickupDateTime.month, pickupDateTime.day);
    
    if (pickupDateOnly != today) {
      final formattedDate = '${pickupDateOnly.day}/${pickupDateOnly.month}/${pickupDateOnly.year}';
      return 'Trip is scheduled for $formattedDate, not today.';
    }

    const Duration timeBuffer = Duration(minutes: 5); 
    if (pickupDateTime.add(timeBuffer).isBefore(now)) {
      final formattedTime = _formatTime(pickupDateTime); 
      return 'Scheduled time ($formattedTime) has already passed. Call admin for more.';
    }
    
    return 'Not Ready: Unknown Reason.'; 
  }

  // NEW METHOD: Show a modern AlertDialog for the error message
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
              const Text('Cannot Start Trip', style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          content: Text(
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

  // --- Fetches User Details (Name and Phone) ---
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
        // Check if phone number is available before attempting to call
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

  Widget _buildPhoneIconButton() {
    final String? requesterPhone = _requesterPhoneNumber;
    final String status = bookingData['status']?.toUpperCase() ?? 'N/A';
    // Only allow calling requester if they have a number AND the trip is active
    final bool canCallRequester = (status == 'ASSIGNED' || status == 'APPROVED' || status == 'IN_PROGRESS') && (requesterPhone != null && requesterPhone.trim().isNotEmpty);
    
    final String requesterNumberDisplay = requesterPhone ?? 'N/A (Not set)';
    final Color requesterColor = canCallRequester ? kPrimaryColor : Colors.grey.shade400; // BLUE for active, GRAY for inactive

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
          // Icon color remains kPrimaryColor (Blue) as requested by user text
          color: canCallRequester ? kPrimaryColor : Colors.grey.shade400,
          size: 24,
        ),
      ),
    );
  }

  Future<void> _handleCompletion() async {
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
              // Ensure we pop everything to the root and go to history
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
                  // REFINED: Use new header structure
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
                    _buildInfoRow('Requester', _displayRequesterName),
                    _buildInfoRow('Department', bookingData['department']),
                    _buildInfoRow('Vehicle Type', bookingData['model']),
                    _buildInfoRow('Plate Number', bookingData['plate']),
                    _buildInfoRow('Pick-Up Date & Time', pickupDateSafe),
                    _buildInfoRow('Return Date & Time', returnDateSafe),
                    _buildInfoRow('Number of Pax', bookingData['pax']?.toString() ?? 'N/A'),
                    _buildInfoRow('Destination', bookingData['destination']),
                    _buildInfoRow('Pick-Up Location', bookingData['pickupLocation']),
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
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(16.0),
        child: _buildDriverActionButtons(),
      ),
    );
  }
  
  // REFINED: Now matches the requested visual style of the image and the user's color instruction.
  Widget _buildDriverHeader(String? pickupDate, String? status) {
    final dateParts = (pickupDate ?? 'N/A • N/A').split('•');
    final date = dateParts[0].trim();
    final time = dateParts.length > 1 ? dateParts[1].trim() : '';
    
    // Matched variable name from image snippet
    final String currentStatus = (status?.toUpperCase() ?? 'N/A');
    final Color statusColor = _statusColor(currentStatus); // Calls the helper function

    // Only show the phone icon if status is active/assigned
    final bool showCallIcon = (currentStatus == 'ASSIGNED' || currentStatus == 'APPROVED' || currentStatus == 'IN_PROGRESS');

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
                // 1. Date (Top, Bold, Primary Color)
                Text(date, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: kPrimaryColor)),
                const SizedBox(height: 4),
                // 2. Time (Bottom, Subdued)
                Text(time, style: TextStyle(fontSize: 16, color: Colors.grey[700])),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Row(
            // Aligned right for Status and Phone
            children: [
              // 3. Status Badge (Light background, Status text color)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  // Light background color to match image
                  color: Colors.grey.shade100, 
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(currentStatus, style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 8),
              // 4. Phone Icon
              if (showCallIcon) 
                  _buildPhoneIconButton(), 
            ],
          ),
        ],
      ),
    );
  }
  
  Widget _buildDriverActionButtons() {
    final String currentStatus = (bookingData['status']?.toUpperCase() ?? 'N/A');
    
    if (currentStatus == 'ASSIGNED' || currentStatus == 'APPROVED') {
      
      // LOGIC: Check if trip can be started based on date/time
      final bool canStart = _canStartTrip();
      final String reason = _getStartTripErrorReason();
      
      final Widget startButton = SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          icon: const Icon(Icons.play_arrow_rounded, size: 18),
          label: const Text('Start Trip'),
          onPressed: canStart ? () { // Only enable if canStart is true
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => DriTripPage(tripDetails: bookingData),
              ),
            );
          } : null, // Set to null to truly disable the button
          style: ElevatedButton.styleFrom(
            backgroundColor: canStart ? kPrimaryColor : Colors.grey, // Grayed out if cannot start
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            disabledBackgroundColor: Colors.grey, // Ensure grayed look on disabled
            disabledForegroundColor: Colors.white,
          ),
        ),
      );

      // Wrap the disabled button with a GestureDetector to show the error dialog on 'click'
      if (!canStart) {
        return Stack( 
          children: [
            startButton,
            Positioned.fill(
              child: GestureDetector(
                onTap: () {
                  // NEW: Call the modern pop-up method
                  _showStartTripErrorDialog(reason); 
                },
                child: Container(color: Colors.transparent), // Invisible tap area
              ),
            ),
          ],
        );
      }
      
      return startButton; // Return the enabled button directly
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
  
  // Remaining UI building methods (Unchanged)
  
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
          color: kApproveColor.withOpacity(0.05),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: kApproveColor.withOpacity(0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('APPROVAL DETAILS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: kApproveColor)),
            const Divider(height: 12, color: Colors.transparent),
            Row(
              children: [
                const Icon(Icons.person_pin, size: 18, color: kApproveColor),
                const SizedBox(width: 8),
                Expanded(child: Text(approvedText, style: const TextStyle(fontSize: 15, color: kApproveColor, fontWeight: FontWeight.w500))),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.access_time_filled, size: 18, color: kApproveColor),
                const SizedBox(width: 8),
                Expanded(child: Text(dateTimeText, style: const TextStyle(fontSize: 15, color: kApproveColor, fontWeight: FontWeight.w500))),
              ],
            ),
          ],
        ),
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
}