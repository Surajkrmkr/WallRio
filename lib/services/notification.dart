import 'dart:io';
import 'dart:math';

import 'package:wallrio/services/export.dart';
import 'package:wallrio/services/firebase/export.dart';
import 'package:wallrio/services/packages/export.dart';
import 'package:wallrio/ui/widgets/export.dart';

class NotificationService {
  AndroidNotificationChannel channel = const AndroidNotificationChannel(
    'new_walls_notifications',
    'New Content Notifications',
    description: 'This channel is used for new content notifications.',
    playSound: true,
    importance: Importance.high,
  );

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    if (Platform.isMacOS) {
      await _initMacOS();
      return;
    }
    // 1. Request iOS & Android System Notification Permissions
    if (Platform.isAndroid || Platform.isIOS) {
      await Permission.notification.request();
    }

    if (Platform.isIOS || Platform.isMacOS) {
      try {
        final settings = await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
          provisional: false,
        );
        logger.i('[NotificationService] Apple FCM Permission Status: ${settings.authorizationStatus}');
        
        final apnsToken = await FirebaseMessaging.instance.getAPNSToken();
        logger.i('[NotificationService] Apple APNs Token: $apnsToken');
      } catch (e) {
        logger.w('[NotificationService] Error fetching Apple APNs Token: $e');
      }
    }

    // 2. Configure Local Notification Settings for Android & Apple (Darwin)
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('ic_notification');

    const DarwinInitializationSettings initializationSettingsDarwin =
        DarwinInitializationSettings(
      requestSoundPermission: true,
      requestBadgePermission: true,
      requestAlertPermission: true,
    );

    const InitializationSettings initializationSettings =
        InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsDarwin,
      macOS: initializationSettingsDarwin,
    );

    await flutterLocalNotificationsPlugin.initialize(
      settings: initializationSettings,
      onDidReceiveNotificationResponse:
          (NotificationResponse notificationResponse) {
        if (notificationResponse.notificationResponseType ==
            NotificationResponseType.selectedNotification) {
          onDidReceiveLocalNotification(notificationResponse.payload ?? "");
        }
      },
    );

    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    // 3. Configure Foreground Notification Presentation Options for iOS & Android
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    // 4. Subscribe to default broadcast topics
    try {
      await FirebaseMessaging.instance.subscribeToTopic('all');
      await FirebaseMessaging.instance.subscribeToTopic('new_walls');
      logger.i('[NotificationService] Subscribed to default notification topics ("all", "new_walls").');
    } catch (e) {
      logger.e('[NotificationService] Topic subscription error: $e');
    }

    initFirebaseListeners();
  }

  bool _macosTopicsSubscribed = false;

  Future<void> _initMacOS() async {
    await flutterLocalNotificationsPlugin.initialize(
      settings: const InitializationSettings(
        macOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        if (response.notificationResponseType ==
            NotificationResponseType.selectedNotification) {
          onDidReceiveLocalNotification(response.payload ?? '');
        }
      },
    );
    initFirebaseListeners();
    FirebaseMessaging.instance.onTokenRefresh.listen((_) async {
      await _subscribeMacOSTopics();
    });
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied ||
          settings.authorizationStatus == AuthorizationStatus.notDetermined) {
        logger.w('[NotificationService] macOS notifications are not authorized.');
        return;
      }
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
        alert: false,
        badge: false,
        sound: false,
      );
      await _subscribeMacOSTopics();
    } catch (error) {
      logger.w('[NotificationService] macOS push setup failed: $error');
    }
  }

  Future<void> _subscribeMacOSTopics() async {
    if (_macosTopicsSubscribed) return;
    try {
      if (await FirebaseMessaging.instance.getAPNSToken() == null) {
        logger.i('[NotificationService] Waiting for the macOS APNs token.');
        return;
      }
      await FirebaseMessaging.instance.subscribeToTopic('all');
      await FirebaseMessaging.instance.subscribeToTopic('new_walls');
      _macosTopicsSubscribed = true;
      logger.i('[NotificationService] macOS notification topics subscribed.');
    } catch (error) {
      logger.w('[NotificationService] macOS topic subscription failed: $error');
    }
  }

  void onDidReceiveLocalNotification(String payload) {
    if (payload.isNotEmpty) {
      launch(payload);
    }
  }

  void initFirebaseListeners() {
    // A. Foreground message listener
    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      logger.i('[NotificationService] Foreground message received: ${message.notification?.title}');
      showNotifications(message: message);
    });

    // B. Background notification tap listener
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      logger.i('[NotificationService] Notification opened app from background: ${message.data}');
      final String? link = message.data['link'];
      if (link != null && link.isNotEmpty) {
        launch(link);
      }
    });

    // C. Terminated app notification tap listener
    FirebaseMessaging.instance.getInitialMessage().then((RemoteMessage? message) {
      if (message != null) {
        logger.i('[NotificationService] App launched from terminated state via notification: ${message.data}');
        final String? link = message.data['link'];
        if (link != null && link.isNotEmpty) {
          launch(link);
        }
      }
    });
  }

  Future<void> showNotifications({required RemoteMessage message}) async {
    final RemoteNotification? notification = message.notification;
    if (notification == null) return;

    final int id = Random().nextInt(900) + 10;
    await flutterLocalNotificationsPlugin.show(
      id: id,
      title: notification.title,
      body: notification.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id,
          channel.name,
          channelDescription: channel.description,
          channelShowBadge: true,
          playSound: true,
          color: bgDarkAccentColor,
          priority: Priority.high,
          importance: Importance.high,
          styleInformation: BigTextStyleInformation(notification.body ?? ''),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
        macOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: message.data["link"],
    );
  }

  void launch(String url) => LaunchUrlWidget.launch(url);
}
