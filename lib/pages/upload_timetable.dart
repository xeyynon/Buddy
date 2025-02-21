import 'package:flutter/material.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';

class UploadTimetablePage extends StatefulWidget {
  const UploadTimetablePage({super.key});

  @override
  _UploadTimetablePageState createState() => _UploadTimetablePageState();
}

class _UploadTimetablePageState extends State<UploadTimetablePage> {
  bool _isUploading = false;
  double _opacity = 0.0;
  String? _fileName;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() => _opacity = 1.0);
      }
    });
  }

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

  // Function to pick file using flutter_file_dialog
  void _pickFile() async {
    final params = OpenFileDialogParams(
      dialogType: OpenFileDialogType.image,
      fileExtensionsFilter: [
        '.jpg',
        '.png',
        '.jpeg'
      ], // Specify allowed file types by extensions
    );

    final file = await FlutterFileDialog.pickFile(params: params);

    if (file != null) {
      setState(() {
        _fileName = file.split('/').last; // Extract file name
      });
    } else {
      setState(() {
        _fileName = null;
      });
    }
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
            child: SingleChildScrollView(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.upload_file, size: 100, color: Colors.blueAccent),
                  const SizedBox(height: 20),
                  const Text(
                    "Upload your timetable image",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: _isUploading ? null : _pickFile,
                    icon: _isUploading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(Icons.file_upload),
                    label: Text(_isUploading ? "Uploading..." : "Select File"),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 40, vertical: 15),
                      textStyle: const TextStyle(fontSize: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                  ),
                  if (_fileName != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 20),
                      child: Text(
                        'Selected file: $_fileName',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w500),
                      ),
                    ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _isUploading || _fileName == null
                        ? null
                        : _uploadTimetable,
                    child: _isUploading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2),
                          )
                        : const Text("Upload"),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 40, vertical: 15),
                      textStyle: const TextStyle(fontSize: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
