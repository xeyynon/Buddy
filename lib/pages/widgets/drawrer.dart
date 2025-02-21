import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:timetable/pages/widgets/themes.dart';
import 'package:velocity_x/velocity_x.dart';

class MyDrawer extends StatelessWidget {
  const MyDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final imageUrl =
        "https://media.licdn.com/dms/image/v2/D5603AQF7ux6bNlasKw/profile-displayphoto-shrink_400_400/B56ZR5YVwWH0Ak-/0/1737203212144?e=1746057600&v=beta&t=oXsyMumLLrGHPLK2RG3xw8oFAkXWgnmr_hi5haGDHkU";

    final currentTheme = Theme.of(context);
    final isDarkMode = currentTheme.brightness == Brightness.dark;

    return Drawer(
      child: Container(
        color: currentTheme.canvasColor, // Using the theme canvas color
        child: ListView(
          children: [
            DrawerHeader(
              padding: EdgeInsets.zero,
              child: UserAccountsDrawerHeader(
                margin: EdgeInsets.zero,
                decoration: BoxDecoration(color: currentTheme.cardColor),
                accountName: Text(
                  "SURYA PRATIK",
                  style: TextStyle(
                    color: isDarkMode
                        ? Colors.white
                        : Colors.black, // Adjust text color
                  ),
                ),
                accountEmail: Text(
                  "suryapratik12@gmail.com",
                  style: TextStyle(
                    color: isDarkMode
                        ? Colors.white70
                        : Colors.black54, // Adjust text color
                  ),
                ),
                currentAccountPicture: CircleAvatar(
                  backgroundImage: NetworkImage(imageUrl),
                ),
              ),
            ),
            // Home ListTile with dynamic colors
            ListTile(
              leading: Icon(
                CupertinoIcons.home,
                color: isDarkMode
                    ? Colors.white
                    : Colors.black, // Icon color based on theme
              ),
              title: Text(
                "Home",
                textScaleFactor: 1.2,
                style: TextStyle(
                  color: isDarkMode
                      ? Colors.white
                      : Colors.black, // Text color based on theme
                ),
              ),
            ),
            // Profile ListTile with dynamic colors
            ListTile(
              leading: Icon(
                CupertinoIcons.profile_circled,
                color: isDarkMode
                    ? Colors.white
                    : Colors.black, // Icon color based on theme
              ),
              title: Text(
                "Profile",
                textScaleFactor: 1.2,
                style: TextStyle(
                  color: isDarkMode
                      ? Colors.white
                      : Colors.black, // Text color based on theme
                ),
              ),
            ),
            // Email ListTile with dynamic colors
            ListTile(
              leading: Icon(
                CupertinoIcons.mail,
                color: isDarkMode
                    ? Colors.white
                    : Colors.black, // Icon color based on theme
              ),
              title: Text(
                "Email Me",
                textScaleFactor: 1.2,
                style: TextStyle(
                  color: isDarkMode
                      ? Colors.white
                      : Colors.black, // Text color based on theme
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
