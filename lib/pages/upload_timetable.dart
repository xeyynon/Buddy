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
  final bool _isUploading = false;
  double _opacity = 0.0;
  String? _filePath;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _opacity = 1.0);
    });
  }

  void _pickFile() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'png', 'jpeg', 'pdf', 'xlsx', 'docx'],
    );

    if (result != null && result.files.single.path != null) {
      setState(() {
        _filePath = result.files.single.path!;
      });
    }
  }

  void _removeFile() {
    setState(() {
      _filePath = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 600),
          opacity: _opacity,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: _filePath == null
                ? _buildUploadUI() // Show upload UI if no file is selected
                : _buildFilePreview(), // Show file preview if file is uploaded
          ),
        ),
      ),
    );
  }

  // ✅ Upload UI (Before file selection)
  Widget _buildUploadUI() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.upload_file, size: 100, color: Colors.blueAccent),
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
            padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 15),
            textStyle: const TextStyle(fontSize: 16),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          ),
        ),
      ],
    );
  }

  // ✅ File Preview UI (After file selection)
  Widget _buildFilePreview() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _filePath!.endsWith('.jpg') ||
                _filePath!.endsWith('.png') ||
                _filePath!.endsWith('.jpeg')
            ? Image.file(File(_filePath!),
                height: 200, fit: BoxFit.cover) // Show Image
            : Icon(Icons.insert_drive_file,
                size: 100, color: Colors.blueAccent), // Default for other files
        const SizedBox(height: 20),
        Text(
          "Uploaded File: ${_filePath!.split('/').last}",
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 20),
        ElevatedButton.icon(
          onPressed: _removeFile,
          icon: const Icon(Icons.delete, color: Colors.white),
          label: const Text(
            "Remove File",
            style: TextStyle(color: Colors.white),
          ),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 15),
            textStyle: const TextStyle(fontSize: 16),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
            backgroundColor: Colors.red,
          ),
        ),
      ],
    );
  }
}
