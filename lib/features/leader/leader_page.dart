import 'package:flutter/material.dart';

import '../../data/models/plan_semanal_model.dart';
import '../../data/models/recordatorio_global_model.dart';
import '../../data/models/usuario_estadistica_model.dart';
import '../../data/services/auth_service.dart';
import '../../data/services/leader_service.dart';
import '../../data/services/plan_semanal_service.dart';
import '../../data/services/recordatorio_global_service.dart';
import '../../data/services/sst_metas_service.dart';
import '../../main.dart';
import '../../widgets/design_system.dart';
import '../support/support_page.dart';
import 'sst_metas_dialog.dart';
import 'user_stats_page.dart';
import 'weekly_planner_page.dart';

class LeaderPage extends StatefulWidget {
  const LeaderPage({super.key});

  @override
  State<LeaderPage> createState() => _LeaderPageState();
}

class _LeaderPageState extends State<LeaderPage>
    with SingleTickerProviderStateMixin {
  final LeaderService _leaderService = LeaderService();
  final RecordatorioGlobalService _recordatorioService =
      RecordatorioGlobalService();
  final PlanSemanalService _planSemanalService = PlanSemanalService();

  late final TabController _tabController;
  List<UsuarioEstadistica> _usuarios = const [];
  Map<int, PlanDia> _planHoyPorUsuario = const {};
  List<RecordatorioGlobal> _recordatorios = const [];
  SstMetasConfig _metas = const SstMetasConfig();
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _cargarDatos();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _cargarDatos() async {
    setState(() {
      _cargando = true;
      _error = null;
    });

    try {
      final resultados = await Future.wait([
        _leaderService.obtenerEstadisticasUsuarios(),
        _recordatorioService.obtenerTodos(),
        SstMetasService.instance.cargar(),
      ]);

      final usuarios = resultados[0] as List<UsuarioEstadistica>;
      final planes = await Future.wait(usuarios.map((u) async {
        try {
          final semana = await _planSemanalService.semanaUsuario(u.id);
          final hoy = DateTime.now();
          final fechaHoy = '${hoy.year}-${hoy.month.toString().padLeft(2, '0')}-${hoy.day.toString().padLeft(2, '0')}';
          final planHoy = semana.isEmpty
              ? PlanDia.vacio(fechaHoy, hoy.weekday)
              : semana.firstWhere((d) => d.fecha == fechaHoy, orElse: () => semana.first);
          return MapEntry(u.id, planHoy);
        } catch (_) {
          final hoy = DateTime.now();
          final fechaHoy = '${hoy.year}-${hoy.month.toString().padLeft(2, '0')}-${hoy.day.toString().padLeft(2, '0')}';
          return MapEntry(u.id, PlanDia.vacio(fechaHoy, hoy.weekday));
        }
      }));

      if (!mounted) return;
      setState(() {
        _usuarios = usuarios;
        _planHoyPorUsuario = Map<int, PlanDia>.fromEntries(planes);
        _recordatorios = resultados[1] as List<RecordatorioGlobal>;
        _metas = resultados[2] as SstMetasConfig;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  Future<void> _abrirMetas() async {
    final cambiadas = await showDialog<bool>(
      context: context,
      builder: (_) => SstMetasDialog(config: _metas),
    );
    if (cambiadas == true) {
      await _cargarDatos();
    }
  }

  Future<void> _cerrarSesion() async {
    await AuthService.clearSession();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
  }

  Future<void> _abrirDialogoRecordatorio({RecordatorioGlobal? actual}) async {
    final resultado = await showDialog<_RecordatorioFormResult>(
      context: context,
      builder: (_) => _RecordatorioDialog(actual: actual),
    );
    if (resultado == null) return;

    final candidato = actual?.copyWith(
      hora: resultado.hora,
      diasSemana: resultado.diasSemana,
      mensaje: resultado.mensaje,
      activo: resultado.activo,
    );

    try {
      if (actual == null) {
        await _recordatorioService.crear(
          hora: resultado.hora,
          diasSemana: resultado.diasSemana,
          mensaje: resultado.mensaje,
          activo: resultado.activo,
        );
      } else {
        await _recordatorioService.actualizar(candidato!);
      }
      await _cargarDatos();
      if (!mounted) return;
      _mostrarMensaje(
        actual == null ? 'Recordatorio creado.' : 'Recordatorio actualizado.',
      );
    } catch (e) {
      if (actual == null || candidato == null || !_esConflictoPlan(e)) {
        if (!mounted) return;
        _mostrarMensaje(_mensajeError(e), esError: true);
        return;
      }
      if (!mounted) return;
      final forzar = await _confirmarQuitarFranjas('actualizarlo');
      if (!forzar) return;
      try {
        await _recordatorioService.actualizar(candidato, forzar: true);
        await _cargarDatos();
        if (!mounted) return;
        _mostrarMensaje(
          'Recordatorio actualizado y franjas del plan eliminadas.',
        );
      } catch (e2) {
        if (!mounted) return;
        _mostrarMensaje(_mensajeError(e2), esError: true);
      }
    }
  }

  Future<void> _eliminarRecordatorio(RecordatorioGlobal recordatorio) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar recordatorio'),
        content: Text(
          'Se eliminará el recordatorio de ${recordatorio.horaEtiqueta}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB42323),
              foregroundColor: Colors.white,
            ),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    try {
      await _recordatorioService.eliminar(recordatorio.id);
      await _cargarDatos();
      if (!mounted) return;
      _mostrarMensaje('Recordatorio eliminado.');
    } catch (e) {
      if (!mounted) return;
      if (!_esConflictoPlan(e)) {
        _mostrarMensaje(_mensajeError(e), esError: true);
        return;
      }

      // El backend pide reasignar primero. Ofrecemos eliminar también las
      // franjas que usan esta hora para que el líder no quede bloqueado.
      final forzar = await _confirmarQuitarFranjas('eliminarlo');
      if (!forzar) return;

      try {
        await _recordatorioService.eliminar(recordatorio.id, forzar: true);
        await _cargarDatos();
        if (!mounted) return;
        _mostrarMensaje('Recordatorio y franjas del plan eliminados.');
      } catch (e2) {
        if (!mounted) return;
        _mostrarMensaje(_mensajeError(e2), esError: true);
      }
    }
  }

  Future<void> _cambiarEstado(RecordatorioGlobal recordatorio) async {
    final candidato = recordatorio.copyWith(activo: !recordatorio.activo);
    try {
      await _recordatorioService.actualizar(candidato);
      await _cargarDatos();
    } catch (e) {
      if (!mounted) return;
      if (!_esConflictoPlan(e)) {
        _mostrarMensaje(_mensajeError(e), esError: true);
        return;
      }
      final forzar = await _confirmarQuitarFranjas(
        recordatorio.activo ? 'desactivarlo' : 'activarlo',
      );
      if (!forzar) return;
      try {
        await _recordatorioService.actualizar(candidato, forzar: true);
        await _cargarDatos();
        if (!mounted) return;
        _mostrarMensaje('Recordatorio actualizado y franjas del plan eliminadas.');
      } catch (e2) {
        if (!mounted) return;
        _mostrarMensaje(_mensajeError(e2), esError: true);
      }
    }
  }

  void _mostrarMensaje(String mensaje, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: esError
            ? const Color(0xFFB42323)
            : const Color(0xFF15803D),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _mensajeError(Object e) {
    final msg = e.toString().replaceAll('Exception: ', '');
    if (msg.contains('reasignacion_requerida') || msg.contains('ejercicios asignados')) {
      return 'No se puede cambiar/eliminar: este recordatorio tiene ejercicios asignados en el plan. Reasigna esos ejercicios a otra franja y vuelve a intentar.';
    }
    if (msg.contains('sesión') || msg.contains('sesion')) return msg;
    return 'No se pudo completar la acción. Revisa la conexión con el backend.';
  }

  bool _esConflictoPlan(Object e) {
    final msg = e.toString();
    return msg.contains('reasignacion_requerida') ||
        msg.contains('ejerciciosAsignados');
  }

  /// El backend bloquea cambios en recordatorios usados por el plan. Pregunta
  /// al líder si acepta quitar también esas franjas antes de continuar.
  Future<bool> _confirmarQuitarFranjas(String accion) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Recordatorio en uso'),
        content: Text(
          'Este recordatorio tiene ejercicios asignados en el plan semanal. '
          'Para $accion también se quitarán esas franjas del plan '
          '(incluidas las versiones anteriores).\n\n'
          'Las pausas que los usuarios ya registraron no se modifican.\n\n'
          '¿Continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB42323),
              foregroundColor: Colors.white,
            ),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : brandText;
    final textSecondary = isDark ? const Color(0xFFCBD5E1) : brandMuted;

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF0B1424)
          : const Color(0xFFEAF3F8),
      appBar: AppBar(
        title: const Text(
          'Panel de Líder SST',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: textPrimary,
        actions: [
          IconButton(
            tooltip: 'Metas SST',
            onPressed: _abrirMetas,
            icon: const Icon(Icons.tune_rounded),
          ),
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _cargarDatos,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: _cerrarSesion,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: brandBlue,
          unselectedLabelColor: textSecondary,
          indicatorColor: brandBlue,
          tabs: const [
            Tab(text: 'Cumplimiento'),
            Tab(text: 'Recordatorios'),
            Tab(text: 'Plan semanal'),
          ],
        ),
      ),
      floatingActionButton: AnimatedBuilder(
        animation: _tabController,
        builder: (context, _) {
          if (_tabController.index != 1) return const SizedBox.shrink();
          return FloatingActionButton.extended(
            onPressed: () => _abrirDialogoRecordatorio(),
            backgroundColor: brandBlue,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add_alarm_rounded),
            label: const Text('Nuevo recordatorio'),
          );
        },
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator(color: brandBlue))
          : _error != null
          ? _estadoError(textPrimary, textSecondary)
          : TabBarView(
              controller: _tabController,
              children: [
                _tabCumplimiento(isDark, textPrimary, textSecondary),
                _tabRecordatorios(isDark, textPrimary, textSecondary),
                const WeeklyPlannerPage(embedded: true),
              ],
            ),
    );
  }

  Widget _estadoError(Color textPrimary, Color textSecondary) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: AppSurface(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                color: Color(0xFFB42323),
                size: 42,
              ),
              const SizedBox(height: 12),
              Text(
                'No se pudo cargar el panel',
                style: TextStyle(
                  color: textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _error ?? 'Error desconocido',
                textAlign: TextAlign.center,
                style: TextStyle(color: textSecondary),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _cargarDatos,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabCumplimiento(bool isDark, Color textPrimary, Color textSecondary) {
    final activos = _recordatorios.where((item) => item.activo).length;

    return RefreshIndicator(
      onRefresh: _cargarDatos,
      color: brandBlue,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          Text(
            'Cumplimiento del equipo',
            style: TextStyle(
              color: textPrimary,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Revisa por usuario si cumplió las franjas/ejercicios propuestos por la líder SST hoy (mismo cálculo que ve el usuario). La meta semanal SST es de ${_metas.semanal} ejercicios con detección.',
            style: TextStyle(color: textSecondary, height: 1.4),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _resumenCard(
                'Usuarios',
                _usuarios.length.toString(),
                Icons.groups_rounded,
                brandBlue,
                isDark,
                textPrimary,
              ),
              _resumenCard(
                'Meta SST semana',
                _metas.semanal.toString(),
                Icons.flag_rounded,
                const Color(0xFF15803D),
                isDark,
                textPrimary,
              ),
              _resumenCard(
                'Recordatorios activos',
                activos.toString(),
                Icons.notifications_active_rounded,
                brandTeal,
                isDark,
                textPrimary,
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_usuarios.isEmpty)
            AppSurface(
              child: Text(
                'Todavía no hay usuarios con estadísticas para mostrar.',
                style: TextStyle(color: textSecondary),
              ),
            )
          else
            ..._usuarios.map(
              (usuario) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _usuarioCard(
                  usuario,
                  isDark,
                  textPrimary,
                  textSecondary,
                  _planHoyPorUsuario[usuario.id],
                ),
              ),
            ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SupportPage()),
              );
            },
            icon: const Icon(Icons.support_agent_rounded),
            label: const Text('Ver reportes de soporte'),
          ),
        ],
      ),
    );
  }

  Widget _tabRecordatorios(
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    return RefreshIndicator(
      onRefresh: _cargarDatos,
      color: brandBlue,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
        children: [
          Text(
            'Recordatorios globales',
            style: TextStyle(
              color: textPrimary,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Configura las horas en que la app notificará a los usuarios. Si un recordatorio ya tiene ejercicios asignados en el plan, podrás confirmar que también se quiten esas franjas al cambiarlo o eliminarlo.',
            style: TextStyle(color: textSecondary, height: 1.4),
          ),
          const SizedBox(height: 18),
          if (_recordatorios.isEmpty)
            AppSurface(
              child: Column(
                children: [
                  Icon(
                    Icons.alarm_off_rounded,
                    size: 42,
                    color: textSecondary,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'No hay recordatorios configurados.',
                    style: TextStyle(
                      color: textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Crea uno para definir la hora de las pausas activas.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: textSecondary),
                  ),
                ],
              ),
            )
          else
            ..._recordatorios.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _recordatorioCard(item, isDark, textPrimary, textSecondary),
              ),
            ),
        ],
      ),
    );
  }

  Widget _resumenCard(
    String titulo,
    String valor,
    IconData icono,
    Color color,
    bool isDark,
    Color textPrimary,
  ) {
    return SizedBox(
      width: 170,
      child: AppSurface(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            IconBadge(icon: icono, color: color, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    valor,
                    style: TextStyle(
                      color: textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    titulo,
                    style: TextStyle(
                      color: isDark ? const Color(0xFFCBD5E1) : brandMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _usuarioCard(
    UsuarioEstadistica usuario,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
    PlanDia? planHoy,
  ) {
    final color = _metas.semaforo(usuario.ejerciciosRealizados);
    final plan = planHoy ?? PlanDia.vacio('', 0);
    final estado = !plan.tieneMeta
        ? 'Sin plan hoy'
        : (plan.completo ? 'Cumplido' : (plan.estadoGeneral == 'NO_CUMPLIDO' ? 'No cumplido' : 'Pendiente'));
    final estadoColor = !plan.tieneMeta
        ? brandMuted
        : (plan.completo ? const Color(0xFF15803D) : (plan.estadoGeneral == 'NO_CUMPLIDO' ? const Color(0xFFCF3A3A) : brandBlue));

    return AppSurface(
      padding: const EdgeInsets.all(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => UserStatsPage(usuario: usuario)),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: color.withValues(alpha: 0.14),
                  child: Text(
                    usuario.nombre.isNotEmpty
                        ? usuario.nombre[0].toUpperCase()
                        : '?',
                    style: TextStyle(color: color, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        usuario.nombre,
                        style: TextStyle(
                          color: textPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        usuario.correo,
                        style: TextStyle(color: textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: estadoColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    estado,
                    style: TextStyle(color: estadoColor, fontSize: 11, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, color: textSecondary),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _pill('SST semana: ${usuario.ejerciciosRealizados}/${_metas.semanal}', color),
                _pill('Hoy: ${plan.realizadoTotal}/${plan.metaTotal}', estadoColor),
              ],
            ),
            if (plan.tieneMeta) ...[
              const SizedBox(height: 10),
              for (final franja in plan.franjas)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _franjaUsuarioRow(franja, textPrimary, textSecondary),
                ),
            ] else
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'Sin meta SST asignada para hoy. La práctica libre no cuenta para SST.',
                  style: TextStyle(color: textSecondary, fontSize: 11.5),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _franjaUsuarioRow(FranjaMetaDia franja, Color textPrimary, Color textSecondary) {
    final color = franja.completa
        ? const Color(0xFF15803D)
        : (franja.noCumplida ? const Color(0xFFCF3A3A) : (franja.activa ? brandBlue : brandMuted));
    final icon = franja.completa
        ? Icons.check_circle_rounded
        : (franja.noCumplida ? Icons.cancel_rounded : Icons.schedule_rounded);
    final detalle = franja.ejercicios.map((e) => '${e.nombre} (${e.realizado}/${e.cantidad})').join(' · ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${_horaAmPm(franja.hora)} ${franja.estadoLabel}: $detalle',
            style: TextStyle(color: textPrimary, fontSize: 11.5, height: 1.35),
          ),
        ),
      ],
    );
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

  Widget _pill(String texto, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        texto,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _recordatorioCard(
    RecordatorioGlobal item,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    final color = item.activo ? brandBlue : brandMuted;
    return AppSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(icon: Icons.alarm_rounded, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.horaEtiqueta,
                      style: TextStyle(
                        color: textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.diasEtiqueta,
                      style: TextStyle(color: textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Switch(
                value: item.activo,
                activeThumbColor: brandBlue,
                onChanged: (_) => _cambiarEstado(item),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            item.mensaje,
            style: TextStyle(color: textSecondary, height: 1.4),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              TextButton.icon(
                onPressed: () => _abrirDialogoRecordatorio(actual: item),
                icon: const Icon(Icons.edit_rounded, size: 18),
                label: const Text('Editar'),
              ),
              TextButton.icon(
                onPressed: () => _eliminarRecordatorio(item),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: Color(0xFFB42323),
                ),
                label: const Text(
                  'Eliminar',
                  style: TextStyle(color: Color(0xFFB42323)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecordatorioFormResult {
  final String hora;
  final String diasSemana;
  final String mensaje;
  final bool activo;

  const _RecordatorioFormResult({
    required this.hora,
    required this.diasSemana,
    required this.mensaje,
    required this.activo,
  });
}

class _RecordatorioDialog extends StatefulWidget {
  final RecordatorioGlobal? actual;

  const _RecordatorioDialog({this.actual});

  @override
  State<_RecordatorioDialog> createState() => _RecordatorioDialogState();
}

class _RecordatorioDialogState extends State<_RecordatorioDialog> {
  late TimeOfDay _hora;
  late TextEditingController _mensajeController;
  late bool _activo;
  late Set<int> _diasSeleccionados;

  static const _dias = <int, String>{
    1: 'Lun',
    2: 'Mar',
    3: 'Mié',
    4: 'Jue',
    5: 'Vie',
    6: 'Sáb',
    7: 'Dom',
  };

  @override
  void initState() {
    super.initState();
    final actual = widget.actual;
    _hora = _parseHora(actual?.hora);
    _mensajeController = TextEditingController(
      text: actual?.mensaje ?? 'Es hora de tu pausa activa. ¡Mueve tu cuerpo!',
    );
    _activo = actual?.activo ?? true;
    _diasSeleccionados = _parseDias(actual?.diasSemana);
  }

  @override
  void dispose() {
    _mensajeController.dispose();
    super.dispose();
  }

  TimeOfDay _parseHora(String? valor) {
    if (valor == null || !valor.contains(':')) {
      return const TimeOfDay(hour: 14, minute: 0);
    }
    final partes = valor.split(':');
    return TimeOfDay(
      hour: int.tryParse(partes[0]) ?? 14,
      minute: int.tryParse(partes[1]) ?? 0,
    );
  }

  Set<int> _parseDias(String? valor) {
    final dias =
        valor
            ?.split(',')
            .map((item) => int.tryParse(item.trim()))
            .whereType<int>()
            .where((dia) => dia >= 1 && dia <= 7)
            .toSet() ??
        <int>{};
    return dias.isEmpty ? {1, 2, 3, 4, 5} : dias;
  }

  String _horaComoTexto() {
    final hora = _hora.hour.toString().padLeft(2, '0');
    final minuto = _hora.minute.toString().padLeft(2, '0');
    return '$hora:$minuto';
  }

  Future<void> _seleccionarHora() async {
    final seleccion = await showTimePicker(context: context, initialTime: _hora);
    if (seleccion != null) {
      setState(() => _hora = seleccion);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.actual == null ? 'Nuevo recordatorio' : 'Editar recordatorio',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OutlinedButton.icon(
              onPressed: _seleccionarHora,
              icon: const Icon(Icons.schedule_rounded),
              label: Text('Hora: ${_horaComoTexto()}'),
            ),
            const SizedBox(height: 14),
            const Text(
              'Días',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _dias.entries.map((dia) {
                final seleccionado = _diasSeleccionados.contains(dia.key);
                return FilterChip(
                  label: Text(dia.value),
                  selected: seleccionado,
                  onSelected: (value) {
                    setState(() {
                      if (value) {
                        _diasSeleccionados.add(dia.key);
                      } else if (_diasSeleccionados.length > 1) {
                        _diasSeleccionados.remove(dia.key);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _mensajeController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Mensaje',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _activo,
              onChanged: (value) => setState(() => _activo = value),
              title: const Text('Recordatorio activo'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: () {
            final mensaje = _mensajeController.text.trim();
            if (mensaje.isEmpty) return;
            final dias = _diasSeleccionados.toList()..sort();
            Navigator.pop(
              context,
              _RecordatorioFormResult(
                hora: _horaComoTexto(),
                diasSemana: dias.join(','),
                mensaje: mensaje,
                activo: _activo,
              ),
            );
          },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}