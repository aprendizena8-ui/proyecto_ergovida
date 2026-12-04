import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/plan_semanal_model.dart';
import '../../data/services/ejercicio_service.dart';
import '../../data/services/plan_semanal_service.dart';
import '../../main.dart';
import '../../widgets/design_system.dart';

/// Planificador semanal del Líder SST.
///
/// Permite asignar ejercicios y cantidades a cada día (lunes a domingo), en
/// modo fijo o semanal, y guardar una versión nueva sin alterar el historial.
class WeeklyPlannerPage extends StatefulWidget {
  final bool embedded;

  const WeeklyPlannerPage({super.key, this.embedded = false});

  @override
  State<WeeklyPlannerPage> createState() => _WeeklyPlannerPageState();
}

class _WeeklyPlannerPageState extends State<WeeklyPlannerPage> {
  static const _dias = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];
  static const _diasCortos = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

  final PlanSemanalService _planService = PlanSemanalService();
  final EjercicioService _ejercicioService = EjercicioService();
  final Map<int, List<EjercicioPlanSemanal>> _asignaciones = {
    for (var dia = 1; dia <= 7; dia++) dia: <EjercicioPlanSemanal>[],
  };

  List<_EjercicioCatalogo> _catalogo = const [];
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
    if (mounted) {
      setState(() {
        _cargando = true;
        _error = null;
      });
    }

    final fechaEditor = _modo == 'SEMANAL' ? _semana : null;
    final resultados = await Future.wait([
      _ejercicioService.obtenerEjercicios(),
      _planService.obtenerPlanParaEditar(fecha: fechaEditor),
    ]);

    final catalogo = <_EjercicioCatalogo>[];
    for (final item in (resultados[0] as List<dynamic>).whereType<Map>()) {
      final id = _asInt(item['id']);
      final nombre = item['nombre']?.toString().trim() ?? '';
      if (id > 0 && nombre.isNotEmpty) {
        catalogo.add(_EjercicioCatalogo(
          id: id,
          nombre: nombre,
          duracion: _asInt(item['duracion']),
        ));
      }
    }

    final plan = resultados[1] as PlanSemanalEditor;
    final mapa = <int, List<EjercicioPlanSemanal>>{
      for (var dia = 1; dia <= 7; dia++) dia: <EjercicioPlanSemanal>[],
    };
    for (final dia in plan.dias) {
      if (dia.diaSemana < 1 || dia.diaSemana > 7) continue;
      mapa[dia.diaSemana] = List.of(dia.ejercicios);
    }

    if (!mounted) return;
    setState(() {
      _catalogo = catalogo;
      _asignaciones
        ..clear()
        ..addAll(mapa);
      if (inicial && plan.modo != null) {
        _modo = plan.modo!;
      }
      if (inicial && plan.semanaInicio != null) {
        final fecha = DateTime.tryParse(plan.semanaInicio!);
        if (fecha != null) _semana = _lunesDe(fecha);
      }
      _error = _planService.ultimoError;
      _cargando = false;
    });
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

  String get _etiquetaSemana {
    final fin = _semana.add(const Duration(days: 6));
    const meses = [
      'enero',
      'febrero',
      'marzo',
      'abril',
      'mayo',
      'junio',
      'julio',
      'agosto',
      'septiembre',
      'octubre',
      'noviembre',
      'diciembre',
    ];
    final mismoMes = _semana.month == fin.month;
    if (mismoMes) {
      return '${_semana.day} al ${fin.day} de ${meses[_semana.month - 1]}';
    }
    return '${_semana.day} de ${meses[_semana.month - 1]} al '
        '${fin.day} de ${meses[fin.month - 1]}';
  }

  bool get _semanaActual =>
      _lunesDe(DateTime.now()).difference(_semana).inDays.abs() < 1;

  Future<void> _agregarEjercicio(int dia) async {
    if (_catalogo.isEmpty) {
      _mensaje('No hay ejercicios disponibles para asignar.', ok: false);
      return;
    }
    final resultado = await showDialog<_SeleccionEjercicio>(
      context: context,
      builder: (_) => _EjercicioPlanDialog(
        titulo: 'Agregar a ${_dias[dia - 1]}',
        catalogo: _catalogo,
      ),
    );
    if (resultado == null) return;

    final lista = _asignaciones[dia]!;
    final indice = lista.indexWhere(
      (item) => item.ejercicioId == resultado.ejercicioId,
    );
    setState(() {
      if (indice >= 0) {
        lista[indice] = EjercicioPlanSemanal(
          ejercicioId: resultado.ejercicioId,
          nombre: resultado.nombre,
          cantidad: resultado.cantidad,
          orden: lista[indice].orden,
        );
      } else {
        lista.add(EjercicioPlanSemanal(
          ejercicioId: resultado.ejercicioId,
          nombre: resultado.nombre,
          cantidad: resultado.cantidad,
          orden: lista.length,
        ));
      }
    });
  }

  Future<void> _editarCantidad(int dia, EjercicioPlanSemanal item) async {
    final resultado = await showDialog<_SeleccionEjercicio>(
      context: context,
      builder: (_) => _EjercicioPlanDialog(
        titulo: 'Editar ${item.nombre}',
        catalogo: _catalogo,
        ejercicioFijo: item.ejercicioId,
        cantidadInicial: item.cantidad,
      ),
    );
    if (resultado == null) return;

    final lista = _asignaciones[dia]!;
    final indice = lista.indexWhere(
      (elemento) => elemento.ejercicioId == item.ejercicioId,
    );
    if (indice < 0) return;
    setState(() {
      lista[indice] = EjercicioPlanSemanal(
        ejercicioId: item.ejercicioId,
        nombre: item.nombre,
        cantidad: resultado.cantidad,
        orden: item.orden,
      );
    });
  }

  void _quitarEjercicio(int dia, EjercicioPlanSemanal item) {
    setState(() {
      _asignaciones[dia]?.removeWhere(
        (elemento) => elemento.ejercicioId == item.ejercicioId,
      );
    });
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    setState(() => _guardando = true);

    final guardado = await _planService.guardarPlan(
      modo: _modo,
      semanaInicio: _modo == 'SEMANAL' ? _semana : null,
      dias: _asignaciones,
    );

    if (!mounted) return;
    if (guardado == null) {
      setState(() => _guardando = false);
      _mensaje(
        _planService.ultimoError ?? 'No se pudo guardar el plan.',
        ok: false,
      );
      return;
    }

    final mapa = <int, List<EjercicioPlanSemanal>>{
      for (var dia = 1; dia <= 7; dia++) dia: <EjercicioPlanSemanal>[],
    };
    for (final dia in guardado.dias) {
      if (dia.diaSemana >= 1 && dia.diaSemana <= 7) {
        mapa[dia.diaSemana] = List.of(dia.ejercicios);
      }
    }

    setState(() {
      _asignaciones
        ..clear()
        ..addAll(mapa);
      _modo = guardado.modo ?? _modo;
      if (guardado.semanaInicio != null) {
        final fecha = DateTime.tryParse(guardado.semanaInicio!);
        if (fecha != null) _semana = _lunesDe(fecha);
      }
      _guardando = false;
      _error = null;
    });
    _mensaje('Plan semanal guardado. Aplica desde ahora en adelante.');
  }

  void _mensaje(String texto, {bool ok = true}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: ok ? const Color(0xFF15803D) : const Color(0xFFCF3A3A),
        behavior: SnackBarBehavior.floating,
        content: Text(texto),
      ),
    );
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

    if (widget.embedded) {
      return contenido;
    }

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF0B1424) : const Color(0xFFEAF3F8),
      appBar: AppBar(
        title: const Text(
          'Plan semanal',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: Colors.transparent,
        foregroundColor: textPrimary,
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _cargando ? null : _cargar,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: contenido,
    );
  }

  Widget _contenido(bool isDark, Color textPrimary, Color textSecondary) {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator(color: brandBlue));
    }

    return RefreshIndicator(
      onRefresh: _cargar,
      color: brandBlue,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
        children: [
          Text(
            'Meta diaria para todos',
            style: TextStyle(
              color: textPrimary,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Asigna los ejercicios de cada día. La meta se refleja en la '
            'vista de todos los usuarios y en el cálculo Completo / No completo.',
            style: TextStyle(color: textSecondary, height: 1.4),
          ),
          const SizedBox(height: 16),
          AppSurface(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Modo de repetición',
                  style: TextStyle(
                    color: textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _modo == 'FIJO'
                      ? 'Se repite todas las semanas hasta que lo cambies.'
                      : 'Aplica a la semana elegida. Si no defines la siguiente, '
                          'se usa el último plan dejado.',
                  style: TextStyle(color: textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Fijo todos los meses'),
                      selected: _modo == 'FIJO',
                      onSelected: (_) => _cambiarModo('FIJO'),
                    ),
                    ChoiceChip(
                      label: const Text('Editable semanalmente'),
                      selected: _modo == 'SEMANAL',
                      onSelected: (_) => _cambiarModo('SEMANAL'),
                    ),
                  ],
                ),
                if (_modo == 'SEMANAL') ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Semana anterior',
                        onPressed: () => _moverSemana(-7),
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              'Semana del $_etiquetaSemana',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              _semanaActual ? 'Semana actual' : 'Semana elegida',
                              style: TextStyle(
                                color: textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Semana siguiente',
                        onPressed: () => _moverSemana(7),
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: Color(0xFFB42323), fontSize: 12),
            ),
          ],
          const SizedBox(height: 18),
          for (var dia = 1; dia <= 7; dia++) ...[
            _diaCard(dia, isDark, textPrimary, textSecondary),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 6),
          FilledButton.icon(
            onPressed: _guardando ? null : _guardar,
            style: FilledButton.styleFrom(
              backgroundColor: brandBlue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: _guardando
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_rounded),
            label: Text(
              _guardando ? 'Guardando...' : 'Guardar plan semanal',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Los cambios aplican desde este momento hacia adelante. '
            'Los días ya registrados no se modifican.',
            textAlign: TextAlign.center,
            style: TextStyle(color: textSecondary, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _diaCard(
    int dia,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
  ) {
    final ejercicios = _asignaciones[dia] ?? const <EjercicioPlanSemanal>[];
    final total = ejercicios.fold<int>(0, (suma, item) => suma + item.cantidad);

    return AppSurface(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: brandBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Text(
                  _diasCortos[dia - 1],
                  style: const TextStyle(
                    color: brandBlue,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _dias[dia - 1],
                      style: TextStyle(
                        color: textPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      ejercicios.isEmpty
                          ? 'Sin asignar · día libre'
                          : '${ejercicios.length} ejercicio(s) · $total repeticiones',
                      style: TextStyle(color: textSecondary, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Agregar ejercicio',
                onPressed: () => _agregarEjercicio(dia),
                icon: const Icon(Icons.add_circle_outline_rounded),
                color: brandBlue,
              ),
            ],
          ),
          if (ejercicios.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final item in ejercicios)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.fromLTRB(12, 7, 4, 7),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : const Color(0xFFF4F8FB),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.fitness_center_rounded,
                        size: 15, color: brandBlue),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.nombre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: brandBlue.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'x${item.cantidad}',
                        style: const TextStyle(
                          color: brandBlue,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Editar cantidad',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _editarCantidad(dia, item),
                      icon: const Icon(Icons.edit_rounded, size: 17),
                    ),
                    IconButton(
                      tooltip: 'Quitar',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _quitarEjercicio(dia, item),
                      icon: const Icon(Icons.close_rounded, size: 17),
                      color: const Color(0xFFCF3A3A),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _EjercicioCatalogo {
  final int id;
  final String nombre;
  final int duracion;

  const _EjercicioCatalogo({
    required this.id,
    required this.nombre,
    required this.duracion,
  });
}

class _SeleccionEjercicio {
  final int ejercicioId;
  final String nombre;
  final int cantidad;

  const _SeleccionEjercicio({
    required this.ejercicioId,
    required this.nombre,
    required this.cantidad,
  });
}

class _EjercicioPlanDialog extends StatefulWidget {
  final String titulo;
  final List<_EjercicioCatalogo> catalogo;
  final int? ejercicioFijo;
  final int cantidadInicial;

  const _EjercicioPlanDialog({
    required this.titulo,
    required this.catalogo,
    this.ejercicioFijo,
    this.cantidadInicial = 5,
  });

  @override
  State<_EjercicioPlanDialog> createState() => _EjercicioPlanDialogState();
}

class _EjercicioPlanDialogState extends State<_EjercicioPlanDialog> {
  final TextEditingController _cantidadController = TextEditingController();
  int? _seleccion;

  @override
  void initState() {
    super.initState();
    _seleccion = widget.ejercicioFijo ??
        (widget.catalogo.isEmpty ? null : widget.catalogo.first.id);
    _cantidadController.text = widget.cantidadInicial.toString();
  }

  @override
  void dispose() {
    _cantidadController.dispose();
    super.dispose();
  }

  _EjercicioCatalogo? get _ejercicioSeleccionado {
    for (final item in widget.catalogo) {
      if (item.id == _seleccion) return item;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final fijo = widget.ejercicioFijo != null;
    return AlertDialog(
      title: Text(widget.titulo),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.catalogo.isEmpty)
              const Text(
                'No hay ejercicios en el catálogo. Crea uno desde Ejercicios.',
              )
            else
              DropdownButtonFormField<int>(
                initialValue: _seleccion,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Ejercicio',
                  border: OutlineInputBorder(),
                ),
                items: widget.catalogo
                    .map(
                      (item) => DropdownMenuItem<int>(
                        value: item.id,
                        child: Text(
                          item.nombre,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: fijo
                    ? null
                    : (valor) => setState(() => _seleccion = valor),
              ),
            const SizedBox(height: 14),
            TextField(
              controller: _cantidadController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Cantidad diaria',
                helperText: 'Entre 1 y 1000 repeticiones',
                border: OutlineInputBorder(),
              ),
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
          onPressed: _ejercicioSeleccionado == null
              ? null
              : () {
                  final cantidad = int.tryParse(_cantidadController.text.trim());
                  if (cantidad == null || cantidad < 1 || cantidad > 1000) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('La cantidad debe estar entre 1 y 1000.'),
                      ),
                    );
                    return;
                  }
                  Navigator.pop(
                    context,
                    _SeleccionEjercicio(
                      ejercicioId: _ejercicioSeleccionado!.id,
                      nombre: _ejercicioSeleccionado!.nombre,
                      cantidad: cantidad,
                    ),
                  );
                },
          child: const Text('Aceptar'),
        ),
      ],
    );
  }
}
