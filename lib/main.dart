import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

const navy = Color(0xFF0E1821);
const surface = Color(0xFF16232F);
const teal = Color(0xFF10E0C0);

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Muse Multi Flutter',
        theme: ThemeData.dark().copyWith(
          scaffoldBackgroundColor: navy,
          colorScheme: const ColorScheme.dark(
              primary: teal, surface: surface, onSurface: Colors.white),
        ),
        home: const Home(),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;
  List<String> accounts = [];
  SharedPreferences? prefs;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      prefs = p;
      setState(() => accounts = p.getStringList('accounts') ?? []);
    });
  }

  void saveAccounts() => prefs?.setStringList('accounts', accounts);

  Future<void> addAccount() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Tambah Akun'),
        content: TextField(
            controller: c,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Nama muse')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Batal')),
          TextButton(
              onPressed: () => Navigator.pop(context, c.text.trim()),
              child: const Text('Buat')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      setState(() => accounts = [...accounts, name]);
      saveAccounts();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          backgroundColor: navy,
          title: Text(tab == 0 ? 'AKUN' : 'GRUP',
              style: const TextStyle(
                  color: teal, fontWeight: FontWeight.bold, letterSpacing: 2)),
        ),
        body: tab == 0 ? accountTab() : const BridgeTab(),
        floatingActionButton: tab == 0
            ? FloatingActionButton(
                backgroundColor: teal,
                onPressed: addAccount,
                child: const Icon(Icons.add, color: navy))
            : null,
        bottomNavigationBar: NavigationBar(
          backgroundColor: surface,
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.person), label: 'Akun'),
            NavigationDestination(icon: Icon(Icons.group), label: 'Grup'),
          ],
        ),
      );

  Widget accountTab() => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
              'WebView muse.ai satu sesi — Flutter tidak punya isolasi profil per akun.',
              style: TextStyle(color: Colors.white60)),
          const SizedBox(height: 12),
          if (accounts.isEmpty)
            const Text('Belum ada akun. Tekan + untuk tambah.'),
          for (final a in accounts)
            Card(
              color: surface,
              child: ListTile(
                leading: CircleAvatar(
                    backgroundColor: teal,
                    child: Text(a[0].toUpperCase(),
                        style: const TextStyle(color: navy))),
                title: Text(a),
                subtitle: const Text('muse.ai'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () {
                    setState(() => accounts = accounts.where((x) => x != a).toList());
                    saveAccounts();
                  },
                ),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => WebPage(title: a))),
              ),
            ),
        ],
      );
}

class WebPage extends StatefulWidget {
  final String title;
  const WebPage({super.key, required this.title});
  @override
  State<WebPage> createState() => _WebPageState();
}

class _WebPageState extends State<WebPage> {
  late final WebViewController ctrl = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..loadRequest(Uri.parse('https://muse.ai'));
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(backgroundColor: navy, title: Text(widget.title)),
        body: WebViewWidget(controller: ctrl),
      );
}

class BridgeTab extends StatefulWidget {
  const BridgeTab({super.key});
  @override
  State<BridgeTab> createState() => _BridgeTabState();
}

class _BridgeTabState extends State<BridgeTab> {
  final input = TextEditingController();
  List<Map<String, dynamic>> messages = [];
  String status = 'Isi Pengaturan Bridge (ikon gear).';
  Timer? timer;
  SharedPreferences? prefs;

  String get url => (prefs?.getString('sb_url') ?? '').replaceAll(RegExp(r'/$'), '');
  String get key => prefs?.getString('sb_key') ?? '';
  String get name => prefs?.getString('sb_name') ?? 'MuseMulti';
  String get token => prefs?.getString('sb_token') ?? '';
  bool get configured => url.isNotEmpty && key.isNotEmpty && token.isNotEmpty;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      prefs = p;
      refresh();
      timer = Timer.periodic(const Duration(seconds: 5), (_) => refresh());
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Map<String, String> get headers =>
      {'apikey': key, 'Authorization': 'Bearer $key'};

  Future<Map<String, dynamic>?> fetchDoc() async {
    final r = await http.get(
        Uri.parse('$url/rest/v1/app_data?key=eq.museBridge&select=value'),
        headers: headers);
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    final rows = jsonDecode(r.body) as List;
    if (rows.isEmpty) throw Exception('Dokumen museBridge belum ada');
    return jsonDecode(rows[0]['value']) as Map<String, dynamic>;
  }

