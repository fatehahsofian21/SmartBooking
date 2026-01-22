import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:smartbooking/Vbooking.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dashboard2.dart';
import 'dashboard.dart';
import 'AppDash.dart';
import 'DriDash.dart';

// Data models and helpers (kept concise)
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
  final String? uploadedDocument;
  final String? uploadedDocumentBase64;
  final String? assignedDriver;
  final DateTime? approvalDateTime;
  final String? approvedBy;
  final String? rejectionReason;
  final String? rejectedBy;
  final DateTime? rejectionDateTime;
  final String? cancellationReason;
  final DateTime? cancellationDateTime;
  final String? rejecterName; 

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
    this.uploadedDocumentBase64,
    this.assignedDriver,
    this.approvalDateTime,
    this.approvedBy,
    this.rejectionReason,
    this.rejectedBy,
    this.rejectionDateTime,
    this.cancellationReason,
    this.cancellationDateTime,
    this.rejecterName,
  });

  factory Booking.fromFirestore(Map<String, dynamic> data) {
    DateTime? parseDateTime(dynamic field) {
      if (field is Timestamp) return field.toDate();
      if (field is String && field.isNotEmpty) return DateTime.tryParse(field);
      if (field is DateTime) return field;
      return null;
    }

    String rawStatus = (data['status'] as String? ?? 'PENDING').toUpperCase();
    if (rawStatus == 'CANCELED') { 
        rawStatus = 'CANCELLED'; 
    }
    final status = rawStatus;

    final pickup = parseDateTime(data['pickupDateTime']) ?? parseDateTime(data['pickupDate']) ?? DateTime.now();
    final ret = parseDateTime(data['returnDateTime']) ?? parseDateTime(data['returnDate']) ?? DateTime.now();
    
    // FINAL FIX 1: Robust fetching of Vehicle Type/Model
    // Use explicit keys from your documents (vehiclePlate, vehicleModel, vehicleType) with fallbacks
    final vehiclePlate = data['vehiclePlate'] ?? data['plate'] ?? 'N/A';
    final vehicleModel = data['vehicleModel'] ?? data['model'] ?? 'N/A'; 
    final vehicleType = data['vehicleType'] ?? data['vehicle'] ?? 'N/A'; 
    // END FINAL FIX 1

    return Booking(
      bookingId: data['id'] ?? data['bookingId'] ?? 'N/A',
      userId: data['userId'] ?? '',
      vehiclePlate: vehiclePlate,
      vehicleModel: vehicleModel, 
      vehicleType: vehicleType, 
      pickupDateTime: pickup,
      returnDateTime: ret,
      pickupLocation: data['pickupLocation'] ?? 'N/A',
      returnLocation: data['returnLocation'] ?? 'N/A',
      destination: data['destination'] ?? 'N/A',
      estimatedKm: (data['estimatedKm'] as String?) ?? (data['estimated_distance'] as String?),
      pax: (data['pax'] as num?)?.toInt() ?? 1,
      requireDriver: data['requireDriver'] == true,
      purpose: data['purpose'] ?? 'N/A',
      status: status,
      uploadedDocument: data['uploadedDocName'] ?? data['uploadedDocumentName'],
      uploadedDocumentBase64: data['uploadedDocumentBase64'],
      assignedDriver: data['assignedDriver'],
      approvalDateTime: parseDateTime(data['approvalDateTime']),
      approvedBy: data['approvedBy'],
      rejectionReason: data['rejectionReason'],
      rejectedBy: data['rejectedBy'],
      rejectionDateTime: parseDateTime(data['rejectionDateTime']),
      cancellationReason: data['cancellationReason'],
      cancellationDateTime: parseDateTime(data['cancellationDateTime']),
      rejecterName: data['rejecterName'] as String?, 
    );
  }
}

class SuperBooking {
  final Booking booking;
  final String requesterName;
  final String requesterDepartment;
  SuperBooking({required this.booking, required this.requesterName, this.requesterDepartment = 'N/A'});
}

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

class UserDetails {
  final String? name;
  final String? phoneNumber;
  final String? role;
  final String? department; 
  UserDetails({this.name, this.phoneNumber, this.role, this.department});
  
  factory UserDetails.fromFirestore(Map<String, dynamic>? data, String defaultId) {
    if (data == null) return UserDetails(name: defaultId);
    return UserDetails(
      name: data['name'] ?? defaultId, // If name is null, use the ID
      phoneNumber: data['phoneNumber'], 
      role: data['role'],
      department: data['departmentName'], 
    );
  }
}

// Colors
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kPrimaryDarkColor = Color.fromARGB(255, 24, 42, 94);
const Color kBackgroundColor = Color(0xFFF5F5F5);
const Color kApproved = Color(0xFF007DC5);
const Color kPending = Color(0xFFF39F21);
const Color kWarning = Color(0xFFA82525);
const Color kComplete = Color(0xFF2ECC71);
const Color kBorder = Color(0xFFCFD6DE);
const Color kApprovedColor = Color(0xFF007DC5);

Color _statusColor(String status) {
  switch (status.toUpperCase()) {
    case 'ONGOING':
      return kPrimaryColor;
    case 'PENDING':
      return kPending;
    case 'APPROVED':
      return kApprovedColor;
    case 'HOLIDAY':
      return kWarning;
    case 'COMPLETE':
    case 'COMPLETED':
      return kComplete;
    case 'REJECTED':
    case 'CANCELED':
    case 'CANCELLED': 
      return kWarning;
    default:
      return Colors.grey;
  }
}

String _formatDateTime(dynamic dt) {
  if (dt == null) return 'N/A';
  if (dt is Timestamp) return DateFormat('dd/MM/yyyy HH:mm').format(dt.toDate());
  if (dt is DateTime) return DateFormat('dd/MM/yyyy HH:mm').format(dt);
  if (dt is String && dt.isNotEmpty) {
    try {
      return DateFormat('dd/MM/yyyy HH:mm').format(DateTime.parse(dt));
    } catch (_) {
      return dt;
    }
  }
  return 'N/A';
}

