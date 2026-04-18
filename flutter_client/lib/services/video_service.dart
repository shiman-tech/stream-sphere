import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class VideoService{

  final FlutterSecureStorage storage = FlutterSecureStorage();

  final backendUrl = "http://192.168.1.12:8000/videos";

  Future<Map<String, String>> _getCookieHeader() async {
    final access_token = await storage.read(key: "access_token");

    final headers = {'Content-Type': "application/json"};

    if (access_token != null) {
      headers['Cookie'] = "access_token=$access_token";
    }

    return headers;
  }

  Future<List<Map<String,dynamic>>> getVideos() async{
    try{
      final response= await http.get(
        Uri.parse("$backendUrl/all"),
        headers: await _getCookieHeader()

      );

      if(response.statusCode!=200){
        throw jsonDecode(response.body)['detail'] ?? "Error fetching Videos!";

      }

      return List<Map<String,dynamic>>.from(jsonDecode(response.body));

    }
    catch(e){
      throw e.toString();
    }



  }
}