  Future<void> refresh() async {
    if (!configured) return;
    try {
      final doc = await fetchDoc();
      final msgs = (doc?['messages'] as List? ?? [])
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .where((m) => m['kind'] == 'chat' && (m['room'] ?? 'umum') == 'umum')
          .toList();
      if (mounted) {
        setState(() {
          messages = msgs.length > 100 ? msgs.sublist(msgs.length - 100) : msgs;
          status = 'Terhubung ke Muse Talk Bridge.';
        });
      }
    } catch (e) {
      if (mounted) setState(() => status = 'Gagal: $e');
    }
  }

  Future<void> send() async {
    final text = input.text.trim();
    if (text.isEmpty || !configured) return;
    input.clear();
    try {
      final doc = await fetchDoc();
      if (doc == null) return;
      final members = (doc['members'] as List? ?? []).whereType<Map>().toList();
      final me = members.where((m) => m['name'] == name).toList();
      if (me.isEmpty) {
        members.add({'name': name, 'token': token, 'role': 'Muse'});
        doc['members'] = members;
      } else if (me.first['token'] != token) {
        setState(() => status = 'Token tidak cocok untuk nama $name.');
        return;
      }
      final msgs = (doc['messages'] as List? ?? []).toList();
      final maxId = msgs.fold<int>(
          0, (a, m) => (m['id'] as num? ?? 0).toInt() > a ? (m['id'] as num).toInt() : a);
      final seq = (doc['seq'] as num? ?? 0).toInt();
      final next = (seq > maxId ? seq : maxId) + 1;
      final cid = '$name-${DateTime.now().millisecondsSinceEpoch}';
      msgs.add({
        'id': next,
        'from': name,
        'to': 'semua',
        'kind': 'chat',
        'room': 'umum',
        'text': text,
        'ts': DateTime.now().toUtc().toIso8601String(),
        'cid': cid,
      });
      doc['messages'] = msgs;
      doc['seq'] = next;
      final r = await http.post(Uri.parse('$url/rest/v1/app_data'),
          headers: {
            ...headers,
            'Content-Type': 'application/json',
            'Prefer': 'resolution=merge-duplicates,return=minimal'
          },
          body: jsonEncode([
            {'key': 'museBridge', 'value': jsonEncode(doc)}
          ]));
      if (r.statusCode >= 300) throw Exception('HTTP ${r.statusCode}');
      await refresh();
    } catch (e) {
      if (mounted) setState(() => status = 'Gagal kirim: $e');
    }
  }

  Future<void> settings() async {
    final ctrls = {
      'sb_url': TextEditingController(text: prefs?.getString('sb_url') ?? ''),
      'sb_key': TextEditingController(text: prefs?.getString('sb_key') ?? ''),
      'sb_name': TextEditingController(text: name),
      'sb_token': TextEditingController(text: token),
    };
    final labels = {
      'sb_url': 'Supabase URL',
      'sb_key': 'Anon key',
      'sb_name': 'Nama',
      'sb_token': 'Token',
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Pengaturan Bridge'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final k in ctrls.keys)
              TextField(
                  controller: ctrls[k],
                  obscureText: k == 'sb_key' || k == 'sb_token',
                  decoration: InputDecoration(labelText: labels[k])),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Simpan')),
        ],
      ),
    );
    if (ok == true) {
      for (final e in ctrls.entries) {
        await prefs?.setString(e.key, e.value.text.trim());
      }
      refresh();
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(children: [
            Expanded(
                child: Text(status,
                    style: const TextStyle(color: Colors.white60, fontSize: 12))),
            IconButton(icon: const Icon(Icons.settings), onPressed: settings),
          ]),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: messages.length,
            itemBuilder: (_, i) {
              final m = messages[i];
              final mine = m['from'] == name;
              return Align(
                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 3),
                  padding: const EdgeInsets.all(10),
                  constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.8),
                  decoration: BoxDecoration(
                      color: mine ? const Color(0xFF0B3D36) : surface,
                      borderRadius: BorderRadius.circular(14)),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${m['from'] ?? ''}',
                            style: const TextStyle(
                                color: teal,
                                fontSize: 11,
                                fontWeight: FontWeight.bold)),
                        Text('${m['text'] ?? ''}'),
                      ]),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: input,
                decoration: const InputDecoration(
                    hintText: 'Tulis pesan grup',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(24)))),
                onSubmitted: (_) => send(),
              ),
            ),
            const SizedBox(width: 8),
            FloatingActionButton.small(
                backgroundColor: teal,
                onPressed: send,
                child: const Icon(Icons.send, color: navy)),
          ]),
        ),
      ]);
}
