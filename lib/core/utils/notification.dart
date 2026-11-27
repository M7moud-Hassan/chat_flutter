import 'dart:convert';
import 'dart:io';

import 'package:app_badge_plus/app_badge_plus.dart';
import 'package:chat_app/chat/data/models/recent_chat.model.dart';
import 'package:chat_app/chat/presentation/bloc/categories/categories_bloc.dart';
import 'package:chat_app/chat/presentation/bloc/controllers/chat_controller.dart';
import 'package:chat_app/chat/presentation/pages/categores_page.dart';
import 'package:chat_app/core/utils/app_utils.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ===============================
/// 🔴 BACKGROUND HANDLER (IMPORTANT)
/// ===============================
/// بيحط رقم البادج على أيقونة التطبيق من الرقم اللي السيرفر بعته في الإشعار
/// (عدد الرسائل غير المقروءة). لو الرقم مش موجود لأي سبب، بيرجع للسلوك القديم
/// (يزوّد عدّاد محلي) كحل احتياطي. مهم إننا نستخدم رقم السيرفر عشان البادج
/// يتصفّر لما المستخدم يقرأ، بدل ما يزيد للأبد.
Future<void> applyBadgeFromMessage(RemoteMessage message) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    int badge;
    final payloadStr = message.data['payload'];
    final parsed = payloadStr != null ? jsonDecode(payloadStr) : null;
    final b = parsed is Map ? parsed['badge'] : null;
    if (b is int) {
      badge = b;
    } else if (b is String && int.tryParse(b) != null) {
      badge = int.parse(b);
    } else {
      badge = (prefs.getInt('count') ?? 0) + 1;
    }
    if (badge < 0) badge = 0;
    await prefs.setInt('count', badge);
    await AppBadgePlus.updateBadge(badge);
  } catch (_) {
    // ignore badge errors
  }
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  await applyBadgeFromMessage(message);
}

/// قناة الإشعارات على أندرويد. نفس الـ id لازم يكون مكتوب في
/// AndroidManifest.xml (`default_notification_channel_id`) و في الـ payload
/// اللي السيرفر بيبعته (`android_channel_id`)، وإلا أندرويد 8+ بيرمي الإشعار
/// في قناة تانية أو يتجاهله خالص.
const String kNotificationChannelId = 'modoalah_messages';
const String kNotificationChannelName = 'الرسائل';

class NotificationServices {
  final FirebaseMessaging messaging = FirebaseMessaging.instance;

  final FlutterLocalNotificationsPlugin _flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _localInitDone = false;

  /// عدّاد عشان كل إشعار ياخد id مختلف. قبل كده كل الإشعارات كانت بتتعرض
  /// بـ id = 0، يعني كل إشعار جديد بيمسح اللي قبله والمستخدم يشوف واحد بس.
  static int _notificationId = 0;

  /// ===============================
  /// 🔑 TOKEN
  /// ===============================
  /// لازم يرجّع FCM registration token على الاتنين. الإصدار القديم كان بيرجّع
  /// APNS token على iOS، والسيرفر بيبعت بيه عن طريق FCM فـ Firebase بترفضه
  /// (InvalidArgument) وبالتالي مفيش إشعارات على الآيفون خالص.
  Future<String> getDeviceToken() async {
    if (Platform.isIOS) {
      // استنى APNS token الأول وإلا getToken() بيفشل على iOS.
      for (int i = 0; i < 10; i++) {
        final apns = await messaging.getAPNSToken();
        if (apns != null) break;
        await Future.delayed(const Duration(seconds: 1));
      }
    }
    final token = await messaging.getToken();
    return token ?? '';
  }

  void isRefreshToken() {
    messaging.onTokenRefresh.listen((event) {
      AppUtils.log('Token Refreshed: $event');
    });
  }

  /// ===============================
  /// 🔔 PERMISSIONS
  /// ===============================
  Future<void> requestNotificationPermisions() async {
    if (Platform.isIOS) {
      _flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    }

    try {
      // ⚠️ `provisional: true` كان بيدي صلاحية مؤقتة (quiet) — يعني الإشعارات
      // بتروح على Notification Center على طول من غير بانر ولا صوت، فالمستخدم
      // عمره ما بيشوفها. لازم طلب صلاحية كامل.
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
    } catch (e, stackTrace) {
      // تسجيل الخطأ لتسهيل debug
      print('Error requesting FCM permission: $e');
      print(stackTrace);

      // أو تعرض رسالة للمستخدم
      // AppUtils.showCustomSnackbar(
      //     title: 'خطأ',
      //     message: 'فشل السماح بالإشعارات',
      //     type: SnackType.FAILURE);
    }
  }