String _formatTimeFromObject(DateTime? dt) {
  if (dt == null) return '';
  return DateFormat('HH:mm').format(dt);
}

String _formatComplaintDateTime(dynamic dt) {
  if (dt == null) return 'N/A';
  DateTime date;
  if (dt is Timestamp) {
    date = dt.toDate();
  } else if (dt is DateTime) date = dt;
  else if (dt is String) {
    try {
      date = DateTime.parse(dt);
    } catch (_) {
      return dt;
    }
  } else {
    return 'N/A';
  }
  return DateFormat('dd MMM yyyy (E) • h:mm a').format(date);
}

// Booking Details Page
class BookingDetailsPage extends StatefulWidget {
  final Map<String, dynamic> booking;
  const BookingDetailsPage({super.key, required this.booking});
  @override
  State<BookingDetailsPage> createState() => _BookingDetailsPageState();
}

class _BookingDetailsPageState extends State<BookingDetailsPage> {
  FeedbackComplaintStatus? _status;
  bool _isLoadingStatus = true;
  bool _isFeedbackComplaintVisible = true;
  UserDetails? _driverDetails;
  UserDetails? _approverDetails;
  bool _isLoadingUserDetails = true;

  @override
  void initState() {
    super.initState();
    
    // CRITICAL FIX: Prioritize pre-populated names passed from MyBooking2Page (or the approval logic)
    final prePopulatedApproverName = widget.booking['approverName'] as String?;
    final prePopulatedDriverName = widget.booking['assignedDriverName'] as String?;
    final prePopulatedRejecterName = widget.booking['rejecterName'] as String?;
    
    final approvedById = widget.booking['approvedBy'] as String? ?? 'N/A';
    final assignedDriverId = widget.booking['assignedDriver'] as String? ?? 'N/A';
    final rejectedById = widget.booking['rejectedBy'] as String? ?? 'N/A';

    // 1. Initialize Approver/Rejecter Details
    if (prePopulatedApproverName != null && prePopulatedApproverName.isNotEmpty) {
        _approverDetails = UserDetails(name: prePopulatedApproverName, role: 'N/A');
    } else if (prePopulatedRejecterName != null && prePopulatedRejecterName.isNotEmpty && widget.booking['status'] == 'REJECTED') {
        // Use rejecterName if status is REJECTED
        _approverDetails = UserDetails(name: prePopulatedRejecterName, role: 'N/A');
    } else {
        _approverDetails = UserDetails(name: approvedById, role: 'N/A');
    }
    
    // 2. Initialize Driver Details
    if (prePopulatedDriverName != null && prePopulatedDriverName.isNotEmpty) {
      _driverDetails = UserDetails(name: prePopulatedDriverName, role: 'N/A');
    } else {
      _driverDetails = UserDetails(name: assignedDriverId, role: 'N/A');
    }

    _fetchStatus();
    _fetchUserDetails(); // <-- This will attempt to find full UserDetails (phone, role)
  }

