import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

// =========================================================
// 1. DATA MODELS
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

// =========================================================
// 2. CONSTANTS & UTILS
// =========================================================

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

Color _statusColor(String? status) {
  switch (status?.toUpperCase()) {
    case 'PENDING': return kPending;
    case 'APPROVED': return kPrimaryColor;
    case 'COMPLETED': return kCompletedColor;
    case 'REJECTED': return kRejectColor;
    case 'HOLIDAY': return kWarning;
    case 'ASSIGNED': return kApproveColor;
    default: return Colors.grey;
  }
}

String _formatTimeFromObject(DateTime? dt) {
  if (dt == null) return '';
  return DateFormat('hh:mm a').format(dt);
}

enum CallOption { admin }

class AppActions {
  static const String adminPhoneNumber = '0322221111';

  static Future<void> callNumber(String phoneNumber) async {
    final Uri launchUri = Uri(scheme: 'tel', path: phoneNumber);
    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri);
    } else {
      print('Could not launch $phoneNumber');
    }
  }

  static Future<void> callAdmin() async {
    await callNumber(adminPhoneNumber);
  }
}

// =========================================================
// 3. MAIN PAGE: AppBookingDetailPage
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

  // --- UPDATED: Available Vehicles Matching VBookingPage ---
  final List<Map<String, String>> availableVehicles = [
    {'plate': 'BNM7729', 'type': 'Car', 'model': 'Toyota Alphard'}, // 7 Seater
    {'plate': 'VNH6542', 'type': 'Car', 'model': 'Toyota Camry'},   // 5 Seater
    {'plate': 'WWJ6735', 'type': 'Van', 'model': 'Toyota Hiace'},   // 10 Seater
    {'plate': 'BRU4484', 'type': 'Van', 'model': 'Nissan Urvan'},   // 14 Seater
    {'plate': 'ABC4567', 'type': 'Bus', 'model': 'Hino S\'elega'},  // 44 Seater
  ];

  // --- UPDATED: Available Drivers Restricted ---
  // Key = Firestore ID (or value to save), Value = Display Name
  final List<Map<String, String>> availableDrivers = [
    {'id': 'p8esfUAUUoNdBko3DNGdm9uAPzu2', 'name': 'Dedicated Driver (p8es...)'},
  ];

  String _formatVehicle(Map<String, String> v) => '${v['model']} (${v['plate']})';

  @override
  void initState() {
    super.initState();
    _parseBookingData();
    _fetchRequesterDetails();
  }

  Future<void> _fetchRequesterDetails() async {
    final String userId = widget.bookingDetails['userId'] ?? '';
    
    if (userId.isEmpty) {
      setState(() {
        _requesterDisplayName = 'Unknown';
        _requesterDepartment = 'N/A';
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
        });
      } else {
        setState(() {
          _requesterDisplayName = userId; 
          _requesterDepartment = 'N/A';
        });
      }
    } catch (e) {
      print("Error fetching user details: $e");
      setState(() {
        _requesterDisplayName = userId;
        _requesterDepartment = 'N/A';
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

    String resolvedStatus = raw['status']?.toUpperCase() ?? 'PENDING';
    final bool isApprovedOrAssigned = resolvedStatus == 'ASSIGNED' || resolvedStatus == 'APPROVED';

    bookingData = {
      'bookingId': raw['docId'] ?? raw['bookingId'] ?? 'N/A',
      'userId': raw['userId'] ?? '', // IMPORTANT: Needed for Firestore update path
      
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
      'uploadedDocName': raw['uploadedDocName'] ?? 'N/A',
      
      'status': resolvedStatus,
      'driverName': raw['assignedDriver'] ?? (isApprovedOrAssigned ? 'N/A' : null),
      'rejectionReason': raw['rejectionReason'],
      'approvedBy': raw['approvedBy'] ?? (isApprovedOrAssigned ? 'N/A' : null),
      'approvalDateTime': formatDate(raw['approvalDateTime']),
    };
  }

  void _onCallOptionSelected(BuildContext context, CallOption result) {
    if (result == CallOption.admin) AppActions.callAdmin();
  }
  
  Future<void> _launchDownloadUrl(String docName) async {
    final String encodedUrl = Uri.encodeComponent(kDummyPdfUrl);
    final Uri launchUri = Uri.parse('$kDownloadBaseUrl$encodedUrl');

    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri, mode: LaunchMode.externalApplication); 
    } else {
      print('Could not launch $launchUri');
    }
  }

  Widget _buildPhoneIconButton() {
    return PopupMenuButton<CallOption>(
      onSelected: (result) => _onCallOptionSelected(context, result),
      itemBuilder: (BuildContext context) => <PopupMenuEntry<CallOption>>[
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
      color: Colors.white,
      elevation: 8,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Icon(Icons.phone_rounded, color: Colors.grey.shade400, size: 24),
      ),
    );
  }

  // =========================================================
  // LOGIC: REJECT DIALOG (With Firestore Update)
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
              validator: (value) {
                if (value == null || value.trim().isEmpty) return 'Reason cannot be empty.';
                return null;
              },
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
                  // Perform Firestore Update
                  try {
                    String bookingId = bookingData['bookingId'];
                    String userId = bookingData['userId']; // Requester's ID

                    await FirebaseFirestore.instance
                        .collection('user')
                        .doc(userId)
                        .collection('bookings')
                        .doc(bookingId)
                        .update({
                          'status': 'REJECTED',
                          'rejectionReason': reasonController.text,
                          'rejectedBy': FirebaseAuth.instance.currentUser?.uid ?? 'Admin',
                          'rejectionDateTime': FieldValue.serverTimestamp(),
                        });
                    
                    Navigator.pop(dialogContext); // Close dialog
                    _showConfirmationDialog(
                      title: 'Booking Rejected',
                      content: 'The booking has been successfully rejected.',
                    );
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

  // =========================================================
  // LOGIC: APPROVE DIALOG (With Auto-Select & Firestore Update)
  // =========================================================
  Future<void> _showApproveDialog() async {
    final bool needsDriver = bookingData['requireDriver'] == true;
    final formKey = GlobalKey<FormState>();

    // 1. Get Requested Info
    final String requestedPlate = bookingData['plate'] ?? '';
    
    // 2. Logic: Auto-Choose the vehicle that the requester applied for
    // We check if the requested plate exists in our allowed list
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

    // 3. Logic: Driver selection
    // Default to "No Driver" unless specifically set, but logic below handles dropdown
    String? selectedDriverId = needsDriver ? null : 'NO_DRIVER'; 

    final carChangeReasonController = TextEditingController();
    final noDriverReasonController = TextEditingController();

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
                      // --- VEHICLE DROPDOWN ---
                      DropdownButtonFormField<String>(
                        decoration: const InputDecoration(
                          labelText: 'Select a Vehicle',
                          border: OutlineInputBorder(),
                          hintText: 'Select a vehicle',
                          suffixIcon: Icon(Icons.directions_car_filled),
                        ),
                        value: selectedPlate, // Pre-selected here
                        items: availableVehicles.map((v) {
                          return DropdownMenuItem(
                            value: v['plate'],
                            child: Text('${v['model']} (${v['plate']})'),
                          );
                        }).toList(),
                        onChanged: (value) => setState(() => selectedPlate = value),
                        validator: (value) => value == null ? 'Please select a vehicle.' : null,
                      ),
                      
                      const SizedBox(height: 10),

                      // If admin changes the car from what was requested
                      if (selectedPlate != initialSelectedPlate && selectedPlate != null)
                        TextFormField(
                          controller: carChangeReasonController,
                          decoration: const InputDecoration(
                            labelText: 'Reason for Vehicle Change',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.edit_note),
                          ),
                          // Optional: Make it required or optional based on preference
                          // validator: (value) => value == null || value.trim().isEmpty ? 'Reason required.' : null,
                          maxLines: 2,
                        ),
                        
                      if (needsDriver) ...[
                        const SizedBox(height: 20),
                        // --- DRIVER DROPDOWN (Restricted List) ---
                        DropdownButtonFormField<String>(
                          decoration: const InputDecoration(
                            labelText: 'Select a Driver',
                            border: OutlineInputBorder(),
                            hintText: 'Select driver',
                            suffixIcon: Icon(Icons.person_pin),
                          ),
                          value: selectedDriverId,
                          items: [
                             const DropdownMenuItem(value: 'NO_DRIVER', child: Text('No Driver')),
                            ...availableDrivers.map((d) => DropdownMenuItem(
                                value: d['id'], 
                                child: Text(d['name']!)
                            )).toList(),
                          ],
                          onChanged: (value) => setState(() => selectedDriverId = value),
                          validator: (value) => value == null ? 'Required.' : null,
                        ),
                        
                        if (selectedDriverId == 'NO_DRIVER') ...[
                          const SizedBox(height: 10), 
                          TextFormField(
                            controller: noDriverReasonController,
                            decoration: const InputDecoration(
                              labelText: 'Reason for No Driver',
                              border: OutlineInputBorder(),
                            ),
                            validator: (value) => value == null || value.trim().isEmpty ? 'Required.' : null,
                            maxLines: 2,
                          ),
                        ],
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
                  style: ElevatedButton.styleFrom(backgroundColor: kApproveColor),
                  onPressed: () async {
                    if (formKey.currentState!.validate()) {
                      try {
                        // Find full vehicle object for saving
                        final vehicleObj = availableVehicles.firstWhere((v) => v['plate'] == selectedPlate);
                        
                        String bookingId = bookingData['bookingId'];
                        String userId = bookingData['userId'];

                        // Prepare update data
                        Map<String, dynamic> updateData = {
                          'status': 'APPROVED', // Change status to Approved
                          'vehiclePlate': vehicleObj['plate'],
                          'vehicleModel': vehicleObj['model'],
                          'assignedDriver': selectedDriverId == 'NO_DRIVER' ? 'No Driver' : selectedDriverId, 
                          'approvedBy': FirebaseAuth.instance.currentUser?.uid ?? 'Admin',
                          'approvalDateTime': FieldValue.serverTimestamp(),
                        };
                        
                        // Add reason notes if applicable
                        if (carChangeReasonController.text.isNotEmpty) {
                            updateData['vehicleChangeReason'] = carChangeReasonController.text;
                        }
                        if (noDriverReasonController.text.isNotEmpty) {
                            updateData['noDriverReason'] = noDriverReasonController.text;
                        }

                        // Execute Firestore Update
                        await FirebaseFirestore.instance
                            .collection('user')
                            .doc(userId)
                            .collection('bookings')
                            .doc(bookingId)
                            .update(updateData);

                        Navigator.pop(dialogContext); // Close Dialog
                        _showConfirmationDialog(
                          title: 'Booking Approved',
                          content: 'Booking has been approved. Status updated for Requester.', 
                        );

                      } catch (e) {
                         ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error approving: $e')));
                      }
                    }
                  },
                  child: const Text('Approve Booking', style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          }
        );
      },
    );
  }
  
  Future<void> _handleCompleteBooking() async {
    try {
        String bookingId = bookingData['bookingId'];
        String userId = bookingData['userId'];

        await FirebaseFirestore.instance
            .collection('user')
            .doc(userId)
            .collection('bookings')
            .doc(bookingId)
            .update({
              'status': 'COMPLETED',
              'completedBy': FirebaseAuth.instance.currentUser?.uid ?? 'Admin',
              'completionDateTime': FieldValue.serverTimestamp(),
            });

        await _showConfirmationDialog(
          title: 'Booking Completed',
          content: 'The booking has now been marked as completed.',
        );
    } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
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
              Navigator.pop(context); // Return to list
            },
            child: const Text('OK'),
          )
        ],
      ),
    );
  }

  Widget _buildApproverHeader(String? pickupDate, String? status) {
    final dateParts = (pickupDate ?? 'N/A • N/A').split('•');
    final date = dateParts[0].trim();
    final time = dateParts.length > 1 ? dateParts[1].trim() : '';
    
    final String currentStatus = (status?.toUpperCase() ?? 'N/A');
    final Color statusColor = _statusColor(currentStatus);

    Widget statusTag = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: statusColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(currentStatus, style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.bold)),
    );
    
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
                    statusTag, 
                    const SizedBox(width: 8),
                    _buildPhoneIconButton(), 
                ],
              ),
            ],
          ),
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
    
    final bool showApprovalInfo = (currentStatus == 'APPROVED' || currentStatus == 'COMPLETED' || currentStatus == 'ASSIGNED');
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
                    if (showApprovalInfo) 
                      _buildApprovedByInfoRow(
                        bookingData['approvedBy'], 
                        bookingData['approvalDateTime'],
                      ),
                    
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
                    _buildInfoRow('Purpose of Booking', bookingData['purpose']),
                    
                    _buildDownloadableInfoRow('Supported Document', bookingData['uploadedDocName']),
                    
                    if (showAssignedDriver)
                      _buildInfoRow('Assigned Driver', bookingData['driverName']),
                    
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
  
  Widget _buildEditableInfoRow(String title, String? model, String? plate) {
    final String modelValue = model ?? 'N/A';
    final String plateValue = plate ?? 'N/A';
    final String value = '$modelValue ($plateValue)';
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

  Widget _buildApproverActionButtons() {
    final String currentStatus = (bookingData['status']?.toUpperCase() ?? 'PENDING');
    final bool showPendingActions = currentStatus == 'PENDING';
    final bool showApprovedActions = currentStatus == 'APPROVED' || currentStatus == 'ASSIGNED';

    if (showPendingActions) {
      return Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              icon: const Icon(Icons.check_circle, size: 18),
              label: const Text('Approve'),
              onPressed: _showApproveDialog,
              style: ElevatedButton.styleFrom(
                backgroundColor: kApproveColor,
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
    
    if (showApprovedActions) {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          icon: const Icon(Icons.event_available, size: 18),
          label: const Text('Complete Booking'),
          onPressed: _handleCompleteBooking,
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
       if(title != 'Department' && title != 'Requester') {
         return const SizedBox.shrink();
       }
    }
    final displayValue = (value == null || value.isEmpty) ? 'N/A' : value;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF8B97A6))),
          const SizedBox(height: 4),
          Text(displayValue, style: const TextStyle(fontSize: 16, color: Color(0xFF2E3A59))),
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
                Expanded(child: Text('Approved by: $approvedBy', style: const TextStyle(fontSize: 15, color: kApproveColor, fontWeight: FontWeight.w500))),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.access_time_filled, size: 18, color: kApproveColor),
                const SizedBox(width: 8),
                Expanded(child: Text('Date/Time: ${approvalDateTime ?? 'N/A'}', style: const TextStyle(fontSize: 15, color: kApproveColor, fontWeight: FontWeight.w500))),
              ],
            ),
          ],
        ),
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
}

