import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/plan_semanal_model.dart';
import '../../data/models/recordatorio_global_model.dart';
import '../../data/services/ejercicio_service.dart';
import '../../data/services/plan_semanal_service.dart';
import '../../data/services/recordatorio_global_service.dart';
import '../../main.dart';
import '../../widgets/design_system.dart';

/// Planificador semanal del Líder SST con franjas horarias ligadas a recordatorios.
class WeeklyPlannerPage extends StatefulWidget {
  final bool embedded;
  const WeeklyPlannerPage({super.key, this.embedded = false});

  @override
  State<WeeklyPlannerPage> createState() => _WeeklyPlannerPageState();
}

class _WeeklyPlannerPageState extends State<WeeklyPlannerPage> {
  static const _dias = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
  static const _diasCortos = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

  final PlanSemanalService _planService = PlanSemanalService();
  final EjercicioService _ejercicioService = EjercicioService();
  final RecordatorioGlobalService _recordatorioService = RecordatorioGlobalService();
  final Map<int, List<EjercicioPlanSemanal>> _asignaciones = {
    for (var dia = 1; dia <= 7; dia++) dia: <EjercicioPlanSemanal>[],
  };

  List<_EjercicioCatalogo> _catalogo = const [];
  List<RecordatorioGlobal> _recordatorios = const [];
  String _modo = 'FIJO';
  DateTime _semana = _lunesDe(DateTime.now());
  bool _cargando = true;
  bool _guardando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar(inicial: true);
  }

  static DateTime _lunesDe(DateTime fecha) {
    final dia = DateTime(fecha.year, fecha.month, fecha.day);
    return dia.subtract(Duration(days: dia.weekday - 1));
  }

  Future<void> _cargar({bool inicial = false}) async {
    if (mounted) setState(() { _cargando = true; _error = null; });
    try {
      final fechaEditor = _modo == 'SEMANAL' ? _semana : null;
      final resultados = await Future.wait([
        _ejercicioService.obtenerEjercicios(),
        _planService.obtener(fecha: fechaEditor),
        _recordatorioService.obtenerTodos(soloActivos: true),
      ]);

      final catalogo = <_EjercicioCatalogo>[];
      for (final item in (resultados[0] as List<dynamic>).whereType<Map>()) {
        final id = _asInt(item['id']);
        final nombre = item['nombre']?.toString().trim() ?? '';
        if (id > 0 && nombre.isNotEmpty) {
          catalogo.add(_EjercicioCatalogo(id: id, nombre: nombre, duracion: _asInt(item['duracion'])));
        }
      }

      final plan = resultados[1] as PlanSemanal;
      final mapa = <int, List<EjercicioPlanSemanal>>{for (var dia = 1; dia <= 7; dia++) dia: <EjercicioPlanSemanal>[]};
      for (final dia in plan.dias) {
        if (dia.diaSemana < 1 || dia.diaSemana > 7) continue;
        mapa[dia.diaSemana] = List.of(dia.ejercicios);
      }

      final recordatorios = (resultados[2] as List<RecordatorioGlobal>);

      if (!mounted) return;
      setState(() {
        _catalogo = catalogo;
        _recordatorios = recordatorios;
        _asignaciones..clear()..addAll(mapa);
        if (inicial && plan.modo != null) _modo = plan.modo!;
        if (inicial && plan.semanaInicio != null) {
          final fecha = DateTime.tryParse(plan.semanaInicio!);
          if (fecha != null) _semana = _lunesDe(fecha);
        }
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo cargar el plan semanal: ${_mensajeError(e)}';
        _cargando = false;
      });
    }
  }

  Future<void> _cambiarModo(String modo) async {
    if (_modo == modo) return;
    setState(() => _modo = modo);
    await _cargar();
  }

  Future<void> _moverSemana(int dias) async {
    setState(() => _semana = _semana.add(Duration(days: dias)));
    await _cargar();
  }

  List<RecordatorioGlobal> _recordatoriosDelDia(int diaSemana) {
    final lista = _recordatorios.where((r) {
      if (!r.activo) return false;
      final dias = r.diasSemana.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
      return dias.isEmpty || dias.contains(diaSemana.toString());
    }).toList();
    lista.sort((a, b) => a.hora.compareTo(b.hora));
    return lista;
  }

  String _etiquetaHora(String hora) {
    final partes = hora.split(':');
    if (partes.length < 2) return hora;
    final h = int.tryParse(partes[0]) ?? 0;
    final m = int.tryParse(partes[1]) ?? 0;
    final sufijo = h >= 12 ? 'p. m.' : 'a. m.';
    final hora12 = h % 12 == 0 ? 12 : h % 12;
    return '$hora12:${m.toString().padLeft(2, '0')} $sufijo';
  }

  Future<void> _agregarEjercicio(int dia) async {
    if (_catalogo.isEmpty) {
      _mensaje('No hay ejercicios disponibles para asignar.', ok: false);
      return;
    }
    final opcionesHora = _recordatoriosDelDia(dia);
    if (opcionesHora.isEmpty) {
      _mensaje('Este día no tiene recordatorios activos. Crea un recordatorio en la pestaña "Recordatorios" antes de asignar ejercicios.', ok: false);
      return;
    }
    final resultado = await showDialog<_SeleccionEjercicio>(
      context: context,
      builder: (_) => _EjercicioPlanDialog(
        titulo: 'Agregar a ${_dias[dia - 1]}',
        catalogo: _catalogo,
        opcionesHora: opcionesHora,
      ),
    );
    if (resultado == null) return;

    final lista = _asignaciones[dia]!;
    final duplicado = lista.any((item) => item.ejercicioId == resultado.ejercicioId && item.hora == resultado.hora);
    if (duplicado) {
      _mensaje('Ese ejercicio ya está asignado en la franja ${_etiquetaHora(resultado.hora ?? '')}.', ok: false);
      return;
    }
    setState(() {
      lista.add(EjercicioPlanSemanal(
        ejercicioId: resultado.ejercicioId,
        nombre: resultado.nombre,
        cantidad: resultado.cantidad,
        orden: lista.length,
        hora: resultado.hora,
        duracionMinutos: resultado.duracionMinutos,
        recordatorioGlobalId: resultado.recordatorioGlobalId,
      ));
      _ordenarDia(dia);
    });
  }

  void _ordenarDia(int dia) {
    _asignaciones[dia]?.sort((a, b) {
      final ha = a.hora ?? '99:99';
      final hb = b.hora ?? '99:99';
      final c = ha.compareTo(hb);
      if (c != 0) return c;
      return a.orden.compareTo(b.orden);
    });
  }

  Future<void> _editar(int dia, EjercicioPlanSemanal item) async {
    final opcionesHora = _recordatoriosDelDia(dia);
    if (opcionesHora.isEmpty) {
      _mensaje('Este día no tiene recordatorios activos. Crea uno antes de reasignar.', ok: false);
      return;
    }
    final resultado = await showDialog<_SeleccionEjercicio>(
      context: context,
      builder: (_) => _EjercicioPlanDialog(
        titulo: 'Editar ${item.nombre}',
        catalogo: _catalogo,
        opcionesHora: opcionesHora,
        ejercicioFijo: item.ejercicioId,
        cantidadInicial: item.cantidad,
        horaInicial: item.hora,
        duracionInicial: item.duracionMinutos,
      ),
    );
    if (resultado == null) return;
    final lista = _asignaciones[dia]!;
    final indice = lista.indexWhere((e) => e.ejercicioId == item.ejercicioId && e.hora == item.hora && e.orden == item.orden);
    if (indice < 0) return;
    setState(() {
      lista[indice] = item.copyWith(
        cantidad: resultado.cantidad,
        hora: resultado.hora,
        duracionMinutos: resultado.duracionMinutos,
        recordatorioGlobalId: resultado.recordatorioGlobalId,
      );
      _ordenarDia(dia);
    });
  }

  void _quitarEjercicio(int dia, EjercicioPlanSemanal item) {
    setState(() {
      _asignaciones[dia]?.removeWhere((e) => e.ejercicioId == item.ejercicioId && e.hora == item.hora && e.orden == item.orden);
    });
  }

  /// Una franja se identifica por su hora de inicio y usa la mayor duración
  /// entre sus ejercicios (igual que el backend). Así el plan no se rechaza
  /// por "solapamiento" cuando dos ejercicios de la misma hora tienen
  /// duraciones distintas.
  void _normalizarDuracionesPorFranja() {
    for (var dia = 1; dia <= 7; dia++) {
      final lista = _asignaciones[dia];
      if (lista == null || lista.isEmpty) continue;
      final maxPorHora = <String, int>{};
      for (final item in lista) {
        final hora = item.hora;
        if (hora == null) continue;
        final actual = maxPorHora[hora] ?? 0;
        if (item.duracionMinutos > actual) maxPorHora[hora] = item.duracionMinutos;
      }
      for (var i = 0; i < lista.length; i++) {
        final hora = lista[i].hora;
        final max = hora == null ? null : maxPorHora[hora];
        if (max != null && lista[i].duracionMinutos != max) {
          lista[i] = lista[i].copyWith(duracionMinutos: max);
        }
      }
    }
  }

  String? _validarAntesDeGuardar() {
    for (var dia = 1; dia <= 7; dia++) {
      final items = _asignaciones[dia] ?? const <EjercicioPlanSemanal>[];
      final recordatorios = _recordatoriosDelDia(dia);
      final horasValidas = recordatorios.map((r) => r.hora).toSet();
      for (final item in items) {
        final hora = item.hora;
        if (hora == null || hora.trim().isEmpty) {
          return 'El ejercicio "${item.nombre}" del ${_dias[dia - 1].toLowerCase()} no tiene hora. Asígnale una franja.';
        }
        if (horasValidas.isEmpty) {
          return 'El ${_dias[dia - 1].toLowerCase()} tiene ejercicios asignados pero no tiene recordatorios activos. Crea un recordatorio primero.';
        }
        if (!horasValidas.contains(hora)) {
          return 'La hora ${_etiquetaHora(hora)} del ${_dias[dia - 1].toLowerCase()} ya no coincide con un recordatorio activo. Reasigna "${item.nombre}".';
        }
      }
      // solapamiento
      final porHora = <String, int>{};
      for (final item in items) {
        final h = item.hora;
        if (h == null) continue;
        porHora[h] = porHora[h] == null ? item.duracionMinutos : (porHora[h]! > item.duracionMinutos ? porHora[h]! : item.duracionMinutos);
      }
      final franjas = porHora.entries.map((e) {
        final p = e.key.split(':');
        final inicio = (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p.length > 1 ? p[1] : '0') ?? 0);
        return _Rango(inicio, inicio + e.value, e.key);
      }).toList()..sort((a,b)=>a.inicio.compareTo(b.inicio));
      for (var i = 1; i < franjas.length; i++) {
        if (franjas[i].inicio < franjas[i - 1].fin) {
          return 'Las franjas del ${_dias[dia - 1].toLowerCase()} se solapan (${_etiquetaHora(franjas[i-1].hora)} y ${_etiquetaHora(franjas[i].hora)}). Ajusta la duración.';
        }
      }
    }
    return null;
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    _normalizarDuracionesPorFranja();
    final error = _validarAntesDeGuardar();
    if (error != null) {
      setState(() {});
      _mensaje(error, ok: false);
      return;
    }
    setState(() => _guardando = true);

    try {
      await _planService.guardar(
        modo: _modo,
        semanaInicio: _modo == 'SEMANAL' ? _semana : null,
        dias: _asignaciones,
      );
      if (!mounted) return;
      _mensaje('Plan semanal guardado. Aplica desde ahora en adelante.');
      await _cargar();
    } catch (e) {
      if (!mounted) return;
      final texto = _mensajeError(e);
      setState(() => _error = texto);
      _mensaje('No se pudo guardar el plan: $texto', ok: false);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  String _mensajeError(Object error) {
    const prefijo = 'Exception: ';
    final texto = error.toString();
    return texto.startsWith(prefijo) ? texto.substring(prefijo.length) : texto;
  }

  void _mensaje(String texto, {bool ok = true}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: ok ? const Color(0xFF15803D) : const Color(0xFFCF3A3A),
      behavior: SnackBarBehavior.floating,
      content: Text(texto),
    ));
  }

  int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : brandText;
    final textSecondary = isDark ? const Color(0xFFCBD5E1) : brandMuted;
    final contenido = _contenido(isDark, textPrimary, textSecondary);
    if (widget.embedded) return contenido;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0B1424) : const Color(0xFFEAF3F8),
      appBar: AppBar(
        title: const Text('Plan semanal', style: TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: Colors.transparent,
        foregroundColor: textPrimary,
        actions: [IconButton(tooltip: 'Actualizar', onPressed: _cargando ? null : _cargar, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: contenido,
    );
  }

  Widget _contenido(bool isDark, Color textPrimary, Color textSecondary) {
    if (_cargando) return const Center(child: CircularProgressIndicator(color: brandBlue));
    return RefreshIndicator(
      onRefresh: _cargar,
      color: brandBlue,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
        children: [
          Text('Meta diaria por franjas', style: TextStyle(color: textPrimary, fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
          const SizedBox(height: 6),
          Text(
            'Asigna ejercicios a la hora de un recordatorio global. Cada franja dura 60 minutos por defecto (configurable). El cumplimiento SST solo cuenta dentro de la franja.',
            style: TextStyle(color: textSecondary, height: 1.4),
          ),
          const SizedBox(height: 16),
          AppSurface(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Modo de repetición', style: TextStyle(color: textPrimary, fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 4),
              Text(_modo == 'FIJO' ? 'Se repite todas las semanas hasta que lo cambies.' : 'Aplica a la semana elegida. Si no defines la siguiente, se usa el último plan dejado.', style: TextStyle(color: textSecondary, fontSize: 12)),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                ChoiceChip(label: const Text('Fijo todos los meses'), selected: _modo == 'FIJO', onSelected: (_) => _cambiarModo('FIJO')),
                ChoiceChip(label: const Text('Editable semanalmente'), selected: _modo == 'SEMANAL', onSelected: (_) => _cambiarModo('SEMANAL')),
              ]),
              if (_modo == 'SEMANAL') ...[
                const SizedBox(height: 14),
                Row(children: [
                  IconButton(tooltip: 'Semana anterior', onPressed: () => _moverSemana(-7), icon: const Icon(Icons.chevron_left_rounded)),
                  Expanded(child: Column(children: [
                    Text('Semana del ${_etiquetaSemana()}', textAlign: TextAlign.center, style: TextStyle(color: textPrimary, fontWeight: FontWeight.w700, fontSize: 13)),
                    Text(_semanaActual() ? 'Semana actual' : 'Semana elegida', style: TextStyle(color: textSecondary, fontSize: 11)),
                  ])),
                  IconButton(tooltip: 'Semana siguiente', onPressed: () => _moverSemana(7), icon: const Icon(Icons.chevron_right_rounded)),
                ]),
              ],
            ]),
          ),
          if (_error != null) ...[const SizedBox(height: 12), Text(_error!, style: const TextStyle(color: Color(0xFFB42323), fontSize: 12))],
          const SizedBox(height: 18),
          for (var dia = 1; dia <= 7; dia++) ...[_diaCard(dia, isDark, textPrimary, textSecondary), const SizedBox(height: 12)],
          const SizedBox(height: 6),
          FilledButton.icon(
            onPressed: _guardando ? null : _guardar,
            style: FilledButton.styleFrom(backgroundColor: brandBlue, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 15), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            icon: _guardando ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.save_rounded),
            label: Text(_guardando ? 'Guardando...' : 'Guardar plan semanal', style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 10),
          Text('Los cambios aplican desde este momento hacia adelante. Los días ya registrados no se modifican.', textAlign: TextAlign.center, style: TextStyle(color: textSecondary, fontSize: 11.5)),
        ],
      ),
    );
  }

  String _etiquetaSemana() {
    final fin = _semana.add(const Duration(days: 6));
    const meses = ['enero','febrero','marzo','abril','mayo','junio','julio','agosto','septiembre','octubre','noviembre','diciembre'];
    if (_semana.month == fin.month) return '${_semana.day} al ${fin.day} de ${meses[_semana.month - 1]}';
    return '${_semana.day} de ${meses[_semana.month - 1]} al ${fin.day} de ${meses[fin.month - 1]}';
  }
  bool _semanaActual() => _lunesDe(DateTime.now()).difference(_semana).inDays.abs() < 1;

  Widget _diaCard(int dia, bool isDark, Color textPrimary, Color textSecondary) {
    final ejercicios = _asignaciones[dia] ?? const <EjercicioPlanSemanal>[];
    final recordatorios = _recordatoriosDelDia(dia);
    final horas = recordatorios.map((r) => _etiquetaHora(r.hora)).toList();
    final total = ejercicios.fold<int>(0, (suma, item) => suma + item.cantidad);

    // agrupar por hora
    final grupos = <String, List<EjercicioPlanSemanal>>{};
    for (final e in ejercicios) {
      final k = e.hora ?? '__sin_hora__';
      grupos.putIfAbsent(k, () => []).add(e);
    }
    final horasOrdenadas = grupos.keys.toList()..sort();

    return AppSurface(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 42, height: 42, alignment: Alignment.center, decoration: BoxDecoration(color: brandBlue.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(13)), child: Text(_diasCortos[dia - 1], style: const TextStyle(color: brandBlue, fontSize: 11, fontWeight: FontWeight.w800))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_dias[dia - 1], style: TextStyle(color: textPrimary, fontWeight: FontWeight.w800, fontSize: 15)),
            Text(ejercicios.isEmpty ? 'Sin asignar · día libre' : '${ejercicios.length} ejercicio(s) · $total repeticiones', style: TextStyle(color: textSecondary, fontSize: 11.5)),
          ])),
          IconButton(tooltip: 'Agregar ejercicio', onPressed: () => _agregarEjercicio(dia), icon: const Icon(Icons.add_circle_outline_rounded), color: brandBlue),
        ]),
        const SizedBox(height: 8),
        if (recordatorios.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(10)),
            child: const Text('Sin recordatorios activos este día. Crea uno en "Recordatorios" para poder asignar franjas.', style: TextStyle(color: Color(0xFF92400E), fontSize: 11.5, fontWeight: FontWeight.w600)),
          )
        else
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final h in horas)
              Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: brandTeal.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)), child: Text(h, style: const TextStyle(color: brandTeal, fontSize: 10.5, fontWeight: FontWeight.w700))),
          ]),
        if (ejercicios.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final horaKey in horasOrdenadas) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 6, top: 2),
              child: Text(
                horaKey == '__sin_hora__'
                    ? 'Sin hora (debes reasignar)'
                    : 'Franja ${_etiquetaHora(horaKey)} · '
                        '${grupos[horaKey]!.fold<int>(0, (m, e) => e.duracionMinutos > m ? e.duracionMinutos : m)} min',
                style: TextStyle(
                  color: horaKey == '__sin_hora__'
                      ? const Color(0xFFB42323)
                      : brandBlue,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final item in grupos[horaKey]!)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.fromLTRB(12, 7, 4, 7),
                decoration: BoxDecoration(color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF4F8FB), borderRadius: BorderRadius.circular(11)),
                child: Row(children: [
                  const Icon(Icons.fitness_center_rounded, size: 15, color: brandBlue),
                  const SizedBox(width: 8),
                  Expanded(child: Text(item.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: textPrimary, fontSize: 12.5, fontWeight: FontWeight.w600))),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: brandBlue.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)), child: Text('x${item.cantidad}', style: const TextStyle(color: brandBlue, fontSize: 10.5, fontWeight: FontWeight.w800))),
                  IconButton(tooltip: 'Editar', visualDensity: VisualDensity.compact, onPressed: () => _editar(dia, item), icon: const Icon(Icons.edit_rounded, size: 17)),
                  IconButton(tooltip: 'Quitar', visualDensity: VisualDensity.compact, onPressed: () => _quitarEjercicio(dia, item), icon: const Icon(Icons.close_rounded, size: 17), color: const Color(0xFFCF3A3A)),
                ]),
              ),
          ],
        ],
      ]),
    );
  }
}

