import os
import re
import smtplib
import sys
from datetime import date, datetime
from email.message import EmailMessage
from zoneinfo import ZoneInfo

import psycopg

# Esquema PostgreSQL objetivo. El backend y este script deben apuntar al mismo
# esquema (ergovida_db = datos reales; public queda como respaldo).
DB_SCHEMA = (os.getenv("DB_SCHEMA") or "").strip() or "ergovida_db"
if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", DB_SCHEMA):
    raise ValueError("DB_SCHEMA no es un identificador SQL valido")

VENTANA_MINUTOS = int(os.getenv("VENTANA_MINUTOS", "20"))
ZONA = ZoneInfo(os.getenv("TZ_RECORDATORIOS", "America/Bogota"))
SMTP_HOST = os.getenv("MAIL_HOST", "smtp.gmail.com")
SMTP_PORT = int(os.getenv("MAIL_PORT", "587"))
REMITENTE = (os.getenv("MAIL_USERNAME") or "").strip()
PASSWORD = (os.getenv("MAIL_PASSWORD") or "").strip()


class Correo:
    def __init__(self):
        self.smtp = None

    def conectar(self):
        if self.smtp is None:
            self.smtp = smtplib.SMTP(SMTP_HOST, SMTP_PORT, timeout=25)
            self.smtp.starttls()
            self.smtp.login(REMITENTE, PASSWORD)

    def enviar(self, destinatario, asunto, cuerpo):
        self.conectar()
        mensaje = EmailMessage()
        mensaje["From"] = REMITENTE
        mensaje["To"] = destinatario
        mensaje["Subject"] = asunto
        mensaje.set_content(cuerpo)
        try:
            self.smtp.send_message(mensaje)
        except Exception:
            self.cerrar()
            raise

    def cerrar(self):
        if self.smtp is not None:
            try:
                self.smtp.quit()
            except Exception:
                pass
            self.smtp = None


def parsear_jdbc(url):
    """Acepta jdbc:postgresql://, postgresql:// y postgres://."""
    limpio = (url or "").strip()
    if not limpio:
        raise ValueError("DB_URL no esta definido")
    limpio = re.sub(r"^jdbc:", "", limpio, flags=re.IGNORECASE)
    coincidencia = re.match(
        r"^postgres(?:ql)?://([^:/?]+)(?::(\d+))?/([^?]+)(?:\?(.*))?$",
        limpio,
        re.IGNORECASE,
    )
    if not coincidencia:
        raise ValueError(
            "DB_URL no tiene el formato jdbc:postgresql://host:puerto/base"
        )
    host = coincidencia.group(1)
    puerto = int(coincidencia.group(2) or 5432)
    base = coincidencia.group(3)
    query = coincidencia.group(4) or ""
    sslmode = "require"
    for parte in query.split("&"):
        if parte.lower().startswith("sslmode="):
            sslmode = parte.split("=", 1)[1]
    return host, puerto, base, sslmode


def conectar_db():
    host, puerto, base, sslmode = parsear_jdbc(os.getenv("DB_URL"))
    # search_path fija el esquema por defecto de la sesión. No incluimos public
    # para evitar leer/escribir el esquema de respaldo por accidente.
    options = f"-c search_path={DB_SCHEMA}"
    return psycopg.connect(
        host=host,
        port=puerto,
        user=os.getenv("DB_USER"),
        password=os.getenv("DB_PASSWORD"),
        dbname=base,
        connect_timeout=20,
        sslmode=sslmode,
        options=options,
        autocommit=False,
    )


def hora_a_minutos(valor):
    if valor is None:
        return None
    texto = str(valor)
    partes = texto.split(":")
    if len(partes) < 2:
        return None
    try:
        return int(partes[0]) * 60 + int(partes[1])
    except ValueError:
        return None


def dentro_de_ventana(hora, ahora_minutos):
    if hora is None:
        return False
    diferencia = ahora_minutos - hora
    return 0 <= diferencia <= VENTANA_MINUTOS


def aplica_hoy(dias_semana, hoy):
    if not dias_semana or not str(dias_semana).strip():
        return True
    dias = set()
    for parte in str(dias_semana).split(","):
        try:
            dias.add(int(parte.strip()))
        except ValueError:
            continue
    return not dias or hoy.isoweekday() in dias


def registrar_historial(
    cursor,
    tipo,
    recordatorio_id,
    horario_id,
    usuario_id,
    exito,
    error,
    hoy,
    ahora,
):
    cursor.execute(
        f"""
        INSERT INTO {DB_SCHEMA}.recordatorios_envios_historial
            (tipo_recordatorio, recordatorio_id, horario_id, usuario_id,
             canal, exito, error, fecha, fecha_hora)
        VALUES (%s, %s, %s, %s, 'EMAIL', %s, %s, %s, %s)
        """,
        (
            tipo,
            recordatorio_id,
            horario_id,
            usuario_id,
            exito,
            error,
            hoy,
            ahora,
        ),
    )


