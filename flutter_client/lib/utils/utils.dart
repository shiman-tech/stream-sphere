import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';



void showSnackBar(String content, BuildContext context) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(duration: Duration(seconds: 30), content: Text(content)),
    );


}

Future<File?> pickImage() async{

  final picker=ImagePicker();

  final xfile= await picker.pickImage(
    source: ImageSource.gallery
  );

  if(xfile!=null){
    return File(xfile.path);

  }
  return null;

}



Future<File?> pickVideo() async{
  final picker=ImagePicker();

  final xfile = await picker.pickVideo(source: ImageSource.gallery);

  if(xfile!=null){
    return File(xfile.path);
  }

  return null;

}
