import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../exceptions/app_exception.dart';
import '../utils/logger_utils.dart';

/// 图片来源。
enum AssetImageSource { camera, gallery }

/// 图片获取服务：拍照、相册选择与裁剪。
///
/// 只负责拿到用户选定的图片文件，不做识别、不做业务判断，
/// 便于后续在任务录入、文档识别等场景复用。
class ImageSourceService {
  ImageSourceService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// 拍照。用户取消时返回 `null`。
  Future<XFile?> takePhoto() {
    return _guard(
      () => _picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        imageQuality: 100,
      ),
      action: '打开相机',
    );
  }

  /// 从相册选择单张图片。
  Future<XFile?> pickFromGallery() {
    return _guard(
      () => _picker.pickImage(source: ImageSource.gallery, imageQuality: 100),
      action: '打开相册',
    );
  }

  /// 从相册批量选择。
  Future<List<XFile>> pickMultiple() async {
    final files = await _guard(
      () => _picker.pickMultiImage(imageQuality: 100),
      action: '打开相册',
    );
    return files ?? const <XFile>[];
  }

  /// 裁剪识别区域。
  ///
  /// 不锁定比例并保留原始分辨率（`compressQuality: 100`）：
  /// 控制台截图文字较小，过度压缩会明显降低识别率。
  Future<String?> crop(String path) {
    return _guard(() async {
      final cropped = await ImageCropper().cropImage(
        sourcePath: path,
        compressQuality: 100,
        uiSettings: <PlatformUiSettings>[
          AndroidUiSettings(
            toolbarTitle: '裁剪识别区域',
            lockAspectRatio: false,
            hideBottomControls: false,
          ),
          IOSUiSettings(
            title: '裁剪识别区域',
            aspectRatioLockEnabled: false,
            resetAspectRatioEnabled: true,
          ),
        ],
      );
      return cropped?.path;
    }, action: '裁剪图片');
  }

  /// 把选中的图片复制到应用临时目录，避免相册原图被清理后无法读取。
  Future<String> persistToTemp(XFile file) async {
    final directory = await getTemporaryDirectory();
    final extension = p.extension(file.path);
    final target = p.join(
      directory.path,
      'asset_ocr_${DateTime.now().millisecondsSinceEpoch}'
      '${extension.isEmpty ? '.jpg' : extension}',
    );
    await File(file.path).copy(target);
    return target;
  }

  /// 清理临时图片，失败不影响主流程。
  Future<void> deleteQuietly(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (error) {
      LoggerUtils.w('临时图片清理失败：${error.message}');
    }
  }

  Future<T?> _guard<T>(
    Future<T?> Function() callback, {
    required String action,
  }) async {
    try {
      return await callback();
    } on PlatformException catch (error, stackTrace) {
      LoggerUtils.e('$action失败', error: error, stackTrace: stackTrace);
      if (error.code.contains('access_denied')) {
        throw const AppException(
          AppErrorType.validation,
          '未获得相机或相册权限，请到系统设置中开启后重试',
        );
      }
      throw AppException(AppErrorType.unknown, '$action失败，请重试');
    } on MissingPluginException {
      throw const AppException(AppErrorType.unknown, '当前设备不支持该操作');
    }
  }
}
