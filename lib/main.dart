import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'shop_strings.dart';

const ruby = Color(0xffc61018);
const ink = Color(0xff0e0605);
const cream = Color(0xfffcedd8);
const gold = Color(0xffe9b979);
bool supabaseConfigured = false;
const telegramBotUrl = String.fromEnvironment('TELEGRAM_BOT_URL');
const adminBuild = bool.fromEnvironment('ADMIN_BUILD', defaultValue: false);
const firebaseAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
const firebaseProjectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
const firebaseSenderId = String.fromEnvironment('FIREBASE_SENDER_ID');
const mapsConfigured = bool.fromEnvironment('MAPS_CONFIGURED');
bool pushConfigured = false;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (firebaseAppId.isNotEmpty &&
      firebaseApiKey.isNotEmpty &&
      firebaseProjectId.isNotEmpty &&
      firebaseSenderId.isNotEmpty) {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: firebaseApiKey,
        appId: firebaseAppId,
        projectId: firebaseProjectId,
        messagingSenderId: firebaseSenderId,
      ),
    );
    pushConfigured = true;
  }
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_ANON_KEY');
  if (url.isNotEmpty && key.isNotEmpty) {
    await Supabase.initialize(url: url, publishableKey: key);
    supabaseConfigured = true;
  }
  runApp(const RafiShopApp(adminBuild: adminBuild));
}

class RafiShopApp extends StatelessWidget {
  const RafiShopApp({super.key, this.adminBuild = false});
  final bool adminBuild;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Rafi Shop',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: ruby,
        primary: ruby,
        surface: const Color(0xfffff8ee),
      ),
      scaffoldBackgroundColor: cream,
      appBarTheme: const AppBarTheme(
        backgroundColor: cream,
        foregroundColor: ink,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    ),
    home: ShopShell(adminBuild: adminBuild),
  );
}

class ShopShell extends StatefulWidget {
  const ShopShell({super.key, this.adminBuild = false});
  final bool adminBuild;
  @override
  State<ShopShell> createState() => _ShopShellState();
}

class _ShopShellState extends State<ShopShell> {
  int tab = 0;
  String language = 'en';
  String tr(String text) => shopTranslations[language]?[text] ?? text;
  String? selectedCategory;
  String? selectedCategoryName;
  final cart = <String, int>{};
  final cartProducts = <String, Map<String, dynamic>>{};
  final search = TextEditingController();
  final city = TextEditingController(text: 'Addis Ababa');
  final address = TextEditingController();
  bool isAdmin = false;
  int adminSection = 0;
  StreamSubscription<String>? tokenSubscription;
  StreamSubscription<RemoteMessage>? messageSubscription;
  StreamSubscription<RemoteMessage>? openedMessageSubscription;
  String? pushToken;
  bool get connected => supabaseConfigured;
  SupabaseClient? get db => connected ? Supabase.instance.client : null;

  @override
  void initState() {
    super.initState();
    _refreshAdmin();
    _loadLanguage();
    if (pushConfigured) {
      _initializePush();
    }
  }

