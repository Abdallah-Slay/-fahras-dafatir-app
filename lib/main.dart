import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';

void main() {
  runApp(const FahrasApp());
}

// ===================== MODELS =====================

class NotebookEntry {
  String id;
  String name;
  String page;

  NotebookEntry({required this.id, required this.name, required this.page});

  factory NotebookEntry.fromJson(Map<String, dynamic> j) => NotebookEntry(
        id: j['id']?.toString() ?? _newId('e'),
        name: (j['name'] ?? '').toString(),
        page: (j['page'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'page': page};
}

class Notebook {
  String id;
  String name;
  String color;
  List<NotebookEntry> entries;

  Notebook({
    required this.id,
    required this.name,
    required this.color,
    required this.entries,
  });

  factory Notebook.fromJson(Map<String, dynamic> j) => Notebook(
        id: j['id']?.toString() ?? _newId('nb'),
        name: (j['name'] ?? '').toString(),
        color: (j['color'] ?? '#A9822C').toString(),
        entries: ((j['entries'] as List?) ?? [])
            .map((e) => NotebookEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'color': color,
        'entries': entries.map((e) => e.toJson()).toList(),
      };
}

class AppData {
  List<Notebook> notebooks;
  AppData({required this.notebooks});

  factory AppData.fromJson(Map<String, dynamic> j) => AppData(
        notebooks: ((j['notebooks'] as List?) ?? [])
            .map((n) => Notebook.fromJson(n as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() =>
      {'notebooks': notebooks.map((n) => n.toJson()).toList()};
}

String _newId(String prefix) {
  final t = DateTime.now().microsecondsSinceEpoch;
  return '${prefix}_$t';
}

Color hexToColor(String hex) {
  var h = hex.replaceAll('#', '');
  if (h.length == 6) h = 'FF$h';
  return Color(int.parse(h, radix: 16));
}

const List<String> kPalette = [
  '#A9822C',
  '#8B2E3A',
  '#3E6259',
  '#5B4B8A',
  '#B0613B',
  '#446B8C',
];

// ===================== ARABIC HELPERS =====================

String normalizeAr(String s) {
  var out = s;
  out = out.replaceAll(RegExp(r'[\u064B-\u0652\u0670\u0640]'), '');
  out = out.replaceAll(RegExp(r'[إأآٱ]'), 'ا');
  out = out.replaceAll('ى', 'ي');
  out = out.replaceAll('ؤ', 'و');
  out = out.replaceAll('ئ', 'ي');
  out = out.replaceAll('ة', 'ه');
  out = out.replaceAll(RegExp(r'\s+'), ' ').trim();
  return out.toLowerCase();
}

int compareArabic(String a, String b) {
  return normalizeAr(a).compareTo(normalizeAr(b));
}

// ===================== SORTING =====================

enum SortMode { alphabetical, pageAsc, pageDesc }

String sortModeLabel(SortMode m) {
  switch (m) {
    case SortMode.alphabetical:
      return 'ترتيب أبجدي';
    case SortMode.pageAsc:
      return 'رقم الصفحة (تصاعدي)';
    case SortMode.pageDesc:
      return 'رقم الصفحة (تنازلي)';
  }
}

IconData sortModeIcon(SortMode m) {
  switch (m) {
    case SortMode.alphabetical:
      return Icons.sort_by_alpha;
    case SortMode.pageAsc:
      return Icons.arrow_upward;
    case SortMode.pageDesc:
      return Icons.arrow_downward;
  }
}

int comparePageEntries(NotebookEntry a, NotebookEntry b, bool ascending) {
  final an = int.tryParse(a.page.trim());
  final bn = int.tryParse(b.page.trim());
  if (an == null && bn == null) return 0;
  if (an == null) return 1; // entries without a page number go last
  if (bn == null) return -1;
  return ascending ? an.compareTo(bn) : bn.compareTo(an);
}

void applySort(List<NotebookEntry> entries, SortMode mode) {
  switch (mode) {
    case SortMode.alphabetical:
      entries.sort((a, b) => compareArabic(a.name, b.name));
      break;
    case SortMode.pageAsc:
      entries.sort((a, b) => comparePageEntries(a, b, true));
      break;
    case SortMode.pageDesc:
      entries.sort((a, b) => comparePageEntries(a, b, false));
      break;
  }
}

// ===================== REPOSITORY (local storage) =====================

class Repository {
  static Future<File> _dataFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/fahras_data.json');
  }

  static Future<AppData> load() async {
    try {
      final f = await _dataFile();
      if (await f.exists()) {
        final txt = await f.readAsString();
        return AppData.fromJson(jsonDecode(txt) as Map<String, dynamic>);
      }
    } catch (_) {}
    // first run: seed from bundled asset
    final raw = await rootBundle.loadString('assets/notebooks_data.json');
    final seeded = AppData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    await save(seeded);
    return seeded;
  }

  static Future<void> save(AppData data) async {
    final f = await _dataFile();
    await f.writeAsString(jsonEncode(data.toJson()));
  }
}

// ===================== APP ROOT =====================

class FahrasApp extends StatefulWidget {
  const FahrasApp({super.key});
  @override
  State<FahrasApp> createState() => _FahrasAppState();
}

class _FahrasAppState extends State<FahrasApp> {
  AppData? data;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final d = await Repository.load();
    setState(() => data = d);
  }

  Future<void> _persist() async {
    if (data != null) await Repository.save(data!);
  }

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF1E2B22);
    const paper = Color(0xFFF3ECDA);
    const brass = Color(0xFFA9822C);

    return MaterialApp(
      title: 'فهرس الدفاتر',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: ink,
          primary: ink,
          secondary: brass,
          surface: paper,
        ),
        scaffoldBackgroundColor: paper,
        fontFamily: 'Roboto',
        appBarTheme: const AppBarTheme(
          backgroundColor: ink,
          foregroundColor: paper,
          elevation: 0,
          centerTitle: false,
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: Color(0xFF8B2E3A),
          foregroundColor: Colors.white,
        ),
      ),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: data == null
          ? const Scaffold(
              backgroundColor: ink,
              body: Center(
                  child: CircularProgressIndicator(color: paper)))
          : HomePage(
              data: data!,
              onChanged: (d) {
                setState(() => data = d);
                _persist();
              },
            ),
    );
  }
}

