import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:smartbooking/AppDash.dart';
import 'package:smartbooking/AppHistory.dart';
import 'package:smartbooking/approval.dart'; // For navigation
import 'package:intl/intl.dart'; // To format the date

// --- Brand Guideline Colors ---
const Color kPrimaryColor = Color(0xFF007DC5);
const Color kBackgroundColor = Color(0xFFF5F5F5);
const Color kRejectColor = Color(0xFFdc3545); // For Complaint highlighting
const Color kPrimaryDarkColor = Color.fromARGB(255, 24, 42, 94); // For Feedback highlighting

class ComfeedPage extends StatefulWidget {
  const ComfeedPage({super.key});

  @override
  State<ComfeedPage> createState() => _ComfeedPageState();
}

class _ComfeedPageState extends State<ComfeedPage> {
  final int _currentIndex = 3;
  
  // *** SEARCH IMPLEMENTATION ***
  bool _isSearching = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim();
      });
    });
  }
  
  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onTabTapped(int index) {
    if (index == _currentIndex) return;

    switch (index) {
      case 0: // Home
        Navigator.pushReplacement(
            context, MaterialPageRoute(builder: (context) => const AppDash()));
        break;
      case 1: // List Booking
        Navigator.pushReplacement(context,
            MaterialPageRoute(builder: (context) => const ApprovalPage()));
        break;
      case 2: // History
        Navigator.pushReplacement(context,
            MaterialPageRoute(builder: (context) => const AppHistoryPage()));
        break;
      case 3:
        break;
    }
  }

  final String _collectionName = 'feedback_complaint'; 

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4, 
      child: Scaffold(
        backgroundColor: kBackgroundColor,
        appBar: AppBar(
          title: _isSearching
            ? TextField(
                controller: _searchController,
                style: const TextStyle(color: Colors.white),
                cursorColor: Colors.white,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search Booking ID, Details, Driver ID...', 
                  hintStyle: TextStyle(color: Colors.white70, fontStyle: FontStyle.italic),
                  border: InputBorder.none,
                ),
                onSubmitted: (_) {
                  FocusScope.of(context).unfocus();
                },
              )
            : const Text('Complaints & Feedback'),
          
          backgroundColor: kPrimaryColor,
          foregroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: Icon(
              _isSearching ? Icons.arrow_back : Icons.arrow_back_ios_new_rounded, 
              color: Colors.white
            ),
            onPressed: () {
              if (_isSearching) {
                setState(() {
                  _isSearching = false;
                  _searchController.clear();
                  _searchQuery = '';
                  FocusScope.of(context).unfocus();
                });
              } else {
                Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const AppDash()));
              }
            },
          ),
          actions: [
            IconButton(
              icon: Icon(_isSearching ? Icons.close : Icons.search),
              onPressed: () {
                setState(() {
                  if (_isSearching) {
                    _searchController.clear();
                    _searchQuery = '';
                    _isSearching = false;
                    FocusScope.of(context).unfocus();
                  } else {
                    _isSearching = true;
                  }
                });
              },
            ),
          ],
          bottom: const TabBar(
            isScrollable: false,
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(text: 'All'),
              Tab(text: 'Complaint'),
              Tab(text: 'Feedback'),
              Tab(text: 'Rating'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _AllFeedbackView(collectionName: _collectionName, searchQuery: _searchQuery),
            _ComplaintFeedbackFilteredView(collectionName: _collectionName, filterType: 'COMPLAINT', searchQuery: _searchQuery),
            _ComplaintFeedbackFilteredView(collectionName: _collectionName, filterType: 'FEEDBACK', searchQuery: _searchQuery),
            _DriverRatingSummary(collectionName: _collectionName),
          ],
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: _onTabTapped,
          backgroundColor: kPrimaryColor,
          selectedItemColor: Colors.white,
          unselectedItemColor: Colors.white70,
          type: BottomNavigationBarType.fixed,
          items: const [
            BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Home'),
            BottomNavigationBarItem(icon: Icon(Icons.list_alt_rounded), label: 'List Booking'),
            BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: 'History'),
            BottomNavigationBarItem(icon: Icon(Icons.feedback_rounded), label: 'Feedback'),
          ],
        ),
      ),
    );
  }
}

class FeedbackDisplayItem {
  final String type;
  final String bookingId;
  final String message;
  final double? rating;
  final Timestamp timestamp;
  final String? category; 
  final String? severity; 
  final String? driverId;
  final String? userId;

  FeedbackDisplayItem({
    required this.type,
    required this.bookingId,
    required this.message,
    this.rating,
    required this.timestamp,
    this.category,
    this.severity,
    this.driverId,
    this.userId,
  });
}

