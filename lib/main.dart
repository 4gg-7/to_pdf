import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PDF Scanner',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF006064)),
        useMaterial3: true,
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
  File? _scannedImage;
  String? _lastPdfPath;
  int _pageCount = 0;
  bool _isProcessing = false;
  late DocumentScanner _documentScanner;

  @override
  void initState() {
    super.initState();
    _documentScanner = DocumentScanner(
      options: DocumentScannerOptions(
        documentFormat: DocumentFormat.jpeg,
        mode: ScannerMode.full,
        pageLimit: 20,
      ),
    );
  }

  @override
  void dispose() {
    _documentScanner.close();
    super.dispose();
  }

  Future<void> _saveToFileManager() async {
    if (_lastPdfPath == null) return;
    final file = XFile(_lastPdfPath!);
    await Share.shareXFiles([file], text: 'Hasil Scan PDF');
  }

  Future<void> _scanAndConvert() async {
    try {
      final result = await _documentScanner.scanDocument();
      if (result.images.isEmpty) return;

      setState(() {
        _isProcessing = true;
      });

      final pdf = pw.Document();
      for (final imagePath in result.images) {
        final imageFile = File(imagePath);
        final imageBytes = await imageFile.readAsBytes();
        final image = pw.MemoryImage(imageBytes);

        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(0),
            build: (pw.Context context) {
              return pw.Center(
                child: pw.Image(image, fit: pw.BoxFit.contain),
              );
            },
          ),
        );
      }

      final output = await getExternalStorageDirectory() ?? await getApplicationDocumentsDirectory();
      final fileName = "Scan_${DateTime.now().millisecondsSinceEpoch}.pdf";
      final filePath = p.join(output.path, fileName);
      final file = File(filePath);
      
      await file.writeAsBytes(await pdf.save());

      setState(() {
        _scannedImage = File(result.images.first);
        _pageCount = result.images.length;
        _lastPdfPath = filePath;
      });

      if (mounted) {
        _showResultDialog(filePath, result.images.length);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e")),
        );
      }
    } finally {
      setState(() {
        _isProcessing = false;
      });
    }
  }

  void _showResultDialog(String path, int count) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Scan Berhasil'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Berhasil membuat PDF dengan $count halaman.'),
            const SizedBox(height: 12),
            const Text('Pilih "Simpan" untuk menyimpan ke File Manager.', style: TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              _saveToFileManager();
            },
            icon: const Icon(Icons.save_alt),
            label: const Text('Simpan Ke File'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('PDF Scanner'),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: Center(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // MENAMPILKAN LOGO APLIKASI
                Image.asset('web/icons/logo_dan_icon.png', height: 150),
                const SizedBox(height: 40),
                
                if (_isProcessing)
                  const Column(
                    children: [
                      CircularProgressIndicator(color: Colors.teal),
                      SizedBox(height: 20),
                      Text("Menyusun banyak halaman ke PDF..."),
                    ],
                  )
                else
                  Column(
                    children: [
                      InkWell(
                        onTap: _scanAndConvert,
                        borderRadius: BorderRadius.circular(100),
                        child: Container(
                          padding: const EdgeInsets.all(40),
                          decoration: BoxDecoration(
                            color: Colors.teal.shade50,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.teal, width: 4),
                          ),
                          child: const Icon(Icons.document_scanner_rounded, size: 80, color: Colors.teal),
                        ),
                      ),
                      const SizedBox(height: 25),
                      const Text(
                        "SCAN KERTAS",
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.teal),
                      ),
                    ],
                  ),
                if (_scannedImage != null && !_isProcessing) ...[
                  const SizedBox(height: 40),
                  Text("Terakhir: $_pageCount Halaman", style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(_scannedImage!, height: 180),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: _saveToFileManager,
                    icon: const Icon(Icons.folder_open),
                    label: const Text('Simpan ke File Manager'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ]
              ],
            ),
          ),
        ),
      ),
    );
  }
}
