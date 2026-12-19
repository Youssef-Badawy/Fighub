import 'dart:async';

import 'package:flutter/material.dart';

import 'app_localizations.dart';
import 'chat_page.dart';
import 'chat_service.dart';

class ChatListPage extends StatelessWidget {
  final List<String> productNames;

  const ChatListPage({super.key, required this.productNames});

  @override
  Widget build(BuildContext context) {
    final localization = AppLocalizations.of(context);
    final isArabic = localization.isArabic;
    final chatService = ChatService();

    return Scaffold(
      appBar: AppBar(
        title: Text(isArabic ? 'المحادثات' : 'Messages'),
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: chatService.watchMyChats(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 14),
                  Text(isArabic ? 'جاري تحميل المحادثات...' : 'Loading conversations...'),
                ],
              ),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  '${isArabic ? 'تعذر تحميل المحادثات' : 'Could not load conversations'}\n${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final chats = (snapshot.data ?? const <Map<String, dynamic>>[])
              .where((chat) => chatService.chatTypeFor(chat) == 'printing')
              .toList();
          if (chats.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.chat_bubble_outline, size: 70, color: Colors.grey),
                    const SizedBox(height: 14),
                    Text(
                      isArabic ? 'لا توجد محادثات حتى الآن' : 'No conversations yet',
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isArabic
                          ? 'ستظهر محادثات طلباتك وتصميماتك هنا.'
                          : 'Your orders and design conversations will appear here.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  isArabic ? 'محادثات T-Shirt Art' : 'T-Shirt Art conversations',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              ...chats.map((chat) => _chatTile(context, chat, chatService, isArabic)),
            ],
          );
        },
      ),
    );
  }

  Widget _chatTile(
    BuildContext context,
    Map<String, dynamic> chat,
    ChatService service,
    bool isArabic,
  ) {
    final chatId = chat['id'] as String? ?? '';
    final productName = chat['productName'] as String? ?? '';
    final lastMessage = chat['lastMessage'] as String? ?? '';

    return StreamBuilder<Map<String, dynamic>?>(
      stream: service.watchChatPartner(chatId),
      builder: (context, partnerSnapshot) {
        final partner = partnerSnapshot.data;
        final partnerName = partner?['name'] as String? ?? '';
        final photo = partner?['photoUrl'] as String? ?? '';

        return _watchDeliveryReceipts(
          chatId,
          service,
          Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            leading: CircleAvatar(
              radius: 24,
              backgroundImage: photo.isNotEmpty ? NetworkImage(photo) : null,
              child: photo.isEmpty ? const Icon(Icons.person_outline) : null,
            ),
            title: Text(
              partnerName.isNotEmpty
                  ? partnerName
                  : (productName.isNotEmpty ? productName : (isArabic ? 'مستخدم' : 'User')),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              lastMessage.isEmpty
                  ? (isArabic ? 'اضغط لفتح المحادثة' : 'Tap to open conversation')
                  : lastMessage,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onLongPress: chatId.isEmpty
                ? null
                : () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        title: Text(isArabic ? 'مسح سجل المحادثة عندك؟' : 'Clear chat history for you?'),
                        content: Text(
                          isArabic
                              ? 'سيتم إخفاء الرسائل القديمة عندك فقط، وسيحتفظ الطرف الآخر بالمحادثة.'
                              : 'Old messages will be hidden only for you. The other participant keeps the conversation.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dialogContext, false),
                            child: Text(isArabic ? 'إلغاء' : 'Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(dialogContext, true),
                            child: Text(isArabic ? 'مسح' : 'Clear'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed != true || !context.mounted) return;
                    try {
                      await service.deleteChat(chatId);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(isArabic ? 'تم مسح سجل المحادثة عندك' : 'Chat history cleared for you')),
                      );
                    } catch (error) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('${isArabic ? 'تعذر مسح المحادثة' : 'Could not clear chat'}: $error')),
                      );
                    }
                  },
            onTap: chatId.isEmpty
                ? null
                : () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChatPage(chatId: chatId, productName: productName),
                      ),
                    );
                  },
          ),
          ),
        );
      },
    );
  }

  Widget _watchDeliveryReceipts(
    String chatId,
    ChatService service,
    Widget child,
  ) {
    if (chatId.isEmpty) return child;
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: service.watchRecentMessages(chatId),
      builder: (context, snapshot) {
        final messages = snapshot.data;
        if (messages != null && messages.isNotEmpty) {
          unawaited(service.markMessagesDelivered(
            chatId: chatId,
            messages: messages,
          ));
        }
        return child;
      },
    );
  }
}
