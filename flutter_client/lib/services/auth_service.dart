import 'package:flutter_client/cubits/auth/auth_cubit.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';

class AuthService {
  final FlutterSecureStorage storage = FlutterSecureStorage();
  final backendUrl = "http://192.168.1.11:8000/auth";

  Future<void> _storeCookies(http.Response response) async {
    String? cookies = response.headers['set-cookie'];
    if (cookies != null) {
      final accessTokenMatch = RegExp(
        r'access_token=([^;]+)',
      ).firstMatch(cookies);

      if (accessTokenMatch != null) {
        await storage.write(
          key: "access_token",
          value: accessTokenMatch.group(1),
        );
      }
      final refreshTokenMatch = RegExp(
        r'refresh_token=([^;]+)',
      ).firstMatch(cookies);

      if (refreshTokenMatch != null) {
        await storage.write(
          key: "refresh_token",
          value: refreshTokenMatch.group(1),
        );
      }
    }
  }

  Future<Map<String, String>> _getCookieHeader() async {
    final access_token = await storage.read(key: "access_token");

    final refresh_token = await storage.read(key: "refresh_token");

    final user_cognito_sub = await storage.read(key: "user_cognito_sub");

    final headers = {'Content-Type': "application/json"};

    if (access_token != null) {
      headers['Cookie'] = "access_token=$access_token";
    }

    if (refresh_token != null) {
      headers['Cookie'] = "${headers['Cookie']};refresh_token=$refresh_token";
    }

    if (user_cognito_sub != null) {
      headers['Cookie'] =
          "${headers['Cookie']};user_cognito_sub=$user_cognito_sub";
    }

    return headers;
  }

  Future<String> signUpUser({
    required String name,
    required String password,
    required String email,
  }) async {
    final response = await http.post(
      Uri.parse("$backendUrl/signup"),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({"name": name, "password": password, "email": email}),
    );

    if (response.statusCode != 200) {
      throw jsonDecode(response.body)['detail'] ?? 'An error occured';
    }

    return jsonDecode(response.body)['message'] ??
        'Signup successfull,please verify your email';
  }

  Future<String> confirmSignupUser({
    required String email,
    required String otp,
  }) async {
    final response = await http.post(
      Uri.parse("$backendUrl/confirm-signup"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({"email": email, "otp": otp}),
    );

    if (response.statusCode != 200) {
      return jsonDecode(response.body)['detail'] ?? 'An Error Occured';
    }

    return jsonDecode(response.body)['message'] ?? 'Confirmation Successfull';
  }

  Future<String> loginUser({
    required String password,
    required String email,
  }) async {
    final response = await http.post(
      Uri.parse("$backendUrl/login"),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({"password": password, "email": email}),
    );

    if (response.statusCode != 200) {
      throw jsonDecode(response.body)['detail'] ?? 'An error occured';
    }

    await _storeCookies(response);

    await isAuthenticated();

    return jsonDecode(response.body)['message'] ?? 'Login successfull!';
  }

  Future<String> refreshToken() async {
    final cookieHeaders = await _getCookieHeader();

    final response = await http.post(
      Uri.parse("$backendUrl/refresh"),
      headers: cookieHeaders,
    );

    if (response.statusCode != 200) {
      print(response.body);
      throw jsonDecode(response.body)['detail'] ?? 'An error occured';
    }

    await _storeCookies(response);

    return jsonDecode(response.body)['message'] ??
        'Access token refreshment successfull!';
  }

  Future<bool> isAuthenticated({int count = 0}) async {
    if (count > 0) return false;

    final refreshToken = await storage.read(key: 'refresh_token');
    if (refreshToken == null) {
      return false; 
    }

    final headers = await _getCookieHeader();

    final response = await http.get(
      Uri.parse("$backendUrl/me"),
      headers: headers,
    );

    if (response.statusCode == 200) {
      await storage.write(
        key: "user_cognito_sub",
        value: jsonDecode(response.body)['user']['sub'],
      );
      return true;
    }

   
    await authService.refreshToken();

   
    final retryHeaders = await _getCookieHeader();
    final retryResponse = await http.get(
      Uri.parse("$backendUrl/me"),
      headers: retryHeaders,
    );

    if (retryResponse.statusCode == 200) {
      await storage.write(
        key: "user_cognito_sub",
        value: jsonDecode(retryResponse.body)['user']['sub'],
      );
      return true;
    }

    return false;
  }
}