// ===================== HOME PAGE =====================

class HomePage extends StatefulWidget {
  final AppData data;
  final ValueChanged<AppData> onChanged;
  const HomePage({super.key, required this.data, required this.onChanged});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String query = '';
  final searchCtrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final totalNames =
        data.notebooks.fold<int>(0, (s, n) => s + n.entries.length);

    return Scaffold(
      appBar: AppBar(
        title: const Text('فهرس الدفاتر',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'الإعدادات والنسخ الاحتياطي',
            onPressed: () => _openSettings(context),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: TextField(
              controller: searchCtrl,
              onChanged: (v) => setState(() => query = v.trim()),
              decoration: InputDecoration(
                hintText: 'دوّر على اسم في كل الدفاتر...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          searchCtrl.clear();
                          setState(() => query = '');
                        },
                      ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFF1E2B22), width: 2),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFF1E2B22), width: 2),
                ),
              ),
            ),
          ),
          Expanded(
            child: query.isNotEmpty
                ? _buildGlobalSearch(query)
                : _buildNotebookList(totalNames),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openAddNotebook(context),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildNotebookList(int totalNames) {
    final data = widget.data;
    if (data.notebooks.isEmpty) {
      return const _EmptyState(
        icon: Icons.menu_book_outlined,
        text: 'لسه معملتش أي دفتر.\nدوس على زرار (+) وابدأ أول دفتر.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 90),
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 4, bottom: 8),
          child: Text(
            'الدفاتر (${data.notebooks.length}) — إجمالي الأسماء $totalNames',
            style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFF586B5B)),
          ),
        ),
        ...data.notebooks.map((nb) => _NotebookCard(
              notebook: nb,
              onTap: () async {
                final changed = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => NotebookPage(
                      data: data,
                      notebookId: nb.id,
                      onChanged: widget.onChanged,
                    ),
                  ),
                );
                if (changed == true) setState(() {});
              },
            )),
      ],
    );
  }

  Widget _buildGlobalSearch(String q) {
    final data = widget.data;
    final nq = normalizeAr(q);
    final results = <MapEntry<Notebook, NotebookEntry>>[];
    for (final nb in data.notebooks) {
      for (final e in nb.entries) {
        if (normalizeAr(e.name).contains(nq)) {
          results.add(MapEntry(nb, e));
        }
      }
    }
    results.sort((a, b) => compareArabic(a.value.name, b.value.name));

    if (results.isEmpty) {
      return const _EmptyState(
        icon: Icons.search_off,
        text: 'مفيش نتايج للاسم ده.\nجرّب تكتب جزء أقصر من الاسم.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 90),
      itemCount: results.length,
      itemBuilder: (context, i) {
        final nb = results[i].key;
        final e = results[i].value;
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFD8CBA8)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(e.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15)),
              ),
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: hexToColor(nb.color),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(nb.name,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold)),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2B22),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('ص ${e.page.isEmpty ? '—' : e.page}',
                    style: const TextStyle(
                        color: Color(0xFFF3ECDA),
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openAddNotebook(BuildContext context) {
    final nameCtrl = TextEditingController();
    String chosen = kPalette[0];
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setSheet) {
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('دفتر جديد',
                    style:
                        TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'اسم الدفتر',
                    hintText: 'مثلاً: دفتر 2025',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('لون التبويب',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF586B5B))),
                const SizedBox(height: 8),
                Row(
                  children: kPalette.map((c) {
                    final sel = c == chosen;
                    return Padding(
                      padding: const EdgeInsets.only(left: 10),
                      child: GestureDetector(
                        onTap: () => setSheet(() => chosen = c),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: hexToColor(c),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: sel
                                  ? const Color(0xFF1E2B22)
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF1E2B22)),
                        onPressed: () {
                          final name = nameCtrl.text.trim();
                          if (name.isEmpty) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                  content: Text('اكتب اسم الدفتر الأول')),
                            );
                            return;
                          }
                          final data = widget.data;
                          data.notebooks.add(Notebook(
                            id: _newId('nb'),
                            name: name,
                            color: chosen,
                            entries: [],
                          ));
                          widget.onChanged(data);
                          Navigator.pop(ctx);
                        },
                        child: const Text('إنشاء الدفتر'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        });
      },
    );
  }

  void _openSettings(BuildContext context) {
    final data = widget.data;
    final totalNames =
        data.notebooks.fold<int>(0, (s, n) => s + n.entries.length);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('الإعدادات والنسخ الاحتياطي',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                      child: _StatBox(
                          value: '${data.notebooks.length}', label: 'دفاتر')),
                  const SizedBox(width: 8),
                  Expanded(
                      child:
                          _StatBox(value: '$totalNames', label: 'اسم')),
                ],
              ),
              const SizedBox(height: 14),
              _SettingsRow(
                title: 'تصدير نسخة احتياطية',
                subtitle: 'يحفظ كل الدفاتر والأسماء في ملف واحد تقدر تشاركه',
                buttonLabel: 'تصدير',
                onTap: () async {
                  await _exportBackup(data);
                },
              ),
              const SizedBox(height: 10),
              _SettingsRow(
                title: 'استيراد نسخة احتياطية',
                subtitle: 'يستبدل البيانات الحالية بملف نسخة سابقة',
                buttonLabel: 'استيراد',
                onTap: () async {
                  Navigator.pop(ctx);
                  await _importBackup(context);
                },
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFD8CBA8)),
                ),
                child: const Text(
                  'التطبيق شغّال بالكامل من غير إنترنت، والبيانات محفوظة جوه الهاتف. '
                  'لو هتغيّر الهاتف أو تعمل ضبط مصنع: اعمل "تصدير" الأول واحتفظ بالملف، '
                  'وبعدها اعمل "استيراد" على الهاتف الجديد.',
                  style: TextStyle(
                      fontSize: 12,
                      height: 1.9,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF586B5B)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _exportBackup(AppData data) async {
    final dir = await getTemporaryDirectory();
    final now = DateTime.now();
    final stamp =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final file = File('${dir.path}/نسخة-احتياطية-فهرس-الدفاتر-$stamp.json');
    await file.writeAsString(jsonEncode(data.toJson()));
    await Share.shareXFiles([XFile(file.path)],
        text: 'نسخة احتياطية من فهرس الدفاتر');
  }

  Future<void> _importBackup(BuildContext context) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (result == null || result.files.single.path == null) return;
    try {
      final file = File(result.files.single.path!);
      final txt = await file.readAsString();
      final parsed = AppData.fromJson(jsonDecode(txt) as Map<String, dynamic>);
      if (!context.mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('استيراد نسخة احتياطية'),
          content: const Text(
              'هيستبدل الاستيراد كل البيانات الحالية بالبيانات اللي في الملف. متأكد؟'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('استبدال')),
          ],
        ),
      );
      if (ok == true) {
        widget.onChanged(parsed);
        setState(() {});
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('تم الاستيراد بنجاح ✓')));
        }
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('الملف ده مش نسخة احتياطية صحيحة')));
      }
    }
  }
}

