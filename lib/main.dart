import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const ruby = Color(0xffc61018);
const ink = Color(0xff0e0605);
const cream = Color(0xfffcedd8);
const gold = Color(0xffe9b979);
bool supabaseConfigured = false;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_ANON_KEY');
  if (url.isNotEmpty && key.isNotEmpty) {
    await Supabase.initialize(url: url, publishableKey: key);
    supabaseConfigured = true;
  }
  runApp(const RafiShopApp());
}

class RafiShopApp extends StatelessWidget {
  const RafiShopApp({super.key});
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
    home: const ShopShell(),
  );
}

class ShopShell extends StatefulWidget {
  const ShopShell({super.key});
  @override
  State<ShopShell> createState() => _ShopShellState();
}

class _ShopShellState extends State<ShopShell> {
  int tab = 0;
  final cart = <String, int>{};
  final cartProducts = <String, Map<String, dynamic>>{};
  final search = TextEditingController();
  final city = TextEditingController(text: 'Addis Ababa');
  final address = TextEditingController();
  bool get connected => supabaseConfigured;
  SupabaseClient? get db => connected ? Supabase.instance.client : null;

  @override
  Widget build(BuildContext context) {
    final pages = [home(), catalog(), cartPage(), orders(), account()];
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.auto_awesome, color: ruby),
            const SizedBox(width: 8),
            const Text(
              'Rafi Shop',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () => setState(() => tab = 3),
            icon: const Icon(Icons.person_outline),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: pages[tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            label: 'Home',
          ),
          const NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            label: 'Shop',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: cart.isNotEmpty,
              label: Text('${cart.values.fold<int>(0, (a, b) => a + b)}'),
              child: const Icon(Icons.shopping_bag_outlined),
            ),
            label: 'Cart',
          ),
          const NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            label: 'Orders',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Account',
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
          hintText: 'Search products',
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
                    onPressed: () => setState(() => tab = 1),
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
        decoration: const InputDecoration(
          hintText: 'Search products',
          prefixIcon: Icon(Icons.search),
        ),
      ),
      const SizedBox(height: 16),
      products(),
    ],
  );

  Widget products({bool featured = false}) =>
      FutureBuilder<List<Map<String, dynamic>>>(
        future: fetchProducts(featured: featured, query: search.text),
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
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Submit order'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: city,
                  decoration: const InputDecoration(labelText: 'City'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: address,
                  decoration: const InputDecoration(
                    labelText: 'Address or area (optional)',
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
              child: const Text('Back'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await db!.rpc(
                    'place_order',
                    params: {
                      'p_city': city.text,
                      'p_address': address.text,
                      'p_lat': null,
                      'p_lng': null,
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
              child: const Text('Submit order'),
            ),
          ],
        ),
      ),
    );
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
          .select('id,order_number,status,payment_state,total_birr,created_at')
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
                  ),
                ),
              )
              .toList(),
        );
      },
    );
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
          label: const Text('Sign in or create account'),
        ),
      ] else ...[
        ListTile(
          leading: const CircleAvatar(child: Icon(Icons.person)),
          title: Text(db!.auth.currentUser!.email ?? 'Signed in'),
          subtitle: const Text('Customer account'),
        ),
        OutlinedButton(
          onPressed: () => db!.auth.signOut(),
          child: const Text('Sign out'),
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

  Future<void> authDialog() async {
    final email = TextEditingController(), password = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign in or create account'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: db == null
                ? null
                : () async {
                    try {
                      await db!.auth.signInWithPassword(
                        email: email.text,
                        password: password.text,
                      );
                    } catch (_) {
                      try {
                        await db!.auth.signUp(
                          email: email.text,
                          password: password.text,
                        );
                      } catch (e) {
                        if (!ctx.mounted) return;
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text('Could not sign in: $e')),
                        );
                        return;
                      }
                    }
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    setState(() {});
                  },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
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
  }) async {
    if (db == null) return [];
    try {
      var req = db!
          .from('products')
          .select('id,name,price_birr,image_path,featured')
          .eq('active', true);
      if (featured) req = req.eq('featured', true);
      if (query.trim().isNotEmpty) req = req.ilike('name', '%${query.trim()}%');
      return await req.order('created_at', ascending: false).limit(40);
    } catch (_) {
      return [];
    }
  }

  Widget sectionTitle(String t) => Text(
    t,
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
