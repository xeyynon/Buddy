import 'package:flutter/material.dart';
import 'package:velocity_x/velocity_x.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  _RegisterPageState createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _idController = TextEditingController();
  final _passwordController = TextEditingController();
  bool isRegistering = false;

  void _onRegister() async {
    if (!_formKey.currentState!.validate()) return; // Validate form

    setState(() => isRegistering = true);
    await Future.delayed(const Duration(seconds: 2));
    setState(() => isRegistering = false);
    Navigator.pop(context); // Navigate back to login after registering
  }

  String? _validateEmail(String? value) {
    if (value == null || value.isEmpty) return "Email is required";
    if (!RegExp(r"^[a-zA-Z0-9._%+-]+@[a-zA-Z]+\.[a-zA-Z]{2,}$")
        .hasMatch(value)) {
      return "Enter a valid college email";
    }
    return null;
  }

  String? _validateID(String? value) {
    if (value == null || value.isEmpty) return "College ID is required";
    if (!RegExp(r"^[0-9]+$").hasMatch(value)) {
      return "College ID must be numeric";
    }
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
      child: SafeArea(
        child: Scaffold(
          resizeToAvoidBottomInset: true,
          backgroundColor: context.cardColor,
          body: Padding(
            padding: const EdgeInsets.all(20.0),
            child: SingleChildScrollView(
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Hero(
                        tag: "register_image",
                        child: Image.asset("assets/images/register.gif",
                            height: 150),
                      ),
                    ),
                    20.heightBox,
                    "Register".text.bold.xl4.color(context.accentColor).make(),
                    10.heightBox,
                    "Create your account".text.lg.make(),
                    20.heightBox,
                    TextFormField(
                      controller: _emailController,
                      decoration: const InputDecoration(
                        labelText: "College Email",
                        border: OutlineInputBorder(),
                      ),
                      validator: _validateEmail,
                    ),
                    10.heightBox,
                    TextFormField(
                      controller: _idController,
                      decoration: const InputDecoration(
                        labelText: "College ID",
                        border: OutlineInputBorder(),
                      ),
                      validator: _validateID,
                      keyboardType: TextInputType.number,
                    ),
                    10.heightBox,
                    TextFormField(
                      controller: _passwordController,
                      decoration: const InputDecoration(
                        labelText: "Password",
                        border: OutlineInputBorder(),
                      ),
                      obscureText: true,
                      validator: _validatePassword,
                    ),
                    30.heightBox,
                    Center(
                      child: ElevatedButton(
                        onPressed: isRegistering ? null : _onRegister,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.theme.colorScheme.primary,
                          shape: const StadiumBorder(),
                        ),
                        child: isRegistering
                            ? const CircularProgressIndicator(
                                color: Colors.white)
                            : "Register".text.color(Colors.white).make(),
                      ).wh(140, 50),
                    ),
                  ],
                ).p16(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
