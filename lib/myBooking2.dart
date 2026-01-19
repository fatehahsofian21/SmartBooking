import 'dart:convert'; // REQUIRED for Base64
import 'dart:typed_data'; // REQUIRED for Image processing
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; 
import 'package:firebase_auth/firebase_auth.dart';     
import 'package:intl/intl.dart';                      
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:smartbooking/Vbooking.dart';
import 'package:url_launcher/url_launcher.dart'; 
// Ensure you have your own imports for Vbooking.dart and dashboard2.dart
// import 'Vbooking.dart'; // Self-reference is usually not needed if this is the main file
import 'dashboard2.dart'; 
import 'dashboard.dart'; // NEW: Import for DashboardScreen
import 'AppDash.dart'; // Import AppDash for Approver role
import 'DriDash.dart'; // NEW: Import DriDash for Driver role

// =========================================================
// 1. BOOKING DATA MODEL
// =========================================================
class Booking {
  final String bookingId;
  final String userId;
  final String vehiclePlate;
  final String vehicleModel;
  final String vehicleType;
  final DateTime pickupDateTime;
  final DateTime returnDateTime;
  final String pickupLocation;
  final String returnLocation;
  final String destination;
  final String? estimatedKm; 
  final int pax;
  final bool requireDriver;
  final String purpose;
  final String status;
  final String? uploadedDocument; // Filename
  final String? uploadedDocumentBase64; // NEW: Actual File Data
  final String? assignedDriver;   
  final DateTime? approvalDateTime; 
  final String? approvedBy;   // <--- ADDED: Field to store the ID of the user who approved
  
  // --- FIELDS FOR REJECTION ---
  final String? rejectionReason;
  final String? rejectedBy;
  final DateTime? rejectionDateTime;
  
  // --- FIELDS FOR CANCELLATION --- // ADDED: Cancellation fields for data model
  final String? cancellationReason;
  final DateTime? cancellationDateTime;

  Booking({
    required this.bookingId,
    required this.userId,
    required this.vehiclePlate,
    required this.vehicleModel,
    required this.vehicleType,
    required this.pickupDateTime,
    required this.returnDateTime,
    required this.pickupLocation,
    required this.returnLocation,
    required this.destination,
    this.estimatedKm, 
    required this.pax,
    required this.requireDriver,
    required this.purpose,
    required this.status,
    this.uploadedDocument,
    this.uploadedDocumentBase64, // NEW
    this.assignedDriver,
    this.approvalDateTime,
    this.approvedBy, // <--- ADDED TO CONSTRUCTOR
    this.rejectionReason,
    this.rejectedBy,
    this.rejectionDateTime,
    this.cancellationReason, // ADDED
    this.cancellationDateTime, // ADDED
  });

  factory Booking.fromFirestore(Map<String, dynamic> data) {
    DateTime? parseDateTime(dynamic field) {
      if (field is Timestamp) {
        return field.toDate();
      } else if (field is String && field.isNotEmpty) {
        return DateTime.tryParse(field);
      }
      return null;
    }

    String? parseString(dynamic field) {
      if (field is String && field.isNotEmpty) return field;
      return null;
    }

    DateTime pickupDate = parseDateTime(data['pickupDateTime']) ?? DateTime.now();
    DateTime returnDate = parseDateTime(data['returnDateTime']) ?? DateTime.now();
    
    // Normalize status to uppercase for consistent comparison
    String normalizedStatus = (data['status'] as String? ?? 'PENDING').toUpperCase();

    return Booking(
      bookingId: data['bookingId'] ?? 'N/A',
      userId: data['userId'] ?? 'N/A',
      vehiclePlate: data['vehiclePlate'] ?? 'N/A',
      vehicleModel: data['vehicleModel'] ?? 'N/A',
      vehicleType: data['vehicleType'] ?? 'N/A',
      pickupDateTime: pickupDate, 
      returnDateTime: returnDate,
      pickupLocation: data['pickupLocation'] ?? 'N/A',
      returnLocation: data['returnLocation'] ?? 'N/A',
      destination: data['destination'] ?? 'N/A',
      estimatedKm: parseString(data['estimatedKm']), 
      pax: (data['pax'] as num?)?.toInt() ?? 1,
      requireDriver: data['requireDriver'] ?? false,
      purpose: data['purpose'] ?? 'N/A',
      status: normalizedStatus, // Use normalized status
      uploadedDocument: parseString(data['uploadedDocumentName']), // Matching your save logic
      uploadedDocumentBase64: parseString(data['uploadedDocumentBase64']), // Fetch Base64
      assignedDriver: parseString(data['assignedDriver']),
      approvalDateTime: parseDateTime(data['approvalDateTime']), 
      approvedBy: parseString(data['approvedBy']), // <--- ADDED: Fetch approvedBy ID
      rejectionReason: parseString(data['rejectionReason']),
      rejectedBy: parseString(data['rejectedBy']),
      rejectionDateTime: parseDateTime(data['rejectionDateTime']),
      cancellationReason: parseString(data['cancellationReason']), // ADDED
      cancellationDateTime: parseDateTime(data['cancellationDateTime']), // ADDED
    );
  }
}

// --- Super Booking Model ---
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

// NEW: Feedback/Complaint Status Model
class FeedbackComplaintStatus {
  final bool hasFeedback;
  final bool hasComplaint;
  final Map<String, dynamic>? feedbackData;
  final Map<String, dynamic>? complaintData;

  FeedbackComplaintStatus({
    this.hasFeedback = false,
    this.hasComplaint = false,
    this.feedbackData,
    this.complaintData,
  });

  factory FeedbackComplaintStatus.fromFirestore(Map<String, dynamic> data) {
    return FeedbackComplaintStatus(
      hasFeedback: data['hasFeedback'] ?? false,
      hasComplaint: data['hasComplaint'] ?? false,
      feedbackData: data['feedback'] is Map ? Map<String, dynamic>.from(data['feedback']) : null,
      complaintData: data['complaint'] is Map ? Map<String, dynamic>.from(data['complaint']) : null,
    );
  }
}

// NEW: UserDetails Model for Approver/Driver
class UserDetails {
  final String? name;
  final String? phoneNumber;
  final String? role;

  UserDetails({this.name, this.phoneNumber, this.role});

  factory UserDetails.fromFirestore(Map<String, dynamic>? data, String defaultId) {
  if (data == null) {
    return UserDetails(name: defaultId, phoneNumber: null, role: null);
  }
  return UserDetails(
    name: data['name'] ?? defaultId, // Matches 'name' in screenshot
    phoneNumber: data['phoneNumber'], // Matches 'phoneNumber' in screenshot
    role: data['role'], // Matches 'role' in screenshot
  );
}
}

// Global Constants/Colors
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kPrimaryDarkColor = Color.fromARGB(255, 24, 42, 94);
const Color kBackgroundColor = Color(0xFFF5F5F5);
const Color kApproved = Color(0xFF007DC5);
const Color kPending = Color(0xFFF39F21);
const Color kWarning = Color(0xFFA82525);
const Color kComplete = Color(0xFF2ECC71); // Green
const Color kBorder = Color(0xFFCFD6DE);
const Color kApprovedColor = Color(0xFF007DC5); 

// FIX 1: Updated to handle both COMPLETE and COMPLETED, preventing grey default
Color _statusColor(String status) {
  switch (status.toUpperCase()) {
    case 'ONGOING': return kPrimaryColor;
    case 'PENDING': return kPending;
    case 'APPROVED': return kApprovedColor; 
    case 'HOLIDAY': return kWarning;
    case 'COMPLETE': 
    case 'COMPLETED': // Correctly map both to green
      return kComplete;
    case 'REJECTED':
    case 'CANCELED': // Mapped to kWarning (Red) as requested
      return kWarning;
    default: return Colors.grey; // Grey only if status is truly unknown
  }
}

// FIX: Updated to dynamic to handle both String and Timestamp from Dashboard
String _formatDateTime(dynamic dt) {
  if (dt == null) return 'N/A';
  
  if (dt is Timestamp) {
    return DateFormat('dd/MM/yyyy HH:mm').format(dt.toDate());
  } else if (dt is String) {
    if (dt.isEmpty || dt == 'N/A') return 'N/A';
    try {
      final d = DateTime.parse(dt);
      return DateFormat('dd/MM/yyyy HH:mm').format(d);
    } catch (_) {
      return dt;
    }
  } else if (dt is DateTime) {
    return DateFormat('dd/MM/yyyy HH:mm').format(dt);
  }
  return 'N/A';
}

