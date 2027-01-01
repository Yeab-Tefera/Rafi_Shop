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
  bool isAdmin = false;
  int adminSection = 0;
  bool get connected => supabaseConfigured;
  SupabaseClient? get db => connected ? Supabase.instance.client : null;

  @override
  void initState() {
    super.initState();
    _refreshAdmin();
  }

  Future<void> _refreshAdmin() async {
    if (db?.auth.currentUser == null) return;
    try {
      final role = await db!.from('user_roles').select('role').eq('user_id', db!.auth.currentUser!.id).eq('role', 'admin').maybeSingle();
      if (mounted) setState(() => isAdmin = role != null);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final pages = [home(), catalog(), cartPage(), orders(), account(), if (isAdmin) adminPage()];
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
              onPressed: () async { await db!.auth.signOut(); if(mounted)setState((){isAdmin=false;tab=0;}); },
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

  Widget adminPage() {
    if (db == null || !isAdmin) return infoCard('Admin access', 'Sign in with Rafi’s authorized admin account.');
    return Column(children:[Padding(padding:const EdgeInsets.all(10),child:SegmentedButton<int>(segments:const [ButtonSegment(value:0,label:Text('Orders'),icon:Icon(Icons.receipt_long)),ButtonSegment(value:1,label:Text('Products'),icon:Icon(Icons.inventory_2_outlined)),ButtonSegment(value:2,label:Text('Categories'),icon:Icon(Icons.category_outlined))],selected:{adminSection},onSelectionChanged:(selection)=>setState(()=>adminSection=selection.first))),Expanded(child:switch(adminSection){0=>adminOrders(),1=>adminProducts(),_=>adminCategories()})]);
  }

  Widget adminOrders() => FutureBuilder<List<Map<String, dynamic>>>(
      future: db!.from('orders').select('id,order_number,status,payment_state,total_birr,created_at,customer_id').order('created_at', ascending: false).limit(100),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return infoCard('Orders unavailable', 'Could not load orders. Check the connection and database policies.');
        final rows = snapshot.data ?? [];
        return ListView(padding: const EdgeInsets.all(16), children: [
          sectionTitle('Orders'),
          const SizedBox(height: 12),
          if (rows.isEmpty) infoCard('Admin orders', 'New customer orders will appear here.'),
          ...rows.map((order) => Card(
                color: const Color(0xfffff8ee),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Order #${order['order_number']} · ${order['total_birr']} birr', style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('Order: ${order['status']}  ·  Payment: ${order['payment_state']}'),
                    if (order['status'] == 'pending') ...[
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, children: [
                        FilledButton.tonal(onPressed: () => _adminAction('admin_confirm_order', order['id'] as String), child: const Text('Confirm')),
                        OutlinedButton(onPressed: () => _rejectOrder(order['id'] as String), child: const Text('Reject')),
                      ]),
                    ],
                  ]),
                ),
              )),
          const SizedBox(height: 18),
          sectionTitle('Deposit verification'),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: db!.from('payment_submissions').select('id,order_id,amount_birr,method,reference,submitted_at').eq('state','submitted').order('submitted_at'),
            builder: (context, paymentSnapshot) {
              if (paymentSnapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
              if (paymentSnapshot.hasError) return infoCard('Payments unavailable', 'Could not load payment submissions.');
              final payments = paymentSnapshot.data ?? [];
              if (payments.isEmpty) return infoCard('No deposits to verify', 'Submitted references are not treated as verified payments.');
              return Column(children: payments.map((p) => Card(color: const Color(0xfffff8ee), child: ListTile(
                title: Text('${p['amount_birr']} birr · ${p['method']}'),
                subtitle: Text('Order ${p['order_id']}\nReference: ${p['reference'] ?? 'Not provided'}'),
                isThreeLine: true,
                trailing: IconButton(tooltip: 'Verify with actual transaction time', onPressed: () => _verifyDeposit(p['id'] as String), icon: const Icon(Icons.verified_outlined, color: ruby)),
              ))).toList());
            },
          ),
          const SizedBox(height: 18),
          sectionTitle('Refunds'),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: db!.from('refunds').select('id,order_id,amount_birr,reason,status').inFilter('status',['requested','approved']).order('created_at'),
            builder: (context, refundSnapshot) {
              if (refundSnapshot.connectionState == ConnectionState.waiting) return const LinearProgressIndicator();
              if (refundSnapshot.hasError) return infoCard('Refunds unavailable', 'Could not load refund records.');
              final refunds = refundSnapshot.data ?? [];
              if (refunds.isEmpty) return infoCard('No refunds to process', 'Paid is recorded only after an actual transfer.');
              return Column(children: refunds.map((r) => Card(color: const Color(0xfffff8ee), child: ListTile(
                title: Text('${r['amount_birr']} birr · ${r['status']}'),
                subtitle: Text('Order ${r['order_id']}\n${r['reason']}'),
                isThreeLine: true,
                trailing: IconButton(tooltip: 'Record refund transfer', onPressed: () => _markRefundPaid(r['id'] as String), icon: const Icon(Icons.payments_outlined, color: ruby)),
              ))).toList());
            },
          ),
        ]);
      },
    );

  Widget adminCategories()=>FutureBuilder<List<Map<String,dynamic>>>(future:db!.from('categories').select('id,name,visible,sort_order').order('sort_order'),builder:(context,snapshot){if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());if(snapshot.hasError)return infoCard('Categories unavailable','Could not load categories.');final rows=snapshot.data??[];return ListView(padding:const EdgeInsets.all(16),children:[FilledButton.icon(onPressed:()=>_editCategory(),icon:const Icon(Icons.add),label:const Text('Add category')),...rows.indexed.map((entry){final i=entry.$1;final c=entry.$2;return Card(color:const Color(0xfffff8ee),child:ListTile(title:Text(c['name'] as String),subtitle:Text(c['visible']?'Shown to customers':'Hidden · historical references kept'),leading:Column(mainAxisAlignment:MainAxisAlignment.center,children:[IconButton(visualDensity:VisualDensity.compact,onPressed:i==0?null:()=>_moveCategory(c,rows[i-1],-1),icon:const Icon(Icons.keyboard_arrow_up)),IconButton(visualDensity:VisualDensity.compact,onPressed:i==rows.length-1?null:()=>_moveCategory(c,rows[i+1],1),icon:const Icon(Icons.keyboard_arrow_down))]),trailing:Wrap(children:[IconButton(tooltip:'Rename',onPressed:()=>_editCategory(existing:c),icon:const Icon(Icons.edit_outlined)),IconButton(tooltip:c['visible']?'Hide':'Show',onPressed:()=>_toggleCategory(c),icon:Icon(c['visible']?Icons.visibility_outlined:Icons.visibility_off_outlined))])));})]);});

  Widget adminProducts()=>FutureBuilder<List<Map<String,dynamic>>>(future:db!.from('products').select('id,name,price_birr,active,category_id').order('created_at',ascending:false),builder:(context,snapshot){if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());if(snapshot.hasError)return infoCard('Products unavailable','Could not load products.');final rows=snapshot.data??[];return ListView(padding:const EdgeInsets.all(16),children:[FilledButton.icon(onPressed:()=>_editProduct(),icon:const Icon(Icons.add),label:const Text('Add product')),...rows.map((p)=>Card(color:const Color(0xfffff8ee),child:ListTile(title:Text(p['name'] as String),subtitle:Text('${p['price_birr']} birr · ${p['active']?'Available':'Hidden'}'),trailing:Wrap(children:[IconButton(tooltip:'Edit product',onPressed:()=>_editProduct(existing:p),icon:const Icon(Icons.edit_outlined)),Switch(value:p['active'] as bool,onChanged:(_)=>_toggleProduct(p))]))))]);});

  Future<void> _editCategory({Map<String,dynamic>? existing})async{final name=TextEditingController(text:existing==null?'':existing['name'] as String);await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:Text(existing==null?'Add category':'Edit category'),content:TextField(controller:name,decoration:const InputDecoration(labelText:'Category name')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()async{if(name.text.trim().isEmpty)return;try{if(existing==null){await db!.from('categories').insert({'name':name.text.trim(),'sort_order':DateTime.now().millisecondsSinceEpoch});}else{await db!.from('categories').update({'name':name.text.trim()}).eq('id',existing['id']);}if(!ctx.mounted)return;Navigator.pop(ctx);setState((){});}catch(e){if(ctx.mounted)ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content:Text('Could not save category: $e')));}},child:const Text('Save'))]));}

  Future<void> _toggleCategory(Map<String,dynamic> category)async{try{await db!.from('categories').update({'visible':!(category['visible'] as bool)}).eq('id',category['id']);if(mounted)setState((){});}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not update category: $e')));}}

  Future<void> _moveCategory(Map<String,dynamic> category,Map<String,dynamic> neighbor,int direction)async{try{final a=category['sort_order'] as int;final b=neighbor['sort_order'] as int;await db!.from('categories').update({'sort_order':b}).eq('id',category['id']);await db!.from('categories').update({'sort_order':a}).eq('id',neighbor['id']);if(mounted)setState((){});}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not reorder category: $e')));}}

  Future<void> _toggleProduct(Map<String,dynamic> product)async{try{await db!.from('products').update({'active':!(product['active'] as bool)}).eq('id',product['id']);if(mounted)setState((){});}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not update product: $e')));}}

  Future<void> _editProduct({Map<String,dynamic>? existing})async{final name=TextEditingController(text:existing==null?'':existing['name'] as String);final price=TextEditingController(text:existing==null?'':existing['price_birr'].toString());final description=TextEditingController();await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:Text(existing==null?'Add product':'Edit product'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:name,decoration:const InputDecoration(labelText:'Product name')),TextField(controller:price,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Price in birr')),TextField(controller:description,decoration:const InputDecoration(labelText:'Description'))])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()async{final amount=int.tryParse(price.text);if(name.text.trim().isEmpty||amount==null||amount<0)return;try{final fields={'name':name.text.trim(),'description':description.text.trim(),'price_birr':amount};if(existing==null){await db!.from('products').insert(fields);}else{await db!.from('products').update(fields).eq('id',existing['id']);}if(!ctx.mounted)return;Navigator.pop(ctx);setState((){});}catch(e){if(ctx.mounted)ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content:Text('Could not save product: $e')));}},child:const Text('Save'))]));}

  Future<void> _adminAction(String rpc, String orderId, {String? reason}) async {
    try {
      await db!.rpc(rpc, params: {'p_order': orderId, if (reason != null) 'p_reason': reason});
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Order action failed: $error')));
    }
  }

  Future<void> _rejectOrder(String orderId) async {
    final reason = TextEditingController();
    await showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(
          title: const Text('Reject order'),
          content: TextField(controller: reason, autofocus: true, decoration: const InputDecoration(labelText: 'Reason (required)')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Back')),
            FilledButton(onPressed: () { if (reason.text.trim().isEmpty) return; Navigator.pop(dialogContext); _adminAction('admin_reject_order', orderId, reason: reason.text.trim()); }, child: const Text('Reject order')),
          ],
        ));
  }

  Future<void> _verifyDeposit(String paymentId) async {
    final transactionTime = TextEditingController();
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Verify deposit'),
      content: TextField(controller: transactionTime, decoration: const InputDecoration(labelText: 'Actual payment time (ISO, e.g. 2026-12-21T10:30:00Z)'), keyboardType: TextInputType.datetime),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Back')), FilledButton(onPressed: () { final time = DateTime.tryParse(transactionTime.text); if (time == null) return; Navigator.pop(ctx); _verifyDepositAt(paymentId,time); }, child: const Text('Verified in account'))],
    ));
  }

  Future<void> _verifyDepositAt(String paymentId, DateTime paidAt) async {
    try { await db!.rpc('admin_verify_deposit', params: {'p_payment':paymentId,'p_transaction_time':paidAt.toUtc().toIso8601String(),'p_verified':true,'p_note':null}); if(mounted)setState((){}); }
    catch(error) { if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Verification failed: $error'))); }
  }

  Future<void> _markRefundPaid(String refundId) async {
    final destination=TextEditingController(),reference=TextEditingController();
    await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Record refund transfer'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:destination,decoration:const InputDecoration(labelText:'Destination')),TextField(controller:reference,decoration:const InputDecoration(labelText:'Transfer reference'))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Back')),FilledButton(onPressed:(){if(destination.text.trim().isEmpty||reference.text.trim().isEmpty)return;Navigator.pop(ctx);_markRefundPaidNow(refundId,destination.text.trim(),reference.text.trim());},child:const Text('Record paid'))]));
  }

  Future<void> _markRefundPaidNow(String refundId,String destination,String reference) async {
    try { await db!.rpc('admin_mark_refund_paid',params:{'p_refund':refundId,'p_destination':destination,'p_reference':reference}); if(mounted)setState((){}); }
    catch(error) { if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Refund record failed: $error'))); }
  }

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
                _refreshAdmin();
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