// *** SUPER SEARCH HELPER ***
bool _filterFeedback(Map<String, dynamic> data, String searchQuery) {
  if (searchQuery.isEmpty) return true;
  final queryLower = searchQuery.toLowerCase();

  if (data['bookingId']?.toString().toLowerCase().contains(queryLower) == true) return true;
  if (data['driverId']?.toString().toLowerCase().contains(queryLower) == true) return true;
  if (data['userId']?.toString().toLowerCase().contains(queryLower) == true) return true;
  if (data['status']?.toString().toLowerCase().contains(queryLower) == true) return true;
  if (data['type']?.toString().toLowerCase().contains(queryLower) == true) return true;

  final complaint = data['complaint'] as Map<String, dynamic>?;
  if (complaint != null) {
    if (complaint['category']?.toString().toLowerCase().contains(queryLower) == true) return true;
    if (complaint['details']?.toString().toLowerCase().contains(queryLower) == true) return true;
  }

  final feedback = data['feedback'] as Map<String, dynamic>?;
  if (feedback != null) {
    if (feedback['comment']?.toString().toLowerCase().contains(queryLower) == true) return true;
  }
  
  return false;
}

// --- WIDGET: All Tab View ---
class _AllFeedbackView extends StatelessWidget {
  final String collectionName;
  final String searchQuery;
  const _AllFeedbackView({required this.collectionName, required this.searchQuery});

  @override
  Widget build(BuildContext context) {
    final Query query = FirebaseFirestore.instance.collection(collectionName);

    return StreamBuilder<QuerySnapshot>(
      stream: query.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text('Error: ${snapshot.error}'));
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());

        final List<QueryDocumentSnapshot> docs = snapshot.data?.docs ?? [];
        final List<FeedbackDisplayItem> displayItems = [];

        for (var doc in docs) {
          final data = doc.data() as Map<String, dynamic>;
          if (!_filterFeedback(data, searchQuery)) continue;

          final bookingId = data['bookingId'] ?? doc.id;
          final driverId = data['driverId'];
          final userId = data['userId'];

          final complaint = data['complaint'] as Map<String, dynamic>?;
          final feedback = data['feedback'] as Map<String, dynamic>?;

          if (complaint != null && complaint.isNotEmpty) {
            displayItems.add(FeedbackDisplayItem(
              type: complaint['type'] ?? 'COMPLAINT',
              bookingId: bookingId,
              message: complaint['details'] ?? 'No complaint details.',
              rating: (complaint['rating'] as num?)?.toDouble(),
              timestamp: complaint['submittedAt'] as Timestamp? ?? Timestamp.now(),
              category: complaint['category'],
              driverId: driverId,
              userId: userId,
            ));
          }

          if (feedback != null && feedback.isNotEmpty) {
            displayItems.add(FeedbackDisplayItem(
              type: 'FEEDBACK', 
              bookingId: bookingId,
              message: feedback['comment'] ?? 'No feedback comment.',
              rating: (feedback['rating'] as num?)?.toDouble(),
              timestamp: feedback['submittedAt'] as Timestamp? ?? Timestamp.now(),
              driverId: driverId,
              userId: userId,
            ));
          }
        }
        
        // Advanced Sorting Logic
        if (searchQuery.isNotEmpty) {
           displayItems.sort((a, b) {
             final aMatch = a.bookingId.toLowerCase().contains(searchQuery.toLowerCase());
             final bMatch = b.bookingId.toLowerCase().contains(searchQuery.toLowerCase());
             if (aMatch && !bMatch) return -1;
             if (!aMatch && bMatch) return 1;
             return b.timestamp.compareTo(a.timestamp);
           });
        } else {
             displayItems.sort((a, b) => b.timestamp.compareTo(a.timestamp));
        }

        if (displayItems.isEmpty) return _NoItemsFound(message: searchQuery.isEmpty ? "No items found." : "No matches for \"$searchQuery\"");

        return ListView.builder(
          padding: const EdgeInsets.all(8.0),
          itemCount: displayItems.length,
          itemBuilder: (context, index) {
            return _FeedbackCard(item: displayItems[index], searchQuery: searchQuery);
          },
        );
      },
    );
  }
}

// --- WIDGET: Complaint/Feedback Filtered View ---
class _ComplaintFeedbackFilteredView extends StatelessWidget {
  final String collectionName;
  final String filterType; 
  final String searchQuery;
  const _ComplaintFeedbackFilteredView({required this.collectionName, required this.filterType, required this.searchQuery});

  @override
  Widget build(BuildContext context) {
    final Query query = FirebaseFirestore.instance.collection(collectionName);

    return StreamBuilder<QuerySnapshot>(
      stream: query.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text('Error: ${snapshot.error}'));
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());

        final List<QueryDocumentSnapshot> docs = snapshot.data?.docs ?? [];
        final List<FeedbackDisplayItem> displayItems = [];

