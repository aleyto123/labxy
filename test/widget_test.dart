import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:laboratorio_7_8/main.dart';
import 'package:laboratorio_7_8/api/alumnos_api.dart';

Future<void> tocar(WidgetTester tester, String texto) async {
  final fila = find.widgetWithText(CupertinoListTile, texto);
  final control = fila.evaluate().length == 1 ? fila : find.text(texto);
  await tester.ensureVisible(control);
  await tester.tap(control);
  await tester.pumpAndSettle();
}

Future<void> entrar(WidgetTester tester, Datos datos) async {
  await tester.pumpWidget(MyApp(estado: datos));
  await tester.enterText(
    find.byType(CupertinoTextField).at(0),
    'rony@gmail.com',
  );
  await tester.enterText(find.byType(CupertinoTextField).at(1), '123');
  await tocar(tester, 'LOGIN');
  expect(find.text('Menú'), findsOneWidget);
}

void main() {
  late Directory carpeta;
  late Datos datos;
  late ApiPrueba api;

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    api = ApiPrueba();
    carpeta = await Directory.systemTemp.createTemp('laboratorio_sqlite_');
    SharedPreferences.setMockInitialValues({
      'alumnos':
          '[{"id":"migrado","nombre":"Alumno","apellido":"Anterior","nota":14.5}]',
    });
    datos = await abrirEstado(carpeta, api);
  });
  tearDown(() async {
    await datos.cerrar();
    datos.dispose();
    await carpeta.delete(recursive: true);
  });
  test('Conserva los alumnos de la API al volver a abrir el estado', () async {
    final alumno = {
      'id': 'prueba',
      'nombre': 'Rony',
      'apellido': 'Bellido',
      'nota': 10.5,
    };
    expect(datos.alumnos.single['id'], 'migrado');
    await datos.guardarAlumno(alumno, editar: false);
    await datos.guardarAlumno({...alumno, 'nota': 18.0}, editar: true);
    await datos.guardarPerfil({
      ...datos.perfil,
      'nombre': 'Rony actualizado',
      'avatar': 'aW1hZ2Vu',
    });
    await datos.cerrar();
    datos.dispose();
    datos = await abrirEstado(carpeta, api);
    expect(datos.alumnos.where((a) => a['id'] == 'prueba').length, 1);
    expect(datos.alumnos.last['nota'], 18.0);
    expect(datos.perfil['nombre'], 'Rony actualizado');
    expect(datos.perfil['avatar'], 'aW1hZ2Vu');

    await datos.eliminar('prueba');
    await datos.eliminar('migrado');
    await datos.cerrar();
    datos.dispose();
    datos = await abrirEstado(carpeta, api);
    expect(datos.alumnos, isEmpty);
  });
  test('Valida notas límite, decimales, vacíos y números no finitos', () {
    for (final nota in ['0', '20', '10,5', '11.5']) {
      expect(validarNota(nota), isNull);
    }
    for (final nota in ['', '-1', '20.1', 'NaN', 'Infinity', 'texto']) {
      expect(validarNota(nota), isNotNull);
    }
  });
  testWidgets('Rechaza credenciales incorrectas y cierra la sesión', (
    tester,
  ) async {
    await tester.pumpWidget(MyApp(estado: datos));
    await tester.enterText(
      find.byType(CupertinoTextField).at(0),
      'rony@gmail.com',
    );
    await tester.enterText(find.byType(CupertinoTextField).at(1), 'incorrecta');
    await tocar(tester, 'LOGIN');
    expect(find.text('Correo o contraseña incorrectos.'), findsOneWidget);
    await tocar(tester, 'Aceptar');
    await tester.enterText(find.byType(CupertinoTextField).at(1), '123');
    await tocar(tester, 'LOGIN');
    await tocar(tester, 'Logout');
    await tocar(tester, 'Cancelar');
    expect(datos.sesion, true);
    await tocar(tester, 'Logout');
    await tocar(tester, 'Salir');
    expect(datos.sesion, false);
    expect(find.text('Iniciar Sesión'), findsOneWidget);
  });
  testWidgets(
    'Registra, busca, edita y elimina un alumno con controles Cupertino',
    (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await entrar(tester, datos);
      await tocar(tester, 'Listar Alumnos');
      await tester.tap(find.bySemanticsLabel('Abrir menú lateral'));
      await tester.pumpAndSettle();
      await tocar(tester, 'Registrar Alumnos');
      await tocar(tester, 'GUARDAR');
      expect(find.text('Campo obligatorio'), findsNWidgets(2));
      final campos = find.byType(CupertinoTextField);
      await tester.enterText(campos.at(0), 'Alumno');
      await tester.enterText(campos.at(1), 'Prueba');
      await tester.enterText(campos.at(2), '21');
      await tocar(tester, 'GUARDAR');
      expect(find.text('Ingresa una nota entre 0 y 20'), findsOneWidget);
      await tester.enterText(campos.at(2), '10,5');
      await tocar(tester, 'GUARDAR');
      await tester.enterText(find.byType(CupertinoTextField), 'Alumno Prueba');
      await tester.pumpAndSettle();
      expect(find.text('Nota: 10.5 · Desaprobado'), findsOneWidget);
      await tocar(tester, 'Alumno Prueba');
      await tocar(tester, 'Editar');
      await tester.enterText(find.byType(CupertinoTextField).at(2), '20');
      await tocar(tester, 'GUARDAR CAMBIOS');
      await tester.enterText(find.byType(CupertinoTextField), 'Alumno Prueba');
      await tester.pumpAndSettle();
      expect(find.text('Nota: 20 · Aprobado'), findsOneWidget);
      await tocar(tester, 'Alumno Prueba');
      await tocar(tester, 'Eliminar');
      await tocar(tester, 'Cancelar');
      expect(
        find.widgetWithText(CupertinoListTile, 'Alumno Prueba'),
        findsOneWidget,
      );
      await tester.drag(
        find.widgetWithText(CupertinoListTile, 'Alumno Prueba'),
        const Offset(-310, 0),
      );
      await tester.pumpAndSettle();
      await tocar(tester, 'Eliminar');
      expect(find.text('No se encontraron alumnos'), findsOneWidget);
    },
  );
  testWidgets('Edita y conserva el perfil', (tester) async {
    await entrar(tester, datos);
    await tocar(tester, 'Perfil');
    await tocar(tester, 'EDITAR PERFIL');
    await tester.enterText(
      find.byType(CupertinoTextField).at(0),
      'Rony editado',
    );
    await tester.enterText(find.byType(CupertinoTextField).at(1), '987654321');
    await tocar(tester, 'GUARDAR CAMBIOS');
    expect(find.text('Rony editado'), findsNWidgets(2));
    expect(datos.prefs.getString('perfil'), contains('987654321'));
  });
}

Future<Datos> abrirEstado(Directory carpeta, AlumnosApi api) async =>
    Datos.abrir(
      await SharedPreferences.getInstance(),
      factory: databaseFactoryFfiNoIsolate,
      api: api,
      ruta: '${carpeta.path}/alumnos.db',
    );

class ApiPrueba extends AlumnosApi {
  final List<Map<String, dynamic>> registros = [
    {'id': 'migrado', 'nombre': 'Alumno', 'apellido': 'Anterior', 'nota': 14.5},
  ];

  @override
  Future<List<Map<String, dynamic>>> listar() async =>
      registros.map((a) => Map<String, dynamic>.from(a)).toList();

  @override
  Future<void> insertar(Map<String, dynamic> alumno) async {
    registros.add(Map<String, dynamic>.from(alumno));
  }

  @override
  Future<void> actualizar(Map<String, dynamic> alumno) async {
    final indice = registros.indexWhere((a) => a['id'] == alumno['id']);
    registros[indice] = Map<String, dynamic>.from(alumno);
  }

  @override
  Future<void> eliminar(String id) async {
    registros.removeWhere((a) => a['id'] == id);
  }
}
