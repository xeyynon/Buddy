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
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool isLoading = false;
  bool isPasswordVisible = false;

  void _handleLogin() async {
    if (!_formKey.currentState!.validate()) return; // Validate form

    setState(() => isLoading = true);

    // Button animation (shrinks on click)
    await Future.delayed(const Duration(milliseconds: 300));

    await Future.delayed(const Duration(seconds: 2));
    setState(() => isLoading = false);

    Navigator.pushReplacementNamed(context, MyRoutes.homeRoute);
  }

  String? _validateUsername(String? value) {
    if (value == null || value.isEmpty) return "Username is required";
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return "Password is required";
    if (value.length < 6) return "Password must be at least 6 characters";
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(), // Hide keyboard on tap
      child: Scaffold(
        backgroundColor: context.canvasColor,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32.0),
                child: Form(
                  key: _formKey,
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
                        _usernameController.text.isEmpty
                            ? "Welcome"
                            : "Welcome, ${_usernameController.text}",
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: context.accentColor,
                        ),
                      ).animate().fade(duration: 300.ms),

                      const SizedBox(height: 30),
                      TextFormField(
                        controller: _usernameController,
                        onChanged: (value) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: "Username",
                          prefixIcon: const Icon(Icons.person),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        validator: _validateUsername,
                      ),
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: !isPasswordVisible,
                        decoration: InputDecoration(
                          labelText: "Password",
                          prefixIcon: const Icon(Icons.lock),
                          suffixIcon: IconButton(
                            icon: Icon(isPasswordVisible
                                ? Icons.visibility
                                : Icons.visibility_off),
                            onPressed: () => setState(
                                () => isPasswordVisible = !isPasswordVisible),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        validator: _validatePassword,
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
                              borderRadius: BorderRadius.circular(25),
                            ),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 40, vertical: 15),
                          ),
                          child: isLoading
                              ? const CircularProgressIndicator(
                                  valueColor:
                                      AlwaysStoppedAnimation(Colors.white),
                                )
                              : const Text(
                                  "Login",
                                  style: TextStyle(
                                      fontSize: 18, color: Colors.white),
                                ),
                        ),
                      ),

                      TextButton(
                        onPressed: () => Navigator.pushNamed(
                            context, MyRoutes.registerRoute),
                        child: const Text(
                          "Click to Register",
                          style: TextStyle(fontSize: 16),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
