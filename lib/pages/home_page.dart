import 'package:flutter/material.dart';
import 'package:velocity_x/velocity_x.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _selectedIndex = 0;

  final List<Widget> _pages = [
    Center(child: Text("Upload Timetable Page")),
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
    );
  }
}
