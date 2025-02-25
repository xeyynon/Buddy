import 'package:flutter/material.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';

class UploadTimetablePage extends StatefulWidget {
  const UploadTimetablePage({super.key});

  @override
  _UploadTimetablePageState createState() => _UploadTimetablePageState();
}

class _UploadTimetablePageState extends State<UploadTimetablePage> {
  bool _isUploading = false;
  double _opacity = 0.0;
  String? _filePath;

  @override
  void initState() {
    super.initState();
    _loadSavedFile(); // Load previously uploaded file
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _opacity = 1.0);
    });
  }

  // ✅ Load previously uploaded file from SharedPreferences
  Future<void> _loadSavedFile() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    setState(() {
      _filePath = prefs.getString("uploaded_file");
    });
  }

  // ✅ Save the uploaded file path
  Future<void> _saveFile(String path) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString("uploaded_file", path);
    setState(() {
      _filePath = path;
    });
  }

  // ✅ Remove the uploaded file
  Future<void> _removeFile() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove("uploaded_file");
    setState(() {
      _filePath = null;
    });
  }

  // ✅ Pick a file using flutter_file_dialog
  void _pickFile() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        'jpg',
        'png',
        'jpeg',
        'pdf',
        'xlsx',
        'docx'
      ], // ✅ Supported formats
    );

    if (result != null && result.files.single.path != null) {
      _saveFile(result.files.single.path!);
    } else {
      // Handle file selection cancellation
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("No file selected."),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // ✅ Upload logic (simulated delay)
  void _uploadTimetable() async {
    setState(() => _isUploading = true);
    await Future.delayed(const Duration(seconds: 3));
    setState(() => _isUploading = false);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Timetable uploaded successfully!"),
        backgroundColor: Colors.green,
      ),
    );
  }

  bool get _canUpload => !_isUploading && _filePath != null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 600),
          opacity: _opacity,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: SingleChildScrollView(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.upload_file,
                      size: 100, color: Colors.blueAccent),
                  const SizedBox(height: 20),
                  const Text(
                    "Upload your timetable file",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: _isUploading ? null : _pickFile,
                    icon: _isUploading
                        ? const CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2)
                        : const Icon(Icons.file_upload),
                    label: Text(_isUploading ? "Uploading..." : "Select File"),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 40, vertical: 15),
                      textStyle: const TextStyle(fontSize: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30)),
                    ),
                  ),
                  if (_filePath != null) ...[
                    const SizedBox(height: 20),

                    // ✅ Display selected file name
                    Text(
                      'Selected file: ${_filePath!.split('/').last}',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w500),
                    ),

                    const SizedBox(height: 20),

                    // ✅ Preview if it's an image
                    if (_filePath!.endsWith('.jpg') ||
                        _filePath!.endsWith('.png') ||
                        _filePath!.endsWith('.jpeg'))
                      Image.file(File(_filePath!),
                          height: 200, fit: BoxFit.cover),

                    const SizedBox(height: 20),

                    // ✅ Upload button
                    ElevatedButton(
                      onPressed: _canUpload ? _uploadTimetable : null,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 40, vertical: 15),
                        textStyle: const TextStyle(fontSize: 16),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30)),
                      ),
                      child: _isUploading
                          ? const CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2)
                          : const Text("Upload"),
                    ),

                    const SizedBox(height: 10),

                    // ✅ Remove file button
                    TextButton.icon(
                      onPressed: _removeFile,
                      icon: const Icon(Icons.delete, color: Colors.red),
                      label: const Text("Remove File",
                          style: TextStyle(color: Colors.red)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