  Future<void> _loadLanguage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('shop_language');
      if (!mounted) return;
      if (saved != null && ['en', 'am', 'om'].contains(saved)) {
        setState(() => language = saved);
      } else if (!widget.adminBuild) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _chooseLanguage();
        });
      }
    } catch (_) {}
  }

  Future<void> _chooseLanguage() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Language · ቋንቋ · Afaan'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in const [
              ('en', 'English'),
              ('am', 'አማርኛ'),
              ('om', 'Afaan Oromoo'),
            ])
              ListTile(
                title: Text(option.$2),
                trailing: language == option.$1
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.pop(ctx, option.$1),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    setState(() => language = choice);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('shop_language', choice);
    } catch (_) {}
    if (db?.auth.currentUser != null) {
      try {
        final profile = await db!
            .from('profiles')
            .select('name,promo_opt_in')
            .eq('id', db!.auth.currentUser!.id)
            .maybeSingle();
        if (profile != null)
          await db!.rpc(
            'update_my_profile',
            params: {
              'p_name': profile['name'],
              'p_language': choice,
              'p_promo_opt_in': profile['promo_opt_in'],
            },
          );
      } catch (_) {}
    }
  }

  Future<void> _initializePush() async {
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      pushToken = await messaging.getToken();
      await _registerPushToken();
      tokenSubscription = messaging.onTokenRefresh.listen((token) {
        pushToken = token;
        _registerPushToken();
      });
      messageSubscription = FirebaseMessaging.onMessage.listen((message) {
        if (!mounted) return;
        final notification = message.notification;
        if (notification != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${notification.title ?? 'Rafi Shop'} · ${notification.body ?? ''}',
              ),
              action: SnackBarAction(
                label: 'Inbox',
                onPressed: _notificationInbox,
              ),
            ),
          );
        }
      });
      openedMessageSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
        _openPushMessage,
      );
      final initial = await messaging.getInitialMessage();
      if (initial != null && mounted) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _openPushMessage(initial),
        );
      }
    } catch (error) {
      debugPrint('Push setup unavailable: $error');
    }
  }

  Future<void> _registerPushToken() async {
    final token = pushToken;
    if (token == null || db?.auth.currentUser == null) return;
    try {
      await db!.rpc('register_device_token', params: {'p_token': token});
    } catch (error) {
      debugPrint('Push registration unavailable: $error');
    }
  }

  Future<void> _openPushMessage(RemoteMessage message) async {
    final target = message.data['target'];
    final kind = message.data['kind'];
    if (!mounted || db?.auth.currentUser == null) return;
    if (target is String && target.isNotEmpty && kind != 'promo') {
      try {
        final order = await db!
            .from('orders')
            .select(
              'id,order_number,status,payment_state,total_birr,current_revision',
            )
            .eq('id', target)
            .maybeSingle();
        if (order != null && mounted) await _orderDetails(order);
        return;
      } catch (error) {
        debugPrint('Order notification unavailable: $error');
      }
    }
    if (mounted) await _notificationInbox();
  }

  @override
  void dispose() {
    tokenSubscription?.cancel();
    messageSubscription?.cancel();
    openedMessageSubscription?.cancel();
    search.dispose();
    city.dispose();
    address.dispose();
    super.dispose();
  }

  Future<void> _refreshAdmin() async {
    if (db?.auth.currentUser == null) return;
    try {
      final role = await db!
          .from('user_roles')
          .select('role')
          .eq('user_id', db!.auth.currentUser!.id)
          .eq('role', 'admin')
          .maybeSingle();
      if (mounted) setState(() => isAdmin = role != null);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      home(),
      catalog(),
      cartPage(),
      orders(),
      account(),
      if (isAdmin) adminPage(),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipOval(
              child: Image.asset(
                'assets/branding/rafi_logo.png',
                width: 36,
                height: 36,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              tr('Rafi Shop'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: _notificationInbox,
            icon: const Icon(Icons.notifications_outlined),
          ),
          IconButton(
            onPressed: () => setState(() => tab = 4),
            icon: const Icon(Icons.person_outline),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: widget.adminBuild
          ? (isAdmin ? adminPage() : adminLoginPage())
          : pages[tab],
      bottomNavigationBar: widget.adminBuild
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => setState(() => tab = i),
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.home_outlined),
                  label: tr('Home'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.grid_view_outlined),
                  label: tr('Shop'),
                ),
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: cart.isNotEmpty,
                    label: Text('${cart.values.fold<int>(0, (a, b) => a + b)}'),
                    child: const Icon(Icons.shopping_bag_outlined),
                  ),
                  label: tr('Cart'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: tr('Orders'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.person_outline),
                  label: tr('Account'),
                ),
                if (isAdmin)
                  const NavigationDestination(
                    icon: Icon(Icons.admin_panel_settings_outlined),
                    label: 'Admin',
                  ),
              ],
            ),
    );
  }

  Widget home() => ListView(
    padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
    children: [
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: ink,
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [Color(0xff690603), ink],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'RAFI SHOP',
              style: TextStyle(
                color: gold,
                letterSpacing: 2,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 12),
            Text(
              'Find something\nyou’ll love.',
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'A little of everything, picked for you.',
              style: TextStyle(color: Color(0xfff3daca)),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      TextField(
        controller: search,
        onSubmitted: (_) => setState(() => tab = 1),
        decoration: InputDecoration(
          hintText: tr('Search products'),
          prefixIcon: const Icon(Icons.search),
          suffixIcon: IconButton(
            onPressed: () {
              search.clear();
              setState(() {});
            },
            icon: const Icon(Icons.arrow_forward),
          ),
        ),
      ),
      const SizedBox(height: 22),
      sectionTitle('Browse categories'),
      const SizedBox(height: 12),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: fetchCategories(),
        builder: (c, s) {
          if (s.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final rows = s.data ?? [];
          if (rows.isEmpty) {
            return infoCard(
              'Categories are being prepared',
              'Check back soon for Rafi Shop’s first collection.',
            );
          }
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: rows
                .map(
                  (r) => ActionChip(
                    label: Text('${r['name']}'),
                    onPressed: () => setState(() {
                      selectedCategory = r['id'] as String;
                      selectedCategoryName = r['name'] as String;
                      search.clear();
                      tab = 1;
                    }),
                  ),
                )
                .toList(),
          );
        },
      ),
      const SizedBox(height: 24),
      sectionTitle('Featured finds'),
      const SizedBox(height: 12),
      products(featured: true),
    ],
  );

  Widget catalog() => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      TextField(
        controller: search,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: tr('Search products'),
          prefixIcon: const Icon(Icons.search),
        ),
      ),
      if (selectedCategory != null)
        Align(
          alignment: Alignment.centerLeft,
          child: InputChip(
            label: Text(selectedCategoryName ?? 'Category'),
            onDeleted: () => setState(() {
              selectedCategory = null;
              selectedCategoryName = null;
            }),
          ),
        ),
      const SizedBox(height: 16),
      products(),
    ],
  );

  Widget products({bool featured = false}) =>
      FutureBuilder<List<Map<String, dynamic>>>(
        future: fetchProducts(
          featured: featured,
          query: search.text,
          category: featured ? null : selectedCategory,
        ),
        builder: (c, s) {
          if (s.connectionState == ConnectionState.waiting) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(30),
                child: CircularProgressIndicator(),
              ),
            );
          }
          final rows = s.data ?? [];
          if (rows.isEmpty) {
            return infoCard(
              connected
                  ? 'No products yet'
                  : 'Connect Supabase to load the live catalogue',
              connected
                  ? 'Rafi’s products will appear here when they are published.'
                  : 'The customer app reads its catalogue from the secure Supabase backend.',
            );
          }
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: rows.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: .68,
            ),
            itemBuilder: (c, i) {
              final p = rows[i];
              return productCard(p);
            },
          );
        },
      );

  Widget productCard(Map<String, dynamic> p) {
    final id = '${p['id']}';
    return Card(
      color: const Color(0xfffff8ee),
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xffead9c1)),
      ),
      child: InkWell(
        onTap: () => _productDetails(p),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                color: const Color(0xfff4dfc3),
                child: p['image_path'] == null
                    ? const Icon(
                        Icons.shopping_bag_outlined,
                        size: 46,
                        color: Color(0xffb89571),
                      )
                    : Image.network(
                        db!.storage
                            .from('product-images')
                            .getPublicUrl(p['image_path']),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.image_not_supported_outlined),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 9, 11, 0),
              child: Text(
                p['name'] as String,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 4, 4, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${p['price_birr']} birr',
                      style: const TextStyle(
                        color: ruby,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      setState(() {
                        cart[id] = (cart[id] ?? 0) + 1;
                        cartProducts[id] = p;
                      });
                    },
                    icon: const Icon(Icons.add_circle, color: ruby),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _productDetails(Map<String, dynamic> product) async {
    Map<String, dynamic> details = product;
    try {
      if (db != null)
        details = await db!
            .from('products')
            .select('id,name,description,price_birr,image_path')
            .eq('id', product['id'])
            .single();
    } catch (_) {}
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(details['name'] as String),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (details['image_path'] != null && db != null)
                Image.network(
                  db!.storage
                      .from('product-images')
                      .getPublicUrl(details['image_path'] as String),
                  height: 220,
                  fit: BoxFit.contain,
                ),
              Text(
                '${details['price_birr']} birr',
                style: const TextStyle(
                  color: ruby,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(details['description'] as String? ?? ''),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Close')),
          ),
          FilledButton.icon(
            onPressed: () {
              final id = details['id'] as String;
              setState(() {
                cart[id] = (cart[id] ?? 0) + 1;
                cartProducts[id] = details;
              });
              Navigator.pop(ctx);
            },
            icon: const Icon(Icons.add_shopping_cart),
            label: Text(tr('Add to cart')),
          ),
        ],
      ),
    );
  }

  Widget cartPage() {
    if (cart.isEmpty) {
      return infoCard(
        'Your cart is empty',
        'Browse the shop and add items you like.',
      );
    }
    final subtotal = cart.entries.fold<int>(
      0,
      (sum, e) =>
          sum + ((cartProducts[e.key]?['price_birr'] as int? ?? 0) * e.value),
    );
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        sectionTitle('Your cart'),
        const SizedBox(height: 12),
        ...cart.entries.map((e) {
          final p = cartProducts[e.key]!;
          return Card(
            color: const Color(0xfffff8ee),
            child: ListTile(
              title: Text(p['name'] as String),
              subtitle: Text('${p['price_birr']} birr each'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: () => setState(() {
                      if (e.value <= 1) {
                        cart.remove(e.key);
                        cartProducts.remove(e.key);
                      } else {
                        cart[e.key] = e.value - 1;
                      }
                    }),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('${e.value}'),
                  IconButton(
                    onPressed: () => setState(() => cart[e.key] = e.value + 1),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 8),
        ListTile(
          title: const Text('Subtotal'),
          trailing: Text(
            '$subtotal birr',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: db?.auth.currentUser == null ? authDialog : checkoutDialog,
          child: Text(
            db?.auth.currentUser == null
                ? 'Sign in to checkout'
                : 'Continue to checkout',
          ),
        ),
      ],
    );
  }

  Future<void> checkoutDialog() async {
    if (db?.auth.currentUser == null) {
      await authDialog();
      return;
    }
    final selected = <String, int>{...cart};
    var option = 'call_confirm';
    LatLng? location;
    List<Map<String, dynamic>> savedAddresses = [];
    try {
      savedAddresses = await db!
          .from('addresses')
          .select('id,label,city,description,latitude,longitude')
          .eq('user_id', db!.auth.currentUser!.id)
          .order('created_at', ascending: false);
    } catch (_) {}
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text(tr('Submit order')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (savedAddresses.isNotEmpty)
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(
                      labelText: 'Saved address',
                    ),
                    items: savedAddresses
                        .map(
                          (a) => DropdownMenuItem(
                            value: a['id'] as String,
                            child: Text(
                              a['label'] as String? ??
                                  a['description'] as String,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (id) {
                      final a = savedAddresses.firstWhere((a) => a['id'] == id);
                      setDialog(() {
                        city.text = a['city'] as String;
                        address.text = a['description'] as String;
                        location =
                            a['latitude'] != null && a['longitude'] != null
                            ? LatLng(
                                (a['latitude'] as num).toDouble(),
                                (a['longitude'] as num).toDouble(),
                              )
                            : null;
                      });
                    },
                  ),
                TextField(
                  controller: city,
                  decoration: InputDecoration(labelText: tr('City')),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: address,
                  decoration: const InputDecoration(
                    labelText: 'Address or area (optional)',
                  ),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final point = await _pickLocation(location);
                    if (ctx.mounted && point != null)
                      setDialog(() => location = point);
                  },
                  icon: const Icon(Icons.location_on_outlined),
                  label: Text(
                    location == null
                        ? 'Add delivery pin'
                        : 'Delivery pin selected',
                  ),
                ),
                const SizedBox(height: 8),
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Call Rafi to confirm'),
                  subtitle: const Text('No deposit now'),
                  value: 'call_confirm',
                  groupValue: option,
                  onChanged: (v) => setDialog(() => option = v!),
                ),
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('COD with deposit'),
                  subtitle: const Text('Pay the deposit after submitting'),
                  value: 'cod_deposit',
                  groupValue: option,
                  onChanged: (v) => setDialog(() => option = v!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Back')),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await db!.rpc(
                    'place_order',
                    params: {
                      'p_city': city.text,
                      'p_address': address.text,
                      'p_lat': location?.latitude,
                      'p_lng': location?.longitude,
                      'p_payment_option': option,
                      'p_items': selected.entries
                          .map(
                            (e) => {'product_id': e.key, 'quantity': e.value},
                          )
                          .toList(),
                    },
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  setState(() {
                    cart.clear();
                    cartProducts.clear();
                    tab = 3;
                  });
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Order submitted. Rafi will contact you.'),
                    ),
                  );
                } catch (e) {
                  if (!ctx.mounted) return;
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('Could not submit order: $e')),
                  );
                }
              },
              child: Text(tr('Submit order')),
            ),
          ],
        ),
      ),
    );
  }

  Future<LatLng?> _pickLocation(LatLng? initial) async {
    var point = initial ?? const LatLng(9.03, 38.74);
    if (mapsConfigured) {
      return showDialog<LatLng>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, refresh) => AlertDialog(
            title: const Text('Place delivery pin'),
            content: SizedBox(
              width: 500,
              height: 380,
              child: GoogleMap(
                initialCameraPosition: CameraPosition(target: point, zoom: 13),
                markers: {
                  Marker(markerId: const MarkerId('delivery'), position: point),
                },
                onTap: (value) => refresh(() => point = value),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(tr('Cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, point),
                child: const Text('Use pin'),
              ),
            ],
          ),
        ),
      );
    }
    final lat = TextEditingController(text: initial?.latitude.toString());
    final lng = TextEditingController(text: initial?.longitude.toString());
    final result = await showDialog<LatLng>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delivery coordinates'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: lat,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(labelText: 'Latitude'),
            ),
            TextField(
              controller: lng,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(labelText: 'Longitude'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            onPressed: () {
              final a = double.tryParse(lat.text),
                  b = double.tryParse(lng.text);
              if (a != null && b != null && a.abs() <= 90 && b.abs() <= 180)
                Navigator.pop(ctx, LatLng(a, b));
            },
            child: const Text('Use pin'),
          ),
        ],
      ),
    );
    lat.dispose();
    lng.dispose();
    return result;
  }

  Future<void> _manageAddresses() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Saved addresses'),
        content: SizedBox(
          width: 440,
          height: 360,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: db!
                .from('addresses')
                .select('id,label,city,description,latitude,longitude')
                .eq('user_id', db!.auth.currentUser!.id)
                .order('created_at', ascending: false),
            builder: (ctx, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting)
                return const Center(child: CircularProgressIndicator());
              if (snapshot.hasError)
                return const Text('Addresses are unavailable.');
              final rows = snapshot.data ?? [];
              if (rows.isEmpty) return const Text('No saved addresses yet.');
              return ListView(
                children: rows
                    .map(
                      (a) => ListTile(
                        title: Text(
                          a['label'] as String? ?? a['city'] as String,
                        ),
                        subtitle: Text(a['description'] as String),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            await db!
                                .from('addresses')
                                .delete()
                                .eq('id', a['id']);
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) _manageAddresses();
                          },
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Close')),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _addAddress();
            },
            child: const Text('Add address'),
          ),
        ],
      ),
    );
  }

  Future<void> _addAddress() async {
    final label = TextEditingController(),
        town = TextEditingController(text: 'Addis Ababa'),
        detail = TextEditingController();
    LatLng? point;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('Save delivery address'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: label,
                  decoration: const InputDecoration(
                    labelText: 'Label, e.g. Home',
                  ),
                ),
                TextField(
                  controller: town,
                  decoration: InputDecoration(labelText: tr('City')),
                ),
                TextField(
                  controller: detail,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Area and landmark',
                  ),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final picked = await _pickLocation(point);
                    if (ctx.mounted && picked != null)
                      refresh(() => point = picked);
                  },
                  icon: const Icon(Icons.location_on_outlined),
                  label: Text(point == null ? 'Add map pin' : 'Pin selected'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Cancel')),
            ),
            FilledButton(
              onPressed: () async {
                if (town.text.trim().isEmpty || detail.text.trim().isEmpty)
                  return;
                try {
                  await db!.from('addresses').insert({
                    'user_id': db!.auth.currentUser!.id,
                    'label': label.text.trim(),
                    'city': town.text.trim(),
                    'description': detail.text.trim(),
                    'latitude': point?.latitude,
                    'longitude': point?.longitude,
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (ctx.mounted)
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(content: Text('Could not save address: $e')),
                    );
                }
              },
              child: Text(tr('Save')),
            ),
          ],
        ),
      ),
    );
    label.dispose();
    town.dispose();
    detail.dispose();
  }

  Widget orders() {
    if (db == null) {
      return infoCard(
        'Your orders',
        'Sign in to view orders and receive updates.',
      );
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: db!
          .from('orders')
          .select(
            'id,order_number,status,payment_state,total_birr,created_at,current_revision,deposit_required,deposit_amount_birr',
          )
          .order('created_at', ascending: false),
      builder: (c, s) {
        if (s.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (s.hasError) {
          return infoCard(
            'Sign in to continue',
            'Your order history is private to your account.',
          );
        }
        final rows = s.data ?? [];
        if (rows.isEmpty) {
          return infoCard(
            'No orders yet',
            'Your orders will be listed here after checkout.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: rows
              .map(
                (o) => Card(
                  child: ListTile(
                    title: Text('Order #${o['order_number']}'),
                    subtitle: Text(
                      'Order: ${o['status']}  ·  Payment: ${o['payment_state']}',
                    ),
                    trailing: Text('${o['total_birr']} birr'),
                    onTap: () => _orderDetails(o),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }

  Future<void> _orderDetails(Map<String, dynamic> order) async {
    final orderId = order['id'] as String;
    final revisionNo = order['current_revision'] as int? ?? 0;
    Map<String, dynamic>? revision;
    if (revisionNo > 0) {
      revision = await db!
          .from('order_revisions')
          .select(
            'reason,proposed_items,proposed_total_birr,status,revision_no',
          )
          .eq('order_id', orderId)
          .eq('revision_no', revisionNo)
          .maybeSingle();
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Order #${order['order_number']}'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Order status: ${order['status']}'),
                Text('Payment status: ${order['payment_state']}'),
                Text('Current total: ${order['total_birr']} birr'),
                if (revision != null) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Rafi proposed updated terms',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(revision['reason'] as String),
                  Text(
                    'Proposed total: ${revision['proposed_total_birr']} birr',
                  ),
                  for (final item
                      in (revision['proposed_items'] as List? ?? []))
                    Text(
                      '${item['name'] ?? 'Item'} · ${item['quantity']} × ${item['unit_price_birr']} birr',
                    ),
                  Text(
                    'Revision ${revision['revision_no']} · ${revision['status']}',
                  ),
                  if (revision['status'] == 'pending')
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton(
                          onPressed: () async {
                            Navigator.pop(ctx);
                            await _respondToRevision(orderId, revisionNo, true);
                          },
                          child: Text(tr('Accept')),
                        ),
                        OutlinedButton(
                          onPressed: () async {
                            Navigator.pop(ctx);
                            await _respondToRevision(
                              orderId,
                              revisionNo,
                              false,
                            );
                          },
                          child: Text(tr('Decline')),
                        ),
                      ],
                    ),
                ],
                if (order['payment_state'] == 'awaiting_payment' ||
                    order['payment_state'] == 'not_found') ...[
                  const SizedBox(height: 16),
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await _submitDeposit(orderId);
                    },
                    icon: const Icon(Icons.payments_outlined),
                    label: const Text('Submit deposit details'),
                  ),
                ],
                if (order['payment_state'] == 'verified' &&
                    ['pending', 'confirmed'].contains(order['status'])) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await _requestRefund(orderId);
                    },
                    icon: const Icon(Icons.undo),
                    label: const Text('Cancel and request refund'),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Close')),
          ),
        ],
      ),
    );
  }

  Future<void> _respondToRevision(
    String orderId,
    int revision,
    bool accept,
  ) async {
    try {
      await db!.rpc(
        'accept_current_revision',
        params: {
          'p_order': orderId,
          'p_revision': revision,
          'p_accept': accept,
        },
      );
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not record your decision: $e')),
        );
    }
  }

  Future<String> _uploadImage(
    XFile image,
    String bucket, {
    String prefix = 'image',
  }) async {
    final bytes = await image.readAsBytes();
    if (bytes.length > 10 * 1024 * 1024)
      throw Exception('Image must be under 10 MB.');
    final extension = image.name.toLowerCase().split('.').last;
    final mime = switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => throw Exception('Choose a JPEG, PNG or WebP image.'),
    };
    final userId = db!.auth.currentUser!.id;
    final path =
        '$userId/$prefix-${DateTime.now().microsecondsSinceEpoch}.$extension';
    await db!.storage
        .from(bucket)
        .uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
    return path;
  }

  Future<void> _submitDeposit(String orderId) async {
    final reference = TextEditingController();
    var method = 'telebirr';
    XFile? evidence;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('Submit deposit details'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: method,
                decoration: const InputDecoration(labelText: 'Payment method'),
                items: const [
                  DropdownMenuItem(value: 'telebirr', child: Text('Telebirr')),
                  DropdownMenuItem(value: 'cbe', child: Text('CBE')),
                  DropdownMenuItem(value: 'other', child: Text('Other')),
                ],
                onChanged: (v) => refresh(() => method = v ?? method),
              ),
              TextField(
                controller: reference,
                decoration: const InputDecoration(
                  labelText: 'Transaction reference',
                  hintText: 'Enter the reference from your receipt',
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  final picked = await ImagePicker().pickImage(
                    source: ImageSource.gallery,
                    maxWidth: 1800,
                    maxHeight: 1800,
                    imageQuality: 85,
                  );
                  if (ctx.mounted && picked != null)
                    refresh(() => evidence = picked);
                },
                icon: const Icon(Icons.attach_file),
                label: Text(
                  evidence == null
                      ? 'Attach receipt image'
                      : 'Receipt image selected',
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'Rafi will verify this payment manually. Submitting a reference does not mark it paid.',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Back')),
            ),
            FilledButton(
              onPressed: () async {
                if (reference.text.trim().isEmpty && evidence == null) return;
                try {
                  String? evidencePath;
                  if (evidence != null) {
                    evidencePath = await _uploadImage(
                      evidence!,
                      'payment-evidence',
                      prefix: orderId,
                    );
                  }
                  await db!.rpc(
                    'submit_deposit',
                    params: {
                      'p_order': orderId,
                      'p_method': method,
                      'p_reference': reference.text.trim(),
                      'p_evidence_path': evidencePath,
                    },
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  if (mounted) setState(() {});
                } catch (e) {
                  if (ctx.mounted)
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(
                        content: Text('Could not submit payment details: $e'),
                      ),
                    );
                }
              },
              child: const Text('Submit for review'),
            ),
          ],
        ),
      ),
    );
    reference.dispose();
  }

  Future<void> _requestRefund(String orderId) async {
    final reason = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel order?'),
        content: TextField(
          controller: reason,
          decoration: const InputDecoration(labelText: 'Reason (optional)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Back')),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await db!.rpc(
                  'request_customer_refund',
                  params: {'p_order': orderId, 'p_reason': reason.text.trim()},
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (mounted) setState(() {});
              } catch (e) {
                if (ctx.mounted)
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(
                      content: Text('Could not request cancellation: $e'),
                    ),
                  );
              }
            },
            child: const Text('Request refund'),
          ),
        ],
      ),
    );
    reason.dispose();
  }

  Future<void> _notificationInbox() async {
    if (db?.auth.currentUser == null) {
      await authDialog();
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Notifications')),
        content: SizedBox(
          width: 440,
          height: 420,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: db!
                .from('notifications')
                .select('id,kind,title,body,target,read_at,created_at')
                .order('created_at', ascending: false)
                .limit(50),
            builder: (ctx, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting)
                return const Center(child: CircularProgressIndicator());
              if (snapshot.hasError)
                return const Center(
                  child: Text('Notifications are unavailable right now.'),
                );
              final rows = snapshot.data ?? [];
              if (rows.isEmpty)
                return const Center(child: Text('You’re all caught up.'));
              return ListView.builder(
                itemCount: rows.length,
                itemBuilder: (ctx, index) {
                  final n = rows[index];
                  final unread = n['read_at'] == null;
                  return ListTile(
                    leading: Icon(
                      unread
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_none,
                      color: unread ? ruby : null,
                    ),
                    title: Text(
                      n['title'] as String,
                      style: TextStyle(
                        fontWeight: unread
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                    subtitle: Text(n['body'] as String),
                    onTap: () async {
                      if (unread)
                        await db!
                            .from('notifications')
                            .update({
                              'read_at': DateTime.now()
                                  .toUtc()
                                  .toIso8601String(),
                            })
                            .eq('id', n['id']);
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      if (n['target'] != null && mounted)
                        setState(() => tab = 3);
                    },
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Close')),
          ),
        ],
      ),
    );
  }

  Future<void> _verifyPhoneWithTelegram() async {
    try {
      final token =
          await db!.rpc('create_phone_verification_challenge') as String;
      final base = Uri.parse(telegramBotUrl);
      final link = base.replace(
        queryParameters: {...base.queryParameters, 'start': token},
      );
      final opened = await launchUrl(
        link,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open Telegram on this device.'),
          ),
        );
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not start phone verification: $e')),
        );
    }
  }

  Widget account() => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      sectionTitle('Your account'),
      const SizedBox(height: 10),
      if (db?.auth.currentUser == null) ...[
        infoCard(
          'Welcome to Rafi Shop',
          'Create an account or sign in to place orders and track delivery.',
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: authDialog,
          icon: const Icon(Icons.lock_open),
          label: Text(tr('Sign in or create account')),
        ),
      ] else ...[
        ListTile(
          leading: const CircleAvatar(child: Icon(Icons.person)),
          title: Text(db!.auth.currentUser!.phone ?? 'Customer account'),
          subtitle: const Text('Phone account · PIN sign-in'),
        ),
        FutureBuilder<Map<String, dynamic>?>(
          future: db!
              .from('profiles')
              .select('name,language,phone_verified,promo_opt_in')
              .eq('id', db!.auth.currentUser!.id)
              .maybeSingle(),
          builder: (context, snapshot) {
            final profile = snapshot.data;
            if (profile == null) return const SizedBox.shrink();
            return Column(
              children: [
                ListTile(
                  title: Text(profile['name'] as String),
                  subtitle: Text(
                    profile['phone_verified'] == true ? 'Phone verified' : 'Phone not verified · Rafi can confirm during the order call',
                  ),
                ),
                if (telegramBotUrl.isNotEmpty &&
                    profile['phone_verified'] != true)
                  OutlinedButton.icon(
                    onPressed: _verifyPhoneWithTelegram,
                    icon: const Icon(Icons.telegram),
                    label: const Text('Verify with Telegram'),
                  ),
                SwitchListTile(
                  title: const Text('Promotional notifications'),
                  subtitle: const Text(
                    'Essential order updates always stay on.',
                  ),
                  value: profile['promo_opt_in'] as bool? ?? true,
                  onChanged: (value) async {
                    try {
                      await db!.rpc(
                        'update_my_profile',
                        params: {
                          'p_name': profile['name'],
                          'p_language': profile['language'],
                          'p_promo_opt_in': value,
                        },
                      );
                      if (mounted) setState(() {});
                    } catch (e) {
                      if (mounted)
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Could not save preference: $e'),
                          ),
                        );
                    }
                  },
                ),
              ],
            );
          },
        ),
        OutlinedButton(
          onPressed: () async {
            if (pushToken != null) {
              try {
                await db!.rpc(
                  'unregister_device_token',
                  params: {'p_token': pushToken},
                );
              } catch (_) {}
            }
            await db!.auth.signOut();
            if (mounted)
              setState(() {
                isAdmin = false;
                tab = 0;
              });
          },
          child: Text(tr('Sign out')),
        ),
        OutlinedButton.icon(
          onPressed: _manageAddresses,
          icon: const Icon(Icons.location_on_outlined),
          label: Text(tr('Saved addresses')),
        ),
        OutlinedButton.icon(
          onPressed: _chooseLanguage,
          icon: const Icon(Icons.language),
          label: Text(tr('Language')),
        ),
      ],
      const SizedBox(height: 18),
      const ListTile(
        leading: Icon(Icons.notifications_outlined),
        title: Text('Order updates'),
        subtitle: Text('Essential order notifications stay enabled.'),
      ),
    ],
  );

  Widget adminLoginPage() => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      const Icon(Icons.admin_panel_settings_outlined, size: 56, color: ruby),
      const SizedBox(height: 16),
      const Text(
        'Rafi Shop Admin',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 10),
      infoCard(
        'Private admin access',
        'Sign in with Rafi’s registered phone and PIN. Access is granted only when the account has the admin role.',
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: () => authDialog(adminOnly: true),
        icon: const Icon(Icons.lock_open),
        label: const Text('Admin sign in'),
      ),
    ],
  );

  Widget adminPage() {
    if (db == null || !isAdmin)
      return infoCard(
        'Admin access',
        'Sign in with Rafi’s authorized admin account.',
      );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(
                value: 0,
                label: Text('Orders'),
                icon: Icon(Icons.receipt_long),
              ),
              ButtonSegment(
                value: 1,
                label: Text('Products'),
                icon: Icon(Icons.inventory_2_outlined),
              ),
              ButtonSegment(
                value: 2,
                label: Text('Categories'),
                icon: Icon(Icons.category_outlined),
              ),
            ],
            selected: {adminSection},
            onSelectionChanged: (selection) =>
                setState(() => adminSection = selection.first),
          ),
        ),
        Expanded(
          child: switch (adminSection) {
            0 => adminOrders(),
            1 => adminProducts(),
            _ => adminCategories(),
          },
        ),
      ],
    );
  }

  Widget adminOrders() => FutureBuilder<List<Map<String, dynamic>>>(
    future: db!
        .from('orders')
        .select(
          'id,order_number,status,payment_state,total_birr,created_at,customer_id',
        )
        .order('created_at', ascending: false)
        .limit(100),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting)
        return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError)
        return infoCard(
          'Orders unavailable',
          'Could not load orders. Check the connection and database policies.',
        );
      final rows = snapshot.data ?? [];
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          sectionTitle('Orders'),
          OutlinedButton.icon(
            onPressed: _broadcasts,
            icon: const Icon(Icons.campaign_outlined),
            label: const Text('Promotional broadcasts'),
          ),
          OutlinedButton.icon(
            onPressed: _salesReport,
            icon: const Icon(Icons.bar_chart),
            label: const Text('Sales report'),
          ),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            infoCard('Admin orders', 'New customer orders will appear here.'),
          ...rows.map(
            (order) => Card(
              color: const Color(0xfffff8ee),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Order #${order['order_number']} · ${order['total_birr']} birr',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Order: ${order['status']}  ·  Payment: ${order['payment_state']}',
                    ),
                    FutureBuilder<Map<String, dynamic>?>(
                      future: db!
                          .from('profiles')
                          .select('name,phone,phone_verified')
                          .eq('id', order['customer_id'])
                          .maybeSingle(),
                      builder: (context, customerSnapshot) {
                        final customer = customerSnapshot.data;
                        if (customer == null) return const SizedBox.shrink();
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(customer['name'] as String),
                          subtitle: Text(
                            '${customer['phone']} · ${customer['phone_verified'] == true ? 'Verified' : 'Not verified'}',
                          ),
                          trailing: IconButton(
                            tooltip: 'Call customer',
                            onPressed: () => launchUrl(
                              Uri(
                                scheme: 'tel',
                                path: customer['phone'] as String,
                              ),
                            ),
                            icon: const Icon(Icons.call_outlined, color: ruby),
                          ),
                        );
                      },
                    ),
                    if (order['status'] == 'pending') ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton.tonal(
                            onPressed: () => _adminAction(
                              'admin_confirm_order',
                              order['id'] as String,
                            ),
                            child: const Text('Confirm'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _proposeOrderRevision(order['id'] as String),
                            icon: const Icon(Icons.edit_note),
                            label: const Text('Revise terms'),
                          ),
                          OutlinedButton(
                            onPressed: () =>
                                _rejectOrder(order['id'] as String),
                            child: const Text('Reject'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _recordCustomerCall(order['id'] as String),
                            icon: const Icon(Icons.call_outlined),
                            label: const Text('Record call'),
                          ),
                        ],
                      ),
                    ],
                    if (order['status'] == 'confirmed' ||
                        order['status'] == 'out_for_delivery') ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (order['status'] == 'confirmed')
                            FilledButton.tonal(
                              onPressed: () => _adminAction(
                                'admin_update_order_status',
                                order['id'] as String,
                                nextStatus: 'out_for_delivery',
                              ),
                              child: const Text('Out for delivery'),
                            ),
                          if (order['status'] == 'out_for_delivery') ...[
                            FilledButton.tonal(
                              onPressed: () => _adminAction(
                                'admin_update_order_status',
                                order['id'] as String,
                                nextStatus: 'completed',
                              ),
                              child: const Text('Complete'),
                            ),
                            OutlinedButton(
                              onPressed: () => _adminStatusWithReason(
                                order['id'] as String,
                                'failed_delivery',
                              ),
                              child: const Text('Failed delivery'),
                            ),
                          ],
                          OutlinedButton.icon(
                            onPressed: () =>
                                _recordCustomerCall(order['id'] as String),
                            icon: const Icon(Icons.call_outlined),
                            label: const Text('Record call'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          sectionTitle('Deposit verification'),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: db!
                .from('payment_submissions')
                .select('id,order_id,amount_birr,method,reference,submitted_at')
                .eq('state', 'submitted')
                .order('submitted_at'),
            builder: (context, paymentSnapshot) {
              if (paymentSnapshot.connectionState == ConnectionState.waiting)
                return const LinearProgressIndicator();
              if (paymentSnapshot.hasError)
                return infoCard(
                  'Payments unavailable',
                  'Could not load payment submissions.',
                );
              final payments = paymentSnapshot.data ?? [];
              if (payments.isEmpty)
                return infoCard(
                  'No deposits to verify',
                  'Submitted references are not treated as verified payments.',
                );
              return Column(
                children: payments
                    .map(
                      (p) => Card(
                        color: const Color(0xfffff8ee),
                        child: ListTile(
                          title: Text(
                            '${p['amount_birr']} birr · ${p['method']}',
                          ),
                          subtitle: Text(
                            'Order ${p['order_id']}\nReference: ${p['reference'] ?? 'Not provided'}',
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                            tooltip: 'Verify with actual transaction time',
                            onPressed: () => _verifyDeposit(p['id'] as String),
                            icon: const Icon(
                              Icons.verified_outlined,
                              color: ruby,
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
          const SizedBox(height: 18),
          sectionTitle('Refunds'),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: db!
                .from('refunds')
                .select('id,order_id,amount_birr,reason,status')
                .inFilter('status', ['requested', 'approved'])
                .order('created_at'),
            builder: (context, refundSnapshot) {
              if (refundSnapshot.connectionState == ConnectionState.waiting)
                return const LinearProgressIndicator();
              if (refundSnapshot.hasError)
                return infoCard(
                  'Refunds unavailable',
                  'Could not load refund records.',
                );
              final refunds = refundSnapshot.data ?? [];
              if (refunds.isEmpty)
                return infoCard(
                  'No refunds to process',
                  'Paid is recorded only after an actual transfer.',
                );
              return Column(
                children: refunds
                    .map(
                      (r) => Card(
                        color: const Color(0xfffff8ee),
                        child: ListTile(
                          title: Text(
                            '${r['amount_birr']} birr · ${r['status']}',
                          ),
                          subtitle: Text(
                            'Order ${r['order_id']}\n${r['reason']}',
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                            tooltip: 'Record refund transfer',
                            onPressed: () => _markRefundPaid(r['id'] as String),
                            icon: const Icon(
                              Icons.payments_outlined,
                              color: ruby,
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      );
    },
  );

  Widget adminCategories() => FutureBuilder<List<Map<String, dynamic>>>(
    future: db!
        .from('categories')
        .select('id,name,visible,sort_order')
        .order('sort_order'),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting)
        return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError)
        return infoCard('Categories unavailable', 'Could not load categories.');
      final rows = snapshot.data ?? [];
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilledButton.icon(
            onPressed: () => _editCategory(),
            icon: const Icon(Icons.add),
            label: const Text('Add category'),
          ),
          ...rows.indexed.map((entry) {
            final i = entry.$1;
            final c = entry.$2;
            return Card(
              color: const Color(0xfffff8ee),
              child: ListTile(
                title: Text(c['name'] as String),
                subtitle: Text(
                  c['visible']
                      ? 'Shown to customers'
                      : 'Hidden · historical references kept',
                ),
                leading: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: i == 0
                          ? null
                          : () => _moveCategory(c, rows[i - 1], -1),
                      icon: const Icon(Icons.keyboard_arrow_up),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: i == rows.length - 1
                          ? null
                          : () => _moveCategory(c, rows[i + 1], 1),
                      icon: const Icon(Icons.keyboard_arrow_down),
                    ),
                  ],
                ),
                trailing: Wrap(
                  children: [
                    IconButton(
                      tooltip: 'Rename',
                      onPressed: () => _editCategory(existing: c),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: c['visible'] ? 'Hide' : 'Show',
                      onPressed: () => _toggleCategory(c),
                      icon: Icon(
                        c['visible']
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      );
    },
  );

  Widget adminProducts() => FutureBuilder<List<Map<String, dynamic>>>(
    future: db!
        .from('products')
        .select(
          'id,name,description,price_birr,active,category_id,image_path,featured',
        )
        .order('created_at', ascending: false),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting)
        return const Center(child: CircularProgressIndicator());
      if (snapshot.hasError)
        return infoCard('Products unavailable', 'Could not load products.');
      final rows = snapshot.data ?? [];
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilledButton.icon(
            onPressed: () => _editProduct(),
            icon: const Icon(Icons.add),
            label: const Text('Add product'),
          ),
          ...rows.map(
            (p) => Card(
              color: const Color(0xfffff8ee),
              child: ListTile(
                title: Text(p['name'] as String),
                subtitle: Text(
                  '${p['price_birr']} birr · ${p['active'] ? 'Available' : 'Hidden'}',
                ),
                trailing: Wrap(
                  children: [
                    IconButton(
                      tooltip: 'Edit product',
                      onPressed: () => _editProduct(existing: p),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    Switch(
                      value: p['active'] as bool,
                      onChanged: (_) => _toggleProduct(p),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  Future<void> _editCategory({Map<String, dynamic>? existing}) async {
    final name = TextEditingController(
      text: existing == null ? '' : existing['name'] as String,
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add category' : 'Edit category'),
        content: TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Category name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            onPressed: () async {
              if (name.text.trim().isEmpty) return;
              try {
                if (existing == null) {
                  await db!.from('categories').insert({
                    'name': name.text.trim(),
                    'sort_order': DateTime.now().millisecondsSinceEpoch,
                  });
                } else {
                  await db!
                      .from('categories')
                      .update({'name': name.text.trim()})
                      .eq('id', existing['id']);
                }
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                setState(() {});
              } catch (e) {
                if (ctx.mounted)
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('Could not save category: $e')),
                  );
              }
            },
            child: Text(tr('Save')),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleCategory(Map<String, dynamic> category) async {
    try {
      await db!
          .from('categories')
          .update({'visible': !(category['visible'] as bool)})
          .eq('id', category['id']);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update category: $e')),
        );
    }
  }

  Future<void> _moveCategory(
    Map<String, dynamic> category,
    Map<String, dynamic> neighbor,
    int direction,
  ) async {
    try {
      final a = category['sort_order'] as int;
      final b = neighbor['sort_order'] as int;
      await db!
          .from('categories')
          .update({'sort_order': b})
          .eq('id', category['id']);
      await db!
          .from('categories')
          .update({'sort_order': a})
          .eq('id', neighbor['id']);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not reorder category: $e')),
        );
    }
  }

  Future<void> _toggleProduct(Map<String, dynamic> product) async {
    try {
      await db!
          .from('products')
          .update({'active': !(product['active'] as bool)})
          .eq('id', product['id']);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not update product: $e')));
    }
  }

  Future<void> _editProduct({Map<String, dynamic>? existing}) async {
    final name = TextEditingController(
      text: existing == null ? '' : existing['name'] as String,
    );
    final price = TextEditingController(
      text: existing == null ? '' : existing['price_birr'].toString(),
    );
    final description = TextEditingController(
      text: existing?['description'] as String? ?? '',
    );
    XFile? image;
    String? categoryId = existing?['category_id'] as String?;
    bool featured = existing?['featured'] as bool? ?? false;
    final categories = await fetchCategories();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: Text(existing == null ? 'Add product' : 'Edit product'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Product name'),
                ),
                TextField(
                  controller: price,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Price in birr'),
                ),
                TextField(
                  controller: description,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                DropdownButtonFormField<String>(
                  initialValue: categories.any((c) => c['id'] == categoryId)
                      ? categoryId
                      : null,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: categories
                      .map(
                        (c) => DropdownMenuItem(
                          value: c['id'] as String,
                          child: Text(c['name'] as String),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => refresh(() => categoryId = value),
                ),
                SwitchListTile(
                  title: const Text('Feature on home'),
                  value: featured,
                  onChanged: (value) => refresh(() => featured = value),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final picked = await ImagePicker().pickImage(
                      source: ImageSource.gallery,
                      maxWidth: 1800,
                      maxHeight: 1800,
                      imageQuality: 85,
                    );
                    if (ctx.mounted && picked != null)
                      refresh(() => image = picked);
                  },
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(
                    image == null ? 'Choose product photo' : 'Photo selected',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Cancel')),
            ),
            FilledButton(
              onPressed: () async {
                final amount = int.tryParse(price.text);
                if (name.text.trim().isEmpty || amount == null || amount < 0)
                  return;
                try {
                  final fields = {
                    'name': name.text.trim(),
                    'description': description.text.trim(),
                    'price_birr': amount,
                    'category_id': categoryId,
                    'featured': featured,
                    if (image != null)
                      'image_path': await _uploadImage(
                        image!,
                        'product-images',
                      ),
                  };
                  if (existing == null) {
                    await db!.from('products').insert(fields);
                  } else {
                    await db!
                        .from('products')
                        .update(fields)
                        .eq('id', existing['id']);
                  }
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  setState(() {});
                } catch (e) {
                  if (ctx.mounted)
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(content: Text('Could not save product: $e')),
                    );
                }
              },
              child: Text(tr('Save')),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    price.dispose();
    description.dispose();
  }

  Future<void> _adminAction(
    String rpc,
    String orderId, {
    String? reason,
    String? nextStatus,
  }) async {
    try {
      await db!.rpc(
        rpc,
        params: {
          'p_order': orderId,
          if (reason != null) 'p_reason': reason,
          if (nextStatus != null) 'p_next': nextStatus,
        },
      );
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Order action failed: $error')));
    }
  }

  Future<void> _salesReport() async {
    var days = 7;
    Future<dynamic> load() {
      final now = DateTime.now();
      final start = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(Duration(days: days - 1));
      return db!.rpc(
        'admin_sales_summary',
        params: {
          'p_from': start.toUtc().toIso8601String(),
          'p_to': now.toUtc().toIso8601String(),
        },
      );
    }

    var report = load();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('Sales report'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: days,
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('Today')),
                      DropdownMenuItem(value: 7, child: Text('Last 7 days')),
                      DropdownMenuItem(value: 30, child: Text('Last 30 days')),
                    ],
                    onChanged: (value) {
                      if (value != null)
                        refresh(() {
                          days = value;
                          report = load();
                        });
                    },
                  ),
                  FutureBuilder<dynamic>(
                    future: report,
                    builder: (ctx, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting)
                        return const CircularProgressIndicator();
                      if (snapshot.hasError)
                        return const Text('Report unavailable.');
                      final data = snapshot.data as Map<String, dynamic>? ?? {};
                      return Column(
                        children: [
                          ListTile(
                            title: const Text('Completed sales'),
                            trailing: Text(
                              '${data['completed_sales_birr'] ?? 0} birr',
                            ),
                          ),
                          ListTile(
                            title: const Text('Average order'),
                            trailing: Text(
                              '${data['average_order_birr'] ?? 0} birr',
                            ),
                          ),
                          ListTile(
                            title: const Text('Refunds paid'),
                            trailing: Text(
                              '${data['refunds_paid_birr'] ?? 0} birr',
                            ),
                          ),
                          ListTile(
                            title: const Text('Own stock retail value'),
                            trailing: Text(
                              '${data['own_stock_retail_value_birr'] ?? 0} birr',
                            ),
                          ),
                          for (final key in [
                            'orders',
                            'pending',
                            'confirmed',
                            'out_for_delivery',
                            'completed',
                            'failed_delivery',
                            'rejected',
                            'cancelled',
                          ])
                            ListTile(
                              title: Text(key.replaceAll('_', ' ')),
                              trailing: Text('${data[key] ?? 0}'),
                            ),
                          for (final section in [
                            'top_items',
                            'top_customers',
                            'rejection_reasons',
                          ]) ...[
                            const Divider(),
                            Text(
                              section.replaceAll('_', ' '),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            for (final row in (data[section] as List? ?? []))
                              ListTile(
                                title: Text(
                                  '${row['name'] ?? row['reason'] ?? ''}',
                                ),
                                trailing: Text(
                                  '${row['quantity'] ?? row['total_birr'] ?? row['count'] ?? 0}',
                                ),
                              ),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Close')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _broadcasts() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Promotional broadcasts'),
        content: SizedBox(
          width: 440,
          height: 400,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: db!
                .from('notification_broadcasts')
                .select('title,scheduled_at,processed_at,recipient_count')
                .order('created_at', ascending: false),
            builder: (ctx, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting)
                return const Center(child: CircularProgressIndicator());
              if (snapshot.hasError)
                return const Text('Broadcast history is unavailable.');
              final rows = snapshot.data ?? [];
              if (rows.isEmpty)
                return const Text('No broadcasts scheduled yet.');
              return ListView(
                children: rows
                    .map(
                      (row) => ListTile(
                        title: Text(row['title'] as String),
                        subtitle: Text(
                          '${row['scheduled_at']} · ${row['processed_at'] == null ? 'Scheduled' : 'Processed for ${row['recipient_count']} accounts'}',
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Close')),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _composeBroadcast();
            },
            child: const Text('Compose'),
          ),
        ],
      ),
    );
  }

  Future<void> _composeBroadcast() async {
    final title = TextEditingController(), body = TextEditingController();
    var language = 'all';
    DateTime? scheduled;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('Compose broadcast'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: title,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                TextField(
                  controller: body,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Message'),
                ),
                DropdownButtonFormField<String>(
                  initialValue: language,
                  items: const [
                    DropdownMenuItem(
                      value: 'all',
                      child: Text('All languages'),
                    ),
                    DropdownMenuItem(value: 'en', child: Text('English')),
                    DropdownMenuItem(value: 'am', child: Text('Amharic')),
                    DropdownMenuItem(value: 'om', child: Text('Afaan Oromo')),
                  ],
                  onChanged: (value) =>
                      refresh(() => language = value ?? 'all'),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final date = await showDatePicker(
                      context: ctx,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      initialDate: DateTime.now(),
                    );
                    if (date == null || !ctx.mounted) return;
                    final time = await showTimePicker(
                      context: ctx,
                      initialTime: TimeOfDay.now(),
                    );
                    if (time == null || !ctx.mounted) return;
                    refresh(
                      () => scheduled = DateTime(
                        date.year,
                        date.month,
                        date.day,
                        time.hour,
                        time.minute,
                      ),
                    );
                  },
                  icon: const Icon(Icons.schedule),
                  label: Text(scheduled?.toString() ?? 'Send when eligible'),
                ),
                const Text(
                  'Promotions respect opt-out, the daily limit and quiet hours.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Cancel')),
            ),
            FilledButton(
              onPressed: () async {
                if (title.text.trim().isEmpty || body.text.trim().isEmpty)
                  return;
                try {
                  await db!.rpc(
                    'admin_schedule_broadcast',
                    params: {
                      'p_title': title.text.trim(),
                      'p_body': body.text.trim(),
                      'p_language': language == 'all' ? null : language,
                      'p_scheduled_at': (scheduled ?? DateTime.now())
                          .toUtc()
                          .toIso8601String(),
                    },
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Broadcast scheduled.')),
                    );
                } catch (e) {
                  if (ctx.mounted)
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(
                        content: Text('Could not schedule broadcast: $e'),
                      ),
                    );
                }
              },
              child: const Text('Schedule'),
            ),
          ],
        ),
      ),
    );
    title.dispose();
    body.dispose();
  }

  Future<void> _adminStatusWithReason(String orderId, String nextStatus) async {
    final reason = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Record failed delivery'),
        content: TextField(
          controller: reason,
          decoration: const InputDecoration(labelText: 'Reason required'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Back')),
          ),
          FilledButton(
            onPressed: () {
              if (reason.text.trim().isEmpty) return;
              Navigator.pop(ctx);
              _adminAction(
                'admin_update_order_status',
                orderId,
                nextStatus: nextStatus,
                reason: reason.text.trim(),
              );
            },
            child: const Text('Save outcome'),
          ),
        ],
      ),
    );
    reason.dispose();
  }

  Future<void> _recordCustomerCall(String orderId) async {
    final notes = TextEditingController();
    var outcome = 'answered';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('Record customer call'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: outcome,
                decoration: const InputDecoration(labelText: 'Call outcome'),
                items: const [
                  DropdownMenuItem(value: 'answered', child: Text('Answered')),
                  DropdownMenuItem(
                    value: 'no_answer',
                    child: Text('No answer'),
                  ),
                  DropdownMenuItem(value: 'busy', child: Text('Busy')),
                  DropdownMenuItem(
                    value: 'callback_requested',
                    child: Text('Call back requested'),
                  ),
                ],
                onChanged: (value) => refresh(() => outcome = value ?? outcome),
              ),
              TextField(
                controller: notes,
                decoration: const InputDecoration(
                  labelText: 'Agreement or notes (optional)',
                ),
                maxLines: 3,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Cancel')),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await db!.rpc(
                    'admin_record_customer_call',
                    params: {
                      'p_order': orderId,
                      'p_outcome': outcome,
                      'p_notes': notes.text.trim(),
                    },
                  );
                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);
                  if (mounted) setState(() {});
                } catch (e) {
                  if (ctx.mounted)
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(content: Text('Could not save call: $e')),
                    );
                }
              },
              child: const Text('Save call'),
            ),
          ],
        ),
      ),
    );
    notes.dispose();
  }

  Future<void> _rejectOrder(String orderId) async {
    final reason = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reject order'),
        content: TextField(
          controller: reason,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Reason (required)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(tr('Back')),
          ),
          FilledButton(
            onPressed: () {
              if (reason.text.trim().isEmpty) return;
              Navigator.pop(dialogContext);
              _adminAction(
                'admin_reject_order',
                orderId,
                reason: reason.text.trim(),
              );
            },
            child: const Text('Reject order'),
          ),
        ],
      ),
    );
  }

  Future<void> _proposeOrderRevision(String orderId) async {
    final items = await db!
        .from('order_items')
        .select('product_id,name_snapshot,quantity,unit_price_birr')
        .eq('order_id', orderId);
    if (items.isEmpty || !mounted) return;
    final reason = TextEditingController();
    final quantities = [
      for (final item in items)
        TextEditingController(text: '${item['quantity']}'),
    ];
    final prices = [
      for (final item in items)
        TextEditingController(text: '${item['unit_price_birr']}'),
    ];
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Propose revised terms'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: reason,
                  decoration: const InputDecoration(
                    labelText: 'Reason for changes',
                  ),
                ),
                const SizedBox(height: 12),
                ...items.indexed.map(
                  (entry) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      children: [
                        TextField(
                          controller: quantities[entry.$1],
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText:
                                '${entry.$2['name_snapshot']} · quantity (0 removes item)',
                          ),
                        ),
                        TextField(
                          controller: prices[entry.$1],
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Revised unit price in birr',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Text(
                  'The customer must accept these prices before confirmation.',
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Back')),
          ),
          FilledButton(
            onPressed: () async {
              if (reason.text.trim().isEmpty) return;
              final proposed = <Map<String, dynamic>>[];
              for (var i = 0; i < items.length; i++) {
                final quantity = int.tryParse(quantities[i].text);
                final price = int.tryParse(prices[i].text);
                if (quantity == null ||
                    quantity < 0 ||
                    quantity > 99 ||
                    price == null ||
                    price < 0)
                  return;
                if (quantity > 0 && items[i]['product_id'] != null)
                  proposed.add({
                    'product_id': items[i]['product_id'],
                    'quantity': quantity,
                    'unit_price_birr': price,
                  });
              }
              if (proposed.isEmpty) return;
              try {
                await db!.rpc(
                  'admin_propose_revision',
                  params: {
                    'p_order': orderId,
                    'p_reason': reason.text.trim(),
                    'p_items': proposed,
                  },
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (mounted) setState(() {});
              } catch (e) {
                if (ctx.mounted)
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('Could not propose revision: $e')),
                  );
              }
            },
            child: const Text('Send for customer approval'),
          ),
        ],
      ),
    );
    reason.dispose();
    for (final controller in quantities) {
      controller.dispose();
    }
    for (final controller in prices) {
      controller.dispose();
    }
  }

  Future<void> _verifyDeposit(String paymentId) async {
    final transactionTime = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Verify deposit'),
        content: TextField(
          controller: transactionTime,
          decoration: const InputDecoration(
            labelText: 'Actual payment time (ISO, e.g. 2026-12-21T10:30:00Z)',
          ),
          keyboardType: TextInputType.datetime,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Back')),
          ),
          FilledButton(
            onPressed: () {
              final time = DateTime.tryParse(transactionTime.text);
              if (time == null) return;
              Navigator.pop(ctx);
              _verifyDepositAt(paymentId, time);
            },
            child: const Text('Verified in account'),
          ),
        ],
      ),
    );
  }

  Future<void> _verifyDepositAt(String paymentId, DateTime paidAt) async {
    try {
      await db!.rpc(
        'admin_verify_deposit',
        params: {
          'p_payment': paymentId,
          'p_transaction_time': paidAt.toUtc().toIso8601String(),
          'p_verified': true,
          'p_note': null,
        },
      );
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Verification failed: $error')));
    }
  }

  Future<void> _markRefundPaid(String refundId) async {
    final destination = TextEditingController(),
        reference = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Record refund transfer'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: destination,
              decoration: const InputDecoration(labelText: 'Destination'),
            ),
            TextField(
              controller: reference,
              decoration: const InputDecoration(
                labelText: 'Transfer reference',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Back')),
          ),
          FilledButton(
            onPressed: () {
              if (destination.text.trim().isEmpty ||
                  reference.text.trim().isEmpty)
                return;
              Navigator.pop(ctx);
              _markRefundPaidNow(
                refundId,
                destination.text.trim(),
                reference.text.trim(),
              );
            },
            child: const Text('Record paid'),
          ),
        ],
      ),
    );
  }

  Future<void> _markRefundPaidNow(
    String refundId,
    String destination,
    String reference,
  ) async {
    try {
      await db!.rpc(
        'admin_mark_refund_paid',
        params: {
          'p_refund': refundId,
          'p_destination': destination,
          'p_reference': reference,
        },
      );
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Refund record failed: $error')));
    }
  }

  Future<void> authDialog({bool adminOnly = false}) async {
    final name = TextEditingController(),
        phone = TextEditingController(),
        pin = TextEditingController();
    var registering = false;
    var language = this.language;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: Text(
            registering ? 'Create your account' : 'Sign in with your phone',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (registering) ...[
                  TextField(
                    controller: name,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(labelText: tr('Your name')),
                  ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone number',
                    hintText: '+251 9…',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: pin,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(labelText: '4–6 digit PIN'),
                ),
                if (registering)
                  DropdownButtonFormField<String>(
                    initialValue: language,
                    decoration: InputDecoration(labelText: tr('Language')),
                    items: const [
                      DropdownMenuItem(value: 'en', child: Text('English')),
                      DropdownMenuItem(value: 'am', child: Text('አማርኛ')),
                      DropdownMenuItem(
                        value: 'om',
                        child: Text('Afaan Oromoo'),
                      ),
                    ],
                    onChanged: (value) =>
                        refresh(() => language = value ?? language),
                  ),
                if (!adminOnly)
                  TextButton(
                    onPressed: () => refresh(() => registering = !registering),
                    child: Text(
                      registering
                          ? 'Already have an account? Sign in'
                          : 'New to Rafi Shop? Create account',
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Cancel')),
            ),
            FilledButton(
              onPressed: db == null
                  ? null
                  : () async {
                      final rawPhone = phone.text.trim().replaceAll(
                        RegExp(r'[\s()-]'),
                        '',
                      );
                      final normalizedPhone = rawPhone.startsWith('0')
                          ? '+251${rawPhone.substring(1)}'
                          : rawPhone;
                      if (pin.text.length < 4 ||
                          pin.text.length > 6 ||
                          !RegExp(r'^\d+$').hasMatch(pin.text) ||
                          !normalizedPhone.startsWith('+')) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Enter a valid international phone number and a 4–6 digit PIN.',
                            ),
                          ),
                        );
                        return;
                      }
                      try {
                        if (registering) {
                          if (name.text.trim().isEmpty) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(content: Text('Enter your name.')),
                            );
                            return;
                          }
                          final result = await db!.auth.signUp(
                            phone: normalizedPhone,
                            password: pin.text,
                            data: {
                              'name': name.text.trim(),
                              'language': language,
                            },
                          );
                          if (result.session == null) {
                            if (ctx.mounted)
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Account created. Sign in when phone verification is complete.',
                                  ),
                                ),
                              );
                            return;
                          }
                        } else {
                          await db!.auth.signInWithPassword(
                            phone: normalizedPhone,
                            password: pin.text,
                          );
                        }
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        setState(() {});
                        _refreshAdmin();
                        _registerPushToken();
                      } catch (e) {
                        if (ctx.mounted)
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text(
                                registering
                                    ? 'Could not create account: $e'
                                    : 'Phone or PIN was not accepted.',
                              ),
                            ),
                          );
                      }
                    },
              child: Text(registering ? 'Create account' : 'Sign in'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    phone.dispose();
    pin.dispose();
  }

  Future<List<Map<String, dynamic>>> fetchCategories() async {
    if (db == null) return [];
    try {
      return await db!
          .from('categories')
          .select('id,name')
          .eq('visible', true)
          .order('sort_order');
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> fetchProducts({
    bool featured = false,
    String query = '',
    String? category,
  }) async {
    if (db == null) return [];
    try {
      var req = db!
          .from('products')
          .select('id,name,price_birr,image_path,featured')
          .eq('active', true);
      if (featured) req = req.eq('featured', true);
      if (category != null) req = req.eq('category_id', category);
      if (query.trim().isNotEmpty) req = req.ilike('name', '%${query.trim()}%');
      return await req.order('created_at', ascending: false).limit(40);
    } catch (_) {
      return [];
    }
  }

  Widget sectionTitle(String t) => Text(
    tr(t),
    style: const TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w800,
      color: ink,
    ),
  );
  Widget infoCard(String title, String text) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: const Color(0xfffff8ee),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 5),
        Text(text, style: const TextStyle(color: Color(0xff6b5a4d))),
      ],
    ),
  );
}
