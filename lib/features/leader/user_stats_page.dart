import 'package:flutter/material.dart';

import '../../core/constants/activity_types.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/plan_semanal_model.dart';
import '../../data/models/usuario_estadistica_model.dart';
import '../../data/services/estadisticas_service.dart';
import '../../data/services/pausa_service.dart';
import '../../data/services/plan_semanal_service.dart';
import '../../data/services/sst_metas_service.dart';
import '../../main.dart';
import '../../widgets/design_system.dart';
import 'sst_metas_dialog.dart';

/// Gráfica semanal de pausas activas de un usuario, vista por el líder SST.
class UserStatsPage extends StatefulWidget {
  final UsuarioEstadistica usuario;

  const UserStatsPage({super.key, required this.usuario});

  @override
  State<UserStatsPage> createState() => _UserStatsPageState();
}

class _UserStatsPageState extends State<UserStatsPage> {
  final EstadisticasService _estadisticasService = EstadisticasService();
  final PausaService _pausaService = PausaService();
  final PlanSemanalService _planSemanalService = PlanSemanalService();

  List<dynamic> _estadisticas = const [];
  List<dynamic> _pausas = const [];
  List<PlanDia> _semana = const [];
  PlanDia _planHoy = PlanDia.vacio('', 0);
  SstMetasConfig _metas = const SstMetasConfig();
  bool _cargando = true;
  String? _error;
  int _diaSeleccionado = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    if (mounted) {
      setState(() {
        _cargando = true;
        _error = null;
      });
    }

