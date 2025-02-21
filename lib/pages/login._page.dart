import 'package:flutter/material.dart';
import 'package:timetable/pages/utils/routes.dart';
import 'package:velocity_x/velocity_x.dart';
import 'package:flutter_animate/flutter_animate.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool isLoading = false;
  String username = "";

  void _handleLogin() async {
    setState(() => isLoading = true);

    // Button animation (shrinks on click)
    await Future.delayed(const Duration(milliseconds: 300));

    await Future.delayed(const Duration(seconds: 2));
    setState(() => isLoading = false);

    Navigator.pushReplacementNamed(context, MyRoutes.homeRoute);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.canvasColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Hero(
                  tag: "login_image",
                  child: Image.asset(
                    "assets/images/login_animation.gif",
                    height: 200,
                  ),
                ),
                const SizedBox(height: 20),

                // Dynamic Welcome Text
                Text(
                  username.isEmpty ? "Welcome" : "Welcome, $username",
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: context.accentColor,
                  ),
                ).animate().fade(duration: 300.ms),

                const SizedBox(height: 30),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32.0),
                  child: Column(
                    children: [
                      TextField(
                        onChanged: (value) {
                          setState(() => username = value);
                        },
                        decoration: InputDecoration(
                          labelText: "Username",
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        obscureText: true,
                        decoration: InputDecoration(
                          labelText: "Password",
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 40),

                      // Animated Login Button
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        transform: isLoading
                            ? Matrix4.diagonal3Values(0.95, 0.95, 1)
                            : Matrix4.identity(),
                        child: ElevatedButton(
                          onPressed: isLoading ? null : _handleLogin,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: context.theme.colorScheme.primary,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(25)),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 40, vertical: 15),
                          ),
                          child: isLoading
                              ? const CircularProgressIndicator(
                                  valueColor:
                                      AlwaysStoppedAnimation(Colors.white),
                                )
                              : const Text("Login",
                                  style: TextStyle(
                                      fontSize: 18, color: Colors.white)),
                        ),
                      ),

                      TextButton(
                        onPressed: () => Navigator.pushNamed(
                            context, MyRoutes.registerRoute),
                        child: const Text("Click to Register",
                            style: TextStyle(fontSize: 16)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