// =========================================================================
// 4. SUPER CALENDAR WIDGET
// =========================================================================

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

  // --- FIREBASE FETCH + FILTER ---
  Future<void> _fetchSuperBookings(DateTime month) async {
    if (!mounted) return;
    setState(() => _isLoadingSuper = true);

    try {
      final startOfMonth = DateTime(month.year, month.month, 1);
      final endOfMonth = DateTime(month.year, month.month + 1, 0).add(const Duration(hours: 23, minutes: 59, seconds: 59));
      
      final startFilter = startOfMonth.toIso8601String().substring(0, 10);
      final endFilter = endOfMonth.toIso8601String(); 

      // 1. Fetch from Collection Group
      final snapshot = await FirebaseFirestore.instance
          .collectionGroup('bookings')
          .where('pickupDateTime', isGreaterThanOrEqualTo: startFilter) 
          .where('pickupDateTime', isLessThanOrEqualTo: endFilter)
          .get();

      final newBookingsByDay = <int, List<SuperBooking>>{};
      final userIds = <String>{};
      final validDocs = <QueryDocumentSnapshot<Map<String, dynamic>>>[];

      // 2. Filter & Collect Users
      for (var doc in snapshot.docs) {
        final data = doc.data();
        final status = (data['status'] as String? ?? 'PENDING').toUpperCase();

        if (status == 'REJECTED' || status == 'COMPLETED' || status == 'HOLIDAY' || status == 'CANCELED') {
           continue; 
        }

        validDocs.add(doc);
        final uid = data['userId'] as String?;
        if (uid != null && uid.isNotEmpty) userIds.add(uid);
      }

      // 3. Fetch User Info 
      Map<String, dynamic> userDetails = {};
      if (userIds.isNotEmpty) {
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

      // 4. Map to Objects
      for (var doc in validDocs) {
        final booking = Booking.fromFirestore(doc.data());
        final userData = userDetails[booking.userId];
        
        final name = userData?['name'] ?? booking.userId; 
        final dept = userData?['department'] ?? 'N/A';

        final superB = SuperBooking(
          booking: booking,
          requesterName: name,
          requesterDepartment: dept,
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
      print("Error fetching super calendar: $e");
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
      height: 600, 
      decoration: BoxDecoration(
        color: kBackgroundColor,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
            SizedBox(
              height: 380,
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
            Expanded(child: SingleChildScrollView(child: _buildSuperCalendarDetails())),
        ],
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
            final isPending = bookings.any((b) => b.booking.status == 'PENDING');
            final isApproved = bookings.any((b) => b.booking.status == 'APPROVED' || b.booking.status == 'ASSIGNED');
            
            if (isPending) {
                borderColor = kPending;
                borderWidth = 2.0;
            } else if (isApproved) {
                borderColor = kPrimaryColor;
                borderWidth = 2.0;
            }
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
      return const Padding(padding: EdgeInsets.all(16.0), child: Center(child: Text("Select a date to see pending/approved bookings", style: TextStyle(color: Colors.grey))));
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
                  _buildDetailRow(Icons.person_outline, 'Requester:', '${sb.requesterName} (${sb.requesterDepartment})'),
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