  // Fetches Approver Name and Assigned Driver Name using their IDs/UIDs
  Future<void> _fetchUserDetails() async {
    // Determine if we need an intensive lookup (i.e., if names are still just IDs)
    bool needsLookup = (_approverDetails == null || _approverDetails!.name == widget.booking['approvedBy'] || _approverDetails!.name == widget.booking['rejectedBy']) || 
                       (_driverDetails == null || _driverDetails!.name == widget.booking['assignedDriver']);

    if (!needsLookup) {
         setState(() => _isLoadingUserDetails = false);
         return;
    }
    
    setState(() => _isLoadingUserDetails = true);
    final assignedDriverId = widget.booking['assignedDriver'] as String?;
    final approvedById = widget.booking['approvedBy'] as String?;
    final rejectedById = widget.booking['rejectedBy'] as String?;
    
    final ids = <String>{};
    if (assignedDriverId != null && assignedDriverId.trim().isNotEmpty && assignedDriverId.toUpperCase() != 'N/A') ids.add(assignedDriverId.trim());
    if (approvedById != null && approvedById.trim().isNotEmpty && approvedById.toUpperCase() != 'N/A') ids.add(approvedById.trim());
    // Also include rejecter ID in lookup for role/phone
    if (rejectedById != null && rejectedById.trim().isNotEmpty && rejectedById.toUpperCase() != 'N/A') ids.add(rejectedById.trim());
    
    if (ids.isEmpty) {
      setState(() => _isLoadingUserDetails = false);
      return;
    }
    try {
      final fetched = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final id in ids) {
        try {
          // 1. Try to fetch by Document ID (Staff ID)
          final doc = await FirebaseFirestore.instance.collection('user').doc(id).get();
          if (doc.exists) {
            fetched.add(doc);
            continue;
          }
        } catch (_) {}
        try {
          // 2. Try to fetch by UID (if the ID is an Auth UID)
          final q = await FirebaseFirestore.instance.collection('user').where('uid', isEqualTo: id).limit(1).get();
          if (q.docs.isNotEmpty) fetched.add(q.docs.first as DocumentSnapshot<Map<String, dynamic>>);
        } catch (_) {}
      }
      
      // Helper to resolve the correct document among the fetched set
      DocumentSnapshot<Map<String, dynamic>>? resolveDoc(String req) {
        for (final d in fetched) {
          final data = d.data();
          final uid = data?['uid'] as String?;
          if (d.id == req) return d;
          if (uid != null && uid == req) return d;
        }
        return null;
      }

      UserDetails? driver;
      UserDetails? approver;
      UserDetails? rejecter;
      
      if (assignedDriverId != null) driver = UserDetails.fromFirestore(resolveDoc(assignedDriverId)?.data(), assignedDriverId);
      if (approvedById != null) approver = UserDetails.fromFirestore(resolveDoc(approvedById)?.data(), approvedById);
      if (rejectedById != null) rejecter = UserDetails.fromFirestore(resolveDoc(rejectedById)?.data(), rejectedById);


      setState(() {
        // Update Approver details: If the initial approverDetails was just an ID, update it with the full user object
        if(_approverDetails != null && approvedById != null && approver != null && _approverDetails!.name == approvedById) {
             _approverDetails = approver;
        } 
        
        // Update Driver details: If the initial driverDetails was just an ID, update it with the full user object
        if(_driverDetails != null && assignedDriverId != null && driver != null && _driverDetails!.name == assignedDriverId) {
            _driverDetails = driver;
        }
        
        // If status is REJECTED, and rejecter is a valid UserDetails object, prioritize the name
        if(widget.booking['status'] == 'REJECTED' && rejecter != null && rejecter.name != rejectedById) {
            // Overwrite approverDetails (which is used in _buildRejectedByInfoRow) with rejecter info for context
            _approverDetails = rejecter;
        } else if (widget.booking['status'] == 'REJECTED' && rejectedById != null && rejecter != null) {
             // If we rely on the pre-populated rejecterName, still update role/phone from lookup
             _approverDetails = UserDetails(name: _approverDetails?.name, phoneNumber: rejecter.phoneNumber, role: rejecter.role, department: rejecter.department);
        }

        _isLoadingUserDetails = false;
      });
    } catch (e) {
      setState(() {
        _isLoadingUserDetails = false;
      });
    }
  }

  Future<void> _fetchStatus() async {
    setState(() => _isLoadingStatus = true);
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
          if (_status!.hasComplaint || _status!.hasFeedback) _isFeedbackComplaintVisible = true;
        });
      } else {
        setState(() {
          _status = FeedbackComplaintStatus();
          _isLoadingStatus = false;
          _isFeedbackComplaintVisible = false;
        });
      }
    } catch (e) {
      setState(() {
        _status = FeedbackComplaintStatus();
        _isLoadingStatus = false;
        _isFeedbackComplaintVisible = false;
      });
    }
  }

  Future<void> _submitFeedback(BuildContext context, String bookingId, String? userId, String? driverId, double rating, String feedbackText) async {
    final docRef = FirebaseFirestore.instance.collection('feedback_complaint').doc(bookingId);
    final data = {
      'bookingId': bookingId,
      'userId': userId ?? FirebaseAuth.instance.currentUser?.uid ?? 'N/A',
      'driverId': driverId ?? 'N/A',
      'feedback': {'rating': rating, 'comment': feedbackText, 'submittedAt': FieldValue.serverTimestamp(), 'type': 'FEEDBACK'},
      'hasFeedback': true,
      'hasComplaint': false,
    };
    try {
      await docRef.set(data, SetOptions(merge: true));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Feedback submitted successfully!'), backgroundColor: kComplete));
      }
      await _fetchStatus();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to submit feedback. Please try again.'), backgroundColor: kWarning));
      }
    }
  }

  Future<void> _submitComplaint(BuildContext context, String bookingId, String? userId, String? driverId, String category, double rating, String complaintText) async {
    final docRef = FirebaseFirestore.instance.collection('feedback_complaint').doc(bookingId);
    final data = {
      'bookingId': bookingId,
      'userId': userId ?? FirebaseAuth.instance.currentUser?.uid ?? 'N/A',
      'driverId': driverId ?? 'N/A',
      'complaint': {'category': category, 'rating': rating, 'details': complaintText, 'submittedAt': FieldValue.serverTimestamp(), 'type': 'COMPLAINT', 'status': 'NEW'},
      'hasComplaint': true,
      'hasFeedback': false,
    };
    try {
      await docRef.set(data, SetOptions(merge: true));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Complaint filed successfully!'), backgroundColor: kComplete));
      }
      await _fetchStatus();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to file complaint. Please try again.'), backgroundColor: kWarning));
      }
    }
  }

  Future<void> _showFeedbackDialog(BuildContext context) async {
    final existing = _status?.feedbackData;
    double rating = (existing?['rating'] as num?)?.toDouble() ?? 3.0;
    final feedbackController = TextEditingController(text: existing?['comment'] ?? '');
    final bookingId = widget.booking['id'] as String? ?? '';
    final userId = widget.booking['userId'] as String? ?? FirebaseAuth.instance.currentUser?.uid;
    final driverId = widget.booking['assignedDriver'] as String?;
    if (bookingId.isEmpty) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cannot submit: Booking ID is missing.')));
      return;
    }
    return showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(existing != null ? 'Update Feedback' : 'Add Feedback'),
          content: StatefulBuilder(builder: (context, setState) {
            return SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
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
                TextField(controller: feedbackController, maxLines: 4, decoration: const InputDecoration(hintText: 'Add your comments here...', border: OutlineInputBorder())),
              ]),
            );
          }),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
            ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: kPrimaryColor),
                onPressed: () async {
                  if (feedbackController.text.trim().isEmpty) {
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please provide feedback comments.')));
                    return;
                  }
                  await _submitFeedback(context, bookingId, userId, driverId, rating, feedbackController.text.trim());
                  if (context.mounted) Navigator.of(context).pop();
                },
                child: Text(existing != null ? 'Update' : 'Submit', style: const TextStyle(color: Colors.white)))
          ],
        );
      },
    );
  }

  Future<void> _showComplaintDialog(BuildContext context) async {
    final existing = _status?.complaintData;
    String? selectedCategory = existing?['category'] as String?;
    double rating = (existing?['rating'] as num?)?.toDouble() ?? 3.0;
    final complaintController = TextEditingController(text: existing?['details'] ?? '');
    final categories = ['Driver Behavior', 'Vehicle Condition', 'Punctuality', 'Other'];
    final bookingId = widget.booking['id'] as String? ?? '';
    final userId = widget.booking['userId'] as String? ?? FirebaseAuth.instance.currentUser?.uid;
    final driverId = widget.booking['assignedDriver'] as String?;
    if (bookingId.isEmpty) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cannot submit: Booking ID is missing.')));
      return;
    }

    return showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(existing != null ? 'Update Complaint' : 'File a Complaint'),
          content: StatefulBuilder(builder: (context, setState) {
            return SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Complaint Category *', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(spacing: 8.0, children: categories.map((category) {
                  return ChoiceChip(
                    label: Text(category),
                    selected: selectedCategory == category,
                    onSelected: (selected) => setState(() => selectedCategory = selected ? category : null),
                    selectedColor: kPrimaryColor,
                    labelStyle: TextStyle(color: selectedCategory == category ? Colors.white : Colors.black),
                  );
                }).toList()),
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
                TextField(controller: complaintController, maxLines: 4, decoration: const InputDecoration(hintText: 'Please describe the issue...', border: OutlineInputBorder())),
              ]),
            );
          }),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
            ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: kWarning),
                onPressed: () async {
                  if (selectedCategory == null) {
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a complaint category.')));
                    return;
                  }
                  if (complaintController.text.trim().isEmpty) {
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please describe the issue.')));
                    return;
                  }
                  await _submitComplaint(context, bookingId, userId, driverId, selectedCategory!, rating, complaintController.text.trim());
                  if (context.mounted) Navigator.of(context).pop();
                },
                child: Text(existing != null ? 'Update' : 'Submit', style: const TextStyle(color: Colors.white)))
          ],
        );
      },
    );
  }

  Widget _buildInfoRow(String title, String? value, {Color valueColor = const Color(0xFF2E3A59)}) {
    if (value == null || value == 'N/A' || value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
        const SizedBox(height: 4),
        Text(value, style: TextStyle(fontSize: 16, color: valueColor)),
        const Divider(height: 16),
      ]),
    );
  }

  void _viewDocument(BuildContext context, String docName) async {
    final String? base64Data = widget.booking['uploadedDocumentBase64'] as String?;
    if (base64Data != null && base64Data.isNotEmpty) {
      if (base64Data.startsWith('data:image')) {
        try {
          final pureBase64 = base64Data.split(',').last;
          final bytes = base64Decode(pureBase64);
          showDialog(
              context: context,
              builder: (ctx) => Dialog(
                    backgroundColor: Colors.transparent,
                    child: Stack(alignment: Alignment.center, children: [
                      Container(constraints: const BoxConstraints(maxHeight: 500), child: Image.memory(bytes, fit: BoxFit.contain)),
                      Positioned(top: 0, right: 0, child: IconButton(icon: const Icon(Icons.close, color: Colors.white, size: 30), onPressed: () => Navigator.of(ctx).pop())),
                    ]),
                  ));
        } catch (_) {
          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error displaying image.')));
        }
      } else {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Preview not supported for this file type. Only images can be viewed directly.')));
      }
    } else if (docName.startsWith('http')) {
      final uri = Uri.parse(docName);
      if (await canLaunchUrl(uri)) await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Document data not found.')));
    }
  }

  Widget _buildDownloadableInfoRow(BuildContext context, String title, String? docName) {
    if (docName == null || docName == 'N/A' || docName.trim().isEmpty) return _buildInfoRow(title, 'No Document Uploaded');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
        const SizedBox(height: 4),
        InkWell(
          onTap: () => _viewDocument(context, docName),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.description, color: kPrimaryColor, size: 20),
            const SizedBox(width: 8),
            Flexible(
                child: Text(docName,
                    style: const TextStyle(fontSize: 16, color: kPrimaryColor, decoration: TextDecoration.underline, fontWeight: FontWeight.w500),
                    overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 8),
            const Icon(Icons.visibility, color: kPrimaryColor, size: 18),
          ]),
        ),
        const Divider(height: 16),
      ]),
    );
  }

  // Builds the Approver Name & Details Row
  Widget _buildApprovedByInfoRow(UserDetails? approverDetails, dynamic approvalDateTime) {
    if (approvalDateTime == null) return const SizedBox.shrink();
    // This will display the Name if fetched, otherwise the ID (as seen in the image)
    final approverName = approverDetails?.name ?? 'Approver ID Missing'; 
    final approverPhoneNumber = approverDetails?.phoneNumber;
    
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: kApprovedColor.withOpacity(0.05), borderRadius: BorderRadius.circular(8), border: Border.all(color: kApprovedColor.withOpacity(0.3))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('APPROVAL DETAILS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: kApprovedColor)),
          const Divider(height: 12, color: Colors.transparent),
          Row(children: [
            const Icon(Icons.person_pin, size: 18, color: kApprovedColor),
            const SizedBox(width: 8),
            // FIX: Removed (Role: N/A)
            Expanded(child: Text('Approved By: $approverName ', style: const TextStyle(fontSize: 15, color: kPrimaryDarkColor, fontWeight: FontWeight.w500))),
            if (approverPhoneNumber != null && approverPhoneNumber.isNotEmpty)
              IconButton(
                  icon: const Icon(Icons.phone, size: 20, color: kPrimaryDarkColor),
                  onPressed: () async {
                    final phoneLaunchUri = Uri(scheme: 'tel', path: approverPhoneNumber);
                    if (await canLaunchUrl(phoneLaunchUri)) await launchUrl(phoneLaunchUri);
                  },
                  tooltip: 'Call Approver: $approverPhoneNumber'),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            const Icon(Icons.access_time_filled, size: 18, color: kApprovedColor),
            const SizedBox(width: 8),
            Expanded(child: Text('Date/Time: ${_formatDateTime(approvalDateTime)}', style: const TextStyle(fontSize: 15, color: kPrimaryDarkColor, fontWeight: FontWeight.w500))),
          ])
        ]),
      ),
    );
  }

  // Builds the Assigned Driver Name & Details Row
  Widget _buildDriverInfoRow(UserDetails? driverDetails, String? assignedDriverId) {
    // Only show if a driver was explicitly assigned (not 'N/A' or 'NO_DRIVER' placeholders)
    if (assignedDriverId == null || assignedDriverId.trim().isEmpty || assignedDriverId.toUpperCase() == 'N/A' || assignedDriverId.toUpperCase() == 'NO_DRIVER' || assignedDriverId.toUpperCase() == 'NO_DRIVER_REQUIRED') return const SizedBox.shrink();
    
    // This will display the Name if fetched, otherwise the ID (as seen in the image)
    final driverName = driverDetails?.name ?? assignedDriverId; 
    final driverPhoneNumber = driverDetails?.phoneNumber;
    
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.blueGrey.withOpacity(0.05), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.blueGrey.withOpacity(0.3))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('DRIVER ASSIGNMENT', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
          const Divider(height: 12, color: Colors.transparent),
          Row(children: [
            const Icon(Icons.person, size: 18, color: Colors.blueGrey),
            const SizedBox(width: 8),
            // FIX: Removed (Role: N/A)
            Expanded(child: Text('Assigned Driver: $driverName ', style: const TextStyle(fontSize: 15, color: kPrimaryDarkColor, fontWeight: FontWeight.w500))),
            if (driverPhoneNumber != null && driverPhoneNumber.isNotEmpty)
              IconButton(
                  icon: const Icon(Icons.phone, size: 20, color: kPrimaryDarkColor),
                  onPressed: () async {
                    final phoneLaunchUri = Uri(scheme: 'tel', path: driverPhoneNumber);
                    if (await canLaunchUrl(phoneLaunchUri)) await launchUrl(phoneLaunchUri);
                  },
                  tooltip: 'Call Driver: $driverPhoneNumber'),
          ])
        ]),
      ),
    );
  }

  // FIX 3: Prioritize rejecterName over rejectedBy ID/UID (and removed role display)
  Widget _buildRejectedByInfoRow(String? rejectedBy, dynamic rejectionDateTime) {
    final rejecterName = widget.booking['rejecterName'] ?? rejectedBy;
    if (rejecterName == null || rejecterName.trim().isEmpty || rejecterName.toUpperCase() == 'N/A') return const SizedBox.shrink();
    
    final rejecterDetails = _approverDetails; 
    
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: kWarning.withOpacity(0.05), borderRadius: BorderRadius.circular(8), border: Border.all(color: kWarning.withOpacity(0.3))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('REJECTION DETAILS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: kWarning)),
          const Divider(height: 12, color: Colors.transparent),
          Row(children: [
            const Icon(Icons.person_off, size: 18, color: kWarning), 
            const SizedBox(width: 8), 
            // FIX: Removed (Role: N/A)
            Expanded(child: Text('Rejected by: $rejecterName', style: const TextStyle(fontSize: 15, color: kWarning, fontWeight: FontWeight.w500)))
          ]),
          const SizedBox(height: 8),
          Row(children: [const Icon(Icons.access_time_filled, size: 18, color: kWarning), const SizedBox(width: 8), Expanded(child: Text('Date/Time: ${_formatDateTime(rejectionDateTime)}', style: const TextStyle(fontSize: 15, color: kWarning, fontWeight: FontWeight.w500)))]),
        ]),
      ),
    );
  }

  Widget _buildCancellationInfoRow(String? cancellationReason, dynamic cancellationDateTime) {
    if (cancellationReason == null || cancellationReason.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: kWarning.withOpacity(0.05), borderRadius: BorderRadius.circular(8), border: Border.all(color: kWarning.withOpacity(0.3))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('CANCELLATION DETAILS', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: kWarning)),
          const Divider(height: 12, color: Colors.transparent),
          Row(children: [const Icon(Icons.cancel, size: 18, color: kWarning), const SizedBox(width: 8), Expanded(child: Text('Reason: $cancellationReason', style: const TextStyle(fontSize: 15, color: kWarning, fontWeight: FontWeight.w500)))]),
          const SizedBox(height: 8),
          Row(children: [const Icon(Icons.access_time_filled, size: 18, color: kWarning), const SizedBox(width: 8), Expanded(child: Text('Date/Time: ${_formatDateTime(cancellationDateTime)}', style: const TextStyle(fontSize: 15, color: kWarning, fontWeight: FontWeight.w500)))]),
        ]),
      ),
    );
  }

  Widget _buildStatusTag(String status) {
    return Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), decoration: BoxDecoration(color: _statusColor(status), borderRadius: BorderRadius.circular(18)), child: Text(status, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: 0.8)));
  }

  Future<void> _cancelBooking(String bookingId, String reason) async {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    final bookingUserId = widget.booking['userId'] as String?;
    if (currentUserId == null || bookingUserId == null) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error: User/Booking ID missing. Cannot cancel.')));
      return;
    }
    final approvalStatusRef = FirebaseFirestore.instance.collection('approval_status').doc(bookingId);
    final cancellationData = {'status': 'CANCELLED', 'cancellationReason': reason, 'cancellationDateTime': FieldValue.serverTimestamp(), 'cancellationBy': currentUserId};
    try {
      final batch = FirebaseFirestore.instance.batch();
      // Need to find the correct staff ID for the booking in 'user' collection
      final userQuery = await FirebaseFirestore.instance.collection('user').where('uid', isEqualTo: bookingUserId).limit(1).get();
      if (userQuery.docs.isEmpty) {
         if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error: Cannot find user document to cancel booking.'), backgroundColor: kWarning));
         return;
      }
      final staffNoId = userQuery.docs.first.id;
      final userBookingRefCorrect = FirebaseFirestore.instance.collection('user').doc(staffNoId).collection('bookings').doc(bookingId);
      
      batch.update(userBookingRefCorrect, cancellationData);
      batch.set(approvalStatusRef, cancellationData, SetOptions(merge: true));
      await batch.commit();

      // Update local map for immediate view change without full rebuild
      widget.booking['status'] = 'CANCELLED'; // Use normalized status
      widget.booking['cancellationReason'] = reason;
      widget.booking['cancellationDateTime'] = Timestamp.now();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Booking successfully canceled. Status updated to CANCELLED.'), backgroundColor: kComplete));
        Navigator.of(context).pop(true); // Pop with result to trigger refresh in MyBooking2Page
      }
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to cancel booking. Please try again. Permission check?'), backgroundColor: kWarning));
    }
  }

  Future<void> _showCancelDialog(BuildContext context, String bookingId) async {
    String cancelReason = '';
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Cancel Booking'),
          content: SingleChildScrollView(
            child: ListBody(children: [
              const Text('Please provide a reason for cancellation:'),
              const SizedBox(height: 10),
              TextField(onChanged: (v) => cancelReason = v, maxLines: 3, decoration: const InputDecoration(hintText: 'Reason for cancellation', border: OutlineInputBorder())),
            ]),
          ),
          actions: [
            TextButton(child: const Text('No'), onPressed: () => Navigator.of(dialogContext).pop()),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: kWarning),
              child: const Text('Yes, Cancel'),
              onPressed: () async {
                if (cancelReason.trim().isEmpty) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cancellation reason is required.')));
                  return;
                }
                Navigator.of(dialogContext).pop();
                await _cancelBooking(bookingId, cancelReason.trim());
              },
            )
          ],
        );
      },
    );
  }

  Widget _buildActionButtons(BuildContext context, FeedbackComplaintStatus? status) {
    final statusText = (widget.booking['status'] as String? ?? 'UNKNOWN').toUpperCase();
    final bookingId = widget.booking['id'] ?? '';
    final bool alreadySubmitted = status != null && (status.hasFeedback || status.hasComplaint);

    if (statusText == 'PENDING' || statusText == 'APPROVED') {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: () => _showCancelDialog(context, bookingId),
          icon: const Icon(Icons.cancel_outlined, color: Colors.white),
          label: const Text('Cancel Booking', style: TextStyle(color: Colors.white)),
          style: ElevatedButton.styleFrom(backgroundColor: kWarning, padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
        ),
      );
    } else if ((statusText == 'COMPLETE' || statusText == 'COMPLETED') && !alreadySubmitted) {
      return Row(children: [
        Expanded(
            child: OutlinedButton(onPressed: () => _showFeedbackDialog(context), style: OutlinedButton.styleFrom(foregroundColor: kComplete, side: const BorderSide(color: kComplete), padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), child: const Text('Add Feedback'))),
        const SizedBox(width: 10),
        Expanded(
            child: ElevatedButton.icon(
                onPressed: () => _showComplaintDialog(context),
                icon: const Icon(Icons.warning_amber_rounded, color: Colors.white),
                label: const Text('Complain', style: TextStyle(color: Colors.white)),
                style: ElevatedButton.styleFrom(backgroundColor: kWarning, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))))),
      ]);
    } else if ((statusText == 'COMPLETE' || statusText == 'COMPLETED') && alreadySubmitted) {
      final type = status.hasComplaint ? 'COMPLAINT' : 'FEEDBACK';
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: () {
            if (status.hasComplaint) {
              _showComplaintDialog(context);
            } else {
              _showFeedbackDialog(context);
            }
          },
          icon: const Icon(Icons.edit_note, color: Colors.white),
          label: Text('View/Update Your $type', style: const TextStyle(color: Colors.white)),
          style: ElevatedButton.styleFrom(backgroundColor: kComplete, padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildSubmittedFeedbackComplaint(FeedbackComplaintStatus status) {
    if (!status.hasFeedback && !status.hasComplaint) return const SizedBox.shrink();
    final isFeedback = status.hasFeedback;
    final data = isFeedback ? status.feedbackData : status.complaintData;
    if (data == null) return const SizedBox.shrink();
    final typeText = isFeedback ? 'FEEDBACK' : 'COMPLAINT';
    final color = isFeedback ? kPrimaryColor : kWarning;
    final submittedAt = data['submittedAt'];
    final formattedDate = _formatComplaintDateTime(submittedAt);
    final commentText = isFeedback ? (data['comment'] ?? 'No comments provided.') : (data['details'] ?? 'No details provided.');
    final List<Widget> detailWidgets = [];

    if (!isFeedback) {
      final category = data['category'] ?? 'N/A';
      final double rating = (data['rating'] as num?)?.toDouble() ?? 0.0;
      detailWidgets.addAll([
        const SizedBox(height: 4),
        const Text('Category:', style: TextStyle(fontSize: 15, color: Color(0xFF8B97A6))),
        const SizedBox(height: 4),
        Row(children: [const Icon(Icons.category, size: 16, color: kPrimaryColor), const SizedBox(width: 5), Text(category, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: kPrimaryDarkColor))]),
        const SizedBox(height: 12),
        const Text('Driver Rating:', style: TextStyle(fontSize: 15, color: Color(0xFF8B97A6))),
        const SizedBox(height: 4),
        Row(children: [const Icon(Icons.star_rate, size: 16, color: kPending), const SizedBox(width: 5), Text('$rating / 5.0', style: const TextStyle(fontSize: 15))]),
        const SizedBox(height: 12),
      ]);
    } else {
      final double rating = (data['rating'] as num?)?.toDouble() ?? 0.0;
      detailWidgets.addAll([
        const SizedBox(height: 4),
        const Text('Rating:', style: TextStyle(fontSize: 15, color: Color(0xFF8B97A6))),
        const SizedBox(height: 4),
        Row(children: [const Icon(Icons.star_rate, size: 16, color: kPending), const SizedBox(width: 5), Text('$rating / 5.0', style: const TextStyle(fontSize: 15))]),
        const SizedBox(height: 12),
      ]);
    }

    detailWidgets.addAll([
      const Text('Comment:', style: TextStyle(fontSize: 15, color: Color(0xFF8B97A6))),
      const SizedBox(height: 4),
      Text(commentText, style: const TextStyle(fontSize: 16, color: Color(0xFF2E3A59))),
      const SizedBox(height: 12),
      const Text('Submitted On:', style: TextStyle(fontSize: 15, color: Color(0xFF8B97A6))),
      const SizedBox(height: 4),
      Row(children: [const Icon(Icons.access_time, size: 16, color: Color(0xFF8B97A6)), const SizedBox(width: 5), Text(formattedDate, style: const TextStyle(fontSize: 15))]),
    ]);

    return Container(
      margin: const EdgeInsets.only(top: 20, bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: color.withOpacity(0.05), borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withOpacity(0.3))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: () => setState(() => _isFeedbackComplaintVisible = !_isFeedbackComplaintVisible),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('Your Submitted $typeText', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)), Icon(_isFeedbackComplaintVisible ? Icons.expand_less : Icons.expand_more, color: color, size: 24)]),
        ),
        if (_isFeedbackComplaintVisible) ...[
          const Divider(height: 16, thickness: 1.0, color: Color(0xFFE9EDF3)),
          ...detailWidgets
        ]
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
    final status = (booking['status'] as String? ?? 'UNKNOWN').toUpperCase();
    final showApprovedDetails = status == 'APPROVED' || status == 'COMPLETE' || status == 'COMPLETED';
    final showRejectedDetails = status == 'REJECTED';
    final showCancellationDetails = status == 'CANCELED' || status == 'CANCELLED';
    final String assignedDriver = booking['assignedDriver'] ?? 'N/A';
    final approvalDateTime = booking['approvalDateTime'];
    final String rejectedBy = booking['rejectedBy'] ?? 'N/A';
    final rejectionDateTime = booking['rejectionDateTime'];
    final String? estimatedKm = booking['estimatedKm'] as String?;
    final String? cancellationReason = booking['cancellationReason'] as String?;
    final cancellationDateTime = booking['cancellationDateTime'];
    
    // Use fields from the Booking object for display (which were correctly loaded in Booking.fromFirestore)
    // FINAL FIX: Read explicit keys from the map
    final vehicleType = booking['vehicleType'] ?? booking['vehicle'] ?? 'N/A';
    final vehicleModel = booking['vehicleModel'] ?? booking['model'] ?? 'N/A';
    final plateNumber = booking['vehiclePlate'] ?? booking['plate'] ?? 'N/A';
    
    // Consolidate vehicle info to just Model (Plate Number)
    String consolidatedVehicleInfo;
    if (vehicleModel != 'N/A') {
        // FINAL CONSOLIDATED FORMAT: Vehicle Model (Plate Number)
        consolidatedVehicleInfo = '$vehicleModel (${plateNumber ?? 'N/A'})';
    } else {
        // Fallback: Just the plate number
        consolidatedVehicleInfo = plateNumber; 
    }

    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kPrimaryColor,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white), onPressed: () => Navigator.pop(context)),
        title: const Text('Booking Details', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: SafeArea(
          child: SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Center(child: Padding(padding: const EdgeInsets.only(bottom: 20.0), child: _buildStatusTag(status))),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: const Offset(0, 3))]),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Vehicle Booking Information', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kPrimaryColor)),
                    const SizedBox(height: 16),
                    if (_isLoadingUserDetails)
                      const Center(child: Padding(padding: EdgeInsets.all(10.0), child: CircularProgressIndicator(color: kPrimaryColor)))
                    else if (showApprovedDetails) ...[
                      // Displays Approver Name
                      _buildApprovedByInfoRow(_approverDetails, approvalDateTime),
                      // Displays Assigned Driver Name
                      if (assignedDriver.toUpperCase() != 'N/A' && assignedDriver.toUpperCase() != 'NO_DRIVER_REQUIRED' && assignedDriver.toUpperCase() != 'NO_DRIVER') 
                          _buildDriverInfoRow(_driverDetails, assignedDriver),
                    ],
                    // FIX: Uses updated logic to show rejecter name
                    if (showRejectedDetails) _buildRejectedByInfoRow(rejectedBy, rejectionDateTime),
                    
                    if (showCancellationDetails) _buildCancellationInfoRow(cancellationReason, cancellationDateTime),
                    
                    _buildInfoRow('Booking ID', booking['id'] ?? 'N/A'),
                    
                    // FINAL FIX 4: Consolidated Vehicle Model and Plate Number Display
                    _buildInfoRow('Vehicle Model (Plate Number)', consolidatedVehicleInfo),
                    
                    _buildInfoRow('Pick-Up Date & Time', _formatDateTime(booking['pickupDate'] ?? booking['pickupDateTime'])),
                    _buildInfoRow('Return Date & Time', _formatDateTime(booking['returnDate'] ?? booking['returnDateTime'])),
                    _buildInfoRow('Number of Pax', (booking['pax'] ?? 0).toString()),
                    _buildInfoRow('Require Driver', (booking['requireDriver'] == true ? 'Yes' : 'No')),
                    _buildInfoRow('Destination', booking['destination'] as String?),
                    _buildInfoRow('Pick-Up Location', booking['pickupLocation'] as String?),
                    _buildInfoRow('Return Location', booking['returnLocation'] as String?),
                    if (estimatedKm != null && estimatedKm.isNotEmpty) _buildInfoRow('Estimated Distance (Road)', estimatedKm),
                    _buildInfoRow('Purpose of Booking', booking['purpose'] as String?),
                    _buildDownloadableInfoRow(context, 'Supported Document', booking['uploadedDocName'] ?? booking['uploadedDocumentName']),
                    if (status == 'REJECTED' && booking['rejectionReason'] != null) _buildInfoRow('Rejection Reason', booking['rejectionReason'], valueColor: kWarning),
                  ]),
                ),
                const SizedBox(height: 30),
                if (_isLoadingStatus)
                  const Center(child: Padding(padding: EdgeInsets.all(20.0), child: CircularProgressIndicator(color: kPrimaryColor)))
                else if (_status != null)
                  _buildSubmittedFeedbackComplaint(_status!),
              ]))),
      bottomNavigationBar: Padding(padding: const EdgeInsets.all(16.0), child: _isLoadingStatus ? const SizedBox.shrink() : _buildActionButtons(context, _status)),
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
  
  // FIXED: Fetching Requester Name and Department for Super Calendar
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
                    .where('uid', whereIn: chunk) // Search by the UID field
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
            booking.status == 'CANCELLED') { 
          continue;
        }

        final userData = userMap[booking.userId];
        
        // Map actual name and department from the screenshot fields
        final requesterName = userData?['name'] ?? 'User ID: ${booking.userId}';
        final requesterDept = userData?['departmentName'] ?? 'N/A'; // <-- Fetched Department
        
        final superBooking = SuperBooking(
          booking: booking,
          requesterName: requesterName,
          requesterDepartment: requesterDept, // <-- Set Department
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

  // FIXED: My Bookings Fetching Logic (Now correctly handles Staff No mapping)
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

  // FIX: Passing the entire Firestore Document data map to BookingDetailsPage 
  // to ensure all the approved/assigned names are immediately available.
  void _navigateToBookingDetails(Booking booking) async {
    
    // CRITICAL: Fetch the entire raw document data to pass pre-populated names
    // This assumes the booking ID in the Booking object is correct.
    final userQuery = await FirebaseFirestore.instance.collection('user').where('uid', isEqualTo: booking.userId).limit(1).get();
    if (userQuery.docs.isEmpty) return;
    final staffNoId = userQuery.docs.first.id;
    final docSnap = await FirebaseFirestore.instance.collection('user').doc(staffNoId).collection('bookings').doc(booking.bookingId).get();
    
    // Use the fetched map, or fallback to the already collected data if fetch fails
    final Map<String, dynamic> rawBookingMap = docSnap.data() ?? {
        'id': booking.bookingId,
        'userId': booking.userId, 
        'vehicle': booking.vehicleType, 
        'plate': booking.vehiclePlate,
        'status': booking.status,
        'pickupDateTime': booking.pickupDateTime.toIso8601String(), 
        'returnDateTime': booking.returnDateTime.toIso8601String(), 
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
        'assignedDriver': booking.assignedDriver, 
        'approvalDateTime': booking.approvalDateTime, 
        'approvedBy': booking.approvedBy, 
        'rejectionReason': booking.rejectionReason,
        'rejectedBy': booking.rejectedBy,
        'rejectionDateTime': booking.rejectionDateTime,
        'cancellationReason': booking.cancellationReason, 
        'cancellationDateTime': booking.cancellationDateTime,
        'rejecterName': booking.rejecterName, // Ensure rejecterName is passed if in the Booking object
    };
    
    // Ensure the ID is available for BookingDetailsPage
    rawBookingMap['id'] = booking.bookingId; 
    
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => BookingDetailsPage(booking: rawBookingMap)),
    ).then((result) {
        // Refresh bookings when returning from BookingDetailsPage after a cancellation
        if (result == true || result == null) { 
            if (_pageController.hasClients) {
                final month = _monthForPage(_pageController.page?.round() ?? 120);
                _fetchBookings(month).then((_) {
                  if (_isMyCalendarActive) {
                      _bookingsForSelectedDateMy = _bookingsByDayMy[_selectedDateMy?.day];
                  }
                }); 
                _fetchSuperBookings(month).then((_) {
                  if (!_isMyCalendarActive) {
                      _bookingsForSelectedDateSuper = _bookingsByDaySuper[_selectedDateSuper?.day];
                  }
                });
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

  // CORRECTED _buildCalendarToggle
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
        final isRejectedOrCanceled = hasBookings && bookingsForDay.any((b) => getStatus(b) == 'REJECTED' || getStatus(b) == 'CANCELLED'); // Check for CANCELLED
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
        else if (isHoliday || isRejectedOrCanceled) { // Includes CANCELLED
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
  
  // Builds Super Calendar details, now with Requester Name and Department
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
        crossAxisAlignment: CrossAxisAlignment.start, 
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
                          // Displays Requester Name
                          Text(b.requesterName, style: const TextStyle(fontWeight: FontWeight.w600, color: kPrimaryDarkColor)), 
                          const SizedBox(height: 4),
                          // Displays Requester Department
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
        crossAxisAlignment: CrossAxisAlignment.start, // Added for alignment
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
    // This logic calculates the required height dynamically to avoid overflow warnings
    final month = _monthForPage(_pageController.hasClients ? _pageController.page?.round() ?? 120 : 120);
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    final firstWeekday = DateTime(month.year, month.month, 1).weekday % 7;
    final rows = ((firstWeekday + daysInMonth + 6) ~/ 7);
    final screenW = MediaQuery.of(context).size.width;
    final horizontalPaddingAndMargin = 12.0 * 2 + 12.0 * 2; // from PageView margin and padding 
    final availableWidth = screenW - horizontalPaddingAndMargin;
    final totalCrossSpacing = 8.0 * (7 - 1);                                                                                              
    final cellWidth = (availableWidth - totalCrossSpacing) / 7.0;
    
    final cellHeight = cellWidth * 1.0; 
    
    final headerHeight = 44.0; // Estimate for _monthHeader
    final weekHeaderHeight = 28.0; // Estimate for _weekHeader
    final verticalGaps = 8.0 + 8.0; // Gaps between widgets in the column
    final gridSpacing = 8.0 * (rows > 0 ? (rows - 1) : 0);
    final totalHeight = headerHeight + weekHeaderHeight + verticalGaps + (rows * cellHeight) + gridSpacing;
    
    return totalHeight + 12.0; // Add a small buffer
  }
}