        for (var doc in docs) {
          final data = doc.data() as Map<String, dynamic>;
          if (!_filterFeedback(data, searchQuery)) continue;

          final bookingId = data['bookingId'] ?? doc.id;
          final driverId = data['driverId'];
          final userId = data['userId'];

          if (filterType == 'COMPLAINT') {
            final complaint = data['complaint'] as Map<String, dynamic>?;
            if (complaint != null && complaint.isNotEmpty) {
              displayItems.add(FeedbackDisplayItem(
                type: complaint['type'] ?? 'COMPLAINT',
                bookingId: bookingId,
                message: complaint['details'] ?? 'No complaint details.',
                rating: (complaint['rating'] as num?)?.toDouble(),
                timestamp: complaint['submittedAt'] as Timestamp? ?? Timestamp.now(),
                category: complaint['category'],
                driverId: driverId,
                userId: userId,
              ));
            }
          } else if (filterType == 'FEEDBACK') {
            final feedback = data['feedback'] as Map<String, dynamic>?;
            if (feedback != null && feedback.isNotEmpty) {
              displayItems.add(FeedbackDisplayItem(
                type: 'FEEDBACK', 
                bookingId: bookingId,
                message: feedback['comment'] ?? 'No feedback comment.',
                rating: (feedback['rating'] as num?)?.toDouble(),
                timestamp: feedback['submittedAt'] as Timestamp? ?? Timestamp.now(),
                driverId: driverId,
                userId: userId,
              ));
            }
          }
        }
        
        displayItems.sort((a, b) => b.timestamp.compareTo(a.timestamp));

        if (displayItems.isEmpty) return _NoItemsFound(message: "No ${filterType.toLowerCase()} found.");

        return ListView.builder(
          padding: const EdgeInsets.all(8.0),
          itemCount: displayItems.length,
          itemBuilder: (context, index) {
            return _FeedbackCard(item: displayItems[index], searchQuery: searchQuery);
          },
        );
      },
    );
  }
}

// --- WIDGET: Individual Card with Highlighting ---
class _FeedbackCard extends StatefulWidget {
  final FeedbackDisplayItem item;
  final String searchQuery;
  const _FeedbackCard({required this.item, required this.searchQuery});

  @override
  State<_FeedbackCard> createState() => _FeedbackCardState();
}

class _FeedbackCardState extends State<_FeedbackCard> {
  bool _isExpanded = false;
  
  Widget _buildHighlightedText(String fullText, String highlightText, {TextStyle? defaultStyle}) {
    defaultStyle = defaultStyle ?? const TextStyle(fontSize: 14.5, color: Colors.black87);
    if (highlightText.isEmpty || !fullText.toLowerCase().contains(highlightText.toLowerCase())) {
        return Text(fullText, style: defaultStyle);
    }

    final String baseText = fullText;
    final String target = highlightText;
    final targetLower = target.toLowerCase();
    List<TextSpan> spans = [];
    int current = 0;
    
    while (current < baseText.length) {
      final matchIndex = baseText.toLowerCase().indexOf(targetLower, current);
      if (matchIndex == -1) {
        spans.add(TextSpan(text: baseText.substring(current), style: defaultStyle));
        break;
      }
      if (matchIndex > current) {
        spans.add(TextSpan(text: baseText.substring(current, matchIndex), style: defaultStyle));
      }
      final matchEnd = matchIndex + target.length;
      spans.add(TextSpan(
        text: baseText.substring(matchIndex, matchEnd),
        style: defaultStyle.copyWith(
          fontWeight: FontWeight.w900,
          backgroundColor: Colors.yellow,
          color: Colors.black, 
        ),
      ));
      current = matchEnd;
    }
    return RichText(text: TextSpan(style: defaultStyle, children: spans));
  }

