import 'package:flutter/material.dart';
import 'package:velocity_x/velocity_x.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  _RegisterPageState createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  bool isRegistering = false;

  void _onRegister() async {
    setState(() => isRegistering = true);
    await Future.delayed(const Duration(seconds: 2));
    setState(() => isRegistering = false);
    Navigator.pop(context); // Navigate back to login after registering
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: context.cardColor,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: SingleChildScrollView(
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
                  TextField(
                    decoration: InputDecoration(
                        labelText: "College Email",
                        border: OutlineInputBorder()),
                  ),
                  10.heightBox,
                  TextField(
                    decoration: InputDecoration(
                        labelText: "College ID", border: OutlineInputBorder()),
                  ),
                  10.heightBox,
                  TextField(
                    decoration: InputDecoration(
                        labelText: "Password", border: OutlineInputBorder()),
                    obscureText: true,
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
                          ? const CircularProgressIndicator(color: Colors.white)
                          : "Register".text.color(Colors.white).make(),
                    ).wh(140, 50),
                  ),
                ],
              ).p16(),
            ),
          ),
        ),
      ),
    );
  }
}
