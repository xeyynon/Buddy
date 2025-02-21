import 'package:flutter/material.dart';
import 'package:timetable/pages/upload_timetable.dart';
import 'package:timetable/pages/widgets/drawrer.dart'; // Assuming this is the drawer widget you want to use.
import 'package:velocity_x/velocity_x.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _selectedIndex = 0;

  final List<Widget> _pages = [
    UploadTimetablePage(),
    Center(child: Text("Next Class Page")),
    Center(child: Text("Timetable Page")),
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _selectedIndex == 0
              ? "Upload Timetable"
              : _selectedIndex == 1
                  ? "Next Class"
                  : "Timetable",
        ),
        leading: _selectedIndex == 0
            ? null // No back button on "Upload Timetable"
            : IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  Navigator.pop(context); // Go back to the previous screen
                },
              ),
        actions: [
          _selectedIndex == 0
              ? Container() // No drawer button on "Upload Timetable" page
              : Builder(
                  builder: (context) => IconButton(
                    icon: const Icon(Icons.menu),
                    onPressed: () {
                      Scaffold.of(context).openDrawer(); // Open the drawer
                    },
                  ),
                ),
        ],
      ),
      backgroundColor: context.cardColor,
      bottomNavigationBar: BottomNavigationBar(
        items: const [
          BottomNavigationBarItem(
              icon: Icon(Icons.upload_file), label: "Upload"),
          BottomNavigationBarItem(
              icon: Icon(Icons.schedule), label: "Next Class"),
          BottomNavigationBarItem(
              icon: Icon(Icons.calendar_today), label: "Timetable"),
        ],
        currentIndex: _selectedIndex,
        selectedItemColor: context.theme.colorScheme.primary,
        onTap: _onItemTapped,
      ),
      body: SafeArea(
        child: _pages[_selectedIndex],
      ),
      drawer: const MyDrawer(), // Include the custom drawer here
    );
  }
}
