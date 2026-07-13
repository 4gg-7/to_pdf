import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PDF document Scanner',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: Colors.teal,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: const DocumentScannerScreen(),
    );
  }
}

class DocumentScannerScreen extends StatefulWidget {
  const DocumentScannerScreen({super.key});
  @override
  State<DocumentScannerScreen> createState() => _DocumentScannerScreenState();
}

class _DocumentScannerScreenState extends State<DocumentScannerScreen> {
  List<String> _scannedImages = [];
  List<File> _savedPdfs = [];
  String? _saveFolderPath;
  int _selectedFilterIndex = 0;
  final List<double> _filterIntensities = [0.0, 0.5, 0.5, 0.5, 0.5];
  bool _isProcessing = false;
  int _currentPageIndex = 0;
  
  // Sensor menggunakan milik Google
  late DocumentScanner _documentScanner;

  final List<Map<String, dynamic>> _filters = [
    {'name': 'Asli', 'icon': Icons.image_outlined, 'matrix': null},
    {'name': 'Otomatis', 'icon': Icons.auto_fix_high, 'matrix': [1.5, 0, 0, 0, -40, 0, 1.5, 0, 0, -40, 0, 0, 1.5, 0, -40, 0, 0, 0, 1, 0]},
    {'name': 'Warna', 'icon': Icons.palette_outlined, 'matrix': [1.2, 0, 0, 0, 10, 0, 1.2, 0, 0, 10, 0, 0, 1.2, 0, 10, 0, 0, 0, 1, 0]},
    {'name': 'Hitam Putih', 'icon': Icons.invert_colors, 'matrix': [0.33, 0.59, 0.11, 0, 0, 0.33, 0.59, 0.11, 0, 0, 0.33, 0.59, 0.11, 0, 0, 0, 0, 0, 1, 0]},
    {'name': 'B&W', 'icon': Icons.filter_b_and_w, 'matrix': [1.5, 1.5, 1.5, 0, -160, 1.5, 1.5, 1.5, 0, -160, 1.5, 1.5, 1.5, 0, -160, 0, 0, 0, 1, 0]},
  ];

  @override
  void initState() {
    super.initState();
    // Konfigurasi Sensor Google: Mode BASE hanya mendukung cropping/editing kertas tanpa filter Google
    _documentScanner = DocumentScanner(
      options: DocumentScannerOptions(
        documentFormat: DocumentFormat.jpeg,
        mode: ScannerMode.base, 
        pageLimit: 100,
      ),
    );
    _initApp();
  }

  Future<void> _initApp() async {
    await _loadSaveFolder();
    if (_saveFolderPath != null) await _loadSavedFiles();
  }

