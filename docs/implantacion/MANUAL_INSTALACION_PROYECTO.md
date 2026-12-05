# Manual de Instalación y Despliegue - ErgoVida

## 1. Descripción del Proyecto
Este documento describe el proceso de despliegue del sistema **ErgoVida**, una aplicación de escritorio para pausas activas inteligentes, compuesta por un Frontend en Flutter, un Backend en Spring Boot y una Base de Datos PostgreSQL (Supabase).

## 2. Arquitectura del Sistema
- **Frontend:** Flutter (Dart) para Windows (ejecutable `.exe`).
- **Backend:** Spring Boot (Java 17) expuesto en el puerto `8080`.
- **Base de Datos:** PostgreSQL en Supabase (no requiere servidor local).
- **Servicio de Correos:** Gmail SMTP (para verificación de correos).

## 3. Prerrequisitos de Software
Antes de iniciar, asegúrese de tener instalado:
* **Flutter SDK** (v3.0 o superior)
* **Java JDK 17**
* **Maven** (incluido en el proyecto con `mvnw`)
* **PostgreSQL/Supabase** (proyecto en la nube; no se instala MySQL local)
* **Visual Studio 2022 Community** (Obligatorio). Descárguelo de [https://visualstudio.microsoft.com/es/downloads/](https://visualstudio.microsoft.com/es/downloads/).
  - ** Importante:** Durante la instalación, asegúrese de seleccionar la carga de trabajo **"Desarrollo para el escritorio con C++"** (Desktop development with C++). Sin esto, Flutter no podrá compilar la app para Windows.
* **Visual Studio Code** (Recomendado) con la extensión de Flutter y Dart.
* **Git**
* Sistema Operativo: Windows 10 / 11

## 4. Pasos de Instalación

### Paso 1: Clonar el repositorio
```bash
git clone https://github.com/aprendizena8-ui/proyecto_ergovida.git
cd proyecto_ergovida
```

### Paso 2: Configuración de la Base de Datos
1. Crea un proyecto en <https://supabase.com> y abre el **SQL Editor**.
2. Ejecuta completos los scripts del esquema oficial `ergovida_db` en este
   orden:

   ```text
   docs/supabase/ergovida_db_completar.sql
   docs/supabase/plan_semanal_ergovida_db.sql
   docs/supabase/ergovida_db_auditoria.sql
   ```

   Los scripts de `backend/sql/` crean el mismo modelo en `public` y quedan
   solo como respaldo/referencia. No los ejecutes si `ergovida_db` ya tiene los
   datos reales.

3. El detalle y la migración de datos desde Aiven están en
   `backend/sql/README.md` y `docs/supabase/MIGRACION_AIVEN.md`.

Las tablas se crean con los scripts SQL; el backend usa
`spring.jpa.hibernate.ddl-auto=none` y no las genera automáticamente.

### Paso 3: Configuración del Backend
1. Vaya a la carpeta `backend/src/main/resources/`.
2. Verifique que el archivo `application.properties` tenga los datos correctos de conexión:

   ```properties
   spring.datasource.url=${DB_URL}
   spring.datasource.username=${DB_USER}
   spring.datasource.password=${DB_PASSWORD}
   ```

   Define esas variables en el entorno (por ejemplo en `backend/.env`):

   ```ini
   DB_URL=jdbc:postgresql://HOST:6543/postgres?sslmode=require
   DB_USER=postgres.PROYECTO
   DB_PASSWORD=********
   DB_SCHEMA=ergovida_db
   ```

   No escribas credenciales en el código ni en Flutter.

3. Verifique la configuración de correo (necesaria para verificación).
   Las credenciales se leen de variables de entorno:

   ```properties
   spring.mail.username=${MAIL_USERNAME}
   spring.mail.password=${MAIL_PASSWORD}
   ```

### Paso 4: Ejecutar el Backend
Desde la carpeta `backend`, ejecute:

```bash
.\mvnw spring-boot:run
```

El servidor estará disponible en `http://localhost:8080`.

### Paso 5: Ejecutar el Frontend (Flutter)
Desde la carpeta raíz del proyecto, ejecute:

```bash
flutter pub get
flutter run -d windows
```

## 5. Verificación de Despliegue (Smoke Tests)

1. **Verificar estado del backend:**
   Abra en el navegador o Postman:

   ```text
   GET http://localhost:8080/api/health
   ```

   (Debe devolver `200 OK` con `{"status":"UP"}`)

2. **Verificar conexión con la base de datos:**
   El backend deberá conectarse sin errores (ver logs `HikariPool-1 - Start completed`).

3. **Probar el flujo de usuario:**
   * Registrarse con un correo real.
   * Recibir el código de verificación en el correo.
   * Iniciar sesión exitosamente.

## 6. Comandos de Operación Diaria

* **Reiniciar Backend:** `Ctrl + C` y volver a ejecutar `.\mvnw spring-boot:run`
* **Detener Backend:** `Ctrl + C`
* **Compilar app Flutter (release):** `flutter build windows --release`
* **Ubicación del .exe generado:** `build\windows\x64\runner\Release\`