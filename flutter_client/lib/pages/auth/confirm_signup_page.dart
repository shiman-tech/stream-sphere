import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_client/cubits/auth/auth_cubit.dart';
import 'package:flutter_client/pages/auth/login_page.dart';

import 'package:flutter_client/services/auth_service.dart';
import 'package:flutter_client/utils/utils.dart';

class ConfirmSignupPage extends StatefulWidget {
  final String email;
  const ConfirmSignupPage({super.key, required this.email});

  static route(String email) =>
      MaterialPageRoute(builder: (context) => ConfirmSignupPage(email: email));

  @override
  State<ConfirmSignupPage> createState() => _ConfirmSignupPageState();
}

class _ConfirmSignupPageState extends State<ConfirmSignupPage> {
  final otpController = TextEditingController();

  late TextEditingController emailController;
  final formKey = GlobalKey<FormState>();

  final AuthService authService = AuthService();

  @override
  void initState() {
    super.initState();

    emailController = TextEditingController(text: widget.email);
  }

  @override
  void dispose() {
    otpController.dispose();

    emailController.dispose();

    super.dispose();
  }

  void confirmSignup(BuildContext context) async {
    if (formKey.currentState!.validate()){

      context.read<AuthCubit>().confirmSignup(
        email: emailController.text.trim(),
        otp: otpController.text.trim(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BlocConsumer<AuthCubit, AuthState>(
        listener: (context, state) {
          if (state is AuthConfirmSuccess) {
            showSnackBar(state.message, context);
            Navigator.push(context, LoginPage.route());
          } else if (state is AuthError) {
            showSnackBar(state.error, context);
            Navigator.push(context,ConfirmSignupPage.route(emailController.text.trim()));
          }
        },
        builder: (context, state) {
          if (state is AuthLoading) {
            return Center(child: CircularProgressIndicator.adaptive());
          }
          return Padding(
            padding: const EdgeInsets.all(15.0),
            child: Form(
              key: formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    'Confirm Sign Up',
                    style: TextStyle(fontSize: 50, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 30),

                  TextFormField(
                    controller: emailController,
                    validator: (value) {
                      if (value!.trim().isEmpty) {
                        return "Field cannot be empty";
                      }
                      return null;
                    },
                    decoration: InputDecoration(hintText: 'Email'),
                  ),
                  const SizedBox(height: 15),
                  TextFormField(
                    controller: otpController,
                    obscureText: true,
                    validator: (value) {
                      if (value!.trim().isEmpty) {
                        return "Field cannot be empty";
                      }
                      return null;
                    },
                    decoration: InputDecoration(hintText: 'OTP'),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () {
                      confirmSignup(context);
                    },
                    child: Text(
                      'Verify OTP',
                      style: TextStyle(fontSize: 16, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
