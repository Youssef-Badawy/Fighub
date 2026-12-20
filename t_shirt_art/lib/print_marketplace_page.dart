import 'company_firebase.dart';
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'tshirt_art_image_picker.dart';
import 'brand_logo.dart';

import 'chat_service.dart';
import 'chat_page.dart';
import 'cloudinary_service.dart';
import 'notification_service.dart';

const _printSizePrices = <String, Map<String, int>>{
  'برواز': {'30×20 سم': 200, '40×30 سم': 300, '50×40 سم': 450, '60×50 سم': 500, '70×50 سم': 580},
  'طابلوه': {'20×15 سم': 120, '30×20 سم': 230, '40×30 سم': 380, '50×40 سم': 450, '60×50 سم': 550, '70×50 سم': 580},
};

int? _defaultPrintPrice(String category) {
  switch (category) {
    case 'تيشيرتات': return 450;
    case 'مجات': return 200;
    case 'برواز': return 200; // 30×20 cm starting size
    case 'طابلوه': return 120; // 20×15 cm starting size
    default: return null;
  }
}

const printCategories = <Map<String, String>>[
  {'name': 'تيشيرتات'},
  {'name': 'مجات'},
  {'name': 'هدايا'},
  {'name': 'مجسمات'},
  {'name': 'ميداليات'},
  {'name': 'استيكرات'},
  {'name': 'خشبيات'},
  {'name': 'سلاسل'},
  {'name': 'حظاظات'},
  {'name': 'شنط'},
  {'name': 'طابلوه'},
  {'name': 'صور'},
  {'name': 'كابات'},
  {'name': 'برواز'},
  {'name': 'كوميكس'},
  {'name': 'اعلام'},
  {'name': 'نوت بوك'},
  {'name': 'اقلام'},
  {'name': 'محفظة'},
  {'name': 'كوسبلاي'},
];

const _printCategoryIcons = <String, IconData>{
  'تيشيرتات': Icons.checkroom,
  'مجات': Icons.coffee,
  'هدايا': Icons.card_giftcard,
  'مجسمات': Icons.toys,
  'ميداليات': Icons.military_tech,
  'استيكرات': Icons.sticky_note_2,
  'خشبيات': Icons.chair,
  'سلاسل': Icons.link,
  'حظاظات': Icons.favorite,
  'شنط': Icons.shopping_bag,
  'طابلوه': Icons.dashboard,
  'صور': Icons.image,
  'كابات': Icons.sports_baseball,
  'برواز': Icons.crop_portrait,
  'كوميكس': Icons.menu_book,
  'اعلام': Icons.flag,
  'نوت بوك': Icons.book,
  'اقلام': Icons.edit,
  'محفظة': Icons.account_balance_wallet,
  'كوسبلاي': Icons.theater_comedy,
};

class PrintMarketplacePage extends StatelessWidget {
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenChats;
  final VoidCallback? onOpenAccount;
  const PrintMarketplacePage({super.key, this.onOpenSettings, this.onOpenChats, this.onOpenAccount});

  @override
  Widget build(BuildContext context) => _PrintMarketplaceHome(onOpenSettings: onOpenSettings, onOpenChats: onOpenChats, onOpenAccount: onOpenAccount);
}

class _PrintMarketplaceHome extends StatefulWidget {
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenChats;
  final VoidCallback? onOpenAccount;
  const _PrintMarketplaceHome({this.onOpenSettings, this.onOpenChats, this.onOpenAccount});

  @override
  State<_PrintMarketplaceHome> createState() => _PrintMarketplaceHomeState();
}

class _PrintMarketplaceHomeState extends State<_PrintMarketplaceHome> {
  String? _selectedCategory;
  DateTime? _lastBackAttempt;