def correo_personal_ya_enviado(cursor, horario_id, usuario_id, hoy):
    cursor.execute(
        f"""
        SELECT 1
        FROM {DB_SCHEMA}.recordatorios_envios_historial
        WHERE tipo_recordatorio = 'PERSONAL'
          AND horario_id = %s
          AND usuario_id = %s
          AND canal = 'EMAIL'
          AND exito IS TRUE
          AND fecha = %s
        LIMIT 1
        """,
        (horario_id, usuario_id, hoy),
    )
    return cursor.fetchone() is not None


def global_ya_enviado(cursor, recordatorio_id, usuario_id, hoy):
    cursor.execute(
        f"""
        SELECT 1
        FROM {DB_SCHEMA}.recordatorios_globales_envios
        WHERE recordatorio_id = %s AND usuario_id = %s AND fecha = %s
        LIMIT 1
        """,
        (recordatorio_id, usuario_id, hoy),
    )
    return cursor.fetchone() is not None


def enviar_personales(conexion, correo, hoy, ahora, ahora_minutos):
    cursor = conexion.cursor()
    cursor.execute(
        f"""
        SELECT h.id, h.usuario_id, to_char(h.hora, 'HH24:MI'),
               u.nombre, u.correo
        FROM {DB_SCHEMA}.horarios h
        JOIN {DB_SCHEMA}.usuarios u ON u.id = h.usuario_id
        WHERE h.hora IS NOT NULL
          AND (h.ultimo_envio IS NULL OR h.ultimo_envio <> %s)
          AND (u.activo IS NULL OR u.activo IS TRUE)
          AND (u.recordatorios IS NULL OR u.recordatorios IS TRUE)
          AND (u.recordatorios_correo IS NULL OR u.recordatorios_correo IS TRUE)
          AND u.correo IS NOT NULL AND u.correo <> ''
        """,
        (hoy,),
    )
    horarios = cursor.fetchall()
    enviados = 0
    fallos = 0
    detalles = []

    for horario_id, usuario_id, hora, nombre, destinatario in horarios:
        if not dentro_de_ventana(hora_a_minutos(hora), ahora_minutos):
            continue

        if correo_personal_ya_enviado(cursor, horario_id, usuario_id, hoy):
            cursor.execute(
                f"UPDATE {DB_SCHEMA}.horarios SET ultimo_envio = %s WHERE id = %s",
                (hoy, horario_id),
            )
            conexion.commit()
            continue

        saludo = "¡Hola!" if not nombre or not nombre.strip() else f"¡Hola, {nombre.strip()}!"
        cuerpo = (
            f"{saludo}\n\n"
            f"Este es tu recordatorio diario de las {hora}.\n\n"
            "Es momento de tu pausa activa: levántate, estira el cuerpo "
            "y descansa la vista unos minutos.\n"
            "Puedes abrir ErgoVida y realizar uno de tus ejercicios guiados.\n\n"
            "Equipo ErgoVida"
        )

        try:
            correo.enviar(
                destinatario.strip(),
                "ErgoVida - Tu recordatorio diario de pausa activa",
                cuerpo,
            )
            registrar_historial(
                cursor, "PERSONAL", None, horario_id, usuario_id, True, None, hoy, ahora
            )
            cursor.execute(
                f"UPDATE {DB_SCHEMA}.horarios SET ultimo_envio = %s WHERE id = %s",
                (hoy, horario_id),
            )
            conexion.commit()
            enviados += 1
        except Exception as error:
            conexion.rollback()
            try:
                registrar_historial(
                    cursor,
                    "PERSONAL",
                    None,
                    horario_id,
                    usuario_id,
                    False,
                    str(error)[:500],
                    hoy,
                    ahora,
                )
                conexion.commit()
            except Exception:
                conexion.rollback()
            fallos += 1
            detalles.append(f"Correo a {destinatario}: {error}")

    cursor.close()
    return enviados, fallos, detalles