  @override
  Widget build(BuildContext context) {
    Color iconColor = widget.item.type.toUpperCase() == 'COMPLAINT' ? Colors.red.shade700 : Colors.blue.shade700;
    final submittedDate = DateFormat('dd MMM yyyy, hh:mm a').format(widget.item.timestamp.toDate());

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6.0, horizontal: 8.0),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: _buildHighlightedText(
                    'Booking ID: ${widget.item.bookingId}',
                    widget.searchQuery,
                    defaultStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Colors.black87),
                  ),
                ),
                Text(
                  widget.item.type.toUpperCase() == 'COMPLAINT' ? 'Complaint' : 'Feedback',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: iconColor),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: AnimatedCrossFade(
              duration: const Duration(milliseconds: 300),
              crossFadeState: _isExpanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
              firstChild: const SizedBox(height: 10),
              secondChild: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(height: 20),
                  Row(
                    children: [
                      Icon(Icons.calendar_month_rounded, size: 18, color: Colors.grey[600]),
                      const SizedBox(width: 8),
                      Text('Submitted: $submittedDate', style: TextStyle(color: Colors.grey[600], fontSize: 13)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (widget.item.type.toUpperCase() == 'COMPLAINT') ...[
                    Row(
                      children: [
                        Icon(Icons.category_rounded, size: 18, color: Colors.grey[600]),
                        const SizedBox(width: 8),
                        _buildHighlightedText('Category: ${widget.item.category ?? 'N/A'}', widget.searchQuery, defaultStyle: TextStyle(color: Colors.grey[600], fontSize: 13)),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (widget.item.rating != null) ...[
                    Row(
                      children: [
                        Icon(Icons.star_rounded, size: 18, color: Colors.amber),
                        const SizedBox(width: 8),
                        Text('Rating: ${widget.item.rating!.toStringAsFixed(1)} / 5', style: TextStyle(color: Colors.grey[600], fontSize: 13)),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  const Text('Details:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(height: 4),
                  _buildHighlightedText(widget.item.message, widget.searchQuery),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
          
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: GestureDetector(
              onTap: () => setState(() => _isExpanded = !_isExpanded),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(_isExpanded ? 'Show Less' : 'Show More', style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.w600)),
                  Icon(_isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, color: kPrimaryColor, size: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// --- WIDGET: Rating Summary with Batch Updates ---
class _DriverRatingSummary extends StatelessWidget {
  final String collectionName;
  const _DriverRatingSummary({required this.collectionName});

  Future<void> _updateDriverRatingsInFirebase(Map<String, List<double>> driverRatings, List<MapEntry<String, double>> averageRatings) async {
    if (averageRatings.isEmpty) return;
    final firestore = FirebaseFirestore.instance;
    final usersCollection = firestore.collection('user');
    final batch = firestore.batch();

    final driverQuerySnapshot = await usersCollection.where('role', isEqualTo: 'driver').get();
    final Set<String> validDriverIds = driverQuerySnapshot.docs.map((doc) => doc.id).toSet();
    
    int driversToUpdate = 0;
    for (var entry in averageRatings) {
      final driverId = entry.key;
      final averageRating = entry.value;

      if (driverId != 'DRIVER_N/A' && validDriverIds.contains(driverId)) {
        final driverDocRef = usersCollection.doc(driverId);
        final totalReviews = driverRatings[driverId]!.length;
        batch.set(driverDocRef, {
            'averageRating': double.parse(averageRating.toStringAsFixed(2)), 
            'totalReviews': totalReviews, 
          }, SetOptions(merge: true));
        driversToUpdate++;
      }
    }
    if (driversToUpdate > 0) await batch.commit();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection(collectionName).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());

        final Map<String, List<double>> driverRatings = {};
        for (var doc in snapshot.data!.docs) {
          final data = doc.data() as Map<String, dynamic>;
          final driverId = data['driverId'] as String? ?? 'DRIVER_N/A'; 
          if (driverId == 'DRIVER_N/A') continue; 

          final f = data['feedback'] as Map<String, dynamic>?;
          if (f != null && f['rating'] != null) {
            driverRatings.putIfAbsent(driverId, () => []).add((f['rating'] as num).toDouble());
          }
          final c = data['complaint'] as Map<String, dynamic>?;
          if (c != null && c['rating'] != null) {
            driverRatings.putIfAbsent(driverId, () => []).add((c['rating'] as num).toDouble());
          }
        }
        
        final averageRatings = driverRatings.entries.map((e) => MapEntry(e.key, e.value.reduce((a, b) => a + b) / e.value.length)).toList();
        _updateDriverRatingsInFirebase(driverRatings, averageRatings);
        averageRatings.sort((a, b) => b.value.compareTo(a.value));
        
        if (averageRatings.isEmpty) return const _NoItemsFound(message: "No ratings yet.");

        return ListView.builder(
          padding: const EdgeInsets.all(8.0),
          itemCount: averageRatings.length,
          itemBuilder: (context, index) {
            final entry = averageRatings[index];
            return Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: const CircleAvatar(backgroundColor: kPrimaryColor, child: Icon(Icons.person, color: Colors.white)),
                title: Text('Driver ID: ${entry.key}', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${driverRatings[entry.key]!.length} reviews'),
                trailing: Text(entry.value.toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: kPrimaryColor)),
              ),
            );
          },
        );
      },
    );
  }
}

// --- FIXED UTILITY WIDGET ---
class _NoItemsFound extends StatelessWidget {
  final String message;
  final IconData icon;

  const _NoItemsFound({
    super.key,
    this.message = "No items found.",
    this.icon = Icons.info_outline, // Added default initialization
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 60, color: Colors.grey[300]),
          const SizedBox(height: 10),
          Text(message, style: const TextStyle(color: Colors.grey, fontSize: 16)),
        ],
      ),
    );
  }
}