import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart' as intl;

class DriverChatScreen extends StatefulWidget {
  final String clientId;
  final String sessionId;
  final String orderId;

  const DriverChatScreen({
    super.key,
    required this.clientId,
    required this.sessionId,
    required this.orderId,
  });

  @override
  State<DriverChatScreen> createState() => _DriverChatScreenState();
}

class _DriverChatScreenState extends State<DriverChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  String? _customerPhone;
  bool _isSending = false;
  bool _lastTypingState = false;

  @override
  void initState() {
    super.initState();
    _fetchCustomerPhone();
    _messageController.addListener(_onTypingChanged);
  }

  @override
  void dispose() {
    // 💡 نأمن إننا نلغي حالة الكتابة قبل ما نقفل الصفحة
    _updateTypingStatus(false);
    _messageController.removeListener(_onTypingChanged);
    _messageController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onTypingChanged() {
    bool isTyping = _messageController.text.isNotEmpty;
    if (isTyping != _lastTypingState) {
      _lastTypingState = isTyping;
      _updateTypingStatus(isTyping);
    }
  }

  void _updateTypingStatus(bool isTyping) {
    FirebaseFirestore.instance
        .collection('conversations')
        .doc(widget.clientId)
        .collection('user_sessions')
        .doc(widget.sessionId)
        .update({'isDriverTyping': isTyping});
  }

  void _fetchCustomerPhone() async {
    try {
      var orderDoc = await FirebaseFirestore.instance
          .collection('client_orders')
          .doc(widget.orderId)
          .get();

      if (orderDoc.exists && mounted) {
        setState(() {
          _customerPhone = orderDoc.data()?['customerPhone'];
        });
      }
    } catch (e) {
      debugPrint("Error fetching phone: $e");
    }
  }

  void _makeCall() async {
    if (_customerPhone != null && _customerPhone!.isNotEmpty) {
      final Uri launchUri = Uri(scheme: 'tel', path: _customerPhone);
      try {
        if (await canLaunchUrl(launchUri)) {
          await launchUrl(launchUri);
        } else {
          _showSnackBar("لا يمكن إجراء المكالمة من هذا الجهاز");
        }
      } catch (e) {
        _showSnackBar("خطأ في تشغيل تطبيق الاتصال");
      }
    } else {
      _showSnackBar("رقم العميل غير متوفر حالياً");
    }
  }

  void _showSnackBar(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _sendReply() async {
    String text = _messageController.text.trim();
    if (text.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    _messageController.clear();
    _focusNode.requestFocus();

    try {
      await FirebaseFirestore.instance
          .collection('conversations')
          .doc(widget.clientId)
          .collection('user_sessions')
          .doc(widget.sessionId)
          .update({
            'messages': FieldValue.arrayUnion([
              {
                'role': 'driver',
                'content': text,
                'senderName': 'المندوب',
                'timestamp': DateTime.now().toIso8601String(),
              },
            ]),
            'lastUpdate': FieldValue.serverTimestamp(),
            'isDriverTyping': false, // 💡 بمجرد الإرسال نلغي حالة "يكتب الآن"
          });

      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    } catch (e) {
      _showSnackBar("فشل في إرسال الرسالة، تأكد من الإنترنت");
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  String _formatTime(dynamic timestamp) {
    if (timestamp == null) return "";
    DateTime dt;
    try {
      if (timestamp is String) {
        dt = DateTime.parse(timestamp);
      } else if (timestamp is Timestamp) {
        dt = timestamp.toDate();
      } else {
        return "";
      }
      return intl.DateFormat('hh:mm a').format(dt);
    } catch (e) {
      return "";
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[200],
      appBar: AppBar(
        title: const Text(
          "محادثة العميل",
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        backgroundColor: Colors.blue[800],
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.phone_in_talk),
            onPressed: _makeCall,
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('conversations')
            .doc(widget.clientId)
            .collection('user_sessions')
            .doc(widget.sessionId)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          var data = snapshot.data!.data() as Map<String, dynamic>?;
          List messages = (data != null && data['messages'] != null)
              ? data['messages']
              : [];
          List reversedMessages = messages.reversed.toList();

          // 💡 أهم سطر: استلام حالة إغلاق الأوردر
          bool isClosed = data?['isClosed'] ?? false;

          return Column(
            children: [
              Expanded(
                child: reversedMessages.isEmpty
                    ? const Center(child: Text("لا توجد رسائل سابقة"))
                    : ListView.builder(
                        controller: _scrollController,
                        reverse: true,
                        padding: const EdgeInsets.all(15),
                        itemCount: reversedMessages.length,
                        itemBuilder: (context, index) {
                          var msg = reversedMessages[index];
                          return _buildChatBubble(
                            content: msg['content'] ?? "",
                            time: _formatTime(msg['timestamp']),
                            isMe: msg['role'] == 'driver',
                            isAI: msg['role'] == 'model',
                          );
                        },
                      ),
              ),
              _buildMessageInput(isClosed), // 💡 تمرير الحالة لخانة الكتابة
            ],
          );
        },
      ),
    );
  }

  Widget _buildChatBubble({
    required String content,
    required String time,
    required bool isMe,
    required bool isAI,
  }) {
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        decoration: BoxDecoration(
          color: isMe
              ? Colors.blue[700]
              : (isAI ? Colors.white : Colors.green[100]),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(15),
            topRight: const Radius.circular(15),
            bottomLeft: Radius.circular(isMe ? 15 : 0),
            bottomRight: Radius.circular(isMe ? 0 : 15),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 2,
              spreadRadius: 1,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isMe)
              Text(
                isAI ? "مساعد بِـنْجـز الذكي" : "العميل",
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: isAI ? Colors.blue[900] : Colors.green[900],
                ),
              ),
            if (!isMe) const SizedBox(height: 4),
            Text(
              content,
              style: TextStyle(
                color: isMe ? Colors.white : Colors.black87,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.bottomRight,
              child: Text(
                time,
                style: TextStyle(
                  color: isMe ? Colors.white70 : Colors.black45,
                  fontSize: 9,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageInput(bool isClosed) {
    // 💡 لو المحادثة اتقفلت، نعرض رسالة بدل خانة الكتابة
    if (isClosed) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        color: Colors.grey[300],
        child: const SafeArea(
          child: Text(
            "🛑 تم إغلاق المحادثة لانتهاء الطلب",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.black54,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 4),
        ],
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(25),
                ),
                child: TextField(
                  controller: _messageController,
                  focusNode: _focusNode,
                  maxLines: 4,
                  minLines: 1,
                  decoration: const InputDecoration(
                    hintText: "اكتب رسالتك هنا...",
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _isSending ? null : _sendReply,
              child: CircleAvatar(
                backgroundColor: _isSending ? Colors.grey : Colors.blue[800],
                radius: 25,
                child: _isSending
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.send, color: Colors.white, size: 22),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