  /// ===============================
  /// 🍏 IOS FOREGROUND
  /// ===============================
  /// لازم تتنادى مرة واحدة عند التشغيل. قبل كده كانت بتتنادى جوه الـ
  /// onMessage listener بعد وصول الرسالة — يعني متأخرة عن الرسالة نفسها،
  /// فأول إشعار (وغالباً كلهم) مكانش بيظهر على iOS والتطبيق مفتوح.
  Future<void> forgroundMessage() async {
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );
  }

  /// ===============================
  /// 🔥 FOREGROUND LISTENER
  /// ===============================
  void firebaseInit(BuildContext context, WidgetRef ref) {
    FirebaseMessaging.onMessage.listen((message) async {
      AppUtils.log('Foreground message: ${message.messageId}');

      /// ---- BADGE (SAFE)
      await applyBadgeFromMessage(message);

      /// الـ payload ممكن يكون ناقص أو مش JSON. قبل كده `jsonDecode(null)`
      /// كان بيرمي exception قبل عرض الإشعار، فالإشعار كله كان بيضيع.
      Map<String, dynamic>? payload;
      try {
        final payloadString = message.data['payload'];
        if (payloadString is String && payloadString.isNotEmpty) {
          final decoded = jsonDecode(payloadString);
          if (decoded is Map<String, dynamic>) payload = decoded;
        }
      } catch (e) {
        AppUtils.log('payload decode failed: $e');
      }

      /// هل المستخدم قاعد فاتح نفس الغرفة؟ لو أيوه منعرضش إشعار.
      bool isViewingSameRoom = false;
      try {
        if (payload != null && payload['type_data'] == 'c') {
          final room = payload['data']?['room'];
          if (room != null) {
            final roomDate = RecentChat.fromMap(room);
            if (roomDate.categoryId == AppUtils.activeRoom) {
              isViewingSameRoom = true;
              ref.read(chatControllerProvider.notifier).addNewChat(roomDate);
            }
          }
        }
      } catch (e) {
        AppUtils.log('room update ignored: $e');
      }

      /// ---- LOCAL NOTIFICATION (أندرويد)
      /// على iOS بنسيب النظام يعرض الإشعار بنفسه عن طريق
      /// setForegroundNotificationPresentationOptions اللي بتتظبط عند التشغيل،
      /// عشان ما يظهرش إشعارين.
      if (!isViewingSameRoom && Platform.isAndroid) {
        try {
          final badgeNow =
              (await SharedPreferences.getInstance()).getInt('count') ?? 1;
          await showNotification(message, badgeNow);
        } catch (e) {
          AppUtils.log('showNotification failed: $e');
        }
      }

      /// ---- REFRESH CATEGORY BADGES
      try {
        CategoresPage.contextPage?.read<CategoriesBloc>().add(GetCategories());
      } catch (e) {
        AppUtils.log('UI update ignored: $e');
      }
    });
  }

  /// ===============================
  /// 📲 LOCAL NOTIFICATION INIT
  /// ===============================
  /// بتتنادى مرة واحدة عند تشغيل التطبيق. قبل كده كانت بتتنادى جوه الـ
  /// onMessage listener مع كل رسالة، فالقناة والـ initialize كانوا بيتعملوا
  /// بعد ما الإشعار اتطلب يتعرض.
  ///
  /// الأهم: إنشاء الـ Android notification channel. من غيرها أندرويد 8+
  /// (API 26+) بيرمي أي إشعار local في الزبالة من غير أي رسالة خطأ — وده
  /// السبب الرئيسي إن إشعارات الـ foreground مكانتش بتظهر على أندرويد.
  Future<void> initLocalNotifications() async {
    if (_localInitDone) return;
    _localInitDone = true;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings =
        InitializationSettings(android: androidInit, iOS: iosInit);

    await _flutterLocalNotificationsPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        _onNotificationTap(response.payload);
      },
    );

    // تسجيل القناة فعلياً في النظام.
    final androidPlugin =
        _flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        kNotificationChannelId,
        kNotificationChannelName,
        description: 'إشعارات الرسائل الجديدة',
        importance: Importance.max,
        showBadge: true,
      ),
    );
    await androidPlugin?.requestNotificationsPermission();
  }

  /// فتح التطبيق على شاشة الأقسام لما المستخدم يضغط على الإشعار.
  void _onNotificationTap(String? payload) {
    try {
      AppUtils.log('Notification tapped: $payload');
      AppUtils.go(const CategoresPage());
    } catch (e) {
      AppUtils.log('notification tap ignored: $e');
    }
  }

  /// ===============================
  /// 👉 HANDLE TAP
  /// ===============================
  void handleMesssage(BuildContext context, RemoteMessage message) {
    if (message.data['type'] == 'text') {
      // handle navigation if needed
    }
  }

  /// ===============================
  /// 🔔 SHOW NOTIFICATION
  /// ===============================
  Future<void> showNotification(RemoteMessage message, int num) async {
    // لو حصل إن الدالة اتنادت قبل التهيئة لأي سبب.
    await initLocalNotifications();

    const androidDetails = AndroidNotificationDetails(
      kNotificationChannelId,
      kNotificationChannelName,
      channelDescription: 'إشعارات الرسائل الجديدة',
      importance: Importance.max,
      priority: Priority.high,
      groupKey: 'modoalah_messages_group',
    );

    final iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      badgeNumber: num,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    // الـ notification بيبقى null في الرسائل الـ data-only، فبنرجع للـ payload.
    String? title = message.notification?.title;
    String? body = message.notification?.body;
    if (title == null && body == null) {
      try {
        final raw = message.data['payload'];
        final parsed = raw is String ? jsonDecode(raw) : null;
        if (parsed is Map) {
          title = parsed['title']?.toString();
          body = parsed['description']?.toString();
        }
      } catch (_) {}
    }
    if (title == null && body == null) return;

    // id مختلف لكل إشعار عشان ما يمسحش اللي قبله.
    _notificationId = (_notificationId + 1) % 100000;

    await _flutterLocalNotificationsPlugin.show(
      _notificationId,
      title,
      body,
      details,
      payload: message.data['payload'] as String?,
    );
  }

  /// ===============================
  /// 🚀 INTERACTION (TERMINATED / BG)
  /// ===============================
  Future<void> setupInteractMessage(BuildContext context) async {
    final initialMessage = await FirebaseMessaging.instance.getInitialMessage();

    if (initialMessage != null) {
      handleMesssage(context, initialMessage);
    }

    FirebaseMessaging.onMessageOpenedApp.listen((event) {
      handleMesssage(context, event);
    });
  }
}
