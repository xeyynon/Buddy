import 'package:flutter/material.dart';
import 'package:timetable/pages/home_page.dart';
import 'package:timetable/pages/login._page.dart';
import 'package:timetable/pages/register_page.dart';
import 'package:timetable/pages/utils/routes.dart';
import 'package:timetable/pages/widgets/themes.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      themeMode: ThemeMode.system,
      theme: MyTheme.lightTheme(context),
      darkTheme: MyTheme.darkTheme(context),
      debugShowCheckedModeBanner: false,
      initialRoute: MyRoutes.homeRoute,
      routes: {
        "/": (context) => const LoginPage(),
        MyRoutes.loginRoute: (context) => const LoginPage(),
        MyRoutes.registerRoute: (context) => RegisterPage(),
        MyRoutes.homeRoute: (context) => const HomePage(),

        // MyRoutes.cartRoute: (context) => const CartPage(),
      },
    );
  }
}
