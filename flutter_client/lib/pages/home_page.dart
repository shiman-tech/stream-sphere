import 'package:flutter/material.dart';
import 'package:flutter_client/pages/upload_page.dart';
import 'package:flutter_client/pages/upload_video/video_player_page.dart';
import 'package:flutter_client/services/video_service.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final videosService = VideoService();
  late final Future<List<Map<String, dynamic>>> videosFuture;

  @override
  void initState() {
    super.initState();
    videosFuture = videosService.getVideos();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Center(child: Text('Video Streaming')),
        actions: [
          IconButton(
            icon: Icon(Icons.add),
            onPressed: () {
              Navigator.push(context, UploadPage.route());
            },
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: videosFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator.adaptive());
          }

          if (snapshot.hasError) {
            return Center(child: Text(snapshot.error.toString()));
          }
          final videos = snapshot.data!;
          print(snapshot.data);
          return ListView.builder(
            itemCount: videos.length,
            itemBuilder: (context, index) {
              final video = videos[index];
              final thumbnail =
                  "https://d1052s4k21s2wz.cloudfront.net/${video['video_s3_key'].replaceAll(".mp4", ".jpeg").replaceAll("videos/", "thumbnails/")}";
              return GestureDetector(
                onTap: () {
                  Navigator.push(context, VideoPlayerPage.route(video));
                },
                child: Padding(
                  padding: const EdgeInsets.all(15.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Image.network(thumbnail, fit: BoxFit.cover),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          video['title'],
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
