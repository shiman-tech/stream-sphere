import 'dart:io';

import 'package:bloc/bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_client/services/upload_video_service.dart';

part 'upload_video_state.dart';

class UploadVideoCubit extends Cubit<UploadVideoState> {
  UploadVideoCubit() : super(UploadVideoInitial());

  final uploadVideoService = UploadVideoService();

  Future<void> uploadVideo({
    required File videoFile,
    required File thumbnailFile,
    required String title,
    required String description,
    required String visibility,
  }) async {
    emit(UploadVideoLoading());

    try {
      final videoData = await uploadVideoService.getPresignedUrlForVideo();
      final thumbnailData = await uploadVideoService
          .getPresignedUrlForThumbnail(videoData['video_id']);

      final isThumbnailUploaded = await uploadVideoService.uploadFileToS3(
        presignedUrl: thumbnailData['url'],
        file: thumbnailFile,
        isVideo: false,
      );

      final isVideoUploaded = await uploadVideoService.uploadFileToS3(
        presignedUrl: videoData['url'],
        file: videoFile,
        isVideo: true,
      );

      if (isThumbnailUploaded && isVideoUploaded) {
        final isMetadataUploaded = await uploadVideoService.uploadMetadata(
          title: title,
          description: description,
          visibility: visibility,
          s3Key: videoData['video_id'],
        );

        if (isMetadataUploaded) {
          emit(UploadVideoSuccess());
        } else {
          emit(UploadVideoError('Metadata not uploaded to postgres'));
        }
      } else {
        emit(UploadVideoError('Files not uploaded to S3'));
      }
    } catch (e) {
      emit(UploadVideoError(e.toString()));
    }
  }
}