  void _handleBackGesture() {
    if (_selectedCategory != null) {
      setState(() => _selectedCategory = null);
      return;
    }
    final now = DateTime.now();
    final last = _lastBackAttempt;
    if (last != null && now.difference(last) <= const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBackAttempt = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text('اضغط رجوع مرة تانية للخروج من التطبيق'),
        duration: Duration(seconds: 2),
      ));
  }

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _activeBusinessesStream =
      CompanyFirebase.collection('print_businesses')
          .where('active', isEqualTo: true)
          .snapshots();

  final Map<String, Stream<QuerySnapshot<Map<String, dynamic>>>> _productStreams = {};

  Stream<QuerySnapshot<Map<String, dynamic>>> _productsStreamFor(String category) {
    return _productStreams.putIfAbsent(
      category,
      () => CompanyFirebase.collection('print_products')
          .where('category', isEqualTo: category)
          .where('active', isEqualTo: true)
          .snapshots(),
    );
  }

  Future<void> _createBusiness() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سجّل الدخول بحسابك أولًا لتفعيل حساب شركة أو محل')),
      );
      return;
    }

    final name = TextEditingController();
    final phone = TextEditingController();
    final description = TextEditingController();
    final formKey = GlobalKey<FormState>();

    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('تفعيل حساب شركة / محل'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextFormField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'اسم الشركة أو المحل'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'اكتب اسم الشركة'
                      : null,
                ),
                TextFormField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'رقم التواصل'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'اكتب رقم التواصل'
                      : null,
                ),
                TextFormField(
                  controller: description,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'نبذة عن الشركة'),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      );

      if (result != true || !mounted) return;

      final reference = CompanyFirebase.collection('print_businesses').doc(user.uid);
      final existing = await reference.get();
      final businessData = <String, dynamic>{
        'name': name.text.trim(),
        'phone': phone.text.trim(),
        'description': description.text.trim(),
        'active': true,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (existing.exists) {
        // Repair legacy records that were created without a matching ownerId.
        // The document ID is the authenticated user's UID.
        await reference.update({
          ...businessData,
          'ownerId': user.uid,
        });
      } else {
        await reference.set({
          ...businessData,
          'ownerId': user.uid,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تفعيل حساب الشركة بنجاح')),
        );
      }
    } catch (error) {
      debugPrint('PRINT BUSINESS REGISTRATION ERROR: $error');
      if (mounted) {
        final details = error.toString();
        final message = details.contains('permission-denied')
            ? 'تعذر التسجيل بسبب صلاحيات قاعدة البيانات. يلزم نشر قواعد Firestore الخاصة بـ T-Shirt Art.'
            : 'تعذر تفعيل حساب الشركة: $details';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } finally {
      name.dispose();
      phone.dispose();
      description.dispose();
    }
  }

  Future<void> _openAdminCatalog() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) return;
    try {
      final userSnapshot = await CompanyFirebase.collection('users').doc(user.uid).get();
      if (userSnapshot.data()?['role'] != 'admin') {
        throw StateError('هذه اللوحة متاحة لحساب الأدمن فقط.');
      }
      final businessRef = CompanyFirebase.collection('print_businesses').doc(user.uid);
      final businessSnapshot = await businessRef.get();
      if (!businessSnapshot.exists) {
        await businessRef.set({
          'name': 'كتالوج T-Shirt Art الرسمي',
          'phone': '',
          'description': 'الكتالوج الرسمي لتصميمات T-Shirt Art',
          'active': true,
          'officialCatalog': true,
          'ownerId': user.uid,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } else if (businessSnapshot.data()?['officialCatalog'] != true) {
        // Mark legacy official-catalog documents so customers can discover
        // them without reading the owner's private users/{uid} document.
        await businessRef.update({
          'officialCatalog': true,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PrintBusinessPage(
            businessId: user.uid,
            isAdminCatalog: true,
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر فتح كتالوج الأدمن: $error')),
        );
      }
    }
  }

  Future<void> _openOfficialCatalog() async {
    try {
      final result = await CompanyFirebase.collection('print_businesses')
          .where('officialCatalog', isEqualTo: true)
          .get();

      // The officialCatalog marker is writable only by an admin according
      // to Firestore rules. Do not read users/{uid}: those documents are private.
      DocumentSnapshot<Map<String, dynamic>>? officialCatalog;
      for (final candidate in result.docs) {
        if (candidate.data()['officialCatalog'] == true &&
            candidate.data()['active'] == true) {
          officialCatalog = candidate;
          break;
        }
      }

      if (officialCatalog == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('الكتالوج الرسمي قيد التجهيز حاليًا')),
          );
        }
        return;
      }
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PrintBusinessPage(
            businessId: officialCatalog!.id,
            isAdminCatalog: true,
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر فتح الكتالوج الرسمي: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleBackGesture();
      },
      child: Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.memory(TShirtArtLogo.bytes, height: 42, width: 42, fit: BoxFit.contain),
            const SizedBox(width: 8),
            const Text('T-Shirt Art', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        leading: _selectedCategory == null ? null : IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => setState(() => _selectedCategory = null),
        ),
        actions: [
          if (widget.onOpenAccount != null) IconButton(tooltip: 'الحساب', icon: const Icon(Icons.person_outline), onPressed: widget.onOpenAccount),
          if (widget.onOpenChats != null) IconButton(tooltip: 'المحادثات', icon: const Icon(Icons.chat_bubble_outline), onPressed: widget.onOpenChats),
          if (widget.onOpenSettings != null) IconButton(tooltip: 'الإعدادات', icon: const Icon(Icons.settings_outlined), onPressed: widget.onOpenSettings),
          IconButton(
            tooltip: 'الكتالوج الرسمي',
            icon: const Icon(Icons.auto_awesome),
            onPressed: _openOfficialCatalog,
          ),
          if (user != null && !user.isAnonymous)
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: CompanyFirebase.collection('print_businesses').doc(user.uid).snapshots(),
              builder: (context, snapshot) {
                final isBusiness = snapshot.data?.exists == true;
                return IconButton(
                  tooltip: isBusiness ? 'لوحة شركتي' : 'تفعيل حساب شركة',
                  icon: Icon(isBusiness ? Icons.store : Icons.add_business),
                  onPressed: () async {
                    if (isBusiness) {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => PrintBusinessPage(businessId: user.uid)));
                    } else {
                      await _createBusiness();
                    }
                  },
                );
              },
            ),
          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: user == null || user.isAnonymous
                ? const Stream<DocumentSnapshot<Map<String, dynamic>>>.empty()
                : CompanyFirebase.collection('users').doc(user.uid).snapshots(),
            builder: (context, snapshot) {
              if (snapshot.data?.data()?['role'] != 'admin') {
                return const SizedBox.shrink();
              }
              return IconButton(
                tooltip: 'كتالوج T-Shirt Art الرسمي',
                icon: const Icon(Icons.admin_panel_settings_outlined),
                onPressed: _openAdminCatalog,
              );
            },
          ),
        ],
      ),
      body: _selectedCategory == null ? _buildCategories() : _buildBusinesses(),
      ),
    );
  }

  Widget _buildCategories() {
    const palette = <Color>[
      Color(0xFF6658E8),
      Color(0xFFE84D83),
      Color(0xFFF29B38),
      Color(0xFF25A98F),
      Color(0xFF3989D8),
      Color(0xFF9B62CE),
      Color(0xFFE16B52),
      Color(0xFF329FA8),
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 142),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF5146E5), Color(0xFFE84D83)],
              ),
              borderRadius: BorderRadius.circular(28),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF6658E8).withValues(alpha: .22),
                  blurRadius: 20,
                  offset: const Offset(0, 9),
                ),
              ],
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: -12,
                  bottom: -24,
                  child: Icon(
                    Icons.print_rounded,
                    size: 112,
                    color: Colors.white.withValues(alpha: .10),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .17),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(color: Colors.white.withValues(alpha: .22)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 15),
                          SizedBox(width: 6),
                          Text(
                            'مساحة إبداعك',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'خلّي فكرتك تلبسها! 🎨',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'اختار من ${printCategories.length} قسم وابدأ حوّل خيالك لحاجة ملموسة',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .92),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final columns = width < 360 ? 2 : width < 620 ? 3 : width < 900 ? 4 : 5;
              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                cacheExtent: 420,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: 146,
                ),
                itemCount: printCategories.length,
                itemBuilder: (context, index) {
                  final item = printCategories[index];
                  final name = item['name'] as String;
                  final accent = palette[index % palette.length];
                  final tint = Color.lerp(accent, Colors.white, .89)!;
                  final softTint = Color.lerp(accent, Colors.white, .96)!;

                  return Material(
                    color: Colors.transparent,
                    child: Ink(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                          colors: [tint, softTint],
                        ),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: accent.withValues(alpha: .13)),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: .10),
                            blurRadius: 15,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(24),
                        onTap: () => setState(() => _selectedCategory = name),
                        child: Stack(
                          children: [
                            Positioned(
                              top: -18,
                              left: -16,
                              child: Icon(
                                Icons.auto_awesome_rounded,
                                size: 76,
                                color: accent.withValues(alpha: .07),
                              ),
                            ),
                            Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 66,
                                      height: 66,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [accent, Color.lerp(accent, Colors.black, .13)!],
                                        ),
                                        borderRadius: BorderRadius.circular(22),
                                        boxShadow: [
                                          BoxShadow(
                                            color: accent.withValues(alpha: .24),
                                            blurRadius: 12,
                                            offset: const Offset(0, 5),
                                          ),
                                        ],
                                      ),
                                      child: Icon(
                                        _printCategoryIcons[name] ?? Icons.category_outlined,
                                        size: 35,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                        color: Color(0xFF30294F),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildBusinesses() {
    final category = _selectedCategory!;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _productsStreamFor(category),
      builder: (context, productsSnapshot) {
        if (productsSnapshot.hasError) return const Center(child: Text('تعذر تحميل المنتجات'));
        if (!productsSnapshot.hasData) return const Center(child: CircularProgressIndicator());
        final sellerIds = productsSnapshot.data!.docs
            .map((d) => d.data()['sellerId'] as String? ?? '')
            .where((id) => id.isNotEmpty)
            .toSet();
        if (sellerIds.isEmpty) {
          return const Center(child: Text('لا توجد منتجات في هذا القسم حاليًا'));
        }

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _activeBusinessesStream,
          builder: (context, businessesSnapshot) {
            if (businessesSnapshot.hasError) {
              return const Center(child: Text('تعذر تحميل الشركات'));
            }
            if (!businessesSnapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final businesses = businessesSnapshot.data!.docs
                .where((business) => sellerIds.contains(business.id))
                .toList();
            if (businesses.isEmpty) {
              return const Center(child: Text('لا توجد شركات في هذا القسم حاليًا'));
            }

            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: businesses.length,
              itemBuilder: (context, index) {
                final business = businesses[index];
                final data = business.data();
                final description = data['description']?.toString() ?? '';
                final count = productsSnapshot.data!.docs
                    .where((product) => product.data()['sellerId'] == business.id)
                    .length;
                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    leading: CircleAvatar(
                      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                      child: Icon(
                        Icons.storefront_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    title: Text(
                      data['name']?.toString() ?? 'شركة',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      '$description\n$count منتج في قسم $category',
                    ),
                    isThreeLine: true,
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PrintBusinessPage(
                          businessId: business.id,
                          initialCategory: category,
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class PrintBusinessPage extends StatefulWidget {
  final String businessId;
  final String? initialCategory;
  final bool isAdminCatalog;
  const PrintBusinessPage({
    super.key,
    required this.businessId,
    this.initialCategory,
    this.isAdminCatalog = false,
  });

  @override
  State<PrintBusinessPage> createState() => _PrintBusinessPageState();
}

class _PrintBusinessPageState extends State<PrintBusinessPage> {
  final _db = CompanyFirebase.firestore;
  bool _busy = false;

  bool get _isOwner => FirebaseAuth.instance.currentUser?.uid == widget.businessId;

  Future<void> _addProduct() async {
    final name = TextEditingController();
    final initialCategory = widget.initialCategory ?? printCategories.first['name']!;
    final price = TextEditingController(text: _defaultPrintPrice(initialCategory)?.toString() ?? '');
    final stock = TextEditingController(text: '1');
    final description = TextEditingController();
    final formKey = GlobalKey<FormState>();
    String category = initialCategory;
    String? selectedSize = _printSizePrices[initialCategory]?.keys.first;
    XFile? image;
    final picked = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) => AlertDialog(
        title: const Text('إضافة منتج T-Shirt Art'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(controller: name, decoration: const InputDecoration(labelText: 'اسم المنتج'), validator: (v) => v == null || v.trim().isEmpty ? 'اكتب اسم المنتج' : null),
            TextFormField(controller: price, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'السعر بالجنيه'), validator: (v) { final value = double.tryParse(v ?? ''); return value == null || value <= 0 ? 'اكتب سعرًا أكبر من صفر' : null; }),
            TextFormField(controller: stock, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'عدد القطع المتوفرة'), validator: (v) => int.tryParse(v ?? '') == null || int.parse(v!) < 0 ? 'اكتب كمية صحيحة' : null),
            DropdownButtonFormField<String>(value: category, decoration: const InputDecoration(labelText: 'القسم'), items: printCategories.map((c) => DropdownMenuItem(value: c['name'] as String, child: Text(c['name'] as String))).toList(), onChanged: (v) => refresh(() { category = v ?? category; selectedSize = _printSizePrices[category]?.keys.first; price.text = selectedSize == null ? (_defaultPrintPrice(category)?.toString() ?? '') : _printSizePrices[category]![selectedSize].toString(); })),
            if (_printSizePrices.containsKey(category)) DropdownButtonFormField<String>(value: selectedSize, decoration: const InputDecoration(labelText: 'المقاس'), items: _printSizePrices[category]!.keys.map((size) => DropdownMenuItem(value: size, child: Text(size))).toList(), onChanged: (v) => refresh(() { selectedSize = v; if (v != null) price.text = _printSizePrices[category]![v].toString(); })),
            TextFormField(controller: description, maxLines: 2, decoration: const InputDecoration(labelText: 'وصف المنتج')),
            const SizedBox(height: 10),
            OutlinedButton.icon(onPressed: () async { final files = await TShirtArtImagePicker.pickAndCrop(context, imageQuality: 90, maxWidth: 2500, maxHeight: 2500); if (files != null) refresh(() => image = files); }, icon: const Icon(Icons.image), label: Text(image == null ? 'اختيار صورة المنتج (مطلوب)' : 'تم اختيار الصورة')),
          ])),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              if (image == null) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(
                    content: Text('اختار صورة واضحة للمنتج قبل النشر'),
                  ),
                );
                return;
              }
              Navigator.pop(dialogContext, {
                'name': selectedSize == null
                    ? name.text.trim()
                    : '${name.text.trim()} - $selectedSize',
                'price': price.text.trim(),
                'stock': int.parse(stock.text),
                'category': category,
                'description': description.text.trim(),
                'image': image,
              });
            },
            child: const Text('نشر'),
          ),
        ],
      )),
    );
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    String? uploadedImageUrl;
    final cloudinary = CloudinaryService();
    try {
      final selectedImage = picked['image'] as XFile?;
      if (selectedImage == null) {
        throw StateError('لا يمكن نشر منتج بدون صورة.');
      }
      final imageUrl = widget.isAdminCatalog
          ? await cloudinary.uploadCatalogImage(selectedImage)
          : await cloudinary.uploadImage(selectedImage);
      uploadedImageUrl = imageUrl;
      await CompanyFirebase.collection('print_products').add({
        'sellerId': widget.businessId,
        if (widget.isAdminCatalog) 'catalogOwnerId': widget.businessId,
        if (widget.isAdminCatalog) 'catalogManaged': true,
        'name': picked['name'],
        'price': picked['price'],
        'stockQuantity': picked['stock'],
        'category': picked['category'],
        'description': picked['description'],
        'imageUrl': imageUrl,
        'active': true,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      uploadedImageUrl = null;
    } catch (error) {
      if (uploadedImageUrl != null) {
        try {
          await cloudinary.deleteUnattachedAssets([uploadedImageUrl]);
        } catch (cleanupError, stackTrace) {
          debugPrint('T_SHIRT_ART PRINT PRODUCT UPLOAD ROLLBACK ERROR: $cleanupError');
          debugPrintStack(stackTrace: stackTrace);
        }
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إضافة المنتج: $error')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _bulkImportCatalog() async {
    if (!widget.isAdminCatalog || !_isOwner || _busy) return;
    final franchise = TextEditingController();
    final character = TextEditingController();
    final price = TextEditingController(text: '250');
    final stock = TextEditingController(text: '10');
    final description = TextEditingController();
    final formKey = GlobalKey<FormState>();
    String category = widget.initialCategory ?? printCategories.first['name']!;
    List<XFile> images = [];
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('استيراد دفعة تصميمات للكتالوج الرسمي'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: franchise,
                    decoration: const InputDecoration(labelText: 'العالم / السلسلة (مثال: خيال علمي)'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'اكتب اسم السلسلة' : null,
                  ),
                  TextFormField(
                    controller: character,
                    decoration: const InputDecoration(labelText: 'الشخصية أو الموضوع'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'اكتب الشخصية أو الموضوع' : null,
                  ),
                  DropdownButtonFormField<String>(
                    value: category,
                    decoration: const InputDecoration(labelText: 'نوع المنتج'),
                    items: printCategories.map((item) => DropdownMenuItem(
                      value: item['name'] as String,
                      child: Text(item['name'] as String),
                    )).toList(),
                    onChanged: (value) => refresh(() => category = value ?? category),
                  ),
                  TextFormField(
                    controller: price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'سعر القطعة بالجنيه'),
                    validator: (v) {
                      final value = double.tryParse(v ?? '');
                      return value == null || value <= 0 ? 'اكتب سعرًا صحيحًا' : null;
                    },
                  ),
                  TextFormField(
                    controller: stock,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'المخزون لكل تصميم'),
                    validator: (v) {
                      final value = int.tryParse(v ?? '');
                      return value == null || value < 0 ? 'اكتب كمية صحيحة' : null;
                    },
                  ),
                  TextFormField(
                    controller: description,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'وصف مشترك (اختياري)'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final selected = await ImagePicker().pickMultiImage(
                        imageQuality: 90,
                        maxWidth: 2500,
                        maxHeight: 2500,
                      );
                      if (selected.isNotEmpty) refresh(() => images = selected);
                    },
                    icon: const Icon(Icons.collections_outlined),
                    label: Text(images.isEmpty
                        ? 'اختيار صور التصميمات من الجهاز'
                        : 'تم اختيار ${images.length} صورة'),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'كل صورة ستتحول إلى منتج مستقل على حساب الأدمن. اختر صورًا أصلية تملك حق استخدامها.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                if (images.isEmpty) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(content: Text('اختار صورة واحدة على الأقل')),
                  );
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: const Text('بدء الاستيراد'),
            ),
          ],
        ),
      ),
    );
    if (result != true || !mounted) {
      franchise.dispose();
      character.dispose();
      price.dispose();
      stock.dispose();
      description.dispose();
      return;
    }

    setState(() => _busy = true);
    var imported = 0;
    try {
      final ownerId = FirebaseAuth.instance.currentUser!.uid;
      for (var index = 0; index < images.length; index++) {
        final cloudinary = CloudinaryService();
        final imageUrl = await cloudinary.uploadCatalogImage(images[index]);
        final productRef = CompanyFirebase.collection('print_products').doc();
        try {
          await productRef.set({
          'sellerId': ownerId,
          'catalogOwnerId': ownerId,
          'catalogManaged': true,
          'franchise': franchise.text.trim(),
          'character': character.text.trim(),
          'designNumber': index + 1,
          'name': '${character.text.trim()} - ${category} - تصميم ${index + 1}',
          'price': price.text.trim(),
          'stockQuantity': int.parse(stock.text),
          'category': category,
          'description': description.text.trim(),
          'imageUrl': imageUrl,
          'active': true,
          'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } catch (_) {
          try {
            await cloudinary.deleteUnattachedAssets([imageUrl]);
          } catch (cleanupError, stackTrace) {
            debugPrint('T_SHIRT_ART BULK CATALOG UPLOAD ROLLBACK ERROR: $cleanupError');
            debugPrintStack(stackTrace: stackTrace);
          }
          rethrow;
        }
        imported++;
        if (mounted) setState(() {});
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم استيراد $imported تصميم إلى كتالوج الأدمن')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم استيراد $imported من أصل ${images.length}. تعذر إكمال الدفعة: $error')),
        );
      }
    } finally {
      franchise.dispose();
      character.dispose();
      price.dispose();
      stock.dispose();
      description.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editStock(
    DocumentReference<Map<String, dynamic>> reference,
    int currentStock,
  ) async {
    final controller = TextEditingController(text: currentStock.toString());
    final formKey = GlobalKey<FormState>();
    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تعديل الكمية المتوفرة'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'عدد القطع'),
            validator: (value) {
              final quantity = int.tryParse(value ?? '');
              return quantity == null || quantity < 0
                  ? 'اكتب كمية صحيحة'
                  : null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (shouldSave != true || !mounted) {
      controller.dispose();
      return;
    }
    try {
      await reference.update({
        'stockQuantity': int.parse(controller.text),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تحديث الكمية: $error')),
        );
      }
    } finally {
      controller.dispose();
    }
  }

  Future<void> _editPrice(
    DocumentReference<Map<String, dynamic>> reference,
    String currentPrice,
  ) async {
    final controller = TextEditingController(text: currentPrice);
    final formKey = GlobalKey<FormState>();
    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تعديل السعر'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'السعر بالجنيه'),
            validator: (value) {
              final price = double.tryParse(value ?? '');
              return price == null || price <= 0 ? 'اكتب سعرًا أكبر من صفر' : null;
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (shouldSave != true || !mounted) {
      controller.dispose();
      return;
    }
    try {
      await reference.update({
        'price': controller.text.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تحديث السعر: $error')),
        );
      }
    } finally {
      controller.dispose();
    }
  }

  Future<void> _requestDesign(Map<String, dynamic> business) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('سجّل حسابك أولًا لإرسال طلب تصميم')));
      return;
    }
    if (user.uid == widget.businessId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا يمكنك إرسال طلب تصميم من حساب الكتالوج نفسه')),
      );
      return;
    }
    final notes = TextEditingController();
    String category = widget.initialCategory ?? printCategories.first['name'] as String;
    XFile? image;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) => AlertDialog(
        title: const Text('اطلب تصميمك'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(value: category, decoration: const InputDecoration(labelText: 'عايز التصميم على إيه؟'), items: printCategories.map((c) => DropdownMenuItem(value: c['name'] as String, child: Text(c['name'] as String))).toList(), onChanged: (v) => refresh(() => category = v ?? category)),
          TextField(controller: notes, maxLines: 3, decoration: const InputDecoration(labelText: 'تفاصيل أو ملاحظات عن التصميم')),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: () async { final file = await TShirtArtImagePicker.pickAndCrop(context, imageQuality: 85, maxWidth: 2500, maxHeight: 2500); if (file != null) refresh(() => image = file); }, icon: const Icon(Icons.upload_file), label: Text(image == null ? 'إضافة صورة مرجعية (اختياري)' : 'تم اختيار الصورة')),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext, {
                'category': category,
                'notes': notes.text.trim(),
                'image': image,
              });
            },
            child: const Text('إرسال الطلب'),
          ),
        ],
      )),
    );
    if (result == null || !mounted) {
      notes.dispose();
      return;
    }
    setState(() => _busy = true);
    String? uploadedImageUrl;
    try {
      String imageUrl = '';
      final selectedImage = result['image'] as XFile?;
      if (selectedImage != null) {
        imageUrl = await CloudinaryService().uploadImage(selectedImage);
        uploadedImageUrl = imageUrl;
      }
      final request = await CompanyFirebase.collection('print_design_requests').add({
        'companyId': widget.businessId,
        'companyName': business['name'] ?? '',
        'customerId': user.uid,
        'customerName': user.displayName ?? '',
        'category': result['category'],
        'notes': result['notes'],
        'imageUrl': imageUrl,
        'status': 'new',
        'createdAt': FieldValue.serverTimestamp(),
      });
      // The request now owns this image; don't remove it if chat delivery fails.
      uploadedImageUrl = null;
      // Also deliver the request in the existing buyer/company conversation,
      // which triggers the app's normal chat notification.
      try {
        final chatId = await ChatService().getOrCreateChat(
          productId: 'design_${request.id}',
          productName: 'طلب تصميم ${result['category']}',
          sellerId: widget.businessId,
          chatType: 'printing',
        );
        await ChatService().sendMessage(
          chatId: chatId,
          text: [
            'طلب تصميم جديد',
            'المنتج: ${result['category']}',
            'التفاصيل: ${result['notes']}',
          ].join('\n'),
        );
        if (imageUrl.isNotEmpty) {
          await ChatService().sendMediaMessage(
            chatId: chatId,
            mediaUrl: imageUrl,
            mediaType: 'image',
            caption: 'صورة التصميم المرفقة - ${result['category']}',
          );
        }
      } catch (deliveryError) {
        debugPrint('PRINT DESIGN CHAT DELIVERY ERROR: $deliveryError');
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم إرسال طلب التصميم لحساب T-Shirt Art')),
        );
      }
    } catch (error) {
      if (uploadedImageUrl != null) {
        try {
          await CloudinaryService().deleteUnattachedAssets([uploadedImageUrl]);
        } catch (cleanupError, stackTrace) {
          debugPrint('T_SHIRT_ART DESIGN REQUEST UPLOAD ROLLBACK ERROR: $cleanupError');
          debugPrintStack(stackTrace: stackTrace);
        }
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إرسال الطلب: $error')));
    } finally {
      notes.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _buyProduct(String productId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سجّل حسابك أولًا لإتمام الطلب')),
      );
      return;
    }
    if (user.uid == widget.businessId || _busy) return;

    setState(() => _busy = true);
    final orderRef = CompanyFirebase.collection('products').doc();
    final productRef = CompanyFirebase.collection('print_products').doc(productId);
    final chatId = 'printing_${user.uid}_${widget.businessId}';
    final chatRef = CompanyFirebase.collection('chats').doc(chatId);
    final reservationRef =
        orderRef.collection('reservations').doc(user.uid);
    final orderProjectionRef =
        chatRef.collection('orders').doc('product_${orderRef.id}');
    final eventRef = reservationRef.collection('events').doc();
    late String reservedProductName;

    try {
      await _db.runTransaction((transaction) async {
        // Read every document before writing so stock, order, and chat are
        // committed atomically or not committed at all.
        final productSnapshot = await transaction.get(productRef);
        final chatSnapshot = await transaction.get(chatRef);
        final reservationSnapshot = await transaction.get(reservationRef);
        final orderProjectionSnapshot =
            await transaction.get(orderProjectionRef);

        if (reservationSnapshot.exists || orderProjectionSnapshot.exists) {
          throw StateError('معرّف الطلب مستخدم بالفعل، حاول مرة أخرى.');
        }
        if (!productSnapshot.exists) throw StateError('المنتج غير موجود');
        final data = productSnapshot.data()!;
        final sellerId = data['sellerId'] as String? ?? '';
        final quantity = (data['stockQuantity'] as num?)?.toInt() ?? 0;
        final imageUrl = (data['imageUrl'] as String? ?? '').trim();
        if (sellerId != widget.businessId) {
          throw StateError('بيانات البائع غير متطابقة.');
        }
        if (quantity < 1 || data['active'] != true) {
          throw StateError('الكمية غير متاحة حاليًا');
        }

        final productName = (data['name'] ?? 'طلب طباعة').toString();
        reservedProductName = productName;
        final price = data['price']?.toString() ?? '0';
        final imagePaths = imageUrl.isNotEmpty ? <String>[imageUrl] : <String>[];
        final chatItem = <String, dynamic>{
          'source': 'product',
          'productId': orderRef.id,
          'itemId': orderRef.id,
          'itemName': productName,
          'price': price,
          'imagePaths': imagePaths,
          'reservedBy': user.uid,
          'status': 'Reserved',
        };

        if (chatSnapshot.exists) {
          final chat = chatSnapshot.data()!;
          final participants = chat['participants'];
          if (chat['chatType'] != 'printing' ||
              chat['buyerId'] != user.uid ||
              chat['sellerId'] != sellerId ||
              participants is! List ||
              !participants.contains(user.uid) ||
              !participants.contains(sellerId)) {
            throw StateError('بيانات محادثة الطباعة غير متطابقة.');
          }
          final rawItems = chat['offerItems'];
          final items = rawItems is List
              ? rawItems
                  .whereType<Map>()
                  .map((item) => Map<String, dynamic>.from(item))
                  .toList()
              : <Map<String, dynamic>>[];
          items.add(chatItem);

          transaction.update(chatRef, {
            'offerItems': items,
            'settlementBuyerConfirmed': false,
            'settlementSellerConfirmed': false,
            'updatedAt': FieldValue.serverTimestamp(),
            'lastMessage': 'تم حجز $productName',
          });
        } else {
          transaction.set(chatRef, {
            'productId': 'combined_$chatId',
            'productName': 'حساب مشتريات الطباعة',
            'chatType': 'printing',
            'buyerId': user.uid,
            'sellerId': sellerId,
            'participants': [user.uid, sellerId],
            'offerItems': [chatItem],
            'settlementBuyerConfirmed': false,
            'settlementSellerConfirmed': false,
            'settledOrders': <Map<String, dynamic>>[],
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
            'lastMessage': 'تم حجز $productName',
          });
        }

        transaction.update(productRef, {
          'stockQuantity': quantity - 1,
          'lastOrderId': orderRef.id,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        final now = FieldValue.serverTimestamp();
        transaction.set(orderRef, {
          'productType': 'print_order',
          'sourcePrintProductId': productId,
          'chatId': chatId,
          'sellerId': sellerId,
          'buyerId': user.uid,
          'reservedBy': user.uid,
          'name': productName,
          'price': price,
          'category': data['category'] ?? '',
          'condition': 'New',
          'description': data['description'] ?? '',
          'paymentMethod': 'Cash on Delivery',
          'imagePath': imageUrl,
          'imagePaths': imagePaths,
          'status': 'Reserved',
          'createdAt': now,
        });
        transaction.set(reservationRef, {
          'productId': orderRef.id,
          'buyerId': user.uid,
          'sellerId': sellerId,
          'chatId': chatId,
          'status': 'Active',
          'createdAt': now,
          'updatedAt': now,
        });
        transaction.set(orderProjectionRef, {
          'orderId': 'product_${orderRef.id}',
          'source': 'product',
          'productId': orderRef.id,
          'buyerId': user.uid,
          'sellerId': sellerId,
          'chatId': chatId,
          'itemName': productName,
          'price': price,
          'imagePaths': imagePaths,
          'status': 'Reserved',
          'createdAt': now,
          'updatedAt': now,
        });
        transaction.set(eventRef, {
          'type': 'reserved',
          'status': 'Active',
          'productId': orderRef.id,
          'buyerId': user.uid,
          'sellerId': sellerId,
          'actorId': user.uid,
          'actorRole': 'buyer',
          'occurredAt': now,
        });
      });

      // The order and chat are already committed. Notification delivery is
      // best-effort and must never make a successful purchase look failed.
      try {
        await NotificationService().addNotification(
          userId: widget.businessId,
          title: 'طلب طباعة جديد',
          message: 'تم حجز $reservedProductName من كتالوج الطباعة.',
          productId: orderRef.id,
          chatId: chatId,
        );
      } catch (notificationError, notificationStackTrace) {
        debugPrint('T_SHIRT_ART PRINT ORDER NOTIFICATION ERROR: $notificationError');
        debugPrintStack(stackTrace: notificationStackTrace);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تم تسجيل الطلب وإضافته للمحادثات. بيانات الشحن متاحة من المحادثة.',
            ),
          ),
        );
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ChatPage(
              chatId: chatId,
              productName: 'حساب المشتريات',
            ),
          ),
        );
      }
    } catch (error, stackTrace) {
      debugPrint('T_SHIRT_ART PRINT ORDER TRANSACTION ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر إتمام الطلب: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showProductImage(String imageUrl) {
    if (imageUrl.isEmpty) return;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            InteractiveViewer(
              minScale: 0.7,
              maxScale: 5,
              child: Image.network(
                imageUrl,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Padding(
                  padding: EdgeInsets.all(32),
                  child: Icon(Icons.broken_image_outlined, size: 48),
                ),
              ),
            ),
            IconButton.filledTonal(
              onPressed: () => Navigator.pop(dialogContext),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isAdminCatalog ? 'كتالوج T-Shirt Art الرسمي' : 'T-Shirt Art'),
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: CompanyFirebase.collection('print_businesses').doc(widget.businessId).snapshots(),
        builder: (context, businessSnapshot) {
          final business = businessSnapshot.data?.data() ?? {};
          return Column(children: [
            if (_isOwner) Padding(padding: const EdgeInsets.all(12), child: Column(children: [
              Row(children: [
                Expanded(child: FilledButton.icon(onPressed: _busy ? null : _addProduct, icon: const Icon(Icons.add), label: const Text('إضافة منتج'))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PrintRequestsPage(companyId: widget.businessId))), icon: const Icon(Icons.inbox), label: const Text('طلبات التصميم'))),
              ]),
              if (widget.isAdminCatalog) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: _busy ? null : _bulkImportCatalog,
                    icon: const Icon(Icons.library_add),
                    label: const Text('استيراد مجموعة تصميمات لحساب الأدمن'),
                  ),
                ),
              ],
            ])),
            Builder(
              builder: (context) {
                final currentUser = FirebaseAuth.instance.currentUser;
                // Only registered non-admin customers can request a design.
                if (!widget.isAdminCatalog ||
                    currentUser == null ||
                    currentUser.isAnonymous ||
                    currentUser.uid == widget.businessId) {
                  return const SizedBox.shrink();
                }

                return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  stream: CompanyFirebase.collection('users').doc(currentUser.uid).snapshots(),
                  builder: (context, userSnapshot) {
                    if (!userSnapshot.hasData ||
                        userSnapshot.data?.data()?['role'] == 'admin') {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.all(12),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _busy ? null : () => _requestDesign(business),
                          icon: const Icon(Icons.brush),
                          label: const Text('اطلب تصميمك من T-Shirt Art'),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
            if (_busy) const LinearProgressIndicator(),
            Expanded(child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: CompanyFirebase.collection('print_products').where('sellerId', isEqualTo: widget.businessId).where('active', isEqualTo: true).snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(child: Text('تعذر تحميل منتجات الشركة'));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                var docs = snapshot.data!.docs;
                if (widget.initialCategory != null) docs = docs.where((d) => d.data()['category'] == widget.initialCategory).toList();
                if (docs.isEmpty) return const Center(child: Text('لا توجد منتجات متاحة حاليًا'));
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final data = doc.data();
                    final stock = (data['stockQuantity'] as num?)?.toInt() ?? 0;
                    final imageUrl = (data['imageUrl'] as String? ?? '').trim();
                    final franchise = data['franchise']?.toString() ?? '';
                    final character = data['character']?.toString() ?? '';
                    final description = data['description']?.toString() ?? '';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            InkWell(
                              onTap: () => _showProductImage(imageUrl),
                              borderRadius: BorderRadius.circular(10),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  width: 104,
                                  height: 104,
                                  child: imageUrl.isEmpty
                                      ? const ColoredBox(
                                          color: Color(0x11000000),
                                          child: Icon(Icons.inventory_2_outlined, size: 34),
                                        )
                                      : Image.network(
                                          imageUrl,
                                          width: 104,
                                          height: 104,
                                          cacheWidth: 312,
                                          cacheHeight: 312,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
                                        ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    data['name']?.toString() ?? '',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 7),
                                  Text(
                                    '${data['price']} جنيه  •  المتاح: $stock',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Theme.of(context).colorScheme.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (franchise.isNotEmpty || character.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      [if (franchise.isNotEmpty) franchise, if (character.isNotEmpty) character].join(' • '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                  if (description.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      description,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 4),
                            if (_isOwner)
                              PopupMenuButton<String>(
                                tooltip: 'إدارة المنتج',
                                icon: const Icon(Icons.more_vert),
                                onSelected: (action) async {
                                  if (action == 'stock') {
                                    await _editStock(doc.reference, stock);
                                  } else if (action == 'price') {
                                    await _editPrice(doc.reference, data['price']?.toString() ?? '');
                                  } else if (action == 'hide') {
                                    try {
                                      await doc.reference.update({'active': false});
                                    } catch (error) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text('تعذر إخفاء المنتج: $error')),
                                        );
                                      }
                                    }
                                  }
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(value: 'stock', child: Text('تعديل الكمية')),
                                  PopupMenuItem(value: 'price', child: Text('تعديل السعر')),
                                  PopupMenuItem(value: 'hide', child: Text('إخفاء المنتج')),
                                ],
                              )
                            else
                              FilledButton.tonal(
                                onPressed: stock > 0 && !_busy ? () => _buyProduct(doc.id) : null,
                                child: const Text('اطلب'),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            )),
          ]);
        },
      ),
    );
  }
}