class _StatBox extends StatelessWidget {
  final String value;
  final String label;
  const _StatBox({required this.value, required this.label});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD8CBA8)),
      ),
      child: Column(
        children: [
          Text(value,
              style:
                  const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          Text(label,
              style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF586B5B))),
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final String buttonLabel;
  final VoidCallback onTap;
  const _SettingsRow(
      {required this.title,
      required this.subtitle,
      required this.buttonLabel,
      required this.onTap});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD8CBA8)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF586B5B),
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1E2B22)),
            onPressed: onTap,
            child: Text(buttonLabel),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const _EmptyState({required this.icon, required this.text});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: const Color(0xFF586B5B)),
            const SizedBox(height: 10),
            Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF586B5B),
                    height: 1.8)),
          ],
        ),
      ),
    );
  }
}

class _NotebookCard extends StatelessWidget {
  final Notebook notebook;
  final VoidCallback onTap;
  const _NotebookCard({required this.notebook, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = hexToColor(notebook.color);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
              color: Color(0x22000000), blurRadius: 10, offset: Offset(0, 4)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Row(
            children: [
              Container(
                width: 8,
                height: 68,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(16)),
                ),
              ),
              Expanded(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(notebook.name,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 3),
                      Text('${notebook.entries.length} اسم',
                          style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF586B5B))),
                    ],
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 12),
                child: Icon(Icons.chevron_left,
                    color: Color(0xFF586B5B)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ===================== NOTEBOOK DETAIL PAGE =====================

class NotebookPage extends StatefulWidget {
  final AppData data;
  final String notebookId;
  final ValueChanged<AppData> onChanged;
  const NotebookPage(
      {super.key,
      required this.data,
      required this.notebookId,
      required this.onChanged});

  @override
  State<NotebookPage> createState() => _NotebookPageState();
}

class _NotebookPageState extends State<NotebookPage> {
  String query = '';
  SortMode sortMode = SortMode.alphabetical;
  final searchCtrl = TextEditingController();
  final nameCtrl = TextEditingController();
  final pageCtrl = TextEditingController();

  Notebook? get notebook {
    try {
      return widget.data.notebooks.firstWhere((n) => n.id == widget.notebookId);
    } catch (_) {
      return null;
    }
  }

  void _save() {
    widget.onChanged(widget.data);
  }

  @override
  Widget build(BuildContext context) {
    final nb = notebook;
    if (nb == null) {
      return const Scaffold(body: Center(child: Text('الدفتر ده اتمسح')));
    }
    final c = hexToColor(nb.color);

    var entries = nb.entries;
    if (query.isNotEmpty) {
      final nq = normalizeAr(query);
      entries = entries.where((e) => normalizeAr(e.name).contains(nq)).toList();
    }
    entries = [...entries];
    applySort(entries, sortMode);

    return Scaffold(
        appBar: AppBar(
          title: Text(nb.name),
          actions: [
            PopupMenuButton<SortMode>(
              tooltip: 'ترتيب حسب',
              icon: Icon(sortModeIcon(sortMode)),
              onSelected: (v) => setState(() => sortMode = v),
              itemBuilder: (ctx) => SortMode.values
                  .map((m) => PopupMenuItem(
                        value: m,
                        child: Row(
                          children: [
                            Icon(sortModeIcon(m),
                                size: 18,
                                color: m == sortMode
                                    ? const Color(0xFF8B2E3A)
                                    : Colors.black54),
                            const SizedBox(width: 10),
                            Text(sortModeLabel(m),
                                style: TextStyle(
                                    fontWeight: m == sortMode
                                        ? FontWeight.bold
                                        : FontWeight.normal)),
                          ],
                        ),
                      ))
                  .toList(),
            ),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'rename') _renameNotebook(context, nb);
                if (v == 'delete') _deleteNotebook(context, nb);
              },
              itemBuilder: (ctx) => [
                const PopupMenuItem(
                    value: 'rename', child: Text('✏️ تعديل اسم الدفتر')),
                const PopupMenuItem(
                    value: 'delete', child: Text('🗑️ حذف الدفتر بالكامل')),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
              child: TextField(
                controller: searchCtrl,
                onChanged: (v) => setState(() => query = v.trim()),
                decoration: InputDecoration(
                  hintText: 'دوّر جوه الدفتر ده...',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: c, width: 1.5),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        hintText: 'اسم جديد...',
                        isDense: true,
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 1,
                    child: TextField(
                      controller: pageCtrl,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.text,
                      decoration: const InputDecoration(
                        hintText: 'صفحة',
                        isDense: true,
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: const Color(0xFF1E2B22),
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _addEntry(nb),
                      child: const Padding(
                        padding: EdgeInsets.all(10),
                        child: Icon(Icons.add, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
              child: Align(
                alignment: Alignment.centerRight,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAE0C4),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${entries.length} ${query.isNotEmpty ? 'نتيجة' : 'اسم — ${sortModeLabel(sortMode)}'}',
                    style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF586B5B)),
                  ),
                ),
              ),
            ),
            Expanded(
              child: entries.isEmpty
                  ? _EmptyState(
                      icon: Icons.folder_open_outlined,
                      text: query.isNotEmpty
                          ? 'مفيش أسماء بالوصف ده في الدفتر ده.'
                          : 'الدفتر لسه فاضي — ضيف أول اسم من فوق.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                      itemCount: entries.length,
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1, color: Color(0xFFD8CBA8)),
                      itemBuilder: (context, i) {
                        final e = entries[i];
                        return Container(
                          color: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(e.name,
                                    style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700),
                                    overflow: TextOverflow.ellipsis),
                              ),
                              Container(
                                margin: const EdgeInsets.only(left: 8),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1E2B22),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                    'ص ${e.page.isEmpty ? '—' : e.page}',
                                    style: const TextStyle(
                                        color: Color(0xFFF3ECDA),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold)),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                color: const Color(0xFFB9AF90),
                                onPressed: () => _deleteEntry(nb, e),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      );
  }

  void _addEntry(Notebook nb) {
    final name = nameCtrl.text.trim();
    final page = pageCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('اكتب الاسم الأول')));
      return;
    }
    setState(() {
      nb.entries.add(NotebookEntry(id: _newId('e'), name: name, page: page));
      nameCtrl.clear();
      pageCtrl.clear();
    });
    _save();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('اتضاف الاسم ✓')));
  }

  void _deleteEntry(Notebook nb, NotebookEntry e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف اسم'),
        content: Text('متأكد إنك عايز تمسح "${e.name}"؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (ok == true) {
      setState(() => nb.entries.removeWhere((x) => x.id == e.id));
      _save();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('اتمسح الاسم')));
    }
  }

  void _renameNotebook(BuildContext context, Notebook nb) async {
    final ctrl = TextEditingController(text: nb.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تعديل اسم الدفتر'),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('حفظ')),
        ],
      ),
    );
    if (newName != null && newName.isNotEmpty) {
      setState(() => nb.name = newName);
      _save();
    }
  }

  void _deleteNotebook(BuildContext context, Notebook nb) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الدفتر'),
        content: Text(
            'هيتمسح دفتر "${nb.name}" وكل الأسماء اللي جواه (${nb.entries.length}). متأكد؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف نهائي')),
        ],
      ),
    );
    if (ok == true) {
      widget.data.notebooks.removeWhere((x) => x.id == nb.id);
      widget.onChanged(widget.data);
      if (context.mounted) Navigator.pop(context, true);
    }
  }
}