String _formatTimeFromObject(DateTime? dt) {
  if (dt == null) return '';
  return DateFormat('HH:mm').format(dt);
}

// NEW: Function to format date time as 'dd MMM yyyy (E) • h:mm a'
String _formatComplaintDateTime(dynamic dt) {
  if (dt == null) return 'N/A';
  
  DateTime date;
  if (dt is Timestamp) {
    date = dt.toDate();
  } else if (dt is String) {
    if (dt.isEmpty || dt == 'N/A') return 'N/A';
    try {
      date = DateTime.parse(dt);
    } catch (_) {
      return dt;
    }
  } else if (dt is DateTime) {
    date = dt;
  } else {
    return 'N/A';
  }
  
  // Format: 29 Dec 2025 (Mon) • 3:42 AM
  return DateFormat('dd MMM yyyy (E) • h:mm a').format(date);
}

// =========================================================================
// 2. BOOKING DETAILS PAGE (WITH FEEDBACK/COMPLAINT FUNCTIONS)
// =========================================================================
class BookingDetailsPage extends StatefulWidget {
  final Map<String, dynamic> booking;
  const BookingDetailsPage({super.key, required this.booking});

  @override
  State<BookingDetailsPage> createState() => _BookingDetailsPageState();
}

class _BookingDetailsPageState extends State<BookingDetailsPage> {
  
  FeedbackComplaintStatus? _status;
  bool _isLoadingStatus = true;
  // NEW: State to manage the visibility of the submitted feedback/complaint card
  bool _isFeedbackComplaintVisible = true; // Set to true by default to show status immediately
  
  // NEW State for fetching details
  UserDetails? _driverDetails; 
  UserDetails? _approverDetails; 
  bool _isLoadingUserDetails = true; // NEW

  @override
  void initState() {
    super.initState();
    _fetchStatus(); // Fetch status on page load
    _fetchUserDetails(); // NEW CALL: Fetch driver and approver details
  }

  // NEW: Function to fetch Driver and Approver details
  Future<void> _fetchUserDetails() async {
    setState(() => _isLoadingUserDetails = true);
    
    final assignedDriverId = widget.booking['assignedDriver'] as String?;
    final approvedById = widget.booking['approvedBy'] as String?; // Get the approver ID
    
    final idsToFetch = <String>{}; 
    if (assignedDriverId != null && assignedDriverId.isNotEmpty && assignedDriverId.toUpperCase() != 'N/A') {
      idsToFetch.add(assignedDriverId);
    }

    if (approvedById != null && approvedById.isNotEmpty && approvedById.toUpperCase() != 'N/A') {
      idsToFetch.add(approvedById);
    }
    
    if (idsToFetch.isEmpty) {
        setState(() => _isLoadingUserDetails = false);
        return;
    }
    
    try {
        final futures = idsToFetch.map((id) => 
            FirebaseFirestore.instance.collection('user').doc(id).get()
        ).toList();
        
        final results = await Future.wait(futures);
        
        // Map results back to IDs
        final Map<String, DocumentSnapshot<Map<String, dynamic>>> resultsMap = {
            for (var doc in results) doc.id: doc
        };
        
        UserDetails? driverDetails;
        UserDetails? approverDetails;
        
        // Set Driver Details
        if (assignedDriverId != null && resultsMap.containsKey(assignedDriverId)) {
            driverDetails = UserDetails.fromFirestore(resultsMap[assignedDriverId]?.data(), assignedDriverId);
        }
        
        // Set Approver Details
        if (approvedById != null && resultsMap.containsKey(approvedById)) {
            approverDetails = UserDetails.fromFirestore(resultsMap[approvedById]?.data(), approvedById);
        }

        setState(() {
            _driverDetails = driverDetails;
            _approverDetails = approverDetails;
            _isLoadingUserDetails = false;
        });
        
    } catch (e) {
        print('Error fetching user details: $e');
        setState(() => _isLoadingUserDetails = false);
    }
  }


  // NEW: Function to fetch the feedback/complaint status
  Future<void> _fetchStatus() async {
    setState(() => _isLoadingStatus = true);
    // Use 'id' from the map passed from MyBooking2Page
    final bookingId = widget.booking['id'] as String? ?? ''; 
    if (bookingId.isEmpty) {
        setState(() => _isLoadingStatus = false);
        return;
    }
    try {
        final doc = await FirebaseFirestore.instance.collection('feedback_complaint').doc(bookingId).get();
        if (doc.exists) {
            setState(() {
                _status = FeedbackComplaintStatus.fromFirestore(doc.data()!);
                _isLoadingStatus = false;
                // Automatically show the card if a complaint was filed, as complaints are usually urgent
                if(_status!.hasComplaint || _status!.hasFeedback) {
                    _isFeedbackComplaintVisible = true;
                }
            });
        } else {
            setState(() {
                _status = FeedbackComplaintStatus();
                _isLoadingStatus = false;
                _isFeedbackComplaintVisible = false;
            });
        }
    } catch (e) {
        print('Error fetching status: $e');
        setState(() {
            _status = FeedbackComplaintStatus();
            _isLoadingStatus = false;
            _isFeedbackComplaintVisible = false;
        });
    }
  }

