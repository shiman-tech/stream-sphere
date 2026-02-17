import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class UploadVideoService {
  final FlutterSecureStorage storage = FlutterSecureStorage();

  final backendUrl = "http://192.168.1.11:8000/upload/video";

  Future<Map<String, String>> _getCookieHeader() async {
    final access_token = await storage.read(key: "access_token");

    final headers = {'Content-Type': "application/json"};

    if (access_token != null) {
      headers['Cookie'] = "access_token=$access_token";
    }

    return headers;
  }

  Future<Map<String, dynamic>> getPresignedUrlForVideo() async {
    final response = await http.get(
      Uri.parse("$backendUrl/url"),
      headers: await _getCookieHeader(),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }

    throw jsonDecode(response.body)['detail'] ?? "unexpected error occured";
  }

  Future<Map<String, dynamic>> getPresignedUrlForThumbnail(
    String presignedUrl,
  ) async {
    final response = await http.get(
      Uri.parse("$backendUrl/url/thumbnail?thumbnail_id=$presignedUrl"),
      headers: await _getCookieHeader(),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }

    throw jsonDecode(response.body)['detail'] ?? "unexpected error occured";
  }

  Future<bool> uploadFileToS3({
    required String presignedUrl,
    required File file,
    required bool isVideo,
  }) async {
    final response = await http.put(
      Uri.parse(presignedUrl),
      headers: {'Content-Type': isVideo ? 'video/mp4' : 'image/jpeg'},
      body: file.readAsBytesSync(),
    );

    return response.statusCode == 200;
  }

  Future<bool> uploadMetadata({
    required String title,
    required String description,
    required String visibility,
    required String s3Key,
  }) async {
    final response = await http.post(
      Uri.parse("$backendUrl/metadata"),
      headers: await _getCookieHeader(),
      body: jsonEncode({
        'title': title,
        'description': description,
        'visibility': visibility,
        'video_id': s3Key,
        'video_s3_key': s3Key,
      }),
    );

    return response.statusCode == 200;
  }
}