def enviar_globales(conexion, correo, hoy, ahora, ahora_minutos):
    cursor = conexion.cursor()
    cursor.execute(
        f"""
        SELECT id, to_char(hora, 'HH24:MI'), dias_semana, mensaje
        FROM {DB_SCHEMA}.recordatorios_globales
        WHERE activo IS TRUE AND hora IS NOT NULL
        """
    )
    recordatorios = cursor.fetchall()
    if not recordatorios:
        cursor.close()
        return 0, 0, []

    cursor.execute(
        f"""
        SELECT id, nombre, correo
        FROM {DB_SCHEMA}.usuarios
        WHERE (activo IS NULL OR activo IS TRUE)
          AND (recordatorios IS NULL OR recordatorios IS TRUE)
          AND (recordatorios_correo IS NULL OR recordatorios_correo IS TRUE)
          AND correo IS NOT NULL AND correo <> ''
        """
    )
    usuarios = cursor.fetchall()
    enviados = 0
    fallos = 0
    detalles = []

    for recordatorio_id, hora, dias_semana, mensaje in recordatorios:
        if not aplica_hoy(dias_semana, hoy):
            continue
        if not dentro_de_ventana(hora_a_minutos(hora), ahora_minutos):
            continue

        for usuario_id, nombre, destinatario in usuarios:
            if global_ya_enviado(cursor, recordatorio_id, usuario_id, hoy):
                continue

            saludo = "¡Hola!" if not nombre or not nombre.strip() else f"¡Hola, {nombre.strip()}!"
            cuerpo = (
                f"{saludo}\n\n"
                f"Tienes un recordatorio de ErgoVida para las {hora}:\n\n"
                f"{mensaje or 'Es momento de tu pausa activa.'}\n\n"
                "Recuerda realizar tu pausa activa y cuidar tu bienestar laboral.\n\n"
                "Equipo ErgoVida"
            )

            try:
                correo.enviar(
                    destinatario.strip(),
                    "ErgoVida - Recordatorio de bienestar",
                    cuerpo,
                )
                cursor.execute(
                    f"""
                    INSERT INTO {DB_SCHEMA}.recordatorios_globales_envios
                        (recordatorio_id, usuario_id, fecha)
                    VALUES (%s, %s, %s)
                    ON CONFLICT DO NOTHING
                    """,
                    (recordatorio_id, usuario_id, hoy),
                )
                registrar_historial(
                    cursor,
                    "GLOBAL",
                    recordatorio_id,
                    None,
                    usuario_id,
                    True,
                    None,
                    hoy,
                    ahora,
                )
                conexion.commit()
                enviados += 1
            except Exception as error:
                conexion.rollback()
                try:
                    registrar_historial(
                        cursor,
                        "GLOBAL",
                        recordatorio_id,
                        None,
                        usuario_id,
                        False,
                        str(error)[:500],
                        hoy,
                        ahora,
                    )
                    conexion.commit()
                except Exception:
                    conexion.rollback()
                fallos += 1
                detalles.append(f"Correo a {destinatario}: {error}")

    cursor.close()
    return enviados, fallos, detalles


def notificar_fallos(conexion, correo, fallos, detalles, hoy, ahora):
    if fallos <= 0:
        return
    cursor = conexion.cursor()
    try:
        cursor.execute(
            f"SELECT correo FROM {DB_SCHEMA}.correos_administradores WHERE activo IS TRUE"
        )
        destinatarios = [fila[0] for fila in cursor.fetchall() if fila[0]]
    except Exception:
        destinatarios = []
    finally:
        cursor.close()

    if not destinatarios:
        return

    resumen = "\n".join(detalles[:10])
    cuerpo = (
        "El envio automatico de recordatorios de ErgoVida reporto fallos.\n\n"
        f"Fecha y hora: {ahora:%d/%m/%Y %H:%M}\n"
        f"Envios fallidos: {fallos}\n"
        f"Detalle:\n{resumen}\n\n"
        "Equipo ErgoVida"
    )
    for destinatario in destinatarios:
        try:
            correo.enviar(
                destinatario.strip(),
                "ErgoVida - ALERTA: fallo al enviar recordatorios",
                cuerpo,
            )
        except Exception as error:
            print(f"No se pudo notificar a {destinatario}: {error}")


def main():
    if not REMITENTE or not PASSWORD:
        print("Faltan MAIL_USERNAME o MAIL_PASSWORD.")
        return 1

    ahora = datetime.now(ZONA)
    hoy = ahora.date()
    ahora_minutos = ahora.hour * 60 + ahora.minute
    ahora_db = ahora.replace(tzinfo=None)

    conexion = conectar_db()
    correo = Correo()
    try:
        personales, fallos_personales, detalles_personales = enviar_personales(
            conexion, correo, hoy, ahora_db, ahora_minutos
        )
        globales, fallos_globales, detalles_globales = enviar_globales(
            conexion, correo, hoy, ahora_db, ahora_minutos
        )
        fallos = fallos_personales + fallos_globales
        detalles = detalles_personales + detalles_globales
        notificar_fallos(conexion, correo, fallos, detalles, hoy, ahora_db)
        print(
            f"Recordatorios personales enviados: {personales}. "
            f"Globales enviados: {globales}. Fallos: {fallos}."
        )
        for detalle in detalles:
            print(detalle)
        return 0
    finally:
        correo.cerrar()
        conexion.close()


if __name__ == "__main__":
    sys.exit(main())