  // MODIFIED: Added driverId and push driverId to Firestore
  Future<void> _submitFeedback(
      BuildContext context, 
      String bookingId, 
      String? userId, 
      String? driverId, // ADDED: driverId parameter
      double rating, 
      String feedbackText
  ) async {
      final docRef = FirebaseFirestore.instance.collection('feedback_complaint').doc(bookingId);
      
      final data = {
          'bookingId': bookingId,
          'userId': userId ?? FirebaseAuth.instance.currentUser?.uid ?? 'N/A',
          'driverId': driverId ?? 'N/A', // ADDED: Save assigned driver ID
          'feedback': {
              'rating': rating,
              'comment': feedbackText,
              'submittedAt': FieldValue.serverTimestamp(),
              'type': 'FEEDBACK',
          },
          'hasFeedback': true, 
          'hasComplaint': false, // Ensure complaint is unset if submitting feedback
      };
      
      try {
          await docRef.set(data, SetOptions(merge: true));
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Feedback submitted successfully!'),
              backgroundColor: kComplete,
          ));
          await _fetchStatus(); // IMPORTANT: Re-fetch status to update UI
      } catch (e) {
          print('Error submitting feedback: $e');
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Failed to submit feedback. Please try again.'),
              backgroundColor: kWarning,
          ));
      }
  }

  // MODIFIED: Added driverId, push driverId, removed severity, added rating
  Future<void> _submitComplaint(
      BuildContext context, 
      String bookingId, 
      String? userId, 
      String? driverId, // ADDED: driverId parameter
      String category, 
      double rating, // MODIFIED: Changed severity to rating
      String complaintText
  ) async {
      final docRef = FirebaseFirestore.instance.collection('feedback_complaint').doc(bookingId);
      
      // Removed severity level logic as requested
      
      final data = {
          'bookingId': bookingId,
          'userId': userId ?? FirebaseAuth.instance.currentUser?.uid ?? 'N/A', 
          'driverId': driverId ?? 'N/A', // ADDED: Save assigned driver ID
          'complaint': {
              'category': category,
              'rating': rating, // MODIFIED: Save rating instead of severity
              'details': complaintText,
              'submittedAt': FieldValue.serverTimestamp(),
              'type': 'COMPLAINT',
              'status': 'NEW', // Initial status for complaint
          },
          'hasComplaint': true,
          'hasFeedback': false, // Ensure feedback is unset if filing a complaint
      };
      
      try {
          await docRef.set(data, SetOptions(merge: true));
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Complaint filed successfully!'),
              backgroundColor: kComplete,
          ));
          await _fetchStatus(); // IMPORTANT: Re-fetch status to update UI
      } catch (e) {
          print('Error filing complaint: $e');
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Failed to file complaint. Please try again.'),
              backgroundColor: kWarning,
          ));
      }
  }
  
  // MODIFIED: Updated to call _submitFeedback with driverId and handle pre-fill
  Future<void> _showFeedbackDialog(BuildContext context) async {
    // Check for existing data
    final existingData = _status?.feedbackData; // Use existing status for pre-fill
    
    double rating = (existingData?['rating'] as num?)?.toDouble() ?? 3.0;
    final feedbackController = TextEditingController(text: existingData?['comment'] ?? '');
    
    // Get booking data for submission
    final bookingId = widget.booking['id'] as String? ?? '';
    final userId = widget.booking['userId'] as String? ?? FirebaseAuth.instance.currentUser?.uid; 
    final driverId = widget.booking['assignedDriver'] as String?; // ADDED: Get driverId

    if (bookingId.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cannot submit: Booking ID is missing.')));
        return;
    }

    return showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(existingData != null ? 'Update Feedback' : 'Add Feedback'), // Dynamic Title
          content: StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) {
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('How was the driver?', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    Center(
                      child: RatingBar.builder(
                        initialRating: rating,
                        minRating: 1,
                        itemPadding: const EdgeInsets.symmetric(horizontal: 4.0),
                        itemBuilder: (context, _) => const Icon(Icons.star, color: kPending),
                        onRatingUpdate: (newRating) => setState(() => rating = newRating),
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: feedbackController,
                      maxLines: 4,
                      decoration: const InputDecoration(hintText: 'Add your comments here...', border: OutlineInputBorder()),
                    ),
                  ],
                ),
              );
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor),
              onPressed: () async { 
                if (feedbackController.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please provide feedback comments.')));
                    return;
                }
                
                await _submitFeedback(context, bookingId, userId, driverId, rating, feedbackController.text.trim()); // MODIFIED CALL
                
                // Only dismiss after the submission attempt is complete
                if(context.mounted) {
                    Navigator.of(context).pop();
                }
              },
              child: Text(existingData != null ? 'Update' : 'Submit', style: const TextStyle(color: Colors.white)), // Dynamic Button Text
            ),
          ],
        );
      },
    );
  }

  // MODIFIED: Removed severity, added rating input, updated call with driverId and rating, added pre-fill
  Future<void> _showComplaintDialog(BuildContext context) async {
    // Check for existing data
    final existingData = _status?.complaintData; // Use existing status for pre-fill

    String? selectedCategory = existingData?['category'] as String?;
    double rating = (existingData?['rating'] as num?)?.toDouble() ?? 3.0; // MODIFIED: Use rating instead of severity
    final complaintController = TextEditingController(text: existingData?['details'] ?? '');
    final List<String> categories = ['Driver Behavior', 'Vehicle Condition', 'Punctuality', 'Other'];
    
    // Get booking data for submission
    final bookingId = widget.booking['id'] as String? ?? '';
    final userId = widget.booking['userId'] as String? ?? FirebaseAuth.instance.currentUser?.uid; 
    final driverId = widget.booking['assignedDriver'] as String?; // ADDED: Get driverId

    if (bookingId.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cannot submit: Booking ID is missing.')));
        return;
    }

    return showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(existingData != null ? 'Update Complaint' : 'File a Complaint'), // Dynamic Title
          content: StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) {
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Complaint Category *', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8.0,
                      children: categories.map((category) {
                        return ChoiceChip(
                          label: Text(category),
                          selected: selectedCategory == category,
                          onSelected: (selected) => setState(() => selectedCategory = selected ? category : null),
                          selectedColor: kPrimaryColor,
                          labelStyle: TextStyle(color: selectedCategory == category ? Colors.white : Colors.black),
                        );
                      }).toList(),
                    ),
                    
                    // ADDED: Driver Rating input
                    const SizedBox(height: 20),
                    const Text('Driver Rating', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    Center(
                      child: RatingBar.builder(
                        initialRating: rating,
                        minRating: 1,
                        itemPadding: const EdgeInsets.symmetric(horizontal: 4.0),
                        itemBuilder: (context, _) => const Icon(Icons.star, color: kPending),
                        onRatingUpdate: (newRating) => setState(() => rating = newRating),
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: complaintController,
                      maxLines: 4,
                      decoration: const InputDecoration(hintText: 'Please describe the issue...', border: OutlineInputBorder()),
                    ),
                  ],
                ),
              );
            },
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: kWarning),
              onPressed: () async { 
                if (selectedCategory == null) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a complaint category.')));
                  return;
                }
                if (complaintController.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please describe the issue.')));
                    return;
                }
                
                // MODIFIED CALL: Pass driverId and rating
                await _submitComplaint(context, bookingId, userId, driverId, selectedCategory!, rating, complaintController.text.trim()); 
                
                // Only dismiss after the submission attempt is complete
                if(context.mounted) {
                    Navigator.of(context).pop();
                }
              },
              child: Text(existingData != null ? 'Update' : 'Submit', style: const TextStyle(color: Colors.white)), // Dynamic Button Text
            ),
          ],
        );
      },
    );
  }

  Widget _buildInfoRow(String title, String? value, {Color valueColor = const Color(0xFF2E3A59)}) {
    if (value == null || value == 'N/A' || value.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6)),
          ),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontSize: 16, color: valueColor)),
          const Divider(height: 16),
        ],
      ),
    );
  }
  
  // NEW: Function to handle viewing the document
  void _viewDocument(BuildContext context, String docName) async {
    final String? base64Data = widget.booking['uploadedDocumentBase64'];
    
    // Case 1: We have Base64 Data (From the new upload method)
    if (base64Data != null && base64Data.isNotEmpty) {
      
      // Check if it is an image based on the data prefix
      if (base64Data.startsWith('data:image')) {
        try {
          // Extract the actual base64 bytes (remove the "data:image/jpeg;base64," part)
          final String pureBase64 = base64Data.split(',').last;
          final Uint8List bytes = base64Decode(pureBase64);

          // Show Image in a Dialog
          showDialog(
            context: context,
            builder: (ctx) => Dialog(
              backgroundColor: Colors.transparent,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    constraints: const BoxConstraints(maxHeight: 500),
                    child: Image.memory(bytes, fit: BoxFit.contain),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: IconButton(
                      icon: const Icon(Icons.close, color: Colors.white, size: 30),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ),
                ],
              ),
            ),
          );
        } catch (e) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error displaying image.')));
        }
      } else {
        // It is a PDF or Doc
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Preview not supported for this file type. Only images can be viewed directly.')),
        );
      }
    } 
    // Case 2: Legacy URL (If you had urls before)
    else if (docName.startsWith('http')) {
       final Uri uri = Uri.parse(docName);
       if (await canLaunchUrl(uri)) {
         await launchUrl(uri, mode: LaunchMode.externalApplication);
       }
    } else {
       ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Document data not found.')));
    }
  }


  // MODIFIED: Clickable Row for Document
  Widget _buildDownloadableInfoRow(BuildContext context, String title, String? docName) {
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
            onTap: () => _viewDocument(context, docName), 
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.description, color: kPrimaryColor, size: 20),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    docName, 
                    style: const TextStyle(
                      fontSize: 16, 
                      color: kPrimaryColor, 
                      decoration: TextDecoration.underline,
                      fontWeight: FontWeight.w500
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.visibility, color: kPrimaryColor, size: 18),
              ],
            ),
          ),
          const Divider(height: 16),
        ],
      ),
    );
  }

  // MODIFIED: Function to display APPROVAL DETAILS including the approver's name/phone/role
  Widget _buildApprovedByInfoRow(UserDetails? approverDetails, dynamic approvalDateTime) {
    // Only show if there is an approval date/time
    if (approvalDateTime == null) { 
      return const SizedBox.shrink();
    }
    
    final approverName = approverDetails?.name ?? 'Approver ID Missing';
    final approverPhoneNumber = approverDetails?.phoneNumber;
    final approverRole = approverDetails?.role ?? 'N/A';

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
            const Text('APPROVAL DETAILS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: kApprovedColor)),
            const Divider(height: 12, color: Colors.transparent),
            Row(
              children: [
                const Icon(Icons.person_pin, size: 18, color: kApprovedColor),
                const SizedBox(width: 8),
                Expanded(child: Text('Approved By: $approverName (Role: $approverRole)', style: const TextStyle(fontSize: 15, color: kPrimaryDarkColor, fontWeight: FontWeight.w500))),
                if (approverPhoneNumber != null && approverPhoneNumber.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.phone, size: 20, color: kPrimaryDarkColor),
                      onPressed: () async {
                          final Uri phoneLaunchUri = Uri(scheme: 'tel', path: approverPhoneNumber);
                          if (await canLaunchUrl(phoneLaunchUri)) {
                              await launchUrl(phoneLaunchUri);
                          }
                      },
                      tooltip: 'Call Approver: $approverPhoneNumber',
                    ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.access_time_filled, size: 18, color: kApprovedColor),
                const SizedBox(width: 8),
                Expanded(child: Text('Date/Time: ${_formatDateTime(approvalDateTime)}', style: const TextStyle(fontSize: 15, color: kPrimaryDarkColor, fontWeight: FontWeight.w500))),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // NEW: Function to build Driver Assignment Info
  Widget _buildDriverInfoRow(UserDetails? driverDetails, String? assignedDriverId) {
    // Only show if a driver was assigned
    if (assignedDriverId == null || assignedDriverId.trim().isEmpty || assignedDriverId.toUpperCase() == 'N/A') {
      return const SizedBox.shrink();
    }
    
    final driverName = driverDetails?.name ?? assignedDriverId; // Use ID if name is missing
    final driverPhoneNumber = driverDetails?.phoneNumber;
    final driverRole = driverDetails?.role ?? 'N/A';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.blueGrey.withOpacity(0.05), // A slightly different color for clarity
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.blueGrey.withOpacity(0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('DRIVER ASSIGNMENT', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
            const Divider(height: 12, color: Colors.transparent),
            Row(
              children: [
                const Icon(Icons.person, size: 18, color: Colors.blueGrey),
                const SizedBox(width: 8),
                Expanded(child: Text('Assigned Driver: $driverName (Role: $driverRole)', style: const TextStyle(fontSize: 15, color: kPrimaryDarkColor, fontWeight: FontWeight.w500))),
                if (driverPhoneNumber != null && driverPhoneNumber.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.phone, size: 20, color: kPrimaryDarkColor),
                      onPressed: () async {
                          final Uri phoneLaunchUri = Uri(scheme: 'tel', path: driverPhoneNumber);
                          if (await canLaunchUrl(phoneLaunchUri)) {
                              await launchUrl(phoneLaunchUri);
                          }
                      },
                      tooltip: 'Call Driver: $driverPhoneNumber',
                    ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRejectedByInfoRow(String? rejectedBy, dynamic rejectionDateTime) {
    if (rejectedBy == null || rejectedBy.trim().isEmpty || rejectedBy.toUpperCase() == 'N/A') {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: kWarning.withOpacity(0.05),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: kWarning.withOpacity(0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('REJECTION DETAILS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: kWarning)),
            const Divider(height: 12, color: Colors.transparent),
            Row(
              children: [
                const Icon(Icons.person_off, size: 18, color: kWarning),
                const SizedBox(width: 8),
                Expanded(child: Text('Rejected by: $rejectedBy', style: const TextStyle(fontSize: 15, color: kWarning, fontWeight: FontWeight.w500))),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.access_time_filled, size: 18, color: kWarning),
                const SizedBox(width: 8),
                Expanded(child: Text('Date/Time: ${_formatDateTime(rejectionDateTime)}', style: const TextStyle(fontSize: 15, color: kWarning, fontWeight: FontWeight.w500))),
              ],
            ),
          ],
        ),
      ),
    );
  }
  
  // NEW: Function to display Cancellation Details
  Widget _buildCancellationInfoRow(String? cancellationReason, dynamic cancellationDateTime) {
    if (cancellationReason == null || cancellationReason.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: kWarning.withOpacity(0.05),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: kWarning.withOpacity(0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('CANCELLATION DETAILS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: kWarning)),
            const Divider(height: 12, color: Colors.transparent),
            Row(
              children: [
                const Icon(Icons.cancel, size: 18, color: kWarning),
                const SizedBox(width: 8),
                Expanded(child: Text('Reason: $cancellationReason', style: const TextStyle(fontSize: 15, color: kWarning, fontWeight: FontWeight.w500))),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.access_time_filled, size: 18, color: kWarning),
                const SizedBox(width: 8),
                Expanded(child: Text('Date/Time: ${_formatDateTime(cancellationDateTime)}', style: const TextStyle(fontSize: 15, color: kWarning, fontWeight: FontWeight.w500))),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusTag(String status) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _statusColor(status),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        status,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: 0.8),
      ),
    );
  }

  // MODIFIED: Helper function to perform the Firebase update for cancellation
  Future<void> _cancelBooking(String bookingId, String reason) async {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    // Get the original user ID from the booking map for the subcollection path.
    final bookingUserId = widget.booking['userId'] as String?; 
    
    if (currentUserId == null || bookingUserId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error: User/Booking ID missing. Cannot cancel.')));
      return;
    }
    
    // 1. Reference to the user's booking subcollection
    final userBookingRef = FirebaseFirestore.instance.collection('user')
        .doc(bookingUserId) // Use the user ID of the booking owner
        .collection('bookings')
        .doc(bookingId);

    // 2. Reference to the approval status collection (for approver's view)
    final approvalStatusRef = FirebaseFirestore.instance.collection('approval_status').doc(bookingId);
    
    // Data for the update
    final cancellationData = {
      'status': 'CANCELED',
      'cancellationReason': reason,
      'cancellationDateTime': FieldValue.serverTimestamp(),
      'cancellationBy': currentUserId, // Record who cancelled it (the current user)
    };

    try {
      // Perform both updates as a batch for atomicity (safer)
      final batch = FirebaseFirestore.instance.batch();

      // A. Update the user's booking document
      batch.update(userBookingRef, cancellationData);

      // B. Update the approval status document (required by user)
      // Use set with merge to update status without overwriting everything else
      batch.set(approvalStatusRef, cancellationData, SetOptions(merge: true));

      // Commit the batch
      await batch.commit();
      
      // Update the local state for immediate visual feedback
      widget.booking['status'] = 'CANCELED'; 
      widget.booking['cancellationReason'] = reason;
      widget.booking['cancellationDateTime'] = Timestamp.now();
      
      if(context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Booking successfully canceled. Status updated to CANCELED.'),
            backgroundColor: kComplete,
        ));
        // Pop the details page, forcing the previous list/calendar page to refresh.
        Navigator.of(context).pop(); 
      }
    } catch (e) {
      print("Error cancelling booking: $e");
      if(context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Failed to cancel booking. Please try again. Permission check?'),
            backgroundColor: kWarning,
        ));
      }
    }
  }

  // MODIFIED: Reworked to call the new _cancelBooking function
  Future<void> _showCancelDialog(BuildContext context, String bookingId) async {
    String cancelReason = '';
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Cancel Booking'),
          content: SingleChildScrollView(
            child: ListBody(
              children: <Widget>[
                const Text('Please provide a reason for cancellation:'),
                const SizedBox(height: 10),
                TextField(
                  onChanged: (value) => cancelReason = value,
                  maxLines: 3,
                  decoration: const InputDecoration(hintText: 'Reason for cancellation', border: OutlineInputBorder()),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(child: const Text('No'), onPressed: () => Navigator.of(dialogContext).pop()),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: kWarning),
              child: const Text('Yes, Cancel'),
              onPressed: () async { // Made async
                if (cancelReason.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cancellation reason is required.')));
                  return;
                }
                
                // 1. Dismiss the reason dialog
                Navigator.of(dialogContext).pop(); 
                // 2. Perform the cancellation and pop the details page on success
                await _cancelBooking(bookingId, cancelReason.trim()); 
              },
            ),
          ],
        );
      },
    );
  }

  // MODIFIED: Reworked action buttons to include the "View/Update" button
  Widget _buildActionButtons(BuildContext context, FeedbackComplaintStatus? status) {
    // Normalize status for consistent checking
    final statusText = (widget.booking['status'] as String? ?? 'UNKNOWN').toUpperCase(); 
    final bookingId = widget.booking['id'] ?? '';
    
    // Check if either feedback or complaint has been submitted
    final bool alreadySubmitted = status != null && (status.hasFeedback || status.hasComplaint);

    // Show Cancel button for PENDING or APPROVED status
    if (statusText == 'PENDING' || statusText == 'APPROVED') {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: () => _showCancelDialog(context, bookingId),
          icon: const Icon(Icons.cancel_outlined, color: Colors.white),
          label: const Text('Cancel Booking', style: TextStyle(color: Colors.white)),
          style: ElevatedButton.styleFrom(
            backgroundColor: kWarning,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      );
    } 
    // Show buttons only if status is COMPLETE/COMPLETED and nothing has been submitted yet
    else if ((statusText == 'COMPLETE' || statusText == 'COMPLETED') && !alreadySubmitted) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => _showFeedbackDialog(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: kComplete,
                side: const BorderSide(color: kComplete),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Add Feedback'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () => _showComplaintDialog(context),
              icon: const Icon(Icons.warning_amber_rounded, color: Colors.white),
              label: const Text('Complain', style: TextStyle(color: Colors.white)),
              style: ElevatedButton.styleFrom(
                backgroundColor: kWarning,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      );
    }
    // NEW: Show View/Update button if already submitted and status is complete (matching image)
    else if ((statusText == 'COMPLETE' || statusText == 'COMPLETED') && alreadySubmitted) {
        final type = status.hasComplaint ? 'COMPLAINT' : 'FEEDBACK';
        return SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
                onPressed: () {
                  // Call the appropriate dialog based on what was submitted
                  if (status.hasComplaint) {
                      _showComplaintDialog(context); 
                  } else {
                      _showFeedbackDialog(context); 
                  }
                },
                icon: const Icon(Icons.edit_note, color: Colors.white), 
                label: Text('View/Update Your $type', style: const TextStyle(color: Colors.white)),
                style: ElevatedButton.styleFrom(
                    backgroundColor: kComplete, // Green color like the image
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)), // Rounder shape like the image
                ),
            ),
        );
    }
    
    return const SizedBox.shrink(); // Hide buttons if other statuses
  }
  
  // FIXED: Reworked to remove 'Type:' label and rearrange elements for both Feedback and Complaint
  Widget _buildSubmittedFeedbackComplaint(FeedbackComplaintStatus status) {
    if (!status.hasFeedback && !status.hasComplaint) {
      return const SizedBox.shrink();
    }
    
    final isFeedback = status.hasFeedback;
    final data = status.hasFeedback ? status.feedbackData : status.complaintData;
    final typeText = isFeedback ? 'FEEDBACK' : 'COMPLAINT';
    final color = isFeedback ? kPrimaryColor : kWarning; // Use kPrimaryColor (Blue) for Feedback title/border
    
    if (data == null) {
      return const SizedBox.shrink();
    }
    
    final submittedAt = data['submittedAt'];
    final formattedDate = _formatComplaintDateTime(submittedAt); 
    
    final String commentText = isFeedback 
        ? (data['comment'] ?? 'No comments provided.') 
        : (data['details'] ?? 'No details provided.');

    final List<Widget> detailWidgets = []; 

    // --- Dynamic Details (Category, Rating) ---
    if (!isFeedback) { // Complaint-specific details (Category, Rating)
      final String category = data['category'] ?? 'N/A';
      final double rating = (data['rating'] as num?)?.toDouble() ?? 0.0;
      
      // 1. Category 
      detailWidgets.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Category:', style: TextStyle(fontSize: 15, color: Color(0xFF8B97A6))),
            const SizedBox(height: 2),
            Row(
              children: [
                const Icon(Icons.category, size: 16, color: kPrimaryColor),
                const SizedBox(width: 5),
                Text(category, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: kPrimaryDarkColor)),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
      );

      // 2. Driver Rating
      detailWidgets.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Driver Rating:', style: TextStyle(fontSize: 15, color: Color(0xFF8B97A6))),
            const SizedBox(height: 2),
            Row(
              children: [
                const Icon(Icons.star_rate, size: 16, color: kPending),
                const SizedBox(width: 5),
                Text('$rating / 5.0', style: const TextStyle(fontSize: 15)),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
      );
    } else {
      // --- Feedback-specific details (Rating only) ---
      final double rating = (data['rating'] as num?)?.toDouble() ?? 0.0;
      detailWidgets.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Rating:', style: TextStyle(fontSize: 15, color: Color(0xFF8B97A6))),
            const SizedBox(height: 2),
            Row(
              children: [
                const Icon(Icons.star_rate, size: 16, color: kPending),
                const SizedBox(width: 5),
                Text('$rating / 5.0', style: const TextStyle(fontSize: 15)),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
      );
    }
    
    // 3. Comment (For both Feedback and Complaint)
    detailWidgets.add(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
                const Text('Comment:', style: TextStyle(fontSize: 15, color: Color(0xFF8B97A6))),
                const SizedBox(width: 5),
                const Icon(Icons.notes, size: 16, color: Color(0xFF8B97A6)), // Using a notes icon for comment label
            ],
          ),
          const SizedBox(height: 2),
          Text(
            commentText, 
            style: const TextStyle(fontSize: 16, color: Color(0xFF2E3A59)), 
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
    
    // 4. Submitted On (Matching the line break style of the image, placed last as requested)
    detailWidgets.add(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Submitted On:', style: TextStyle(fontSize: 15, color: Color(0xFF8B97A6))),
          const SizedBox(height: 2),
          Row(
            children: [
              const Icon(Icons.access_time, size: 16, color: Color(0xFF8B97A6)), // Using access_time
              const SizedBox(width: 5),
              Text(formattedDate, style: const TextStyle(fontSize: 15)),
            ],
          ),
        ],
      )
    );


    // --- Final Widget Structure ---
    return Container(
      margin: const EdgeInsets.only(top: 20, bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Title (Your Submitted COMPLAINT/FEEDBACK)
          InkWell( // Toggle area covers the title row
            onTap: () {
              setState(() {
                _isFeedbackComplaintVisible = !_isFeedbackComplaintVisible;
              });
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                  Text(
                    'Your Submitted $typeText', 
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color), 
                  ),
                  // Toggle icon
                  Icon(
                      _isFeedbackComplaintVisible ? Icons.expand_less : Icons.expand_more, 
                      color: color,
                      size: 24,
                  ),
              ],
            ),
          ),

          // Content that is only visible when toggled
          if (_isFeedbackComplaintVisible) ...[
            const Divider(height: 16, thickness: 1.0, color: Color(0xFFE9EDF3)), 
            ...detailWidgets, // Insert all the reorganized details
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, dynamic> booking = widget.booking;
    final String status = (booking['status'] as String? ?? 'UNKNOWN').toUpperCase();
    final bool showApprovedDetails = status == 'APPROVED' || status == 'COMPLETE' || status == 'COMPLETED';
    final bool showRejectedDetails = status == 'REJECTED';
    final bool showCancellationDetails = status == 'CANCELED'; // NEW: Check for CANCELED status
    
    final String assignedDriver = booking['assignedDriver'] ?? 'N/A'; 
    final dynamic approvalDateTime = booking['approvalDateTime'];
    // final String approvedBy = booking['approvedBy'] ?? 'N/A'; // Already fetched in _approverDetails
    final String rejectedBy = booking['rejectedBy'] ?? 'N/A';
    final dynamic rejectionDateTime = booking['rejectionDateTime'];
    final String? estimatedKm = booking['estimatedKm']; 
    final String? cancellationReason = booking['cancellationReason']; // NEW
    final dynamic cancellationDateTime = booking['cancellationDateTime']; // NEW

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
                  child: _buildStatusTag(status),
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
                    const Text('Vehicle Booking Information', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kPrimaryColor)),
                    const SizedBox(height: 16),
                    
                    if (_isLoadingUserDetails)
                        const Center(child: Padding(padding: EdgeInsets.all(10.0), child: CircularProgressIndicator(color: kPrimaryColor)))
                    
                    else if (showApprovedDetails) ...[
                        // Display Approver Info
                        _buildApprovedByInfoRow(_approverDetails, approvalDateTime),
                        // Display Driver Info
                        if (assignedDriver.toUpperCase() != 'N/A') 
                          _buildDriverInfoRow(_driverDetails, assignedDriver),
                    ],
                    
                    if (showRejectedDetails)
                      _buildRejectedByInfoRow(rejectedBy, rejectionDateTime),
                      
                    // NEW: Display Cancellation Details
                    if (showCancellationDetails)
                      _buildCancellationInfoRow(cancellationReason, cancellationDateTime),
                    
                    _buildInfoRow('Booking ID', booking['id'] ?? 'N/A'),
                      
                    _buildInfoRow('Vehicle Type', '${booking['vehicle'] ?? 'N/A'} (${booking['model'] ?? 'N/A'})'),
                    _buildInfoRow('Plate Number', booking['plate'] ?? 'N/A'),
                    _buildInfoRow('Pick-Up Date & Time', _formatDateTime(booking['pickupDate'])),
                    _buildInfoRow('Return Date & Time', _formatDateTime(booking['returnDate'])),
                    _buildInfoRow('Number of Pax', (booking['pax'] ?? 0).toString()),
                    _buildInfoRow('Require Driver', (booking['requireDriver'] == true ? 'Yes' : 'No')),
                    _buildInfoRow('Destination', booking['destination']),
                    _buildInfoRow('Pick-Up Location', booking['pickupLocation']),
                    _buildInfoRow('Return Location', booking['returnLocation']),
                    
                    if (estimatedKm != null && estimatedKm.isNotEmpty)
                      _buildInfoRow('Estimated Distance (Road)', estimatedKm),
                      
                    _buildInfoRow('Purpose of Booking', booking['purpose']),
                    
                    // Document with preview
                    _buildDownloadableInfoRow(context, 'Supported Document', booking['uploadedDocName']),
                    
                    if (status == 'REJECTED' && booking['rejectionReason'] != null)
                      _buildInfoRow('Rejection Reason', booking['rejectionReason'], valueColor: kWarning),
                  ],
                ),
              ),
              const SizedBox(height: 30),
              
              // NEW: Conditional display of submitted feedback/complaint with toggle
              if (_isLoadingStatus)
                const Center(child: Padding(
                  padding: EdgeInsets.all(20.0),
                  child: CircularProgressIndicator(color: kPrimaryColor),
                ))
              else if (_status != null)
                _buildSubmittedFeedbackComplaint(_status!),
                
              // NEW: Conditional action buttons based on status fetch
              // Buttons will appear at the bottom via the bottomNavigationBar slot
            ],
          ),
        ),
      ),
      // NEW: Button appears at the bottom
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(16.0),
        child: _isLoadingStatus 
            ? const SizedBox.shrink() 
            : _buildActionButtons(context, _status),
      ),
    );
  }
}