class _Rango { final int inicio; final int fin; final String hora; const _Rango(this.inicio, this.fin, this.hora); }

class _EjercicioCatalogo {
  final int id;
  final String nombre;
  final int duracion;
  const _EjercicioCatalogo({required this.id, required this.nombre, required this.duracion});
}

class _SeleccionEjercicio {
  final int ejercicioId;
  final String nombre;
  final int cantidad;
  final String? hora;
  final int duracionMinutos;
  final int? recordatorioGlobalId;
  const _SeleccionEjercicio({required this.ejercicioId, required this.nombre, required this.cantidad, required this.hora, required this.duracionMinutos, required this.recordatorioGlobalId});
}

class _EjercicioPlanDialog extends StatefulWidget {
  final String titulo;
  final List<_EjercicioCatalogo> catalogo;
  final List<RecordatorioGlobal> opcionesHora;
  final int? ejercicioFijo;
  final int cantidadInicial;
  final String? horaInicial;
  final int duracionInicial;

  const _EjercicioPlanDialog({required this.titulo, required this.catalogo, required this.opcionesHora, this.ejercicioFijo, this.cantidadInicial = 5, this.horaInicial, this.duracionInicial = 60});

  @override
  State<_EjercicioPlanDialog> createState() => _EjercicioPlanDialogState();
}

