import 'dart:io';

import 'package:dotted_border/dotted_border.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_client/cubits/upload_video/upload_video_cubit.dart';
import 'package:flutter_client/utils/utils.dart';
import 'package:path/path.dart' as path;

class UploadPage extends StatefulWidget {
  static route() => MaterialPageRoute(builder: (context) => UploadPage());
  const UploadPage({super.key});

  @override
  State<UploadPage> createState() => _UploadPageState();
}

class _UploadPageState extends State<UploadPage> {
  GlobalKey formKey = GlobalKey<FormState>();

  String selectedValue = "PRIVATE";
  TextEditingController titleController = TextEditingController();
  TextEditingController descriptionController = TextEditingController();

  File? imgFile;
  File? vidFile;

  @override
  void dispose() {
    titleController.dispose();
    descriptionController.dispose();

    super.dispose();
  }

  void selectImage() async {
    final file = await pickImage();

    setState(() {
      imgFile = file;
    });
  }

  void selectVideo() async {
    final file = await pickVideo();

    setState(() {
      vidFile = file;
    });
  }

  void uploadVideo(BuildContext context) {
    if (titleController.text.trim().isNotEmpty &&
        titleController.text.trim().isNotEmpty &&
        vidFile != null &&
        imgFile != null) {
      context.read<UploadVideoCubit>().uploadVideo(
        videoFile: vidFile!,
        thumbnailFile: imgFile!,
        title: titleController.text.trim(),
        description: descriptionController.text.trim(),
        visibility: selectedValue,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Center(child: Text('Upload Page'))),
      body: BlocConsumer<UploadVideoCubit,UploadVideoState>(
        listener: (context, state) {
          if(state is UploadVideoSuccess){

            showSnackBar("Video Uploaded Succesfully!", context);
            Navigator.pop(context);
          }
          else if (state is UploadVideoError){
            showSnackBar(state.error, context);
          }
         
        },
        builder: (context, state) {
          if(state is UploadVideoLoading){
            return Center(child:CircularProgressIndicator.adaptive());
          }
          return SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: () {
                      selectImage();
                    },
                    child: imgFile != null
                        ? SizedBox(
                            height: 150,
                            width: double.infinity,

                            child: Image.file(imgFile!, fit: BoxFit.cover),
                          )
                        : DottedBorder(
                            options: RoundedRectDottedBorderOptions(
                              dashPattern: [10, 4],
                              radius: Radius.circular(10),
                            ),
                            child: SizedBox(
                              height: 150,
                              width: double.infinity,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.folder),
                                  Text(
                                    'Select the thumbnail for the video',
                                    style: TextStyle(fontSize: 16),
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),
                  SizedBox(height: 15),

                  GestureDetector(
                    onTap: () {
                      selectVideo();
                    },
                    child: vidFile != null
                        ? Column(
                            children: [
                              Icon(Icons.video_file, size: 40),
                              Text(vidFile.toString()),
                            ],
                          )
                        : DottedBorder(
                            options: RoundedRectDottedBorderOptions(
                              dashPattern: [10, 4],
                              radius: Radius.circular(10),
                            ),
                            child: SizedBox(
                              height: 150,
                              width: double.infinity,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.video_file_outlined),
                                  Text(
                                    'Select the video file',
                                    style: TextStyle(fontSize: 16),
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),

                  SizedBox(height: 15),
                  Form(
                    key: formKey,
                    child: Column(
                      children: [
                        TextFormField(
                          controller: titleController,
                          decoration: InputDecoration(hintText: "Title"),
                        ),
                        SizedBox(height: 15),
                        TextFormField(
                          controller: descriptionController,
                          decoration: InputDecoration(hintText: "Description"),
                          maxLines: null,
                        ),
                        SizedBox(height: 15),
                        Container(
                          width: double.infinity,

                          decoration: BoxDecoration(
                            border: BoxBorder.all(
                              color: Colors.grey.shade300,
                              width: 3,
                            ),
                          ),
                          child: DropdownButton<String>(
                            borderRadius: BorderRadius.circular(10),
                            underline: SizedBox(),
                            padding: EdgeInsets.all(15),

                            value: selectedValue,
                            items: ['PRIVATE', 'PUBLIC', 'UNLISTED']
                                .map(
                                  (val) => DropdownMenuItem(
                                    value: val,
                                    child: Text(val),
                                  ),
                                )
                                .toList(),
                            onChanged: (value) {
                              setState(() {
                                selectedValue = value!;
                              });
                            },
                          ),
                        ),
                        SizedBox(height: 15),

                        ElevatedButton(
                          onPressed: () {
                            uploadVideo(context);
                          },
                          child: Text(
                            'UPLOAD',
                            style: TextStyle(fontSize: 16, color: Colors.white),
                          ),
                        ),
                      ],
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
