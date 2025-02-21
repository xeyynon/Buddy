import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart'; // For launching URLs

class MyDrawer extends StatelessWidget {
  final String userName;
  final String userEmail;

  // Default values set to "Guest" if no data is available
  const MyDrawer(
      {super.key, this.userName = "Guest", this.userEmail = "guest@gmail.com"});

  Future<void> _launchUrl(Uri url, BuildContext context) async {
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Could not open: ${url.toString()}")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final imageUrl =
        "https://media.licdn.com/dms/image/v2/D5603AQF7ux6bNlasKw/profile-displayphoto-shrink_400_400/B56ZR5YVwWH0Ak-/0/1737203212144?e=1746057600&v=beta&t=oXsyMumLLrGHPLK2RG3xw8oFAkXWgnmr_hi5haGDHkU";

    final currentTheme = Theme.of(context);
    final isDarkMode = currentTheme.brightness == Brightness.dark;

    final Color drawerBackgroundColor =
        isDarkMode ? Colors.black87 : Colors.white;

    return Drawer(
      child: Container(
        color: drawerBackgroundColor,
        child: Column(
          children: [
            // Drawer Header
            DrawerHeader(
              padding: EdgeInsets.zero,
              child: UserAccountsDrawerHeader(
                margin: EdgeInsets.zero,
                decoration: BoxDecoration(
                  color: isDarkMode ? Colors.black54 : Colors.blueGrey[100],
                ),
                accountName: Text(
                  userName, // Uses default "Guest" or login data
                  style: TextStyle(
                    color: isDarkMode ? Colors.white : Colors.black,
                  ),
                ),
                accountEmail: Text(
                  userEmail, // Uses default "guest@gmail.com" or login data
                  style: TextStyle(
                    color: isDarkMode ? Colors.white70 : Colors.black54,
                  ),
                ),
              ),
            ),

            // Home Option
            ListTile(
              leading: Icon(
                CupertinoIcons.home,
                color: isDarkMode ? Colors.white : Colors.black,
              ),
              title: Text(
                "Home",
                textScaleFactor: 1.2,
                style: TextStyle(
                  color: isDarkMode ? Colors.white : Colors.black,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
              },
            ),

            // Spacer to push "Developed By" to the bottom
            Spacer(),

            // Developed By Section as an ExpansionTile
            ExpansionTile(
              title: Text(
                "Developed By",
                textScaleFactor: 1.2,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isDarkMode ? Colors.white : Colors.black,
                ),
              ),
              children: [
                // Profile Image inside "Developed By" section
                CircleAvatar(
                  radius: 40,
                  backgroundImage: NetworkImage(imageUrl),
                ),
                SizedBox(height: 10),
                Text(
                  "Surya Pratik",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDarkMode ? Colors.white : Colors.black,
                  ),
                ),
                SizedBox(height: 10),

                // Email and LinkedIn Row (Side by Side)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Email Button
                    IconButton(
                      icon: Icon(CupertinoIcons.mail,
                          color: isDarkMode ? Colors.white : Colors.black),
                      onPressed: () {
                        final Uri emailUri = Uri(
                          scheme: 'mailto',
                          path: 'suryapratik12@gmail.com',
                          queryParameters: {'subject': 'Hello Surya!'},
                        );
                        _launchUrl(emailUri, context);
                      },
                    ),

                    SizedBox(width: 20),

                    // LinkedIn Button
                    IconButton(
                      icon: Icon(CupertinoIcons.link,
                          color: isDarkMode ? Colors.white : Colors.black),
                      onPressed: () {
                        final Uri linkedInUri = Uri.parse(
                            "https://www.linkedin.com/in/surya-pratik");
                        _launchUrl(linkedInUri, context);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