class _EjercicioPlanDialogState extends State<_EjercicioPlanDialog> {
  final TextEditingController _cantidadController = TextEditingController();
  final TextEditingController _duracionController = TextEditingController();
  int? _seleccion;
  String? _hora;

  @override
  void initState() {
    super.initState();
    _seleccion = widget.ejercicioFijo ?? (widget.catalogo.isEmpty ? null : widget.catalogo.first.id);
    _cantidadController.text = widget.cantidadInicial.toString();
    _duracionController.text = widget.duracionInicial.toString();
    _hora = widget.horaInicial ?? (widget.opcionesHora.isNotEmpty ? widget.opcionesHora.first.hora : null);
  }

  @override
  void dispose() { _cantidadController.dispose(); _duracionController.dispose(); super.dispose(); }

  _EjercicioCatalogo? get _ejercicioSeleccionado {
    for (final item in widget.catalogo) { if (item.id == _seleccion) return item; }
    return null;
  }

  String _etiquetaHora(String hora) {
    final partes = hora.split(':');
    if (partes.length < 2) return hora;
    final h = int.tryParse(partes[0]) ?? 0;
    final m = int.tryParse(partes[1]) ?? 0;
    final sufijo = h >= 12 ? 'p. m.' : 'a. m.';
    final hora12 = h % 12 == 0 ? 12 : h % 12;
    return '$hora12:${m.toString().padLeft(2, '0')} $sufijo';
  }

