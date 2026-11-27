import 'dart:io';

import 'package:chat_app/chat/data/models/user.model.dart';
import 'package:chat_app/core/utils/snack_bar_type_enum.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get/get.dart';
import 'package:get_it/get_it.dart';
import 'package:logger/logger.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:easy_localization/easy_localization.dart' as trans;
import 'package:url_launcher/url_launcher.dart';

abstract class AppUtils {
  static final instance = sl<AppUtils>();
  static final GetIt sl = GetIt.instance;
  static bool netConnect = true;
  static final logger = Logger();
  static String? idDevice = '';
  static User? user;
  static BuildContext? context;
  static int? activeRoom;

  static void go(Widget page, {timeStamp = false}) {
    if (timeStamp) {
      WidgetsBinding.instance.addPostFrameCallback(
        (timeStamp) {
          Get.to(page);
        },
      );
    } else {
      Get.to(page);
    }
  }

  static void goAndReplace(Widget page) => Get.offAll(page);
  static List<T> generateList<T>(List<dynamic> data, Function fromJson) {
    final list = <T>[];
    for (final item in data) {
      list.add(fromJson(item));
    }
    return list;
  }

  Future<void> updateToken();

  static void showCustomSnackbar(String message, SnackType type,
      {String title = ''}) {
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      Get.snackbar(
        trans.tr(title),
        trans.tr(message),
        titleText: title.isEmpty
            ? Container()
            : Text(
                title,
                style: const TextStyle(color: Colors.white),
              ),
        snackPosition: SnackPosition.TOP,
        forwardAnimationCurve: Curves.easeInOutCubic,
        reverseAnimationCurve: Curves.easeInOutCubic,
        backgroundColor: type == SnackType.FAILURE ? Colors.red : Colors.green,
        colorText: Colors.white,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        icon: type != SnackType.FAILURE
            ? const Icon(
                Icons.check_circle,
                color: Colors.white,
              )
            : const Icon(
                Icons.error,
                color: Colors.white,
              ),
        duration: const Duration(milliseconds: 3000),
      );
    });
  }

  static Future<void> openUrl(String url) async {
    final Uri uri = Uri.parse(url);

    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw 'Could not launch $url';
    }
  }

  void setUpNotifications(BuildContext context, WidgetRef ref);
  static void log(String log, {Level levelLog = Level.info}) {
    logger.log(levelLog, log);
  }

  /// يرجّع FCM registration token الصحيح، أو `null` لو مش متاح.
  ///
  /// ⚠️ مهم: لازم يرجّع `null` مش نص خطأ. الإصدار القديم كان بيرجّع
  /// '🔴 Notification permission denied' أو '❌ FCM ERROR: ...' والنص ده كان
  /// بيتبعت للسيرفر ويتخزن في `fcm_token`، وبعدين FCM يرفضه (InvalidArgument)
  /// والسيرفر يمسح التوكن → الإشعارات تبطل خالص للمستخدم ده.
  Future<String?> fcmToken() async {
    try {
      FirebaseMessaging messaging = FirebaseMessaging.instance;

      NotificationSettings settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        log('🔴 Notification permission denied');
        return null;
      }

      // على iOS لازم APNS token يبقى جاهز الأول، غير كده getToken() بيرمي
      // exception وبنفضل من غير توكين.
      if (Platform.isIOS) {
        String? apnsToken;
        for (int i = 0; i < 10; i++) {
          apnsToken = await messaging.getAPNSToken();
          if (apnsToken != null) break;
          await Future.delayed(const Duration(seconds: 1));
        }
        if (apnsToken == null) {
          log('🔴 APNS token not ready — skipping FCM token this round');
          return null;
        }
      }

      final String? token = await messaging.getToken();
      if (token == null || token.isEmpty) {
        log('🔴 Empty FCM token');
        return null;
      }
      log('✅ FCM Token: $token');
      return token;
    } catch (e) {
      log('❌ FCM ERROR: $e');
      return null;
    }
  }

  static Future<String> getDeviceId() async {
    final deviceInfo = DeviceInfoPlugin();
    String deviceId = '';

    if (Platform.isAndroid) {
      final androidInfo = await deviceInfo.androidInfo;
      deviceId = androidInfo.id;
    } else if (Platform.isIOS) {
      final iosInfo = await deviceInfo.iosInfo;
      deviceId = iosInfo.identifierForVendor ?? '';
    }

    return deviceId;
  }

  Future<void> setUser();
  Future<void> logout();
  User? getUser();
  Locale? getLocale();
}
