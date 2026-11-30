import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 本地持久化存储工具类
class SpUtils {
  SpUtils._();

  static SharedPreferences? _instance;

  static Future<SharedPreferences> get _sp async {
    return _instance ??= await SharedPreferences.getInstance();
  }

  // ==================== String ====================

  static Future<bool> saveString(String key, String value) async {
    final sp = await _sp;
    return sp.setString(key, value);
  }

  static Future<String?> getString(String key) async {
    final sp = await _sp;
    return sp.getString(key);
  }

  // ==================== int ====================

  static Future<bool> saveInt(String key, int value) async {
    final sp = await _sp;
    return sp.setInt(key, value);
  }

  static Future<int?> getInt(String key) async {
    final sp = await _sp;
    return sp.getInt(key);
  }

  // ==================== double ====================

  static Future<bool> saveDouble(String key, double value) async {
    final sp = await _sp;
    return sp.setDouble(key, value);
  }

  static Future<double?> getDouble(String key) async {
    final sp = await _sp;
    return sp.getDouble(key);
  }

  // ==================== bool ====================

  static Future<bool> saveBool(String key, bool value) async {
    final sp = await _sp;
    return sp.setBool(key, value);
  }

  static Future<bool?> getBool(String key) async {
    final sp = await _sp;
    return sp.getBool(key);
  }

  // ==================== List<String> ====================

  static Future<bool> saveStringList(
      String key,
      List<String> value,
      ) async {
    final sp = await _sp;
    return sp.setStringList(key, value);
  }

  static Future<List<String>?> getStringList(String key) async {
    final sp = await _sp;
    return sp.getStringList(key);
  }

  // ==================== 单个对象 ====================

  /// 保存完整对象
  ///
  /// 示例：
  /// await SpUtils.saveObject(
  ///   'login_info',
  ///   loginRspData,
  ///   (value) => value.toJson(),
  /// );
  static Future<bool> saveObject<T>(
      String key,
      T value,
      Map<String, dynamic> Function(T value) toJson,
      ) async {
    try {
      final sp = await _sp;
      final jsonString = jsonEncode(toJson(value));
      return sp.setString(key, jsonString);
    } catch (e) {
      return false;
    }
  }

  /// 读取完整对象
  ///
  /// 示例：
  /// final result = await SpUtils.getObject<LoginRspData>(
  ///   'login_info',
  ///   LoginRspData.fromJson,
  /// );
  static Future<T?> getObject<T>(
      String key,
      T Function(Map<String, dynamic> json) fromJson,
      ) async {
    try {
      final sp = await _sp;
      final jsonString = sp.getString(key);

      if (jsonString == null || jsonString.isEmpty) {
        return null;
      }

      final decoded = jsonDecode(jsonString);

      if (decoded is! Map) {
        return null;
      }

      return fromJson(
        Map<String, dynamic>.from(decoded),
      );
    } catch (e) {
      return null;
    }
  }

  // ==================== 对象列表 ====================

  static Future<bool> saveObjectList<T>(
      String key,
      List<T> values,
      Map<String, dynamic> Function(T value) toJson,
      ) async {
    try {
      final sp = await _sp;

      final jsonList = values
          .map((value) => toJson(value))
          .toList();

      return sp.setString(
        key,
        jsonEncode(jsonList),
      );
    } catch (e) {
      return false;
    }
  }

  static Future<List<T>> getObjectList<T>(
      String key,
      T Function(Map<String, dynamic> json) fromJson,
      ) async {
    try {
      final sp = await _sp;
      final jsonString = sp.getString(key);

      if (jsonString == null || jsonString.isEmpty) {
        return <T>[];
      }

      final decoded = jsonDecode(jsonString);

      if (decoded is! List) {
        return <T>[];
      }

      return decoded
          .whereType<Map>()
          .map(
            (item) => fromJson(
          Map<String, dynamic>.from(item),
        ),
      )
          .toList();
    } catch (e) {
      return <T>[];
    }
  }

  // ==================== 通用操作 ====================

  static Future<Object?> getValue(String key) async {
    final sp = await _sp;
    return sp.get(key);
  }

  static Future<bool> containsKey(String key) async {
    final sp = await _sp;
    return sp.containsKey(key);
  }

  static Future<bool> remove(String key) async {
    final sp = await _sp;
    return sp.remove(key);
  }

  /// 清空全部 SharedPreferences 数据
  static Future<bool> clear() async {
    final sp = await _sp;
    return sp.clear();
  }

  /// 重新加载本地数据
  static Future<void> reload() async {
    final sp = await _sp;
    await sp.reload();
  }
}