// =========================================================================
// 3. MY BOOKING 2 PAGE 
// =========================================================================
class MyBooking2Page extends StatefulWidget {
  const MyBooking2Page({super.key});

  @override
  State<MyBooking2Page> createState() => _MyBooking2PageState();
}

class _MyBooking2PageState extends State<MyBooking2Page> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  Map<int, List<Booking>> _bookingsByDayMy = {}; 
  List<Booking>? _bookingsForSelectedDateMy;
  DateTime? _selectedDateMy;
  bool _isLoadingMy = true; 

  Map<int, List<SuperBooking>> _bookingsByDaySuper = {}; 
  List<SuperBooking>? _bookingsForSelectedDateSuper;
  DateTime? _selectedDateSuper;
  bool _isLoadingSuper = true; 

  bool _isMyCalendarActive = false;
  final PageController _pageController = PageController(initialPage: 120);
  final DateTime _baseMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  static const _monthNames = <String>[
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  @override
  void initState() {
    super.initState();
    final initialMonth = _monthForPage(_pageController.initialPage);
    _fetchBookings(initialMonth); 
    _fetchSuperBookings(initialMonth); 
  }
  
  // FIXED: Improved _fetchSuperBookings to handle Auth UID mapping to Staff Names
  Future<void> _fetchSuperBookings(DateTime month) async {
    setState(() {
      if (month.month != (_selectedDateSuper?.month ?? -1)) {
          _isLoadingSuper = true;
      }
    });

    try {
      final startOfMonth = DateTime(month.year, month.month, 1);
      final endOfMonth = DateTime(month.year, month.month + 1, 0).add(const Duration(hours: 23, minutes: 59, seconds: 59, milliseconds: 999));
      
      final startFilter = startOfMonth.toIso8601String().substring(0, 10);
      final endFilter = endOfMonth.toIso8601String(); 

      final snapshot = await FirebaseFirestore.instance
          .collectionGroup('bookings')
          .where('pickupDateTime', isGreaterThanOrEqualTo: startFilter) 
          .where('pickupDateTime', isLessThanOrEqualTo: endFilter)
          .get();

      final newBookingsByDay = <int, List<SuperBooking>>{};
      final List<String> uniqueUserIds = snapshot.docs
          .map((doc) => doc.data()['userId'] as String? ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();
      
      // Fetch user details for names and departments based on UID
      Map<String, Map<String, dynamic>> userMap = {};
      if (uniqueUserIds.isNotEmpty) {
          // Perform parallel fetches for better speed
          final List<Future<QuerySnapshot>> fetchFutures = [];
          for (int i = 0; i < uniqueUserIds.length; i += 30) {
              final chunk = uniqueUserIds.sublist(i, i + 30 > uniqueUserIds.length ? uniqueUserIds.length : i + 30);
              fetchFutures.add(
                FirebaseFirestore.instance
                    .collection('user')
                    .where('uid', whereIn: chunk) // Search by the UID field as shown in your screenshot
                    .get()
              );
          }
          
          final List<QuerySnapshot> results = await Future.wait(fetchFutures);
          for (var res in results) {
              for (var doc in res.docs) {
                  final data = doc.data() as Map<String, dynamic>;
                  final uid = data['uid'] as String?;
                  if (uid != null) {
                      userMap[uid] = data;
                  }
              }
          }
      }

      for (var doc in snapshot.docs) {
        final booking = Booking.fromFirestore(doc.data());
        
        // Filter out REJECTED and CANCELED status for Super Calendar as requested.
        if (booking.status == 'REJECTED' || 
            booking.status == 'CANCELED') { 
          continue;
        }

        final userData = userMap[booking.userId];
        
        // Map actual name and department from the screenshot fields
        final requesterName = userData?['name'] ?? 'User ID: ${booking.userId}';
        final requesterDept = userData?['departmentName'] ?? 'N/A';
        
        final superBooking = SuperBooking(
          booking: booking,
          requesterName: requesterName,
          requesterDepartment: requesterDept,
        );

        final day = booking.pickupDateTime.day; 
        newBookingsByDay.putIfAbsent(day, () => []).add(superBooking);
      }
      
      setState(() {
        _bookingsByDaySuper = newBookingsByDay;
        _isLoadingSuper = false;
        
        if (_selectedDateSuper != null && _selectedDateSuper!.month == month.month) {
             _bookingsForSelectedDateSuper = _bookingsByDaySuper[_selectedDateSuper!.day];
        } else {
             _bookingsForSelectedDateSuper = null;
        }
      });

    } catch (e) {
      print("Error fetching Super bookings: $e");
      setState(() => _isLoadingSuper = false);
    }
  }

  // =========================================================================
  // FIXED: My Bookings Fetching Logic (Now correctly handles Staff No mapping)
  // =========================================================================
  Future<void> _fetchBookings(DateTime month) async {
    final String currentUserId = _auth.currentUser?.uid ?? ''; 
    
    if (currentUserId.isEmpty) { 
         setState(() => _isLoadingMy = false);
         return; 
    }

    setState(() {
      if (month.month != (_selectedDateMy?.month ?? -1)) {
          _isLoadingMy = true;
      }
    });

    try {
      // 1. Identify the document (Staff No) where 'uid' matches current login
      final userQuery = await FirebaseFirestore.instance
          .collection('user')
          .where('uid', isEqualTo: currentUserId)
          .limit(1)
          .get();

      if (userQuery.docs.isEmpty) {
        setState(() => _isLoadingMy = false);
        return;
      }
      
      // Get the correct document ID (Staff No)
      final String staffNoId = userQuery.docs.first.id;

      final startOfMonth = DateTime(month.year, month.month, 1);
      final endOfMonth = DateTime(month.year, month.month + 1, 0).add(const Duration(hours: 23, minutes: 59, seconds: 59, milliseconds: 999));

      // 2. Query the 'bookings' subcollection under that Staff No
      final snapshot = await FirebaseFirestore.instance
          .collection('user')
          .doc(staffNoId) // FIXED: Uses Staff No document instead of UID
          .collection('bookings')
          .where('pickupDateTime', isGreaterThanOrEqualTo: startOfMonth.toIso8601String().substring(0, 10)) 
          .where('pickupDateTime', isLessThanOrEqualTo: endOfMonth.toIso8601String())
          .get();

      final newBookingsByDay = <int, List<Booking>>{};

      for (var doc in snapshot.docs) {
        final booking = Booking.fromFirestore(doc.data());
        final day = booking.pickupDateTime.day; 
        newBookingsByDay.putIfAbsent(day, () => []).add(booking);
      }
      
      setState(() {
        _bookingsByDayMy = newBookingsByDay;
        _isLoadingMy = false;
        
        if (_selectedDateMy != null && _selectedDateMy!.month == month.month) {
             _bookingsForSelectedDateMy = _bookingsByDayMy[_selectedDateMy!.day];
        } else {
             _bookingsForSelectedDateMy = null;
        }
      });

    } catch (e) {
      print("Error fetching My bookings: $e");
      setState(() => _isLoadingMy = false);
    }
  }

  DateTime _monthForPage(int page) => DateTime(_baseMonth.year, _baseMonth.month + (page - 120), 1);

  void _onDateTappedSuper(DateTime month, int day) {
    setState(() {
      _selectedDateSuper = DateTime(month.year, month.month, day);
      _bookingsForSelectedDateSuper = _bookingsByDaySuper[day];
    });
  }

  void _onDateTappedMy(DateTime month, int day) {
    final selectedDate = DateTime(month.year, month.month, day);
    setState(() {
      _selectedDateMy = selectedDate;
      _bookingsForSelectedDateMy = _bookingsByDayMy[day];
    });
  }

  // FIX: Added 'userId', 'assignedDriver', and 'approvedBy' to the map passed to BookingDetailsPage for Feedback/Complaint saving and new info rows
  void _navigateToBookingDetails(Booking booking) {
    final bookingMap = {
        'id': booking.bookingId,
        'userId': booking.userId, // <--- ADDED for Feedback/Complaint saving
        'vehicle': booking.vehicleType,
        'plate': booking.vehiclePlate,
        'status': booking.status,
        'pickupDate': booking.pickupDateTime.toIso8601String(), 
        'returnDate': booking.returnDateTime.toIso8601String(), 
        'model': booking.vehicleModel,
        'pax': booking.pax,
        'requireDriver': booking.requireDriver,
        'destination': booking.destination,
        'pickupLocation': booking.pickupLocation,
        'returnLocation': booking.returnLocation,
        'estimatedKm': booking.estimatedKm, 
        'purpose': booking.purpose,
        'uploadedDocName': booking.uploadedDocument,
        'uploadedDocumentBase64': booking.uploadedDocumentBase64, 
        'assignedDriver': booking.assignedDriver, // <--- ADDED for Details/Feedback/Complaint
        'approvalDateTime': booking.approvalDateTime, 
        'approvedBy': booking.approvedBy, // <--- ADDED for Details
        'rejectionReason': booking.rejectionReason,
        'rejectedBy': booking.rejectedBy,
        'rejectionDateTime': booking.rejectionDateTime,
        'cancellationReason': booking.cancellationReason, // ADDED
        'cancellationDateTime': booking.cancellationDateTime, // ADDED
    };

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => BookingDetailsPage(booking: bookingMap)),
    ).then((_) {
        // Refresh bookings when returning from BookingDetailsPage after a cancellation
        if (_pageController.hasClients) {
            final month = _monthForPage(_pageController.page?.round() ?? 120);
            _fetchBookings(month); 
            _fetchSuperBookings(month);
            // Also update the list if a date is selected
            if (_isMyCalendarActive) {
                _bookingsForSelectedDateMy = _bookingsByDayMy[_selectedDateMy?.day];
            } else {
                _bookingsForSelectedDateSuper = _bookingsByDaySuper[_selectedDateSuper?.day];
            }
        }
    });
  }

  void _onItemTapped(int index) {
    if (index == 3) return; 

    if (index == 0) { 
      final currentUserEmail = FirebaseAuth.instance.currentUser?.email ?? '';
      Widget targetScreen;
      
      if (currentUserEmail.startsWith("approver@")) {
        targetScreen = const AppDash();
      } else if (currentUserEmail.startsWith("driver@")) {
        targetScreen = const DriDash(); 
      } else {
        targetScreen = const DashboardScreen();
      }
      
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => targetScreen), 
        (Route<dynamic> route) => false, 
      );
    } else if (index == 1) { 
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const Dashboard2Screen()),
      );
    } else if (index == 2) { 
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const VBookingPage()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kPrimaryColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Booking Calendar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              _buildCalendarToggle(),
              Container(
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 3)),
                  ],
                ),
                child: SizedBox(
                  height: _calendarHeightForPage(context),
                  child: PageView.builder(
                    controller: _pageController,
                    onPageChanged: (page) {
                      final month = _monthForPage(page);
                      _fetchBookings(month); 
                      _fetchSuperBookings(month);
                      setState(() {
                        _selectedDateSuper = null;
                        _selectedDateMy = null;
                      });
                    },
                    itemBuilder: (context, page) {
                      final month = _monthForPage(page);
                      return Column(
                        children: [
                          _monthHeader(month),
                          const SizedBox(height: 8),
                          _weekHeader(),
                          const SizedBox(height: 8),
                          Expanded(
                            child: _isMyCalendarActive ? _monthGridMy(month) : _monthGridSuper(month),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(color: const Color(0xFFE9EDF3), borderRadius: BorderRadius.circular(8)),
                alignment: Alignment.center,
                child: const Text('PERKESO JALAN AMPANG', style: TextStyle(color: kPrimaryDarkColor, fontWeight: FontWeight.bold, letterSpacing: 0.7)),
              ),
              _isMyCalendarActive ? _buildMyCalendarDetails() : _buildSuperCalendarDetails(),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: 3, 
        onTap: _onItemTapped,
        type: BottomNavigationBarType.fixed,
        backgroundColor: kPrimaryColor,
        selectedItemColor: Colors.white,
        unselectedItemColor: Colors.white70,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_filled), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.directions_car), label: 'Vehicle'),
          BottomNavigationBarItem(icon: Icon(Icons.add), label: 'Book Vehicle'),
          BottomNavigationBarItem(icon: Icon(Icons.calendar_today_outlined), label: 'My Bookings'),
        ],
      ),
    );
  }

  Widget _buildCalendarToggle() {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: kBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _isMyCalendarActive = false),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14), 
                decoration: BoxDecoration(
                  color: !_isMyCalendarActive ? kPrimaryColor : Colors.white,
                  borderRadius: const BorderRadius.only(topLeft: Radius.circular(9), bottomLeft: Radius.circular(9)),
                ),
                child: Center(
                  child: Text('Super Calendar', style: TextStyle(fontWeight: FontWeight.bold, color: !_isMyCalendarActive ? Colors.white : kPrimaryColor)),
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _isMyCalendarActive = true),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: _isMyCalendarActive ? kPrimaryColor : Colors.white,
                  borderRadius: const BorderRadius.only(topRight: Radius.circular(9), bottomRight: Radius.circular(9)),
                ),
                child: Center(
                  child: Text('My Calendar', style: TextStyle(fontWeight: FontWeight.bold, color: _isMyCalendarActive ? Colors.white : kPrimaryColor)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _monthHeader(DateTime month) {
    final title = '${_monthNames[month.month - 1]} ${month.year}';
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          color: kPrimaryColor,
          onPressed: () {
            if (_pageController.hasClients) {
              _pageController.previousPage(duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
            }
          },
        ),
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: kPrimaryDarkColor)),
        IconButton(
          icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18),
          color: kPrimaryColor,
          onPressed: () {
            if (_pageController.hasClients) {
              _pageController.nextPage(duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
            }
          },
        ),
      ],
    );
  }

  Widget _weekHeader() {
    const days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: days.map((d) => Text(d, style: const TextStyle(color: Color(0xFF8B97A6), fontWeight: FontWeight.bold, fontSize: 13))).toList(),
    );
  }
  
  // FIX 2: Corrected color prioritization for calendar grid
  Widget _buildCalendarGrid({
    required BuildContext context,
    required DateTime month,
    required DateTime? selectedDate,
    required Map<int, List<dynamic>> bookingsByDay, 
    required Function(DateTime, int) onDateTapped,
    required bool isMyCalendar,
    required bool isLoading,
  }) {
    if (isLoading && bookingsByDay.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: kPrimaryColor));
    }

    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    final firstWeekday = DateTime(month.year, month.month, 1).weekday % 7;
    final totalCells = ((firstWeekday + daysInMonth + 6) ~/ 7) * 7;
    
    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: totalCells,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7, 
        crossAxisSpacing: 8, 
        mainAxisSpacing: 8
      ),
      itemBuilder: (_, i) {
        final day = i - firstWeekday + 1;
        if (day < 1 || day > daysInMonth) return const SizedBox();

        final isSelected = selectedDate != null && selectedDate.year == month.year && selectedDate.month == month.month && selectedDate.day == day;
        final bookingsForDay = bookingsByDay[day];
        final bool hasBookings = bookingsForDay != null && bookingsForDay.isNotEmpty;
        
        String getStatus(dynamic b) {
          final status = isMyCalendar ? (b as Booking).status : (b as SuperBooking).booking.status;
          return status.toUpperCase();
        }

        final isHoliday = hasBookings && bookingsForDay.any((b) => getStatus(b) == 'HOLIDAY');
        final isRejectedOrCanceled = hasBookings && bookingsForDay.any((b) => getStatus(b) == 'REJECTED' || getStatus(b) == 'CANCELED'); // Check for CANCELED
        final isComplete = hasBookings && bookingsForDay.any((b) => getStatus(b) == 'COMPLETE' || getStatus(b) == 'COMPLETED');
        final isApproved = hasBookings && bookingsForDay.any((b) => getStatus(b) == 'APPROVED' || getStatus(b) == 'ONGOING');
        final isPending = hasBookings && bookingsForDay.any((b) => getStatus(b) == 'PENDING');
        

        Color backgroundColor = Colors.transparent;
        Color borderColor = kBorder;
        double borderWidth = 1.25;
        Color textColor = kPrimaryDarkColor;

        if (isSelected) {
          backgroundColor = kPrimaryColor;
          borderColor = kPrimaryColor;
          textColor = Colors.white;
        } 
        // Prioritize error states
        else if (isHoliday || isRejectedOrCanceled) { // Includes CANCELED
          borderColor = kWarning;
          borderWidth = 2.6;
        } 
        // FIX: Prioritize Complete/Completed (Green)
        else if (isComplete) { 
          borderColor = kComplete;
          borderWidth = 2.6;
        } 
        // Then Approved/Ongoing (Blue)
        else if (isApproved) {
          borderColor = kApproved;
          borderWidth = 2.6;
        } 
        // Then Pending (Orange)
        else if (isPending) {
          borderColor = kPending;
          borderWidth = 2.6;
        }

        return GestureDetector(
          onTap: () => onDateTapped(month, day),
          child: Container(
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor, width: borderWidth),
            ),
            alignment: Alignment.center,
            child: Text('$day', style: TextStyle(color: textColor, fontWeight: FontWeight.w700)),
          ),
        );
      },
    );
  }

  Widget _monthGridSuper(DateTime month) {
    return _buildCalendarGrid(
      context: context,
      month: month,
      selectedDate: _selectedDateSuper,
      bookingsByDay: _bookingsByDaySuper, 
      onDateTapped: _onDateTappedSuper,
      isMyCalendar: false,
      isLoading: _isLoadingSuper,
    );
  }

  Widget _monthGridMy(DateTime month) {
    return _buildCalendarGrid(
      context: context,
      month: month,
      selectedDate: _selectedDateMy,
      bookingsByDay: _bookingsByDayMy, 
      onDateTapped: _onDateTappedMy,
      isMyCalendar: true,
      isLoading: _isLoadingMy,
    );
  }
  
  Widget _buildSuperCalendarDetails() {
    if (_selectedDateSuper == null) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: const Text('Select a date on the calendar to view all vehicle bookings.', style: TextStyle(color: Colors.black54)),
      );
    }
    
    if (_isLoadingSuper) {
        return const Center(child: Padding(padding: EdgeInsets.all(20.0), child: CircularProgressIndicator(color: kPrimaryColor)));
    }
    
    final dateTitle = DateFormat('dd/MM/yyyy').format(_selectedDateSuper!);
    final details = _bookingsForSelectedDateSuper;
    
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          Text(dateTitle, style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimaryDarkColor, fontSize: 16)),
          const SizedBox(height: 10),
          if (details != null && details.isNotEmpty)
            ...details.map((b) {
              final status = b.booking.status;
              final timeRange = status == 'HOLIDAY' ? 'N/A' : '${_formatTimeFromObject(b.booking.pickupDateTime)} - ${_formatTimeFromObject(b.booking.returnDateTime)}';
              
              if (status == 'HOLIDAY') {
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: kWarning)),
                  child: const Center(child: Text('PUBLIC HOLIDAY', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: kWarning))),
                );
              }

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: kBorder)),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(b.booking.vehiclePlate, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          const SizedBox(height: 6),
                          // CHANGED: Use requesterName and requesterDepartment correctly
                          Text(b.requesterName, style: const TextStyle(fontWeight: FontWeight.w600, color: kPrimaryDarkColor)), 
                          const SizedBox(height: 4),
                          Text(b.requesterDepartment, style: const TextStyle(color: Colors.black54, fontSize: 13)), 
                          const SizedBox(height: 6),
                          Text(timeRange, style: const TextStyle(color: Colors.black87)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(color: _statusColor(status), borderRadius: BorderRadius.circular(14)),
                      child: Text(status, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    )
                  ],
                ),
              );
            })
          else
            const Text('No bookings for this date', style: TextStyle(color: Colors.black54)),
        ],
      ),
    );
  }

  Widget _buildMyCalendarDetails() {
    if (_selectedDateMy == null) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: const Text('Select a date on the calendar to view your bookings.', style: TextStyle(color: Colors.black54)),
      );
    }
    
    if (_isLoadingMy) {
        return const Center(child: Padding(padding: EdgeInsets.all(20.0), child: CircularProgressIndicator(color: kPrimaryColor)));
    }
    
    final dateTitle = DateFormat('dd/MM/yyyy').format(_selectedDateMy!);
    final details = _bookingsForSelectedDateMy;
    
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          Text(dateTitle, style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimaryDarkColor, fontSize: 16)),
          const SizedBox(height: 10),
          if (details != null && details.isNotEmpty)
            ...details.map((b) => GestureDetector(
                  onTap: () => _navigateToBookingDetails(b),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: kBorder)),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(b.vehiclePlate, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                              const SizedBox(height: 6),
                              Text(b.vehicleModel, style: const TextStyle(fontWeight: FontWeight.w600)),
                              const SizedBox(height: 6),
                              if(b.status != 'HOLIDAY')
                                Text('${_formatTimeFromObject(b.pickupDateTime)} - ${_formatTimeFromObject(b.returnDateTime)}', style: const TextStyle(color: Colors.black87)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(color: _statusColor(b.status), borderRadius: BorderRadius.circular(14)),
                          child: Text(b.status, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                ))
          else
            const Text('No bookings for this date', style: TextStyle(color: Colors.black54)),
        ],
      ),
    );
  }
  
  double _calendarHeightForPage(BuildContext context) {
    final month = _monthForPage(_pageController.hasClients ? _pageController.page?.round() ?? 120 : 120);
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    final firstWeekday = DateTime(month.year, month.month, 1).weekday % 7;
    final rows = ((firstWeekday + daysInMonth + 6) ~/ 7);
    final screenW = MediaQuery.of(context).size.width;
    final availableWidth = screenW - 48;
    final totalCrossSpacing = 8.0 * (7 - 1);                                                                                              
    final cellWidth = (availableWidth - totalCrossSpacing) / 7.0;
    
    final cellHeight = cellWidth * 1.0; 
    
    final headerHeight = 44.0;
    final weekHeaderHeight = 28.0;
    final verticalGaps = 8.0 + 8.0;
    final gridSpacing = 8.0 * (rows > 0 ? (rows - 1) : 0);
    final totalHeight = headerHeight + weekHeaderHeight + verticalGaps + (rows * cellHeight) + gridSpacing;
    
    return totalHeight + 12.0;
  }
}