  Future<void> _loadSaveFolder() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() { _saveFolderPath = prefs.getString('save_folder_path'); });
  }

  Future<void> _pickSaveFolder() async {
    bool granted = false;
    if (Platform.isAndroid) {
      if (await Permission.manageExternalStorage.request().isGranted || await Permission.storage.request().isGranted) granted = true;
    } else { granted = true; }

    if (granted) {
      String? selectedDirectory = await FilePicker.platform.getDirectoryPath();
      if (selectedDirectory != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('save_folder_path', selectedDirectory);
        setState(() => _saveFolderPath = selectedDirectory);
        _loadSavedFiles();
      }
    }
  }

  Future<void> _loadSavedFiles() async {
    if (_saveFolderPath == null) return;
    try {
      final directory = Directory(_saveFolderPath!);
      if (await directory.exists()) {
        final List<FileSystemEntity> entities = await directory.list().toList();
        final List<File> files = entities.whereType<File>().where((f) => f.path.toLowerCase().endsWith('.pdf')).toList();
        files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
        setState(() => _savedPdfs = files);
      }
    } catch (e) { debugPrint("Load error: $e"); }
  }

  List<double>? _getAppliedMatrix() {
    final base = _filters[_selectedFilterIndex]['matrix'];
    double intensity = _filterIntensities[_selectedFilterIndex];
    if (base == null || intensity == 0) return null;
    List<double> identity = [1,0,0,0,0, 0,1,0,0,0, 0,0,1,0,0, 0,0,0,1,0];
    List<double> result = List.from(identity);
    for (int i = 0; i < 20; i++) {
      result[i] = identity[i] + (base[i] - identity[i]) * intensity;
    }
    return result;
  }

  Future<void> _scan({bool isRetake = false}) async {
    if (_saveFolderPath == null) {
      _showFolderRequiredDialog();
      return;
    }
    try {
      // Menggunakan Sensor Kamera Milik Google untuk akurasi terbaik (Tanpa Filter Google)
      final result = await _documentScanner.scanDocument();
      if (result.images.isNotEmpty) {
        setState(() {
          if (isRetake) {
            _scannedImages[_currentPageIndex] = result.images.first;
          } else {
            _scannedImages.addAll(result.images);
            _currentPageIndex = _scannedImages.length - 1;
          }
        });
      }
    } catch (e) {
      debugPrint("Scan Error: $e");
    }
  }

  void _showFolderRequiredDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Pilih Folder"),
        content: const Text("Pilih folder penyimpanan terlebih dahulu."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Batal")),
          ElevatedButton(onPressed: () { Navigator.pop(context); _pickSaveFolder(); }, child: const Text("Pilih Folder")),
        ],
      ),
    );
  }

  Future<void> _showFileNameDialog() async {
    final TextEditingController controller = TextEditingController(text: "Dokumen_${DateTime.now().millisecondsSinceEpoch}");
    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Beri Nama File"),
        content: TextField(controller: controller, decoration: const InputDecoration(suffixText: ".pdf", border: OutlineInputBorder()), autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Batal")),
          ElevatedButton(onPressed: () { if (controller.text.trim().isNotEmpty) { Navigator.pop(context); _saveAsPdf(controller.text.trim()); } }, child: const Text("Simpan")),
        ],
      ),
    );
  }

  Future<void> _showRenameDialog(File file) async {
    TextEditingController controller = TextEditingController(text: p.basenameWithoutExtension(file.path));
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Ubah Nama File"),
        content: TextField(controller: controller, decoration: const InputDecoration(suffixText: ".pdf", border: OutlineInputBorder()), autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Batal")),
          ElevatedButton(
            onPressed: () async {
              if (controller.text.trim().isNotEmpty) {
                String name = controller.text.trim();
                if (!name.toLowerCase().endsWith('.pdf')) name += ".pdf";
                try { await file.rename(p.join(p.dirname(file.path), name)); Navigator.pop(context); _loadSavedFiles(); } catch (e) {}
              }
            },
            child: const Text("Ubah"),
          ),
        ],
      ),
    );
  }

  Future<void> _saveAsPdf(String baseName) async {
    if (_saveFolderPath == null) return;
    setState(() => _isProcessing = true);
    try {
      final pdf = pw.Document();
      final matrix = _getAppliedMatrix();
      for (var path in _scannedImages) {
        Uint8List bytes = await File(path).readAsBytes();
        if (matrix != null) bytes = await _applyFilterToBytes(bytes, matrix);
        pdf.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.all(0), build: (context) => pw.Center(child: pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.contain))));
      }
      final fileName = baseName.endsWith('.pdf') ? baseName : "$baseName.pdf";
      await File(p.join(_saveFolderPath!, fileName)).writeAsBytes(await pdf.save());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Berhasil disimpan."), backgroundColor: Colors.teal));
        setState(() { _scannedImages = []; _currentPageIndex = 0; });
        _loadSavedFiles();
      }
    } catch (e) { debugPrint("Save error: $e"); }
    finally { if (mounted) setState(() => _isProcessing = false); }
  }

  Future<Uint8List> _applyFilterToBytes(Uint8List bytes, List<double> matrix) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImage(frame.image, ui.Offset.zero, ui.Paint()..colorFilter = ui.ColorFilter.matrix(matrix));
    final imgRes = await recorder.endRecording().toImage(frame.image.width, frame.image.height);
    final data = await imgRes.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F0F),
      appBar: AppBar(
        title: Text(_scannedImages.isEmpty ? "Scan PDF" : "Halaman ${_currentPageIndex + 1}/${_scannedImages.length}", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        centerTitle: true, backgroundColor: Colors.transparent, elevation: 0,
        actions: [
          if (_saveFolderPath != null && _scannedImages.isEmpty) IconButton(icon: const Icon(Icons.folder_open), onPressed: _pickSaveFolder),
          if (_scannedImages.isNotEmpty) ...[
            IconButton(icon: const Icon(Icons.refresh), onPressed: () => _scan(isRetake: true), tooltip: "Foto Ulang"),
            IconButton(icon: const Icon(Icons.add_a_photo_outlined), onPressed: () => _scan(), tooltip: "Tambah Halaman"),
            IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() { _scannedImages = []; _currentPageIndex = 0; })),
          ]
        ],
      ),
      body: SafeArea(child: Column(children: [Expanded(child: _scannedImages.isEmpty ? (_saveFolderPath == null ? _buildNoFolderState() : (_savedPdfs.isEmpty ? _buildEmptyState() : _buildFileList())) : _buildEditorState())])),
      bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: const AdSpaceWidget())),
      floatingActionButton: _scannedImages.isEmpty && _saveFolderPath != null ? FloatingActionButton.extended(onPressed: () => _scan(), backgroundColor: Colors.teal, icon: const Icon(Icons.add_a_photo, color: Colors.white), label: const Text("SCAN BARU", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))) : null,
    );
  }

  Widget _buildNoFolderState() {
    return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.create_new_folder_outlined, size: 80, color: Colors.white24), const SizedBox(height: 24), const Text("Pilih Folder Penyimpanan", style: TextStyle(fontSize: 18, color: Colors.white70)), const SizedBox(height: 32), ElevatedButton.icon(onPressed: _pickSaveFolder, icon: const Icon(Icons.folder_shared), label: const Text("PILIH FOLDER"), style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12)))]));
  }

  Widget _buildEmptyState() { return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.folder_open_rounded, size: 80, color: Colors.teal), const SizedBox(height: 24), const Text("Belum Ada Dokumen", style: TextStyle(fontSize: 18, color: Colors.white70))])); }

  Widget _buildFileList() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text("Riwayat Dokumen", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white70)), Text("${_savedPdfs.length} File", style: const TextStyle(color: Colors.white38, fontSize: 12))])), Expanded(child: ListView.builder(padding: const EdgeInsets.all(16), itemCount: _savedPdfs.length, itemBuilder: (context, index) {
      final file = _savedPdfs[index]; final name = p.basename(file.path); final date = file.lastModifiedSync();
      return Container(margin: const EdgeInsets.only(bottom: 12), decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(16)), child: ListTile(leading: const Icon(Icons.picture_as_pdf, color: Colors.redAccent), title: Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)), subtitle: Text("${date.day}/${date.month}/${date.year} ${date.hour}:${date.minute.toString().padLeft(2, '0')}"), trailing: Row(mainAxisSize: MainAxisSize.min, children: [IconButton(icon: const Icon(Icons.edit_outlined, color: Colors.blueAccent, size: 20), onPressed: () => _showRenameDialog(file)), IconButton(icon: const Icon(Icons.share, color: Colors.teal, size: 20), onPressed: () => Share.shareXFiles([XFile(file.path)])), IconButton(icon: const Icon(Icons.delete_outline, color: Colors.white38, size: 20), onPressed: () => _confirmDelete(file))]), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => PdfViewerPage(path: file.path, title: name)))));
    }))]);
  }

  void _confirmDelete(File file) {
    showDialog(context: context, builder: (context) => AlertDialog(title: const Text("Hapus?"), content: Text("Hapus ${p.basename(file.path)}?"), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text("Batal")), TextButton(onPressed: () { file.deleteSync(); Navigator.pop(context); _loadSavedFiles(); }, child: const Text("Hapus", style: TextStyle(color: Colors.redAccent)))]));
  }

  Widget _buildEditorState() {
    return Column(children: [Expanded(child: Container(margin: const EdgeInsets.all(20), decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(20)), child: ClipRRect(borderRadius: BorderRadius.circular(20), child: PageView.builder(itemCount: _scannedImages.length, onPageChanged: (index) => setState(() => _currentPageIndex = index), itemBuilder: (context, index) => ColorFiltered(colorFilter: _getAppliedMatrix() != null ? ColorFilter.matrix(_getAppliedMatrix()!) : const ColorFilter.mode(Colors.transparent, BlendMode.dst), child: Image.file(File(_scannedImages[index]), fit: BoxFit.contain)))))), _buildFilterPanel()]);
  }

  Widget _buildFilterPanel() {
    double intensity = _filterIntensities[_selectedFilterIndex];
    return Container(padding: const EdgeInsets.fromLTRB(16, 24, 16, 16), decoration: BoxDecoration(color: const Color(0xFF1A1A1A), borderRadius: const BorderRadius.vertical(top: Radius.circular(32))), child: Column(mainAxisSize: MainAxisSize.min, children: [
      if (_selectedFilterIndex != 0) Slider(value: intensity, onChanged: (v) => setState(() => _filterIntensities[_selectedFilterIndex] = v)) else const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Text("Mode Asli", style: TextStyle(color: Colors.white38))),
      const SizedBox(height: 12),
      SizedBox(height: 90, child: ListView.builder(scrollDirection: Axis.horizontal, itemCount: _filters.length, itemBuilder: (context, i) {
        bool isSelected = _selectedFilterIndex == i;
        return GestureDetector(onTap: () => setState(() => _selectedFilterIndex = i), child: Container(width: 85, margin: const EdgeInsets.only(right: 12), decoration: BoxDecoration(color: isSelected ? Colors.teal : Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(16)), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(_filters[i]['icon'], color: isSelected ? Colors.white : Colors.white38), Text(_filters[i]['name'], style: const TextStyle(fontSize: 10))])));
      })),
      const SizedBox(height: 24),
      Row(children: [Expanded(child: OutlinedButton(onPressed: () => setState(() { _scannedImages = []; _currentPageIndex = 0; }), child: const Text("BATAL"))), const SizedBox(width: 12), Expanded(child: ElevatedButton(onPressed: _isProcessing ? null : _showFileNameDialog, child: _isProcessing ? const CircularProgressIndicator() : const Text("SIMPAN PDF")))]),
    ]));
  }

  @override
  void dispose() {
    _documentScanner.close();
    super.dispose();
  }
}

class PdfViewerPage extends StatelessWidget {
  final String path; final String title;
  const PdfViewerPage({super.key, required this.path, required this.title});
  @override
  Widget build(BuildContext context) { return Scaffold(appBar: AppBar(title: Text(title, style: const TextStyle(fontSize: 16)), backgroundColor: Colors.teal), body: PDFView(filePath: path, enableSwipe: true, swipeHorizontal: false, autoSpacing: true, pageFling: true), bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: const AdSpaceWidget()))); }
}

class AdSpaceWidget extends StatelessWidget {
  const AdSpaceWidget({super.key});
  @override
  Widget build(BuildContext context) { return Container(width: double.infinity, height: 60, decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white10)), child: const Center(child: Text("Sponsor Ad Space", style: TextStyle(color: Colors.white24, fontSize: 12, letterSpacing: 1.2)))); }
}
