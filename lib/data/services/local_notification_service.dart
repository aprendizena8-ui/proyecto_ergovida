import 'package:flutter/foundation.dart' show TargetPlatform, debugPrint, defaultTargetPlatform, kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Recordatorio que se programa en el propio celular.
class NotificacionProgramada {
  final int id;
  final String titulo;
  final String cuerpo;
  final int hour;
  final int minute;

  /// Días ISO (1 = lunes ... 7 = domingo). Vacío significa todos los días.
  final Set<int> dias;

  /// Datos que se entregan al tocar la notificación. Para las franjas del
  /// Líder SST se usa el formato `franja:HH:mm`.
  final String payload;

  const NotificacionProgramada({
    required this.id,
    required this.titulo,
    required this.cuerpo,
    required this.hour,
    required this.minute,
    this.dias = const <int>{},
    this.payload = 'recordatorio',
  });
}

/// Notificaciones del sistema que se programan en el dispositivo.
///
/// Funcionan con la app cerrada (si no se fuerza su detención) y no dependen
/// de que el servidor tenga FCM configurado. El backend sigue enviando push
/// como canal adicional cuando está habilitado.
class LocalNotificationService {
  LocalNotificationService._();

  static final LocalNotificationService instance = LocalNotificationService._();

  /// Handler que registra la app para abrir la pantalla correspondiente al
  /// tocar una notificación. Si aún no hay handler, el payload se conserva
  /// hasta que la pantalla principal se suscriba.
  static void Function(String payload)? onTap;
  static String? _payloadPendiente;

  static void registrarTapHandler(void Function(String payload)? handler) {
    onTap = handler;
    final pendiente = _payloadPendiente;
    if (handler != null && pendiente != null) {
      _payloadPendiente = null;
      handler(pendiente);
    }
  }

  static void _entregarPayload(String payload) {
    if (payload.isEmpty) return;
    final handler = onTap;
    if (handler != null) {
      handler(payload);
    } else {
      _payloadPendiente = payload;
    }
  }

  static const String canalId = 'recordatorios_ergovida';
  static const String canalNombre = 'Recordatorios ErgoVida';
  static const String canalDescripcion =
      'Pausas activas y recordatorios de bienestar';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _inicializado = false;
  String _firma = '';

  Future<void> inicializar() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    if (_inicializado) return;

    try {
      tzdata.initializeTimeZones();
      // El backend programa en America/Bogota; se mantiene la misma zona para
      // que los avisos locales y los del servidor coincidan.
      tz.setLocalLocation(tz.getLocation('America/Bogota'));

      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: (respuesta) {
          final payload = respuesta.payload ?? '';
          debugPrint('Notificación abierta: $payload');
          _entregarPayload(payload);
        },
      );

      try {
        final lanzamiento = await _plugin.getNotificationAppLaunchDetails();
        final payload = lanzamiento?.notificationResponse?.payload;
        if (lanzamiento?.didNotificationLaunchApp == true && payload != null) {
          _entregarPayload(payload);
        }
      } catch (error) {
        debugPrint('No se pudo leer la notificación de lanzamiento: $error');
      }

      await _crearCanal();
      await _pedirPermisos();
      _inicializado = true;
      // Al reiniciar la app se recalculan los avisos desde cero.
      await _plugin.cancelAll();
    } catch (error) {
      debugPrint('No se pudieron iniciar las notificaciones locales: $error');
    }
  }

  Future<void> _crearCanal() async {
    const canal = AndroidNotificationChannel(
      canalId,
      canalNombre,
      description: canalDescripcion,
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(canal);
  }

  Future<void> _pedirPermisos() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;

    try {
      await android.requestNotificationsPermission();
    } catch (error) {
      debugPrint('Permiso de notificaciones: $error');
    }
    try {
      await android.requestExactAlarmsPermission();
    } catch (error) {
      debugPrint('Permiso de alarmas exactas: $error');
    }
  }

  /// Cancela los avisos anteriores y programa los que correspondan.
  /// Si la lista no cambió, no hace nada (evita reprogramar cada minuto).
  Future<void> programar(List<NotificacionProgramada> avisos) async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    await inicializar();
    if (!_inicializado) return;

    final firma = avisos
        .map(
          (aviso) =>
              '${aviso.id}:${aviso.hour}:${aviso.minute}:'
              '${aviso.dias.toList()..sort()}:${aviso.payload}',
        )
        .join('|');
    if (firma == _firma) return;

    await cancelarTodo();
    _firma = firma;

    final notificationDetails = NotificationDetails(
      android: const AndroidNotificationDetails(
        canalId,
        canalNombre,
        channelDescription: canalDescripcion,
        importance: Importance.max,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
        playSound: true,
        enableVibration: true,
        autoCancel: true,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        presentBadge: true,
      ),
    );

    for (final aviso in avisos) {
      final dias = aviso.dias.isEmpty
          ? const <int>{1, 2, 3, 4, 5, 6, 7}
          : aviso.dias;
      final esDiario = dias.length == 7;
      final componentes = esDiario
          ? DateTimeComponents.time
          : DateTimeComponents.dayOfWeekAndTime;
      // Con repeated `time` basta una sola alarma: programar los 7 días
      // generaría siete notificaciones simultáneas.
      final diasAProgramar = esDiario ? <int>{dias.first} : dias;

      for (final dia in diasAProgramar) {
        final fecha = _proximaOcurrencia(aviso.hour, aviso.minute, dia);
        final id = 1000000 + aviso.id * 10 + dia;

        try {
          await _plugin.zonedSchedule(
            id: id,
            title: aviso.titulo,
            body: aviso.cuerpo,
            scheduledDate: fecha,
            notificationDetails: notificationDetails,
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            matchDateTimeComponents: componentes,
            payload: aviso.payload,
          );
        } catch (_) {
          // Android 12+ puede negar las alarmas exactas; con alarma inexacta
          // el aviso igual llega a la barra de notificaciones.
          await _plugin.zonedSchedule(
            id: id,
            title: aviso.titulo,
            body: aviso.cuerpo,
            scheduledDate: fecha,
            notificationDetails: notificationDetails,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            matchDateTimeComponents: componentes,
            payload: aviso.payload,
          );
        }
      }
    }
  }

  Future<void> cancelarTodo() async {
    if (!_inicializado) {
      _firma = '';
      return;
    }
    await _plugin.cancelAll();
    _firma = '';
  }

  tz.TZDateTime _proximaOcurrencia(int hour, int minute, int weekday) {
    final ahora = tz.TZDateTime.now(tz.local);
    var fecha = tz.TZDateTime(
      tz.local,
      ahora.year,
      ahora.month,
      ahora.day,
      hour,
      minute,
    );

    var delta = (weekday - fecha.weekday) % 7;
    if (delta == 0 && !fecha.isAfter(ahora)) {
      delta = 7;
    }
    if (delta > 0) {
      fecha = fecha.add(Duration(days: delta));
    }
    return fecha;
  }
}
