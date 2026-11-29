import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'api_client.dart';

// Respaldo Android tomado de android/app/google-services.json.
// La API key de Firebase es pública y forma parte de la configuración del
// cliente; se usa cuando el APK se compila sin --dart-define.
const String _androidApiKey = 'AIzaSyCZ6736Vqu0BRfTi-xo9guwa8fKLA1izo4';
const String _androidAppId = '1:98130594019:android:977d2c267a749584125dd6';
const String _androidSenderId = '98130594019';
const String _androidProjectId = 'ergovida';
const String _androidStorageBucket = 'ergovida.firebasestorage.app';

/// Manejador de mensajes con la app en segundo plano o cerrada.
///
/// Las notificaciones con payload `notification` las muestra el sistema
/// operativo; este handler existe para mensajes de datos y para mantener
/// Firebase inicializado si Flutter se despierta por un push.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage mensaje) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(options: _opcionesFirebase());
  }
  debugPrint(
    'Push en segundo plano: ${mensaje.notification?.title ?? ''} '
    '${mensaje.notification?.body ?? ''}',
  );
}

FirebaseOptions _opcionesFirebase() {
  const apiKeyDefine = String.fromEnvironment('FIREBASE_API_KEY');
  const appIdDefine = String.fromEnvironment('FIREBASE_APP_ID');
  const senderIdDefine = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  const projectIdDefine = String.fromEnvironment('FIREBASE_PROJECT_ID');
  const bucketDefine = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');

  final esAndroid = defaultTargetPlatform == TargetPlatform.android;

  return FirebaseOptions(
    apiKey: apiKeyDefine.isNotEmpty
        ? apiKeyDefine
        : (esAndroid ? _androidApiKey : ''),
    appId: appIdDefine.isNotEmpty
        ? appIdDefine
        : (esAndroid ? _androidAppId : ''),
    messagingSenderId: senderIdDefine.isNotEmpty
        ? senderIdDefine
        : (esAndroid ? _androidSenderId : ''),
    projectId: projectIdDefine.isNotEmpty
        ? projectIdDefine
        : (esAndroid ? _androidProjectId : ''),
    storageBucket: bucketDefine.isNotEmpty
        ? bucketDefine
        : (esAndroid ? _androidStorageBucket : null),
  );
}

/// Registra el dispositivo para recibir notificaciones push con FCM.
///
/// Puede compilarse con --dart-define, pero en Android usa como respaldo la
/// configuración de google-services.json para que el APK funcione sin flags.
class PushService {
  PushService._();

  static final PushService instance = PushService._();

  bool _firebaseListo = false;
  bool _permisoConcedido = false;
  bool _listenersRegistrados = false;

  Future<void> inicializar() async {
    if (kIsWeb) return;

    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }

    if (_firebaseListo) {
      await _registrarTokenActual();
      return;
    }

    final opciones = _opcionesFirebase();
    if (opciones.apiKey.isEmpty ||
        opciones.appId.isEmpty ||
        opciones.messagingSenderId.isEmpty ||
        opciones.projectId.isEmpty) {
      debugPrint(
        'PushService: Firebase no esta configurado. '
        'Los recordatorios seguiran llegando por correo.',
      );
      return;
    }

    try {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: opciones);
      }

      final messaging = FirebaseMessaging.instance;

      final ajustes = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (ajustes.authorizationStatus == AuthorizationStatus.denied) {
        _firebaseListo = true;
        debugPrint('PushService: permiso de notificaciones denegado.');
        return;
      }

      // Duolingo-style: aunque la app esté abierta, el aviso también llega
      // al panel de notificaciones del celular.
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      _permisoConcedido = true;
      _firebaseListo = true;
      await _registrarTokenActual();

      if (!_listenersRegistrados) {
        _listenersRegistrados = true;
        messaging.onTokenRefresh.listen(_registrarToken);

        FirebaseMessaging.onMessage.listen((mensaje) {
          debugPrint(
            'Push recibido: ${mensaje.notification?.title ?? ''} '
            '${mensaje.notification?.body ?? ''}',
          );
        });
      }
    } catch (error) {
      debugPrint('PushService: no se pudo iniciar Firebase: $error');
    }
  }

  Future<void> _registrarTokenActual() async {
    if (!_permisoConcedido || ApiClient.currentUserId <= 0) return;

    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _registrarToken(token);
      }
    } catch (error) {
      debugPrint('PushService: no se pudo obtener el token: $error');
    }
  }

  Future<void> _registrarToken(String token) async {
    if (ApiClient.currentUserId <= 0) return;

    try {
      await ApiClient.post('/push/tokens', {
        'token': token,
        'plataforma': _plataforma(),
      });
    } catch (error) {
      debugPrint('PushService: no se pudo registrar el token: $error');
    }
  }

  Future<void> eliminarTokenActual() async {
    if (kIsWeb || !_firebaseListo || ApiClient.currentUserId <= 0) return;

    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) return;
      await ApiClient.delete('/push/tokens', body: {'token': token});
    } catch (error) {
      debugPrint('PushService: no se pudo eliminar el token: $error');
    }
  }

  String _plataforma() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      default:
        return 'otra';
    }
  }
}
