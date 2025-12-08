import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; 
import 'DriHistory.dart'; 
import 'DriTrip.dart'; 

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

const String kDownloadBaseUrl = 'https://docs.google.com/gview?url=';
const String kDummyPdfUrl = 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf';

enum CallOption { requester, admin }

class DriverActions {
  static const String adminPhoneNumber = '0322221111';

  static Future<void> callNumber(String phoneNumber) async {
    debugPrint('Attempted to call $phoneNumber.');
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

  @override
  void initState() {
    super.initState();
    bookingData = widget.bookingDetails; 

    // Logic: Check if we already have a valid name, otherwise fetch it
    if (bookingData['requester'] != null && 
        bookingData['requester'] != 'Loading...' && 
        bookingData['requester'] != '') {
      _displayRequesterName = bookingData['requester'];
    } else {
      _fetchRequesterName();
    }
  }

  // --- Helper to fix Timestamp error ---
  String? _formatTimestamp(dynamic item) {
    if (item == null) return null;
    
    // If it's already a String, return it
    if (item is String) return item;
    
    // If it's a Firestore Timestamp, convert to String
    if (item is Timestamp) {
      DateTime date = item.toDate();
      // Format: YYYY-MM-DD • HH:MM
      String datePart = "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
      String timePart = "${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}";
      return "$datePart • $timePart";
    }

    return item.toString();
  }

  // --- Uses Document ID if Name is missing ---
  Future<void> _fetchRequesterName() async {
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
          // 1. Try to get 'name' or 'username'
          // 2. If those are null, fallback to the Document ID (doc.id)
          _displayRequesterName = data?['name'] ?? data?['username'] ?? doc.id;
        });
      } else if (mounted) {
         // Document doesn't exist? Show the UserID we have locally
         setState(() => _displayRequesterName = userId);
      }
    } catch (e) {
      debugPrint('Error fetching requester name: $e');
      // On error, show the UserID so the driver at least sees something
      if (mounted) setState(() => _displayRequesterName = userId);
    }
  }

  void _onCallOptionSelected(BuildContext context, CallOption result, String requesterPhone) {
    switch (result) {
      case CallOption.requester:
        DriverActions.callRequester(requesterPhone);
        break;
      case CallOption.admin:
        DriverActions.callAdmin();
        break;
    }
  }
  
  Future<void> _launchDownloadUrl(String docName) async {
    final String encodedUrl = Uri.encodeComponent(kDummyPdfUrl);
    final Uri launchUri = Uri.parse('$kDownloadBaseUrl$encodedUrl');
    debugPrint('Attempted to launch document URL $launchUri for $docName.');
  }

  Widget _buildPhoneIconButton(String requesterPhone) {
    final String status = bookingData['status']?.toUpperCase() ?? 'N/A';
    final bool canCallRequester = (status == 'ASSIGNED' || status == 'APPROVED' || status == 'IN_PROGRESS') && requesterPhone != 'N/A';
    final Color iconColor = canCallRequester ? Colors.green.shade600 : Colors.grey.shade400;

    return PopupMenuButton<CallOption>(
      onSelected: (result) => _onCallOptionSelected(context, result, requesterPhone),
      itemBuilder: (BuildContext context) => <PopupMenuEntry<CallOption>>[
        if (canCallRequester) 
          PopupMenuItem<CallOption>(
            value: CallOption.requester,
            child: ListTile(
              leading: const Icon(Icons.phone, color: kPrimaryColor),
              title: const Text('Call Requester'),
              subtitle: Text(requesterPhone),
              contentPadding: EdgeInsets.zero,
              dense: true,
            ),
          ),
        PopupMenuItem<CallOption>(
          value: CallOption.admin,
          child: ListTile(
            leading: const Icon(Icons.support_agent, color: kRejectColor),
            title: const Text('Call Admin'),
            subtitle: const Text(DriverActions.adminPhoneNumber),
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
          color: iconColor,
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
    final bool showCallButton = (currentStatus == 'ASSIGNED' || currentStatus == 'APPROVED' || currentStatus == 'IN_PROGRESS'); 
    final bool showApprovalInfo = bookingData['approvedBy'] != null;

    // Apply safe formatting to date fields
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
                  child: _buildDriverHeader(pickupDateSafe, showCallButton),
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
                    // Use the _displayRequesterName variable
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
                    _buildDownloadableInfoRow('Supported Document', bookingData['uploadedDocName']),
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
  
  Widget _buildDriverHeader(String? pickupDate, bool showCallIcon) {
    // If pickupDate was null, default to N/A
    final String safeDate = pickupDate ?? 'N/A • N/A';
    
    // Split safely
    final dateParts = safeDate.split('•');
    final date = dateParts[0].trim();
    final time = dateParts.length > 1 ? dateParts[1].trim() : '';
    
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showCallIcon) 
                    _buildPhoneIconButton(bookingData['requesterPhone']?.toString() ?? 'N/A'),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
  
  Widget _buildDriverActionButtons() {
    final String currentStatus = (bookingData['status']?.toUpperCase() ?? 'N/A');
    
    if (currentStatus == 'ASSIGNED' || currentStatus == 'APPROVED') {
      return Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              icon: const Icon(Icons.cancel, size: 18),
              label: const Text('Reject'),
              onPressed: () {
                // Add logic for driver to reject the trip
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: kRejectColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: ElevatedButton.icon(
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('Start Trip'),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => DriTripPage(tripDetails: bookingData),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimaryColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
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
  
  Widget _buildInfoRow(String title, String? value) {
    if (value == null || value == 'N/A' || value.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    
    // Check if loading to style differently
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
  
  Widget _buildDownloadableInfoRow(String title, String? docName) {
    if (docName == null || docName == 'N/A' || docName.trim().isEmpty) {
      return _buildInfoRow(title, 'No Document Uploaded');
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
          const SizedBox(height: 4),
          InkWell(
            onTap: () => _launchDownloadUrl(docName), 
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.picture_as_pdf, color: kRejectColor, size: 20),
                const SizedBox(width: 8),
                Text(
                  docName,
                  style: const TextStyle(
                    fontSize: 16, 
                    color: kPrimaryColor, 
                    decoration: TextDecoration.underline,
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.download, color: kPrimaryColor, size: 18),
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