    try {
      final resultados = await Future.wait<dynamic>([
        _estadisticasService.obtenerPorUsuario(widget.usuario.id),
        _pausaService.obtenerPorUsuario(widget.usuario.id),
        SstMetasService.instance.cargar(),
        _planSemanalService.semanaUsuario(widget.usuario.id),
      ]);
      if (!mounted) return;
      final indiceHoy = (DateTime.now().weekday - 1).clamp(0, 4);
      final semana = (resultados[3] as List<PlanDia>);
      final hoy = DateTime.now();
      final fechaHoy = '${hoy.year}-${hoy.month.toString().padLeft(2, '0')}-${hoy.day.toString().padLeft(2, '0')}';
      final planHoy = semana.isEmpty
          ? PlanDia.vacio(fechaHoy, hoy.weekday)
          : semana.firstWhere((d) => d.fecha == fechaHoy, orElse: () => semana.first);
      setState(() {
        _estadisticas = resultados[0] as List<dynamic>;
        _pausas = resultados[1] as List<dynamic>;
        _metas = resultados[2] as SstMetasConfig;
        _semana = semana;
        _planHoy = planHoy;
        _diaSeleccionado = indiceHoy;
        _cargando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = 'No se pudieron cargar las estadísticas del usuario.';
      });
    }
  }

  Future<void> _abrirMetas() async {
    final cambiadas = await showDialog<bool>(
      context: context,
      builder: (_) => SstMetasDialog(config: _metas),
    );
    if (cambiadas == true) {
      await _cargar();
    }
  }

  bool _mismaFecha(DateTime fecha, DateTime otra) {
    return fecha.year == otra.year &&
        fecha.month == otra.month &&
        fecha.day == otra.day;
  }

  DateTime? _parsearFecha(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }

  int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _nombreDia(DateTime fecha) {
    const nombres = ['Lun', 'Mar', 'Mie', 'Jue', 'Vie', 'Sab', 'Dom'];
    return nombres[(fecha.weekday - 1).clamp(0, 6)];
  }

  String _nombreDiaLargo(int weekday) {
    const nombres = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
    return nombres[(weekday - 1).clamp(0, 6)];
  }

  String _horaAmPm(String hora) {
    final partes = hora.split(':');
    if (partes.length < 2) return hora;
    final h = int.tryParse(partes[0]) ?? 0;
    final m = int.tryParse(partes[1]) ?? 0;
    final sufijo = h >= 12 ? 'p. m.' : 'a. m.';
    final hora12 = h % 12 == 0 ? 12 : h % 12;
    return '$hora12:${m.toString().padLeft(2, '0')} $sufijo';
  }

  List<DateTime> _semanaActual() {
    final hoy = DateTime.now();
    final inicio = DateTime(
      hoy.year,
      hoy.month,
      hoy.day,
    ).subtract(Duration(days: hoy.weekday - 1));
    return List.generate(7, (indice) => inicio.add(Duration(days: indice)));
  }

  List<int> _conteoPorDia(List<DateTime> dias, {bool obligatorias = true}) {
    return dias.map((dia) {
      return _pausas.where((item) {
        if (item is! Map<String, dynamic>) return false;
        final completada = item['completada'] == true;
        final tipo = ActivityTypes.normalize(item['tipo']?.toString());
        final fecha = _parsearFecha(item['fecha']);
        if (!completada || fecha == null) return false;
        if ((ActivityTypes.isDetected(tipo)) != obligatorias) return false;
        return _mismaFecha(fecha, dia);
      }).length;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : brandText;
    final textSecondary = isDark ? const Color(0xFFCBD5E1) : brandMuted;
    final dias = _semanaActual();
    final obligatorias = _conteoPorDia(dias, obligatorias: true);
    final opcionales = _conteoPorDia(dias, obligatorias: false);
    final colorObligatorias = _metas.semaforo(obligatorias[_diaSeleccionado]);
    final indiceHoy = (DateTime.now().weekday - 1).clamp(0, 4);

    final diasHabiles = dias.where((d) => d.weekday <= 5).toList();
    final obligatoriasHabiles = [
      for (var i = 0; i < dias.length; i++)
        if (dias[i].weekday <= 5) obligatorias[i],
    ];
    final metaSstSemanal = _metas.semanal;
    final totalObligatoriasSemana = obligatoriasHabiles.fold<int>(
      0,
      (suma, valor) => suma + valor,
    );
    final cumplioMetaSst = totalObligatoriasSemana >= metaSstSemanal;
    final diasQueCumplieron = obligatoriasHabiles
        .where((valor) => _metas.cumple(valor))
        .length;

    final total = _estadisticas.fold<int>(
      0,
      (suma, item) => suma + _asInt((item as Map<String, dynamic>)['total']),
    );
    final completadas = _estadisticas.fold<int>(
      0,
      (suma, item) =>
          suma + _asInt((item as Map<String, dynamic>)['completadas']),
    );
    final efectividad = total == 0
        ? 0
        : ((completadas / total) * 100).round();

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF0B1424)
          : const Color(0xFFEAF3F8),
      appBar: AppBar(
        title: Text(
          widget.usuario.nombre,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: Colors.transparent,
        foregroundColor: textPrimary,
        actions: [
          IconButton(
            tooltip: 'Metas SST',
            onPressed: _abrirMetas,
            icon: const Icon(Icons.tune_rounded),
          ),
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _cargar,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator(color: brandBlue))
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: textSecondary),
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _cargar,
              color: brandBlue,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                children: [
                  Text(
                    'Estadísticas de pausas activas',
                    style: TextStyle(
                      color: textPrimary,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Metas SST (líder): ${_metas.diaria} al día · ${_metas.semanal} a la semana. '
                    'Solo cuentan los ejercicios con detección. Las rutinas adicionales son opcionales.',
                    style: TextStyle(color: textSecondary, height: 1.4),
                  ),
                  const SizedBox(height: 18),
                  _tarjetaMetasSst(
                    isDark: isDark,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  ),
                  const SizedBox(height: 14),
                  _tarjetaResumenSemana(
                    isDark: isDark,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    totalObligatoriasSemana: totalObligatoriasSemana,
                    metaSstSemanal: metaSstSemanal,
                    cumplioMetaSst: cumplioMetaSst,
                    diasQueCumplieron: diasQueCumplieron,
                    totalDias: diasHabiles.length,
                  ),
                  const SizedBox(height: 18),
                  // ===== Gráfica semanal (separada de práctica libre) =====
                  AppSurface(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Semana actual (Lun - Vie)',
                          style: TextStyle(
                            color: textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Toca un día para ver su detalle. Las rutinas opcionales se muestran aparte y no cuentan para la meta SST.',
                          style: TextStyle(
                            color: textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (var i = 0; i < 5; i++)
                              Expanded(
                                child: _barraDia(
                                  etiqueta: _nombreDia(dias[i]),
                                  valor: obligatorias[i],
                                  meta: _metas.diaria,
                                  seleccionado: _diaSeleccionado == i,
                                  esHoy: i == indiceHoy,
                                  color: _metas.semaforo(obligatorias[i]),
                                  onTap: () =>
                                      setState(() => _diaSeleccionado = i),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _chip(
                          '${_nombreDiaLargo(dias[_diaSeleccionado].weekday)}: ${obligatorias[_diaSeleccionado]} ejercicio(s) SST (detección) · ${opcionales[_diaSeleccionado]} rutina(s) opcional(es)',
                          colorObligatorias,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _tarjetaOpcionales(
                    isDark: isDark,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    valor: opcionales[_diaSeleccionado],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: _kpi(
                          'Ejercicios SST',
                          completadas.toString(),
                          const Color(0xFF15803D),
                          isDark,
                          textPrimary,
                          textSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _kpi(
                          'Efectividad',
                          '$efectividad%',
                          brandBlue,
                          isDark,
                          textPrimary,
                          textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }

  Widget _tarjetaMetasSst({
    required bool isDark,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final plan = _planHoy;
    final meta = plan.metaTotal;
    final estadoColor = plan.completo
        ? const Color(0xFF15803D)
        : (plan.estadoGeneral == 'NO_CUMPLIDO' ? const Color(0xFFCF3A3A) : brandBlue);

    return AppSurface(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(icon: Icons.track_changes_rounded, color: estadoColor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Metas de la líder SST',
                      style: TextStyle(
                        color: textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      plan.tieneMeta
                          ? 'Estado por día y por franja (según plan y hora del servidor).'
                          : 'Hoy no hay ejercicios asignados por la líder SST.',
                      style: TextStyle(color: textSecondary, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              if (plan.tieneMeta)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: estadoColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    plan.completo ? 'Cumplido' : (plan.estadoGeneral == 'NO_CUMPLIDO' ? 'No cumplido' : 'Pendiente'),
                    style: TextStyle(color: estadoColor, fontSize: 11, fontWeight: FontWeight.w800),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (!plan.tieneMeta)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: brandBlue.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: brandBlue.withValues(alpha: 0.10)),
              ),
              child: Text(
                'Este usuario puede seguir haciendo pausas activas (práctica libre), pero no tiene una meta SST asignada para hoy.',
                style: TextStyle(color: textSecondary, fontSize: 12.5, height: 1.4),
              ),
            )
          else ...[
            Text(
              'Hoy: ${plan.realizadoTotal.clamp(0, meta)}/$meta completados (SST)',
              style: TextStyle(color: textPrimary, fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: meta == 0 ? 0 : (plan.realizadoTotal / meta).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: brandBlue.withValues(alpha: 0.10),
                valueColor: AlwaysStoppedAnimation<Color>(estadoColor),
              ),
            ),
            const SizedBox(height: 12),
            for (final franja in plan.franjas) ...[
              _franjaDetalle(franja, isDark, textPrimary, textSecondary),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 4),
            const Divider(height: 20),
            Text('Semana (estado por día)', style: TextStyle(color: textPrimary, fontWeight: FontWeight.w800, fontSize: 13)),
            const SizedBox(height: 8),
            for (final dia in _semana) _filaDiaSemana(dia, textPrimary, textSecondary),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFED7AA)),
              ),
              child: const Text(
                'Práctica libre (fuera de franja o sin plan): no cuenta para SST. Sí cuenta para logros y estadísticas personales.',
                style: TextStyle(color: Color(0xFF9A3412), fontSize: 11, height: 1.35, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _franjaDetalle(FranjaMetaDia franja, bool isDark, Color textPrimary, Color textSecondary) {
    final color = franja.completa
        ? const Color(0xFF15803D)
        : (franja.noCumplida ? const Color(0xFFCF3A3A) : (franja.activa ? brandBlue : brandMuted));
    final icon = franja.completa
        ? Icons.check_circle_rounded
        : (franja.noCumplida ? Icons.cancel_rounded : Icons.schedule_rounded);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${_horaAmPm(franja.hora)} · ${franja.duracionMinutos} min',
                  style: TextStyle(color: textPrimary, fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
              ),
              Text(franja.estadoLabel, style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 6),
          for (final ej in franja.ejercicios)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Icon(ej.cumplido ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                      size: 14, color: ej.cumplido ? const Color(0xFF15803D) : textSecondary),
                  const SizedBox(width: 6),
                  Expanded(child: Text(ej.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: textPrimary, fontSize: 11.5))),
                  Text('${ej.realizado}/${ej.cantidad}', style: TextStyle(color: textSecondary, fontSize: 10.5, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _filaDiaSemana(PlanDia dia, Color textPrimary, Color textSecondary) {
    final fecha = DateTime.tryParse(dia.fecha);
    final nombre = fecha == null ? 'Día ${dia.diaSemana}' : _nombreDiaLargo(fecha.weekday);
    Color color;
    String estado;
    IconData icon;
    if (!dia.tieneMeta) {
      color = brandMuted; estado = 'Sin plan'; icon = Icons.remove_circle_outline_rounded;
    } else if (dia.completo) {
      color = const Color(0xFF15803D); estado = 'Cumplido'; icon = Icons.check_circle_rounded;
    } else if (dia.estadoGeneral == 'NO_CUMPLIDO') {
      color = const Color(0xFFCF3A3A); estado = 'No cumplido'; icon = Icons.cancel_rounded;
    } else {
      color = brandBlue; estado = 'Pendiente'; icon = Icons.schedule_rounded;
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(nombre, style: TextStyle(color: textPrimary, fontSize: 12.5, fontWeight: FontWeight.w600))),
          Text(dia.tieneMeta ? '${dia.realizadoTotal}/${dia.metaTotal}' : '—', style: TextStyle(color: textSecondary, fontSize: 11, fontWeight: FontWeight.w700)),
          const SizedBox(width: 10),
          Container(
            width: 88,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
            child: Text(estado, style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  Widget _tarjetaOpcionales({
    required bool isDark,
    required Color textPrimary,
    required Color textSecondary,
    required int valor,
  }) {
    final color = valor > 0 ? const Color(0xFF0F766E) : brandMuted;
    return AppSurface(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IconBadge(
            icon: Icons.self_improvement_rounded,
            color: color,
            size: 42,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Rutinas adicionales (opcionales)',
                  style: TextStyle(
                    color: textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'No cuentan para la meta SST. Sí cuentan para logros y estadísticas personales.',
                  style: TextStyle(
                    color: textSecondary,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          Text(
            valor.toString(),
            style: TextStyle(
              color: color,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _barraDia({
    required String etiqueta,
    required int valor,
    required int meta,
    required bool seleccionado,
    required bool esHoy,
    required Color color,
    required VoidCallback onTap,
  }) {
    final alto = (valor / (meta < 1 ? 1 : meta)).clamp(0.0, 1.0);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              valor.toString(),
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 150,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: seleccionado
                    ? color.withValues(alpha: 0.10)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: seleccionado
                      ? color.withValues(alpha: 0.35)
                      : Colors.transparent,
                ),
              ),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  height: 20 + (110 * alto),
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [color.withValues(alpha: 0.72), color],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              etiqueta,
              style: TextStyle(
                color: esHoy ? brandBlue : brandMuted,
                fontSize: 11,
                fontWeight: esHoy ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String texto, Color color) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Text(
        texto,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _kpi(
    String etiqueta,
    String valor,
    Color color,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    return AppSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            etiqueta,
            style: TextStyle(
              color: textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            valor,
            style: TextStyle(
              color: color,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tarjetaResumenSemana({
    required bool isDark,
    required Color textPrimary,
    required Color textSecondary,
    required int totalObligatoriasSemana,
    required int metaSstSemanal,
    required bool cumplioMetaSst,
    required int diasQueCumplieron,
    required int totalDias,
  }) {
    final color = cumplioMetaSst
        ? const Color(0xFF15803D)
        : (totalObligatoriasSemana > 0
              ? const Color(0xFFD97706)
              : const Color(0xFF64748B));
    final etiqueta = cumplioMetaSst
        ? 'Completó'
        : (totalObligatoriasSemana > 0 ? 'En progreso' : 'No completo');

    return AppSurface(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                icon: cumplioMetaSst
                    ? Icons.verified_rounded
                    : Icons.shield_moon_rounded,
                color: color,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Meta semanal SST',
                      style: TextStyle(
                        color: textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Ejercicios con detección de movimiento (Lun-Vie).',
                      style: TextStyle(color: textSecondary, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  etiqueta,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '$totalObligatoriasSemana de $metaSstSemanal ejercicios SST esta semana',
            style: TextStyle(
              color: textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: (totalObligatoriasSemana / metaSstSemanal).clamp(
                0.0,
                1.0,
              ),
              minHeight: 8,
              backgroundColor: color.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '$diasQueCumplieron de $totalDias días hábiles cumplieron la meta diaria de ${_metas.diaria}.',
            style: TextStyle(
              color: textSecondary,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}