class PrintRequestsPage extends StatelessWidget {
  final String companyId;
  const PrintRequestsPage({super.key, required this.companyId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('طلبات التصميم الواردة')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: CompanyFirebase.collection('print_design_requests').where('companyId', isEqualTo: companyId).orderBy('createdAt', descending: true).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text('تعذر تحميل الطلبات'));
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          if (snapshot.data!.docs.isEmpty) return const Center(child: Text('لا توجد طلبات تصميم حتى الآن'));
          return ListView.builder(
            itemCount: snapshot.data!.docs.length,
            itemBuilder: (context, index) {
              final doc = snapshot.data!.docs[index];
              final data = doc.data();
              final imageUrl = (data['imageUrl'] as String? ?? '').trim();
              return Card(
                margin: const EdgeInsets.all(10),
                child: ListTile(
                  leading: imageUrl.isEmpty
                      ? const Icon(Icons.design_services, size: 36)
                      : InkWell(
                          onTap: () {
                            showDialog<void>(
                              context: context,
                              builder: (dialogContext) => Dialog(
                                insetPadding: const EdgeInsets.all(12),
                                child: Stack(
                                  alignment: Alignment.topRight,
                                  children: [
                                    InteractiveViewer(
                                      minScale: 0.7,
                                      maxScale: 5,
                                      child: Image.network(
                                        imageUrl,
                                        fit: BoxFit.contain,
                                        errorBuilder: (_, _, _) => const Padding(
                                          padding: EdgeInsets.all(32),
                                          child: Icon(Icons.broken_image_outlined, size: 48),
                                        ),
                                      ),
                                    ),
                                    IconButton.filledTonal(
                                      onPressed: () => Navigator.pop(dialogContext),
                                      icon: const Icon(Icons.close),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(
                              imageUrl,
                              width: 88,
                              height: 88,
                              cacheWidth: 264,
                              cacheHeight: 264,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                  title: Text('طلب ${data['category'] ?? 'تصميم'}'),
                  subtitle: Text('${data['notes'] ?? ''}\nالعميل: ${data['customerName'] ?? data['customerId']}\nالحالة: ${data['status']}'),
                  isThreeLine: true,
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) async {
                      try {
                        await doc.reference.update({
                          'status': value,
                          'updatedAt': FieldValue.serverTimestamp(),
                        });
                      } catch (error) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('تعذر تحديث حالة الطلب: $error')),
                          );
                        }
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'in_progress', child: Text('قيد التنفيذ')),
                      PopupMenuItem(value: 'completed', child: Text('تم التنفيذ')),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