  @override
  Widget build(BuildContext context) {
    final fijo = widget.ejercicioFijo != null;
    return AlertDialog(
      title: Text(widget.titulo),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (widget.catalogo.isEmpty)
            const Text('No hay ejercicios en el catálogo. Crea uno desde Ejercicios.')
          else
            DropdownButtonFormField<int>(
              value: _seleccion,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Ejercicio', border: OutlineInputBorder()),
              items: widget.catalogo.map((item) => DropdownMenuItem<int>(value: item.id, child: Text(item.nombre, maxLines: 1, overflow: TextOverflow.ellipsis))).toList(),
              onChanged: fijo ? null : (valor) => setState(() => _seleccion = valor),
            ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            value: _hora,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Hora (recordatorio)', border: OutlineInputBorder()),
            items: widget.opcionesHora.map((r) => DropdownMenuItem<String>(value: r.hora, child: Text(_etiquetaHora(r.hora)))).toList(),
            onChanged: (v) => setState(() => _hora = v),
          ),
          const SizedBox(height: 14),
          TextField(controller: _cantidadController, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: const InputDecoration(labelText: 'Cantidad (repeticiones)', helperText: 'Entre 1 y 1000', border: OutlineInputBorder())),
          const SizedBox(height: 14),
          TextField(controller: _duracionController, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: const InputDecoration(labelText: 'Duración de la franja (min)', helperText: 'Por defecto 60. Entre 5 y 480.', border: OutlineInputBorder())),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        ElevatedButton(
          onPressed: _ejercicioSeleccionado == null || _hora == null ? null : () {
            final cantidad = int.tryParse(_cantidadController.text.trim());
            final duracion = int.tryParse(_duracionController.text.trim()) ?? 60;
            if (cantidad == null || cantidad < 1 || cantidad > 1000) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La cantidad debe estar entre 1 y 1000.')));
              return;
            }
            if (duracion < 5 || duracion > 480) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La duración debe estar entre 5 y 480 minutos.')));
              return;
            }
            final rec = widget.opcionesHora.where((r) => r.hora == _hora).toList();
            Navigator.pop(context, _SeleccionEjercicio(
              ejercicioId: _ejercicioSeleccionado!.id,
              nombre: _ejercicioSeleccionado!.nombre,
              cantidad: cantidad,
              hora: _hora,
              duracionMinutos: duracion,
              recordatorioGlobalId: rec.isEmpty ? null : rec.first.id,
            ));
          },
          child: const Text('Aceptar'),
        ),
      ],
    );
  }
}
