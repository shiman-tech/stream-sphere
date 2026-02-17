import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_client/pages/auth/confirm_signup_page.dart';

import 'package:flutter_client/services/auth_service.dart';
import 'package:flutter_client/utils/utils.dart';
part 'auth_state.dart';

final authService = AuthService();

class AuthCubit extends Cubit<AuthState> {
  AuthCubit() : super(AuthInitialState());

  void signUpUser({
    required String name,
    required String email,
    required String password,
  }) async {
    emit(AuthLoading());

    try {
      final res = await authService.signUpUser(
        name: name,
        password: password,
        email: email,
      );

      emit(AuthSignupSuccess(res));
    } catch (e) {
      emit(AuthError(e.toString()));
    }
  }

  void confirmSignup({required String email, required String otp}) async {
    emit(AuthLoading());

    try {
      final res = await authService.confirmSignupUser(otp: otp, email: email);

      emit(AuthConfirmSuccess(res));
    } catch (e) {
      emit(AuthError(e.toString()));
    }
  }

  void loginUser({required String email, required String password}) async {
    emit(AuthLoading());

    try {
      final res = await authService.loginUser(password: password, email: email);

      emit(AuthLoginSuccess(res));
    } catch (e) {
      emit(AuthError(e.toString()));
    }
  }

  void isAuthenticated() async {
    emit(AuthLoading());
    try {
      final response = await authService.isAuthenticated();
      if (response) {
        emit(AuthLoginSuccess('Logged in!'));
        
      } else {
        emit(AuthInitialState());
      }
    } catch (e) {
      emit(AuthError(e.toString()));
    }
  }
}
