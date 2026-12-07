# Laboratorio S15-S16

Aplicación Flutter para gestionar alumnos mediante una API REST. La API guarda los datos en SQLite y la aplicación usa solicitudes HTTP para listar, registrar, editar y eliminar.

## Iniciar la API

Instala Node.js 22.13 o superior y ejecuta desde la carpeta del proyecto:

```powershell
node api/server.js
```

Mantén el servidor en ejecución durante la demostración. La base `api/alumnos.sqlite` se crea automáticamente en el primer inicio y se conserva entre reinicios.

## Ejecutar en el emulador Android

Con el emulador encendido, ejecuta:

```powershell
flutter pub get
flutter run
```

La dirección predeterminada de la API es `http://10.0.2.2:3000`, que permite al emulador Android acceder al servidor de la computadora. Para otro dispositivo o una API alojada en otro servidor, especifica una dirección accesible mediante `flutter run --dart-define=API_URL=http://DIRECCION:3000`. El dispositivo físico y la computadora deben tener conectividad entre sí.

El inicio de sesión de demostración usa `rony@gmail.com` y la contraseña `123`.

## Rutas HTTP

| Método | Ruta | Operación |
| --- | --- | --- |
| GET | `/alumnos` | Listar |
| POST | `/alumnos` | Registrar |
| PUT | `/alumnos/:id` | Actualizar |
| DELETE | `/alumnos/:id` | Eliminar |

La base del servidor es independiente de la base local utilizada en S13-S14. Los datos anteriores permanecen en el dispositivo.
