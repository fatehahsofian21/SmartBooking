import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart'; 
import 'package:flutter/foundation.dart' show kIsWeb; 
import 'package:share_plus/share_plus.dart'; 

// PDF IMPORTS
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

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
    
    String rawStatus = (data['status'] as String? ?? 'PENDING').toUpperCase();
    // Standardize CANCELED (single L) to CANCELLED (double L) for app logic consistency
    if (rawStatus == 'CANCELED') {
        rawStatus = 'CANCELLED';
    }

    return Booking(
      bookingId: data['docId'] ?? data['bookingId'] ?? 'N/A',
      userId: data['userId'] ?? 'N/A',
      vehiclePlate: data['vehiclePlate'] ?? 'N/A',
      vehicleModel: data['vehicleModel'] ?? 'N/A',
      pickupDateTime: parseDate(data['pickupDateTime']) ?? DateTime.now(),
      returnDateTime: parseDate(data['returnDateTime']) ?? DateTime.now(),
      status: rawStatus, // Use standardized status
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
const Color kCancelledColor = kRejectColor; // Red for cancelled status

Color _statusColor(String? status) {
  switch (status?.toUpperCase()) {
    case 'PENDING': return kPending;
    case 'ONGOING': return kPrimaryColor;
    case 'APPROVED': return kApprovedColor;
    case 'COMPLETE': 
    case 'COMPLETED': return kCompletedColor; 
    case 'REJECTED': return kRejectColor;
    case 'CANCELLED': return kCancelledColor; // Check for standardized 'CANCELLED'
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
    final String cleanNumber = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), ''); 
    final Uri launchUri = Uri(scheme: 'tel', path: cleanNumber);
    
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
// 2. MAIN PAGE: AppBookingDetailPage (MODIFIED FOR PDF)
// =========================================================

class AppBookingDetailPage extends StatefulWidget {
  final Map<String, dynamic> bookingDetails;
  final String? sourcePage;
  final String userRole;
  final String searchQuery; // <<< ADDED SEARCH QUERY >>>

  const AppBookingDetailPage({
    super.key,
    required this.bookingDetails,
    this.sourcePage,
    this.userRole = 'approver', 
    this.searchQuery = '', // <<< ADDED DEFAULT VALUE >>>
  });

  @override
  State<AppBookingDetailPage> createState() => _AppBookingDetailPageState();
}

class _AppBookingDetailPageState extends State<AppBookingDetailPage> {
  late final Map<String, dynamic> bookingData;
  
  // These are required to be stateful because they load asynchronously
  String _requesterDisplayName = 'Loading...';
  String _requesterDepartment = 'Loading...';
  String? _requesterPhoneNumber; 
  
  // FINAL: Added a private controller for the key pickup note
  final TextEditingController _keyPickupNoteController = TextEditingController();

  final List<Map<String, String>> availableVehicles = [
    {'plate': 'BNM7729', 'type': 'Car', 'model': 'Toyota Alphard'}, 
    {'plate': 'VNH6542', 'type': 'Car', 'model': 'Toyota Camry'},   
    {'plate': 'WWJ6735', 'type': 'Van', 'model': 'Toyota Hiace'},   
    {'plate': 'BRU4484', 'type': 'Van', 'model': 'Nissan Urvan'},   
    {'plate': 'ABC4567', 'type': 'Bus', 'model': 'Hino S\'elega'},  
  ];

  
  List<Map<String, String>> _availableDrivers = [];
  bool _isLoadingDrivers = true;

  @override
  void initState() {
    super.initState();
    _parseBookingData();
    _fetchRequesterDetails();
    _fetchAvailableDrivers(); 
  }

  Future<void> _fetchAvailableDrivers() async {
    if (!mounted) return;
    try {
      final QuerySnapshot driverSnapshot = await FirebaseFirestore.instance
          .collection('user')
          .where('role', whereIn: ['driver', 'driver_a']) 
          .get();

      final List<Map<String, String>> drivers = [];
      for (var doc in driverSnapshot.docs) {
        final data = doc.data() as Map<String, dynamic>;
        drivers.add({
          'id': doc.id,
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


  // FIXED: Fetch details by UID field to get actual name and department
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
      // Searching by 'uid' field as seen in your screenshot
      final QuerySnapshot userQuery = await FirebaseFirestore.instance
          .collection('user') 
          .where('uid', isEqualTo: userId)
          .limit(1)
          .get();

      if (userQuery.docs.isNotEmpty) {
        final data = userQuery.docs.first.data() as Map<String, dynamic>;
        setState(() {
          _requesterDisplayName = data['name'] ?? userId; 
          // Matches 'departmentName' from screenshot
          _requesterDepartment = data['departmentName'] ?? 'N/A'; 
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
        // Keeps the date format consistent (dd MMM yyyy (E) • hh:mm a)
        return DateFormat('dd MMM yyyy (E) • hh:mm a').format(dt);
      }
      return val.toString();
    }
    
    String resolvedStatus = (raw['status'] as String? ?? 'PENDING').toUpperCase();
    // FIX: Standardize 'CANCELED' (single L from Firestore) to 'CANCELLED' (double L)
    if (resolvedStatus == 'CANCELED') {
        resolvedStatus = 'CANCELLED'; 
    }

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
      
      'status': resolvedStatus, // Use the standardized status
      // driverName can be an ID, a name, or 'No Driver'/null
      'driverName': raw['assignedDriver'] ?? (isApprovedOrAssigned ? 'N/A' : null), 
      'rejectionReason': raw['rejectionReason'],
      'approvedBy': raw['approvedBy'] ?? (isApprovedOrAssigned ? 'N/A' : null),
      'approvalDateTime': formatDate(raw['approvalDateTime']),
      'vehicleChangeReason': raw['vehicleChangeReason'], // Added for completeness
      'noDriverReason': raw['noDriverReason'], // Added for completeness

      // NEW FIELD: Key Pickup Note for self-pickup
      'keyPickupNote': raw['keyPickupNote'], 

      // ADDED CANCELLATION FIELDS (from the approval_status document)
      'cancellationReason': raw['cancellationReason'], 
      'cancelledBy': raw['cancellationBy'], 
      'cancellationDateTime': formatDate(raw['cancellationDateTime']), 
    };
  }

  // Helper to extract the date part from "dd MMM yyyy (E) • hh:mm a"
  String _extractDatePart(String formattedDate) {
      if (formattedDate == 'N/A') return 'N/A';
      return formattedDate.split('•')[0].trim(); // "dd MMM yyyy (E)"
  }
  
  // Helper to extract the time part from "dd MMM yyyy (E) • hh:mm a"
  String _extractTimePart(String formattedDate) {
      if (formattedDate == 'N/A' || !formattedDate.contains('•')) return 'N/A';
      return formattedDate.split('•')[1].trim(); // "hh:mm a"
  }
  
  // NEW: PDF GENERATION FUNCTION (MODIFIED to use manual pw.Table for absolute colon alignment)
  Future<Uint8List> _generateApprovalPdf({
    required Map<String, dynamic> finalBookingData,
    required String requesterName,
    required String requesterDepartment,
    required String requesterEmail,
  }) async {
    final pdf = pw.Document();

    // Prepare data for PDF
    final String plate = finalBookingData['vehiclePlate'] ?? 'N/A';
    final String model = finalBookingData['vehicleModel'] ?? 'N/A';
    final String pickupDateFormatted = finalBookingData['pickupDate'] ?? 'N/A';
    final String returnDateFormatted = finalBookingData['returnDate'] ?? 'N/A';
    final String dateRange = '${_extractDatePart(pickupDateFormatted)} - ${_extractDatePart(returnDateFormatted)}';
    final String timeRange = '${_extractTimePart(pickupDateFormatted)} - ${_extractTimePart(returnDateFormatted)}';
    String approvedByDisplay = finalBookingData['approvedBy'] ?? (FirebaseAuth.instance.currentUser?.email ?? 'Admin');
    
    // Data rows for the PDF table (Label : Value)
    // NOTE: The colon has been removed from the label in this list
    final List<List<String>> data = [
      ['Application No.', finalBookingData['bookingId'] ?? 'N/A'],
      ['Status', finalBookingData['status'] ?? 'APPROVED'],
      ['Requester Name', requesterName],
      ['Department', requesterDepartment],
      ['Vehicle Model', '$model ($plate)'],
      ['Date', dateRange],
      ['Time', timeRange],
      ['Pax', '${finalBookingData['pax']?.toString() ?? 'N/A'} Persons'],
      ['Destination', finalBookingData['destination'] ?? 'N/A'],
      ['Pickup Location', finalBookingData['pickupLocation'] ?? 'N/A'],
      ['Return Location', finalBookingData['returnLocation'] ?? 'N/A'],
      ['Estimated KM', finalBookingData['estimatedKm'] ?? 'N/A'],
      ['Purpose', finalBookingData['purpose'] ?? 'N/A'],
      ['Approved By', approvedByDisplay],
      ['Key Pickup Note', finalBookingData['keyPickupNote'] ?? 'N/A'],
    ];

    final PdfColor darkTextColor = PdfColor.fromInt(kPrimaryDarkColor.value);
    final PdfColor blueColor = PdfColor.fromInt(kPrimaryColor.value);
    
    // ** FIX: Manually construct pw.TableRows for full control over alignment and styling **
    final List<pw.TableRow> tableRows = data.map((row) {
      final String label = row[0];
      final String value = row[1];
      final bool isApplicationNoRow = label.startsWith('Application No.');

      // Define style based on the row content
      final pw.TextStyle labelStyle = pw.TextStyle(
        fontSize: 11,
        // Revert: No special color for the label itself, only bolding for Application No.
        fontWeight: isApplicationNoRow ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: darkTextColor,
      );
      
      final pw.TextStyle valueStyle = pw.TextStyle(
        fontSize: 11,
        fontWeight: isApplicationNoRow ? pw.FontWeight.bold : pw.FontWeight.normal,
        // Application No. value is blue in the image, others are black/dark.
        color: isApplicationNoRow ? blueColor : darkTextColor, 
      );

      return pw.TableRow(
        verticalAlignment: pw.TableCellVerticalAlignment.top,
        children: [
          // Column 1: Label (Left Aligned, wide column)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 0), 
            child: pw.Text(
              label,
              textAlign: pw.TextAlign.left, 
              style: labelStyle,
            ),
          ),
          // Column 2: Colon (Right Aligned, Narrow Column - the alignment key)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: pw.Text(
              ":", // The colon
              textAlign: pw.TextAlign.right, 
              style: labelStyle, // Use label style for consistency
            ),
          ),
          // Column 3: Value (Left Aligned, minimal left padding to start right after colon)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4), 
            child: pw.Text(
              value,
              textAlign: pw.TextAlign.left, 
              style: valueStyle,
            ),
          ),
        ],
      );
    }).toList();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('Vehicle Booking Approval Confirmation', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: darkTextColor)),
              pw.SizedBox(height: 10),
              pw.Text('Following is the confirmation of your vehicle booking approval. Please find the details below:', style: const pw.TextStyle(fontSize: 12)),
              pw.SizedBox(height: 20),
              
              // Use a full pw.Table for absolute alignment control
              pw.Table(
                border: null, // No borders
                columnWidths: {
                    // C0: Label (Left Aligned) | C1: Colon (Right Aligned in narrow column) | C2: Value (Left Aligned)
                    0: const pw.FlexColumnWidth(3.5), // Label Column
                    1: const pw.FlexColumnWidth(0.15), // Colon Column (The smaller the Flex width, the tighter the colon cluster)
                    2: const pw.FlexColumnWidth(6.35), // Value Column
                },
                children: tableRows, 
              ),

              pw.SizedBox(height: 30),
              pw.Text('Note: Approved. Please ensure the vehicle is returned in an orderly state after use. Thank you.', style: pw.TextStyle(fontSize: 10, fontStyle: pw.FontStyle.italic)),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  // ** MODIFIED: PDF SENDING FUNCTION (Added instruction to email body and removed 'recipients') **
  Future<void> _sendApprovalPdf({
    required String toEmail,
    required Map<String, dynamic> finalBookingData,
  }) async {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Generating PDF confirmation...'),
    ));
    
    try {
      final pdfBytes = await _generateApprovalPdf(
        finalBookingData: finalBookingData,
        requesterName: _requesterDisplayName,
        requesterDepartment: _requesterDepartment,
        requesterEmail: toEmail,
      );

      final String fileName = 'Booking_Approval_${finalBookingData['bookingId'] ?? 'N/A'}.pdf';
      
      if (kIsWeb) {
        // Web: Directly download the PDF
        final blob = base64Encode(pdfBytes);
        final href = 'data:application/pdf;base64,$blob';
        
        final Uri launchUri = Uri.parse(href);
        await launchUrl(launchUri, mode: LaunchMode.externalApplication); 

        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF $fileName generated and downloading.')));

      } else {
        // Mobile/Desktop: Save to temp directory and use share_plus
        final directory = await getTemporaryDirectory();
        final filePath = '${directory.path}/$fileName';
        final file = File(filePath);
        await file.writeAsBytes(pdfBytes);
        
        // ** REFINED EMAIL BODY with instruction for approver **
        final shareText = 
          'Dear $_requesterDisplayName,\n\n'
          'Your vehicle booking request (ID: ${finalBookingData['bookingId'] ?? 'N/A'}) has been APPROVED.\n\n'
          'Please find the official Vehicle Booking Approval Confirmation PDF attached to this email.\n\n'
          '*** Important: This email must be sent to $toEmail. Please manually enter this address in the "To" field. ***\n\n'
          'Thank you.\n'
          'System Administrator\n'
          'Vehicle Booking System\n\n' // Add new lines
          '*** Important: This is an automatically generated email. Please do not reply'; // <--- ADDED LINE

        // ** END REFINED EMAIL BODY **

        // Use Share.shareXFiles for attachment functionality
        await Share.shareXFiles(
          [XFile(filePath)],
          subject: '✅ Vehicle Booking Approved: ${finalBookingData['vehicleModel']} (${finalBookingData['vehiclePlate'] ?? 'N/A'})',
          text: shareText,
          // 'recipients' parameter is intentionally omitted to avoid the previous error, as it's not reliable with attachments.
        );
        
        // Clean up the temporary file immediately after sharing on platforms where possible
        if (await file.exists()) {
             await file.delete(); 
        }

        // UPDATED SNACKBAR: Simplified, confirming the share has been launched.
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('PDF $fileName attached. Please check your email app to send to $toEmail.'),
          backgroundColor: kApprovedColor,
        ));
      }

    } catch (e) {
      debugPrint('Error generating/sharing PDF: $e');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Error generating PDF. Please approve manually. Error: $e'),
        backgroundColor: kRejectColor,
      ));
    }
  }


  void _onCallOptionSelected(BuildContext context, CallOption result) {
    if (result == CallOption.admin) {
      AppActions.callAdmin();
    } else if (result == CallOption.requester) {
      final String? number = _requesterPhoneNumber;
      if (number != null && number.isNotEmpty) {
        AppActions.callNumber(number);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Requester did not insert a phone number yet.'),
          backgroundColor: kWarning,
        ));
      }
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
    Navigator.of(context).pop(); 
    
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
              icon: const Icon(Icons.download, color: kApprovedColor),
              label: const Text('Download'),
              onPressed: () => _downloadDocumentDirectly(dialogContext, docName, base64Data),
            ),
          ],
        );
      },
    );
  }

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
                    
                    Map<String, dynamic> rejectUpdateData = {
                          'status': 'REJECTED',
                          'rejectionReason': reasonController.text,
                          'rejectedBy': FirebaseAuth.instance.currentUser?.uid ?? 'Admin',
                          'rejectionDateTime': FieldValue.serverTimestamp(),
                          'keyPickupNote': FieldValue.delete(), // Ensure note is removed on rejection
                    };

                    await FirebaseFirestore.instance
                        .collection('user')
                        .doc(userId)
                        .collection('bookings')
                        .doc(bookingId)
                        .update(rejectUpdateData);
                    
                    await FirebaseFirestore.instance
                        .collection('approval_status')
                        .doc(bookingId) 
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
    final bool requireDriver = bookingData['requireDriver'] == true;
    
    if (requireDriver && _isLoadingDrivers) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Drivers are still loading... Please wait.')));
      return;
    }
    
    final formKey = GlobalKey<FormState>();
    final carChangeReasonController = TextEditingController();
    final noDriverReasonController = TextEditingController();
    final keyPickupNoteController = TextEditingController(); // NEW CONTROLLER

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
            
            // NEW LOGIC: Determine if the key pickup note field should be shown
            // It's shown if driver is not required, OR if approver selects 'No Driver' option
            final bool showKeyPickupNote = !requireDriver || selectedDriverId == 'NO_DRIVER';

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
                                child: Text('${d['name']} (${d['id']!.substring(0, 6)}...)', overflow: TextOverflow.ellipsis, maxLines: 1) 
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

                      // --- NEW: KEY PICKUP NOTE (Conditional for self-pickup) ---
                      if (showKeyPickupNote) ...[
                        const SizedBox(height: 20),
                        const Text(
                          'Key Pickup Note (Required for user pickup):',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: keyPickupNoteController,
                          decoration: const InputDecoration(
                            labelText: 'Key Pickup Location and Time',
                            hintText: 'e.g., Pickup key at Security Counter, Level 1 at 9:00 AM',
                            border: OutlineInputBorder(),
                          ),
                          // REQUIRED Validator
                          validator: (value) => value == null || value.trim().isEmpty ? 'Key pickup note is required.' : null,
                          maxLines: 3,
                        ),
                      ],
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
                    // Validate the form content
                    if (!formKey.currentState!.validate()) {
                      return;
                    }

                    try {
                      final vehicleObj = availableVehicles.firstWhere((v) => v['plate'] == initialSelectedPlate);
                      
                      String bookingId = bookingData['bookingId'];
                      String userId = bookingData['userId'];

                      if (userId.isEmpty) throw "User ID missing";
                      
                      String assignedDriverValue;
                      bool isDriverAssigned = false; 
                      bool userWillPickup = false; // NEW FLAG

                      if (!requireDriver) {
                         // Case 1: Driver was NOT required (User pickup)
                         assignedDriverValue = 'No Driver Required';
                         userWillPickup = true;
                      } else if (selectedDriverId == 'NO_DRIVER') {
                         // Case 2: Driver WAS required, but approver selected 'No Driver' (User pickup override)
                         assignedDriverValue = 'No Driver';
                         userWillPickup = true;
                      } else {
                         // Case 3: Driver WAS required and a driver is assigned
                         assignedDriverValue = selectedDriverId!;
                         isDriverAssigned = true;
                      }
                      
                      const String finalStatus = 'APPROVED';

                      Map<String, dynamic> updateData = {
                        'status': finalStatus, 
                        'vehiclePlate': vehicleObj['plate'],
                        'vehicleModel': vehicleObj['model'],
                        'approvedBy': FirebaseAuth.instance.currentUser?.uid ?? 'Admin',
                        'approvalDateTime': FieldValue.serverTimestamp(),
                        'assignedDriver': assignedDriverValue,
                        'driverRequired': isDriverAssigned, // Explicitly set driverRequired for clarity
                      };
                      
                      if (carChangeReasonController.text.isNotEmpty) {
                          updateData['vehicleChangeReason'] = carChangeReasonController.text;
                      }
                      
                      // Handle No Driver Reason and Key Pickup Note for user-pickup scenarios
                      if (userWillPickup) {
                          if (requireDriver && selectedDriverId == 'NO_DRIVER') {
                              updateData['noDriverReason'] = noDriverReasonController.text;
                          } else {
                              updateData['noDriverReason'] = FieldValue.delete();
                          }
                          
                          // CRITICAL: Add the new note field
                          updateData['keyPickupNote'] = keyPickupNoteController.text.trim();
                          
                      } else {
                          // Ensure note and no-driver reason fields are removed/nullified if a driver is assigned
                          updateData['keyPickupNote'] = FieldValue.delete();
                          updateData['noDriverReason'] = FieldValue.delete();
                      }

                      // 1. Update User's Booking
                      await FirebaseFirestore.instance
                          .collection('user')
                          .doc(userId)
                          .collection('bookings')
                          .doc(bookingId)
                          .update(updateData);

                      // 2. Update Master Approval Status
                      await FirebaseFirestore.instance
                          .collection('approval_status')
                          .doc(bookingId) 
                          .update(updateData); 
                          
                      // 3. Assign Trip to Driver (if applicable)
                      if (isDriverAssigned) {
                          Map<String, dynamic> assignedTripData = Map.from(widget.bookingDetails);
                          
                          // Filter out unnecessary map items before adding new data
                          assignedTripData.removeWhere((key, value) => !['pickupDateTime', 'returnDateTime', 'destination', 'pickupLocation', 'returnLocation', 'pax', 'purpose', 'estimatedKm', 'userId'].contains(key));
                          
                          Map<String, dynamic> updatesForDriver = Map.from(updateData);
                          updatesForDriver.removeWhere((key, value) => value == FieldValue.delete());

                          assignedTripData.addAll(updatesForDriver);
                          assignedTripData['status'] = 'APPROVED'; 
                          assignedTripData['bookingId'] = bookingId; 
                          
                          await FirebaseFirestore.instance
                              .collection('user')
                              .doc(assignedDriverValue) 
                              .collection('assigned_trip')
                              .doc(bookingId) 
                              .set(assignedTripData); 
                      }
                      
                      // 4. Send Email Trigger (if user will pickup)
                      if (userWillPickup) {
                          // --- PDF LOGIC: GENERATE AND SHARE PDF ---
                          String requesterEmail = '';
                          try {
                              // Searching by 'uid' as shown in your screenshot
                              final userQuery = await FirebaseFirestore.instance.collection('user').where('uid', isEqualTo: userId).limit(1).get();
                              requesterEmail = userQuery.docs.first.data()?['email'] ?? ''; 
                          } catch (e) {
                              debugPrint('Error fetching user email: $e');
                          }
                          
                          if (requesterEmail.isNotEmpty) {
                              // Pass the combined data to the PDF function
                              Map<String, dynamic> mailData = {
                                ...bookingData, // Contains formatted 'pickupDate', 'destination', etc.
                                ...updateData,  // Contains new 'keyPickupNote', 'vehiclePlate', etc.
                              };

                              await _sendApprovalPdf( // Call the new PDF function
                                toEmail: requesterEmail,
                                finalBookingData: mailData, 
                              );
                              
                          } else {
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                                content: Text('Requester email not found in user data. PDF must be sent manually.'),
                                backgroundColor: kWarning,
                              ));
                          }
                          
                          // --- END PDF LOGIC ---
                      }

                      if (mounted) {
                        Navigator.pop(dialogContext);
                        _showConfirmationDialog(
                          title: 'Booking Approved',
                          // MODIFIED confirmation message
                          content: userWillPickup 
                              ? 'Booking has been approved successfully. The email client has been launched with the PDF attachment. Please check the email body for the recipient address.' 
                              : 'Booking has been approved and driver has been assigned.', 
                        );
                      }

                    } catch (e) {
                       debugPrint('Error approving: $e'); 
                       ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error approving: $e')));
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
              Navigator.pop(context); 
            },
            child: const Text('OK'),
          )
        ],
      ),
    );
  }

  // ** NEW HELPER: Build RichText with Highlighting for any String in the Detail Page **
  Widget _buildDetailHighlightedText(String fullText, String highlightText, {TextStyle? valueStyle}) {
    valueStyle = valueStyle ?? const TextStyle(fontSize: 16, color: Color(0xFF2E3A59));
    
    // Quick exit if no search or no match
    if (highlightText.isEmpty || !fullText.toLowerCase().contains(highlightText.toLowerCase())) {
      return Text(fullText, style: valueStyle);
    }

    final String baseText = fullText;
    final String target = highlightText;
    final targetLower = target.toLowerCase();
    
    List<TextSpan> spans = [];
    int current = 0;
    
    while (current < baseText.length) {
      final matchIndex = baseText.toLowerCase().indexOf(targetLower, current);
      
      if (matchIndex == -1) {
        spans.add(TextSpan(
          text: baseText.substring(current),
          style: valueStyle
        ));
        break;
      }

      if (matchIndex > current) {
        spans.add(TextSpan(
          text: baseText.substring(current, matchIndex),
          style: valueStyle
        ));
      }

      final matchEnd = matchIndex + target.length;
      spans.add(TextSpan(
        text: baseText.substring(matchIndex, matchEnd),
        style: valueStyle.copyWith(
          fontWeight: FontWeight.w900,
          backgroundColor: const Color(0xFFFFFF00), // Yellow Highlight
          color: Colors.black, 
        ),
      ));
      
      current = matchEnd;
    }

    return RichText(
      text: TextSpan(
        style: valueStyle,
        children: spans,
      ),
    );
  }
  // ** END NEW HELPER **

  // New reusable widget for status detail display (Approval or Cancellation)
  Widget _buildStatusDetailInfoRow(String title, String detail1, String detail2, String? reason, Color color) {
    // Check if the first detail has meaningful content before rendering the block
    if (detail1.contains('N/A') || detail1.isEmpty || detail1.contains('null')) return const SizedBox.shrink();
    
    final bool hasReason = reason != null && reason.trim().isNotEmpty;
    
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withOpacity(0.05),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color)),
            const Divider(height: 12, color: Colors.transparent),
            
            // Added: Prominently display the reason inside the box
            if (hasReason) ...[ 
              Text('Reason for Cancellation:', style: TextStyle(fontSize: 15, color: color, fontWeight: FontWeight.bold)),
              Text(reason, style: TextStyle(fontSize: 15, color: color)),
              const Divider(height: 12, color: Colors.transparent),
            ],
            
            Text(detail1, style: TextStyle(fontSize: 15, color: color)),
            const SizedBox(height: 4),
            Text(detail2, style: TextStyle(fontSize: 15, color: color)),
          ],
        ),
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
    final bool showCancellationInfo = (currentStatus == 'CANCELLED'); // Check for standardized status
    final bool showAssignedDriver = currentStatus != 'PENDING' && (bookingData['driverName'] != null && bookingData['driverName'] != 'N/A' && bookingData['driverName'] != 'No Driver' && bookingData['driverName'] != 'No Driver Required');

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
            IconButton(
              icon: const Icon(Icons.calendar_month_outlined, color: Colors.white),
              onPressed: () => showDialog(
                context: context,
                builder: (context) => const Dialog(
                  insetPadding: EdgeInsets.all(16),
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
                    // --- Status Detail Info ---
                    if (showApprovalInfo) 
                      _buildStatusDetailInfoRow(
                        'APPROVAL DETAILS', 
                        'Approved by: ${bookingData['approvedBy'] ?? 'N/A'}', 
                        'Date: ${bookingData['approvalDateTime'] ?? 'N/A'}', 
                        null, 
                        kApprovedColor
                      ),
                    
                    if (showCancellationInfo) 
                      _buildStatusDetailInfoRow(
                        'CANCELLATION DETAILS', 
                        'Cancelled by: ${bookingData['cancelledBy'] ?? 'N/A'}', 
                        'Date: ${bookingData['cancellationDateTime'] ?? 'N/A'}', 
                        bookingData['cancellationReason'], 
                        kCancelledColor 
                      ),
                    
                    // --- HIGHLIGHTABLE FIELDS (ALL SEARCHABLE FIELDS) ---
                    _buildHighlightableDetailRow('Booking ID', bookingData['bookingId']),
                    
                    // Fields loaded async
                    _buildHighlightableDetailRow('Requester', _requesterDisplayName),
                    _buildHighlightableDetailRow('Department', _requesterDepartment),

                    _buildHighlightableDetailRow('Vehicle Type (Plate Number)', '${bookingData['model']} (${bookingData['plate']})'),
                    
                    // Date/Time are not typically searched, but keeping logic standard
                    _buildInfoRow('Pick-Up Date & Time', bookingData['pickupDate']),
                    _buildInfoRow('Return Date & Time', bookingData['returnDate']),
                    
                    _buildInfoRow('Number of Pax', bookingData['pax'].toString()),

                    _buildInfoRow('Require Driver', (bookingData['requireDriver'] == true) ? 'Yes' : 'No'),
                    
                    // Locations and Purpose
                    _buildHighlightableDetailRow('Destination', bookingData['destination']),
                    _buildHighlightableDetailRow('Pick-Up Location', bookingData['pickupLocation']),
                    _buildHighlightableDetailRow('Return Location', bookingData['returnLocation']),
                    
                    _buildHighlightableDetailRow('Estimated KM', bookingData['estimatedKm']), 
                    
                    _buildHighlightableDetailRow('Purpose of Booking', bookingData['purpose']),

                    // --- NON-HIGHLIGHTABLE (Utility/Status Info) ---
                    
                    // The document section now triggers the pop-up dialog
                    _buildDownloadableInfoRow('Supported Document', bookingData['uploadedDocName'], bookingData['uploadedDocumentBase64']),
                    
                    // Driver info
                    if (showAssignedDriver)
                      _buildHighlightableDetailRow('Approved Driver', bookingData['driverName']),

                    // NEW: Key Pickup Note (Highlight with approved color)
                    _buildHighlightedInfoRow('Key Pickup Note', bookingData['keyPickupNote'], kApprovedColor),
                    
                    // Rejection/Reason info (already highlighted with color)
                    _buildHighlightedInfoRow('Reason for Rejection', bookingData['rejectionReason'], kRejectColor),
                    _buildHighlightedInfoRow('Reason for Vehicle Change', bookingData['vehicleChangeReason'], kWarning),
                    _buildHighlightedInfoRow('Reason for No Driver', bookingData['noDriverReason'], kWarning),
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
  
  // ** MODIFIED ROW BUILDER TO USE HIGHLIGHTING **
  Widget _buildHighlightableDetailRow(String title, String? value) {
    // If value is null/empty/N/A, treat it as non-existent unless it's a key user detail.
    if (value == null || value == 'N/A' || value.trim().isEmpty) {
      if(title != 'Requester' && title != 'Department' && title != 'Approved Driver') return const SizedBox.shrink();
    }
    
    final displayValue = value ?? 'N/A';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
          const SizedBox(height: 4),
          _buildDetailHighlightedText(
            displayValue, 
            widget.searchQuery, // Use the query passed to the detail page
            valueStyle: const TextStyle(fontSize: 16, color: Color(0xFF2E3A59)),
          ),
          const Divider(height: 16),
        ],
      ),
    );
  }
  // ** END MODIFIED ROW BUILDER **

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

  Widget _buildPhoneIconButton() {
    final String? phoneNumber = _requesterPhoneNumber;
    final bool hasRequesterNumber = phoneNumber != null && phoneNumber.trim().isNotEmpty;
    const String requesterNumberDisplay = 'N/A (Not set)';
    
    return PopupMenuButton<CallOption>(
      onSelected: (result) => _onCallOptionSelected(context, result),
      itemBuilder: (BuildContext context) => <PopupMenuEntry<CallOption>>[
        PopupMenuItem<CallOption>(
          value: CallOption.requester,
          child: ListTile(
            leading: const Icon(Icons.person),
            title: const Text('Call Requester'),
            subtitle: Text(
              hasRequesterNumber ? phoneNumber : requesterNumberDisplay, 
              style: TextStyle(color: hasRequesterNumber ? kPrimaryColor : kRejectColor)
            ),
            trailing: hasRequesterNumber ? const Icon(Icons.call, color: kApprovedColor) : null,
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ),
        
        const PopupMenuDivider(), 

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
        child: const Icon(Icons.phone_rounded, color: kPrimaryColor, size: 24),
      ),
    );
  }

  // RENAMED to _buildInfoRow for non-highlightable/simple rows
  Widget _buildInfoRow(String title, String? value) {
    if (value == null || value == 'N/A' || value.trim().isEmpty) {
      if(title != 'Department' && title != 'Requester') return const SizedBox.shrink();
    }
    return _buildBaseInfoRow(title, value ?? 'N/A');
  }
  
  // Base row widget now used only for non-highlightable fields (like Dates/Pax)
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
  
  Widget _buildDownloadableInfoRow(String title, String? docName, String? base64Data) {
    if (docName == null || docName == 'N/A' || docName.trim().isEmpty) {
      return _buildBaseInfoRow(title, 'No Document Uploaded');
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

  // Used for rejection/reason fields which are already highlighted by color
  Widget _buildHighlightedInfoRow(String title, String? value, Color textColor) {
    if (value == null || value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
          const SizedBox(height: 4),
          // We can also apply the generic highlighting here, but keeping the original color highlighting as requested
          Text(value, style: TextStyle(fontSize: 16, color: textColor, fontWeight: FontWeight.w500)), 
          const Divider(height: 16),
        ],
      ),
    );
  }
  
  Widget _buildApproverActionButtons() {
    final String currentStatus = (bookingData['status']?.toUpperCase() ?? 'PENDING');
    
    if (currentStatus == 'PENDING') {
      final bool disableApprove = (bookingData['requireDriver'] == true) && _isLoadingDrivers;

      return Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              icon: const Icon(Icons.check_circle, size: 18),
              label: const Text('Approve'),
              onPressed: disableApprove ? null : _showApproveDialog, 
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

  // FIXED: Fetch super bookings with actual name and departmentName from the user collection
  Future<void> _fetchSuperBookings(DateTime month) async {
    if (!mounted) return;
    setState(() => _isLoadingSuper = true);

    try {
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
        
        if (status != 'APPROVED') continue;

        validDocs.add(doc);
        final uid = data['userId'] as String?;
        if (uid != null && uid.isNotEmpty) userIds.add(uid);
      }

      Map<String, dynamic> userDetails = {};
      if (userIds.isNotEmpty) {
        final chunks = userIds.toList();
        // Fetch users by the 'uid' field to map to Auth ID
        for (var i = 0; i < chunks.length; i += 10) {
           final end = (i + 10 < chunks.length) ? i + 10 : chunks.length;
           final subList = chunks.sublist(i, end);
           
           final userSnap = await FirebaseFirestore.instance
              .collection('user')
              .where('uid', whereIn: subList)
              .get();
           
           for (var uDoc in userSnap.docs) {
             final data = uDoc.data();
             final mappedUid = data['uid'];
             if (mappedUid != null) {
               userDetails[mappedUid] = data;
             }
           }
        }
      }

      for (var doc in validDocs) {
        final booking = Booking.fromFirestore(doc.data());
        final userData = userDetails[booking.userId];
        
        final superB = SuperBooking(
          booking: booking,
          requesterName: userData?['name'] ?? booking.userId,
          // Matches 'departmentName' from screenshot
          requesterDepartment: userData?['departmentName'] ?? 'N/A',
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
        Text(d, style: const TextStyle(color: Color(0xFF8B97A6), fontWeight: FontWeight.w700, fontSize: 13))).toList(),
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