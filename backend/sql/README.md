# Scripts SQL de ErgoVida

Los scripts de esta carpeta están en **PostgreSQL** y se ejecutan en el
**SQL Editor de Supabase**. Los originales de MySQL quedaron archivados en
`backend/sql/mysql/` solo como referencia para la migración de Aiven.

> **Esquema oficial: `ergovida_db`.** El backend, el script de recordatorios y
> el workflow de GitHub trabajan contra `ergovida_db`. Para crear o completar el
> esquema oficial usa, en este orden:
>
> 1. `docs/supabase/ergovida_db_completar.sql`
> 2. `docs/supabase/plan_semanal_ergovida_db.sql`
> 3. `docs/supabase/ergovida_db_auditoria.sql` (solo lectura)
>
> Los scripts de las secciones siguientes crean el mismo modelo en `public` y
> quedan **solo como respaldo/referencia histórica**. No los ejecutes contra
> `ergovida_db`. `backend/sql/ergovida_db_complementos.sql` es una primera
> versión de ese complemento: usa `docs/supabase/ergovida_db_completar.sql`.

## Respaldo en `public`

| # | Script | Qué crea |
| --- | --- | --- |
| 1 | `00_base_ergovida.sql` | `usuarios`, `ejercicios`, `rutinas`, `detalle_rutina`, `horarios`, `pausas_realizadas`, `estadisticas`, `codigos_verificacion`, `system_logs` |
| 2 | `recordatorios_globales.sql` | `recordatorios_globales`, `recordatorios_globales_envios` |
| 3 | `alertas_soporte_push.sql` | `correos_administradores`, `solicitudes_ayuda`, `dispositivos_push`, `alertas_error`, `recordatorios_envios_historial` y columnas de recordatorios |
| 4 | `canal_recordatorios_globales.sql` | Columna `canal` en `recordatorios_globales` |
| 5 | `tipo_actividad_migracion.sql` | Columna `tipo` en `pausas_realizadas` y su relleno |
| 6 | `docs/supabase/plan_semanal.sql` | `planes_semanales`, `plan_ejercicios`, RLS del planificador |

Todos son idempotentes (`create table if not exists`,
`add column if not exists`). No borran ni modifican datos existentes.

### Por qué este orden

1. El plan semanal necesita `usuarios` y `ejercicios`.
2. `canal_recordatorios_globales.sql` necesita que exista
   `recordatorios_globales`.
3. `tipo_actividad_migracion.sql` necesita que exista `pausas_realizadas`.
4. `alertas_soporte_push.sql` agrega `ultimo_envio` y
   `recordatorios_correo` si la tabla base aún no las tiene.

Si vas a migrar datos con `pgloader` y la opción `truncate`, ejecuta el script
del plan semanal **después** de la migración para evitar que `TRUNCATE
ejercicios` choque con la llave foránea de `plan_ejercicios`.

## Tablas base que faltaban

Antes de estos scripts, el repositorio solo tenía el SQL del planificador.
Faltaban por crear:

- `usuarios`
- `ejercicios`
- `rutinas`
- `detalle_rutina`
- `horarios`
- `pausas_realizadas`
- `estadisticas`
- `codigos_verificacion`
- `system_logs`

Las demás tablas ya estaban cubiertas por los scripts de recordatorios,
alertas y plan semanal.

## Migración de datos desde Aiven

Ver `docs/supabase/MIGRACION_AIVEN.md`. Incluye:

- Inventario y conteos de control.
- Exportación desde MySQL/Aiven.
- Carga a Supabase con `pgloader` o con CSV + `psql`.
- Reajuste de secuencias de los `id`.
- Validaciones de duplicados y huérfanos.

## Nota sobre MySQL

`backend/sql/mysql/` contiene los scripts originales de MySQL. No los ejecutes
en Supabase. Solo sirven para:

- Revisar cómo estaba definido el esquema en Aiven.
- Completar columnas faltantes en Aiven antes de exportar (`tipo`, `canal`,
  `ultimo_envio`, `recordatorios_correo`).
