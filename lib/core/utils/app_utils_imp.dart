import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:chat_app/chat/data/models/user.model.dart';
import 'package:chat_app/chat/domain/entities/update_fcm.dart';
import 'package:chat_app/chat/domain/usercases/update_info_user_case.dart';
import 'package:chat_app/core/utils/app_utils.dart';
import 'package:chat_app/core/utils/check_internet.dart';
import 'package:chat_app/core/utils/dio.dart';
import 'package:chat_app/core/utils/notification.dart';
import 'package:chat_app/injections/injections_main.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
// ignore: implementation_imports
import 'package:flutter/src/widgets/framework.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppUtilsImp extends AppUtils {
  final DioConfig dio;
  // final CheckInternetConnection checkinternet;
  final SharedPreferences prefs;
  final NotificationServices notificationServices;

  /// اشتراك واحد بس في onTokenRefresh.
  StreamSubscription<String>? _tokenRefreshSub;

  /// عشان ما نسجّلش listeners للإشعارات أكتر من مرة — `build()` بتتنادى
  /// أكتر من مرة (تغيير theme/locale) وكان بيتسجّل onMessage listener جديد
  /// كل مرة فالإشعار كان بيتعالج مكرر.
  bool _notificationsReady = false;

  AppUtilsImp(
      {required this.dio,
      // required this.checkinternet,
      required this.prefs,
      required this.notificationServices}) {
    AppUtils.getDeviceId().then((value) {
      if (value.isNotEmpty) {
        prefs.setString('id', value);
        AppUtils.idDevice = value;
      }
    });

    // notificationServices.requestNotificationPermisions().then((_) {
    //   notificationServices.forgroundMessage().then((_) async {
    //     await Future.delayed(const Duration(seconds: 1));
    //     updateToken();
    //   });
    // });
  }

  /// يبعت FCM token للسيرفر. بيتنادى عند كل فتح للتطبيق مش عند اللوجين بس،
  /// عشان لو السيرفر مسح التوكن (أو اتغيّر) يرجع يتسجّل تاني من غير ما
  /// المستخدم يعمل logout/login.
  @override
  Future<void> updateToken() async {
    if (AppUtils.user == null) return;
    final userUpdateUser = sl<UpdateInfoUserCase>();

    // listener واحد بس طول عمر التطبيق — قبل كده كان بيتسجّل listener جديد
    // كل مرة الدالة دي تتنادى فيها فالتحديث كان بيتبعت مكرر.
    _tokenRefreshSub ??=
        FirebaseMessaging.instance.onTokenRefresh.listen((value) async {
      if (AppUtils.user == null || value.isEmpty) return;
      await userUpdateUser(
        UpdateFcm(fcmToken: value, deviceId: await AppUtils.getDeviceId()),
      );
    });

    final token = await fcmToken();
    if (token == null || token.isEmpty) {
      // مفيش توكين صالح — منبعتش حاجة. قبل كده كان بيتبعت deviceId أو نص
      // رسالة الخطأ كـ fcm_token، وده كان بيخلي السيرفر يفشل في إرسال الإشعار.
      AppUtils.log('⚠️ skip updating FCM token: not available');
      return;
    }

    await userUpdateUser(
      UpdateFcm(fcmToken: token, deviceId: AppUtils.user!.deviceId),
    );
  }

  @override
  Locale? getLocale() {
    return null;
  }

  @override
  User? getUser() {
    if (prefs.containsKey('user')) {
      final data = prefs.getString('user');
      if (data != null) {
        final user = User.fromMap(jsonDecode(data));
        AppUtils.user = user;
        return user;
      }
    }
    return null;
  }

  @override
  Future<void> setUser() async {
    final user = AppUtils.user;
    await prefs.setString('user', jsonEncode(user!.toMap()));
    // updateToken();
  }

  @override
  Future<void> logout() async {
    await prefs.remove('user');
    AppUtils.user = null;
  }

  @override
  void setUpNotifications(BuildContext context, WidgetRef ref) {
    if (_notificationsReady) return;
    _notificationsReady = true;
    notificationServices.requestNotificationPermisions();
    notificationServices.initLocalNotifications();
    // لازم قبل ما أي رسالة توصل، مش بعدها.
    notificationServices.forgroundMessage();
    notificationServices.firebaseInit(context, ref);
    notificationServices.setupInteractMessage(context);
    // نحدّث التوكين عند كل تشغيل، مش عند اللوجين بس.
    updateToken();
  }
}
